//go:build !tinygo

package websocket

import (
	"io"
	"net"
	"net/http"
	"testing"
)

// tunnelCONNECT answers a CONNECT the way a real proxy does: it dials addr,
// reports 200 on the hijacked connection, and copies bytes both ways until
// either side closes. client_server_test.go's proxy tests call it in place of
// upstream's bare WriteHeader(200), which relied on the server reading the
// next request from the same connection. net/http closes a connection after
// any CONNECT a handler answers without hijacking, so that shortcut stopped
// working; see PATCHES.md.
func tunnelCONNECT(t *testing.T, w http.ResponseWriter, addr string) {
	t.Helper()
	upstream, err := net.Dial("tcp", addr)
	if err != nil {
		t.Errorf("proxy dial %s: %v", addr, err)
		http.Error(w, err.Error(), http.StatusBadGateway)
		return
	}
	defer upstream.Close()
	conn, brw, err := http.NewResponseController(w).Hijack()
	if err != nil {
		t.Errorf("proxy hijack: %v", err)
		return
	}
	defer conn.Close()
	if _, err := io.WriteString(conn, "HTTP/1.1 200 Connection established\r\n\r\n"); err != nil {
		t.Errorf("proxy reply: %v", err)
		return
	}
	done := make(chan struct{})
	go func() {
		// brw.Reader first, because it may already hold bytes the client sent
		// past the CONNECT head.
		io.Copy(upstream, brw.Reader)
		upstream.(*net.TCPConn).CloseWrite()
		close(done)
	}()
	io.Copy(conn, upstream)
	conn.Close()
	<-done
}
