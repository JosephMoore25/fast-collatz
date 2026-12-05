package lease

import (
	"crypto/sha256"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"strings"
)

var leaseToken = regexp.MustCompile(`^[0-9a-f]{48}$`)

func Handler(store *Store, bearer string) http.Handler {
	api := http.NewServeMux()
	api.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		if err := store.db.PingContext(r.Context()); err != nil {
			write(w, http.StatusServiceUnavailable, map[string]string{"error": "database unavailable"})
			return
		}
		write(w, http.StatusOK, map[string]string{"state": "ready"})
	})

	key := sha256.Sum256([]byte("Bearer " + bearer))
	authenticated := func(next http.HandlerFunc) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			got := sha256.Sum256([]byte(r.Header.Get("Authorization")))
			if bearer == "" || subtle.ConstantTimeCompare(key[:], got[:]) != 1 {
				w.Header().Set("WWW-Authenticate", "Bearer")
				write(w, http.StatusUnauthorized, map[string]string{"error": "authentication required"})
				return
			}
			w.Header().Set("Cache-Control", "no-store")
			next(w, r)
		}
	}
	api.HandleFunc("POST /v1/leases", authenticated(func(w http.ResponseWriter, r *http.Request) {
		var request struct {
			Worker string `json:"worker_id"`
			Bits   int    `json:"bits"`
			Rules  string `json:"rules"`
		}
		if !decode(w, r, &request) {
			return
		}
		if strings.TrimSpace(request.Worker) == "" || len(request.Worker) > 128 {
			write(w, http.StatusBadRequest, map[string]string{"error": "worker_id must be 1 to 128 bytes"})
			return
		}
		grant, err := store.Acquire(r.Context(), request.Worker, request.Bits, request.Rules)
		respond(w, grant, err)
	}))
	api.HandleFunc("POST /v1/leases/{token}/renew", authenticated(func(w http.ResponseWriter, r *http.Request) {
		token := r.PathValue("token")
		if !leaseToken.MatchString(token) {
			respond(w, nil, ErrStale)
			return
		}
		ttl, err := store.Renew(r.Context(), token)
		respond(w, map[string]int64{"ttl_ms": ttl}, err)
	}))
	api.HandleFunc("PUT /v1/leases/{token}/result", authenticated(func(w http.ResponseWriter, r *http.Request) {
		token := r.PathValue("token")
		if !leaseToken.MatchString(token) {
			respond(w, nil, ErrStale)
			return
		}
		var result Result
		if !decode(w, r, &result) {
			return
		}
		err := store.Complete(r.Context(), token, result)
		respond(w, map[string]string{"state": "completed"}, err)
	}))
	api.HandleFunc("GET /v1/status", authenticated(func(w http.ResponseWriter, r *http.Request) {
		status, err := store.Status(r.Context())
		respond(w, status, err)
	}))
	return api
}

func decode(w http.ResponseWriter, r *http.Request, target any) bool {
	input := json.NewDecoder(http.MaxBytesReader(w, r.Body, 2<<20))
	input.DisallowUnknownFields()
	if err := input.Decode(target); err != nil || input.Decode(new(any)) != io.EOF {
		write(w, http.StatusBadRequest, map[string]string{"error": "invalid JSON request"})
		return false
	}
	return true
}

func respond(w http.ResponseWriter, value any, err error) {
	if err == nil {
		write(w, http.StatusOK, value)
		return
	}
	status, code := http.StatusInternalServerError, "database_error"
	switch {
	case errors.Is(err, ErrStale):
		status, code = http.StatusGone, "lease_lost"
	case errors.Is(err, ErrConflict):
		status, code = http.StatusConflict, "result_conflict"
	case errors.Is(err, ErrBuild):
		status, code = http.StatusConflict, "build_mismatch"
	case errors.Is(err, ErrResult):
		status, code = http.StatusUnprocessableEntity, "invalid_result"
	default:
		slog.Error("lease request failed", "error", err)
		err = errors.New("request failed")
	}
	write(w, status, map[string]string{"error": err.Error(), "code": code})
}

func write(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}
