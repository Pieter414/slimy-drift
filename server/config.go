package main

import (
	"fmt"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

type config struct {
	cloudDir       string
	cloudLimit     int
	region         string
	addr           string
	maxConnections int
	maxRooms       int
	capacity       int
	trustProxy     bool
	origins        map[string]bool
}

func loadConfig() (config, error) {
	c := config{
		addr: "127.0.0.1:8787", maxConnections: 512, maxRooms: 128,
		capacity: maxPlayers, origins: make(map[string]bool),
	}
	c.cloudLimit = 1024
	c.cloudDir = os.Getenv("CLOUD_DIR")
	if c.cloudDir != "" && !filepath.IsAbs(c.cloudDir) {
		return c, fmt.Errorf("CLOUD_DIR must be an absolute path")
	}
	c.region = strings.TrimSpace(os.Getenv("SERVER_REGION"))
	if len(c.region) > 24 || strings.IndexFunc(c.region, func(ch rune) bool { return ch < 32 || ch > 126 }) >= 0 {
		return c, fmt.Errorf("SERVER_REGION must be at most 24 printable ASCII characters")
	}
	if addr := os.Getenv("LISTEN_ADDR"); addr != "" {
		_, port, err := net.SplitHostPort(addr)
		n, numErr := strconv.ParseUint(port, 10, 16)
		if err != nil || numErr != nil || n == 0 {
			return c, fmt.Errorf("LISTEN_ADDR must be host:port with port in 1–65535")
		}
		c.addr = addr
	}
	for _, limit := range []struct {
		name     string
		min, max int
		value    *int
	}{
		{"MAX_CONNECTIONS", 1, 65536, &c.maxConnections},
		{"MAX_ROOMS", 1, 65536, &c.maxRooms},
		{"ROOM_CAPACITY", 2, maxPlayers, &c.capacity},
		{"CLOUD_LIMIT", 1, 32768, &c.cloudLimit},
	} {
		if s := os.Getenv(limit.name); s != "" {
			n, err := strconv.Atoi(s)
			if err != nil || n < limit.min || n > limit.max {
				return c, fmt.Errorf("%s must be in %d–%d", limit.name, limit.min, limit.max)
			}
			*limit.value = n
		}
	}
	switch os.Getenv("TRUST_PROXY") {
	case "", "false":
	case "true":
		c.trustProxy = true
	default:
		return c, fmt.Errorf("TRUST_PROXY must be true or false")
	}
	if raw := os.Getenv("ALLOWED_ORIGINS"); raw != "" {
		for _, item := range strings.Split(raw, ",") {
			origin := strings.ToLower(strings.TrimSpace(item))
			u, err := url.Parse(origin)
			if err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Hostname() == "" ||
				origin != u.Scheme+"://"+u.Host || strings.Contains(u.Host, "*") {
				return c, fmt.Errorf("ALLOWED_ORIGINS must list exact HTTP(S) origins without paths")
			}
			c.origins[origin] = true
		}
	}
	return c, nil
}

// Trust only an immediate private reverse proxy that replaces both headers.
// Forwarding headers supplied to a directly exposed server have no effect.
func (c config) client(r *http.Request) (netip.Addr, bool) {
	remote, err := netip.ParseAddrPort(r.RemoteAddr)
	if err != nil {
		return netip.Addr{}, false
	}
	ip := remote.Addr().Unmap()
	scheme := "http"
	if r.TLS != nil {
		scheme = "https"
	}
	if c.trustProxy {
		if !(ip.IsPrivate() || ip.IsLoopback()) ||
			len(r.Header.Values("X-Real-IP")) != 1 || len(r.Header.Values("X-Forwarded-Proto")) != 1 {
			return netip.Addr{}, false
		}
		ip, err = netip.ParseAddr(r.Header.Get("X-Real-IP"))
		scheme = r.Header.Get("X-Forwarded-Proto")
		if err != nil || (scheme != "https" && scheme != "http") {
			return netip.Addr{}, false
		}
		ip = ip.Unmap()
	}
	origins := r.Header.Values("Origin")
	if len(origins) == 0 {
		return ip, true // Native clients don't supply a browser origin.
	}
	if len(origins) != 1 {
		return netip.Addr{}, false
	}
	origin := strings.ToLower(origins[0])
	if len(c.origins) != 0 {
		return ip, c.origins[origin]
	}
	return ip, origin == scheme+"://"+strings.ToLower(r.Host)
}
