//go:build !windows

package broker

import (
	"errors"
	"net"
)

func authorizeNamedPipeClient(net.Conn, string) (bool, string, error) {
	return false, "", errors.New("named pipe caller authorization is only supported on Windows")
}
