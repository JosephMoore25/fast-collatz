package lease

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"testing"
	"time"
)

func TestLeaseLifecycle(t *testing.T) {
	t.Run("sqlite", func(t *testing.T) {
		lifecycle(t, "sqlite", filepath.Join(t.TempDir(), "work.db"))
	})
	t.Run("postgres", func(t *testing.T) {
		dsn := os.Getenv("COLLATZ_TEST_POSTGRES_DSN")
		if dsn == "" {
			t.Skip("set COLLATZ_TEST_POSTGRES_DSN for PostgreSQL integration")
		}
		lifecycle(t, "postgres", dsn)
	})
}

func lifecycle(t *testing.T, driver, dsn string) {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	run := Run{"test-" + strconv.FormatInt(time.Now().UnixNano(), 10), "4096", "12288", 12, "test-rules"}
	ttl := 5 * time.Minute
	store, err := Open(ctx, driver, dsn, run, ttl)
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	if driver == "postgres" {
		defer func() {
			if _, err := store.db.Exec("DELETE FROM ranges WHERE run_id=$1", run.ID); err != nil {
				t.Error(err)
			}
			if _, err := store.db.Exec("DELETE FROM runs WHERE id=$1", run.ID); err != nil {
				t.Error(err)
			}
		}()
	}
	now := time.Now()
	store.now = func() time.Time { return now }
	if _, err := store.Acquire(ctx, "wrong-build", 13, run.Rules); !errors.Is(err, ErrBuild) {
		t.Fatalf("expected build mismatch, got %v", err)
	}

	grants := make(chan Grant, 8)
	var wg sync.WaitGroup
	for index := range cap(grants) {
		wg.Go(func() {
			grant, err := store.Acquire(ctx, "worker-"+strconv.Itoa(index), run.Bits, run.Rules)
			if err != nil {
				t.Error(err)
				return
			}
			grants <- grant
		})
	}
	wg.Wait()
	close(grants)
	byStart := map[string]Grant{}
	for grant := range grants {
		switch grant.State {
		case "wait":
			if grant.RetryMillis <= 0 {
				t.Error("missing retry delay")
			}
		case "leased":
			if _, exists := byStart[grant.Start]; exists {
				t.Fatalf("range %s granted more than once", grant.Start)
			}
			byStart[grant.Start] = grant
		default:
			t.Fatalf("unexpected grant state %q", grant.State)
		}
	}
	first, second := byStart["4096"], byStart["8192"]
	if len(byStart) != 2 || first.End != "8192" || second.End != "12288" || first.Token == second.Token {
		t.Fatalf("unexpected adjacent grants: %#v", byStart)
	}

	checkStatus := func(reader *Store, frontier string, completed int64) {
		t.Helper()
		status, err := reader.Status(ctx)
		if err != nil || status.Frontier != frontier || status.Completed != completed || status.Total != 2 {
			t.Fatalf("Status() = %#v, %v", status, err)
		}
	}
	bad := Result{"00000abc", []string{"1000"}} // falls outside the second interval
	if err := store.Complete(ctx, second.Token, bad); !errors.Is(err, ErrResult) {
		t.Fatalf("expected invalid result, got %v", err)
	}
	good := Result{"00000abc", []string{"02000", "2000"}}
	if err := store.Complete(ctx, second.Token, good); err != nil {
		t.Fatal(err)
	}
	checkStatus(store, "4096", 1)

	reopened, err := Open(ctx, driver, dsn, run, ttl)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	reopened.now = func() time.Time { return now }
	now = now.Add(ttl / 2)
	if _, err := reopened.Renew(ctx, first.Token); err != nil {
		t.Fatal(err)
	}
	now = now.Add(ttl / 2)
	if grant, err := store.Acquire(ctx, "waiting", run.Bits, run.Rules); err != nil || grant.State != "wait" {
		t.Fatalf("renewed lease no longer active: %v, %v", grant, err)
	}
	if err := reopened.Complete(ctx, second.Token, Result{"00000ABC", []string{"2000"}}); err != nil {
		t.Fatalf("retry of persisted completion: %v", err)
	}
	if err := reopened.Complete(ctx, second.Token, Result{"00000abd", []string{"2000"}}); !errors.Is(err, ErrConflict) {
		t.Fatalf("expected conflict, got %v", err)
	}
	now = now.Add(ttl / 2)
	empty := Result{"00000abc", []string{}}
	if err := store.Complete(ctx, first.Token, empty); !errors.Is(err, ErrStale) {
		t.Fatalf("expected expiration before reassignment, got %v", err)
	}
	retry, err := reopened.Acquire(ctx, "replacement", run.Bits, run.Rules)
	if err != nil || retry.State != "leased" || retry.Start != first.Start || retry.Token == first.Token {
		t.Fatalf("expired range was not reassigned: %v, %v", retry, err)
	}
	if _, err := store.Renew(ctx, first.Token); !errors.Is(err, ErrStale) {
		t.Fatalf("expected stale renewal, got %v", err)
	}
	if err := reopened.Complete(ctx, retry.Token, empty); err != nil {
		t.Fatal(err)
	}
	checkStatus(store, "12288", 2)
	if grant, err := store.Acquire(ctx, "done", run.Bits, run.Rules); err != nil || grant.State != "finished" {
		t.Fatalf("expected finished, got %v, %v", grant, err)
	}

	run.End = "16384"
	if incompatible, err := Open(ctx, driver, dsn, run, ttl); err == nil {
		incompatible.Close()
		t.Fatal("opened a run with different bounds")
	}
}

func TestRangeValidation(t *testing.T) {
	testCases := []struct {
		start, end string
		bits       int
		valid      bool
	}{
		{"0", "4096", 12, true},
		{"4", "4100", 12, true},
		{"1", "4097", 12, false},
		{"4", "4096", 12, false},
		{"04", "4100", 12, false},
		{"0", "1073741824", 12, false},
		{"18446744073709551616", "36911501703108378624", 64, false},
		{"18446744073709551616", "36893488147419103232", 64, true},
	}
	for _, entry := range testCases {
		t.Run(entry.start+"-"+entry.end, func(t *testing.T) {
			_, err := newInterval(Run{"r", entry.start, entry.end, entry.bits, "rules"})
			if (err == nil) != entry.valid {
				t.Fatalf("unexpected validation result: %v", err)
			}
		})
	}
}
