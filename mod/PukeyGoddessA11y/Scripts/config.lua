-- 用户可编辑配置。改完后重启游戏（当前版本不支持热重载）。
return {
    -- 菜单/UI 可见文本自动朗读（默认关，避免菜单变化刷屏）
    auto_ui = false,

    -- 剧情自动朗读：'auto' = 仅无配音句自动读（需要配音检测，首版未完成）
    --               'off'  = 全部手动
    --               'all'  = 有配音也读（调试用）
    auto_story = 'auto',

    -- 实时字幕（预案 B）出现即朗读；首版未接入
    auto_subtitle = false,

    -- 选项出现时自动朗读
    auto_choices = true,

    -- 模组自身提示语的语言：'auto'（跟随游戏语言）/ 'zh' / 'zh-hant' / 'en' / 'ja'。
    -- 只影响模组念的按钮名、状态、提示；剧情与游戏内文本始终用游戏语言。
    language = 'auto',

    -- 1 秒保护期（毫秒）
    protect_ms = 1000,

    -- 朗读 UI 时最多合并多少条
    max_ui_lines = 40,

    -- 是否把朗读文本同时写入日志，便于排查
    log_speech = true,

    -- 整屏 UMG 文本自动朗读（默认关）：整屏扫描结果含大量隐藏 HUD 噪音，
    -- 而且会和 dialogue/focus 的定向朗读重复。按 F2 可手动整屏朗读。
    ui_tick = false,

    -- 场景动画与漫画分镜影像口述（遵循模组口述规范，不抢读对白）
    audio_description = true,

    -- 扫描间隔（毫秒）
    tick_interval_ms = 500,

    -- 主动播报（金币/点数/规则/轮次/选项出现）
    announce_tick = true,
    -- 每几拍检查一次（1 拍 = tick_interval_ms，默认 4 拍 ≈ 2 秒）
    announce_every = 4,

    -- 3D 探索
    explore_tick = true,      -- 注视物变化时朗读
    explore_radius_m = 12,
    focus_radius_m = 5,      -- F 键循环范围（米）
    focus_max_items = 8,     -- F 键最多循环几个    -- HOME/P 扫描半径
    explore_nearby = true,    -- 走近自动提醒
phase_tick = true,         -- 阶段变化时主动播报（约每 2 秒看一次）
blocked_tick = true,       -- 走不动时提醒（输入有、位移没有）
blocked_samples = 3,       -- 连续几拍判定为被挡住
explore_dull_ttl_s = 600, -- 没反应的交互物停止提示多久（秒）
    explore_near_m = 3,       -- 进入这个半径提醒一次

    -- 其他定向朗读
    dialogue_tick = true,     -- 引擎级剧情整句
    modal_tick = true,        -- 教程/确认弹窗
    focus_tick = true,        -- UINav 当前控件
    speech_tick = true,       -- 模组侧排队泵：上一条没念完先攒着（当前自动播报都走立即类，此开关不影响现有播报）

    -- 对话轮询间隔（毫秒）：只读子系统属性，开销极小；压到 120 是为了让台词
    -- 几乎立刻开口。游戏卡顿时可调回 250。
    dialogue_interval_ms = 120,

    -- 延迟诊断：把每次朗读的毫秒时刻写进 a11y.log（speak@ / latency: 行），
    -- 用于与语音桥日志对齐测量。平时保持 false。
    latency_log = false,

-- 开发期：把每条朗读文本记到 bridge\say.log（盲人回放用），正式包保持 false
say_log = false,

    -- 键位：想避开冲突直接改这里，不用改代码（键名用 UE4SS 的 Key 名，全大写）。
    -- 游戏自己占用的键：O（设置菜单）、Q/E（菜单）、数字 1-4、WASD、E、方向键、Enter、Esc、F11（全屏）。
    keys = {
        glass1 = 'Z', glass2 = 'X', glass3 = 'C',
        -- 手牌超上限的弃牌界面：Z/X/C/V 选第 1-4 张，Q/W/E 选第 5-7 张（只在这个界面生效）。
        discard5 = 'Q', discard6 = 'W', discard7 = 'E',
        ui = 'I',         -- 读当前界面
        reread = 'R',     -- 重读最后一条剧情/选项
        board = 'U',      -- 读局面
        scan = 'P',       -- 扫描周围
        focus = 'H',      -- 读控件焦点
        left = 'J',       -- 左转
        right = 'L',      -- 右转
        look_up = 'PAGE_UP',     -- 3D 视角抬头
        look_down = 'PAGE_DOWN', -- 3D 视角低头
        look_reset = 'HOME',     -- 3D 视角回平（0°）
        nav_prev = 'OEM_FOUR',   -- [：3D 探索上一个目标
        nav_next = 'OEM_SIX',    -- ]：3D 探索下一个目标
        beacon = 'OEM_FIVE',     -- \：开关 3D 立体声音频信标
        ahead = 'K',      -- 前方是什么
        near = 'N',       -- 走近提醒开关
        announce = 'M',   -- 主动播报开关
        hand = 'Y',       -- 读手牌（技能卡）
        accept = 'B',     -- 酒瓶阶段：定下这组酒
        reroll = 'V',     -- 酒瓶阶段：换一组酒
        face = 'F',       -- 注视正前方最近的可交互物
        interact = 'T',   -- 与注视对象交互
        diag = 'G',       -- 界面诊断：把当前可见界面写进日志（排查朗读空白用）
        -- 制作人员（Credits）分页：逗号上一页、句号下一页（只在制作人员界面生效）。
        credits_prev = 'OEM_COMMA',
        credits_next = 'OEM_PERIOD',
        modal_cancel = 'BACKSPACE', -- 弹窗：取消（只按“否/取消/返回”，避免 Enter 误确认）
    },

    -- 开发期调试桥：读 bridge\debug_cmd.txt 执行，写 debug_result.txt。
    -- 发布包默认关闭（不随包提供发令脚本）；排查/开发时在游戏目录的 config.lua 里改成 true。
    debug_bridge = false,
}



