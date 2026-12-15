# 酒鬼女神的酒诡 · 屏幕阅读器辅助模组（安装器 / 卸载器）
#
# 用法（在发布包解压目录，或仓库根目录）：
#   pwsh -File install.ps1
#   pwsh -File install.ps1 -GameRoot "D:\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK"
#   pwsh -File install.ps1 -Disable        # 只把 mods.txt 里这一行改成 0（卸载用）
#
# 说明：脚本只往游戏目录写 3 处东西——ue4ss\Mods\PukeyGoddessA11y\、ue4ss\Mods\mods.txt
# 里的一行、以及被覆盖前的 mods.txt.bak。不改游戏本体、不改存档。

param(
    [string]$GameRoot = "",
    [switch]$Disable
)

$ErrorActionPreference = "Stop"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path

function Find-GameRoot {
    if ($GameRoot) { return (Resolve-Path -LiteralPath $GameRoot).Path }

    # 1) Steam 常见根目录（含注册表里的 SteamPath 与多库 libraryfolders.vdf）
    $steamDirs = @()
    foreach ($reg in @(
            "HKCU:\Software\Valve\Steam",
            "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam",
            "HKLM:\SOFTWARE\Valve\Steam")) {
        try {
            $v = (Get-ItemProperty -Path $reg -ErrorAction Stop).SteamPath
            if ($v) { $steamDirs += ($v -replace '/', '\') }
        } catch { }
    }
    $steamDirs += @(
        "C:\Program Files (x86)\Steam",
        "C:\Program Files\Steam",
        "D:\Steam",
        "E:\Steam",
        "F:\Steam"
    )
    foreach ($sd in ($steamDirs | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $sd)) { continue }
        $cands = @(Join-Path $sd "steamapps\common\PUKEY_GODDESS_SHOT_TRICK")
        $vdf = Join-Path $sd "steamapps\libraryfolders.vdf"
        if (Test-Path -LiteralPath $vdf) {
            try {
                $raw = Get-Content -LiteralPath $vdf -Raw
                foreach ($m in [regex]::Matches($raw, '"path"\s+"([^"]+)"')) {
                    $lp = $m.Groups[1].Value -replace '\\\\', '\'
                    $cands += (Join-Path $lp "steamapps\common\PUKEY_GODDESS_SHOT_TRICK")
                }
            } catch { }
        }
        foreach ($c in $cands) {
            if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
        }
    }

    # 2) 兜底：在常见 Steam 库里按 exe 名搜
    $libraries = @($steamDirs | Where-Object { Test-Path -LiteralPath (Join-Path $_ "steamapps\common") } |
        ForEach-Object { Join-Path $_ "steamapps\common" })
    foreach ($lib in ($libraries | Select-Object -Unique)) {
        $exe = Get-ChildItem -Path $lib -Filter "*PUKEY*Win64-Shipping.exe" -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($exe) {
            return (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $exe.FullName)))
        }
    }
    throw "找不到游戏目录。请用 -GameRoot 指定 ...\steamapps\common\PUKEY_GODDESS_SHOT_TRICK。"
}

$root = Find-GameRoot
$exe = Get-ChildItem -Path $root -Filter "*-Win64-Shipping.exe" -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $exe) { throw "在 $root 下找不到 *-Win64-Shipping.exe。" }
$bin = $exe.Directory.FullName
$ue4ss = Join-Path $bin "ue4ss"
if (-not (Test-Path -LiteralPath $ue4ss)) {
    throw "没有找到 $ue4ss。请先在游戏目录里安装 UE4SS 4.0.0 for UE5.8（见 README 的「安装」与「构建」）。"
}

$mods = Join-Path $ue4ss "Mods"
$target = Join-Path $mods "PukeyGoddessA11y"
New-Item -ItemType Directory -Force -Path $target | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $target "Scripts") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $target "bridge") | Out-Null

# 清掉旧版桥的 dll/deps，避免误加载旧运行时。
Get-ChildItem -LiteralPath (Join-Path $target "bridge") -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -in @("SpeechBridge.dll", "SpeechBridge.deps.json", "SpeechBridge.runtimeconfig.json", "SpeechBridge.pdb") } |
    Remove-Item -Force -ErrorAction SilentlyContinue

# 停掉旧语音桥，避免它锁住 bridge 目录。
Get-Process SpeechBridge -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300

$configTarget = Join-Path $target "Scripts\config.lua"
$hadConfig = Test-Path -LiteralPath $configTarget
if ($hadConfig) {
    Copy-Item -LiteralPath $configTarget -Destination "$configTarget.bak" -Force
}

# 脚本来源：发布包根目录的 Scripts\，或源码仓库的 mod\PukeyGoddessA11y\Scripts\。
$srcScripts = @(
    (Join-Path $Here "Scripts"),
    (Join-Path $Here "mod\PukeyGoddessA11y\Scripts")
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $srcScripts) {
    throw "找不到 Lua 脚本目录（应在发布包的 Scripts\，或仓库的 mod\PukeyGoddessA11y\Scripts\）。"
}
Write-Host "scripts: $srcScripts"
Copy-Item -Path (Join-Path $srcScripts "*.lua") -Destination (Join-Path $target "Scripts") -Force
if ($hadConfig) {
    # 保留玩家已经改过的配置，不用发行默认值覆盖。
    Copy-Item -LiteralPath "$configTarget.bak" -Destination $configTarget -Force
}

# 语音桥可执行文件：发布包 bridge\SpeechBridge.exe，或源码构建产物。
$srcExe = @(
    (Join-Path $Here "bridge\SpeechBridge.exe"),
    (Join-Path $Here "dist\bridge-sc\SpeechBridge.exe"),
    (Join-Path $Here "tools\speech-bridge\bin\Release\net10.0\win-x64\publish\SpeechBridge.exe")
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $srcExe) {
    throw "找不到 SpeechBridge.exe。请下载 Release 发布包，或按 README「构建」先运行 tools\speech-bridge\build.ps1。"
}
Copy-Item -LiteralPath $srcExe -Destination (Join-Path $target "bridge\SpeechBridge.exe") -Force

# NVDA 客户端库：发布包自带；源码仓库不含该二进制，缺失时语音桥会自动回退 SAPI。
$nvdaDll = @(
    (Join-Path $Here "bridge\nvdaControllerClient.dll"),
    (Join-Path $Here "tools\speech-bridge\nvdaControllerClient.dll"),
    (Join-Path $Here "dist\bridge-sc\nvdaControllerClient.dll")
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($nvdaDll) {
    Copy-Item -LiteralPath $nvdaDll -Destination (Join-Path $target "bridge\nvdaControllerClient.dll") -Force
} else {
    Write-Host "提示: 没有找到 nvdaControllerClient.dll（NVDA 支持需要它；没有时会自动回退到 SAPI 朗读）。"
    Write-Host "      需要 NVDA 支持时，请使用 Release 发布包，或参考 README 的「第三方组件」一节。"
}

$modsTxt = Join-Path $mods "mods.txt"
$lines = @()
if (Test-Path -LiteralPath $modsTxt) {
    Copy-Item -LiteralPath $modsTxt -Destination "$modsTxt.bak" -Force
    $lines = Get-Content -LiteralPath $modsTxt | Where-Object { $_ -notmatch '^\s*PukeyGoddessA11y\s*:' }
}
$lines += if ($Disable) { "PukeyGoddessA11y : 0" } else { "PukeyGoddessA11y : 1" }
Set-Content -LiteralPath $modsTxt -Value $lines -Encoding UTF8

Write-Host "游戏目录: $root"
Write-Host "模组目录: $target"
Write-Host ("状态: " + $(if ($Disable) { "已禁用" } else { "已启用（未安装 UE4SS 时请先安装；安装后首次启动见 README）" }))
Write-Host "启动游戏后，在 ue4ss\UE4SS.log 里应看到 [PukeyA11y] loaded。"
Write-Host "热键: J 左转 / L 右转 / K 前方 / P 扫描 / F 注视 / T 交互 / U 局面 / I 界面 / H 焦点 / R 重读 / Y 手牌 / Z X C 选杯 / B 接受 / V 换酒；F1 状态 / F2 整屏 / F6 停止 / F8 帮助。"
Write-Host "完整快捷键表见 README 的「主要快捷键」。"
