package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/JosephMoore25/fast-collatz/server/internal/lease"
)

func env(name, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}

func run() error {
	bits, err := strconv.Atoi(env("COLLATZ_BITS", "28"))
	if err != nil {
		return fmt.Errorf("COLLATZ_BITS: %w", err)
	}
	ttl, err := time.ParseDuration(env("COLLATZ_LEASE_TTL", "5m"))
	if err != nil {
		return fmt.Errorf("COLLATZ_LEASE_TTL: %w", err)
	}
	token := os.Getenv("COLLATZ_TOKEN")
	if token == "" || strings.ContainsAny(token, " \t\r\n") {
		return errors.New("COLLATZ_TOKEN must be set and contain no whitespace")
	}
	run := lease.Run{
		ID: env("COLLATZ_RUN_ID", "local"), Start: env("COLLATZ_RUN_START", "0"),
		End: os.Getenv("COLLATZ_RUN_END"), Bits: bits,
		Rules: env("COLLATZ_RULES", "B24/16/24-K13-M1-P81-C100"),
	}
	driver := env("COLLATZ_DB_DRIVER", "sqlite")
	dsn := os.Getenv("COLLATZ_DB_DSN")
	if driver == "sqlite" && dsn == "" {
		dsn = "file:collatz.db?_pragma=busy_timeout(5000)&_pragma=journal_mode(WAL)&_pragma=foreign_keys(ON)"
	}
	startup, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	store, err := lease.Open(startup, driver, dsn, run, ttl)
	cancel()
	if err != nil {
		return fmt.Errorf("open lease store: %w", err)
	}
	defer store.Close()

	server := &http.Server{
		Addr: env("COLLATZ_LISTEN", "127.0.0.1:8080"), Handler: lease.Handler(store, token),
		ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 20 * time.Second,
		WriteTimeout: 25 * time.Second, IdleTimeout: 60 * time.Second,
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	result := make(chan error, 1)
	go func() { result <- server.ListenAndServe() }()
	slog.Info("serving leases", "listen", server.Addr, "run", run.ID, "database", driver)
	select {
	case err := <-result:
		return err
	case <-ctx.Done():
		shutdown, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		return server.Shutdown(shutdown)
	}
}

func main() {
	if err := run(); err != nil {
		slog.Error("server stopped", "error", err)
		os.Exit(1)
	}
}
