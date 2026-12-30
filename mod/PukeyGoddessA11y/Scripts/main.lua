-- 酒鬼女神的酒诡 · UE4SS 屏幕阅读器辅助模组
-- 入口：可见文本朗读、剧情缓冲、NVDA 语音桥。

local U = require('util')
local L = require('lang')
local CFG = require('config')
local S = require('speech')
local UI = require('ui')
local Story = require('story')
local Dialogue = require('dialogue')
local Modal = require('modal')
local State = require('state')
local Focus = require('focus')
local Explore = require('explore')
local Turn = require('turn')
local Announce = require('announce')
local Hand = require('hand')
local CardDetail = require('carddetail')
local Tricklists = require('tricklists')
local Menu = require('menu')
local Prep = require('prep')
local Trick = require('trick')
local Bridge = require('bridge')
local Diag = require('diag')
local Cutscene = require('cutscene')
local LinearNav = require('linear_nav')

local mod_dir
do
    local src = debug.getinfo(1, 'S').source or ''
    local script = src:sub(1, 1) == '@' and src:sub(2) or src
    mod_dir = script:match('^(.*)[/\\]Scripts[/\\][^/\\]+$')
end

if mod_dir then
    U.set_log_path(mod_dir .. '\\a11y.log')
    Bridge.set_dir(mod_dir)
end
U.log('init mod_dir=%s', tostring(mod_dir))

S.start()
Story.set_enabled(CFG.auto_story ~= 'off')

local function say_status()
    local list = UI.collect()
    local st = Story.status()
    local sp = S.status()
    local parts = {
        L.t('status_visible', #list),
        L.t('status_buffer', st.text ~= '' and L.t('buffer_has', st.queued) or L.t('buffer_empty')),
        L.t('status_bridge', sp and (sp.ready == '1'
            and (sp.speaking == '1' and L.t('bridge_speaking') or L.t('bridge_ready'))
            or L.t('bridge_no_nvda')) or L.t('bridge_off')),
    }
    S.speak(table.concat(parts, '，'))
    U.log('status: %s', table.concat(parts, ' | '))
end

local function bind(key, name, fn)
    local ok, err = pcall(function()
        RegisterKeyBind(key, function()
            local function run()
                U.log('key: %s', name)
                local ok2, err2 = pcall(fn)
                if not ok2 then U.log('key %s error: %s', name, tostring(err2)) end
            end
            -- UE4SS RegisterKeyBind 回调运行在非游戏线程；转发到游戏线程再访问 UObject/Slate，防止原生崩溃。
            if type(ExecuteInGameThread) == 'function' then
                ExecuteInGameThread(run)
            else
                run()
            end
        end)
    end)
    if not ok then U.log('bind %s failed: %s', name, tostring(err)) end
end

-- 弹窗（教程/确认框）盖住画面时，除了 F9 之外的玩法键都不该“无声地什么都不做”：
-- 玩家按了没反应，只会以为模组坏了。统一给一句“这里有个弹窗，F9 确认”。
local ModalMod
local function modal_visible()
    if ModalMod == nil then ModalMod = require('modal') end
    local ok, v = pcall(function() return ModalMod.visible() end)
    return ok and v == true
end

local function bind_game(key, name, fn)
    bind(key, name, function()
        if modal_visible() then
            S.speak(L.t('modal_confirm_hint', 'F9'), 'ui')
            return
        end
        fn()
    end)
end

-- 3D 探索专用热键：仅在真正处于 3D 探索场景且无弹窗/菜单时响应，避免在菜单或对局中误触发。
local function bind_explore(key, name, fn)
    bind(key, name, function()
        if modal_visible() then return end
        if not Explore.in_explore() then return end
        fn()
    end)
end

-- ============ 键位 ============
-- 社区惯例：常用功能放主字母区，低频开关放 F 区。
-- F11 与 UE 的全屏切换冲突，已彻底移除绑定；F9/F10 保留但不再承担选项操作。
-- 选项请直接用游戏原生方向键 + Enter（实测可通关该环节）。
-- 游戏自己用掉的键：O（InpActEvt_O）、数字 1-4、WASD、E、方向键、Enter、Esc。
-- 想换键不用改代码：在 config.lua 的 keys 表里写 { reread = 'T' } 之类即可。

local KEY_DEFAULTS = {
    ui = 'I', reread = 'R', board = 'U', scan = 'P', focus = 'H',
    left = 'J', right = 'L', look_up = 'PAGE_UP', look_down = 'PAGE_DOWN', look_reset = 'HOME',
    nav_prev = 'OEM_FOUR', nav_next = 'OEM_SIX', beacon = 'OEM_FIVE',
    ahead = 'K', near = 'N', announce = 'M', hand = 'Y',
    face = 'F', interact = 'T', select = 'B', next = 'V', accept = 'B', reroll = 'V',
    glass1 = 'Z', glass2 = 'X', glass3 = 'C', diag = 'G',
    discard5 = 'Q', discard6 = 'W', discard7 = 'E', modal_cancel = 'BACKSPACE',
    credits_prev = 'OEM_COMMA', credits_next = 'OEM_PERIOD',
}

local function key_of(name)
    local cfg = CFG.keys or {}
    local want = cfg[name] or KEY_DEFAULTS[name]
    local k = want ~= nil and Key[want] or nil
    if k == nil then
        U.log('key %s=%s invalid, fallback %s', name, tostring(want), tostring(KEY_DEFAULTS[name]))
        k = Key[KEY_DEFAULTS[name]]
    end
    return k
end

local KEY_LABEL_KEYS = {
    BACKSPACE = 'key_backspace', ENTER = 'key_enter', SPACE = 'key_space',
    OEM_COMMA = 'key_comma', COMMA = 'key_comma',
    OEM_PERIOD = 'key_period', PERIOD = 'key_period',
    OEM_FOUR = 'key_lbracket', OEM_SIX = 'key_rbracket', OEM_FIVE = 'key_backslash',
    PAGE_UP = 'key_page_up', PAGE_DOWN = 'key_page_down', HOME = 'key_home',
}

local function key_name(name)
    local cfg = CFG.keys or {}
    local raw = cfg[name] or KEY_DEFAULTS[name]
    if type(raw) == 'string' then
        local k = KEY_LABEL_KEYS[raw:upper()]
        if k then return L.t(k) end
    end
    return raw
end

bind(Key.F1, 'F1', say_status)

-- I：读当前界面（优先游戏认定的当前菜单，其次整屏）
bind(key_of('ui'), key_name('ui'), function()
    -- 卡牌详情页：数据源比通用拼接准，优先读它。
    local cd = CardDetail.read()
    if cd ~= nil then S.speak(cd, 'ui', true) return end
    -- 难度选择 / Tips / 结局：结构已知但尚未实机验证的整屏界面。
    local sc = require('screens').read()
    if sc ~= nil then S.speak(sc, 'ui', true) return end
    local dlg = require('screens').dialogue_text()
    if dlg ~= nil then S.speak(dlg, 'ui', true) return end
    local f = Focus.read()
    if f ~= nil then S.speak(f, 'ui', true) return end
    -- 3D 场景里没有控件焦点时，读探索状态，别退化成整屏噪音。
    local st = Explore.status()
    if st ~= nil then S.speak(st, 'ui', true) return end
    UI.read_all('ui')
end)

-- R：重读最后一条进缓冲区的文本（缓冲区只收剧情与选项）。
bind(key_of('reread'), key_name('reread'), function()
    if not S.re_read() then
        S.speak(L.t('reread_empty'))
    end
end)

-- U：读当前局面（桌面/选杯/探索都走这一条）
bind_game(key_of('board'), key_name('board'), function() State.read_board() end)

-- P：扫描周围（雷达，仅 3D 探索有效）
bind_explore(key_of('scan'), key_name('scan'), function() Explore.scan() end)

-- H：读当前控件焦点
bind_game(key_of('focus'), key_name('focus'), function()
    local f = Focus.read()
    if f ~= nil then S.speak(f, 'ui', true) else S.speak(L.t('no_control'), 'ui', true) end
end)

-- J / L：键盘转身（AddYawInput，仅 3D 探索有效）。短按 15°，按住连续。
bind_explore(key_of('left'), key_name('left'), function() Turn.left() end)
bind_explore(key_of('right'), key_name('right'), function() Turn.right() end)
-- PageUp / PageDown / Home：3D 视角上下俯仰与回平（仅 3D 探索有效）。
bind_explore(key_of('look_up'), key_name('look_up'), function() Turn.look_up() end)
bind_explore(key_of('look_down'), key_name('look_down'), function() Turn.look_down() end)
bind_explore(key_of('look_reset'), key_name('look_reset'), function() Turn.look_reset() end)
-- [ / ] / \：3D 探索线性浏览目标与立体声音频信标（仅 3D 探索有效）。
bind_explore(key_of('nav_prev'), key_name('nav_prev'), function() Explore.browse_target(-1) end)
bind_explore(key_of('nav_next'), key_name('nav_next'), function() Explore.browse_target(1) end)
bind_explore(key_of('beacon'), key_name('beacon'), function() Explore.toggle_beacon() end)

-- K：正前方是什么（仅 3D 探索有效）
bind_explore(key_of('ahead'), key_name('ahead'), function() Turn.ahead() end)

-- N：走近提醒开关（仅 3D 探索有效）
bind_explore(key_of('near'), key_name('near'), function()
    CFG.explore_nearby = not (CFG.explore_nearby ~= false)
    S.speak(CFG.explore_nearby and L.t('near_on') or L.t('near_off'))
end)

-- M：主动播报开关（金币/点数/规则/轮次/选项）
bind(key_of('announce'), key_name('announce'), function()
    CFG.announce_tick = not (CFG.announce_tick ~= false)
    -- 阶段/回合/结算播报也归这一个开关管：玩家按 M 说「别念了」就是全停。
    CFG.phase_tick = CFG.announce_tick
    S.speak(CFG.announce_tick and L.t('announce_on') or L.t('announce_off'), 'ui')
end)

-- Y：读手牌（技能卡是纯图片，文字只在数据资产里）；手牌面板打开时读面板；弃牌界面读弃牌。
bind_game(key_of('hand'), key_name('hand'), function()
    if Prep.discard_active() then
        S.speak(Prep.discard_read(), 'ui', true)
        return
    end
    if Hand.panel_open() then
        local t = Hand.panel_read()
        if t ~= nil then S.speak(t, 'ui', true) return end
    end
    S.speak(Hand.read(nil, true), 'ui', true)
end)

-- F/T：在附近可交互物之间循环注视、与注视对象交互（仅 3D 探索有效）
bind_explore(key_of('face'), key_name('face'), function() Explore.focus_nearest() end)
bind_explore(key_of('interact'), key_name('interact'), function() Explore.interact() end)

-- 方向键 / A / D / S（以及下面 Q/W/E 里的 W）：实测（hold.ps1 修好扩展键标志后）游戏自己会用
-- 这些键移动焦点。但边缘位置按了没反应，而且焦点移动后的播报要等下一拍 300ms 轮询。这里登记
-- 「刚按了导航键」，让 prep.tick 在焦点没动时补一句「当前焦点 + 按键提示」；焦点动了就由 tick
-- 读新焦点，避免抢话。W 走 discard6 的绑定，在弃牌阶段仍是选第 6 张牌。
local function prep_nav_hint()
    local ok, res = pcall(function()
        if not Prep.visible() then return nil end
        return Prep.arrow_hint()
    end)
    if not ok or res == nil then return end
end
bind(Key.LEFT_ARROW, 'LEFT_ARROW', function()
    if LinearNav.adjust(-1) then return end
    prep_nav_hint()
end)
bind(Key.RIGHT_ARROW, 'RIGHT_ARROW', function()
    if LinearNav.adjust(1) then return end
    prep_nav_hint()
end)
bind(Key.UP_ARROW, 'UP_ARROW', function()
    if LinearNav.step(-1) then return end
    prep_nav_hint()
end)
bind(Key.DOWN_ARROW, 'DOWN_ARROW', function()
    if LinearNav.step(1) then return end
    prep_nav_hint()
end)
bind(Key.A, 'A', prep_nav_hint)
bind(Key.D, 'D', prep_nav_hint)
bind(Key.S, 'S', prep_nav_hint)

-- , / .：制作人员界面翻页（界面上的字幕是蓝图画的，只能读离线数据表的下一页）。
-- 这两个键只在制作人员界面生效，其它时候不占用。
local function credits_page(dir)
    local Staffroll = require('staffroll')
    if not Staffroll.visible() then return end
    local t = (dir < 0) and Staffroll.prev() or Staffroll.next()
    if t ~= nil and t ~= '' then S.speak(t, 'ui', true) end
end
bind(key_of('credits_prev'), key_name('credits_prev'), function() credits_page(-1) end)
bind(key_of('credits_next'), key_name('credits_next'), function() credits_page(1) end)

-- B/V：酒瓶阶段的方向键替代（键盘焦点不跟着走，所以直接调控件的回调）
bind_game(key_of('accept'), key_name('accept'), function()
    -- 技能卡选杯屏（查验/祈祷/砸杯…）：B 确认当前高亮的杯子（原生只认鼠标点杯）。
    if State.effect_glass_stage() then
        State.take_glass_focused()
        return
    end
    -- 技能卡阶段：B 是「使用选中的卡」。
    if Trick.active() then
        local ok, msg = Trick.use()
        S.speak(msg, 'ui', true)
        return
    end
    -- 弃牌界面：B 是「确认弃牌」，没选够就先提示，免得空按没反应。
    if Prep.discard_active() then
        local d = Prep.discard_info()
        if d ~= nil and d.selected < d.need then
            S.speak(L.t('discard_not_ready', d.selected, d.need), 'ui', true)
            return
        end
        Prep.confirm()
        return
    end
    -- 对决准备界面上 B 是「开始对决」，其余时候 B 才是「接受规则牌/酒瓶」。
    if Prep.visible() and Prep.confirm() then return end
    State.accept_bottle()
end)
bind_game(key_of('reroll'), key_name('reroll'), function()
    -- 弃牌界面：V 选第 4 张手牌；否则是酒瓶阶段换一组酒。
    if Prep.discard_active() then
        Prep.discard_toggle(4)
        return
    end
    State.reroll_bottle()
end)

-- Z/X/C：技能卡阶段选第 1/2/3 张；选杯阶段喝第 N 杯；弃牌界面改为选第 1/2/3 张弃牌。
local function glass_or_discard(n)
    -- 技能卡选杯屏（查验/祈祷/砸杯…）：Z/X/C 选第 N 杯「技能目标」，不是选卡。
    if State.effect_glass_stage() then
        State.take_glass(n)
        return
    end
    if Trick.active() then
        local ok, msg = Trick.select(n)
        S.speak(msg, 'ui', true)
        return
    end
    if Prep.discard_active() then
        Prep.discard_toggle(n)
        return
    end
    State.take_glass(n)
end
bind_game(key_of('glass1'), key_name('glass1'), function() glass_or_discard(1) end)
bind_game(key_of('glass2'), key_name('glass2'), function() glass_or_discard(2) end)
bind_game(key_of('glass3'), key_name('glass3'), function() glass_or_discard(3) end)

-- Q/W/E：技能卡阶段选第 4/5/6 张；弃牌界面选第 5/6/7 张。
bind_game(key_of('discard5'), key_name('discard5'), function()
    if Trick.active() then
        local ok, msg = Trick.select(4)
        S.speak(msg, 'ui', true)
        return
    end
    if Prep.discard_active() then Prep.discard_toggle(5) end
end)
bind_game(key_of('discard6'), key_name('discard6'), function()
    if Trick.active() then
        local ok, msg = Trick.select(5)
        S.speak(msg, 'ui', true)
        return
    end
    if Prep.discard_active() then Prep.discard_toggle(6) return end
    -- 对决准备界面里 W 是游戏的「上移焦点」键，登记一下，边缘时也能听到反馈。
    if Prep.visible() then prep_nav_hint() end
end)
bind_game(key_of('discard7'), key_name('discard7'), function()
    if Trick.active() then
        local ok, msg = Trick.select(6)
        S.speak(msg, 'ui', true)
        return
    end
    if Prep.discard_active() then Prep.discard_toggle(7) end
end)

-- F 区：低频
-- F2：整屏文字；在酒诡图鉴里改为“列出全部卡片”，在游戏菜单里改为“按钮清单”。
bind(Key.F2, 'F2', function()
    if Tricklists.visible() then
        local t = Tricklists.read_all()
        if t ~= nil then S.speak(t) return end
    end
    if Menu.visible() then
        local t = Menu.read_buttons()
        if t ~= nil then S.speak(t) return end
    end
    UI.read_all('F2')
end)
bind(Key.F3, 'F3', function()
    if Modal.visible() then Modal.reread() return end
    if not S.re_read() then UI.read_all('F3') end
end)
bind(Key.F4, 'F4', function() Story.re_read() end)
bind(Key.F5, 'F5', function()
    UI.set_auto(not UI.is_auto())
    S.speak(UI.is_auto() and L.t('ui_auto_on') or L.t('ui_auto_off'))
end)
bind(Key.F6, 'F6', function() S.stop() end)
bind(Key.F7, 'F7', function()
    CFG.auto_story = (CFG.auto_story == 'all') and 'off' or 'all'
    Story.set_enabled(CFG.auto_story ~= 'off')
    S.speak(CFG.auto_story == 'all' and L.t('story_all') or L.t('story_unvoiced'))
end)
bind(Key.F8, 'F8', function()
    S.speak(L.t('help',
        key_name('left'), key_name('right'), key_name('ahead'), key_name('scan'),
        key_name('board'), key_name('ui'), key_name('reread'), key_name('focus'),
        key_name('near'), key_name('announce')) .. L.t('help_native')
        .. L.t('help_hand', key_name('hand'))
        .. L.t('help_glass', key_name('glass1'), key_name('glass2'), key_name('glass3'))
    .. L.t('help_bottle_keys', key_name('accept'), key_name('reroll'))
    .. L.t('help_face', key_name('face'))
    .. L.t('help_interact', key_name('interact'))
    .. L.t('help_discard', key_name('glass1'), key_name('glass2'), key_name('glass3'), key_name('reroll'), key_name('accept'))
        .. L.t('help_trick', key_name('glass1'), key_name('glass2'), key_name('glass3'),
            key_name('accept'), key_name('modal_cancel'))
        .. L.t('help_diag', key_name('diag'))
        .. L.t('help_cancel', key_name('modal_cancel'))
        .. L.t('help_pitch', key_name('look_up'), key_name('look_down'), key_name('look_reset'))
        .. L.t('help_beacon', key_name('nav_prev'), key_name('nav_next'), key_name('beacon'))
        .. L.t('help_credits', key_name('credits_prev'), key_name('credits_next')))
end)
bind(key_of('diag'), key_name('diag'), function()
    S.speak(Diag.run())
end)

-- F9：重读弹窗（含当前高亮的是“是”还是“否”）。
-- 不再用 F9 代替“按确认”：原生弹窗的按钮是走 W/A/S/D + Enter 的导航系统，
-- 直接用反射调按钮回调在 WB_Setting_Confirm 上无效（实测点了没反应）。
bind(Key.F9, 'F9', function()
    if Modal.reread() then return end
    S.speak(L.t('no_modal', key_name('board')))
end)

-- Backspace：取消弹窗（只走“否/取消/返回”分支）。
-- 弹窗里按 Enter 会同时激活下面的菜单按钮，弹窗关了又立刻重开；取消键绕开这个坑。
bind(key_of('modal_cancel'), key_name('modal_cancel'), function()
    -- 技能卡选杯屏：Backspace 是「返回/取消这次选杯」。
    if State.effect_glass_stage() then
        Trick.skip()
        S.speak(L.t('effect_glass_cancel'), 'ui', true)
        return
    end
    -- 技能卡阶段：Backspace 是「不出卡，直接继续」。
    if Trick.active() then
        local ok, msg = Trick.skip()
        S.speak(msg, 'ui', true)
        return
    end
    if Modal.cancel() then
        S.speak(L.t('modal_cancelled'), 'ui')
    else
        S.speak(L.t('no_modal', key_name('board')))
    end
end)
bind_game(Key.F10, 'F10', function() State.read_board() end)

local tick_count = 0
local function tick()
    tick_count = tick_count + 1
    local ok, err = pcall(function()
        -- 调试桥只做文件读写，不扫描 UObject，空闲时零开销。
        if CFG.debug_bridge ~= false then Bridge.tick() end
        -- 语音排队：上一条念完了就把攒着的那条放出去（不排队时是空操作）。
        if CFG.speech_tick ~= false then S.tick() end
        -- 弹窗（教程/确认框）读取：只在有弹窗时扫 TextBlock，频率与 UI 相同。
        if CFG.modal_tick ~= false then Modal.tick() end
        -- 先扫一遍界面文本并喂给剧情：选项要先入缓冲，后面的控件焦点才知道该让位。
        if CFG.ui_tick ~= false then
            -- UI.tick 使用与 F2 完全相同的 FindAllOf 路径；不再做根控件查找。
            UI.tick()
            Story.tick()
        end
        -- 按当前活动界面做门控：非当前场景的模块直接跳过，大幅减少游戏线程 FindAllOf 扫描卡顿。
        local in_exp = Explore.in_explore()
        local active_cls = Focus.active_class() or ''
        local in_front_menu = (active_cls == 'WB_Title_C' or active_cls == 'WB_Setting_C' or active_cls == 'WB_Credits_C')

        -- 酒诡图鉴：只在图鉴或灵魂解锁屏活动时检查。
        if CFG.trick_tick ~= false and (active_cls == 'WB_TrickList_C' or active_cls == 'WB_SoulTrickResult_C' or (not in_exp and not in_front_menu and tick_count % 2 == 0)) then
            Tricklists.tick()
        end
        -- 游戏菜单：只在游戏菜单活动时检查。
        if CFG.menu_tick ~= false and (active_cls == 'WB_GameMenu_C' or (not in_exp and not in_front_menu and tick_count % 2 == 0)) then
            Menu.tick()
        end
        -- 场景动画/过场影片/漫画分镜影像口述（仅在资产变化时排队播报，不抢对白）。
        if CFG.audio_description ~= false then Cutscene.tick() end
        -- 难度选择 / 升级结算 / 灵魂 BUFF 对话：仅在非标题/非探索或探索对话框出现时检查。
        if CFG.screens_tick ~= false and (not in_exp or tick_count % 2 == 0) then
            require('screens').tick()
        end
        -- 对决相关模块（Prep / Announce / State / Hand / CardDetail）：在 3D 探索或标题/设置/制作人员屏直接跳过。
        if not in_exp and not in_front_menu then
            if CFG.prep_tick ~= false then Prep.tick() end
            if CFG.announce_tick ~= false then Announce.tick() end
            if CFG.state_tick ~= false then State.tick() end
            if CFG.hand_tick ~= false then Hand.panel_tick() end
            if CFG.card_tick ~= false then CardDetail.tick() end
        end
        -- 成对同步菜单线性导航门控：在常规菜单中挂起游戏 2D 方向导航，离开后立刻恢复。
        LinearNav.sync_gate()
        if CFG.focus_tick ~= false then Focus.tick() end
        -- 制作人员：只在制作人员界面活动时检查。
        if CFG.credits_tick ~= false and active_cls == 'WB_Credits_C' then
            require('staffroll').tick()
        end
        -- 空间探索：仅在非标题/设置屏且每 4 拍（约 2 秒）检查一次。
        if CFG.explore_tick ~= false and not in_front_menu and tick_count % 4 == 0 then
            Explore.tick()
        end
    end)
    if not ok then U.log('tick error: %s', tostring(err)) end
    ExecuteWithDelay(CFG.tick_interval_ms or 300, tick)
end

-- 对话走独立的快循环：一次 FindFirstOf（缓存）+ 几个属性直读，开销接近零，
-- 所以可以把轮询压到 120 毫秒，让新台词几乎立刻开口，而不是等主循环那一拍。
local fast_n, fast_last_clock, fast_sum = 0, 0, 0
local function fast_tick()
    local now_clock = U.clock_ms()
    if CFG.latency_log and fast_last_clock > 0 then
        fast_sum = fast_sum + (now_clock - fast_last_clock)
        fast_n = fast_n + 1
        if fast_n >= 40 then
            U.log('latency: fast_tick n=%d avg=%.0fms target=%dms', fast_n, fast_sum / fast_n,
                CFG.dialogue_interval_ms or 120)
            fast_n, fast_sum = 0, 0
        end
    end
    fast_last_clock = now_clock
    local ok, err = pcall(function()
        Dialogue.tick()
        -- 交互提示（靠近可交互物时的原生提示句）
        Dialogue.tick_approach()
        -- 弹窗盖住界面时跳过手牌与探索快循环，避免后台无效扫描与串话。
        if not modal_visible() then
            if CFG.explore_tick ~= false and Explore.in_explore() then
                -- 3D 探索快循环：准星锁定、高灵敏撞墙音效与立体声音频信标
                Explore.tick_fast()
            else
                -- 非探索期才检查手牌焦点快循环（隔拍约 240ms），探索期零开销
                Focus.tick_fast()
            end
        end
    end)
    if not ok then U.log('fast tick error: %s', tostring(err)) end
    ExecuteWithDelay(CFG.dialogue_interval_ms or 120, fast_tick)
end

-- 该 hook 需要 UFunction InputKey，UE5.8 上注册失败；保留代码仅作记录。
-- 即使未来可用，也不能在回调里 scan UObject：已证实会崩游戏。
-- arm_story_input_hook()

-- 事件驱动：玩家按 Enter/空格/鼠标推进剧情后，延迟读取一次当前剧情文本。
-- 不做周期性 FindFirstOf/FindAllOf，避免电影和关卡加载期间引擎崩溃。
local function arm_story_input_hook()
    local ok, err = pcall(function()
        RegisterHook('/Script/Engine.PlayerController:InputKey', function(self, key, event_type, amount, gamepad)
            if event_type ~= 0 then return end
            ExecuteWithDelay(250, function()
                local ok2, err2 = pcall(function() Story.poll_once() end)
                if not ok2 then U.log('input story error: %s', tostring(err2)) end
            end)
        end)
    end)
    U.log('story input hook=%s err=%s', tostring(ok), tostring(err))
end

-- arm_story_input_hook()  -- 禁用

-- 事件驱动焦点加速（UE4SS RegisterHook 实测存在）：
-- UINavigation 导航/切换活动控件后仅调度一次有界延后（25ms）触发 Focus.tick，
-- 让菜单与选项焦点切换在毫秒级开口，不再苦等 500ms 主循环；500ms 轮询仍作兜底。
local focus_hook_pending = false
local function schedule_focus_read()
    if focus_hook_pending or CFG.focus_tick == false then return end
    focus_hook_pending = true
    ExecuteWithDelay(25, function()
        focus_hook_pending = false
        local ok, err = pcall(function() Focus.tick() end)
        if not ok then U.log('focus hook error: %s', tostring(err)) end
    end)
end

local function arm_focus_hooks()
    for _, fn in ipairs({
        '/Script/UINavigation.UINavWidget:OnNavigate',
        '/Script/UINavigation.UINavPCComponent:SetActiveWidget',
    }) do
        local ok, err = pcall(function()
            RegisterHook(fn, function()
                schedule_focus_read()
            end)
        end)
        U.log('focus hook %s ok=%s%s', fn, tostring(ok), ok and '' or (' err=' .. tostring(err)))
    end
end

ExecuteWithDelay(1000, arm_focus_hooks)
ExecuteWithDelay(1200, tick)
if CFG.dialogue_tick ~= false then ExecuteWithDelay(1400, fast_tick) end
U.log('loaded')
