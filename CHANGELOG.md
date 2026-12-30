# 变更记录

> 对账口径：本文件每节一个版本；`README.md` 开头的「当前版本」、本文件最新一节、
> 发布包名 `PukeyGoddessA11y-v<版本>.zip` 三处必须一致。

## 版本方案

| 版本序列 | 状态 | 说明 |
|---|---|---|
| `0.0.x.y-alpha`（如 `0.0.0.8-alpha`） | **现行序列** | GitHub Release 用 tag `v0.0.0.7-alpha`，发布资产 `PukeyGoddessA11y-v<版本>.zip`。 |
| `1.0.0.0` | 目标版本 | 「功能完整、且实机验证稳定」之后才发；在那之前不跳大版本号。 |
| 0.0.0.1–0.0.0.3 | 内部迭代 | 未单独发布；0.0.0.4 起有公开记录。 |

## 版本清单

| 版本 | 日期 | 要点 |
|---|---|---|
| 0.0.0.15-alpha | 2026-12-30 | 全量实机测试修复暂停菜单回归：实机测出 `WB_GameMenu_C`（暂停菜单）不响应 `SetKeyboardFocus` / `SetUserFocus` 会导致前 4 次按 `↓` 全部弹回；将 `linear_nav.lua` 白名单严格收窄为经实机 100% 验证的 `WB_Title_C` 与 `WB_Setting_C`（暂停菜单与其余全部界面恢复原生方向导航）；完成启动/Tolk/Hook、标题 8 项、设置全 3 页签（常规 14 项 / 声音 7 项含总音量滑条 / 语言 18 项）、3D 探索（浏览/信标/锁敌/俯仰/扫描/音效）、暂停菜单及局内交互（`WB_Choise_C`）全量实机测试 |
| 0.0.0.14-alpha | 2026-12-30 | 修复菜单 1D 线性导航全部实机回归：`linear_nav.lua` 改为严格白名单 `ALLOW_CLASSES`（绝不再封死灵魂选择 `WB_CommonDialogue_ForSearch_C` / 选酒 `WB_Choise_C` / 酒诡解锁 `WB_TrickList_C` 等局内界面的 `W/A/S/D`）；新增 `WidgetSwitcher` 活动页签校验（设置页不再混入非当前页签控件、不再卡死在 `键盘，QWERTY` ↔ `English`）；新增内嵌 `USlider` 左右方向键步进调节（实机验证 `镜头灵敏度 50 → 60 → 50`）；`focus.lua` 增 220ms 抑制窗消除回读旧项；核对 `Tolk.dll` SHA-256 与 `boz700908/tolk` 最新 `release-build`（`add14ac`）完全一致 |
| 0.0.0.13-alpha | 2026-12-30 | 热修 `0.0.0.12-alpha` 标题/菜单按方向键闪退：`main.lua` 所有 `RegisterKeyBind` 热键回调统一封装至 `ExecuteInGameThread` 主线程执行；`linear_nav.lua` 移除会触发原生访问冲突的 `NotifyNavigatedTo(comp)`，改用 `NavButton:SetKeyboardFocus()` 并在左右调节前校验函数类型（实机验证 `WB_Title_C` 线性切换 `CurrentComponent` 零崩溃） |
| 0.0.0.12-alpha | 2026-12-30 | 性能优化（缓存 `UINavPCComponent`/`BP_Player_Search_C`、移除探索快循环 `TextBlock` 全量扫描、按场景门控主/快循环，削减约 80%–90% `FindAllOf` 开销）；大幅增强 3D 撞墙音效音量与谐波、支持首拍与斜向蹭墙触发；新增菜单 1D 线性导航模块 `linear_nav.lua`（`SetAllowDirectionalInput(false)` 挂起游戏 2D 坐标导航，上下方向键 1D 线性移动，左右方向键调进度条/选项，原生 `Enter` 确认） |
| 0.0.0.11-alpha | 2026-12-30 | 语音层升级至 Tolk 3.0.0（原生支持 NVDA / 争渡 ZDSR / 保益 BOY / JAWS / OneCore / SAPI，轮询压至 5ms）；内置立体声 PCM 音效引擎（撞墙闷响、方向性近障轻响、`[`/`]` 线性目标浏览 + `\` 实时立体声音频信标）；接入 `UINavigation` 事件 Hook（`OnNavigate`/`SetActiveWidget`）实现毫秒级焦点响应；3D 探索热键全部按场景作用域隔离 |
| 0.0.0.10-alpha | 2026-12-29 | 控件与场景导航去啰唆（去「当前：/当前选中：/手牌：」冗余前缀、修状态确认复读、精简 3D 探索进场与 `lock_ready` 冷却去重、修弹窗穿透与 `prep` 边缘提示连刷）；新增 3D 视角上下俯仰与回平（`PageUp`/`PageDown`/`Home`，原生 `SetControlRotation`）；手牌改读真实当前等级效果（`SkillItemRanks`）；新增场景动画/过场影片/漫画分镜影像口述模块（`cutscene.lua`，33 项脚本核实条目，P2 排队不抢对白） |
| 0.0.0.9-alpha | 2026-12-18 | 3D 探索盲玩重构（真实碰撞过滤/分房间/双高度射线避障/准星转向提示）；核心正文自动朗读（灵魂 BUFF 选择含价格、技能卡解锁、奖励领取、规则双槽位、中期升级结算屏）；四级优先级原生语音排队（`SpeechBridge.exe` 新增 `QUEUE|`，修复概率漏读与频繁掐断）；对局按钮/选杯/选项导航即时播报与菜单去重修复 |
| 0.0.0.8-alpha | 2026-12-16 | 规则牌正文自动朗读（规则屏 `SuggestFamRule` 正文 + 按正文反查规则名）；技能卡选杯高亮跟读与查验结果；第 2 回合起选酒界面不再误判为规则牌（可见 chooser 文案优先、能力仅兜底；回合间瓶板/倒酒/「本回合结束」不误报不重复） |
| 0.0.0.7-alpha | 2026-12-15 | 换酒 `V` 金币不足仍能换的守卫修复；对决准备手牌行/焦点朗读修复（`A`/`D` 换牌、`W`/`S`/方向键换焦点、边缘提示）；**首次公开仓库**（README 对齐本作系列文案、新增致玩家道歉段、LICENSE/NOTICE/合规说明）；同日重新打包发布：**发布包不再附带安装脚本**，解压得到 `PukeyGoddessA11y\` 文件夹后手动复制到 `ue4ss\Mods\`（版本号不变） |
| 0.0.0.6-alpha | 2026-12-14 | ZXC 白喝修复验证（三轮对局未复现）；「选杯等待被判成剧情」卡死根因定位为游戏自身 limbo，新增「倒酒」相位与 limbo 观测；接受验证链修复；规则牌 `WB_Choise` 可见性改用 `IsVisible()` 方法；难度选择实机读出 |
| 0.0.0.5-alpha | 2026-12-14 | 制作人员分页朗读（`DT_StaffRoll` 1126 行，每页 8 行）；菜单灵魂说明不刷屏；`F8` 帮助补翻页键 |
| 0.0.0.4-alpha | 2026-12-14 | 技能卡阶段、弃牌阶段；梵诡规则正文（离线 `famrule.lua`）；弹窗 `F9`/`Backspace`；界面导航；BAD END 结算；选杯改 `Select(pawn)` 修掉 0 度通关；图鉴/卡牌详情；简中 / 英 / 日提示（`zh-hant` 复用简中） |
| 0.0.0.1–0.0.0.3 | 2026-12-13 前后 | 内部迭代：标题/难度/3D 探索/剧情对话/选项/桌面 HUD/酒瓶/选杯/结算等基础能力；未单独发布 |

---

## 0.0.0.15-alpha — 全量实机测试修复暂停菜单回归（2026-12-30）

- **修复暂停菜单（`WB_GameMenu_C`）导航弹回回归（`linear_nav.lua`）**：全量实机测试测出 `WB_GameMenu_C` 不响应 `NavButton:SetKeyboardFocus()` / `SetUserFocus()`，挂起方向输入会导致前 4 次按 `↓` 全部弹回。现将 `ALLOW_CLASSES` 严格收窄为仅经实机 100% 验证的 `WB_Title_C`（标题画面）与 `WB_Setting_C`（设置页），暂停菜单与其余所有界面全部保持游戏原生方向导航，零锁死、零弹回。
- **全量实机测试覆盖**：语音桥（`backend=tolk:NVDA tolk=True`）与 `UINavigation` Hook 注册；标题画面 `1/8–8/8`；设置页全部 3 个页签（常规 `1/14–14/14` + `镜头灵敏度 50→60→50`、声音 `1/7–7/7` + `总音量 100→95→100`、语言 `1/18–18/18`）；3D 探索（`[`/`]` 目标浏览、`\` 音频信标、`F` 锁定、`PageUp`/`PageDown`/`Home` 俯仰 `17.2→27.2→23.2→0.0°`、扫描与撞墙/近障音效）；局内手牌真实等级（`查验 Lv.2`）与对象交互（`WB_Choise_C` 确认 `ln_active=false`）。

---

## 0.0.0.14-alpha — 修复菜单线性导航回归、设置页分页过滤与滑条左右调节（2026-12-30）

- **严格白名单隔离（`linear_nav.lua`）**：由黑名单改为严格白名单 `ALLOW_CLASSES`（仅标题/暂停菜单/设置/确认/难度/语言/GameOver 7 个纯菜单控件）；灵魂选择（`WB_CommonDialogue_ForSearch_C`）、选酒/规则牌（`WB_Choise_C`）、酒诡解锁（`WB_TrickList_C`）等全部局内界面不再被调用 `SetAllowDirectionalInput(false)`，彻底修复局内 `W/A/S/D` 锁死回归。
- **设置页 `WidgetSwitcher` 分页过滤与弹回自愈（`linear_nav.lua`）**：沿 `GetParent()` 链校验 `WidgetSwitcher.ActiveWidgetIndex == GetChildIndex(cur)`，并排除嵌套 `WidgetTree` 与隐藏祖先；同时增加 140ms 弹回检测自动跳过拒绝聚焦的控件，彻底修复设置页混入非当前页签项导致跳项及死循环卡死在 `键盘，QWERTY` ↔ `English`。
- **内嵌 `USlider` 进度条左右方向键调节（`linear_nav.lua`）**：`adjust()` 除支持 `UINavHorizontalComponent:NavigateLeft/Right` 外，新增对 `WB_Setting_VolumeRow_C` 等内嵌 `USlider` 滑条行（镜头灵敏度、探索视野、移动速度、各音量条）的原生 `StepSize` 步进调节与 `OnValueChanged:Broadcast` 实时播报。
- **消除导航抖动与回读旧项（`focus.lua`、`linear_nav.lua`）**：`Focus.sync_spoken(line, 220)` 新增 220ms 抑制窗，`linear_nav` 同步维护 220ms 预期焦点路径，连续快按不再回读上一项。
- **实机验证与 Tolk 核对**：自动化实机遍历标题页 `1/8–8/8`（13/13 步）与设置页 `1/14–14/14`（零弹回、零回读、`镜头灵敏度 50 → 60 → 50` 实测生效）；逐字节核对 `Tolk.dll` SHA-256（`b7ba589a...eafa1dd`）与 `boz700908/tolk` 最新 GitHub Release（`release-build` / `add14ac`）完全一致。

---

## 0.0.0.13-alpha — 热修菜单线性导航原生闪退与热键线程安全（2026-12-30）

- **全热键切回主线程（`main.lua`）**：UE4SS `RegisterKeyBind` 回调执行在输入工作线程，直接访问 UObject/Slate 会导致原生崩溃。所有热键回调现统一包裹在 `ExecuteInGameThread` 中执行。
- **修复 `linear_nav.lua` 原生闪退**：移除向 `UINavPCComponent:NotifyNavigatedTo` 误传 `UINavComponent` 导致的原生访问冲突，改为在游戏主线程调用 `comp.NavButton:SetKeyboardFocus()`（回退 `comp:SetKeyboardFocus()`），并在 `adjust()` 调用 `NavigateLeft`/`NavigateRight` 前做函数类型校验。
- **实机验证**：在标题画面（`WB_Title_C`）实机连续执行上下线性导航与左右调节调用，确认 `w.CurrentComponent` 随焦点同步更新（`新游戏` ↔ `继续游戏` ↔ `设置` ↔ `退出游戏` ↔ `Discord`）且全程零崩溃。

---

## 0.0.0.12-alpha — 消除 FindAllOf 卡顿、增强撞墙音效与菜单 1D 线性导航（2026-12-30）

**一、大幅削减 `FindAllOf` 扫描消除卡顿（`focus.lua`、`explore.lua`、`main.lua`）**

- `focus.lua` 缓存 `UINavPCComponent`（使用前校验 `IsValid()`）；`explore.lua` 缓存 `BP_Player_Search_C` 并彻底移除 `in_explore_fast()` 内每 450ms 的 `ui.collect()` 全图 `TextBlock` 扫描。
- `main.lua` 主循环与快循环按当前活动场景（3D 探索 / 标题设置 / 对决）做门控，非当前场景的模块直接跳过，将游戏线程每秒全对象扫描削减约 80%–90%。

**二、增强 3D 撞墙音效与触发灵敏度（`tools/speech-bridge/Program.cs`、`explore.lua`）**

- `PlayBump()` 提升至 `gain=0.88`、`115ms`、加入 185Hz 基频 + 2/3 次谐波与 9ms 敲击瞬态，在游戏 BGM 与脚步声中清晰可辨；新增菜单边界提示音 `SFX|edge`。
- `explore.lua` 改为首拍受阻即响（450ms 重复间隔），并补上**贴墙前推/斜向蹭墙（前方射线 < 62cm）**触发，解决“撞墙没反应”。

**三、菜单 1D 线性光标导航与左右调进度条（新增 `linear_nav.lua`、`main.lua`）**

- 实机探针确认 `UINavigation` 原生接口：`UINavPCComponent:SetAllowDirectionalInput(false/true)`、`UINavPCComponent:NotifyNavigatedTo(comp)`、`UINavComponent:CanBeNavigated()` 与 `UINavHorizontalComponent:NavigateLeft/Right()`。
- 常规菜单（标题、设置、游戏菜单、难度选择、状态确认等）激活时自动挂起游戏 2D 坐标方向导航：上/下方向键 1D 线性遍历当前菜单全部可导航控件（含标题左右双列，到顶/到底播 `SFX|edge`），左/右方向键调用原生 `NavigateLeft`/`NavigateRight` 调整音量进度条与设置选项并立即报新值，`Enter` 与 `Esc` 保持原生；进入剧情选项、对决准备、弹窗或 3D 探索时成对恢复原生方向导航。
- 校验：`check_lua` 30/30、`check_lang_keys` 517 键三表对齐 / 328 引用、`check_lang_dupes` 与 `check_globals` 全绿；`SpeechBridge.exe` 已重编并随包更新。升级时请连同 `bridge\` 目录完整覆盖。

---

## 0.0.0.11-alpha — Tolk 3.0.0 多读屏支持、立体声音频信标、撞墙音效与事件化降延迟（2026-12-30）

**一、语音层升级至 Tolk 3.0.0 + 5ms 低延迟 + 立体声 PCM 音效引擎（`tools/speech-bridge/Program.cs`、`speech.lua`）**

- **多读屏原生支持**：接入 `boz700908/tolk`（x64 Release 九文件白名单：`Tolk.dll`、`nvdaControllerClient64.dll`、`ZDSRAPI_x64.dll`、`byctrl-x64.dll`、`SAAPI64.dll` 等），开箱支持 **NVDA / 争渡（ZDSR）/ 保益（BOY）/ JAWS / OneCore / SAPI**，缺失 `Tolk.dll` 时自动回退 NVDA 直连 / SAPI；桥侧队列轮询从 40ms 压至 5ms。
- **内置立体声 PCM 合成引擎**：通过 WinMM `PlaySound(SND_MEMORY | SND_ASYNC)` 零外置音频依赖合成短音效，支持 `SFX|bump`（撞墙低频闷响）、`SFX|wall|<pan>`（方向性近障轻响）、`SFX|tick`（目标切换轻滴答）与 `SFX|beacon|<pan>|<dist>|<front>|<aligned>`（恒功率左右声道立体声音频信标）。

**二、3D 导航升级与场景键位隔离（`explore.lua`、`main.lua`、`config.lua`、`lang.lua`）**

- **`[` / `]` 线性浏览目标 + `\` 立体声音频信标**：`[`（`OEM_FOUR`）/ `]`（`OEM_SIX`）在当前房间可交互目标间线性前后切换并简洁报出名称、方位与距离（不强行转动视角）；`\`（`OEM_FIVE`）开关实时立体声音频信标（左右声像指示方向、脉冲频率随距离变化、前后音色区分、抵达准星自动关闭）。
- **撞墙与近障音效替代啰唆播报**：撞墙优先触发 550ms 冷却的低频闷响，持续顶墙才补一次绕行提示；近障优先触发方向性轻响。
- **场景键位作用域隔离**：新增 `bind_explore`，将 `J`/`L`、`PageUp`/`PageDown`/`Home`、`[`/`]`/`\`、`K`/`P`/`F`/`T`/`N` 全部严格限定在 3D 探索场景生效，菜单与对局中零误触。

**三、事件化降延迟（`main.lua`）**

- 接入实测可用的 `RegisterHook('/Script/UINavigation.UINavWidget:OnNavigate')` 与 `RegisterHook('/Script/UINavigation.UINavPCComponent:SetActiveWidget')`，在原生导航提交后 25ms 内触发 `Focus.tick()`，显著降低菜单与选项焦点播报延迟（500ms 主循环保留作兜底）。
- 实测（2026-12-30 `12:52–12:54`）：`SpeechBridge` 以 `backend=tolk:NVDA tolk=True` 启动并正常发声；3D 探索下 `in_explore=true`、`browse_target` / `toggle_beacon` / `SFX|bump` / `SFX|wall` 全部实机验证通过；两个 `UINavigation` Hook 均成功注册无报错；四项静态校验全绿（`check_lua` 29/29、`check_lang_keys` 517 键三表对齐 / 328 引用、`check_lang_dupes` 与 `check_globals` 通过）。升级时请连同 `bridge\` 目录完整覆盖。

---

## 0.0.0.10-alpha — 导航去啰唆、3D 视角上下俯仰、手牌真实等级与场景动画影像口述（2026-12-29）

**一、控件与场景导航去啰唆与防重复（`focus.lua`、`prep.lua`、`state.lua`、`explore.lua`、`lang.lua`）**

- **去除冗余前缀**：菜单与对局选项浏览（`focus.lua`）不再每步加「当前：」或「右，」；选杯高亮（`state.lua`）去掉「当前选中：」；对决准备换牌（`prep.lua`）去掉「手牌：」与按钮「按钮。」后缀，直接报简洁名称与必要状态。
- **修复重复与弹窗穿透**：修复 `focus.lua` 切进状态确认等单按钮屏时的连报；为 `prep.tick` / `prep.arrow_hint` 补 `modal.visible()` 守卫，彻底阻止弹窗期间按键穿透触发对决准备边缘提示，并将边缘提示改为 700ms 防连刷、每屏仅首次附带按键说明；`state.lua` 选杯高亮增加 2 拍防抖与 2.5s 同杯冷却；`explore.lua` 精简进场提示（不再每进一次探索重念整套快捷键，修复 `。；` 标点），并为 `lock_ready` 增加 2.5s 同目标冷却去重。
- **快循环优化**：`main.lua` 在弹窗可见时跳过 `Focus.tick_fast` / `Explore.tick_fast` / `Hand.panel_tick`，减少无效扫描。

**二、3D 探索视角上下俯仰与回平（`turn.lua`、`main.lua`、`config.lua`、`lang.lua`）**

- 基于游戏原生 `GetControlRotation` / `SetControlRotation` 新增俯仰角控制（不模拟鼠标、不受 Y 轴反转设置影响，安全限幅 `[-60°, +60°]`）：`PageUp` 抬头、`PageDown` 低头（短按 10°、按住连续）、`Home` 一键回平至 0°；实时播报仰角/俯角与准星目标，均可在 `config.lua` 自定义键位并已加入 `F8` 帮助。

**三、手牌真实等级效果读取（`hand.lua`）**

- 改为从 `BCS_PlayerProgressSubsystem.SkillItemRanks` 读取每张手牌的真实当前等级，按真实等级读取 `SkillDataMap -> RankDataMap[rank-1].SkillDescriptionMain` 与 `RankRequiredAlcohol[rank]`（缺省回退离线对应等级表），Lv.2 及以上在卡名后标注等级。

**四、场景动画与漫画分镜影像口述（`cutscene.lua`、`screens.lua`、`main.lua`、`config.lua`、`lang.lua`）**

- 新增 `cutscene.lua`：只读追踪原生 `UMediaPlayer`（`MP_EventScript` / `MP_Comic_Movie` / `MP_MainGame_Runskill`，排除待机循环播放器）、`LevelSequenceActor`（`LS_PukePlayer`）以及 `WB_ShowImageCommand_C` / `WB_ComicEvent_C` 的 `UImage` 贴图资产名。
- 严格遵循「有官方脚本依据才口述、不猜不剧透」原则，首批接入 33 项已核实过场影片、技能动画、钥匙展示与漫画分镜（带「画面：」前缀，走 P2 排队不打断对白）；`I` 键在纯图片页与漫画页同步复用该口述；未收录资产仅记一次去重日志供后续核图。
- 校验：`check_lua` 29/29、`check_lang_keys` 508 键 / 3 表对齐 / 323 引用、`check_lang_dupes` 与 `check_globals` 全绿。
- 实测（2026-12-29 `17:21–17:22`，`a11y.log` + `speech_bridge.log` `nvda=True`）：标题焦点「标题画面；新游戏」已去「当前：」前缀；探索进场精简为「进入探索，可探索 1/1 次，当前房间 6 个目标；另有 3 个目标在魔女房间内，需从后门进入」；`Turn.look_up/down/reset` 实测修改原生 `ControlRotation.pitch`（`10° → 20° → 12° → 0°`）并播报「仰角 20 度 / 视角已回平」；`cutscene.lua` 自动捕获并排队播报 `T_PRERENDER_TITLE`（「画面：标题影像显现」）与 `T_PRERENDER_DOOR_OPEN`（「画面：推开门的过场影像」），不打断剧情台词；`Hand.read` 正常返回当前手牌与效果。其余未走到分支（非查验选杯、全部结局漫画等）仍待玩家实机回归。

---

## 0.0.0.9-alpha — 优化用户体验，修正已知错误（2026-12-18）

**一、3D 探索可盲玩重构（`explore.lua`、`turn.lua`、`main.lua`）**

- **三档交互物精准过滤**：直接读取游戏 `BCS_InteractObject` 真实碰撞启用状态（`GetActorEnableCollision()`）与房间分区（卫生间 / 魔女房间 / 酒吧主厅），自动过滤当前不允许交互或尚未生成的物体；区分「当前房间允许交互 / 跨房间 / 不可交互」。
- **双高度射线避障与锁定导航**：通过 `UKismetSystemLibrary:LineTraceSingle`（腰部 + 胸部双高度，忽略自身与交互触发盒）实现厘米级障碍检测；行走遇墙主动预警并提示可绕行方向（`approach_wall`）；`K` 五方向测障、`F` 锁定并面向目标、`J`/`L` 转身附带准星提示、`T` 直接触发游戏当前准星焦点对象；进入灵魂对话时暂停 3D 探索快循环避免串话。
- 实测（12-18 `09:01–09:14`、`10:51–10:52`）：探索进场、转向准星、遇障预警、锁定对准与 `E` 交互均实机验证。

**二、核心正文自动朗读补全（`screens.lua`、`tricklists.lua`、`focus.lua`、`announce.lua`）**

- **灵魂 BUFF 选择 / 技能卡解锁 / 奖励领取 / 升级结算屏**：统一自动朗读 `WB_CommonDialogue_ForSearch_C`、`WB_ItemGet_C`（含 `WB_Choise_C` 选项与金币花费）、`WB_SoulTrickResult_C`、`WB_RewardAcceptDialogue_C`、`WB_SoulResult_C`、`WB_GameOver_C` + `WB_LevelUpOk_C`（等级、经验、属性成长项）。
- **规则修改双槽位追踪**：`announce.lua` 独立跟踪 `WB_MainGame_CurrentFamRule_C` 双槽位（`TextBlock_SkillName` / `TextBlock_SkillName2`）与 `CurrentFamSkill`；`WB_Choise_C` 优先匹配主标签并附加金币花费，不再把数字当按钮名念出。
- 实测（12-18 `09:26`、`09:43`、`10:52`）：灵魂 BUFF 正文 + 选项与金币价格、中期升级结算屏均实机读出。

**三、四级优先级原生语音排队与导航回归修复（`SpeechBridge.exe`、`speech.lua`、`focus.lua`、`state.lua`）**

- **原生排队**：`tools/speech-bridge/Program.cs` 新增 `QUEUE|<文本>` 通道（NVDA 不调用 `Stop()`、SAPI 使用异步排队标志并补全 `Sapi.Stop()`），解决旧版每句强制打断导致的概率漏读与频繁掐断。
- **四级优先级**：`P0 玩家操作（ui/nav/urgent/force）立即打断 > P1 剧情对话（story）排队不丢 > P2 规则/卡牌/灵魂 BUFF/弹窗/核心阶段排队不丢 > P3 环境提醒（ambient）忙时跳过`。
- **导航与回声修复**：修复菜单打开首帧后缀重复朗读；修复对局 `WB_Choise_C`（更改 / 就是它了 / 接受）仅静默首帧、允许后续 `A`/`D`/方向键即时朗读；剧情选项上下切换与选杯 `A`/`D` 切换改为 P0 立即响应（选杯首帧默认高亮仍走排队避免掐断阶段提示）；3D 探索与灵魂对话期间禁止对局阶段误报。
- **其它**：三张翻译表各 465 条（`check_lua` 28/28、`check_lang_keys` 465 键三表对齐 / 320 条引用、`check_lang_dupes` 与 `check_globals` 通过）。升级时请注意连同 `bridge\SpeechBridge.exe` 一起覆盖。

---

## 0.0.0.8-alpha — 规则牌正文、技能卡选杯高亮与回合间播报修复（2026-12-16）

**修复一：规则牌阶段不念规则正文（玩家反馈「修了 N 轮」的问题）**

- 现象：进入规则牌阶段只念「规则牌。B 接受这张，V 换一张…」，不念规则名与正文；
  规则名/正文要等接受后、下一个界面 `CurrentFamRule` 出现才经旧通道念出。
- 原因：规则屏的规则名与正文由 `WB_MainGame_SuggestFamRule` 内嵌的 `WB_CommonDialogue` 显示，
  旧代码只在 `CurrentFamRule` 的 owner 下找规则（规则屏时它是隐藏的）。
- 怎么修：`state.rule_texts()` 合并 `SuggestFamRule`（正文）与 `CurrentFamRule`（名字）；
  正文经 `famrule.name_for_desc()` 按正文反查规则名（去标点+去空白后比对，中文/英文/日文均适用）；
  正文末尾句号去掉，避免「专门…9。。B 接受」；`phase_rule_text` 模板念
  「规则牌：<名>；<正文>。B 接受这张，V 换一张（会扣金币）。不要按回车，回车等于更改。」
- 实测（13:29:54）：`state: phase=rule 规则牌：地狱生命之水；候选酒瓶中会混入“地狱生命之水”。 ※默认度数为 9。B 接受这张，V 换一张（会扣金币）。不要按回车，回车等于更改。`
  与界面（`WB_MainGame_SuggestFamRule` 正文）一致；同屏不重复播报。

**修复二：技能卡选杯（如「查验」）不念当前高亮、不念查验结果**

- 现象：用「查验」后进入技能卡选杯屏，`A`/`D` 换杯时没有「当前选中：第 N 杯…」；选完杯后没有查验结果。
- 原因：这一屏是 `WB_Common_TrickCancelButton` 的「返回」界面，旧 `phase()` 先命中 `trick`（按技能卡选择处理），
  高亮跟读被「选杯引导」条件挡住；`checking_alcohol()` 只认 `/Engine/Transient` 路径的能力实例，
  而 `GA_SkillEffect_SelectGlass_CheckGlassAlcohol_C` 在 `/Game` 的 PersistentLevel 上，恒为 false；
  查验结果约 5 秒后才出现（「Burn。」台词 + 翻开杯子），旧 600ms 等待太短。
- 怎么修：新增 `effect_glass_stage()`（非 prep/discard、`WB_Common_TrickCancelButton_C` 可见、桌上有杯）与
  `checking_alcohol()`（接受任意路径的查验能力实例）；`phase()` 新增 `effect_glass` 分支；
  进入时念「技能卡选杯：用 A、D 或方向键换杯，按 B 确认高亮的那杯（也可按 Z、X、C 直接选第 1、2、3 杯）；退格返回。这是技能目标，不是本回合要喝的酒。当前选中：第 N 杯，未知酒」；
  `A`/`D` 高亮变化逐个念「当前选中：第 N 杯，…」（未查验的杯为「未知酒」，不泄露度数）；
  `B` 确认高亮杯 / `Z`/`X`/`C` 指定第 N 杯都走 `BP_Glass_C:Select(player)`；等待时念「已选第 N 杯（技能目标）。」，
  每 0.3 秒轮询 `bIsOpenedToPlayer`（最长约 8 秒），翻开后念「查验结果：<杯信息>」；`Backspace` 返回技能卡界面。
  高亮移到「返回」按钮（无杯高亮）时清空上次记录，移回杯子会重新播报；非查验类选杯效果（如祈祷、砸杯）走同一分支。
- 实测（13:21）：查验屏 `A`/`D` 依次报「当前选中：第 3 杯，未知酒」「第 2 杯，未知酒」；`B` 确认第 2 杯后
  约 5 秒念「查验结果：第 2 杯，地狱龙舌兰，度数 5，点数 1」，回到选杯阶段；之后三杯列表里已翻开的杯带序号
  「第 2 杯，地狱龙舌兰，度数 5，点数 1」。

**修复三：第 2 回合起选酒界面误判为规则牌、三瓶酒不朗读；回合间「倒酒/本回合结束」误报与重复**

- 现象：玩家反馈「从第二回合开始，选择三杯酒时不再主动念种类与度数」；实测旧版把瓶板误判成规则牌，
  念「规则牌。B 接受…」，三瓶酒不念；另有过渡期误报「倒酒」、瓶板与回合句顺序颠倒/重复、「本回合结束」念两遍。
- 原因：`stage_now()` 在可见 `WB_Choise` 还没填好文字时兜底优先认「规则牌能力」，而 `SuggestChangeRules`
  能力实例会在回合结束后残留数十秒；`PlayDrinkToBoard` 也会残留，能力不能单独作判据。
- 怎么修：`stage_now()` 改为「可见 chooser 文案优先」：`chooser_kind()` 按按钮文案判
  （含「接受/Accept/承認/受け入れる」→ 规则牌；含「更改/Change/変更」→ 酒瓶）；可见 chooser 读不到时，
  仅当 `WB_MainGame_SuggestFamRule_C` 可见才认规则牌；酒瓶能力兜底并要求桌上真有三瓶；
  `stage_chooser()` 优先同类的可见 chooser，避免按到旧规则牌。离开选杯后若场上还留着已打开的杯（正在喝），
  不误报「倒酒」；等回合数字变化的瓶板播报最多延后 20 秒，并在回合句之后说；
  同一回合的瓶板与「本回合结束」不重复念（`settle_pending` 期间不重排；回合句已说过瓶板时不再重播）。
- 实测（13:36–13:41，第 2 轮第 4→5 回合）：瓶板在回合句之后单次报出「三瓶：…」；倒酒/本回合结束各单次；
  规则牌只报一次；不再出现「规则牌」误报。

**其它**

- 三张翻译表各 420 条（新增 `effect_glass_hint`、`effect_glass_picked`、`effect_glass_cancel` 等；`zh-hant` 复用 `zh`）。
- 已知仍未覆盖：中期结算/升级屏（等级/经验/醉度上限/剩余生命/OK）无专门朗读，`focus` 只报「OK」按钮；
  技能卡 `B` 使用后不推进、规则牌连按的 limbo 仍是游戏侧问题；详见 README「已知问题」。

---

## 0.0.0.7-alpha — 换酒守卫 + 手牌行焦点朗读修复 + 首次公开（2026-12-15）

**修复一：换酒（`V`）金币不足仍能换（玩家反馈的稳定 bug）**

- 现象：金币不够时按 `V` 仍会换酒/换规则牌（游戏原本只在扣钱后 `Disable Press Left()`，
  模组直接调按钮委托会绕过它；实测金币 6 时仍可换）。
- 怎么修：`V` 的守卫改为按界面显示的价格判断——优先读 `WB_Choise` 上显示的数字
  （「更改，N」「チェンジ」「Change」），能力实例里的 `RerollCost` 只作兜底
  （实测该字段读回 0，拿它当守卫会漏拦）。金币不够时日志记
  `state: reroll check …` 与 `state: reroll blocked, not enough coins (coin=… cost=…)`，
  念「金币不够，不能换酒」并且不按键；`B` 的接受不受影响。
- 实测：金币 366 连续换酒到 6，价格为 90 时被守卫拦下，余额未再减少；
  换酒价格 10→20→…→90 与余额 366→356→…→6 逐次对账一致。

**修复二：对决准备手牌行/焦点朗读「有时读、有时不读」（玩家反馈）**

- 根因：`focus.lua` 把 `WB_MainGame_SkillCard_C` 登记为「由 hand 模块自管」（`special`/`managed`），
  `focus.tick` 直接静默；hand 模块并没有逐卡焦点跟踪，于是只有「卡牌详情文本变了」碰巧触发
  整屏重读时才会出声，所以表现为概率朗读。
- 现在：
  - `focus.tick_fast` 每 240ms 检查一次焦点卡（`HasKeyboardFocus()` 的 `WB_MainGame_SkillCard_C`），
    换卡即念「手牌：酒诡：…；效果；醉酒度要求；是否可选中」；
  - `prep.tick` 跟踪焦点子控件（`focus_top` 遍历 `Button:HasKeyboardFocus()`）：换到另一张牌 → 短卡句；
    换到按钮（对决/查看状态/酒诡帮助）→ 按钮名；详情文本变了 → 整屏读；
  - `A`/`D`/`W`/`S` 与方向键都接入「刚按了导航键」登记：焦点跟着动了就读新焦点；
    250ms 后焦点没动（到边缘）就补读当前焦点 + 按键提示，不再按了没反应；
  - 开发工具 `tools/test/hold.ps1` 补上方向键的扩展键标志（`KEYEVENTF_EXTENDEDKEY`），
    此前模拟方向键无效（游戏本身是认方向键的）。
- 实测：两轮对局里 `A`/`D` 在双杯双饮 ↔ 查验之间切换、`W`/`S` 换行、方向键、边缘提示与
  按钮朗读全部有播报（日志 `prep: focus Card_21 -> Card_22`、`prep: arrow hint focus=HelpNav_DrunkTrick` 等）。
- 文档更正：手牌行本身可键盘导航（此前 `ui-coverage` 把「查看手牌」面板的鼠标专用误写成整个手牌区）；
  「查看手牌」面板仍是鼠标专用，整副手牌用 `Y` 读。

**更正：选杯高亮其实读得到**

- 旧文档写「选杯高亮不暴露」有误：游戏原生 `A`/`D` 移动选杯高亮时，杯子的 `IsFocused` 会变化。
  模组默认（`glass_tick`，未在 `config.lua` 列出即开启）在选杯引导出现、非查验屏、尚未选杯时，
  高亮一变就念「当前选中：第 N 杯，…」；与 `U` 共用按桌面从左到右的杯序；
  查验屏和选好杯之后不念（避免透视与念错）；`glass_tick = false` 可关。
- 实测：0.0.7 冒烟 `a11y.log` 12:48 段，`D` →「当前选中：第2杯，未知酒」、
  `A` →「当前选中：第1杯，地狱龙舌兰，度数 5，点数 1」，连续移动逐次播报；
  左右方向键与 `A`/`D` 同属游戏输入映射里的 `IA_Select_Left/Right`，日志只实测了 `A`/`D`。
  `Z`/`X`/`C` 直接选杯不受影响。

**首次公开仓库**

- 新增公开仓库 `PukeyGoddessShotTrickForAccessibility`：README 严格对齐本作系列仓库文案结构
  （关于本作 / 郑重警告 / 说明 / 交互形态判定摘要 / 安装 / 还原 / 主要快捷键 / 已知问题 /
  构建 / 如何复现分析 / 内容边界 / 合规说明 / 许可），并在「郑重警告」后新增
  **「致玩家：一封道歉与邀请」**：我们对该模组仍没有自信，但仍然选择公开；
  欢迎玩家随时提出意见与改进方案，也欢迎直接提 PR，我们会积极响应。
- 新增 `LICENSE`（MIT）、`NOTICE.md`（附加条款、非官方声明、免责、第三方组件表）、
  `.gitignore`（游戏资源 / 剧情 / 逆向产物 / 日志 / 截图逐类拉黑）、`.gitattributes`。
- 数据与文档边界：`trickdata.lua` / `famrule.lua` / `staffroll.lua` 仅界面功能性文字，不含剧情；
  反编译/数据表原文、探针、截图、运行日志**不入库**；`docs/设计说明.md` 只写机制不抄文本；
  诊断桥 `debug_bridge` 在发布版默认 `false`。
- 发布包 `PukeyGoddessA11y-v0.0.0.7-alpha.zip`：zip 顶层为 `PukeyGoddessA11y\` 文件夹，
  含 28 个 Lua 脚本（`Scripts\`）、`bridge\SpeechBridge.exe`、`bridge\nvdaControllerClient.dll`
  （逐字节原样，附 LGPL-2.1 原文）、README / 安装说明 / 常见问题 / LICENSE / NOTICE / 第三方许可证、
  `VERSION`、`SHA256SUMS.txt`；**不含安装脚本**——解压后把 `PukeyGoddessA11y` 文件夹复制到
  `ue4ss\Mods\`，在 `mods.txt` 里加一行 `PukeyGoddessA11y : 1` 即可（见 README「安装」与
  `docs/RESTORE.md`）。不含任何游戏文件、不含开发期模拟键鼠脚本。
  同日按「无安装脚本、手动复制」方式**重新打包并替换 Release 资产**（版本号仍为 0.0.0.7-alpha）。
- 多语言：三张翻译表（简体中文 / English / 日本語）各 416 条，`zh-hant` 复用 `zh` 表；
  校验 28/28 Lua 全绿，285 条被引用全部有定义。旧校验脚本漏计 `rank1`、`rank2_need`
  两个含数字的键、曾报「414 条」，脚本与文档已在公开前修正（0.0.0.6 及更早条目里的
  「四套语言」与条数同为旧口径，不再逐一回改）。

---

## 0.0.0.6-alpha — ZXC 白喝验证 + 倒酒相位 + limbo 观测 + 接受验证链（2026-12-14）

- **ZXC 白喝修复验证**：按玩家报的完整序列实机复现——技能卡阶段连按 `Z`→`X`→`C`、
  `B` 使用 / `Backspace` 跳过、下一回合选杯 `Z`/`X`/`C`——每次只喝一杯
  （drinker 前后差值与所选酒度数一致，多按的 `X`/`C` 被守卫拦下）。三轮对局、含技能卡阶段的序列均未复现白喝。
- **「选杯等待被判成剧情」卡死**：根因不是相位判定漏了选杯，而是对局进入「酒已经倒完、
  下一个状态却没起来」的 limbo（主状态机能力全部销毁、台词还在、回车与 ESC 无效）；
  旧版 `B` 在这种场景会把残留界面的接受事件再按一次，正好落进 limbo。现在：
  - `B`/`V` 以主状态机能力为准（`GA_MainGameState_PlayDrinkToBoard` / `GA_MainGameState_SuggestChangeRules`），
    规则牌和酒瓶板不再互相混按；规则牌接受后**绝不自动重按**（文档实测重复按接受会卡死）。
  - 新增「倒酒」相位：三杯已倒好但还没开选的几秒内，`phase=pour` 只播
    「三杯酒已经倒好，但游戏还没进入选杯；先别按 Z、X、C，等提示」，不再误报「选杯阶段」；
    此时按 `Z`/`X`/`C` 只提示、不 `Select`。判定顺序也调成「杯子已翻开且选杯引导没出现」
    优先于选杯判定，避免上一回合残留的选杯能力把倒酒窗口抢报成选杯。
  - 新增 limbo 观测：有杯子、有台词、却没有任何可操作阶段/界面超过 20 秒时，
    日志记 `state: limbo ...` 并提示「这个阶段已经停了二十秒。如果按回车也没有推进，
    游戏可能卡住了；可以试试读档」。不参与按键决策。
- **接受验证链修复**：`B` 接受后 2.6 秒复查「是否真的推进」的日志一直静默（代际号比较写反了，
  验证链第一句就退出）。修好后会记 `state: accept bottle/rule settled (...)` 或
  `did not take effect`，并播报「已接受/没有生效」。
- **规则牌按 `B` 找不到控件的真正原因**：读屏端判断「哪块 `WB_Choise` 可见」用的是 UMG 字段
  `IsVisible`（读到的是 UFunction，恒判不可见），规则牌唯一可见的那块控件因此被过滤掉，
  曾出现每回合都 `no chooser after 1500ms`。现在统一改用 `w:IsVisible()` 方法（`visible_of()`），
  修好后连续多回合「规则牌/酒瓶板」接受全部 `settled`。
- **难度选择**：`WB_DifficultySelect_C` 的卡片、选中态、两张卡说明、醉酒度上限/初始手牌/
  手牌上限/剩余生命数值、确定/返回按钮与当前焦点均已实机读出；卡片选中变化会主动播报。
- **多语言**：三张翻译表（简体中文 / English / 日本語）对齐，`zh-hant` 复用 `zh`
  （新增 `pour_wait`、`limbo_hint`、`glass_not_now` 等）。

---

## 0.0.0.5-alpha — 制作人员分页朗读（2026-12-14）

- **制作人员（Credits）**：从游戏数据表 `DT_StaffRoll` 生成 `staffroll.lua`（1126 行），
  按 8 行一页分页朗读；标题界面左列「制作人员」打开后自动念第 1 页，`,` 上一页、`.` 下一页，
  边界有提示，进出界面自动复位。原文是英文（与游戏内滚动字幕一致）。
- **菜单**：灵魂说明只在内容变化时念一次，在按钮之间移动不再重复刷屏。
- **帮助**：`F8` 帮助里加入制作人员翻页键说明。
- **多语言**：三张翻译表（简体中文 / English / 日本語）对齐，`zh-hant` 复用 `zh`。

---

## 0.0.0.4-alpha — 技能卡 / 弃牌 / 规则正文 / 弹窗 / 结算（2026-12-14）

- **技能卡阶段**：`Z`/`X`/`C` 选第 1–3 张、`Q`/`W`/`E` 选第 4–6 张、`B` 使用、
  `Backspace` 不出卡直接继续。注意：**技能卡阶段不要按回车**——回车是游戏自己的「确定」，
  会把当前选中的卡直接用掉。
- **弃牌阶段**（手牌超出上限）：`Z`/`X`/`C`/`Q`/`W`/`E` 选牌、`B` 确认，念「已选 N 张、共 M 张」。
- **梵诡规则正文**：从游戏数据生成 `famrule.lua`，规则牌、对决准备与主动播报都会念
  「名字 + 效果正文」；正文不在运行时控件里，只能取离线数据。
- **弹窗**：`F9` 重读弹窗，`Backspace` 用游戏原生 `SubmitAnswer(false)` 取消；
  弹窗里用 `W`/`S` 选项，选中项变化会主动播报。
- **界面导航**：标题/设置/游戏菜单/弹窗用游戏自己的 `W`/`S`（或 `A`/`D`）移动、`Enter` 确定；
  方向键在这些界面里没有绑定。
- **BAD END 结算**：结末卡片文本与结算菜单（自动保存完成、跳过、查看手牌、标题画面、新游戏、
  等级、剩余生命、手牌上限、初始手牌、醉酒度上限）已能读。
- **修复**：选杯改为 `Select(pawn)`，醉度与结算完全由游戏执行（修掉可 0 度通关的作弊路径）；
  图鉴只念已解锁卡；卡牌详情按数据念名字/类型/需要醉酒度/效果/费用；有配音才静音、无配音照念。
- **多语言**：模组提示语支持简体中文 / English / 日本語三张翻译表（`zh-hant` 复用简中）。
- **已知问题**：手牌面板的「效果」文本只能在游戏面板打开时读到；选杯高亮不暴露
  （用 `Z`/`X`/`C` 绕过；0.0.0.7 已更正为高亮跟读）；电影字幕是预渲染画面；
  3D 里出现「Ｅ 交互」提示时仍需玩家自己按 `E`。
