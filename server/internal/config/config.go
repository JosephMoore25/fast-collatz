package config

import (
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"time"

	"go.yaml.in/yaml/v3"
)

type Config struct {
	Server   ServerConfig   `yaml:"server"`
	Database DatabaseConfig `yaml:"database"`
}

type ServerConfig struct {
	Host              string        `yaml:"host"`
	Port              int           `yaml:"port"`
	ReadHeaderTimeout time.Duration `yaml:"read_header_timeout"`
	ReadTimeout       time.Duration `yaml:"read_timeout"`
	WriteTimeout      time.Duration `yaml:"write_timeout"`
	IdleTimeout       time.Duration `yaml:"idle_timeout"`
	ShutdownTimeout   time.Duration `yaml:"shutdown_timeout"`
}

type DatabaseConfig struct {
	URL  string     `yaml:"url"`
	Pool PoolConfig `yaml:"pool"`
}

type PoolConfig struct {
	Max int32 `yaml:"max"`
}

func (s ServerConfig) Address() string {
	return net.JoinHostPort(s.Host, strconv.Itoa(s.Port))
}

func Load(path, addrOverride string) (Config, error) {
	return load(path, addrOverride, os.LookupEnv)
}

func load(path, addrOverride string, lookup func(string) (string, bool)) (Config, error) {
	cfg := Config{
		Server: ServerConfig{
			Host:              "127.0.0.1",
			Port:              8080,
			ReadHeaderTimeout: 5 * time.Second,
			ReadTimeout:       15 * time.Second,
			WriteTimeout:      30 * time.Second,
			IdleTimeout:       time.Minute,
			ShutdownTimeout:   10 * time.Second,
		},
		Database: DatabaseConfig{Pool: PoolConfig{Max: 50}},
	}
	if path != "" {
		if err := readFile(path, &cfg); err != nil {
			return Config{}, fmt.Errorf("read config %q: %w", path, err)
		}
	}
	if value, ok := lookup("SERVER_HOST"); ok {
		cfg.Server.Host = value
	}
	if value, ok := lookup("DB_URL"); ok {
		cfg.Database.URL = value
	}
	if value, ok := lookup("SERVER_PORT"); ok {
		port, err := strconv.Atoi(value)
		if err != nil {
			return Config{}, errors.New("SERVER_PORT must be an integer")
		}
		cfg.Server.Port = port
	}
	if value, ok := lookup("DB_POOL_MAX"); ok {
		max, err := strconv.ParseInt(value, 10, 32)
		if err != nil {
			return Config{}, errors.New("DB_POOL_MAX must be a 32-bit integer")
		}
		cfg.Database.Pool.Max = int32(max)
	}
	if addrOverride != "" {
		host, portText, err := net.SplitHostPort(addrOverride)
		if err != nil {
			return Config{}, fmt.Errorf("-addr: %w", err)
		}
		port, err := strconv.Atoi(portText)
		if err != nil {
			return Config{}, errors.New("-addr must use a numeric port")
		}
		cfg.Server.Host, cfg.Server.Port = host, port
	}
	if cfg.Server.Port < 0 || cfg.Server.Port > 65535 {
		return Config{}, errors.New("server.port must be between 0 and 65535")
	}
	if cfg.Database.Pool.Max <= 0 {
		return Config{}, errors.New("database.pool.max must be greater than zero")
	}
	for _, timeout := range []struct {
		name string
		env  string
		dest *time.Duration
	}{
		{"read_header_timeout", "SERVER_READ_HEADER_TIMEOUT", &cfg.Server.ReadHeaderTimeout},
		{"read_timeout", "SERVER_READ_TIMEOUT", &cfg.Server.ReadTimeout},
		{"write_timeout", "SERVER_WRITE_TIMEOUT", &cfg.Server.WriteTimeout},
		{"idle_timeout", "SERVER_IDLE_TIMEOUT", &cfg.Server.IdleTimeout},
		{"shutdown_timeout", "SERVER_SHUTDOWN_TIMEOUT", &cfg.Server.ShutdownTimeout},
	} {
		if value, ok := lookup(timeout.env); ok {
			duration, err := time.ParseDuration(value)
			if err != nil {
				return Config{}, fmt.Errorf("%s must be a duration: %w", timeout.env, err)
			}
			*timeout.dest = duration
		}
		if *timeout.dest <= 0 {
			return Config{}, fmt.Errorf("server.%s must be greater than zero", timeout.name)
		}
	}
	return cfg, nil
}

func readFile(path string, cfg *Config) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()

	decoder := yaml.NewDecoder(file)
	decoder.KnownFields(true)
	if err := decoder.Decode(cfg); err != nil {
		return err
	}
	if err := decoder.Decode(new(any)); err != io.EOF {
		if err != nil {
			return err
		}
		return errors.New("expected a single YAML document")
	}
	return nil
}
