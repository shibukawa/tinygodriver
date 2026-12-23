// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at http://mozilla.org/MPL/2.0/.

package tinygomysql

import (
	"context"
	"errors"
	"net"
	"testing"
	"time"
)

// PETITWEB: a canceled context ends a dial that would otherwise hang, on both
// compilers, with the error standard Go's dialer returns. See dial_tinygo.go.
func TestConnectorStopsDialingWhenCanceled(t *testing.T) {
	connector := newConnector(&Config{Net: "tcp", Addr: "1.1.1.1:1234"})
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(20*time.Millisecond, cancel)

	start := time.Now()
	_, err := connector.Connect(ctx)
	if elapsed := time.Since(start); elapsed > 5*time.Second {
		t.Fatalf("Connect returned after %v, want it to stop at cancellation", elapsed)
	}
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("errors.Is(%v, context.Canceled) = false", err)
	}
	var opErr *net.OpError
	if !errors.As(err, &opErr) || opErr.Op != "dial" {
		t.Fatalf("expected a dial *net.OpError, got %T: %v", err, err)
	}
}
