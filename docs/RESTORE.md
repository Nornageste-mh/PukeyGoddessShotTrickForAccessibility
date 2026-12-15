# 安装与还原

模组是**加法**：不改动游戏本体逻辑、不改存档，只在 `ue4ss\Mods\` 下多加载一个 Lua 模组目录
（外加一个独立的语音桥进程）。还原 = 把模组目录删掉、把 `mods.txt` 里那一行去掉。

## 安装

1. 关掉游戏。
2. 在发布包解压目录运行 `pwsh -File .\install.ps1`（自动寻找 Steam 库；找不到时加
   `-GameRoot "<Steam 库>\steamapps\common\PUKEY_GODDESS_SHOT_TRICK"`，例如 `D:\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK`）。脚本会：
   - 把 `Scripts\*.lua` 复制到 `<游戏>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\ue4ss\Mods\PukeyGoddessA11y\Scripts\`
     （已有的 `config.lua` 保留）；
   - 把 `bridge\SpeechBridge.exe` 与 `bridge\nvdaControllerClient.dll` 复制到同目录的 `bridge\`；
   - 在 `ue4ss\Mods\mods.txt` 里加一行 `PukeyGoddessA11y : 1`（原文件备份为 `mods.txt.bak`）。
3. 启动游戏。读屏软件应当念出按键/界面提示。确认加载成功可看日志：
   - `ue4ss\Mods\PukeyGoddessA11y\a11y.log` 开头出现 `init` 与 `loaded` 行；
   - `ue4ss\UE4SS.log` 里出现 `[PukeyA11y] loaded`；
   - `ue4ss\Mods\PukeyGoddessA11y\bridge\speech_bridge.log` 出现语音桥启动记录。

想手动安装：把 `Scripts\` 与 `bridge\` 两个目录复制到
`<游戏>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\ue4ss\Mods\PukeyGoddessA11y\`，
再在 `mods.txt` 末尾加 `PukeyGoddessA11y : 1`。

> UE4SS 4.0.0（UE5.8 版）需要玩家自己先装好，并且能正常注入游戏（`ue4ss\UE4SS.log` 有输出）。
> 模组本体是 UE4SS 的 Lua 模组，没有 UE4SS 就加载不了。

## 还原

1. 关掉游戏。
2. 运行 `pwsh -File .\install.ps1 -Disable`（只把 `mods.txt` 里这一行改成 `0`），
   或者手动删掉 `<游戏>\...\ue4ss\Mods\PukeyGoddessA11y\` 整个目录，并删掉 / 注释 `mods.txt` 里那一行。
   有 `mods.txt.bak` 的话直接恢复它。
3. 模组不改游戏本体逻辑、不改存档，**不会留下任何残留**；想彻底清理再删掉 `mods.txt.bak` 即可。

> **不要用 Steam「验证游戏文件完整性」来还原**：模组文件不在 Steam 校验范围内，不会被清掉；
> 若你为 UE4SS 改过游戏本体文件，校验会恢复原版文件，需要按 UE4SS 的说明重装。

## 安装脚本

`install.ps1`（发布包根目录，与仓库根目录是同一份）：

- 自动寻找 Steam 库：注册表 `HKCU/HKLM\Software\Valve\Steam\SteamPath`、
  `steamapps\libraryfolders.vdf` 里的 `"path"`、常见盘符（`C:`–`H:`），
  以及兜底搜索 `*PUKEY*Win64-Shipping.exe`；支持 `-GameRoot` 手动指定。
- 同时支持两种布局：发布包（`Scripts\`、`bridge\`）与仓库（`mod\PukeyGoddessA11y\Scripts\`、
  `dist\bridge-sc\`）。
- 保留已有 `config.lua`；清掉 `bridge\` 里旧版 `SpeechBridge.exe` / `nvdaControllerClient.dll`
  以免锁定；启动前若发现旧 `SpeechBridge.exe` 在运行会先结束它。
- `-Disable` 只停用（`mods.txt` 改 `0`），不删脚本与配置。
- `nvdaControllerClient.dll` 缺失时会提示「NVDA 不可用时回退 SAPI」。

脚本不会改动游戏本体、存档或 Steam 文件；它只写 `ue4ss\Mods\` 下的文件与 `mods.txt`。

## 存档位置（模组不碰）

Steam 云存档 + 本地：
`<Steam>\userdata\<数字ID>\4150720\remote\`（以及游戏自己的存档目录；以游戏实际写入为准）。
模组只读游戏状态、不改存档文件；还原 / 卸载都不影响存档。**建议仍然先备份存档**，
尤其是使用任何第三方工具之前。
