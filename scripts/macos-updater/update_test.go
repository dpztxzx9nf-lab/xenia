package main

import (
	"archive/zip"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestDefaultRootUsesApplicationSupport(t *testing.T) {
	root, err := DefaultRoot()
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasSuffix(filepath.ToSlash(root), "Library/Application Support/Xenia/releases") {
		t.Fatalf("unexpected install root: %s", root)
	}
}

func TestSignedInstallLaunchAndRecovery(t *testing.T) {
	dir := t.TempDir()
	key := mustKey(t)
	engine, err := NewEngine(filepath.Join(dir, "releases"), &key.PublicKey)
	if err != nil {
		t.Fatal(err)
	}
	first := writeFixtureApp(t, dir, "one", 17)
	second := writeFixtureApp(t, dir, "two", 23)
	zip1 := zipApp(t, filepath.Join(dir, "one.zip"), first)
	zip2 := zipApp(t, filepath.Join(dir, "two.zip"), second)
	m1 := signRelease(t, key, 1, "11111111", zip1, filepath.Join(first, "Contents", "MacOS", "Xenia"))
	m2 := signRelease(t, key, 2, "22222222", zip2, filepath.Join(second, "Contents", "MacOS", "Xenia"))

	if engine.Current() != nil {
		t.Fatal("fresh install should have no game")
	}
	installed, err := engine.Install(m1, zip1)
	if err != nil {
		t.Fatal(err)
	}
	if installed.Release.Version != "11111111" {
		t.Fatalf("version %s", installed.Release.Version)
	}
	if code := launch(t, installed.Binary); code != 17 {
		t.Fatalf("initial signed app exit %d", code)
	}
	if filepath.Base(filepath.Dir(installed.App)) != "1-11111111" {
		t.Fatalf("install folder %s", installed.App)
	}

	tamper := append([]byte(nil), m2...)
	tamper[10] ^= 0x01
	if _, err := engine.Install(tamper, zip2); err == nil {
		t.Fatal("altered manifest should be refused")
	}
	rogue := mustKey(t)
	if _, err := engine.Install(signRelease(t, rogue, 2, "22222222", zip2, filepath.Join(second, "Contents", "MacOS", "Xenia")), zip2); err == nil {
		t.Fatal("wrong signing key should be refused")
	}
	if _, err := engine.Install(m2, zip1); err == nil {
		t.Fatal("wrong archive checksum should be refused")
	}
	traversal := zipNamed(t, filepath.Join(dir, "traversal.zip"), "../Xenia.app/Contents/MacOS/Xenia", []byte("nope"), 0o755)
	if _, err := engine.Install(signRelease(t, key, 2, "22222222", traversal, filepath.Join(second, "Contents", "MacOS", "Xenia")), traversal); err == nil {
		t.Fatal("signed traversal entry should be refused")
	}
	badBin := signReleaseHash(t, key, 2, "22222222", zip2, filepath.Join(second, "Contents", "MacOS", "Xenia"), strings.Repeat("0", 64))
	if _, err := engine.Install(badBin, zip2); err == nil {
		t.Fatal("wrong executable checksum should be refused")
	}
	if err := copyBounded(strings.NewReader("12345"), io.Discard, 10, nil); err == nil {
		t.Fatal("partial transfer should be refused")
	}
	if engine.Current() == nil || engine.Current().Release.Sequence != 1 {
		t.Fatal("failed updates must retain the last verified game")
	}
	if code := launch(t, engine.Current().Binary); code != 17 {
		t.Fatalf("retained game exit %d", code)
	}

	if err := os.Mkdir(filepath.Join(dir, "releases", ".incoming-interrupted"), 0o755); err != nil {
		t.Fatal(err)
	}
	if engine.Current().Release.Sequence != 1 {
		t.Fatal("interrupted staging folder should be ignored")
	}

	stable := engine.Current().Binary
	if _, err := engine.Install(m2, zip2); err != nil {
		t.Fatal(err)
	}
	if engine.Current().Release.Sequence != 2 {
		t.Fatal("launcher should select the new verified app")
	}
	if _, err := os.Stat(stable); err != nil {
		t.Fatal("previous verified version should be retained")
	}
	if _, err := engine.Install(m1, zip1); err == nil {
		t.Fatal("downgrade should be refused")
	}
	if _, err := engine.Install(m2, zip2); err == nil {
		t.Fatal("replayed release should be refused")
	}

	if err := os.WriteFile(engine.Current().Binary, []byte("corrupt"), 0o755); err != nil {
		t.Fatal(err)
	}
	if engine.Current() == nil || engine.Current().Release.Sequence != 1 {
		t.Fatal("corrupted update should fall back to last valid game")
	}
	if engine.HighestSignedSequence() != 2 {
		t.Fatal("corrupt update cannot lower signed high-water mark")
	}
	bogus := filepath.Join(dir, "releases", "999-ffffffff")
	if err := os.Mkdir(bogus, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(bogus, "release.manifest"), []byte("invalid"), 0o644); err != nil {
		t.Fatal(err)
	}
	if engine.Current().Release.Sequence != 1 {
		t.Fatal("malformed local manifest should be ignored")
	}
}

func TestOfflineFallbackUsesBootstrapThenInstalled(t *testing.T) {
	dir := t.TempDir()
	key := mustKey(t)
	engine, err := NewEngine(filepath.Join(dir, "releases"), &key.PublicKey)
	if err != nil {
		t.Fatal(err)
	}
	engine.skipNetwork = true
	app := writeFixtureApp(t, dir, "boot", 17)
	zipPath := zipApp(t, filepath.Join(dir, "boot.zip"), app)
	envelope := signRelease(t, key, 1, "11111111", zipPath, filepath.Join(app, "Contents", "MacOS", "Xenia"))
	exe := filepath.Join(dir, "Xenia.app", "Contents", "MacOS", "Xenia")
	resources := filepath.Join(dir, "Xenia.app", "Contents", "Resources")
	if err := os.MkdirAll(filepath.Dir(exe), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(resources, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(resources, "bootstrap.manifest"), envelope, 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(resources, "bootstrap.zip"), mustRead(t, zipPath), 0o644); err != nil {
		t.Fatal(err)
	}
	installed, err := applyUpdate(engine, exe)
	if err != nil {
		t.Fatal(err)
	}
	if installed.Release.Version != "11111111" {
		t.Fatalf("bootstrap version %s", installed.Release.Version)
	}
	again, err := applyUpdate(engine, exe)
	if err != nil {
		t.Fatal(err)
	}
	if again.Release.Sequence != 1 {
		t.Fatal("offline relaunch should keep the last verified version")
	}
}

func TestWindowsManifestRejected(t *testing.T) {
	key := mustKey(t)
	payload := []byte("XENIA-UPDATE-1\nsequence=1\nversion=11111111\ntree=aabbccdd\nzip_size=1\nzip_sha256=" + strings.Repeat("a", 64) + "\nexe_size=1\nexe_sha256=" + strings.Repeat("b", 64) + "\n")
	sum := sha256.Sum256(payload)
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatal(err)
	}
	envelope := []byte(base64.StdEncoding.EncodeToString(payload) + "\n" + base64.StdEncoding.EncodeToString(sig) + "\n")
	if _, err := VerifyRelease(envelope, &key.PublicKey); err == nil {
		t.Fatal("windows manifest must not verify as a macOS release")
	}
}

func TestProductionPublicKeyMatchesWindows(t *testing.T) {
	windows, err := os.ReadFile(filepath.Join("..", "windows-updater", "update-public-key.txt"))
	if err != nil {
		t.Fatal(err)
	}
	if string(windows) != string(embeddedPublicKey) {
		t.Fatal("macOS launcher public key differs from the Windows release key")
	}
	if _, err := ParsePublicKey(embeddedPublicKey); err != nil {
		t.Fatal(err)
	}
}

func launch(t *testing.T, binary string) int {
	t.Helper()
	cmd := exec.Command(binary)
	err := cmd.Run()
	if err == nil {
		return 0
	}
	if exit, ok := err.(*exec.ExitError); ok {
		return exit.ExitCode()
	}
	t.Fatal(err)
	return -1
}

func mustKey(t *testing.T) *rsa.PrivateKey {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	return key
}

func writeFixtureApp(t *testing.T, dir, name string, code int) string {
	t.Helper()
	app := filepath.Join(dir, name, "Xenia.app")
	binary := filepath.Join(app, "Contents", "MacOS", "Xenia")
	if err := os.MkdirAll(filepath.Dir(binary), 0o755); err != nil {
		t.Fatal(err)
	}
	script := "#!/bin/sh\nexit " + itoa(code) + "\n"
	if err := os.WriteFile(binary, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(app, "Contents", "Info.plist"), []byte("plist"), 0o644); err != nil {
		t.Fatal(err)
	}
	return app
}

func zipApp(t *testing.T, dest, app string) string {
	t.Helper()
	out, err := os.Create(dest)
	if err != nil {
		t.Fatal(err)
	}
	defer out.Close()
	zw := zip.NewWriter(out)
	err = filepath.Walk(app, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(filepath.Dir(app), path)
		if err != nil {
			return err
		}
		name := filepath.ToSlash(rel)
		if info.IsDir() {
			_, err := zw.Create(name + "/")
			return err
		}
		header, err := zip.FileInfoHeader(info)
		if err != nil {
			return err
		}
		header.Name = name
		header.Method = zip.Deflate
		w, err := zw.CreateHeader(header)
		if err != nil {
			return err
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		_, err = w.Write(data)
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	return dest
}

func zipNamed(t *testing.T, dest, name string, data []byte, mode os.FileMode) string {
	t.Helper()
	out, err := os.Create(dest)
	if err != nil {
		t.Fatal(err)
	}
	defer out.Close()
	zw := zip.NewWriter(out)
	header := &zip.FileHeader{Name: name, Method: zip.Deflate}
	header.SetMode(mode)
	w, err := zw.CreateHeader(header)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := w.Write(data); err != nil {
		t.Fatal(err)
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	return dest
}

func signRelease(t *testing.T, key *rsa.PrivateKey, seq int, version, zipPath, binPath string) []byte {
	t.Helper()
	return signReleaseHash(t, key, seq, version, zipPath, binPath, "")
}

func signReleaseHash(t *testing.T, key *rsa.PrivateKey, seq int, version, zipPath, binPath, override string) []byte {
	t.Helper()
	zipHash, zipSize := fileDigest(t, zipPath)
	binHash, binSize := fileDigest(t, binPath)
	if override != "" {
		binHash = override
	}
	payload := []byte("XENIA-MACOS-UPDATE-1\nsequence=" + itoa(seq) + "\nversion=" + version + "\ntree=aabbccdd\nzip_size=" + itoa64(zipSize) + "\nzip_sha256=" + zipHash + "\nbin_size=" + itoa64(binSize) + "\nbin_sha256=" + binHash + "\n")
	sum := sha256.Sum256(payload)
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatal(err)
	}
	return []byte(base64.StdEncoding.EncodeToString(payload) + "\n" + base64.StdEncoding.EncodeToString(sig) + "\n")
}

func fileDigest(t *testing.T, path string) (string, int64) {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:]), int64(len(data))
}

func mustRead(t *testing.T, path string) []byte {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return data
}

func itoa(n int) string { return itoa64(int64(n)) }

func itoa64(n int64) string {
	if n == 0 {
		return "0"
	}
	var buf [32]byte
	i := len(buf)
	neg := n < 0
	if neg {
		n = -n
	}
	for n > 0 {
		i--
		buf[i] = byte('0' + n%10)
		n /= 10
	}
	if neg {
		i--
		buf[i] = '-'
	}
	return string(buf[i:])
}
