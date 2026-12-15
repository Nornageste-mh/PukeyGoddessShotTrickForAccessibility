# 安装与还原

模组是**加法**：不改动游戏本体逻辑、不改存档，只在 `ue4ss\Mods\` 下多加载一个 Lua 模组目录
（外加一个独立的语音桥进程）。安装 = 把 `PukeyGoddessA11y` 文件夹复制进 `ue4ss\Mods\` 并在
`mods.txt` 里加一行；还原 = 把模组目录删掉、把 `mods.txt` 里那一行去掉。

**发布包不带安装脚本**，也不需要运行任何程序。

## 安装

1. 关掉游戏，把发布包 `PukeyGoddessA11y-v<版本>.zip` 解压到任意目录。解压后得到一个
   `PukeyGoddessA11y\` 文件夹，里面是：
   `Scripts\`（28 个 Lua 脚本）、`bridge\`（`SpeechBridge.exe` + `nvdaControllerClient.dll`）、
   `README.md` / `CHANGELOG.md` / `安装说明.md` / `常见问题.md`、`docs\`（4 份公开文档）、
   `LICENSE` / `NOTICE.md` / `licenses\`、`VERSION`、`SHA256SUMS.txt`。
2. 找到游戏的 `ue4ss\Mods\` 目录：Steam 库中右键游戏 → 管理 → 浏览本地文件，进入
   `PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\ue4ss\Mods\`（不同 Steam 库的目录层级可能多一层
   `PUKEY_GODDESS_SHOT_TRICK`，看到 `Binaries` 再往里即可）。
3. 把解压出来的整个 `PukeyGoddessA11y` 文件夹复制进 `Mods\`。完成后应存在
   `<游戏>\...\Binaries\Win64\ue4ss\Mods\PukeyGoddessA11y\Scripts\main.lua` 与
   `...\Mods\PukeyGoddessA11y\bridge\SpeechBridge.exe`。
4. 用记事本打开 `Mods\mods.txt`，在末尾另起一行加 `PukeyGoddessA11y : 1`
   （已有就不用重复加；没有 `mods.txt` 就新建一个，注意文件名不要变成 `mods.txt.txt`，
   编码 ANSI 或 UTF-8 均可；**不要删掉里面已有的其它行**）。
5. 启动游戏。读屏软件应当念出按键/界面提示。确认加载成功可看日志：
   - `ue4ss\Mods\PukeyGoddessA11y\a11y.log` 开头出现 `init` 与 `loaded` 行；
   - `ue4ss\UE4SS.log` 里出现 `[PukeyA11y] loaded`；
   - `ue4ss\Mods\PukeyGoddessA11y\bridge\speech_bridge.log` 出现语音桥启动记录。

> UE4SS 4.0.0（UE5.8 版）需要玩家自己先装好，并且能正常注入游戏（`ue4ss\UE4SS.log` 有输出）。
> 模组本体是 UE4SS 的 Lua 模组，没有 UE4SS 就加载不了。

## 为什么没有安装脚本

安装只有「解压 → 复制 `PukeyGoddessA11y` 文件夹到 `ue4ss\Mods\` → 在 `mods.txt` 里加一行」三步，
用资源管理器与记事本就能完成，不需要运行任何 `.ps1` / `.exe` 安装器，也少一层出错点。
发布包里唯一的可执行文件 `bridge\SpeechBridge.exe` 是语音桥，由模组在游戏启动后自动拉起
（`Scripts\speech.lua` 里 `start "" /min ... --dir ...`），不需要手动运行，也不随包提供卸载器。

旧版发布包里的 `install.ps1` 已不再随包提供；它可能留下 `mods.txt.bak`
（旧 `mods.txt` 的备份），可以一并删掉。

## 升级（已装过旧版）

1. 关掉游戏。
2. 备份 `Mods\PukeyGoddessA11y\Scripts\config.lua`（改过键位/设置才需要；不改可跳过）。
3. 用新解压的 `PukeyGoddessA11y` 文件夹覆盖 `Mods\PukeyGoddessA11y`（弹窗选替换；
   若提示 `SpeechBridge.exe` 被占用，先在任务管理器结束它再重试）。
4. 把备份的 `config.lua` 放回 `Scripts\`，否则会用发行默认配置（旧的键位/设置会丢）。
5. `mods.txt` 那一行不用动。启动游戏确认 `a11y.log` 开头出现新版本加载记录。

## 还原

1. 关掉游戏。
2. 删掉 `<游戏>\...\ue4ss\Mods\PukeyGoddessA11y\` 整个目录，
   并在 `Mods\mods.txt` 里删掉 / 注释 `PukeyGoddessA11y : 1` 那一行
   （或改成 `PukeyGoddessA11y : 0`，只停用、不删文件）。
3. 模组不改游戏本体逻辑、不改存档，**不会留下任何残留**；日志、配置、语音桥都在
   `PukeyGoddessA11y\` 目录内，随目录一起删除；旧安装留下的 `mods.txt.bak` 也可一并删掉。
   若想保留键位/设置，可在删除前备份 `Scripts\config.lua`。

> **不要用 Steam「验证游戏文件完整性」来还原**：模组文件不在 Steam 校验范围内，不会被清掉；
> 若你为 UE4SS 改过游戏本体文件，校验会恢复原版文件，需要按 UE4SS 的说明重装。

## 存档位置（模组不碰）

Steam 云存档 + 本地：
`<Steam>\userdata\<数字ID>\4150720\remote\`（以及游戏自己的存档目录；以游戏实际写入为准）。
模组只读游戏状态、不改存档文件；还原 / 卸载都不影响存档。**建议仍然先备份存档**，
尤其是使用任何第三方工具之前。
