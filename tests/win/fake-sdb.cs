// Stand-in for sdb.exe in tests/win/run.ps1. It never talks to a TV.
// FAKE_DIR holds calls.log, last.txt and a copy of every pushed stage. FAKE_FAIL_STAGES=a.sh,b.sh, FAKE_APPVER, FAKE_NO_DIRECT=1,
// FAKE_FAIL_PUSH=remote path, FAKE_HANG=connect or stage.sh: that call writes its process id to hang.pid and sleeps for 60 s.
using System;
using System.IO;
using System.Linq;
using System.Net.NetworkInformation;

class FakeSdb {
  static string Env(string name) { return Environment.GetEnvironmentVariable(name) ?? ""; }
  static bool RelayUp() {
    return IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Any(e => e.Port == 26199);
  }
  static void Hang(string dir) {
    File.WriteAllText(Path.Combine(dir, "hang.pid"), System.Diagnostics.Process.GetCurrentProcess().Id.ToString());
    System.Threading.Thread.Sleep(60000);
  }
  static int Main(string[] args) {
    string dir = Env("FAKE_DIR");
    File.AppendAllText(Path.Combine(dir, "calls.log"), string.Join(" ", args) + "\n");
    if (args.Length > 1 && args[0] == "-s") args = args.Skip(2).ToArray();
    string cmd = args.Length > 0 ? args[0] : "";
    string last = Path.Combine(dir, "last.txt");
    if (cmd == "connect" && Env("FAKE_HANG") == "connect") Hang(dir);
    if (cmd == "connect") {
      bool ok = args[1] == "127.0.0.1:26199" ? RelayUp() : Env("FAKE_NO_DIRECT") != "1";
      Console.WriteLine((ok ? "connected to " : "failed to connect to ") + args[1]);
    } else if (cmd == "devices") {
      Console.WriteLine("List of devices attached");
      if (RelayUp()) Console.WriteLine("127.0.0.1:26199\tdevice\tfake");
    } else if (cmd == "push" && args[2] == Env("FAKE_FAIL_PUSH")) {
      return 1;
    } else if (cmd == "push" && args[2] == "/tmp/rkit-stage.sh") {
      File.WriteAllText(last, Path.GetFileName(args[1]));
      File.Copy(args[1], Path.Combine(dir, "pushed-" + Path.GetFileName(args[1])), true);
    } else if (cmd == "push" && args[2] == "/tmp/kit-params.sh") {
      File.Copy(args[1], Path.Combine(dir, "pushed-kit-params.sh"), true);
    } else if (cmd == "shell") {
      string stage = File.ReadAllText(last);
      if (args.Length != 2 || args[1] != "0;vd_appinstall a a;awk${IFS}-f${IFS}/tmp/rkit-run.awk") { Console.Write("wrong shell command\r\r\n"); return 1; }
      if (Env("FAKE_HANG") == stage) Hang(dir);
      File.AppendAllText(Path.Combine(dir, "calls.log"), "stage " + stage + "\n");
      // \r\r\n is what a Windows sdb can print for a TV pty line
      Console.Write("RKIT_BEGIN\r\r\n");
      if (stage == "00-id.sh") Console.Write("uid=0(root) gid=0(root)\r\r\n");
      if (stage == "app-ver.sh") Console.Write("KIT_APPVER=" + (Env("FAKE_APPVER") == "" ? "absent" : Env("FAKE_APPVER")) + "\r\r\n");
      bool fail = Env("FAKE_FAIL_STAGES").Split(',').Contains(stage);
      Console.Write("RKIT_RC=" + (fail ? 1 : 0) + "\r\r\nRKIT_END\r\r\n");
    }
    return 0;
  }
}
