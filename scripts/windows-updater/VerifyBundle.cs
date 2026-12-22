using System;
using System.Diagnostics;
using System.IO;
using XeniaUpdates;
internal static class VerifyBundle {
    static int Main(string[] args) {
        try {
            string key = args[3] == "--production-key" ? UpdateTrust.PublicKey : File.ReadAllText(args[3]);
            var engine = new Engine(args[0],key);
            var installed = engine.Install(File.ReadAllBytes(args[1]),args[2]);
            if(engine.Current().Release.Version != args[4]) throw new Exception("Version mismatch");
            if(args.Length==6 && args[5]=="--fixture") {
                using(var p=Process.Start(new ProcessStartInfo(installed.Exe){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=Path.GetDirectoryName(installed.Exe)})) { if(!p.WaitForExit(5000)||p.ExitCode!=17)throw new Exception("Fixture launch failed"); }
            }
            Console.WriteLine("PASS verified bootstrap version "+installed.Release.Version);return 0;
        }catch(Exception e){Console.Error.WriteLine(e.Message);return 1;}
    }
}
