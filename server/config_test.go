package main

import (
	"net/http"
	"net/http/httptest"
	"net/netip"
	"testing"
	"time"
)

func TestConfig(t *testing.T) {
	for _, key := range []string{
		"LISTEN_ADDR", "MAX_CONNECTIONS", "MAX_ROOMS", "ROOM_CAPACITY", "TRUST_PROXY", "ALLOWED_ORIGINS",
	} {
		t.Setenv(key, "")
	}
	cfg, err := loadConfig()
	if err != nil || cfg.addr != "127.0.0.1:8787" || cfg.capacity != maxPlayers ||
		cfg.maxRooms != 128 || cfg.maxConnections != 512 || cfg.trustProxy || len(cfg.origins) != 0 {
		t.Fatalf("incorrect defaults: %+v %v", cfg, err)
	}
	for key, badValue := range map[string]string{
		"LISTEN_ADDR":     ":65536",
		"MAX_CONNECTIONS": "-1",
		"MAX_ROOMS":       "rooms",
		"ROOM_CAPACITY":   "21",
		"TRUST_PROXY":     "typo",
		"ALLOWED_ORIGINS": "https://*.example.com",
	} {
		t.Setenv(key, badValue)
		if _, err := loadConfig(); err == nil {
			t.Errorf("accepted invalid %s", key)
		}
		t.Setenv(key, "")
	}
	t.Setenv("LISTEN_ADDR", ":8787")
	t.Setenv("MAX_CONNECTIONS", "22")
	t.Setenv("MAX_ROOMS", "11")
	t.Setenv("ROOM_CAPACITY", "2")
	t.Setenv("TRUST_PROXY", "true")
	t.Setenv("ALLOWED_ORIGINS", "https://PLAY.example.test, http://localhost:8060")
	cfg, err = loadConfig()
	if err != nil || cfg.addr != ":8787" || cfg.capacity != 2 || cfg.maxRooms != 11 ||
		cfg.maxConnections != 22 || !cfg.trustProxy || len(cfg.origins) != 2 ||
		!cfg.origins["https://play.example.test"] {
		t.Fatalf("incorrect config: %+v %v", cfg, err)
	}
}

func TestClientIdentity(t *testing.T) {
	cfg := testConfig()
	r := httptest.NewRequest(http.MethodGet, "http://play.example.test/ws", nil)
	r.RemoteAddr = "192.0.2.10:4373"
	r.Header.Set("Origin", "http://play.example.test")
	r.Header.Set("X-Real-IP", "203.0.113.6")
	r.Header.Set("X-Forwarded-Proto", "https")
	if ip, ok := cfg.client(r); !ok || ip.String() != "192.0.2.10" {
		t.Fatal("direct mode must ignore proxy headers")
	}
	cfg.trustProxy = true
	r.Header.Set("Origin", "https://play.example.test")
	if _, ok := cfg.client(r); ok {
		t.Fatal("public connection trusted as proxy")
	}
	r.RemoteAddr = "172.17.0.1:5573"
	if ip, ok := cfg.client(r); !ok || ip.String() != "203.0.113.6" {
		t.Fatal("proxy client identification failed")
	}
	r.Header.Add("X-Real-IP", "198.51.100.1")
	if _, ok := cfg.client(r); ok {
		t.Fatal("ambiguous proxy identity accepted")
	}
	r.Header.Del("X-Real-IP")
	if _, ok := cfg.client(r); ok {
		t.Fatal("missing proxy IP accepted")
	}
}

func TestConnectionBudgets(t *testing.T) {
	s := newService(testConfig())
	now := time.Now()
	a := netip.MustParseAddr("2001:db8::1")
	b := netip.MustParseAddr("2001:db8::2")
	for range perNetwork {
		budget, status := s.reserve(a, now)
		if status != 0 {
			t.Fatal(status)
		}
		s.release(budget)
	}
	if _, status := s.reserve(b, now); status != http.StatusTooManyRequests {
		t.Fatal("missing per-network throttle")
	}
	budget, status := s.reserve(b, now.Add(time.Second))
	if status != 0 {
		t.Fatal("budget did not refill")
	}
	s.sweep(now.Add(2 * time.Minute))
	if len(s.budgets) != 1 {
		t.Fatal("active budget pruned")
	}
	s.release(budget)
	s.sweep(now.Add(2 * time.Minute))
	if len(s.budgets) != 0 {
		t.Fatal("idle budget leaked")
	}
	s.cfg.maxConnections = 1
	budget, _ = s.reserve(a, now)
	if _, status := s.reserve(b, now); status != http.StatusServiceUnavailable {
		t.Fatal("overall connection cap bypassed")
	}
	s.release(budget)
}
