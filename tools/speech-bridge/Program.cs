using System.Text;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;

[assembly: SupportedOSPlatform("windows")]

namespace PukeyGoddessA11y.SpeechBridge;

/// <summary>
/// 独立语音桥：UE4SS Lua 把要朗读的文本追加到 speech_queue.txt，
/// 本进程通过 NVDA Controller Client 调用 NVDA 朗读。
/// 不依赖 Unity / BepInEx / 游戏注入，避免 Lua C 模块编译链。
/// </summary>
internal static class Program
{
    private const string QueueName = "speech_queue.txt";
    private const string StatusName = "speech_status.txt";
    private const string LogName = "speech_bridge.log";

    private static string _dir = AppContext.BaseDirectory;
    private static string _queuePath = "";
    private static string _statusPath = "";
    private static string _logPath = "";
    private static long _offset;
    private static readonly object StatusLock = new();
    private static long _speakUntilTicks;
    private static string _lastText = "";
    private static bool _nvdaOk;
    private static bool _watchGame;
    private const string GameProcessName = "PUKEY_GODDESS_SHOT_TRICK-Win64-Shipping";

    private static int Main(string[] args)
    {
        for (var i = 0; i < args.Length; i++)
        {
            switch (args[i])
            {
                case "--dir" when i + 1 < args.Length:
                    _dir = Path.GetFullPath(args[++i]);
                    break;
                case "--test" when i + 1 < args.Length:
                    Init();
                    var payload = args[++i];
                    var ok = Nvda.Test() ? Nvda.Speak(payload) : Sapi.Speak(payload);
                    Log($"test speak ok={ok}");
                    Thread.Sleep(800);
                    return ok ? 0 : 2;
            }
        }

        Init();
        Directory.CreateDirectory(_dir);

        using var mutex = new Mutex(true, @"Local\PukeyGoddessA11y.SpeechBridge", out var isNew);
        if (!isNew)
        {
            Log("already running; exit");
            return 0;
        }

        // 启动时清空旧队列，避免重放上一局残留。
        try { File.WriteAllText(_queuePath, ""); } catch (Exception ex) { Log("truncate queue: " + ex.Message); }
        _offset = 0;

        _nvdaOk = Nvda.Test();
        WriteStatus(ready: true, speaking: false, last: "");
        Log($"started dir={_dir} nvda={_nvdaOk}");

        // 看门狗：本进程由游戏通过 os.execute('start /min ...') 拉起，父进程是
        // 一闪而过的 cmd，靠父 PID 判断不可行。改为轮询游戏主进程：游戏一退出
        // （包括被强杀），本进程最多再活几秒就自杀，避免 Steam 认为游戏仍在运行。
        _watchGame = Process.GetProcessesByName(GameProcessName).Length > 0;
        Log($"watchdog game_process={_watchGame}");

        var quit = false;
        Console.CancelKeyPress += (_, e) => { e.Cancel = true; quit = true; };
        AppDomain.CurrentDomain.ProcessExit += (_, _) => { try { Nvda.Stop(); } catch { } };

        var gameChecks = 0;
        var gameMisses = 0;

        while (!quit)
        {
            try
            {
                if (_watchGame && ++gameChecks >= 25)
                {
                    gameChecks = 0;
                    if (Process.GetProcessesByName(GameProcessName).Length == 0)
                    {
                        if (++gameMisses >= 3)
                        {
                            Log("game process gone; exit");
                            break;
                        }
                    }
                    else
                    {
                        gameMisses = 0;
                    }
                }
                if (File.Exists(_queuePath)) PumpQueue();
                if (_speakUntilTicks != 0 && Environment.TickCount64 >= _speakUntilTicks)
                {
                    _speakUntilTicks = 0;
                    WriteStatus(ready: true, speaking: false, last: _lastText);
                }
            }
            catch (Exception ex)
            {
                Log("loop: " + ex.Message);
            }
            Thread.Sleep(40);
        }

        Nvda.Stop();
        return 0;
    }

    private static void Init()
    {
        Directory.CreateDirectory(_dir);
        _queuePath = Path.Combine(_dir, QueueName);
        _statusPath = Path.Combine(_dir, StatusName);
        _logPath = Path.Combine(_dir, LogName);
    }

    private static void PumpQueue()
    {
        using var fs = new FileStream(_queuePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        if (fs.Length < _offset)
        {
            _offset = 0; // 文件被重建
        }
        var available = fs.Length - _offset;
        if (available <= 0) return;
        if (available > 4 * 1024 * 1024) { _offset = fs.Length; return; }

        var buffer = new byte[available];
        fs.Seek(_offset, SeekOrigin.Begin);
        var read = fs.Read(buffer, 0, buffer.Length);
        if (read <= 0) return;

        // 只消费以 \n 结尾的完整行，避免把正在追加的半行读进去。
        var lastNewline = Array.LastIndexOf(buffer, (byte)'\n', read - 1);
        if (lastNewline < 0) return;

        var text = Encoding.UTF8.GetString(buffer, 0, lastNewline + 1);
        foreach (var line in text.Split('\n'))
        {
            if (line.Length == 0) continue;
            HandleLine(line);
        }
        _offset += lastNewline + 1;
    }

    private static void HandleLine(string raw)
    {
        var line = raw.TrimEnd('\r', '\n');
        if (line.Length == 0) return;

        var bar = line.IndexOf('|');
        var cmd = bar >= 0 ? line[..bar].Trim().ToUpperInvariant() : line.Trim().ToUpperInvariant();
        var arg = bar >= 0 ? line[(bar + 1)..] : "";

        switch (cmd)
        {
            case "SPEAK":
                if (arg.Length == 0) return;
                Speak(arg, interrupt: true);
                break;
            case "QUEUE":
                if (arg.Length == 0) return;
                Speak(arg, interrupt: false);
                break;
            case "STOP":
                Nvda.Stop();
                Sapi.Stop();
                _speakUntilTicks = 0;
                WriteStatus(ready: true, speaking: false, last: _lastText);
                Log("stop");
                break;
            case "PING":
                WriteStatus(ready: true, speaking: _speakUntilTicks != 0, last: _lastText);
                break;
            case "QUIT":
                Environment.Exit(0);
                break;
            default:
                // 兼容直接写文本
                Speak(line, interrupt: true);
                break;
        }
    }

    private static void Speak(string text, bool interrupt)
    {
        var now = Environment.TickCount64;
        var ms = Math.Clamp(350 + text.Length * 110L, 500, 45000);
        if (!Nvda.Test())
        {
            _nvdaOk = false;
            if (Sapi.Speak(text, interrupt))
            {
                _lastText = text;
                _speakUntilTicks = interrupt ? (now + ms) : (Math.Max(now, _speakUntilTicks) + ms);
                WriteStatus(ready: true, speaking: true, last: text);
                Log($"sapi mode={(interrupt ? "int" : "que")} len={text.Length} text={Truncate(text, 80)}");
                return;
            }
            WriteStatus(ready: false, speaking: false, last: "nvda-not-running");
            Log("speak failed: nvda not running");
            return;
        }

        _nvdaOk = true;
        _lastText = text;
        // interrupt=true：玩家按键/紧急操作，立刻打断；
        // interrupt=false：剧情/规则/灵魂BUFF/阶段播报，走 NVDA 原生队列无缝排队、绝不掐死前句。
        if (interrupt) Nvda.Stop();
        var ok = Nvda.Speak(text);
        _speakUntilTicks = interrupt ? (now + ms) : (Math.Max(now, _speakUntilTicks) + ms);
        WriteStatus(ready: true, speaking: ok, last: text);
        Log($"{(interrupt ? "speak" : "queue")} len={text.Length} ok={ok} est={ms}ms text={Truncate(text, 80)}");
    }

    private static string Truncate(string s, int n) => s.Length <= n ? s : s[..n] + "…";

    private static void WriteStatus(bool ready, bool speaking, string last)
    {
        lock (StatusLock)
        {
            try
            {
                var body = $"ready={(ready ? 1 : 0)}\nspeaking={(speaking ? 1 : 0)}\nlast={last.Replace('\n', ' ')}\nupdated={DateTimeOffset.Now:O}\n";
                var tmp = _statusPath + ".tmp";
                File.WriteAllText(tmp, body, new UTF8Encoding(false));
                File.Move(tmp, _statusPath, overwrite: true);
            }
            catch (Exception ex)
            {
                Log("status: " + ex.Message);
            }
        }
    }

    private static void Log(string message)
    {
        try
        {
            File.AppendAllText(_logPath, $"{DateTimeOffset.Now:HH:mm:ss.fff} {message}\n", new UTF8Encoding(false));
        }
        catch { }
    }

    private static class Sapi
    {
        private static object? _voice;
        private static bool _failed;

        public static bool Speak(string text, bool interrupt = true)
        {
            if (_failed) return false;
            try
            {
                if (_voice == null)
                {
                    var t = Type.GetTypeFromProgID("SAPI.SpVoice");
                    if (t == null) { _failed = true; return false; }
                    _voice = Activator.CreateInstance(t);
                    if (_voice == null) { _failed = true; return false; }
                }
                // SVSFlagsAsync = 1（排队），SVSFPurgeBeforeSpeak = 2（打断）
                var flags = interrupt ? 3 : 1;
                _voice.GetType().InvokeMember("Speak", System.Reflection.BindingFlags.InvokeMethod, null, _voice, new object[] { text, flags });
                return true;
            }
            catch
            {
                _failed = true;
                return false;
            }
        }

        public static void Stop()
        {
            if (_failed || _voice == null) return;
            try
            {
                _voice.GetType().InvokeMember("Speak", System.Reflection.BindingFlags.InvokeMethod, null, _voice, new object[] { "", 3 });
            }
            catch { }
        }
    }

    private static class Nvda
    {
        private const string Dll = "nvdaControllerClient.dll";

        [DllImport(Dll, CharSet = CharSet.Unicode)]
        private static extern int nvdaController_testIfRunning();

        [DllImport(Dll, CharSet = CharSet.Unicode)]
        private static extern int nvdaController_speakText([MarshalAs(UnmanagedType.LPWStr)] string text);

        [DllImport(Dll)]
        private static extern int nvdaController_cancelSpeech();

        public static bool Test()
        {
            try { return nvdaController_testIfRunning() == 0; }
            catch { return false; }
        }

        public static bool Speak(string text)
        {
            try { return nvdaController_speakText(text) == 0; }
            catch { return false; }
        }

        public static void Stop()
        {
            try { nvdaController_cancelSpeech(); } catch { }
        }
    }
}
