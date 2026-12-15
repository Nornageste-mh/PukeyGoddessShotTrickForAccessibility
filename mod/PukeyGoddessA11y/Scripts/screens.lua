-- screens.lua：尚未实机验证的整屏界面读取（难度选择 / Tips 列表 / 结局标题）。
-- 字段结构来自 KismetDump 静态导出与 usmap：
--   BCS_DifficultySelectDialog（super BCS_SettingConfirmDialog）:
--     Card_Normal / Card_Hard / Text_AlcoholMax / Text_LP /
--     Text_InitialHandCount / Text_HandLimit / SelectedDifficulty
--   BCS_DifficultyCard（super UINavComponent）: Difficulty / TitleText / DescriptionText
--   WB_TipsList: PageText / NextPageButton / PreviousPageButton，子项 WB_TipsList_Entry 的 EntryText
--   WB_Ending: NameText，CommonFrame 的子控件里写 BAD END 之类
-- 这些界面很少出现，读法以静态结构为准，首次实机遇到时再校正。
local L = require('lang')
local U = require('util')

local M = {}

local function live_widget(cls)
    local ok, list = pcall(function() return FindAllOf(cls) end)
    if not ok or type(list) ~= 'table' then return nil end
    for _, w in ipairs(list) do
        local path = U.path_of(w)
        if path ~= nil and U.is_visible(w) then
            return w
        end
    end
    return nil
end

-- FText 属性 / TextBlock 都尽量取出字符串。
local function ftext(v)
    if v == nil then return '' end
    if type(v) == 'string' then return U.trim(v) end
    local s = U.call(v, 'ToString')
    if type(s) == 'string' then return U.trim(s) end
    return ''
end

local function field_text(widget, name)
    if widget == nil then return '' end
    local f = U.safe(function() return widget[name] end, nil)
    if f == nil then return '' end
    local t = U.call(f, 'GetText')
    if t ~= nil then
        local s = ftext(t)
        if s ~= '' and not U.is_placeholder(s) then return s end
    end
    local s = ftext(f)
    if s ~= '' and not U.is_placeholder(s) then return s end
    return ''
end

-- 按钮文字：UINav 按钮的文字挂在 NavText 上（直接对按钮取 GetText 会拿到空或路径）。
local function button_label(w, key, fallback)
    if w == nil then return fallback end
    local btn = U.safe(function() return w[key] end, nil)
    if btn == nil then return fallback end
    local nav = U.safe(function() return btn.NavText end, nil)
    if nav ~= nil then
        local t = U.text_of(nav)
        if t ~= '' and not U.is_placeholder(t) then return t end
    end
    return fallback
end

local function child_texts(widget)
    local out = {}
    if widget == nil then return out end
    local ok = pcall(function()
        local texts = {}
        widget:ForEachProperty(function(prop, value)
            local cls = U.class_name(value) or ''
            if cls:find('TextBlock', 1, true) or cls:find('BCS_FitTextBlock', 1, true) then
                local t = U.text_of(value)
                if t ~= '' and not U.is_placeholder(t) then texts[#texts + 1] = t end
            end
            return false
        end)
        out = texts
    end)
    if not ok then return {} end
    return out
end

local function card_line(card, fallback_name, selected)
    if card == nil then return nil end
    local title = field_text(card, 'TitleText')
    local desc = field_text(card, 'DescriptionText')
    if title == '' then title = fallback_name or '' end
    if title == '' and desc == '' then return nil end
    if selected then return L.t('diff_selected_line', title, desc) end
    return L.t('diff_card', title, desc)
end

-- 难度卡是否被选中：对勾 Image_Check 的可见性与 SelectedDifficulty 同步（实机核对过）。
local function card_selected(card)
    if card == nil then return false end
    local chk = U.safe(function() return card.Image_Check end, nil)
    if chk == nil then return false end
    return U.call(chk, 'IsVisible') == true
end

-- UINav 当前焦点的控件名（Card_Normal / Card_Hard / YesButton / NoButton）。
local function widget_tail(w)
    if w == nil then return nil end
    local c = U.safe(function() return w.CurrentComponent end, nil)
    local p = c ~= nil and U.path_of(c) or nil
    if p == nil then return nil end
    return p:match('%.([%w_]+)$')
end

-- 难度界面的焦点叫什么：卡片取 TitleText，按钮取按钮文字。
local function difficulty_focus_label(w)
    local tail = widget_tail(w)
    if tail == nil then return nil, nil end
    local card = U.safe(function() return w[tail] end, nil)
    if tail == 'Card_Normal' or tail == 'Card_Hard' then
        local title = card ~= nil and field_text(card, 'TitleText') or ''
        if title == '' then title = tail == 'Card_Hard' and 'Hard' or 'Normal' end
        return title, 'card'
    end
    if tail == 'YesButton' then
        return button_label(w, 'YesButton', L.t('dialog_yes')), 'button'
    end
    if tail == 'NoButton' then
        return button_label(w, 'NoButton', L.t('dialog_no')), 'button'
    end
    return tail, 'button'
end

function M.difficulty()
    local w = live_widget('WB_DifficultySelect_C')
    if w == nil then return nil end
    local parts = { L.t('diff_title') }
    local normal = U.safe(function() return w.Card_Normal end, nil)
    local hard = U.safe(function() return w.Card_Hard end, nil)
    local a = card_line(normal, nil, card_selected(normal))
    if a ~= nil then parts[#parts + 1] = a end
    local b = card_line(hard, nil, card_selected(hard))
    if b ~= nil then parts[#parts + 1] = b end
    local stats = {}
    local labels = {
        { 'Label_AlcoholMax', 'Text_AlcoholMax', 'stat_alcohol_max' },
        { 'Label_InitialHandCount', 'Text_InitialHandCount', 'stat_hand_initial' },
        { 'Label_HandLimit', 'Text_HandLimit', 'stat_hand_limit' },
        { 'Label_LP', 'Text_LP', 'stat_lp' },
    }
    for _, e in ipairs(labels) do
        local label = field_text(w, e[1])
        local value = field_text(w, e[2])
        if value ~= '' then
            if label == '' then label = L.t(e[3]) end
            stats[#stats + 1] = label .. ' ' .. value
        end
    end
    if #stats > 0 then
        parts[#parts + 1] = table.concat(stats, '，')
    end
    local yes = button_label(w, 'YesButton', '')
    local no = button_label(w, 'NoButton', '')
    local buttons = {}
    if yes ~= '' then buttons[#buttons + 1] = yes end
    if no ~= '' then buttons[#buttons + 1] = no end
    if #buttons > 0 then
        parts[#parts + 1] = L.t('dialog_buttons', table.concat(buttons, '，'))
    end
    local focus_label = difficulty_focus_label(w)
    if focus_label ~= nil then parts[#parts + 1] = L.t('current_item', focus_label) end
    parts[#parts + 1] = L.t('diff_hint')
    return table.concat(parts, '；')
end

-- 难度选择自动播报：焦点落到卡片上会立即改变难度，所以“选中变化”和“焦点到按钮”都要说。
-- 只在难度界面可见时工作，离开时清状态。
function M.tick()
    local w = live_widget('WB_DifficultySelect_C')
    if w == nil then
        M._diff_sel, M._diff_focus = nil, nil
        return
    end
    local sel = U.safe(function() return w.SelectedDifficulty end, nil)
    if type(sel) == 'number' and sel ~= M._diff_sel then
        M._diff_sel = sel
        local normal = U.safe(function() return w.Card_Normal end, nil)
        local hard = U.safe(function() return w.Card_Hard end, nil)
        local card = sel == 1 and hard or normal
        local title = card ~= nil and field_text(card, 'TitleText') or ''
        if title ~= '' then
            require('speech').speak(L.t('diff_pick', title), 'ui')
        end
    end
    local label, kind = difficulty_focus_label(w)
    if label ~= nil and kind == 'button' then
        local sig = tostring(label)
        if sig ~= M._diff_focus then
            M._diff_focus = sig
            require('speech').speak(L.t('current_item', label), 'ui')
        end
    end
end

function M.tips()
    local w = live_widget('WB_TipsList_C')
    if w == nil then return nil end
    local parts = { L.t('tips_title') }
    local page = field_text(w, 'PageText')
    if page ~= '' then parts[#parts + 1] = L.t('tips_page', page) end
    local ok, entries = pcall(function() return FindAllOf('WB_TipsList_Entry_C') end)
    local lines = {}
    if ok and type(entries) == 'table' then
        for _, e in ipairs(entries) do
            if U.is_visible(e) then
                local t = field_text(e, 'EntryText')
                if t ~= '' then lines[#lines + 1] = t end
            end
        end
    end
    if #lines == 0 then
        lines = child_texts(w)
    end
    for _, line in ipairs(lines) do parts[#parts + 1] = line end
    if #parts == 1 then return nil end
    return table.concat(parts, '；')
end

function M.ending()
    local w = live_widget('WB_Ending_C')
    if w == nil then return nil end
    local name = field_text(w, 'NameText')
    local frame = field_text(w, 'CommonFrame')
    if name == '' and frame == '' then
        local texts = child_texts(w)
        if #texts == 0 then return nil end
        return L.t('ending_title', table.concat(texts, '，'))
    end
    local parts = {}
    if name ~= '' then parts[#parts + 1] = name end
    if frame ~= '' then parts[#parts + 1] = frame end
    return L.t('ending_title', table.concat(parts, '，'))
end

-- 3D 搜索交互对话：标题/正文 + InteractPointData 里的奖励说明。
function M.search_dialogue()
    local w = live_widget('WB_CommonDialogue_ForSearch_C')
    if w == nil then return nil end
    local parts = {}
    local seen = {}
    local function add(t)
        if t == nil then return end
        t = U.trim(t)
        if t == '' or U.is_placeholder(t) or seen[t] then return end
        seen[t] = true
        parts[#parts + 1] = t
    end
    add(field_text(w, 'Text_Heading'))
    add(field_text(w, 'Text_Sub'))
    local data = U.safe(function() return w.InteractPointData end, nil)
    if data ~= nil then
        local names = {
            'RewardChoiceTitle', 'RewardChoiceDescriptionMain', 'RewardChoiceDescriptionSub',
            'RewardAcceptTitle', 'RewardAcceptDescriptionMain', 'RewardAcceptDescriptionSub',
        }
        for _, name in ipairs(names) do
            local v = U.safe(function() return data[name] end, nil)
            if v ~= nil then
                if type(v) == 'string' then add(v) else add(ftext(v)) end
            end
        end
    end
    if #parts == 0 then
        for _, t in ipairs(child_texts(w)) do add(t) end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, '；')
end

-- 统一的 read：按 live 界面类型分发；找不到返回 nil。

-- 可见的通用对话框控件的文字。typewriter 控件里 PreviewDialogueText 是正在显示的文本，
-- Goal Text 是整句；漫画/特殊页面直接用这个控件写文本，不经过 DialogueSubsystem。
function M.dialogue_text()
    local w = live_widget('WB_MainGame_DialogueText_C')
    if w == nil then return nil end
    local t = ftext(U.safe(function() return w.PreviewDialogueText end))
    if t == nil or U.trim(t) == '' then
        t = ftext(U.safe(function() return w['Goal Text'] end))
    end
    if t == nil or U.trim(t) == '' then
        t = table.concat(child_texts(w), '，')
    end
    t = U.trim(t or '')
    if t == '' then return nil end
    return t
end

-- 漫画/画面演出页：读里面的对话框文本；没有文字就明说是画面。
-- 注意：过场里的文本有时只在 WB_MainGame_DialogueText 的子 TextBlock 上（打字机），
-- 也可能只在 BCS_DialogueSubsystem 的当前行里，两处都兜一下。
local function comic_texts(root)
    local out = {}
    local pref = U.path_of(root) .. '.'
    local skip = { ['跳过'] = true, ['Skip'] = true, ['スキップ'] = true }
    for _, t in ipairs(FindAllOf('TextBlock') or {}) do
        local p = U.path_of(t)
        if p:sub(1, #pref) == pref then
            local s = U.text_of(t)
            if s ~= nil then
                s = U.trim(s)
                if s ~= '' and not skip[s] and not U.is_placeholder(s) then
                    -- 漫画转场时新旧两页的 TextBlock 会短暂并存，同一句会读到两遍。
                    if out[#out] ~= s then out[#out + 1] = s end
                end
            end
        end
    end
    if #out == 0 then
        local d = require('dialogue')
        local cur = U.safe(function() return d.current_text() end)
        cur = U.trim(cur or '')
        if cur ~= '' then out[#out + 1] = cur end
    end
    return out
end

function M.comic()
    local w = live_widget('WB_ComicEvent_C')
    if w == nil then return nil end
    local body = M.dialogue_text()
    if body ~= nil then return L.t('comic_page', body) end
    local texts = comic_texts(w)
    if #texts > 0 then return L.t('comic_page', table.concat(texts, '，')) end
    return L.t('image_page')
end

-- 纯图片页（显示图片命令）：明确告诉用户这里没有文字，别让人以为模组坏了。
function M.image_page()
    local w = live_widget('WB_ShowImageCommand_C')
    if w == nil then return nil end
    return L.t('image_page')
end

-- 制作人员：滚动字幕由蓝图从数据表渲染，界面上没有可读文本；
-- 改用 staffroll 模块的离线数据分页朗读（逗号/句号翻页）。
function M.credits()
    return require('staffroll').read()
end

function M.read()
    local out
    out = M.comic()
    if out ~= nil then return out end
    out = M.image_page()
    if out ~= nil then return out end
    out = M.difficulty()
    if out ~= nil then return out end
    out = M.tips()
    if out ~= nil then return out end
    out = M.ending()
    if out ~= nil then return out end
    out = M.credits()
    if out ~= nil then return out end
    out = M.search_dialogue()
    if out ~= nil then return out end
    return nil
end

function M.visible()
    return M.read() ~= nil
end

return M
