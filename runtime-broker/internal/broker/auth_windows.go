//go:build windows

package broker

import (
	"errors"
	"net"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"
)

var advapi32 = windows.NewLazySystemDLL("advapi32.dll")
var impersonateNamedPipeClient = advapi32.NewProc("ImpersonateNamedPipeClient")
var revertToSelf = advapi32.NewProc("RevertToSelf")

func authorizeNamedPipeClient(conn net.Conn, allowedGroup string) (bool, string, error) {
	handleProvider, ok := conn.(interface{ Fd() uintptr })
	if !ok {
		return false, "", errors.New("named pipe handle is unavailable")
	}
	handle := handleProvider.Fd()
	if handle == 0 || handle == ^uintptr(0) {
		return false, "", errors.New("named pipe handle is invalid")
	}

	impersonated, _, callErr := impersonateNamedPipeClient.Call(handle)
	if impersonated == 0 {
		return false, "", callErr
	}
	defer revertToSelf.Call()

	var token windows.Token
	if err := windows.OpenThreadToken(windows.CurrentThread(), windows.TOKEN_QUERY, false, &token); err != nil {
		return false, "", err
	}
	defer token.Close()

	tokenUser, err := token.GetTokenUser()
	if err != nil {
		return false, "", err
	}
	username, domain, use, err := tokenUser.User.Sid.LookupAccount("")
	if err != nil {
		return false, "", err
	}
	_ = use
	identity := strings.TrimSpace(domain + `\` + username)

	administratorSid, err := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	if err != nil {
		return false, "", err
	}

	allowedSid, err := lookupAccountSid(allowedGroup)
	if err != nil {
		return false, "", err
	}

	groups, err := token.GetTokenGroups()
	if err != nil {
		return false, "", err
	}
	for _, group := range groups.AllGroups() {
		if group.Sid.Equals(administratorSid) || group.Sid.Equals(allowedSid) {
			return true, identity, nil
		}
	}
	return false, identity, nil
}

func lookupAccountSid(accountName string) (*windows.SID, error) {
	name, err := windows.UTF16PtrFromString(accountName)
	if err != nil {
		return nil, err
	}
	var sidSize uint32
	var domainSize uint32
	err = windows.LookupAccountName(nil, name, nil, &sidSize, nil, &domainSize, nil)
	if err == nil && sidSize == 0 {
		return nil, errors.New("SID lookup returned an empty SID")
	}

	sid := (*windows.SID)(unsafe.Pointer(new(byte)))
	_ = sid
	buffer := make([]byte, sidSize)
	domain := make([]uint16, domainSize)
	sidPointer := (*windows.SID)(unsafe.Pointer(&buffer[0]))
	if err := windows.LookupAccountName(nil, name, sidPointer, &sidSize, &domain[0], &domainSize, nil); err != nil {
		return nil, err
	}
	return sidPointer, nil
}
