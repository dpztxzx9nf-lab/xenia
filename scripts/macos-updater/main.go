package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"syscall"
)

func main() {
	if err := run(); err != nil {
		fail(err)
		os.Exit(1)
	}
}

func run() error {
	publicKey, err := ParsePublicKey(embeddedPublicKey)
	if err != nil {
		return err
	}
	root, err := DefaultRoot()
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(root), 0o755); err != nil {
		return err
	}
	lockPath := filepath.Join(filepath.Dir(root), "launcher.lock")
	lock, err := os.OpenFile(lockPath, os.O_CREATE|os.O_RDWR, 0o644)
	if err != nil {
		return err
	}
	defer lock.Close()
	if err := syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		return fmt.Errorf("Xenia is already running")
	}
	defer syscall.Flock(int(lock.Fd()), syscall.LOCK_UN)

	engine, err := NewEngine(root, publicKey)
	if err != nil {
		return err
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	exe, err = filepath.EvalSymlinks(exe)
	if err != nil {
		return err
	}
	installed, err := applyUpdate(engine, exe)
	if err != nil {
		return err
	}
	cmd := exec.Command(installed.Binary)
	cmd.Dir = filepath.Dir(installed.Binary)
	cmd.Stdin = os.Stdin
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return err
	}
	engine.PruneOlderVerifiedVersions()
	return nil
}

func fail(err error) {
	message := "Xenia couldn't start. Please try reopening the official download."
	if err != nil && err.Error() == "Xenia is already running" {
		message = "Xenia is already running."
	}
	fmt.Fprintln(os.Stderr, message)
	if runtime.GOOS == "darwin" {
		script := `display dialog "` + message + `" with title "Xenia" buttons {"OK"} default button 1`
		_ = exec.Command("osascript", "-e", script).Run()
	}
}
