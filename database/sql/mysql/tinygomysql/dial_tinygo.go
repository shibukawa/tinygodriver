// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at http://mozilla.org/MPL/2.0/.

//go:build tinygo

package tinygomysql

import (
	"context"
	"net"
	"os"
)

// PETITWEB: TinyGo's net.Dialer.DialContext ignores both Timeout and the
// context ("TINYGO: Ignoring context" in its net/dial.go), and https.DialPlain
// checks the context only before it starts. Either way a dial to a host that
// never answers blocks until the OS gives up, about 75 seconds, whatever the
// DSN's timeout= says.
//
// dialContext runs the dial on its own goroutine and returns when the context
// ends, with the error standard Go's dialer gives: a *net.OpError whose Err is
// "i/o timeout" for a deadline and "operation was canceled" otherwise. The
// abandoned dial keeps its goroutine until the OS ends it, and closes any
// connection it eventually makes.
func dialContext(ctx context.Context, network, addr string, dial func() (net.Conn, error)) (net.Conn, error) {
	if ctx.Done() == nil {
		return dial()
	}
	if err := ctx.Err(); err != nil {
		return nil, dialError(network, addr, err)
	}
	type result struct {
		conn net.Conn
		err  error
	}
	done := make(chan result, 1)
	go func() {
		conn, err := dial()
		done <- result{conn, err}
	}()
	select {
	case r := <-done:
		return r.conn, r.err
	case <-ctx.Done():
		go func() {
			if r := <-done; r.conn != nil {
				r.conn.Close()
			}
		}()
		return nil, dialError(network, addr, ctx.Err())
	}
}

func dialError(network, addr string, err error) error {
	if err == context.DeadlineExceeded {
		err = os.ErrDeadlineExceeded // "i/o timeout", as standard Go reports it
	} else if err == context.Canceled {
		err = errDialCanceled
	}
	var raddr net.Addr
	if a, rerr := net.ResolveTCPAddr("tcp", addr); rerr == nil {
		raddr = a
	}
	return &net.OpError{Op: "dial", Net: network, Addr: raddr, Err: err}
}

type dialCanceledError struct{}

func (dialCanceledError) Error() string        { return "operation was canceled" }
func (dialCanceledError) Is(target error) bool { return target == context.Canceled }

var errDialCanceled error = dialCanceledError{}
