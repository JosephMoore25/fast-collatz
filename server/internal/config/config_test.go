package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func noEnv(string) (string, bool) { return "", false }

func TestDefaults(t *testing.T) {
	cfg, err := load("", "", noEnv)
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Server.Address() != "127.0.0.1:8080" ||
		cfg.Server.ReadHeaderTimeout != 5*time.Second ||
		cfg.Server.ReadTimeout != 15*time.Second ||
		cfg.Server.WriteTimeout != 30*time.Second ||
		cfg.Server.IdleTimeout != time.Minute ||
		cfg.Server.ShutdownTimeout != 10*time.Second ||
		cfg.Database.URL != "" || cfg.Database.Pool.Max != 50 {
		t.Fatalf("unexpected defaults: %+v", cfg.Server)
	}
}

func TestConfigPrecedence(t *testing.T) {
	const fileURL = "postgresql://localhost/file"
	const envURL = "postgresql://localhost/environment"
	path := writeTestConfig(t, `server:
  host: localhost
  port: 5000
  read_timeout: 250ms
database:
  url: `+fileURL+`
  pool:
    max: 25
`)
	cfg, err := load(path, "", noEnv)
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Server.Address() != "localhost:5000" || cfg.Server.ReadTimeout != 250*time.Millisecond ||
		cfg.Server.WriteTimeout != 30*time.Second || cfg.Database.URL != fileURL || cfg.Database.Pool.Max != 25 {
		t.Fatal("YAML values and omitted-field defaults did not load")
	}

	env := map[string]string{
		"SERVER_HOST": "::1", "SERVER_PORT": "9090", "SERVER_READ_TIMEOUT": "6s",
		"DB_URL": envURL, "DB_POOL_MAX": "3",
	}
	lookup := func(key string) (string, bool) { value, ok := env[key]; return value, ok }
	cfg, err = load(path, "", lookup)
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Server.Address() != "[::1]:9090" || cfg.Server.ReadTimeout != 6*time.Second ||
		cfg.Database.URL != envURL || cfg.Database.Pool.Max != 3 {
		t.Fatal("environment overrides did not load")
	}

	env["DB_URL"] = ""
	cfg, err = load(path, "127.0.0.1:9999", lookup)
	if err != nil || cfg.Server.Address() != "127.0.0.1:9999" || cfg.Database.URL != "" {
		t.Fatalf("-addr or empty DB_URL override did not work: %v", err)
	}
}

func TestRejectInvalidConfig(t *testing.T) {
	for _, entry := range []struct {
		name, yaml, want string
	}{
		{"unknown field", "server: {adress: localhost}", "field adress not found"},
		{"malformed YAML", "server: [", "yaml"},
		{"duplicate field", "server: {port: 5000, port: 6000}", "already defined"},
		{"second document", "server: {}\n---\nserver: {}", "single YAML document"},
		{"invalid port", "server: {port: 65536}", "server.port"},
		{"invalid duration", "server: {read_timeout: soon}", "time.Duration"},
		{"zero timeout", "server: {idle_timeout: 0s}", "idle_timeout must be greater than zero"},
		{"negative timeout", "server: {shutdown_timeout: -1s}", "shutdown_timeout must be greater than zero"},
		{"invalid pool size", "database: {pool: {max: 0}}", "database.pool.max"},
	} {
		t.Run(entry.name, func(t *testing.T) {
			_, err := load(writeTestConfig(t, entry.yaml), "", noEnv)
			if err == nil || !strings.Contains(err.Error(), entry.want) {
				t.Fatalf("load error = %v, want %q", err, entry.want)
			}
		})
	}
	if _, err := load(filepath.Join(t.TempDir(), "missing.yaml"), "", noEnv); err == nil {
		t.Fatal("expected an error for a missing config file")
	}
	for _, env := range []string{"SERVER_PORT", "SERVER_READ_TIMEOUT", "DB_POOL_MAX"} {
		t.Run(env, func(t *testing.T) {
			lookup := func(key string) (string, bool) { return "invalid", key == env }
			_, err := load("", "", lookup)
			if err == nil || !strings.Contains(err.Error(), env) {
				t.Fatalf("load error = %v, want %q", err, env)
			}
		})
	}
}

func writeTestConfig(t *testing.T, yaml string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "config.yaml")
	if err := os.WriteFile(path, []byte(yaml), 0600); err != nil {
		t.Fatal(err)
	}
	return path
}
