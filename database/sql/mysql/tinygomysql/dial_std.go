// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at http://mozilla.org/MPL/2.0/.

//go:build !tinygo

package tinygomysql

import (
	"context"
	"net"
)

// PETITWEB: standard Go's dialers honor the context themselves; see
// dial_tinygo.go for why TinyGo needs more.
func dialContext(_ context.Context, _, _ string, dial func() (net.Conn, error)) (net.Conn, error) {
	return dial()
}
