package google

import (
	"net"
	"net/http"
	"strconv"
	"sync/atomic"
	"testing"
)

// nextPort is the last port newLoopbackServer tried. The test picks the port
// itself because a port-0 listener under TinyGo's netdev reports port 0 from
// Addr, which makes httptest.NewServer's URL undialable there; see
// rule:tinygo-test-constraints. nosql/datastore uses the range below this one.
var nextPort int32 = 19500

// loopbackServer is the part of httptest.Server these tests use.
type loopbackServer struct {
	URL string
	srv *http.Server
}

// newLoopbackServer serves h on a loopback port until Close or the end of the
// test.
func newLoopbackServer(t *testing.T, h http.Handler) *loopbackServer {
	t.Helper()
	for range 64 {
		addr := "127.0.0.1:" + strconv.Itoa(int(atomic.AddInt32(&nextPort, 1)))
		ln, err := net.Listen("tcp", addr)
		if err != nil {
			continue
		}
		s := &loopbackServer{URL: "http://" + addr, srv: &http.Server{Handler: h}}
		go s.srv.Serve(ln)
		t.Cleanup(s.Close)
		return s
	}
	t.Fatalf("no free port from %d", nextPort)
	return nil
}

// Close stops the server. It is safe to call more than once.
func (s *loopbackServer) Close() { s.srv.Close() }

// Client returns nil, which the token sources read as "use the package's
// default HTTP stack": net/http on standard Go, the https package on TinyGo.
// That is the stack a real exchange goes through.
func (s *loopbackServer) Client() *http.Client { return nil }
