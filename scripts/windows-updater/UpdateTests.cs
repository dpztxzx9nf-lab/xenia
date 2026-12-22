using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using XeniaUpdates;

internal static class UpdateTests {
    static int count;
    static void Check(bool pass, string name) { if (!pass) throw new Exception("FAIL " + name); Console.WriteLine("PASS " + name); count++; }
    static void Reject(Action work, string name) { bool refused = false; try { work(); } catch (Exception error) { if (error is IOException || error is InvalidDataException || error is CryptographicException || error is FormatException) refused = true; else throw; } Check(refused, name); }
    static string Zip(string file, string zip, string entry) { using (var f=File.Create(zip)) using (var archive=new ZipArchive(f,ZipArchiveMode.Create)) { var e=archive.CreateEntry(entry,CompressionLevel.Optimal); using(var dst=e.Open()) using(var src=File.OpenRead(file)) src.CopyTo(dst); } return zip; }
    static byte[] Sign(RSACryptoServiceProvider rsa, long seq, string version, string zip, string exe, string overrideExeHash = null) {
        string payload = "XENIA-UPDATE-1\nsequence="+seq.ToString(CultureInfo.InvariantCulture)+"\nversion="+version+"\ntree=aabbccdd\nzip_size="+new FileInfo(zip).Length+"\nzip_sha256="+Engine.Hash(zip)+"\nexe_size="+new FileInfo(exe).Length+"\nexe_sha256="+(overrideExeHash??Engine.Hash(exe))+"\n";
        byte[] bytes=Encoding.ASCII.GetBytes(payload); byte[] signature=rsa.SignData(bytes,CryptoConfig.MapNameToOID("SHA256")); return Encoding.ASCII.GetBytes(Convert.ToBase64String(bytes)+"\n"+Convert.ToBase64String(signature)+"\n");
    }
    static int Launch(Installed installed) { using(var p=Process.Start(new ProcessStartInfo(installed.Exe){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=Path.GetDirectoryName(installed.Exe)})){if(!p.WaitForExit(5000))throw new Exception("stub timed out");return p.ExitCode;} }
    static int Main(string[] args) {
        try {
            string test=Path.GetFullPath(args[0]), first=args[1], second=args[2]; Directory.CreateDirectory(test);
            using(var rsa=new RSACryptoServiceProvider(2048)) { rsa.PersistKeyInCsp=false;
                var engine=new Engine(Path.Combine(test,"installed"),rsa.ToXmlString(false));
                string zip1=Zip(first,Path.Combine(test,"one.zip"),"Xenia.exe"),zip2=Zip(second,Path.Combine(test,"two.zip"),"Xenia.exe");
                byte[] m1=Sign(rsa,1,"11111111",zip1,first),m2=Sign(rsa,2,"22222222",zip2,second);
                Check(engine.Current()==null,"fresh install has no game"); engine.Install(m1,zip1);
                Check(engine.Current().Release.Version=="11111111"&&Launch(engine.Current())==17,"initial signed executable launches");
                byte[] tamper=(byte[])m2.Clone(); tamper[10]=(byte)(tamper[10]=='A'?'B':'A'); Reject(()=>engine.Install(tamper,zip2),"altered manifest refused");
                using(var rogue=new RSACryptoServiceProvider(2048)){rogue.PersistKeyInCsp=false;Reject(()=>engine.Install(Sign(rogue,2,"22222222",zip2,second),zip2),"wrong signing key refused");}
                Reject(()=>engine.Install(m2,zip1),"wrong archive checksum refused");
                string invalid=Zip(second,Path.Combine(test,"traversal.zip"),"../Xenia.exe"); Reject(()=>engine.Install(Sign(rsa,2,"22222222",invalid,second),invalid),"even signed traversal entry refused");
                Reject(()=>engine.Install(Sign(rsa,2,"22222222",zip2,second,new string('0',64)),zip2),"wrong executable checksum refused");
                Reject(()=>Engine.CopyBounded(new MemoryStream(new byte[5]),new MemoryStream(),10),"partial transfer refused");
                Reject(()=>Engine.CopyBounded(new MemoryStream(new byte[11]),new MemoryStream(),10),"oversized transfer refused");
                Check(Launch(engine.Current())==17,"failed updates retain launchable old game");
                Directory.CreateDirectory(Path.Combine(test,"installed",".incoming-interrupted")); Check(engine.Current().Release.Sequence==1,"interrupted staging folder ignored");
                var stablePath=engine.Current().Exe; engine.Install(m2,zip2);
                Check(engine.Current().Release.Sequence==2&&Launch(engine.Current())==23,"same launcher selects new verified executable");
                Check(File.Exists(stablePath),"previous verified version retained");
                Reject(()=>engine.Install(m1,zip1),"downgrade refused"); Reject(()=>engine.Install(m2,zip2),"replayed release refused");
                File.AppendAllText(engine.Current().Exe,"corrupt");
                Check(engine.Current().Release.Sequence==1&&Launch(engine.Current())==17,"corrupted update falls back to last valid game");
                Check(engine.HighestSignedSequence()==2,"corrupt update cannot lower signed high-water mark");
                string bogus=Path.Combine(test,"installed","999-ffffffff");Directory.CreateDirectory(bogus);File.WriteAllText(Path.Combine(bogus,"release.manifest"),"invalid");
                Check(engine.Current().Release.Sequence==1,"malformed local manifest ignored");
                var clean=new Engine(Path.Combine(test,"prune"),rsa.ToXmlString(false));
                string old=clean.Install(m1,zip1).Exe; string previous=clean.Install(m2,zip2).Exe;
                clean.Install(Sign(rsa,3,"33333333",zip1,first),zip1); clean.PruneOlderVerifiedVersions();
                Check(!File.Exists(old)&&File.Exists(previous)&&clean.Current().Release.Sequence==3,"pruning keeps only current and last verified version");
            }
            Console.WriteLine("SIGNED UPDATE TESTS PASSED: "+count);return 0;
        } catch(Exception e){Console.Error.WriteLine(e);return 1;}
    }
}
