package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	if err := run(os.Args[1:]); err != nil {
		slog.Error("lobby failed", "error", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	cfg, err := loadConfig()
	if err != nil {
		return err
	}
	if len(args) == 1 && args[0] == "healthcheck" {
		return healthcheck(cfg.addr)
	}
	if len(args) != 0 {
		return fmt.Errorf("usage: server [healthcheck]")
	}
	listener, err := net.Listen("tcp", cfg.addr)
	if err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	return serve(ctx, cfg, listener)
}

func serve(ctx context.Context, cfg config, listener net.Listener) error {
	s := newService(cfg)
	httpServer := &http.Server{
		Handler: s.handler(), ReadHeaderTimeout: 5 * time.Second,
		WriteTimeout: 5 * time.Second, IdleTimeout: 60 * time.Second, MaxHeaderBytes: 8192,
	}
	failures := make(chan error, 1)
	go func() { failures <- httpServer.Serve(listener) }()
	slog.Info("lobby listening", "address", listener.Addr().String(), "capacity", cfg.capacity,
		"max_rooms", cfg.maxRooms, "max_connections", cfg.maxConnections, "trust_proxy", cfg.trustProxy)
	sweep := time.NewTicker(time.Second)
	stats := time.NewTicker(time.Minute)
	const step = time.Second / 60
	simulation := time.NewTicker(step)
	next := time.Now()
	defer simulation.Stop()
	defer sweep.Stop()
	defer stats.Stop()
	for {
		select {
		case now := <-simulation.C:
			// Catch up after brief scheduler stalls without an unbounded backlog.
			for i := 0; i < 6 && !now.Before(next); i++ {
				s.lobby.advance()
				s.frames.Add(1)
				next = next.Add(step)
			}
			if !now.Before(next) {
				s.skips.Add(1)
				next = now.Add(step)
			}
		case now := <-sweep.C:
			s.sweep(now)
		case <-stats.C:
			s.logStats()
		case err := <-failures:
			s.shutdown()
			return err
		case <-ctx.Done():
			slog.Info("lobby draining")
			s.shutdown()
			deadline, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			defer cancel()
			if err := httpServer.Shutdown(deadline); err != nil {
				return err
			}
			select {
			case <-s.drained:
				return nil
			case <-deadline.Done():
				return deadline.Err()
			}
		}
	}
}

func healthcheck(addr string) error {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		return err
	}
	switch host {
	case "", "0.0.0.0":
		host = "127.0.0.1"
	case "::":
		host = "::1"
	}
	client := http.Client{Timeout: 2 * time.Second}
	resp, err := client.Get("http://" + net.JoinHostPort(host, port) + "/readyz")
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return errors.New(resp.Status)
	}
	return nil
}
