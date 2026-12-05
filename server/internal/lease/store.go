package lease

import (
	"context"
	"crypto/rand"
	"database/sql"
	_ "embed"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	_ "github.com/jackc/pgx/v5/stdlib"
	_ "modernc.org/sqlite"
)

//go:embed schema.sql
var schema string

var (
	ErrStale    = errors.New("lease expired or was superseded")
	ErrConflict = errors.New("completion conflicts with the stored result")
	ErrBuild    = errors.New("worker bits or rules differ from the run")
	ErrResult   = errors.New("invalid result")
)

type Store struct {
	db  *sql.DB
	run interval
	ttl time.Duration
	now func() time.Time
}

func Open(ctx context.Context, backend, dsn string, run Run, ttl time.Duration) (*Store, error) {
	bounds, err := newInterval(run)
	if err != nil {
		return nil, err
	}
	if ttl < 3*time.Second || ttl > 24*time.Hour || dsn == "" {
		return nil, errors.New("database DSN and lease duration from 3s to 24h are required")
	}
	var driver string
	switch backend {
	case "postgres":
		driver = "pgx"
	case "sqlite":
		driver = "sqlite"
	default:
		return nil, errors.New("database driver must be postgres or sqlite")
	}
	db, err := sql.Open(driver, dsn)
	if err != nil {
		return nil, err
	}
	if backend == "sqlite" {
		db.SetMaxOpenConns(1)
	}
	store := &Store{db: db, run: bounds, ttl: ttl, now: time.Now}
	if err := store.init(ctx, backend); err != nil {
		db.Close()
		return nil, err
	}
	return store, nil
}

func (s *Store) Close() error { return s.db.Close() }

func (s *Store) init(ctx context.Context, backend string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if backend == "postgres" {
		// Serialize initial schema creation when instances start together.
		if _, err := tx.ExecContext(ctx, "SELECT pg_advisory_xact_lock(467124901)"); err != nil {
			return err
		}
	}
	for statement := range strings.SplitSeq(schema, ";") {
		if strings.TrimSpace(statement) != "" {
			if _, err := tx.ExecContext(ctx, statement); err != nil {
				return err
			}
		}
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO runs (id, start_value, end_value, bits, rules)
		VALUES ($1, $2, $3, $4, $5) ON CONFLICT (id) DO NOTHING`,
		s.run.ID, s.run.Start, s.run.End, s.run.Bits, s.run.Rules)
	if err != nil {
		return err
	}
	existing := Run{ID: s.run.ID}
	err = tx.QueryRowContext(ctx, "SELECT start_value, end_value, bits, rules FROM runs WHERE id=$1", s.run.ID).
		Scan(&existing.Start, &existing.End, &existing.Bits, &existing.Rules)
	if err != nil {
		return err
	}
	if existing != s.run.Run {
		return errors.New("existing run has different bounds, bits, or rules")
	}
	return tx.Commit()
}

type Grant struct {
	State       string `json:"state"`
	Token       string `json:"token,omitempty"`
	Start       string `json:"start,omitempty"`
	End         string `json:"end,omitempty"`
	TTLMillis   int64  `json:"ttl_ms,omitempty"`
	RetryMillis int64  `json:"retry_ms,omitempty"`
}

func (s *Store) Acquire(ctx context.Context, worker string, bits int, rules string) (Grant, error) {
	if bits != s.run.Bits || rules != s.run.Rules {
		return Grant{}, ErrBuild
	}
	tx, err := s.beginWrite(ctx)
	if err != nil {
		return Grant{}, err
	}
	defer tx.Rollback()

	now := s.now()
	var ordinal int64
	err = tx.QueryRowContext(ctx, `SELECT ordinal FROM ranges
		WHERE run_id=$1 AND expires_ms <= $2 AND result IS NULL ORDER BY ordinal LIMIT 1`,
		s.run.ID, now.UnixMilli()).Scan(&ordinal)
	expired := err == nil
	if errors.Is(err, sql.ErrNoRows) {
		if err := tx.QueryRowContext(ctx, "SELECT next_range FROM runs WHERE id=$1", s.run.ID).Scan(&ordinal); err != nil {
			return Grant{}, err
		}
		if ordinal == s.run.count {
			var unfinished int64
			if err := tx.QueryRowContext(ctx, "SELECT COUNT(*) FROM ranges WHERE run_id=$1 AND result IS NULL", s.run.ID).
				Scan(&unfinished); err != nil {
				return Grant{}, err
			}
			if unfinished == 0 {
				return Grant{State: "finished"}, nil
			}
			return Grant{State: "wait", RetryMillis: 2000}, nil
		}
	} else if err != nil {
		return Grant{}, err
	}
	var secret [24]byte
	rand.Read(secret[:])
	token := hex.EncodeToString(secret[:])
	expires := now.Add(s.ttl).UnixMilli()
	if expired {
		_, err := tx.ExecContext(ctx, `UPDATE ranges SET token=$1, worker=$2, expires_ms=$3
			WHERE run_id=$4 AND ordinal=$5`,
			token, worker, expires, s.run.ID, ordinal)
		if err != nil {
			return Grant{}, err
		}
	} else {
		_, err := tx.ExecContext(ctx, `INSERT INTO ranges (run_id, ordinal, token, worker, expires_ms)
			VALUES ($1, $2, $3, $4, $5)`, s.run.ID, ordinal, token, worker, expires)
		if err != nil {
			return Grant{}, err
		}
		if _, err := tx.ExecContext(ctx, "UPDATE runs SET next_range=next_range+1 WHERE id=$1", s.run.ID); err != nil {
			return Grant{}, err
		}
	}
	if err := tx.Commit(); err != nil {
		return Grant{}, err
	}
	return Grant{State: "leased", Token: token, Start: s.run.endpoint(ordinal).String(),
		End: s.run.endpoint(ordinal + 1).String(), TTLMillis: s.ttl.Milliseconds()}, nil
}

func (s *Store) beginWrite(ctx context.Context) (*sql.Tx, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	// Lock the run in PostgreSQL or acquire the SQLite writer lock before checking deadlines.
	if _, err := tx.ExecContext(ctx, "UPDATE runs SET next_range=next_range WHERE id=$1", s.run.ID); err != nil {
		tx.Rollback()
		return nil, err
	}
	return tx, nil
}

func (s *Store) Renew(ctx context.Context, token string) (int64, error) {
	tx, err := s.beginWrite(ctx)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	now := s.now()
	res, err := tx.ExecContext(ctx, `UPDATE ranges SET expires_ms=$1
		WHERE run_id=$2 AND token=$3 AND expires_ms > $4 AND result IS NULL`,
		now.Add(s.ttl).UnixMilli(), s.run.ID, token, now.UnixMilli())
	if err != nil {
		return 0, err
	}
	count, err := res.RowsAffected()
	if err != nil {
		return 0, err
	}
	if count == 0 {
		return 0, ErrStale
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return s.ttl.Milliseconds(), nil
}

func (s *Store) Complete(ctx context.Context, token string, result Result) error {
	canonical, starts, err := normalize(result)
	if err != nil {
		return fmt.Errorf("%w: %s", ErrResult, err)
	}
	payload, err := json.Marshal(canonical)
	if err != nil {
		return err
	}
	var ordinal, expires int64
	var prior sql.NullString
	find := func() error {
		err := s.db.QueryRowContext(ctx, `SELECT ordinal, expires_ms, result FROM ranges WHERE run_id=$1 AND token=$2`,
			s.run.ID, token).Scan(&ordinal, &expires, &prior)
		if errors.Is(err, sql.ErrNoRows) {
			return ErrStale
		}
		return err
	}
	if err := find(); err != nil {
		return err
	}
	if prior.Valid {
		return compare(prior, payload)
	}
	if expires <= s.now().UnixMilli() {
		return ErrStale
	}
	if err := s.run.verifyCutoffs(ctx, ordinal, starts); err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%w: %s", ErrResult, err)
	}
	tx, err := s.beginWrite(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.ExecContext(ctx, `UPDATE ranges SET result=$1
		WHERE run_id=$2 AND token=$3 AND expires_ms > $4 AND result IS NULL`,
		string(payload), s.run.ID, token, s.now().UnixMilli())
	if err != nil {
		return err
	}
	count, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if count == 1 {
		return tx.Commit()
	}
	err = tx.QueryRowContext(ctx, "SELECT result FROM ranges WHERE run_id=$1 AND token=$2", s.run.ID, token).Scan(&prior)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrStale
	}
	if err != nil {
		return err
	}
	return compare(prior, payload)
}

func compare(prior sql.NullString, payload []byte) error {
	if !prior.Valid {
		return ErrStale
	}
	if prior.String != string(payload) {
		return ErrConflict
	}
	return nil
}

type Status struct {
	Run
	Frontier  string `json:"frontier"`
	Completed int64  `json:"completed"`
	Total     int64  `json:"total"`
}

func (s *Store) Status(ctx context.Context) (Status, error) {
	result := Status{Run: s.run.Run, Total: s.run.count}
	var first int64
	err := s.db.QueryRowContext(ctx, `SELECT COALESCE(
		(SELECT MIN(ordinal) FROM ranges WHERE run_id=r.id AND result IS NULL), r.next_range),
		(SELECT COUNT(*) FROM ranges WHERE run_id=r.id AND result IS NOT NULL)
		FROM runs r WHERE id=$1`, s.run.ID).Scan(&first, &result.Completed)
	if err != nil {
		return Status{}, err
	}
	result.Frontier = s.run.endpoint(first).String()
	return result, nil
}
