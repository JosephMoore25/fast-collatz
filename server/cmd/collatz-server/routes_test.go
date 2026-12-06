package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"go.yaml.in/yaml/v3"
)

func TestStarterRoutes(t *testing.T) {
	router := newRouter()
	get := func(path string) []byte {
		t.Helper()
		response := httptest.NewRecorder()
		router.ServeHTTP(response, httptest.NewRequest(http.MethodGet, path, nil))
		if response.Code != http.StatusOK {
			t.Fatalf("GET %s returned %d", path, response.Code)
		}
		return response.Body.Bytes()
	}

	var health struct {
		Status string `json:"status"`
	}
	if err := json.Unmarshal(get("/healthz"), &health); err != nil || health.Status != "ok" {
		t.Fatalf("health response = %+v, err = %v", health, err)
	}
	var spec struct {
		OpenAPI string                    `yaml:"openapi"`
		Paths   map[string]map[string]any `yaml:"paths"`
	}
	if err := yaml.Unmarshal(get("/openapi.yaml"), &spec); err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(spec.OpenAPI, "3.1.") || spec.Paths["/healthz"]["get"] == nil {
		t.Fatal("expected OpenAPI 3.1 with a GET /healthz operation")
	}
	if !strings.Contains(string(get("/docs")), "SwaggerUIBundle") {
		t.Fatal("expected Swagger UI")
	}
}
