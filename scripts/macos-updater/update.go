package main

import (
	"archive/zip"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/pem"
	"errors"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

const (
	baseURL       = "https://dl.thinkcore.io/xenia/godot/"
	manifestName  = "latest.macos.manifest"
	maxEnvelope   = 16384
	maxArchive    = 2147483648
	gameBinaryRel = "Xenia.app/Contents/MacOS/Xenia"
)

var (
	payloadPattern = regexp.MustCompile(`\AXENIA-MACOS-UPDATE-1\nsequence=([1-9][0-9]{0,17})\nversion=([a-f0-9]{8})\ntree=([a-f0-9]{8})\nzip_size=([1-9][0-9]{0,9})\nzip_sha256=([a-f0-9]{64})\nbin_size=([1-9][0-9]{0,9})\nbin_sha256=([a-f0-9]{64})\n\z`)
	folderPattern  = regexp.MustCompile(`\A[1-9][0-9]{0,17}-[a-f0-9]{8}\z`)
)

type Release struct {
	Sequence int64
	Version  string
	Tree     string
	ZipSize  int64
	ZipHash  string
	BinSize  int64
	BinHash  string
	Envelope []byte
}

func (r Release) Folder() string {
	return strconv.FormatInt(r.Sequence, 10) + "-" + r.Version
}

func (r Release) ArchiveName() string {
	return "Xenia-Game-macOS-" + r.Version + "-" + r.Tree + ".zip"
}

type Installed struct {
	Release Release
	App     string
	Binary  string
}

type Engine struct {
	root        string
	publicKey   *rsa.PublicKey
	client      *http.Client
	skipNetwork bool
}

func ParsePublicKey(pemBytes []byte) (*rsa.PublicKey, error) {
	block, _ := pem.Decode(pemBytes)
	if block == nil {
		return nil, errors.New("invalid public key")
	}
	parsed, err := x509.ParsePKIXPublicKey(block.Bytes)
	if err != nil {
		return nil, err
	}
	key, ok := parsed.(*rsa.PublicKey)
	if !ok || key.N.BitLen() < 2048 {
		return nil, errors.New("invalid public key")
	}
	return key, nil
}

func VerifyRelease(envelope []byte, publicKey *rsa.PublicKey) (Release, error) {
	if len(envelope) == 0 || len(envelope) > maxEnvelope {
		return Release{}, errors.New("manifest too large")
	}
	parts := strings.Split(string(envelope), "\n")
	if len(parts) != 3 || parts[2] != "" {
		return Release{}, errors.New("invalid envelope")
	}
	payload, err := base64.StdEncoding.DecodeString(parts[0])
	if err != nil {
		return Release{}, errors.New("invalid envelope")
	}
	signature, err := base64.StdEncoding.DecodeString(parts[1])
	if err != nil {
		return Release{}, errors.New("invalid envelope")
	}
	sum := sha256.Sum256(payload)
	if err := rsa.VerifyPKCS1v15(publicKey, crypto.SHA256, sum[:], signature); err != nil {
		return Release{}, errors.New("update signature invalid")
	}
	match := payloadPattern.FindSubmatch(payload)
	if match == nil {
		return Release{}, errors.New("invalid manifest fields")
	}
	release := Release{
		Sequence: mustInt(match[1]),
		Version:  string(match[2]),
		Tree:     string(match[3]),
		ZipSize:  mustInt(match[4]),
		ZipHash:  string(match[5]),
		BinSize:  mustInt(match[6]),
		BinHash:  string(match[7]),
		Envelope: append([]byte(nil), envelope...),
	}
	if release.ZipSize > maxArchive || release.BinSize > maxArchive {
		return Release{}, errors.New("update exceeds size cap")
	}
	return release, nil
}

func mustInt(raw []byte) int64 {
	n, _ := strconv.ParseInt(string(raw), 10, 64)
	return n
}

func NewEngine(root string, publicKey *rsa.PublicKey) (*Engine, error) {
	abs, err := filepath.Abs(root)
	if err != nil {
		return nil, err
	}
	if err := os.MkdirAll(abs, 0o755); err != nil {
		return nil, err
	}
	if err := rejectSymlink(abs); err != nil {
		return nil, err
	}
	return &Engine{
		root:      abs,
		publicKey: publicKey,
		client:    pinnedClient(),
	}, nil
}

func DefaultRoot() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(home, "Library", "Application Support", "Xenia", "releases"), nil
}

func pinnedClient() *http.Client {
	return &http.Client{
		Timeout: 30 * time.Second,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			return errors.New("redirect refused")
		},
	}
}

func rejectSymlink(path string) error {
	info, err := os.Lstat(path)
	if err != nil {
		return err
	}
	if info.Mode()&os.ModeSymlink != 0 {
		return errors.New("symlink not allowed")
	}
	return nil
}

func hashFile(path string) (string, int64, error) {
	if err := rejectSymlink(path); err != nil {
		return "", 0, err
	}
	f, err := os.Open(path)
	if err != nil {
		return "", 0, err
	}
	defer f.Close()
	h := sha256.New()
	n, err := io.Copy(h, f)
	if err != nil {
		return "", 0, err
	}
	return hex.EncodeToString(h.Sum(nil)), n, nil
}

func matches(path string, size int64, hash string) bool {
	got, n, err := hashFile(path)
	return err == nil && n == size && got == hash
}

func (e *Engine) candidates(verifyBin bool) []Installed {
	entries, err := os.ReadDir(e.root)
	if err != nil {
		return nil
	}
	var found []Installed
	for _, entry := range entries {
		name := entry.Name()
		if !folderPattern.MatchString(name) {
			continue
		}
		dir := filepath.Join(e.root, name)
		installed, err := e.readInstalled(dir, verifyBin)
		if err == nil {
			found = append(found, installed)
		}
	}
	return found
}

func (e *Engine) readInstalled(dir string, verifyBin bool) (Installed, error) {
	if err := rejectSymlink(dir); err != nil {
		return Installed{}, err
	}
	record := filepath.Join(dir, "release.manifest")
	info, err := os.Lstat(record)
	if err != nil {
		return Installed{}, err
	}
	if info.Mode()&os.ModeSymlink != 0 || info.Size() > maxEnvelope {
		return Installed{}, errors.New("invalid local manifest")
	}
	envelope, err := os.ReadFile(record)
	if err != nil {
		return Installed{}, err
	}
	release, err := VerifyRelease(envelope, e.publicKey)
	if err != nil {
		return Installed{}, err
	}
	if release.Folder() != filepath.Base(dir) {
		return Installed{}, errors.New("folder mismatch")
	}
	app := filepath.Join(dir, "Xenia.app")
	binary := filepath.Join(dir, filepath.FromSlash(gameBinaryRel))
	if verifyBin && !matches(binary, release.BinSize, release.BinHash) {
		return Installed{}, errors.New("installed binary mismatch")
	}
	return Installed{Release: release, App: app, Binary: binary}, nil
}

func (e *Engine) Current() *Installed {
	var best *Installed
	for _, candidate := range e.candidates(true) {
		c := candidate
		if best == nil || c.Release.Sequence > best.Release.Sequence {
			best = &c
		}
	}
	return best
}

func (e *Engine) HighestSignedSequence() int64 {
	var highest int64
	for _, candidate := range e.candidates(false) {
		if candidate.Release.Sequence > highest {
			highest = candidate.Release.Sequence
		}
	}
	return highest
}

func (e *Engine) PruneOlderVerifiedVersions() {
	found := e.candidates(true)
	if len(found) < 3 {
		return
	}
	for i := 0; i < len(found); i++ {
		for j := i + 1; j < len(found); j++ {
			if found[j].Release.Sequence > found[i].Release.Sequence {
				found[i], found[j] = found[j], found[i]
			}
		}
	}
	for _, old := range found[2:] {
		dir := filepath.Dir(old.App)
		if err := rejectSymlink(dir); err != nil {
			continue
		}
		_ = os.RemoveAll(dir)
	}
}

func copyBounded(src io.Reader, dst io.Writer, expected int64, progress func(done, total int64)) error {
	buf := make([]byte, 65536)
	var total int64
	for {
		n, err := src.Read(buf)
		if n > 0 {
			total += int64(n)
			if total > expected {
				return errors.New("transfer exceeded expected size")
			}
			if _, werr := dst.Write(buf[:n]); werr != nil {
				return werr
			}
			if progress != nil {
				progress(total, expected)
			}
		}
		if err == io.EOF {
			break
		}
		if err != nil {
			return err
		}
	}
	if total != expected {
		return errors.New("transfer incomplete")
	}
	return nil
}

func safeZipName(name string) (string, error) {
	cleaned := pathCleanZip(name)
	if cleaned == "" || strings.HasPrefix(cleaned, "../") || strings.Contains(cleaned, "/../") || filepath.IsAbs(cleaned) {
		return "", errors.New("unexpected archive contents")
	}
	if cleaned != "Xenia.app" && !strings.HasPrefix(cleaned, "Xenia.app/") {
		if strings.HasPrefix(cleaned, "__MACOSX/") || cleaned == "__MACOSX" {
			return "", nil
		}
		return "", errors.New("unexpected archive contents")
	}
	return cleaned, nil
}

func pathCleanZip(name string) string {
	name = strings.ReplaceAll(name, "\\", "/")
	name = strings.TrimPrefix(name, "./")
	return pathClean(name)
}

func pathClean(name string) string {
	parts := strings.Split(name, "/")
	var out []string
	for _, part := range parts {
		if part == "" || part == "." {
			continue
		}
		if part == ".." {
			if len(out) == 0 {
				return "../" + name
			}
			out = out[:len(out)-1]
			continue
		}
		out = append(out, part)
	}
	return strings.Join(out, "/")
}

func extractApp(zipPath, dest string, release Release) error {
	reader, err := zip.OpenReader(zipPath)
	if err != nil {
		return err
	}
	defer reader.Close()
	var sawBinary bool
	for _, entry := range reader.File {
		name, err := safeZipName(entry.Name)
		if err != nil {
			return err
		}
		if name == "" {
			continue
		}
		if entry.FileInfo().Mode()&os.ModeSymlink != 0 {
			return errors.New("symlink not allowed")
		}
		target := filepath.Join(dest, filepath.FromSlash(name))
		if !strings.HasPrefix(target, dest+string(os.PathSeparator)) && target != dest {
			return errors.New("unexpected archive contents")
		}
		if entry.FileInfo().IsDir() || strings.HasSuffix(entry.Name, "/") {
			if err := os.MkdirAll(target, 0o755); err != nil {
				return err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		src, err := entry.Open()
		if err != nil {
			return err
		}
		mode := entry.Mode()
		if mode == 0 {
			mode = 0o644
		}
		if name == gameBinaryRel {
			mode |= 0o755
			sawBinary = true
		}
		dst, err := os.OpenFile(target, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode.Perm())
		if err != nil {
			src.Close()
			return err
		}
		_, copyErr := io.Copy(dst, src)
		closeErr := dst.Close()
		src.Close()
		if copyErr != nil {
			return copyErr
		}
		if closeErr != nil {
			return closeErr
		}
	}
	if !sawBinary {
		return errors.New("game binary missing")
	}
	binary := filepath.Join(dest, filepath.FromSlash(gameBinaryRel))
	if err := os.Chmod(binary, 0o755); err != nil {
		return err
	}
	if !matches(binary, release.BinSize, release.BinHash) {
		return errors.New("executable checksum mismatch")
	}
	return nil
}

func (e *Engine) Install(signedEnvelope []byte, localZip string) (Installed, error) {
	release, err := VerifyRelease(signedEnvelope, e.publicKey)
	if err != nil {
		return Installed{}, err
	}
	if release.Sequence <= e.HighestSignedSequence() {
		return Installed{}, errors.New("replay or downgrade refused")
	}
	if !matches(localZip, release.ZipSize, release.ZipHash) {
		return Installed{}, errors.New("archive checksum or length mismatch")
	}
	stage, err := os.MkdirTemp(e.root, ".incoming-")
	if err != nil {
		return Installed{}, err
	}
	defer os.RemoveAll(stage)
	if err := extractApp(localZip, stage, release); err != nil {
		return Installed{}, err
	}
	if err := os.WriteFile(filepath.Join(stage, "release.manifest"), signedEnvelope, 0o644); err != nil {
		return Installed{}, err
	}
	dest := filepath.Join(e.root, release.Folder())
	if err := os.Rename(stage, dest); err != nil {
		return Installed{}, err
	}
	return Installed{
		Release: release,
		App:     filepath.Join(dest, "Xenia.app"),
		Binary:  filepath.Join(dest, filepath.FromSlash(gameBinaryRel)),
	}, nil
}

func allowedURL(raw string) (*url.URL, error) {
	uri, err := url.Parse(raw)
	if err != nil {
		return nil, err
	}
	if uri.Scheme != "https" || uri.Host != "dl.thinkcore.io" || uri.Port() != "" && uri.Port() != "443" {
		return nil, errors.New("unexpected update origin")
	}
	if !strings.HasPrefix(uri.Path, "/xenia/godot/") {
		return nil, errors.New("unexpected update origin")
	}
	return uri, nil
}

func (e *Engine) get(raw string, limit int64) ([]byte, error) {
	uri, err := allowedURL(raw)
	if err != nil {
		return nil, err
	}
	req, err := http.NewRequest(http.MethodGet, uri.String(), nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "XeniaLauncher/1")
	resp, err := e.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, errors.New("update unavailable")
	}
	return io.ReadAll(io.LimitReader(resp.Body, limit+1))
}

func (e *Engine) FetchManifest() ([]byte, error) {
	body, err := e.get(baseURL+manifestName, maxEnvelope)
	if err != nil {
		return nil, err
	}
	if int64(len(body)) > maxEnvelope {
		return nil, errors.New("manifest too large")
	}
	if _, err := VerifyRelease(body, e.publicKey); err != nil {
		return nil, err
	}
	return body, nil
}

func (e *Engine) FetchAndInstall(envelope []byte, progress func(done, total int64)) (Installed, error) {
	release, err := VerifyRelease(envelope, e.publicKey)
	if err != nil {
		return Installed{}, err
	}
	if release.Sequence <= e.HighestSignedSequence() {
		current := e.Current()
		if current == nil {
			return Installed{}, errors.New("no verified game installed")
		}
		return *current, nil
	}
	tmp, err := os.CreateTemp(e.root, ".download-*.zip")
	if err != nil {
		return Installed{}, err
	}
	tmpName := tmp.Name()
	defer os.Remove(tmpName)
	uri, err := allowedURL(baseURL + release.ArchiveName())
	if err != nil {
		tmp.Close()
		return Installed{}, err
	}
	req, err := http.NewRequest(http.MethodGet, uri.String(), nil)
	if err != nil {
		tmp.Close()
		return Installed{}, err
	}
	req.Header.Set("User-Agent", "XeniaLauncher/1")
	client := &http.Client{
		Timeout: 10 * time.Minute,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			return errors.New("redirect refused")
		},
	}
	resp, err := client.Do(req)
	if err != nil {
		tmp.Close()
		return Installed{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		tmp.Close()
		return Installed{}, errors.New("update unavailable")
	}
	if resp.ContentLength >= 0 && resp.ContentLength != release.ZipSize {
		tmp.Close()
		return Installed{}, errors.New("wrong archive size")
	}
	if err := copyBounded(resp.Body, tmp, release.ZipSize, progress); err != nil {
		tmp.Close()
		return Installed{}, err
	}
	if err := tmp.Close(); err != nil {
		return Installed{}, err
	}
	return e.Install(envelope, tmpName)
}

func bootstrapPaths(exe string) (manifest, zipPath string) {
	macosDir := filepath.Dir(exe)
	resources := filepath.Join(filepath.Dir(macosDir), "Resources")
	return filepath.Join(resources, "bootstrap.manifest"), filepath.Join(resources, "bootstrap.zip")
}

func applyUpdate(engine *Engine, exe string) (*Installed, error) {
	current := engine.Current()
	manifestPath, zipPath := bootstrapPaths(exe)
	if info, err := os.Lstat(manifestPath); err == nil && info.Size() <= maxEnvelope {
		if _, zipErr := os.Lstat(zipPath); zipErr == nil {
			envelope, readErr := os.ReadFile(manifestPath)
			if readErr == nil {
				release, verifyErr := VerifyRelease(envelope, engine.publicKey)
				if verifyErr == nil && release.Sequence > engine.HighestSignedSequence() {
					if installed, installErr := engine.Install(envelope, zipPath); installErr == nil {
						current = &installed
					} else if current == nil {
						return nil, installErr
					}
				} else if current == nil && verifyErr != nil {
					return nil, verifyErr
				}
			} else if current == nil {
				return nil, readErr
			}
		}
	}
	if engine.skipNetwork {
		if current == nil {
			return nil, errors.New("no verified game installed")
		}
		return current, nil
	}
	envelope, err := engine.FetchManifest()
	if err != nil {
		if current == nil {
			return nil, err
		}
		return current, nil
	}
	latest, err := VerifyRelease(envelope, engine.publicKey)
	if err != nil {
		if current == nil {
			return nil, err
		}
		return current, nil
	}
	if latest.Sequence > engine.HighestSignedSequence() {
		installed, installErr := engine.FetchAndInstall(envelope, nil)
		if installErr != nil {
			if current == nil {
				return nil, installErr
			}
			return current, nil
		}
		current = &installed
	}
	if current == nil {
		return nil, errors.New("no verified game installed")
	}
	return current, nil
}
