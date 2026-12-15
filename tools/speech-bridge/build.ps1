# 构建语音桥（SpeechBridge）：自包含单文件 Windows 可执行文件。
# 需要 .NET SDK 10（`dotnet --version` 应 >= 10.0）。
# 用法：
#   pwsh -File tools\speech-bridge\build.ps1
#   pwsh -File tools\speech-bridge\build.ps1 -OutDir "D:\out\bridge-sc"
# 产出：dist\bridge-sc\SpeechBridge.exe（约 70 MB）及其依赖的 nvdaControllerClient.dll（从 tools\speech-bridge\ 复制）。

param(
    [string]$OutDir = "",
    [string]$Runtime = "win-x64"
)

$ErrorActionPreference = "Stop"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Repo = Split-Path -Parent (Split-Path -Parent $Here)
if (-not $OutDir) { $OutDir = Join-Path $Repo "dist\bridge-sc" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

dotnet publish (Join-Path $Here "SpeechBridge.csproj") -c Release -r $Runtime --self-contained true `
    -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:DebugType=None `
    -o $OutDir
if ($LASTEXITCODE -ne 0) { throw "dotnet publish 失败（退出码 $LASTEXITCODE）。" }

# nvdaControllerClient.dll 不是构建产物：源码仓库不含该二进制（LGPL 第三方组件），
# 需要从 NV Access 获取后放到本目录，或直接使用 Release 发布包。缺失时语音桥会自动回退 SAPI。
$dll = Join-Path $Here "nvdaControllerClient.dll"
if (Test-Path -LiteralPath $dll) {
    Copy-Item -LiteralPath $dll -Destination (Join-Path $OutDir "nvdaControllerClient.dll") -Force
    Write-Host "nvdaControllerClient.dll 已复制到 $OutDir"
} else {
    Write-Host "提示: tools\speech-bridge\ 下没有 nvdaControllerClient.dll；构建产物仍可用 SAPI 回退，NVDA 支持需自行补齐该 DLL。"
}
Write-Host "构建完成: $(Join-Path $OutDir 'SpeechBridge.exe')"
