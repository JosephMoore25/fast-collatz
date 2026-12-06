package main

import (
	"context"
	"net/http"

	"github.com/danielgtaylor/huma/v2"
	"github.com/danielgtaylor/huma/v2/adapters/humago"
)

type healthOutput struct {
	Body struct {
		Status string `json:"status" doc:"Current server status."`
	}
}

func newRouter() *http.ServeMux {
	router := http.NewServeMux()

	config := huma.DefaultConfig("fast-collatz API", "0.1.0")
	config.DocsRenderer = huma.DocsRendererSwaggerUI
	api := humago.New(router, config)
	huma.Get(api, "/healthz", func(_ context.Context, _ *struct{}) (*healthOutput, error) {
		output := &healthOutput{}
		output.Body.Status = "ok"
		return output, nil
	}, func(operation *huma.Operation) {
		operation.Summary = "Check server health"
	})
	return router
}
