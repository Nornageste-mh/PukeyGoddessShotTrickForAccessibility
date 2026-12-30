-- 控件朗读：读取当前显示在屏幕上的 UMG 菜单/选择控件，并给出当前焦点项。
local U = require('util')
local L = require('lang')

local M = {
    last_sig = nil,
    last_widget = nil,
}

local last_choice_cur = ''

-- 控件类的可读名字（用于朗读与辅助判断）
local CLASS_LABELS = {
    WB_Choise_C = 'ui_choice',
    WB_GameMenu_C = 'ui_game_menu',
    WB_Setting_C = 'ui_settings',
    WB_TutorialDialog_C = 'ui_tip',
    WB_Setting_Confirm_C = 'ui_confirm',
    WB_MainGame_StatusCheck_C = 'ui_status',
    WB_MainGame_HandCheck_C = 'ui_hand',
    WB_MainGame_BeforeStart_V2_C = 'ui_prepare',
    WB_RewardAcceptDialogue_C = 'ui_reward',
    WB_CommonDialogue_C = 'ui_dialogue',
    WB_CommonDialogue_ForSearch_C = 'ui_dialogue',
    WB_ComicEvent_C = 'ui_comic',
    WB_ChoiseSimple_C = 'ui_choices',
    WB_Title_C = 'ui_title',
    WB_Boot_C = 'ui_boot',
    WB_DifficultySelect_C = 'ui_difficulty',
    WB_GameOver_C = 'ui_game_over',
    WB_Ending_C = 'ui_ending',
    WB_Credits_C = 'ui_credits',
    WB_TipsList_C = 'ui_tips',
    WB_LanguageSelect_C = 'ui_language',
    WB_Setting_ChoiceButtonLang_C = 'ui_language_option',
    WB_TrickList_C = 'ui_tricklist',
    WB_TrickList_Card_C = 'ui_trick_card',
    WB_TrickList_RankPanel_C = 'ui_trick_rank',
    WB_SoulTrickResult_C = 'ui_soul_trick',
    WB_SoulResult_C = 'ui_soul_result',
    WB_ItemGet_C = 'ui_item_get',
    WB_LevelUpOk_C = 'ui_level_up',
}

-- 去掉 _C 后缀后的类名 → 中文
local CLEAN_LABELS = {
    WB_Choise = 'ui_choice',
    WB_GameMenu = 'ui_game_menu',
    WB_Setting = 'ui_settings',
    WB_TutorialDialog = 'ui_tip',
    WB_Setting_Confirm = 'ui_confirm',
    WB_MainGame_StatusCheck = 'ui_status',
    WB_MainGame_HandCheck = 'ui_hand',
    WB_MainGame_BeforeStart_V2 = 'ui_prepare',
    WB_RewardAcceptDialogue = 'ui_reward',
    WB_CommonDialogue = 'ui_dialogue',
    WB_CommonDialogue_ForSearch = 'ui_dialogue',
    WB_ComicEvent = 'ui_comic',
    WB_ChoiseSimple = 'ui_choices',
}

-- 组件名后缀 → 中文方向
local DIR_LABELS = {
    Left = 'dir_left',
    Right = 'dir_right',
    Up = 'dir_up',
    Down = 'dir_down',
    Center = 'dir_center',
    Confirm = 'dir_confirm',
    Cancel = 'dir_cancel',
    OK = 'dir_ok',
    Yes = 'dir_yes',
    No = 'dir_no',
    Next = 'dir_next',
    Prev = 'dir_prev',
}

local function is_widget_alive(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function full_name(o)
    local ok, s = pcall(function() return o:GetFullName() end)
    if ok and type(s) == 'string' then return s end
    return ''
end

local function class_label(o)
    local cls = U.class_name(o)
    if cls ~= nil and cls ~= '' then
        local clean = cls:gsub('_C$', '')
        return L.t(CLASS_LABELS[cls] or CLEAN_LABELS[clean] or 'ui_widget'), cls
    end
    local full = full_name(o)
    for name, label in pairs(CLASS_LABELS) do
        if full:find('%.' .. name .. '_', 1, true) then
            return L.t(label), name
        end
    end
    return L.t('ui_widget'), nil
end

-- 该控件在屏幕上是否真的显示
local function widget_shown(o)
    local vis = false
    pcall(function() vis = o:IsVisible() end)
    return vis == true
end

local function text_of_block(t)
    local ok, s = pcall(function() return t:GetText():ToString() end)
    if not ok or type(s) ~= 'string' then return nil end
    if s == '' then return nil end
    if U.is_placeholder(s) then return nil end
    return s
end

-- 收集某个控件自己的所有可见文本块：返回 { {name=, text=, visible=}, ... }
-- 注意：GetFullName 带 "类名 + 空格" 前缀（"TextBlock /Engine/..."），
-- 前缀比较必须用 U.path_of 去掉它，否则永远匹配不上（曾经因此整屏读不到文字）。
local function texts_under(o, only_visible)
    local prefix = U.path_of(o) .. '.'
    if prefix == '.' then return {} end
    local list = {}
    local tbs = FindAllOf('TextBlock') or {}
    for i = 1, #tbs do
        local t = tbs[i]
        local full = U.path_of(t)
        if full:sub(1, #prefix) == prefix then
            local vis = false
            pcall(function() vis = t:IsVisible() end)
            local txt = text_of_block(t)
            if txt ~= nil and (only_visible == false or vis == true) then
                local short = full:sub(#prefix + 1)
                list[#list + 1] = { name = short, text = txt, visible = vis }
            end
        end
    end
    return list
end

local function norm_text(s)
    if s == nil then return '' end
    s = s:gsub('\r', '')
    s = s:gsub('\n+', ' ')
    s = s:gsub('%s+', ' ')
    return s:gsub('^%s+', ''):gsub('%s+$', '')
end

-- 去掉重复（同一段文字被多个文本块重复渲染时只念一次）
local function dedupe_texts(list)
    local seen, out = {}, {}
    for _, it in ipairs(list) do
        local s = norm_text(it.text)
        if s ~= '' and not seen[s] then
            seen[s] = true
            out[#out + 1] = s
        end
    end
    return out
end

-- 从组件名猜方向/含义
local function component_hint(comp)
    if not is_widget_alive(comp) then return nil end
    local name = full_name(comp)
    local short = name:match('([%w_]+)$') or ''
    for token, label in pairs(DIR_LABELS) do
        if short:find(token, 1, true) then
            return L.t(label), token
        end
    end
    return nil, short
end

-- 把一个导航组件自己名下的字段拼成「名称，值」：
-- 设置行的行名在 Label/NavText、取值在 ValueText（音量行则取值也在 NavText）。
local function component_speech(comp)
    if not is_widget_alive(comp) then return nil end
    local by = {}
    for _, it in ipairs(texts_under(comp, false)) do
        local field = it.name:match('([%w_]+)$') or ''
        local v = norm_text(it.text)
        if v ~= '' and not U.is_placeholder(v) and by[field] == nil then
            by[field] = v
        end
    end
    local name = by.Label or by.NavText or by.HeadingTextBlock
    if name == nil then return nil end
    local value = by.ValueText
    if value == nil and by.Label ~= nil and by.NavText ~= nil then
        -- 音量行：Label=总音量、NavText=100
        value = by.NavText
    end
    if value ~= nil and value ~= name then return name .. '，' .. value end
    return name
end

-- 依据组件名找对应文案：例如 NavButtonLeft ↔ TextBox_Left
-- 注意：WB_Choise 同时有 TextBox_Left/Right 和 TextBox_UseMoneyLeft/Right（数字 10/50），
-- 必须优先匹配非 UseMoney 的主标签，避免把金币数“50”当成按钮名念出「当前：右，50」。
local function label_for_component(widget, comp, texts)
    local label, token = component_hint(comp)
    if token ~= nil then
        local chosen = nil
        for _, it in ipairs(texts) do
            if it.name:find('_' .. token, 1, true) and not it.name:find('UseMoney', 1, true) then
                local s = norm_text(it.text)
                if s ~= '' and not s:match('^%d+$') then
                    chosen = s
                    break
                end
            end
        end
        if chosen == nil then
            for _, it in ipairs(texts) do
                if it.name:find('_' .. token, 1, true) and not it.name:find('UseMoney', 1, true) then
                    chosen = norm_text(it.text)
                    break
                end
            end
        end
        if chosen ~= nil and chosen ~= '' then
            -- 若右侧确认带金币花费（如灵魂“喝下”需 50 金币），把价格顺手补在按钮名后
            if token == 'Right' and widget ~= nil then
                local use_r = U.safe(function() return widget.UseMoneyRight end, false) == true
                local coin_r = U.safe(function() return widget.UseMoneyCountRight end, 0) or 0
                if use_r and type(coin_r) == 'number' and coin_r > 0 then
                    chosen = L.t('choice_with_coin', chosen, coin_r)
                end
            end
            return chosen, label
        end
    end
    -- 只有两个文本时按左右顺序配对
    if #texts == 2 and token ~= nil then
        if token == 'Left' or token == 'Up' then return norm_text(texts[1].text), label end
        if token == 'Right' or token == 'Down' then return norm_text(texts[2].text), label end
    end
    -- 回退：组件自带的字段（设置行、菜单按钮都走这里）
    local own = component_speech(comp)
    if own ~= nil then return own, label end
    local ok, s = pcall(function()
        local t = comp.ComponentText
        if t then return t:ToString() end
    end)
    if ok and type(s) == 'string' and s ~= '' and not U.is_placeholder(s) and s ~= 'Button Text' then
        return s, label
    end
    return nil, label
end

-- 找到当前拥有焦点的导航控件：以 UINavPCComponent.ActiveWidget 为准。
-- 缓存 UINavPCComponent 实例（使用前校验 IsValid），避免每拍全量 FindAllOf 引起游戏线程卡顿。
local cached_nav_pc = nil
local cached_nav_pc_at = 0

local function get_nav_pc()
    if is_widget_alive(cached_nav_pc) then return cached_nav_pc end
    local now = U.clock_ms()
    if now - cached_nav_pc_at < 1000 then return nil end
    cached_nav_pc_at = now
    local pcs = FindAllOf('UINavPCComponent') or {}
    for i = 1, #pcs do
        if is_widget_alive(pcs[i]) then
            cached_nav_pc = pcs[i]
            return cached_nav_pc
        end
    end
    cached_nav_pc = nil
    return nil
end

local function find_widget()
    local pc = get_nav_pc()
    if pc == nil then return nil end
    local w = nil
    pcall(function() w = pc.ActiveWidget end)
    if is_widget_alive(w) then return w end
    local sub = nil
    pcall(function() sub = pc.ActiveSubWidget end)
    if is_widget_alive(sub) then return sub end
    return nil
end

M.find_widget = find_widget
M.nav_pc = get_nav_pc
M.component_speech = component_speech
function M.sync_spoken(line, suppress_ms)
    if line == nil or line == '' then return end
    M.last_sig = line
    M.last_spoken = line
    local now = U.clock_ms()
    M.last_spoken_at = now
    if suppress_ms ~= nil and suppress_ms > 0 then
        M.suppress_until = now + suppress_ms
    end
end

-- 从文本块名字里提取方向标签（TextBox_Left → Left）
local function text_dirs(texts)
    local out = {}
    for _, it in ipairs(texts) do
        local token = it.name:match('_(%a+)$') or it.name:match('_(%a+)_')
        if token ~= nil and DIR_LABELS[token] ~= nil then
            if out[token] == nil then
                out[token] = norm_text(it.text)
            end
        end
    end
    return out
end

-- 收集一个控件下的所有导航组件文字（图标按钮没有 TextBlock，只有 NavText 属性）
local function component_labels(w, cur_path)
    local pre = U.path_of(w) .. '.'
    local seen, out = {}, {}
    for _, c in ipairs(FindAllOf('UINavComponent') or {}) do
        local p = U.path_of(c)
        if p:sub(1, #pre) == pre then
            local cls = U.class_name(c)
            -- 当前焦点项由 read_widget 以「当前：…」单独念，这里不重复列。
            -- 语言设置页的 15 个语言按钮平时不念（太长），只念当前聚焦的那个。
            if p == cur_path then
                -- 跳过
            elseif cls == 'WB_Setting_ChoiceButtonLang_C' then
                -- 跳过
            else
                local s = component_speech(c)
                if s ~= nil and s ~= '' and not seen[s] then
                    seen[s] = true
                    out[#out + 1] = s
                end
            end
        end
    end
    return out
end

-- Only the currently focused item: reading the whole screen on every step is
-- noisy and slow (user feedback). Full list stays available via U / H.
local function current_only(w)
    local cur = nil
    pcall(function() cur = w.CurrentComponent end)
    if cur == nil then return nil end
    local texts = texts_under(w, false)
    local cur_text, cur_dir = label_for_component(w, cur, texts)
    if cur_text ~= nil and cur_text ~= '' then return L.t('current_item', cur_text) end
    if cur_dir ~= nil and cur_dir ~= '' then return L.t('current_dir', cur_dir) end
    return nil
end

-- 读取某个导航控件的文字；没有内容时返回 nil
local function read_widget(w)
    local label = class_label(w)
    local texts = texts_under(w, false)
    local cur_path = nil
    pcall(function() cur_path = U.path_of(w.CurrentComponent) end)
    -- 有导航组件时优先念“组件自身的标签”（设置行=名称+取值、按钮=按钮名），
    -- 这比把每个 TextBlock 都念出来短得多，也不会把取值单独漏成一句。
    local comps = component_labels(w, cur_path)
    local items = #comps > 0 and comps or dedupe_texts(texts)

    local cur = nil
    pcall(function() cur = w.CurrentComponent end)
    local cur_text, cur_dir = label_for_component(w, cur, texts)

    local dirs = text_dirs(texts)
    local order = { 'Up', 'Down', 'Left', 'Right', 'Center' }
    local pairs_spoken = {}
    for _, token in ipairs(order) do
        if dirs[token] ~= nil and dirs[token] ~= '' then
            pairs_spoken[#pairs_spoken + 1] = L.t('dir_item', L.t(DIR_LABELS[token]), dirs[token])
        end
    end

    local parts = {}
    if #pairs_spoken >= 2 then
        parts[#parts + 1] = table.concat(pairs_spoken, '，')
    elseif #items > 0 then
        if not (#items == 1 and cur_text ~= nil and items[1] == cur_text) then
            parts[#parts + 1] = table.concat(items, '，')
        end
    end
    if cur_text ~= nil and cur_text ~= '' then
        parts[#parts + 1] = L.t('current_item', cur_text)
    elseif cur_dir ~= nil and cur_dir ~= '' then
        parts[#parts + 1] = L.t('current_dir', cur_dir)
    end
    if #parts == 0 then return nil end
    return label .. '；' .. table.concat(parts, '；')
end

-- 屏幕上可见的 UI 文字（回退：没有导航控件时使用）
local SCREEN_SKIP_OWNER = {
    'WB_MainGame_Board', 'WB_Coin', 'OperateGuide', 'InteractInputButton',
    'WB_SearchMode_C', 'WB_MainGame_DrinkDeckBonus',
    -- HUD 固定标签：owner 名不随语言变化，比匹配中文文案可靠
    'SelectGlassGuide', 'StatusCheckButton', 'GameMenuOpenButton', 'WB_Guide',
}
-- 这些是桌面/HUD 的固定标签：它们由 state.read_board 按结构朗读，
-- 放进整屏回退里只会在不相干的界面（酒瓶阶段、3D 探索）冒充“当前选项”。
local SCREEN_SKIP_TEXT = { 'TURN', 'FEMME', 'YOU' }

local function screen_blocked(item)
    local owner = item.owner or ''
    for _, k in ipairs(SCREEN_SKIP_OWNER) do
        if owner:find(k, 1, true) then return true end
    end
    local t = norm_text(item.text)
    for _, k in ipairs(SCREEN_SKIP_TEXT) do
        if t == k then return true end
    end
    if t:match('^[%d%%%+%-%.]+$') then return true end
    if #t <= 1 then return true end
    return false
end

function M.screen_text(limit)
    local ok, ui = pcall(require, 'ui')
    if not ok then return '' end
    local ok2, list = pcall(ui.collect)
    if not ok2 or type(list) ~= 'table' then return '' end
    local seen, parts = {}, {}
    for _, item in ipairs(list) do
        local t = norm_text(item.text)
        if t ~= '' and not seen[t] and not U.is_placeholder(t) and not screen_blocked(item) then
            seen[t] = true
            parts[#parts + 1] = t
            if #parts >= (limit or 10) then break end
        end
    end
    return table.concat(parts, '，')
end

-- 把某个控件自己的文本块拼成一句（供选项按钮、对话控件等复用）
function M.text_of(w)
    if not is_widget_alive(w) then return '' end
    local items = dedupe_texts(texts_under(w, false))
    return table.concat(items, '，')
end

-- 控件内部真正的 Slate 按钮（UButton 的类名是 “Button”，不是 “UButton”）
function M.first_button(w)
    if not is_widget_alive(w) then return nil end
    local prefix = U.path_of(w) .. '.'
    local btns = FindAllOf('Button') or {}
    for i = 1, #btns do
        local b = btns[i]
        local fn = U.path_of(b)
        if fn:sub(1, #prefix) == prefix then return b end
    end
    return nil
end

-- 设置界面的页签（常规/声音/语言）：它们不是导航组件，得单独取 Label
local function settings_tabs(w)
    local out = {}
    for _, it in ipairs(texts_under(w, false)) do
        if it.name:find('Tab', 1, true) and it.name:find('Label', 1, true) then
            local s = norm_text(it.text)
            if s ~= '' and not U.is_placeholder(s) then out[#out + 1] = s end
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, '，')
end

-- 有专属模块的控件：读它们自己的实现，不用通用拼接（否则会读进占位文本）
local SPECIAL = {
    { 'WB_TrickList_C', 'tricklists' },
    { 'WB_SoulTrickResult_C', 'tricklists' },
    { 'WB_GameMenu_C', 'menu' },
    { 'WB_MainGame_BeforeStart_V2_C', 'prep' },
    { 'WB_MainGame_SkillCard_C', 'hand' },
    { 'WB_MainGame_SelectSkillItem_C', 'carddetail' },
    { 'WB_DifficultySelect_C', 'screens' },
    { 'WB_SoulResult_C', 'screens' },
    { 'WB_RewardAcceptDialogue_C', 'screens' },
    { 'WB_ItemGet_C', 'screens' },
    { 'WB_LevelUpOk_C', 'screens' },
    { 'WB_GameOver_C', 'screens' },
    { 'WB_TipsList_C', 'screens' },
    { 'WB_Ending_C', 'screens' },
    { 'WB_CommonDialogue_ForSearch_C', 'screens' },
    { 'WB_Credits_C', 'staffroll' },
}

-- 返回 text, managed（managed=true 表示该模块自己负责 tick 播报）
local function special_read(w)
    local cls = U.class_name(w) or ''
    for _, e in ipairs(SPECIAL) do
        if cls:find(e[1], 1, true) then
            local ok, mod = pcall(require, e[2])
            if ok and type(mod.read) == 'function' then
                local text = mod.read(w)
                if text ~= nil and text ~= '' then return text, true end
            end
            return nil, true
        end
    end
    if cls:find('WB_Setting_C', 1, true) then
        local line = read_widget(w)
        local tabs = settings_tabs(w)
        if line == nil then return nil, false end
        if tabs ~= nil then
            -- 去掉开头的类名，换成「设置；页签：…」
            local body = line:match('^[^；]+；(.*)$') or line
            return L.t('settings') .. '；' .. L.t('tabs', tabs) .. '；' .. body, false
        end
        return line, false
    end
    return nil, false
end

-- 当前游戏认定在接收导航的控件类型（没有就返回 nil）。
-- 其它模块靠它判断“自己是不是当前界面”，避免读到被盖住的旧控件。
function M.active_class()
    local w = find_widget()
    if w == nil then return nil end
    return U.class_name(w)
end

-- 当前拥有焦点的控件对象本体（其它模块靠路径前缀判断“这个屏是不是真的在前面”）。
function M.active_widget()
    return find_widget()
end

function M.read(quiet)
    -- 弹窗盖在任何控件之上，此时焦点在弹窗里，先读弹窗。
    local md = require('modal')
    if md.visible() then
        local d = md.current()
        if d ~= nil and d.text ~= '' then return d.text end
    end
    local w = find_widget()
    if w ~= nil then
        local special = special_read(w)
        if special ~= nil then return special end
        local line = read_widget(w)
        if line ~= nil then return line end
    end
    local s = M.screen_text()
    if s ~= '' then return s end
    return nil
end

function M.status()
    local t = M.read()
    if t == nil then return L.t('no_menu') end
    return t
end

-- 选项列表控件（「选项；A，B；当前：C」）：只记当前项，并在它变化时念一句。
-- 返回 true 表示这一行就是选项列表，调用方不要整句念出来。
function M.note_choice(cur)
    if cur ~= nil and cur ~= '' then
        last_choice_cur = cur
        U.choice_current = cur
    end
end

local function track_choice_cur(w, line)
    local cls = w ~= nil and (U.class_name(w) or '') or ''
    local opt_prefix = L.t('focus_choice')
    local is_choice = (cls == 'WB_ChoiseSimple_C')
        or (opt_prefix ~= '' and line ~= nil and line:sub(1, #opt_prefix) == opt_prefix)
    if not is_choice then return false end
    local cur = w ~= nil and current_only(w) or nil
    if cur == nil or cur == '' then return false end
    cur = U.trim(cur)
    if cur ~= '' then U.choice_current = cur end
    if cur ~= '' and cur ~= last_choice_cur and U.choice_visible then
        last_choice_cur = cur
        require('speech').speak(L.t('choice_moved', cur), 'nav')
    end
    return true
end

-- 每次 tick 调用：控件或焦点变化时朗读一次
function M.tick()
    if M.suppress_until ~= nil and U.clock_ms() < M.suppress_until then
        return
    end
    -- 弹窗由 modal 模块自己播报，这里让位，否则同一段文字会被念两遍。
    if require('modal').visible() then
        M.last_sig = nil
        return
    end
    -- 手牌面板由 hand 模块自己播报（整页卡名+效果），这里让位，否则「手牌查看；当前：返回」会抢在卡面前面。
    local Hand = require('hand')
    if Hand.panel_open ~= nil and Hand.panel_open() then
        M.last_sig = nil
        return
    end
    -- 剧情选项由 state/story 播报（带「方向键选择，回车确认」），这里别重复念选项列表，
    -- 但要把「当前项」记下来并播报它的变化，否则按方向键换选项时完全没有反馈。
    if require('story').choice_active() or require('util').choice_visible then
        M.last_sig = nil
        local w0 = find_widget()
        if w0 ~= nil then
            local line0 = read_widget(w0)
            track_choice_cur(w0, line0)
        end
        return
    end
    local w = find_widget()
    if w == nil then
        M.last_sig = nil
        M.last_widget = nil
        M.last_class = nil
        return
    end
    M.last_widget = U.path_of(w)
    local line, managed = special_read(w)
    if managed then
        -- 专属模块自己 tick 播报，这里只清状态避免重复
        M.last_sig = nil
        M.last_class = nil
        return
    end
    -- Speak only the current item; prefix with the screen name when the screen changes.
    local brief = current_only(w)
    local cls_now = U.class_name(w) or ''
    local first_screen = (M.last_class ~= cls_now)
    if brief ~= nil then
        if first_screen then
            M.last_class = cls_now
            local lbl = class_label(w)
            line = (lbl ~= '' and lbl ~= brief) and (lbl .. '；' .. brief) or brief
        else
            line = brief
        end
    else
        M.last_class = nil
        if line == nil then line = read_widget(w) end
    end
    if line == nil then
        M.last_sig = nil
        return
    end
    -- 灵魂 BUFF 选择屏（WB_CommonDialogue_ForSearch_C）与 WB_Choise_C 同时打开时，
    -- 首帧由 screens.tick 自动念完整 BUFF 正文 + 选项，这里静默登记初始焦点，
    -- 避免「选择；不喝」把刚念出来的灵魂 BUFF 正文掐断；后续 A/D 切换照常播报。
    if first_screen and cls_now == 'WB_Choise_C' and require('screens').search_dialogue_visible() then
        M.last_sig = brief or line
        return
    end
    -- 「选项；A，B，？」这种是选项列表的控件读法，真正该听的是 state 播报的「剧情选项：…」。
    if track_choice_cur(w, line) then
        M.last_sig = brief or line
        return
    end
    last_choice_cur = ''
    -- 酒瓶阶段的「更改 / 就是它了」与规则牌阶段的「更改 / 接受」首帧由 state.observe 整屏播报，
    -- 这里只静默登记首帧默认焦点（brief），避免刚进入阶段时抢话；
    -- 后续玩家按 A/D 或方向键在左右按钮之间切换时（first_screen == false），照常走 nav 立即播报。
    local change_word = L.t('change_word')
    local accept_word = L.t('accept_word')
    local full_w_text = (cls_now == 'WB_Choise_C') and M.text_of(w) or line
    if first_screen and change_word ~= '' and full_w_text:find(change_word, 1, true) ~= nil
        and ((accept_word ~= '' and full_w_text:find(accept_word, 1, true) ~= nil)
            or full_w_text:find('就是它了', 1, true) ~= nil
            or full_w_text:find('Lock In', 1, true) ~= nil
            or full_w_text:find('これで勝負', 1, true) ~= nil) then
        M.last_sig = brief or line
        return
    end
    local sig = brief or line
    if sig ~= M.last_sig then
        -- 同一个控件在淡出/重建时会先念「标题；新游戏」再念一遍短的「新游戏」：
        -- 后者是前者的前缀或后缀，3 秒内不再重复。
        local now_ms = U.clock_ms()
        local prev = M.last_spoken or ''
        if prev ~= '' and now_ms - (M.last_spoken_at or 0) < 3000
            and (prev:sub(1, #line) == line or prev:sub(-#line) == line) then
            M.last_sig = sig
            return
        end
        M.last_spoken, M.last_spoken_at = line, now_ms
        M.last_sig = sig
        -- 切屏首帧走排队（panel），同一屏内玩家手动移动焦点走立即打断（nav）
        require('speech').speak(line, first_screen and 'panel' or 'nav')
        U.log('focus: ' .. line)
    end
end

-- 出牌/选卡/弃牌阶段：游戏的键盘焦点会落到一张张手牌上（方向键/WASD 换卡）。
-- hand 模块没有 per-card 的 tick，主循环 300ms 轮询容易漏掉快速换卡，
-- 所以这里用快循环补：焦点换到新卡就念「卡名、需要醉酒度、基础效果」。
-- find_widget() 每次都要扫一遍 UINavPCComponent，所以隔一拍查一次（约 240ms），
-- 在弱机上别跟主循环抢开销。
local fast_card_n = 0
function M.tick_fast()
    fast_card_n = fast_card_n + 1
    if fast_card_n % 2 ~= 0 then return end
    local w = find_widget()
    local cls = w ~= nil and U.class_name(w) or nil
    if cls == nil or not cls:find('WB_MainGame_SkillCard_C', 1, true) then
        M.last_card_path = nil
        return
    end
    local path = U.path_of(w)
    if path == '' or path == M.last_card_path then return end
    M.last_card_path = path
    local ok, text = pcall(function() return require('hand').read(w, true) end)
    if ok and text ~= nil and text ~= '' then
        require('speech').speak(text, 'nav')
        U.log('focus: card ' .. text:sub(1, 160))
    end
end

return M
