package netdev

import (
	"testing"
	"time"
)

// Closing a listener has to wake an Accept already blocked on it in another
// goroutine. Server.Close and Server.Shutdown close the listener and then wait
// for the Serve goroutine, so a close that does not reach the blocked call
// hangs them. On Linux a bare close(2) does not; see sysClose there.
func TestCloseWakesBlockedAccept(t *testing.T) {
	d := New()
	ln, err := d.Socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
	if err != nil {
		t.Fatalf("Socket: %v", err)
	}
	if err := d.Bind(ln, loopback(0)); err != nil {
		t.Fatalf("Bind: %v", err)
	}
	if err := d.Listen(ln, 1); err != nil {
		t.Fatalf("Listen: %v", err)
	}
	done := make(chan error, 1)
	go func() {
		_, _, err := d.Accept(ln)
		done <- err
	}()
	time.Sleep(100 * time.Millisecond) // let Accept reach the kernel
	if err := d.Close(ln); err != nil {
		t.Fatalf("Close: %v", err)
	}
	select {
	case err := <-done:
		if err == nil {
			t.Error("Accept on a closed listener returned no error")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Accept still blocked 5s after its listener was closed")
	}
}

// The same holds for a Recv with no deadline on a connection that is closed
// under it, which is how a server drops a client that never sends.
func TestCloseWakesBlockedRecv(t *testing.T) {
	d := New()
	ln, err := d.Socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
	if err != nil {
		t.Fatalf("Socket: %v", err)
	}
	defer d.Close(ln)
	if err := d.Bind(ln, loopback(0)); err != nil {
		t.Fatalf("Bind: %v", err)
	}
	if err := d.Listen(ln, 1); err != nil {
		t.Fatalf("Listen: %v", err)
	}
	laddr, err := d.LocalAddr(ln)
	if err != nil {
		t.Fatalf("LocalAddr: %v", err)
	}
	accepted := make(chan int, 1)
	go func() {
		nfd, _, err := d.Accept(ln)
		if err != nil {
			accepted <- -1
			return
		}
		accepted <- nfd
	}()
	client, err := d.Socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
	if err != nil {
		t.Fatalf("Socket: %v", err)
	}
	defer d.Close(client)
	if err := d.Connect(client, "", laddr); err != nil {
		t.Fatalf("Connect: %v", err)
	}
	conn := <-accepted
	if conn < 0 {
		t.Fatal("Accept failed")
	}

	done := make(chan struct{})
	go func() {
		var buf [16]byte
		d.Recv(conn, buf[:], 0, time.Time{})
		close(done)
	}()
	time.Sleep(100 * time.Millisecond) // let Recv reach the kernel
	if err := d.Close(conn); err != nil {
		t.Fatalf("Close: %v", err)
	}
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("Recv still blocked 5s after its connection was closed")
	}
}

// Writing to a peer that has closed must fail with an error, not end the
// process. The kernel raises SIGPIPE for it, and TinyGo installs no handler,
// so the default disposition would kill the test binary without a message.
// darwin turns it off per socket (SO_NOSIGPIPE), Linux per call (MSG_NOSIGNAL).
//
// A binary that inherits SIGPIPE as ignored cannot fail this way, and the
// GitHub runner starts its steps like that; tinygo test restores the default,
// which is how CI caught it in websocket's TestReadLimit.
func TestSendToClosedPeerFails(t *testing.T) {
	d := New()
	ln, err := d.Socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
	if err != nil {
		t.Fatalf("Socket: %v", err)
	}
	defer d.Close(ln)
	if err := d.Bind(ln, loopback(0)); err != nil {
		t.Fatalf("Bind: %v", err)
	}
	if err := d.Listen(ln, 1); err != nil {
		t.Fatalf("Listen: %v", err)
	}
	laddr, err := d.LocalAddr(ln)
	if err != nil {
		t.Fatalf("LocalAddr: %v", err)
	}
	accepted := make(chan int, 1)
	go func() {
		nfd, _, err := d.Accept(ln)
		if err != nil {
			accepted <- -1
			return
		}
		accepted <- nfd
	}()
	client, err := d.Socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
	if err != nil {
		t.Fatalf("Socket: %v", err)
	}
	defer d.Close(client)
	if err := d.Connect(client, "", laddr); err != nil {
		t.Fatalf("Connect: %v", err)
	}
	conn := <-accepted
	if conn < 0 {
		t.Fatal("Accept failed")
	}
	d.Close(conn)

	// The first writes can still succeed into the send buffer. The peer's RST
	// fails the next one, on Linux with ECONNRESET, and only the writes after
	// that fail with EPIPE, which is where SIGPIPE fires. So keep writing past
	// the first failure.
	buf := make([]byte, 64<<10)
	failures := 0
	deadline := time.Now().Add(5 * time.Second)
	for failures < 3 && time.Now().Before(deadline) {
		if _, err := d.Send(client, buf, 0, time.Time{}); err != nil {
			failures++
		}
		time.Sleep(10 * time.Millisecond)
	}
	if failures < 3 {
		t.Fatalf("Send to a closed peer failed %d times in 5s, want 3", failures)
	}
}
