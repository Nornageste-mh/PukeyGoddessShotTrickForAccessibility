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

-- 难度选择 + 正文面板（灵魂 BUFF 选择、奖励确认、灵魂结算、规则修改、中期升级结算）自动播报。
-- 统一维护各面板的签名，只在首次出现或内容变化时朗读一次，避免漏读或刷屏。
M._auto_sigs = M._auto_sigs or {}
M._growth_start_lv = nil

local function track_auto(key, text, kind)
    if text == nil or text == '' then
        M._auto_sigs[key] = nil
        return false
    end
    if M._auto_sigs[key] == text then return false end
    M._auto_sigs[key] = text
    require('speech').speak(text, kind)
    U.log('screens: auto[%s] %s', key, text:sub(1, 200))
    return true
end

-- 当前与灵魂/奖励对话框配对的 WB_Choise_C（不喝 / 喝下 + 金币花费）。
local function search_choice_suffix()
    local ok, list = pcall(function() return FindAllOf('WB_Choise_C') end)
    if not ok or type(list) ~= 'table' then return '' end
    local best, best_idx = nil, -1
    for _, w in ipairs(list) do
        local p = U.path_of(w)
        if p ~= nil and not p:find('Default__', 1, true) and U.safe(function() return w:IsVisible() end, false) == true then
            local idx = tonumber(p:match('_(%d+)$')) or 0
            if idx > best_idx then best, best_idx = w, idx end
        end
    end
    if best == nil then return '' end
    local left = field_text(best, 'TextBox_Left')
    if left == '' then left = field_text(best, 'Text_Left') end
    local right = field_text(best, 'TextBox_Right')
    if right == '' then right = field_text(best, 'Text_Right') end
    if left == '' or right == '' then return '' end
    local use_r = U.safe(function() return best.UseMoneyRight end, false) == true
    local coin_r = U.safe(function() return best.UseMoneyCountRight end, 0) or 0
    if use_r and type(coin_r) == 'number' and coin_r > 0 then
        return L.t('soul_choice_cost', left, right, coin_r)
    end
    return L.t('soul_choice_free', left, right)
end

function M.search_dialogue_visible()
    return live_widget('WB_CommonDialogue_ForSearch_C') ~= nil
        or live_widget('WB_ItemGet_C') ~= nil
end

-- 奖励确认对话框（WB_RewardAcceptDialogue_C）：标题 + 主说明 + 副说明。
function M.reward_accept()
    local w = live_widget('WB_RewardAcceptDialogue_C')
    if w == nil then return nil end
    local parts, seen = {}, {}
    local function add(s)
        s = U.trim(s or '')
        if s == '' or U.is_placeholder(s) or seen[s] then return end
        seen[s] = true
        parts[#parts + 1] = s
    end
    add(field_text(w, 'Text_Heading'))
    add(field_text(w, 'Text_DescMain'))
    add(field_text(w, 'Text_DescSub'))
    if #parts == 0 then
        for _, t in ipairs(child_texts(w)) do add(t) end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, '；')
end

-- 灵魂结算屏（WB_SoulResult_C）：灵魂名 + 说明 + 4 项属性及加成 + OK 提示。
function M.soul_result()
    local w = live_widget('WB_SoulResult_C')
    if w == nil then return nil end
    local parts = { L.t('ui_soul_result') }
    local sname = field_text(w, 'SoulPopupNameText')
    local sdesc = field_text(w, 'SoulPopupDescriptionText')
    if sname ~= '' then parts[#parts + 1] = sname end
    if sdesc ~= '' then parts[#parts + 1] = sdesc end
    local stats = {}
    local rows = {
        { 'Label_Alcohol', 'AlcoholMaxValueText', 'AlcoholMaxBonusText', 'stat_alcohol_max' },
        { 'Label_InitialHand', 'InitialHandValueText', 'InitialHandBonusText', 'stat_hand_initial' },
        { 'Label_HandLimit', 'HandLimitValueText', 'HandLimitBonusText', 'stat_hand_limit' },
        { 'Label_LP', 'LPValueText', 'LPBonusText', 'stat_lp' },
    }
    for _, r in ipairs(rows) do
        local lab = field_text(w, r[1])
        local val = field_text(w, r[2])
        local bon = field_text(w, r[3])
        if val ~= '' then
            if lab == '' then lab = L.t(r[4]) end
            local s = lab .. ' ' .. val
            if bon ~= '' and bon ~= '(+0)' and bon ~= '0' then s = s .. ' ' .. bon end
            stats[#stats + 1] = s
        end
    end
    if #stats > 0 then parts[#parts + 1] = table.concat(stats, '，') end
    if #parts == 1 then return nil end
    parts[#parts + 1] = L.t('growth_ok_hint')
    return table.concat(parts, '；')
end

-- 规则牌 / 酒鬼女神修改规则面板（WB_MainGame_SuggestFamRule_C）：
-- 直接读 Skill Item Data 的 ItemName（经 famrule 补全完整正文），并用 Dialogue 子控件兜底。
function M.suggest_fam_rule()
    local w = live_widget('WB_MainGame_SuggestFamRule_C')
    if w == nil then return nil end
    local fam = require('famrule')
    local name, body = nil, nil
    local si = U.safe(function() return w['Skill Item Data'] end, nil)
    if si ~= nil then
        local iname = field_text(si, 'ItemName')
        if iname ~= '' then
            local id = fam.find(iname)
            if id ~= nil then
                local r = fam.get(id)
                if r ~= nil then
                    name = r.name ~= '' and r.name or iname
                    body = r.desc ~= '' and r.desc or nil
                end
            else
                name = iname
            end
        end
    end
    local dlg = U.safe(function() return w.Dialogue end, nil)
    if dlg ~= nil then
        local h = field_text(dlg, 'Text_Heading')
        local m = field_text(dlg, '00_Text_Main')
        if m == '' then m = field_text(dlg, 'Text_Main') end
        if h ~= '' and (name == nil or name == '') then
            local id = fam.find(h)
            if id ~= nil then
                local r = fam.get(id)
                if r ~= nil then
                    name = r.name ~= '' and r.name or h
                    if body == nil and r.desc ~= '' then body = r.desc end
                end
            else
                name = h
            end
        end
        if m ~= '' then
            if name == nil or name == '' then
                local bn = fam.name_for_desc and fam.name_for_desc(m) or nil
                if bn ~= nil and bn ~= '' then name = bn end
            end
            if body == nil or body == '' then body = m end
        end
    end
    if body ~= nil then body = body:gsub('。$', '') end
    if name ~= nil and name ~= '' and body ~= nil and body ~= '' then
        return name .. '；' .. body
    end
    if name ~= nil and name ~= '' then return name end
    if body ~= nil and body ~= '' then return body end
    return nil
end

-- 中期结算/升级屏与 GameOver 成长面板（WB_GameOver_C + WB_LevelUpOk_C）：
-- 读 WB_GameOver_Gauge（等级/经验）与 WB_GameOver_StatusUp（各属性旧值→新值）。
function M.growth()
    local gw = live_widget('WB_GameOver_C')
    local okw = live_widget('WB_LevelUpOk_C')
    if gw == nil and okw == nil then return nil end

    local parts = {}
    local cur_lv, max_lv, cur_xp, next_xp = '', '', '', ''
    if gw ~= nil then
        local gauge = U.safe(function() return gw.WB_GameOver_Gauge end, nil)
        if gauge ~= nil then
            cur_lv = field_text(gauge, 'Text_CurrentLevel')
            max_lv = field_text(gauge, 'Text_MaxLevel')
            cur_xp = field_text(gauge, 'Text_CurrentXP')
            next_xp = field_text(gauge, 'Text_NextXP')
        end
    end

    local lv_num = tonumber(cur_lv)
    local leveled_up = false
    if lv_num ~= nil and M._growth_start_lv ~= nil and lv_num > M._growth_start_lv then
        leveled_up = true
        parts[#parts + 1] = L.t('growth_levelup', tostring(M._growth_start_lv), cur_lv, max_lv ~= '' and max_lv or '?')
    else
        parts[#parts + 1] = L.t('growth_title')
        if cur_lv ~= '' then
            parts[#parts + 1] = L.t('growth_level', cur_lv, max_lv ~= '' and max_lv or '?')
        end
    end
    if cur_xp ~= '' and next_xp ~= '' then
        parts[#parts + 1] = L.t('growth_xp', cur_xp, next_xp)
    end

    -- 收集归属于 WB_GameOver_C 的 WB_GameOver_StatusUp_C 行
    local stats = {}
    if gw ~= nil then
        local pref = U.path_of(gw) .. '.'
        local ok, rows = pcall(function() return FindAllOf('WB_GameOver_StatusUp_C') end)
        if ok and type(rows) == 'table' then
            local ordered = {}
            for _, r in ipairs(rows) do
                local rp = U.path_of(r)
                if rp ~= nil and (rp:sub(1, #pref) == pref or not rp:find('Default__', 1, true)) and U.is_visible(r) then
                    ordered[#ordered + 1] = { path = rp, w = r }
                end
            end
            table.sort(ordered, function(a, b) return a.path < b.path end)
            local seen = {}
            for _, item in ipairs(ordered) do
                local r = item.w
                local cat = field_text(r, 'Text_Category')
                if cat == '' then cat = ftext(U.safe(function() return r['Category Text'] end, nil)) end
                local oldv = field_text(r, 'Text_Old')
                local newv = field_text(r, 'Text_New')
                local old_n = U.safe(function() return r['Old Value'] end, nil)
                local new_n = U.safe(function() return r['New Value'] end, nil)
                if oldv == '' and type(old_n) == 'number' then oldv = tostring(old_n) end
                if newv == '' and type(new_n) == 'number' then newv = tostring(new_n) end
                if cat ~= '' and not seen[cat] then
                    seen[cat] = true
                    if newv ~= '' and oldv ~= '' and newv ~= oldv then
                        stats[#stats + 1] = L.t('growth_stat_up', cat, oldv, newv)
                    elseif oldv ~= '' then
                        stats[#stats + 1] = cat .. ' ' .. oldv
                    end
                end
            end
        end
    end
    if #stats > 0 then parts[#parts + 1] = table.concat(stats, '，') end
    if okw ~= nil then parts[#parts + 1] = L.t('growth_ok_hint') end
    if #parts <= 1 and not leveled_up and okw == nil then return nil end
    return table.concat(parts, '；')
end

function M.tick()
    -- 1. 难度选择
    local w = live_widget('WB_DifficultySelect_C')
    if w == nil then
        M._diff_sel, M._diff_focus = nil, nil
    else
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

    -- 2. 灵魂对话 BUFF / 物品获得说明（WB_CommonDialogue_ForSearch_C / WB_ItemGet_C）
    local sd = M.search_dialogue()
    if sd ~= nil then
        local c = search_choice_suffix()
        local full = (c ~= '') and (sd .. '；' .. c) or sd
        track_auto('search_dialogue', full, 'choice')
    else
        M._auto_sigs['search_dialogue'] = nil
    end

    -- 3. 奖励接受确认对话框（WB_RewardAcceptDialogue_C）
    track_auto('reward_accept', M.reward_accept(), 'story')

    -- 4. 灵魂结算屏（WB_SoulResult_C）
    track_auto('soul_result', M.soul_result(), 'story')

    -- 5. 酒鬼女神修改规则面板（WB_MainGame_SuggestFamRule_C）：
    --    规则二选一阶段由 state.observe 负责带「B 接受，V 换一张」播报；
    --    若非 rule 阶段（如魔女直接修改/套用规则，或 state 漏判），由这里补读完整规则名与正文。
    local sfr = M.suggest_fam_rule()
    if sfr ~= nil then
        local st_phase = U.safe(function() return require('state').phase_now() end, '')
        if st_phase ~= 'rule' then
            track_auto('suggest_fam_rule', L.t('fam_rule_active', sfr), 'rule')
        else
            M._auto_sigs['suggest_fam_rule'] = sfr
        end
    else
        M._auto_sigs['suggest_fam_rule'] = nil
    end

    -- 6. 中期结算/升级屏（WB_GameOver_C + WB_LevelUpOk_C）：
    --    WB_GameOver_C 刚出现时记下起始等级；等 WB_LevelUpOk_C 出现（经验条滚动定格）后一次性播报最终结果。
    local gw = live_widget('WB_GameOver_C')
    local okw = live_widget('WB_LevelUpOk_C')
    if gw ~= nil and M._growth_start_lv == nil then
        local gauge = U.safe(function() return gw.WB_GameOver_Gauge end, nil)
        local lv = gauge ~= nil and tonumber(field_text(gauge, 'Text_CurrentLevel')) or nil
        if lv ~= nil then M._growth_start_lv = lv end
    elseif gw == nil and okw == nil then
        M._growth_start_lv = nil
        M._auto_sigs['growth'] = nil
    end
    if okw ~= nil then
        track_auto('growth', M.growth(), 'story')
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

-- 3D 搜索交互对话（七宗罪/七美德灵魂 BUFF 选择 & 获得物品）：标题/正文 + InteractPointData。
function M.search_dialogue()
    local w = live_widget('WB_CommonDialogue_ForSearch_C')
    if w == nil then
        local ig = live_widget('WB_ItemGet_C')
        if ig ~= nil then
            w = U.safe(function() return ig.Dialogue_Frame end, nil)
        end
    end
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
    if data ~= nil and #parts < 2 then
        -- Text_Heading/Text_Sub 已由控件填好（标题 + BUFF 正文）；只有缺失时才从数据资产补齐，
        -- 避免把前一句已经念过的灵魂台词（RewardChoiceDescriptionMain）再重复念一遍。
        local choice_names = {
            'RewardChoiceTitle', 'RewardChoiceDescriptionSub', 'RewardChoiceDescriptionMain',
        }
        for _, name in ipairs(choice_names) do
            local v = U.safe(function() return data[name] end, nil)
            if v ~= nil then
                if type(v) == 'string' then add(v) else add(ftext(v)) end
            end
        end
        if #parts == 0 then
            local accept_names = {
                'RewardAcceptTitle', 'RewardAcceptDescriptionMain', 'RewardAcceptDescriptionSub',
            }
            for _, name in ipairs(accept_names) do
                local v = U.safe(function() return data[name] end, nil)
                if v ~= nil then
                    if type(v) == 'string' then add(v) else add(ftext(v)) end
                end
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
    local ad = nil
    pcall(function() ad = require('cutscene').describe_widget(w) end)
    local body = M.dialogue_text()
    if body ~= nil then
        if ad ~= nil and ad ~= '' then return ad .. '；' .. L.t('comic_page', body) end
        return L.t('comic_page', body)
    end
    local texts = comic_texts(w)
    if #texts > 0 then
        local txt = L.t('comic_page', table.concat(texts, '，'))
        if ad ~= nil and ad ~= '' then return ad .. '；' .. txt end
        return txt
    end
    if ad ~= nil and ad ~= '' then return ad end
    return L.t('image_page')
end

-- 纯图片页（显示图片命令）：优先播报已核实的影像口述，无口述时明确提示为纯图片页。
function M.image_page()
    local w = live_widget('WB_ShowImageCommand_C')
    if w == nil then return nil end
    local ad = nil
    pcall(function() ad = require('cutscene').describe_widget(w) end)
    if ad ~= nil and ad ~= '' then return ad end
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
    out = M.growth()
    if out ~= nil then return out end
    out = M.soul_result()
    if out ~= nil then return out end
    out = M.reward_accept()
    if out ~= nil then return out end
    out = M.tips()
    if out ~= nil then return out end
    out = M.ending()
    if out ~= nil then return out end
    out = M.credits()
    if out ~= nil then return out end
    out = M.search_dialogue()
    if out ~= nil then
        local c = search_choice_suffix()
        return (c ~= '') and (out .. '；' .. c) or out
    end
    out = M.suggest_fam_rule()
    if out ~= nil then return L.t('fam_rule_active', out) end
    return nil
end

function M.visible()
    return M.read() ~= nil
end

return M
