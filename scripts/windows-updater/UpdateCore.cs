using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace XeniaUpdates {
    // A signed, byte-exact payload. Never trust a filename, URL or path supplied by a server.
    internal sealed class Release {
        internal long Sequence, ZipSize, ExeSize;
        internal string Version, Tree, ZipHash, ExeHash;
        internal byte[] Envelope;
        internal string Folder { get { return Sequence.ToString(CultureInfo.InvariantCulture) + "-" + Version; } }
        internal string ArchiveName { get { return "Xenia-Game-" + Version + "-" + Tree + ".zip"; } }
        internal static Release Verify(byte[] envelope, string publicKey) {
            if (envelope == null || envelope.Length > 16384) throw new InvalidDataException("Manifest too large");
            string[] parts = Encoding.ASCII.GetString(envelope).Split('\n');
            if (parts.Length != 3 || parts[2] != "") throw new InvalidDataException("Invalid envelope");
            byte[] payload = Convert.FromBase64String(parts[0]);
            byte[] signature = Convert.FromBase64String(parts[1]);
            using (var rsa = new RSACryptoServiceProvider()) {
                rsa.PersistKeyInCsp = false;
                rsa.FromXmlString(publicKey);
                if (rsa.KeySize < 2048 || !rsa.VerifyData(payload, CryptoConfig.MapNameToOID("SHA256"), signature))
                    throw new CryptographicException("Update signature invalid");
            }
            string text = Encoding.ASCII.GetString(payload);
            var m = Regex.Match(text, @"\AXENIA-UPDATE-1\nsequence=([1-9][0-9]{0,17})\nversion=([a-f0-9]{8})\ntree=([a-f0-9]{8})\nzip_size=([1-9][0-9]{0,9})\nzip_sha256=([a-f0-9]{64})\nexe_size=([1-9][0-9]{0,9})\nexe_sha256=([a-f0-9]{64})\n\z", RegexOptions.CultureInvariant);
            if (!m.Success) throw new InvalidDataException("Invalid manifest fields");
            var r = new Release { Sequence = long.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture), Version = m.Groups[2].Value, Tree = m.Groups[3].Value, ZipSize = long.Parse(m.Groups[4].Value, CultureInfo.InvariantCulture), ZipHash = m.Groups[5].Value, ExeSize = long.Parse(m.Groups[6].Value, CultureInfo.InvariantCulture), ExeHash = m.Groups[7].Value, Envelope = envelope };
            if (r.ZipSize > 2147483648L || r.ExeSize > 2147483648L) throw new InvalidDataException("Update exceeds size cap");
            return r;
        }
    }
    internal sealed class Installed {
        internal Release Release; internal string Exe;
    }
    internal sealed class Engine {
        internal const string BaseUrl = "https://dl.thinkcore.io/xenia/godot/";
        readonly string root, publicKey;
        internal Engine(string rootPath, string key) {
            root = Path.GetFullPath(rootPath); publicKey = key;
            Directory.CreateDirectory(root); RejectReparse(root);
        }
        static void RejectReparse(string path) {
            if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0) throw new IOException("Reparse point not allowed");
        }
        internal static string Hash(string path) { using (var f = File.OpenRead(path)) using (var sha = SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant(); }
        static bool Matches(string path, long length, string hash) {
            if (!File.Exists(path)) return false;
            RejectReparse(path);
            return new FileInfo(path).Length == length && Hash(path) == hash;
        }
        IEnumerable<Installed> Candidates(bool verifyExe) {
            foreach (string dir in Directory.GetDirectories(root)) {
                if (!Regex.IsMatch(Path.GetFileName(dir), @"\A[1-9][0-9]{0,17}-[a-f0-9]{8}\z")) continue;
                Installed candidate = null;
                try {
                    RejectReparse(dir);
                    string record = Path.Combine(dir, "release.manifest"); RejectReparse(record);
                    if (new FileInfo(record).Length > 16384) continue;
                    Release release = Release.Verify(File.ReadAllBytes(record), publicKey);
                    if (release.Folder != Path.GetFileName(dir)) continue;
                    string exe = Path.Combine(dir, "Xenia.exe");
                    if (!verifyExe || Matches(exe, release.ExeSize, release.ExeHash)) candidate = new Installed { Release = release, Exe = exe };
                } catch (IOException) {} catch (InvalidDataException) {} catch (CryptographicException) {} catch (FormatException) {} catch (UnauthorizedAccessException) {}
                if (candidate != null) yield return candidate;
            }
        }
        internal Installed Current() { return Candidates(true).OrderByDescending(c => c.Release.Sequence).FirstOrDefault(); }
        internal void PruneOlderVerifiedVersions() {
            foreach (Installed old in Candidates(true).OrderByDescending(c => c.Release.Sequence).Skip(2).ToArray()) {
                string folder = Path.GetDirectoryName(old.Exe);
                try {
                    RejectReparse(folder);
                    string record = Path.Combine(folder, "release.manifest");
                    if (Directory.GetFileSystemEntries(folder).Length != 2) continue;
                    RejectReparse(old.Exe); RejectReparse(record);
                    // Exact signed game files only; never recursively delete arbitrary content.
                    File.Delete(old.Exe); File.Delete(record); Directory.Delete(folder, false);
                } catch (IOException) {} catch (UnauthorizedAccessException) {}
            }
        }
        internal long HighestSignedSequence() { return Candidates(false).Select(c => c.Release.Sequence).DefaultIfEmpty(0).Max(); }
        internal Installed Install(byte[] signedEnvelope, string localZip) {
            Release release = Release.Verify(signedEnvelope, publicKey);
            long highest = HighestSignedSequence();
            if (release.Sequence <= highest) throw new InvalidDataException("Replay or downgrade refused");
            if (!Matches(localZip, release.ZipSize, release.ZipHash)) throw new InvalidDataException("Archive checksum or length mismatch");
            string stage = Path.Combine(root, ".incoming-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(stage);
            string dest = Path.Combine(root, release.Folder);
            try {
                using (var stream = File.OpenRead(localZip)) using (var archive = new ZipArchive(stream, ZipArchiveMode.Read)) {
                    if (archive.Entries.Count != 1 || archive.Entries[0].FullName != "Xenia.exe" || archive.Entries[0].Length != release.ExeSize)
                        throw new InvalidDataException("Unexpected archive contents");
                    var entry = archive.Entries[0];
                    using (var src = entry.Open()) using (var dst = new FileStream(Path.Combine(stage, "Xenia.exe"), FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                        CopyBounded(src, dst, release.ExeSize); dst.Flush(true);
                    }
                }
                string exe = Path.Combine(stage, "Xenia.exe");
                if (!Matches(exe, release.ExeSize, release.ExeHash)) throw new InvalidDataException("Executable checksum mismatch");
                using (var record = new FileStream(Path.Combine(stage, "release.manifest"), FileMode.CreateNew, FileAccess.Write, FileShare.None)) { record.Write(signedEnvelope, 0, signedEnvelope.Length); record.Flush(true); }
                // Only a complete, verified version is made visible to the launcher. Old game is untouched.
                Directory.Move(stage, dest);
                return new Installed { Release = release, Exe = Path.Combine(dest, "Xenia.exe") };
            } finally {
                // Delete only our private temporary directory/files, not any user path or live build.
                if (Directory.Exists(stage)) {
                    foreach (string leaf in new [] { "Xenia.exe", "release.manifest" }) { string p = Path.Combine(stage, leaf); if (File.Exists(p)) File.Delete(p); }
                    Directory.Delete(stage, false);
                }
            }
        }
        internal static void CopyBounded(Stream src, Stream dst, long expected, Action<long, long> progress = null) {
            byte[] buffer = new byte[65536]; long total = 0; int read;
            while ((read = src.Read(buffer, 0, buffer.Length)) > 0) { total += read; if (total > expected) throw new InvalidDataException("Transfer exceeded expected size"); dst.Write(buffer, 0, read); if (progress != null) progress(total, expected); }
            if (total != expected) throw new InvalidDataException("Transfer incomplete");
        }
        static HttpWebResponse Request(string url) {
            var uri = new Uri(url);
            if (uri.Scheme != "https" || uri.Host != "dl.thinkcore.io" || uri.Port != 443 || !uri.AbsolutePath.StartsWith("/xenia/godot/", StringComparison.Ordinal)) throw new InvalidDataException("Unexpected update origin");
            var req = (HttpWebRequest)WebRequest.Create(uri);
            req.AllowAutoRedirect = false; req.Timeout = 5000; req.ReadWriteTimeout = 15000; req.UserAgent = "XeniaLauncher/1";
            var response = (HttpWebResponse)req.GetResponse();
            if (response.StatusCode != HttpStatusCode.OK) { response.Dispose(); throw new IOException("Update unavailable"); }
            return response;
        }
        internal byte[] FetchManifest() {
            using (var response = Request(BaseUrl + "latest.windows.manifest")) using (var input = response.GetResponseStream()) using (var buffer = new MemoryStream()) {
                byte[] chunk = new byte[4096]; int read;
                while ((read = input.Read(chunk, 0, chunk.Length)) > 0) { if (buffer.Length + read > 16384) throw new InvalidDataException("Manifest too large"); buffer.Write(chunk, 0, read); }
                byte[] envelope = buffer.ToArray(); Release.Verify(envelope, publicKey); return envelope;
            }
        }
        internal Installed FetchAndInstall(byte[] envelope, Action<long, long> progress = null) {
            Release release = Release.Verify(envelope, publicKey);
            if (release.Sequence <= HighestSignedSequence()) return Current();
            string temporary = Path.Combine(root, ".download-" + Guid.NewGuid().ToString("N") + ".zip");
            try {
                using (var response = Request(BaseUrl + release.ArchiveName)) using (var input = response.GetResponseStream()) using (var output = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                    if (response.ContentLength >= 0 && response.ContentLength != release.ZipSize) throw new InvalidDataException("Wrong archive size");
                    CopyBounded(input, output, release.ZipSize, progress); output.Flush(true);
                }
                return Install(envelope, temporary);
            } finally { if (File.Exists(temporary)) File.Delete(temporary); }
        }
    }
}
