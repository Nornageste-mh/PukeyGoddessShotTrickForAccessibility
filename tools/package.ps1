# 构建公开发布包：dist\PukeyGoddessA11y-v<version>.zip
#
# 说明：
#   - 发布包 = 解压即用的 `PukeyGoddessA11y\` 文件夹（zip 顶层就是该文件夹）。
#     玩家解压后手动把 `PukeyGoddessA11y` 复制到 <游戏>\...\ue4ss\Mods\ 并在
#     mods.txt 里加一行；**发布包不含安装脚本**，不需要运行任何程序。
#   - 发布包不含游戏本体、不含任何游戏资产、不含逆向分析产物、不含开发期探针与日志。
#
# 用法：
#   pwsh -File tools\package.ps1
#   pwsh -File tools\package.ps1 -Version 0.0.8-alpha -BridgeDir "D:\...\dist\bridge-sc"
#
# 依赖：
#   - 语音桥 exe：-BridgeDir 目录下需有 SpeechBridge.exe 与 nvdaControllerClient.dll
#     （默认找本仓库 dist\bridge-sc；也可以指向自定义构建目录，或用 tools\speech-bridge\build.ps1 构建）。
# 输出：
#   dist\PukeyGoddessA11y\             —— 与 zip 内容一致的目录（zip 的顶层文件夹）
#   dist\PukeyGoddessA11y-v<ver>.zip   —— 发布资产
#   SHA256SUMS.txt（包内）与 zip 的 SHA256（终端打印）

param(
    [string]$Version = "0.0.0.11-alpha",
    [string]$BridgeDir = ""
)

$ErrorActionPreference = "Stop"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Repo = Split-Path -Parent $Here
$OutRoot = Join-Path $Repo "dist"
$Pkg = Join-Path $OutRoot "PukeyGoddessA11y"
$Zip = Join-Path $OutRoot ("PukeyGoddessA11y-v{0}.zip" -f $Version)

if (-not $BridgeDir) { $BridgeDir = Join-Path $OutRoot "bridge-sc" }
$bridgeExe = Join-Path $BridgeDir "SpeechBridge.exe"
$nvdaDll = Join-Path $BridgeDir "nvdaControllerClient.dll"
if (-not (Test-Path -LiteralPath $bridgeExe)) {
    throw "找不到语音桥：$bridgeExe。请先构建（tools\speech-bridge\build.ps1）或用 -BridgeDir 指向已有构建。"
}
if (-not (Test-Path -LiteralPath $nvdaDll)) {
    throw "找不到 nvdaControllerClient.dll：$nvdaDll。发布包需要它（LGPL 第三方组件，可随发布包分发，但不入库）。"
}

# 预检：公开目录里不应出现本机路径/私有产物。
$forbidden = @('D:\\DSHWorkspace', 'C:\\Users\\', '实验\\reverse', 'D:\\DSH', 'F:\\Steam\\steamapps', 'E:\\Steam\\steamapps')
$bad = @()
foreach ($f in Get-ChildItem -LiteralPath $Repo -Recurse -File | Where-Object { $_.FullName -notmatch '\\(\.git|dist)\\' -and $_.Extension -in @('.md', '.txt', '.ps1', '.lua', '.py', '.cs', '.csproj') }) {
    $hit = Select-String -LiteralPath $f.FullName -Pattern ($forbidden -join '|') -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) { $bad += ("{0}:{1} {2}" -f $f.FullName.Substring($Repo.Length + 1), $hit.LineNumber, $hit.Line.Trim()) }
}
if ($bad.Count -gt 0) {
    Write-Host "警告: 公开仓库文件里出现疑似私有路径/产物字样（请确认后再发布）："
    $bad | ForEach-Object { Write-Host "  $_" }
}

if (Test-Path -LiteralPath $Pkg) { Remove-Item -LiteralPath $Pkg -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $Pkg "Scripts"), (Join-Path $Pkg "bridge"), (Join-Path $Pkg "licenses"), (Join-Path $Pkg "docs") | Out-Null

# 模组脚本
Copy-Item -Path (Join-Path $Repo "mod\PukeyGoddessA11y\Scripts\*.lua") -Destination (Join-Path $Pkg "Scripts") -Force
# 语音桥与 Tolk 3.0.0 九文件白名单（x64 Release）
Copy-Item -LiteralPath $bridgeExe -Destination (Join-Path $Pkg "bridge\SpeechBridge.exe") -Force
Copy-Item -LiteralPath $nvdaDll -Destination (Join-Path $Pkg "bridge\nvdaControllerClient.dll") -Force
$tolkWhitelist = @('Tolk.dll','Tolk.lib','Tolk.exp','nvdaControllerClient64.dll','SAAPI64.dll','byctrl-x64.dll','byctrl.conf','ZDSRAPI_x64.dll','ZDSRAPI.ini')
foreach ($tf in $tolkWhitelist) {
    $tsrc = Join-Path $BridgeDir $tf
    if (Test-Path -LiteralPath $tsrc) {
        Copy-Item -LiteralPath $tsrc -Destination (Join-Path $Pkg ("bridge\" + $tf)) -Force
    }
}
# 文档与许可（发布包不含安装脚本）
foreach ($doc in @("README.md", "CHANGELOG.md", "LICENSE", "NOTICE.md")) {
    $src = Join-Path $Repo $doc
    if (-not (Test-Path -LiteralPath $src)) { throw "缺少 $doc。" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $Pkg $doc) -Force
}
foreach ($doc in @("安装说明.md", "常见问题.md")) {
    $src = Join-Path $Repo ("mod\package\" + $doc)
    if (-not (Test-Path -LiteralPath $src)) { throw "缺少 mod\package\$doc。" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $Pkg $doc) -Force
}
# 公开文档（固定白名单：设计说明 / 交互形态判定 / 测试问卷 / RESTORE）
foreach ($doc in @("设计说明.md", "交互形态判定.md", "测试问卷.md", "RESTORE.md")) {
    $src = Join-Path $Repo ("docs\" + $doc)
    if (-not (Test-Path -LiteralPath $src)) { throw "缺少 docs\$doc。" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $Pkg "docs\$doc") -Force
}
Copy-Item -Path (Join-Path $Repo "licenses\*") -Destination (Join-Path $Pkg "licenses") -Force
Set-Content -LiteralPath (Join-Path $Pkg "VERSION") -Value $Version -Encoding ASCII

# 防误打包：发布包内不应出现安装脚本或内部文档
if (Test-Path -LiteralPath (Join-Path $Pkg "install.ps1")) { throw "发布包不应包含 install.ps1。" }
foreach ($internal in @("HANDOFF.md", "ui-coverage.md", "README-public.md")) {
    if (Test-Path -LiteralPath (Join-Path $Pkg ("docs\" + $internal))) { throw "内部文档混入发布包：docs\$internal" }
}

# SHA256SUMS（不含自身；UTF8，保证中文文件名正确）
Get-ChildItem -LiteralPath $Pkg -Recurse -File | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | ForEach-Object {
    $rel = $_.FullName.Substring($Pkg.Length + 1).Replace('\', '/')
    $h = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower()
    "$h  $rel"
} | Set-Content -LiteralPath (Join-Path $Pkg "SHA256SUMS.txt") -Encoding UTF8

if (Test-Path -LiteralPath $Zip) { Remove-Item -LiteralPath $Zip -Force }
# 传入目录本身（而非目录\*），zip 顶层即 PukeyGoddessA11y\ 文件夹；玩家解压后直接得到该文件夹。
Compress-Archive -Path $Pkg -DestinationPath $Zip -CompressionLevel Optimal
$zipHash = (Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash.ToLower()
$files = @(Get-ChildItem -LiteralPath $Pkg -Recurse -File)
Write-Host ("发布包: {0}  ({1:N0} 字节, {2} 个文件, zip 顶层目录 PukeyGoddessA11y/)" -f $Zip, (Get-Item -LiteralPath $Zip).Length, $files.Count)
Write-Host ("SHA256: {0}" -f $zipHash)
