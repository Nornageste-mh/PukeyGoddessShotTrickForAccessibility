# 构建公开发布包：dist\PukeyGoddessA11y-v<version>.zip
#
# 用法：
#   pwsh -File tools\package.ps1
#   pwsh -File tools\package.ps1 -Version 0.0.7-alpha -BridgeDir "D:\...\dist\bridge-sc"
#
# 依赖：
#   - 语音桥 exe：-BridgeDir 目录下需有 SpeechBridge.exe 与 nvdaControllerClient.dll
#     （默认找本仓库 dist\bridge-sc；也可以指向自定义构建目录，或用 tools\speech-bridge\build.ps1 构建）。
#   - 发布包不含游戏本体、不含任何游戏资产、不含逆向分析产物。
# 输出：
#   dist\PukeyGoddessA11y\             —— 解压即用的目录（与 zip 内容一致）
#   dist\PukeyGoddessA11y-v<ver>.zip   —— 发布资产
#   SHA256SUMS.txt（包内）与 zip 的 SHA256（终端打印）

param(
    [string]$Version = "0.0.7-alpha",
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
New-Item -ItemType Directory -Force -Path (Join-Path $Pkg "Scripts"), (Join-Path $Pkg "bridge"), (Join-Path $Pkg "licenses") | Out-Null

# 模组脚本
Copy-Item -Path (Join-Path $Repo "mod\PukeyGoddessA11y\Scripts\*.lua") -Destination (Join-Path $Pkg "Scripts") -Force
# 语音桥
Copy-Item -LiteralPath $bridgeExe -Destination (Join-Path $Pkg "bridge\SpeechBridge.exe") -Force
Copy-Item -LiteralPath $nvdaDll -Destination (Join-Path $Pkg "bridge\nvdaControllerClient.dll") -Force
# 安装器与文档
Copy-Item -LiteralPath (Join-Path $Repo "install.ps1") -Destination (Join-Path $Pkg "install.ps1") -Force
foreach ($doc in @("README.md", "CHANGELOG.md", "LICENSE", "NOTICE.md")) {
    $src = Join-Path $Repo $doc
    if (-not (Test-Path -LiteralPath $src)) { throw "缺少 $doc。" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $Pkg $doc) -Force
}
foreach ($doc in @("安装说明.md", "常见问题.md")) {
    $src = Join-Path $Repo ("mod\package\" + $doc)
    if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $Pkg $doc) -Force }
}
# 公开文档（与仓库一致：设计说明 / 交互形态判定 / 测试问卷 / RESTORE）
New-Item -ItemType Directory -Force -Path (Join-Path $Pkg "docs") | Out-Null
Copy-Item -Path (Join-Path $Repo "docs\*.md") -Destination (Join-Path $Pkg "docs") -Force
Copy-Item -Path (Join-Path $Repo "licenses\*") -Destination (Join-Path $Pkg "licenses") -Force
Set-Content -LiteralPath (Join-Path $Pkg "VERSION") -Value $Version -Encoding ASCII

# SHA256SUMS（不含自身）
Get-ChildItem -LiteralPath $Pkg -Recurse -File | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | ForEach-Object {
    $rel = $_.FullName.Substring($Pkg.Length + 1).Replace('\', '/')
    $h = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower()
    "$h  $rel"
} | Set-Content -LiteralPath (Join-Path $Pkg "SHA256SUMS.txt") -Encoding UTF8

if (Test-Path -LiteralPath $Zip) { Remove-Item -LiteralPath $Zip -Force }
Compress-Archive -Path (Join-Path $Pkg '*') -DestinationPath $Zip -CompressionLevel Optimal
$zipHash = (Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash.ToLower()
$files = @(Get-ChildItem -LiteralPath $Pkg -Recurse -File)
Write-Host ("发布包: {0}  ({1:N0} 字节, {2} 个文件)" -f $Zip, (Get-Item -LiteralPath $Zip).Length, $files.Count)
Write-Host ("SHA256: {0}" -f $zipHash)
