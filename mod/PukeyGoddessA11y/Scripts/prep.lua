-- 对决准备画面（WB_MainGame_BeforeStart_V2_C）。
-- 魔女在这里亮出本回合的“酒诡/规则”卡：卡面是图，文字只在下面几行 TextBlock 里。
-- 字段（实机 WB_MainGame_BeforeStart_V2_C，2026-12-10）：
--   WB_CommonDialogue / Text_Type            酒诡 | 规则
--   WB_CommonDialogue / Text_Heading         卡名 + 等级，如「碎杯破局 Lv. 1」
--   WB_CommonDialogue / 00_Text_NeedValue_00 条件标签「醉酒度要求」
--   WB_CommonDialogue / 00_Text_NeedValue_01 条件值「: 2」
--   WB_CommonDialogue / 00_Text_NeedValue    可用性「无法使用」
--   WB_CommonDialogue / 00_Text_Main         说明正文
--   WB_CommonDialogue / Text_TrickCost       费用
--   CurrentFamRule / TextBlock_Round_1       魔女规则名（梵诡…）
--   CurrentFamRule / TextBlock_SkillName     魔女规则技能名（可能未本地化）
local M = {}

local U = require('util')
local L = require('lang')
local S = require('speech')
local CFG = require('config')

local function live(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    if not ok or v ~= true then return false end
    local path = U.path_of(o)
    if path == '' or path:find('^/Engine/Transient', 1) == nil then return false end
    return true
end

local function find()
    local cands = {}
    for _, w in ipairs(FindAllOf('WB_MainGame_BeforeStart_V2_C') or {}) do
        if live(w) then cands[#cands + 1] = w end
    end
    if #cands == 0 then return nil end
    -- 同一进程里每回合都会新建一个实例，旧的留在内存里；FindAllOf 的顺序是旧的在前。
    -- 拿旧实例判「是不是在前台」永远 false，于是 B 键在真正的对决准备界面失效。
    -- 以焦点系统的活动控件为准，选它所在的那棵子树。
    local aw = nil
    local ok = pcall(function() aw = require('focus').active_widget() end)
    if ok and aw ~= nil then
        local ap = U.path_of(aw)
        if ap ~= '' then
            for _, w in ipairs(cands) do
                local wp = U.path_of(w)
                if wp ~= '' and (ap == wp or ap:sub(1, #wp + 1) == wp .. '.') then
                    return w
                end
            end
        end
    end
    -- 兜底：选带右下「对决」手势按钮子控件的那一个。
    for _, w in ipairs(cands) do
        local wp = U.path_of(w)
        if wp ~= '' then
            for _, c in ipairs(FindAllOf('WB_ChoiseHandItem_Right_C') or {}) do
                local cp = U.path_of(c)
                if cp:sub(1, #wp + 1) == wp .. '.' then return w end
            end
        end
    end
    return cands[1]
end

-- 屏幕是否真的在显示。这个控件在整局对局里都留在内存里，
-- 只看“实例存在”会把普通桌面误判成对决准备（实机踩过：桌面阶段读出“对决准备”）。
function M.visible()
    local w = find()
    if w == nil then return false end
    -- 这个界面整局都在内存里（IsVisible 对父控件隐藏后的子控件仍报 true，
    -- 实测玻璃选杯阶段右下角手势按钮依然 IsVisible=true），所以只能看焦点：
    -- 只有当前活动控件本身位于这个控件的子树里，才说明这一屏真的在前面。
    local ok, aw = pcall(function() return require('focus').active_widget() end)
    if not ok or aw == nil then return false end
    local wp, ap = U.path_of(w), U.path_of(aw)
    if wp == '' or ap == '' then return false end
    if ap:sub(1, #wp) == wp then return true end
    return false
end

-- 右下角的“对决”手势按钮。它不是普通按钮：OnClicked 绑的是 Slate 的
-- OnButtonClicked（无参数，直接调没反应），真正要触发的是组件的
-- OnPressedRight 多播委托（蓝图里绑定在 BndEvt__..._OnPressedRight 上）。
local function right_hand(w)
    local pref = U.path_of(w) .. '.'
    for _, c in ipairs(FindAllOf('WB_ChoiseHandItem_Right_C') or {}) do
        local p = U.path_of(c)
        if p:sub(1, #pref) == pref then return c end
    end
    return nil
end

function M.confirm()
    local w = find()
    if w == nil or not M.visible() then return false end
    local hand = right_hand(w)
    if hand == nil then
        U.log('prep: confirm failed: no hand widget')
        return false
    end
    local done = false
    for _, name in ipairs({ 'OnPressedRight', 'OnPressedRightFast' }) do
        if not done then
            local ok = pcall(function() hand[name]:Broadcast() end)
            if ok then done = true end
            U.log('prep: confirm %s ok=%s', name, tostring(ok))
        end
    end
    if not done then
        local pref = U.path_of(hand) .. '.'
        for _, b in ipairs(FindAllOf('Button') or {}) do
            if not done and U.path_of(b):sub(1, #pref) == pref then
                local ok = pcall(function() b.OnClicked:Broadcast() end)
                if ok then done = true end
                U.log('prep: confirm inner OnClicked ok=%s', tostring(ok))
            end
        end
    end
    return done
end

local function usable_text(s)
    if s == nil then return nil end
    s = U.trim(s)
    if s == '' then return nil end
    if U.is_placeholder(s) then return nil end
    if s == '文本块' or s == 'Text Block' or s == 'TextBlock' then return nil end
    if s:match('^X+$') then return nil end
    return s
end

local function collect(root)
    local pref = U.path_of(root) .. '.'
    local out = {}
    for _, t in ipairs(FindAllOf('TextBlock') or {}) do
        local p = U.path_of(t)
        if p:sub(1, #pref) == pref then
            local s = ''
            pcall(function() s = t:GetText():ToString() end)
            s = usable_text(s)
            if s ~= nil then
                out[#out + 1] = { tail = p:match('%.([%w_]+)$') or '', text = s }
            end
        end
    end
    return out
end

local function pick(items, tail)
    for _, it in ipairs(items) do
        if it.tail == tail then return it.text end
    end
    return nil
end

local function need_line(items)
    local label = pick(items, '00_Text_NeedValue_00')
    local value = pick(items, '00_Text_NeedValue_01')
    if label == nil and value == nil then return nil end
    value = value and value:gsub('^%s*[:：]?%s*', '') or ''
    if label == nil then return L.t('prep_need', value) end
    if value == '' then return label end
    return label .. ' ' .. value
end

local function signature(items)
    return table.concat({
        pick(items, 'Text_Heading') or '',
        pick(items, '00_Text_NeedValue_01') or '',
        pick(items, 'TextBlock_SkillName') or '',
    }, '|')
end

-- ── 焦点定位（2026-12-15 实机） ─────────────────────────────────────────
-- 这一屏里游戏自己的键盘焦点是具体的子控件（HasKeyboardFocus 为 true 的 Button），
-- 而 UINavPCComponent.ActiveWidget 始终停在 BeforeStart_V2_C 根控件上，所以通用的
-- 焦点朗读在这里完全不响；实测按键规律：
--   A / D：在手牌行内移动（Card_21 ↔ Card_22 ↔ 最右「对决」按钮）；
--   W / S：行间移动（手牌行 ↔ 酒诡帮助按钮 ↔ 查看状态 / 对决）；
-- 换到某张牌时详情面板（Text_Heading / 00_Text_Main / 00_Text_NeedValue*）会刷新，
-- 但之前只有「详情文本变了」才整屏重读，按 W/S 或停在按钮上时一声不出，玩家体感就是
-- 「有时读有时不读」。这里直接扫 HasKeyboardFocus 得到焦点子控件，按焦点念：
-- 卡 → 短卡句；按钮 → 按钮名。
local function focus_top(root)
    local pref = U.path_of(root) .. '.'
    for _, w in ipairs(FindAllOf('Button') or {}) do
        local p = U.path_of(w)
        if p:sub(1, #pref) == pref then
            local hk = false
            pcall(function() hk = w:HasKeyboardFocus() end)
            if hk == true then
                local rel = p:sub(#pref + 1):gsub('^WidgetTree_%d+%.', '')
                return rel:match('^([^%.]+)')
            end
        end
    end
    return nil
end

local FOCUS_LABELS = {
    WB_ChoiseHandItem_Right = 'hand_focus_fight',
    WB_ChoiseHandItem_Left = 'hand_focus_back',
    StatusCheckNav = 'hand_focus_status',
    StatusCheckButton = 'hand_focus_status',
    HelpNav_DrunkTrick = 'hand_focus_help_trick',
    HelpNav_ActiveFamTrick = 'hand_focus_help_fam',
    HelpNav_ActiveFamTrick2 = 'hand_focus_help_fam',
    HelpNav_Coin = 'hand_focus_help_coin',
    GameMenuOpenButton = 'hand_focus_menu',
    CurrentFamRule = 'hand_focus_famrule',
    TrickTaxCoin = 'hand_focus_cost',
}

local function focus_label(top)
    if top == nil then return nil end
    if top:match('^Card') then return M.card_line() end
    local key = FOCUS_LABELS[top]
    if key ~= nil then return L.t(key) end
    return L.t('hand_focus_other', top)
end

local function ftext(v)
    if v == nil then return nil end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == 'string' then
        s = U.trim(s)
        if s ~= '' and not U.is_placeholder(s) then return s end
    end
    return nil
end

-- 主 WidgetSwitcher：手牌按张数分页（HorizontalBox_1..7），当前页就是手牌数。
-- 难点是同一个界面里还有手势/对白自己的 WidgetSwitcher，要按路径排除。
local function hand_switcher(root)
    local pref = U.path_of(root) .. '.'
    local best = nil
    local bestkids = -1
    for _, w in ipairs(FindAllOf('WidgetSwitcher') or {}) do
        local p = U.path_of(w)
        if p:sub(1, #pref) == pref
            and p:find('WB_ChoiseHandItem', 1, true) == nil
            and p:find('WB_CommonDialogue', 1, true) == nil
            and p:find('DialogueText', 1, true) == nil then
            local okc, idx = pcall(function() return w:GetActiveWidgetIndex() end)
            if okc and type(idx) == 'number' and idx >= 0 then
                local okg, ch = pcall(function() return w:GetChildAt(idx) end)
                if okg and ch ~= nil then
                    local p2 = U.path_of(ch)
                    if p2:find('HorizontalBox', 1, true) ~= nil then
                        local _, cnt = pcall(function() return ch:GetChildrenCount() end)
                        if type(cnt) == 'number' and cnt > bestkids then
                            best = w
                            bestkids = cnt
                        end
                    end
                end
            end
        end
    end
    return best
end

local function discard_cards(root)
    local sw = hand_switcher(root)
    if sw == nil then return nil end
    local ok, idx = pcall(function() return sw:GetActiveWidgetIndex() end)
    if not ok or type(idx) ~= 'number' then return nil end
    local ok2, box = pcall(function() return sw:GetChildAt(idx) end)
    if not ok2 or box == nil then return nil end
    local ok3, n = pcall(function() return box:GetChildrenCount() end)
    if not ok3 or type(n) ~= 'number' or n <= 0 then return nil end
    local cards = {}
    for i = 0, n - 1 do
        local okk, card = pcall(function() return box:GetChildAt(i) end)
        if okk and card ~= nil then
            local name, need, special = nil, nil, false
            local oks, sd = pcall(function() return card.SkillData end)
            if oks and sd ~= nil then
                local okn, nm = pcall(function() return sd.ItemName end)
                name = ftext(nm)
                local okr, rv = pcall(function() return sd.RequiredAlcohol end)
                if okr and type(rv) == 'number' then need = rv end
                local okb, bv = pcall(function() return sd.bIsSpecial end)
                special = (okb and bv == true)
            end
            cards[#cards + 1] = { obj = card, name = name, need = need, special = special }
        end
    end
    if #cards == 0 then return nil end
    return cards
end

-- 右下角「弃牌 (1/2)」的计数文字。游戏语言可能是中/英/日，所以只认「数字/数字」的形状，
-- 并且限定在含弃牌字样或 Discard/捨 字样的文本里，避免误读其它计数。
local function discard_counter(root)
    local pref = U.path_of(root) .. '.'
    for _, t in ipairs(FindAllOf('TextBlock') or {}) do
        local p = U.path_of(t)
        if p:sub(1, #pref) == pref then
            local s = U.text_of(t)
            if s ~= nil and s ~= '' then
                local a, b = s:match('(%d+)%s*/%s*(%d+)')
                if a ~= nil then
                    local is_discard = s:find('弃牌', 1, true) ~= nil
                        or s:find('Discard', 1, true) ~= nil
                        or s:find('捨', 1, true) ~= nil
                    if is_discard then return tonumber(a), tonumber(b) end
                end
            end
        end
    end
    return nil, nil
end

-- 弃牌信息：{root, cards, selected, need, title}；不在弃牌界面返回 nil。
function M.discard_info()
    local root = find()
    if root == nil then return nil end
    local ok, mode = pcall(function() return root.bDiscardMode end)
    if not ok or mode ~= true then return nil end
    local cards = discard_cards(root)
    if cards == nil then return nil end
    local selected, need = discard_counter(root)
    if need == nil then
        -- 计数文字没渲染出来时，按「手牌数 - 上限」估不出上限，退化成需要弃 1 张。
        need = 1
    end
    if selected == nil then selected = 0 end
    local title = nil
    local pref = U.path_of(root) .. '.'
    for _, t in ipairs(FindAllOf('TextBlock') or {}) do
        local p = U.path_of(t)
        if p:sub(1, #pref) == pref and p:find('DiscardMessageText', 1, true) then
            title = U.text_of(t)
            break
        end
    end
    return { root = root, cards = cards, selected = selected, need = need, title = title }
end

function M.discard_active()
    return M.discard_info() ~= nil
end

local function discard_keys()
    local K = CFG.keys or {}
    return K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C',
        K.next or 'V', K.discard5 or 'Q', K.discard6 or 'W', K.discard7 or 'E',
        K.accept or 'B'
end

function M.discard_read()
    local info = M.discard_info()
    if info == nil then return L.t('discard_none') end
    local parts = {}
    if info.title ~= nil and info.title ~= '' then parts[#parts + 1] = info.title end
    parts[#parts + 1] = L.t('discard_need', info.need)
    local cards = {}
    for i, c in ipairs(info.cards) do
        local nm = c.name or L.t('hand_unknown_card')
        local suffix = c.special and L.t('discard_special') or ''
        cards[#cards + 1] = L.t('discard_card', i, nm, c.need or 0, suffix)
    end
    parts[#parts + 1] = table.concat(cards, '；')
    parts[#parts + 1] = L.t('discard_selected', info.selected, info.need)
    -- 顺带把本回合的酒诡卡念一遍（弃牌屏同时显示它）。
    local items = collect(info.root)
    local heading = pick(items, 'Text_Heading')
    if heading ~= nil then
        local kind = pick(items, 'Text_Type')
        parts[#parts + 1] = (kind ~= nil and (kind .. '：') or '') .. heading
    end
    local k1, k2, k3, k4, k5, k6, k7, kc = discard_keys()
    parts[#parts + 1] = L.t('discard_hint', k1, k2, k3, k4, k5, k6, k7, kc)
    return table.concat(parts, '；')
end

-- 选/取消一张弃牌。走的是游戏自己的 HandleDiscardCardSelected（等价点卡面），不模拟鼠标。
function M.discard_toggle(i)
    local info = M.discard_info()
    if info == nil then
        S.speak(L.t('discard_none'), 'ui')
        return false
    end
    local card = info.cards[i]
    if card == nil then
        S.speak(L.t('discard_no_card', i), 'ui')
        return false
    end
    local before = info.selected
    local ok, err = pcall(function() return info.root:HandleDiscardCardSelected(card.obj) end)
    U.log('prep: discard toggle %d ok=%s err=%s', i, tostring(ok), ok and '' or tostring(err))
    if not ok then
        S.speak(L.t('discard_failed', i), 'ui')
        return false
    end
    local name = card.name or L.t('hand_unknown_card')
    local need = info.need
    -- 计数文字通常下一帧才刷新，稍等再看结果。
    ExecuteWithDelay(220, function()
        local info2 = M.discard_info()
        local after = info2 ~= nil and info2.selected or before
        local limit = info2 ~= nil and info2.need or need
        if after > before then
            S.speak(L.t('discard_marked', i, name, after, limit), 'ui')
        elseif after < before then
            S.speak(L.t('discard_unmarked', i, name, after, limit), 'ui')
        else
            S.speak(L.t('discard_toggled', i, name), 'ui')
        end
        if after >= limit then
            local kc = select(8, discard_keys())
            ExecuteWithDelay(800, function()
                local info3 = M.discard_info()
                if info3 ~= nil then
                    S.speak(L.t('discard_confirm', info3.need, kc), 'ui')
                end
            end)
        end
    end)
    return true
end


function M.read()
    local root = find()
    if root == nil then return nil end
    -- 手牌超上限时，这一屏的主角是弃牌流程，先读它。
    if M.discard_active() then return M.discard_read() end
    local items = collect(root)
    local heading = pick(items, 'Text_Heading')
    local kind = pick(items, 'Text_Type')
    local state = pick(items, '00_Text_NeedValue')
    local desc = pick(items, '00_Text_Main')
    local cost = pick(items, 'Text_TrickCost')
    local fam_rule = pick(items, 'TextBlock_Round_1')
    local fam_skill = pick(items, 'TextBlock_SkillName')

    local parts = { L.t('prep_title') }
    if heading ~= nil then
        parts[#parts + 1] = (kind ~= nil and (kind .. '：') or '') .. heading
    end
    local need = need_line(items)
    if need ~= nil then parts[#parts + 1] = need end
    if state ~= nil then parts[#parts + 1] = state end
    if desc ~= nil then parts[#parts + 1] = U.lines(desc) end
    if cost ~= nil and cost ~= '0' then parts[#parts + 1] = L.t('prep_cost', cost) end
    if fam_rule ~= nil or fam_skill ~= nil then
        local name = U.trim(table.concat({ fam_rule or '', fam_skill or '' }, ' '))
        local fam = require('famrule')
        local body = fam.body_of(fam_skill) or fam.body_of(fam_rule)
        if body ~= nil and body ~= '' then name = name .. '；' .. body end
        parts[#parts + 1] = L.t('prep_fam', name)
    end
    local akey = (require('config').keys or {}).accept or 'B'
    parts[#parts + 1] = L.t('prep_continue', akey)
    return table.concat(parts, '；')
end

-- 焦点落在手牌上的短句：卡名 + 效果 + 要求 + 可用性（够短，换卡时秒懂）。
function M.card_line()
    local root = find()
    if root == nil then return nil end
    local items = collect(root)
    local heading = pick(items, 'Text_Heading')
    local kind = pick(items, 'Text_Type')
    local state = pick(items, '00_Text_NeedValue')
    local desc = pick(items, '00_Text_Main')
    local need = need_line(items)
    if heading == nil and desc == nil then return nil end
    local parts = {}
    if heading ~= nil then
        parts[#parts + 1] = (kind ~= nil and (kind .. '：') or '') .. heading
    end
    if desc ~= nil then parts[#parts + 1] = U.lines(desc) end
    if need ~= nil then parts[#parts + 1] = need end
    if state ~= nil then parts[#parts + 1] = state end
    return L.t('hand_card_line', table.concat(parts, '；'))
end

-- 当前焦点的朗读文本（供方向键等只读反馈用）。
function M.focus_line()
    local ok, vis = pcall(function() return M.visible() end)
    if not ok or not vis then return nil end
    local root = find()
    if root == nil then return nil end
    return focus_label(focus_top(root))
end

-- 主动播报：每回合开局魔女亮出酒诡/规则卡时读一次。
-- 只在“当前焦点就在这个界面”时播报，避免隐藏的旧控件重复念。
-- 2026-12-15：另外跟踪游戏焦点子控件（见 focus_top）：
--   焦点换到另一张牌 → 短卡句；换到按钮 → 按钮名；详情文本变了 → 整屏读。
local last_sig = nil
local last_focus = nil
local overlay_on = false
local focus_grace_until = 0
local arrow_pending = nil
local edge_hint_shown = false
local last_edge_ms = 0

-- A/D/W/S/方向键按下时由 main.lua 调用：只登记，不立刻说话。
-- 焦点若跟着动了，tick 会读新焦点；250ms 后焦点还没动（到了边缘），tick 才补读当前焦点。
-- 弹窗打开或弃牌阶段不登记，免得穿透或抢话。
function M.arrow_hint()
    if require('modal').visible() then
        arrow_pending = nil
        return nil
    end
    local ok, vis = pcall(function() return M.visible() end)
    if not ok or not vis then return nil end
    if M.discard_info() ~= nil then return nil end
    arrow_pending = { at = U.clock_ms(), focus = last_focus }
    return true
end

function M.tick()
    -- 弹窗盖在画面之上时让位，防止弹窗内按方向键穿透触发对决准备的边缘提示。
    if require('modal').visible() then
        arrow_pending = nil
        return
    end
    -- 不能只看 active_class：实测这个界面在内存里常驻、CurrentComponent 还停在别处，
    -- 导致「开始对决」这句从来没被念过（critic-5 指出的可发现性缺口）。
    local ok, vis = pcall(function() return M.visible() end)
    if not ok or not vis then
        last_sig, last_focus, overlay_on, arrow_pending, edge_hint_shown = nil, nil, false, nil, false
        return
    end
    -- 弃牌阶段：手牌数/已选数一变就播报，别让盲人靠猜。
    local d = M.discard_info()
    if d ~= nil then
        last_focus = nil
        arrow_pending = nil
        local sig2 = 'discard|' .. tostring(d.need) .. '|' .. tostring(d.selected) .. '|' .. tostring(#d.cards)
        if sig2 == last_sig then return end
        last_sig = sig2
        S.speak(M.discard_read(), 'panel')
        return
    end
    local root = find()
    if root == nil then last_sig = nil return end
    local items = collect(root)
    local sig = signature(items)
    local ftop = focus_top(root)
    if not overlay_on then
        -- 刚出现：先整屏读一次（原有行为）。焦点可能晚一两拍才落到子控件上，
        -- 给 1.2 秒宽限：这期间焦点从无到有不播报，免得把整屏朗读当场打断。
        overlay_on = true
        arrow_pending = nil
        last_sig = sig
        last_focus = ftop
        focus_grace_until = U.clock_ms() + 1200
        local text = M.read()
        if text ~= nil then S.speak(text, 'panel') end
        return
    end
    if ftop ~= last_focus then
        local prev = last_focus
        local seen_none = (prev == nil or prev == '')
        arrow_pending = nil
        if seen_none and ftop ~= nil and U.clock_ms() < focus_grace_until then
            last_focus = ftop
            last_sig = sig
            return
        end
        last_focus = ftop
        last_sig = sig
        local line = focus_label(ftop)
        if line ~= nil then
            U.log('prep: focus %s -> %s', tostring(prev), tostring(ftop))
            S.speak(line, 'ui')
        end
        return
    end
    -- 方向键按了但焦点没动（到了边缘）：只补读简洁的当前焦点（带 700ms 防连刷），
    -- 仅首次到边缘附带一次简短按键提示，避免连续按方向键反复念长提示。
    if arrow_pending ~= nil then
        if ftop ~= arrow_pending.focus then
            arrow_pending = nil
        elseif U.clock_ms() - arrow_pending.at >= 250 then
            arrow_pending = nil
            local now_ms = U.clock_ms()
            if now_ms - last_edge_ms >= 700 then
                local line = focus_label(ftop)
                if line ~= nil then
                    last_edge_ms = now_ms
                    U.log('prep: arrow hint focus=%s', tostring(ftop))
                    if not edge_hint_shown then
                        edge_hint_shown = true
                        S.speak(line .. '；' .. L.t('hand_nav_arrow'), 'ui', true)
                    else
                        S.speak(line, 'ui', true)
                    end
                end
            end
            return
        end
    end
    if sig == last_sig then return end
    last_sig = sig
    local text = M.read()
    if text ~= nil then S.speak(text, 'panel') end
end

return M
