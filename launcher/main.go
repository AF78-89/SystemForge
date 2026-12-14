package main

import (
	"embed"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"unsafe"
)

//go:embed payload/*
var payload embed.FS
var version = "0.6.1"
var repo = ""

func fail(e error) {
	s, _ := syscall.UTF16PtrFromString(e.Error())
	t, _ := syscall.UTF16PtrFromString("SystemForge")
	syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(s)), uintptr(unsafe.Pointer(t)), 16)
}
func run() error {
	base, e := os.UserCacheDir()
	if e != nil {
		return e
	}
	dir, e := os.MkdirTemp(base, "SystemForge-"+version+"-")
	if e != nil {
		return e
	}
	defer os.RemoveAll(dir)
	files, e := payload.ReadDir("payload")
	if e != nil {
		return e
	}
	for _, f := range files {
		b, e := payload.ReadFile("payload/" + f.Name())
		if e != nil {
			return e
		}
		if e = os.WriteFile(filepath.Join(dir, f.Name()), b, 0600); e != nil {
			return e
		}
	}
	exe, e := os.Executable()
	if e != nil {
		return e
	}
	ps := filepath.Join(os.Getenv("SystemRoot"), "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
	cmd := exec.Command(ps, "-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File", filepath.Join(dir, "SystemForge.ps1"))
	cmd.Env = append(os.Environ(), "SF_EXE="+exe, "SF_REPO="+repo, "SF_VERSION="+version, fmt.Sprintf("SF_PID=%d", os.Getpid()))
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true}
	return cmd.Run()
}
func main() {
	if e := run(); e != nil {
		fail(e)
	}
}
