using System.Text;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;

[assembly: SupportedOSPlatform("windows")]

namespace PukeyGoddessA11y.SpeechBridge;

/// <summary>
/// 独立语音与空间音效桥：UE4SS Lua 通过 speech_queue.txt 发送指令，
/// 本进程优先通过 Tolk 3.0.0（支持 NVDA / 争渡 ZDSR / 保益 BOY / JAWS / OneCore / SAPI）发声，
/// 缺失 Tolk.dll 时自动回退 NVDA Controller Client / SAPI；
/// 同时内置轻量级立体声 PCM 合成引擎（winmm PlaySound），提供撞墙短音效与 3D 音频信标。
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
    private static bool _tolkOk;
    private static bool _nvdaOk;
    private static string _backendName = "none";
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
                    InitSpeechBackend();
                    var payload = args[++i];
                    var ok = SpeakInternal(payload, interrupt: true);
                    Log($"test backend={_backendName} ok={ok}");
                    Thread.Sleep(600);
                    ShutdownSpeechBackend();
                    return ok ? 0 : 2;
                case "--test-sfx":
                    AudioEngine.PlayBump();
                    Thread.Sleep(180);
                    AudioEngine.PlayBeacon(pan: -0.7, distM: 3.0, front: true, aligned: false);
                    Thread.Sleep(180);
                    AudioEngine.PlayBeacon(pan: 0.0, distM: 1.5, front: true, aligned: true);
                    Thread.Sleep(180);
                    return 0;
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

        InitSpeechBackend();
        WriteStatus(ready: _tolkOk || _nvdaOk, speaking: false, last: "");
        Log($"started dir={_dir} backend={_backendName} tolk={_tolkOk} nvda={_nvdaOk}");

        _watchGame = Process.GetProcessesByName(GameProcessName).Length > 0;
        Log($"watchdog game_process={_watchGame}");

        var quit = false;
        Console.CancelKeyPress += (_, e) => { e.Cancel = true; quit = true; };
        AppDomain.CurrentDomain.ProcessExit += (_, _) => { try { ShutdownSpeechBackend(); } catch { } };

        var gameChecks = 0;
        var gameMisses = 0;

        // 5ms 低延迟轮询（原 40ms），减少队列落盘等待。
        while (!quit)
        {
            try
            {
                if (_watchGame && ++gameChecks >= 200)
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
            Thread.Sleep(5);
        }

        ShutdownSpeechBackend();
        return 0;
    }

    private static void Init()
    {
        Directory.CreateDirectory(_dir);
        _queuePath = Path.Combine(_dir, QueueName);
        _statusPath = Path.Combine(_dir, StatusName);
        _logPath = Path.Combine(_dir, LogName);
    }

    private static void InitSpeechBackend()
    {
        _tolkOk = TolkBackend.Init();
        if (_tolkOk)
        {
            _backendName = "tolk:" + (TolkBackend.DetectName() ?? "SAPI");
            _nvdaOk = _backendName.Contains("NVDA", StringComparison.OrdinalIgnoreCase);
            return;
        }
        _nvdaOk = Nvda.Test();
        _backendName = _nvdaOk ? "nvda-direct" : "sapi";
    }

    private static void ShutdownSpeechBackend()
    {
        AudioEngine.Stop();
        if (_tolkOk)
        {
            TolkBackend.Silence();
            TolkBackend.Unload();
        }
        else
        {
            Nvda.Stop();
            Sapi.Stop();
        }
    }

    private static bool SpeakInternal(string text, bool interrupt)
    {
        if (_tolkOk)
        {
            if (TolkBackend.Output(text, interrupt)) return true;
        }
        if (Nvda.Test())
        {
            _nvdaOk = true;
            if (interrupt) Nvda.Stop();
            return Nvda.Speak(text);
        }
        _nvdaOk = false;
        return Sapi.Speak(text, interrupt);
    }

    private static void StopInternal()
    {
        if (_tolkOk) TolkBackend.Silence();
        Nvda.Stop();
        Sapi.Stop();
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
            case "SFX":
                HandleSfx(arg);
                break;
            case "STOP":
                StopInternal();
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
                Speak(line, interrupt: true);
                break;
        }
    }

    private static void HandleSfx(string arg)
    {
        if (string.IsNullOrWhiteSpace(arg)) return;
        var parts = arg.Split('|');
        var kind = parts[0].Trim().ToLowerInvariant();
        switch (kind)
        {
            case "bump":
                AudioEngine.PlayBump();
                break;
            case "tick":
                AudioEngine.PlayTick();
                break;
            case "edge":
                AudioEngine.PlayEdge();
                break;
            case "wall":
                double wpan = parts.Length > 1 && double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var wp) ? wp : 0.0;
                AudioEngine.PlayWall(wpan);
                break;
            case "beacon":
                double pan = parts.Length > 1 && double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var p) ? p : 0.0;
                double dist = parts.Length > 2 && double.TryParse(parts[2], NumberStyles.Float, CultureInfo.InvariantCulture, out var d) ? d : 3.0;
                bool front = parts.Length <= 3 || parts[3].Trim() != "0";
                bool aligned = parts.Length > 4 && parts[4].Trim() == "1";
                AudioEngine.PlayBeacon(pan, dist, front, aligned);
                break;
        }
    }

    private static void Speak(string text, bool interrupt)
    {
        var now = Environment.TickCount64;
        var ms = Math.Clamp(350 + text.Length * 110L, 500, 45000);
        var ok = SpeakInternal(text, interrupt);
        _lastText = text;
        _speakUntilTicks = interrupt ? (now + ms) : (Math.Max(now, _speakUntilTicks) + ms);
        WriteStatus(ready: ok, speaking: ok, last: text);
        Log($"{(interrupt ? "speak" : "queue")} backend={_backendName} len={text.Length} ok={ok} est={ms}ms text={Truncate(text, 80)}");
    }

    private static string Truncate(string s, int n) => s.Length <= n ? s : s[..n] + "…";

    private static void WriteStatus(bool ready, bool speaking, string last)
    {
        lock (StatusLock)
        {
            try
            {
                var body = $"ready={(ready ? 1 : 0)}\nspeaking={(speaking ? 1 : 0)}\nbackend={_backendName}\nlast={last.Replace('\n', ' ')}\nupdated={DateTimeOffset.Now:O}\n";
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

    /// <summary>
    /// 轻量级立体声 PCM 合成器：通过 winmm PlaySound(SND_MEMORY | SND_ASYNC) 播放内存 WAV，
    /// 零外部音频文件、零第三方依赖，支持恒功率左右声道声像平移（pan ∈ [-1, +1]）。
    /// </summary>
    private static class AudioEngine
    {
        private const int SampleRate = 22050;
        private const uint SND_ASYNC = 0x0001;
        private const uint SND_NODEFAULT = 0x0002;
        private const uint SND_MEMORY = 0x0004;
        private static readonly object PlayLock = new();
        private static GCHandle _pinned;
        private static bool _hasPinned;

        [DllImport("winmm.dll", SetLastError = false)]
        private static extern bool PlaySound(IntPtr pszSound, IntPtr hmod, uint fdwSound);

        public static void Stop()
        {
            lock (PlayLock)
            {
                try { PlaySound(IntPtr.Zero, IntPtr.Zero, 0); } catch { }
                ReleasePinned();
            }
        }

        private static void ReleasePinned()
        {
            if (_hasPinned)
            {
                _pinned.Free();
                _hasPinned = false;
            }
        }

        private static void PlayWav(byte[] wav)
        {
            lock (PlayLock)
            {
                try
                {
                    // 先停旧音再释放旧句柄，避免异步播放中读取已释放内存。
                    PlaySound(IntPtr.Zero, IntPtr.Zero, 0);
                    ReleasePinned();
                    _pinned = GCHandle.Alloc(wav, GCHandleType.Pinned);
                    _hasPinned = true;
                    PlaySound(_pinned.AddrOfPinnedObject(), IntPtr.Zero, SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
                }
                catch { }
            }
        }

        // 撞墙/遇障清晰闷响（115ms，含中低频谐波与 8ms 敲击瞬态，在 BGM 与脚步声中清晰可辨）
        public static void PlayBump()
        {
            PlayWav(Synthesize(115, pan: 0.0, gain: 0.88, (t, dur) =>
            {
                double p = t / dur;
                double freq = 185.0 - 85.0 * p;
                double bodyEnv = Math.Min(1.0, p / 0.06) * Math.Exp(-3.6 * p);
                double body = (0.65 * Math.Sin(2.0 * Math.PI * freq * t)
                             + 0.35 * Math.Sin(2.0 * Math.PI * (freq * 2.0) * t)
                             + 0.20 * Math.Sin(2.0 * Math.PI * (freq * 3.0) * t)) * bodyEnv;
                double knock = t < 0.009 ? (0.45 * Math.Sin(2.0 * Math.PI * 1350.0 * t) * (1.0 - t / 0.009)) : 0.0;
                return body + knock;
            }));
        }

        // 方向性近障提示（75ms，280Hz + 560Hz 带左右声像）
        public static void PlayWall(double pan)
        {
            PlayWav(Synthesize(75, pan: Math.Clamp(pan, -1.0, 1.0), gain: 0.72, (t, dur) =>
            {
                double p = t / dur;
                double env = Math.Min(1.0, p / 0.10) * Math.Exp(-3.2 * p);
                return (0.70 * Math.Sin(2.0 * Math.PI * 280.0 * t) + 0.30 * Math.Sin(2.0 * Math.PI * 560.0 * t)) * env;
            }));
        }

        // 轻触短滴答（35ms，用于目标切换/线性导航）
        public static void PlayTick()
        {
            PlayWav(Synthesize(35, pan: 0.0, gain: 0.45, (t, dur) =>
            {
                double p = t / dur;
                double env = (1.0 - p) * (1.0 - p);
                return Math.Sin(2.0 * Math.PI * 960.0 * t) * env;
            }));
        }

        // 线性导航到达顶部/底部边界提示音（55ms，低沉双频提示）
        public static void PlayEdge()
        {
            PlayWav(Synthesize(55, pan: 0.0, gain: 0.55, (t, dur) =>
            {
                double p = t / dur;
                double freq = p < 0.45 ? 420.0 : 300.0;
                double env = Math.Min(1.0, p / 0.08) * (1.0 - p);
                return Math.Sin(2.0 * Math.PI * freq * t) * env;
            }));
        }

        // 立体声音频信标：pan 控制左右声道，distM 控制音量与音高微调，front 区分前后，aligned 区分正对目标
        public static void PlayBeacon(double pan, double distM, bool front, bool aligned)
        {
            double clampedPan = Math.Clamp(pan, -1.0, 1.0);
            double proximity = Math.Clamp(1.0 - (distM / 14.0), 0.25, 1.0);
            double gain = 0.22 + 0.36 * proximity;
            if (aligned)
            {
                // 正对目标（±15° 内）：清亮双音和声，居中提示
                PlayWav(Synthesize(80, pan: clampedPan * 0.3, gain: gain, (t, dur) =>
                {
                    double p = t / dur;
                    double env = Math.Min(1.0, p / 0.12) * Math.Exp(-3.0 * p);
                    return (0.72 * Math.Sin(2.0 * Math.PI * 880.0 * t) + 0.28 * Math.Sin(2.0 * Math.PI * 1320.0 * t)) * env;
                }));
            }
            else if (front)
            {
                // 前方半圆：明亮正弦信标，距离越近音高略高（560Hz ~ 720Hz）
                double freq = 560.0 + 160.0 * proximity;
                PlayWav(Synthesize(70, pan: clampedPan, gain: gain, (t, dur) =>
                {
                    double p = t / dur;
                    double env = Math.Min(1.0, p / 0.12) * Math.Exp(-3.4 * p);
                    return Math.Sin(2.0 * Math.PI * freq * t) * env;
                }));
            }
            else
            {
                // 背后半圆：低沉柔和双脉冲，明确告知目标在身后
                double freq = 290.0 + 40.0 * proximity;
                PlayWav(Synthesize(95, pan: clampedPan, gain: gain * 0.85, (t, dur) =>
                {
                    double p = t / dur;
                    double env = Math.Min(1.0, p / 0.15) * Math.Exp(-2.8 * p);
                    return Math.Sin(2.0 * Math.PI * freq * t) * env;
                }));
            }
        }

        private static byte[] Synthesize(int durationMs, double pan, double gain, Func<double, double, double> sampleFn)
        {
            int samples = Math.Max(1, SampleRate * durationMs / 1000);
            int dataBytes = samples * 4; // 16-bit stereo = 4 bytes/sample
            var wav = new byte[44 + dataBytes];

            // RIFF/WAVE header
            Encoding.ASCII.GetBytes("RIFF").CopyTo(wav, 0);
            BitConverter.GetBytes(36 + dataBytes).CopyTo(wav, 4);
            Encoding.ASCII.GetBytes("WAVE").CopyTo(wav, 8);
            Encoding.ASCII.GetBytes("fmt ").CopyTo(wav, 12);
            BitConverter.GetBytes(16).CopyTo(wav, 16);
            BitConverter.GetBytes((short)1).CopyTo(wav, 20); // PCM
            BitConverter.GetBytes((short)2).CopyTo(wav, 22); // Stereo
            BitConverter.GetBytes(SampleRate).CopyTo(wav, 24);
            BitConverter.GetBytes(SampleRate * 4).CopyTo(wav, 28);
            BitConverter.GetBytes((short)4).CopyTo(wav, 32);
            BitConverter.GetBytes((short)16).CopyTo(wav, 34);
            Encoding.ASCII.GetBytes("data").CopyTo(wav, 36);
            BitConverter.GetBytes(dataBytes).CopyTo(wav, 40);

            // Constant-power stereo pan: pan=-1 -> left=1,right=0; pan=0 -> 0.707,0.707; pan=+1 -> 0,1
            double angle = (pan + 1.0) * 0.25 * Math.PI;
            double leftGain = Math.Cos(angle) * gain;
            double rightGain = Math.Sin(angle) * gain;
            double durSec = durationMs / 1000.0;

            int offset = 44;
            for (int i = 0; i < samples; i++)
            {
                double t = (double)i / SampleRate;
                double s = Math.Clamp(sampleFn(t, durSec), -1.0, 1.0);
                short l = (short)Math.Clamp(s * leftGain * 32767.0, -32767.0, 32767.0);
                short r = (short)Math.Clamp(s * rightGain * 32767.0, -32767.0, 32767.0);
                wav[offset++] = (byte)(l & 0xFF);
                wav[offset++] = (byte)((l >> 8) & 0xFF);
                wav[offset++] = (byte)(r & 0xFF);
                wav[offset++] = (byte)((r >> 8) & 0xFF);
            }
            return wav;
        }
    }

    /// <summary>
    /// Tolk 3.0.0（boz700908 优化版）：原生支持 NVDA / 争渡 ZDSR / 保益 BOY / 永德 / JAWS / OneCore / SAPI。
    /// </summary>
    private static class TolkBackend
    {
        private const string Dll = "Tolk.dll";

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        private static extern void Tolk_TrySAPI([MarshalAs(UnmanagedType.I1)] bool trySAPI);

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        private static extern void Tolk_Load();

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        [return: MarshalAs(UnmanagedType.I1)]
        private static extern bool Tolk_IsLoaded();

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        private static extern void Tolk_Unload();

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        private static extern IntPtr Tolk_DetectScreenReader();

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Unicode)]
        [return: MarshalAs(UnmanagedType.I1)]
        private static extern bool Tolk_Output([MarshalAs(UnmanagedType.LPWStr)] string str, [MarshalAs(UnmanagedType.I1)] bool interrupt);

        [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
        [return: MarshalAs(UnmanagedType.I1)]
        private static extern bool Tolk_Silence();

        public static bool Init()
        {
            try
            {
                Tolk_TrySAPI(true);
                Tolk_Load();
                return Tolk_IsLoaded();
            }
            catch
            {
                return false;
            }
        }

        public static string? DetectName()
        {
            try
            {
                var ptr = Tolk_DetectScreenReader();
                return ptr == IntPtr.Zero ? null : Marshal.PtrToStringUni(ptr);
            }
            catch
            {
                return null;
            }
        }

        public static bool Output(string text, bool interrupt)
        {
            try { return Tolk_Output(text, interrupt); }
            catch { return false; }
        }

        public static void Silence()
        {
            try { Tolk_Silence(); } catch { }
        }

        public static void Unload()
        {
            try { Tolk_Unload(); } catch { }
        }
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
