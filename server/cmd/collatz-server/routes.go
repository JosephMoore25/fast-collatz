package main

import (
	"context"

	"github.com/danielgtaylor/huma/v2"
	"github.com/danielgtaylor/huma/v2/adapters/humachi"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
)

type healthOutput struct {
	Body struct {
		Status string `json:"status" doc:"Current server status."`
	}
}

func newRouter() *chi.Mux {
	router := chi.NewRouter()
	router.Use(middleware.RequestID, middleware.Recoverer)

	config := huma.DefaultConfig("fast-collatz API", "0.1.0")
	config.DocsRenderer = huma.DocsRendererSwaggerUI
	api := humachi.New(router, config)
	huma.Get(api, "/healthz", func(_ context.Context, _ *struct{}) (*healthOutput, error) {
		output := &healthOutput{}
		output.Body.Status = "ok"
		return output, nil
	}, func(operation *huma.Operation) {
		operation.Summary = "Check server health"
	})
	return router
}
