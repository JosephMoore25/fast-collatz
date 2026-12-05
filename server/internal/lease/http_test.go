package lease

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestHTTP(t *testing.T) {
	store, err := Open(t.Context(), "sqlite", filepath.Join(t.TempDir(), "api.db"),
		Run{"http-test", "0", "4096", 12, "rules"}, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	api := Handler(store, "secret")
	request := func(method, path, token, body string, want int) []byte {
		t.Helper()
		req := httptest.NewRequest(method, path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+token)
		response := httptest.NewRecorder()
		api.ServeHTTP(response, req)
		if response.Code != want {
			t.Fatalf("%s %s = %d, want %d: %s", method, path, response.Code, want, response.Body)
		}
		return response.Body.Bytes()
	}
	request("GET", "/healthz", "", "", http.StatusOK)
	request("GET", "/v1/status", "", "", http.StatusUnauthorized)
	request("POST", "/v1/leases", "secret", `{"worker_id":"gpu","bits":12,"rules":"wrong"}`, http.StatusConflict)
	request("POST", "/v1/leases", "secret", `{"worker_id":"gpu","bits":12,"rules":"rules"}{}`, http.StatusBadRequest)
	payload := request("POST", "/v1/leases", "secret", `{"worker_id":"gpu","bits":12,"rules":"rules"}`, http.StatusOK)
	var grant Grant
	if err := json.Unmarshal(payload, &grant); err != nil || grant.State != "leased" || grant.Start != "0" {
		t.Fatalf("unexpected grant %s (%v)", payload, err)
	}
	path := "/v1/leases/" + grant.Token
	request("POST", path+"/renew", "secret", "", http.StatusOK)
	request("PUT", path+"/result", "secret", `{"hash":"000000fd","cutoffs":["1000"]}`, http.StatusUnprocessableEntity)
	request("PUT", path+"/result", "secret", `{"hash":"000000fd","cutoffs":[]}`, http.StatusOK)
	request("PUT", path+"/result", "secret", `{"hash":"000000FD","cutoffs":[]}`, http.StatusOK)
	request("POST", path+"/renew", "secret", "", http.StatusGone)
	request("GET", "/v1/status", "secret", "", http.StatusOK)
}
