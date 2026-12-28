-- 桌面状态：酒瓶/酒杯/分数，以及不依赖鼠标的“确认/切换”入口。
-- 重要：这里只按已知属性名精确读取，绝不做 BP_Glass/Director 的类反射遍历。
local M = {}

local U = require('util')
local S = require('speech')
local L = require('lang')
local CFG = require('config')

local cursor = 1
local last_phase = ''

local function prop(obj, key, default)
    if obj == nil then return default end
    local ok, value = pcall(function() return obj:GetPropertyValue(key) end)
    if not ok or value == nil then return default end
    if type(value) == 'userdata' and tostring(value):find('TrivialObject', 1, true) then
        return default
    end
    return value
end

local function text_value(value)
    if value == nil then return '' end
    local ok, s = pcall(function() return value:ToString() end)
    if ok and type(s) == 'string' then
        if s:find('MISSING STRING TABLE', 1, true) then return '' end
        return U.trim(s)
    end
    return ''
end

local function bool_prop(obj, key)
    return prop(obj, key, false) == true
end

-- 蓝图自己声明的 bool（比如酒杯的 IsFocused）直接取属性最可靠；
-- 同一个字段走 GetPropertyValue 有时会拿到 TrivialObject，判成 false。
local function bp_bool(obj, key)
    if obj == nil then return false end
    local ok, value = pcall(function() return obj[key] end)
    if ok and type(value) == 'boolean' then return value end
    return bool_prop(obj, key)
end

-- 选杯标记（Z/X/C 选过一杯后，等魔女选完才一起喝）。
-- 必须声明在 read_board 之前，否则函数里读到的是全局 nil（曾踩过作用域坑）。
local glass_picked = false
local glass_picked_idx = nil
-- 上一次选杯所属的回合号（CurrentTurn）：回合变了才允许再选，避免同一回合重复广播 Select。
local glass_round = nil
-- 上一次记录的游戏阶段编号（BCS_MainGameSubsystem.CurrentPhase，int）。
-- 用途：实测出 选酒/选杯/选卡/结算 各对应哪个整数，之后可以用它做权威阶段判断。
local last_game_phase = nil

local function all_instances(class_name)
    local list = U.safe(function() return FindAllOf(class_name) end, {}) or {}
    local out = {}
    for _, obj in ipairs(list) do
        local name = U.full_name(obj)
        if name ~= '' and not name:find('Default__', 1, true) then
            out[#out + 1] = obj
        end
    end
    return out
end

-- 前置声明：main_game_subsystem 的实现在文件后段，但 M.round_id 用得到它。
-- 不前置声明的话会被当成全局 nil（作用域坑，已经踩过三次）。
local main_game_subsystem

local function first_instance(class_name)
    local list = all_instances(class_name)
    if #list > 0 then return list[1] end
    -- FindFirstOf 会返回已失效的指针（IsValid=false、没有路径），
    -- 直接调用它的方法会报 “UObject instance is nullptr”，所以这里必须验一遍。
    local obj = U.safe(function() return FindFirstOf(class_name) end, nil)
    if obj == nil then return nil end
    local valid = U.safe(function() return obj:IsValid() end, false)
    if not valid or U.path_of(obj) == '' then return nil end
    return obj
end

local function drink_data_of(obj)
    if obj == nil then return nil end
    -- Drink Options 的元素本身就是 BCS_DrinkDataAsset；BP_Drink/BP_Glass 才有 DrinkData。
    local id = prop(obj, 'DrinkID', nil)
    if id ~= nil then return obj end
    return prop(obj, 'DrinkData', nil)
end

local function describe_data(dd)
    if dd == nil then return nil end
    return {
        obj = dd,
        id = prop(dd, 'DrinkID', 0),
        name = text_value(prop(dd, 'DrinkName', nil)),
        alcohol = prop(dd, 'Alcohol', 0),
        tp = prop(dd, 'TP', 0),
        special = bool_prop(dd, 'bIsSpecial'),
    }
end

local function read_array(obj, key)
    local arr = prop(obj, key, nil)
    if arr == nil then return {} end
    local n = U.safe(function() return #arr end, 0)
    local out = {}
    for i = 1, n do
        local ok, value = pcall(function() return arr[i] end)
        if ok and value ~= nil then out[#out + 1] = value end
    end
    return out
end

local function dedupe(list)
    local out, seen = {}, {}
    for _, item in ipairs(list) do
        local name = U.full_name(item.obj)
        if name ~= '' and not seen[name] then
            seen[name] = true
            out[#out + 1] = item
        end
    end
    return out
end

function M.bottles()
    local out = {}
    local board = first_instance('BP_DrinkBoard_C')
    if board then
        for _, value in ipairs(read_array(board, 'Drink Options')) do
            local dd = drink_data_of(value)
            local item = describe_data(dd)
            if item then out[#out + 1] = item end
        end
        if #out == 0 then
            for _, value in ipairs(read_array(board, 'Spawned Drinks')) do
                local dd = drink_data_of(value)
                local item = describe_data(dd)
                if item then out[#out + 1] = item end
            end
        end
    end
    if #out == 0 then
        for _, actor in ipairs(all_instances('BP_Drink_C')) do
            local dd = drink_data_of(actor)
            local item = describe_data(dd)
            if item then out[#out + 1] = item end
        end
    end
    return dedupe(out)
end

function M.glasses()
    local handler = first_instance('BP_GrassPlacementHandler_C')
    if handler == nil then return {} end
    local out = {}
    for i, glass in ipairs(read_array(handler, 'GlassesOnBoard')) do
        local item = describe_data(prop(glass, 'DrinkData', nil))
        if item then
            item.glass = glass
            item.index = i
            -- 界面上的三杯酒按场景 X 从左到右排；数组顺序不是视觉顺序，
            -- 所以这里按 X 排序，让「第 1 杯」和玩家看到的左数第一杯一致。
            local loc = U.safe(function() return glass:K2_GetActorLocation() end, nil)
            item.x = (loc ~= nil and type(loc.X) == 'number') and loc.X or i
            item.opened = bool_prop(glass, 'bIsOpenedToPlayer')
            -- 游戏自己「玩家是否已经知道这杯」的语义位：问号杯是 false，
            -- 查验技能只会把被查验的那一杯变成 true。念之前先看它，
            -- 否则 U 会把游戏藏起来的度数直接念出来（等于透视）。
            item.known = bool_prop(glass, 'bIsKnownToPlayer')
            item.lie = bool_prop(glass, 'IsLieToPlayerWhenUnknown')
            item.selected = bool_prop(glass, 'IsSelected')
            -- 游戏自己的选杯是「左右方向键切换选中」，状态就落在这个 IsFocused 上。
            item.focused = bp_bool(glass, 'IsFocused')
            out[#out + 1] = item
        end
    end
    table.sort(out, function(a, b) return a.x < b.x end)
    return out
end

-- 当前被选中的酒杯下标（游戏用左右方向键切换 IsFocused）。
function M.focused_glass(list)
    list = list or M.glasses()
    for i, item in ipairs(list) do
        if item.focused then return i, item end
    end
    return nil
end

local function ui_items()
    return U.safe(function() return require('ui').collect() end, {}) or {}
end

local function focus_mod()
    return U.safe(function() return require('focus') end, nil)
end

-- 酒瓶二选一的左半边永远是「更改」；右半边确认词会随规则变化
-- （实测见过「就是它了」「接受」），所以拿「更改」这一侧当判据最稳。
local CHANGE_WORDS = { '更改', 'Change', '変更', 'チェンジ' }

local function looks_like_bottle_text(text)
    if text == nil or text == '' then return false end
    for _, word in ipairs(CHANGE_WORDS) do
        if text:find(word, 1, true) then return true end
    end
    return false
end

-- 规则牌确认框和酒瓶确认框共用 WB_Choise，文字不一样：
-- 规则牌是「左：更改，右：接受」，酒瓶是「左：更改，右：就是它了」。
local RULE_MARK = { ['接受'] = true, ['Accept'] = true, ['承認'] = true, ['受け入れる'] = true,
                    ['接受规则'] = true, ['Accept rule'] = true }

-- 「选择」控件（WB_Choise_C）在离开选酒/规则牌阶段后不会消失，文字还留在树里，
-- 所以只看文字会把剧情阶段误判成还在选酒。真正的判断是：游戏现在有没有把导航
-- 焦点放在某个控件上（剧情阶段 ActiveWidget 是空的）。
local function nav_focused()
    for _, pc in ipairs(FindAllOf('UINavPCComponent') or {}) do
        local path = U.path_of(pc) or ''
        if not path:find('Default__', 1, true) then
            local aw = nil
            pcall(function() aw = pc.ActiveWidget end)
            local aw_path = U.path_of(aw) or ''
            if aw_path ~= '' then return true end
        end
    end
    return false
end

-- 真正在用的那个 WB_Choise_C：游戏把导航焦点放在它的按钮上（ActiveWidget）。
-- 剧情阶段 ActiveWidget 为空 → 返回 nil，调用方据此拒绝「接受」，不会再对着
-- 残留的旧控件空喊「已接受」。
local function active_choice()
    local aw_path = nil
    for _, pc in ipairs(FindAllOf('UINavPCComponent') or {}) do
        local pc_path = U.path_of(pc) or ''
        if not pc_path:find('Default__', 1, true) then
            local aw = nil
            pcall(function() aw = pc.ActiveWidget end)
            local awp = U.path_of(aw) or ''
            if awp ~= '' then aw_path = awp break end
        end
    end
    if aw_path == nil then return nil end
    local best, best_len = nil, -1
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        local wp = U.path_of(w) or ''
        local pref = wp .. '.'
        if wp ~= '' and (aw_path == wp or aw_path:sub(1, #pref) == pref) and #wp > best_len then
            best, best_len = w, #wp
        end
    end
    return best
end

-- UMG 的 IsVisible 是方法不是属性：直接读字段拿到的是 UFunction，bp_bool 会误判成 false
-- （14:47 实测：三块 WB_Choise 里真正可见的那块被当成不可见，于是规则牌找不到控件）。
-- 方法调用失败时返回 nil（未知），调用方按「未知就当可见」处理。
local function visible_of(w)
    if w == nil then return nil end
    local ok, v = pcall(function() return w:IsVisible() end)
    if ok and type(v) == 'boolean' then return v end
    return nil
end

-- ActiveWidget 没落在 WB_Choise_C 上时（实测会这样），退回按文案找实例；
-- 找到哪个就用哪个，总比对着空气说「不是选酒阶段」强。
local function choice_by_text(is_rule)
    local F = focus_mod()
    local best, best_idx = nil, -1
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        -- 旧界面的实例还会挂在场景里（同一条路径的事件重放会直接推进演出），
        -- 所以只认还可见的，并在多个候选里取实例号最大的那个（最新生成的）。
        if visible_of(w) ~= false then
            local p = U.path_of(w) or ''
            local idx = tonumber(p:match('_(%d+)$')) or 0
            if idx > best_idx then
                local t = F ~= nil and U.trim(F.text_of(w) or '') or ''
                local hit = false
                if t ~= '' then
                    if is_rule then
                        for mark in pairs(RULE_MARK) do
                            if t:find(mark, 1, true) then hit = true; break end
                        end
                    elseif looks_like_bottle_text(t) then
                        hit = true
                    end
                end
                if hit then best, best_idx = w, idx end
            end
        end
    end
    return best
end

-- 同一进程里可能残留上一局/上一阶段的 WB_Choise 实例：它们的文字还在，
-- IsVisible() 却是 false，拿它们判阶段会把剧情台词误判成酒瓶/规则牌。
-- 只有「当前活动控件确实是 WB_Choise_C」时才允许走实例文字兜底。
local function chooser_active()
    local F = focus_mod()
    if F == nil then return false end
    local cls = U.safe(function() return F.active_class() end, nil)
    return cls == 'WB_Choise_C'
end

-- ── 当前停在哪个「二选一」板上 ───────────────────────────────────────────────
-- 规则牌、酒瓶板都是游戏主状态机 GA_MainGameState_* 里的一件能力（Ability），
-- 各自 Create 一块 WB_Choise_C。界面文字和控件实例都会残留，但能力实例不会：
-- 状态开始创建、状态结束销毁。所以「现在在规则牌还是酒瓶板」只认能力实例。
-- 依据蓝图：
--   Gameplay_MainGame_State_GA_MainGameState_PlayDrinkToBoard    ——酒瓶板
--   Gameplay_MainGame_State_GA_MainGameState_SuggestChangeRules  ——规则牌
-- 两者都创建 WB_Choise_C：酒瓶板左右有文案，规则牌左右文案为空。
local STAGE_ABILITY = {
    bottle = 'GA_MainGameState_PlayDrinkToBoard_C',
    rule = 'GA_MainGameState_SuggestChangeRules_C',
}

local function live_instance_of(class_name, must_contain)
    for _, obj in ipairs(all_instances(class_name)) do
        if U.safe(function() return obj:IsValid() end) == true then
            local p = U.path_of(obj) or ''
            if p ~= '' and (must_contain == nil or p:find(must_contain, 1, true)) then
                return obj
            end
        end
    end
    return nil
end

local function stage_ability(kind)
    if kind == nil then return nil end
    return live_instance_of(STAGE_ABILITY[kind], 'PersistentLevel')
end

local function chooser_index(w)
    local p = U.path_of(w) or ''
    return tonumber(p:match('_(%d+)$')) or -1
end

-- 最新生成的可见 WB_Choise_C：同一时刻只有一块是游戏在等的，新生成的那块才是。
local function newest_chooser()
    local best, best_idx = nil, -1
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        if visible_of(w) ~= false then
            local idx = chooser_index(w)
            if idx > best_idx then best, best_idx = w, idx end
        end
    end
    return best
end

-- WB_Choise 文案判板：规则牌右键是「接受」，酒瓶右键是「就是它了」，左键都是「更改」。
-- 能力实例会在 PersistentLevel 里残留几十秒（09:55、10:10 多次实测：瓶板被误判成
-- 规则牌，三瓶酒不念、B 还去按旧的规则确认框），所以先用「可见确认框上写着什么」
-- 判板，能力实例只作兜底。
local function chooser_kind(w)
    if w == nil then return nil end
    local F = focus_mod()
    local t = F ~= nil and U.trim(F.text_of(w) or '') or ''
    if t == '' then return nil end
    for mark in pairs(RULE_MARK) do
        if t:find(mark, 1, true) then return 'rule' end
    end
    if looks_like_bottle_text(t) then return 'bottle' end
    return nil
end

-- 当前正在等的确认框是规则牌还是酒瓶板：优先导航焦点所在的那块，其次最新可见那块。
-- 焦点不在确认框上时（刚切屏、焦点还没落位）仍看一眼最新可见的框。
local function visible_chooser_kind()
    local w = active_choice() or newest_chooser()
    local k = chooser_kind(w)
    if k ~= nil then return k end
    local nw = newest_chooser()
    if nw ~= nil and nw ~= w then return chooser_kind(nw) end
    return nil
end

-- 缓存 150ms：这个判定一拍里会被问很多次，没必要每次都扫一遍对象表。
local stage_cache = { ms = -1, kind = nil, ok = false }

local function stage_now()
    local now = U.clock_ms()
    if stage_cache.ok and now - stage_cache.ms < 150 then return stage_cache.kind end
    local kind = visible_chooser_kind()
    if kind == nil then
        -- 没有可读的确认框（动画首帧/文字还没刷出来）才退回能力实例。
        -- 12:33/12:34 实测：两个能力实例都会残留——瓶板阶段 SuggestChangeRules 也活着、
        -- 规则屏阶段 PlayDrinkToBoard 也活着——所以能力只能当旁证，不能当主证：
        -- 规则必须看到规则界面（SuggestFamRule 可见），酒瓶必须看到桌上的酒瓶；
        -- 都不是就返回 nil（宁可晚一秒报阶段，也不要在回合转场误报「规则牌」）。
        local rule_ui = false
        for _, w in ipairs(all_instances('WB_MainGame_SuggestFamRule_C')) do
            if visible_of(w) == true then rule_ui = true break end
        end
        if rule_ui then
            kind = 'rule'
        elseif stage_ability('bottle') ~= nil and #(M.bottles() or {}) > 0 then
            kind = 'bottle'
        end
    end
    stage_cache.ms, stage_cache.kind, stage_cache.ok = now, kind, true
    return kind
end

local function chooser_inventory()
    local F = focus_mod()
    local parts = {}
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        local p = U.path_of(w) or '?'
        local t = F ~= nil and U.trim(F.text_of(w) or '') or ''
        parts[#parts + 1] = string.format('%s vis=%s text=%s',
            p:match('([^%.]+)$') or p, tostring(visible_of(w)), t ~= '' and t or '-')
    end
    return table.concat(parts, ' | ')
end

-- 当前板上该按的那块控件，以及是哪个板（'rule' / 'bottle'）。
-- 先认「按文案判出来的那块可见确认框」，再退到能力实例保存的 WB_Choise 字段，
-- 最后才用最新的可见框。旧实现先拿能力字段：瓶板被误判规则时 B 会去按旧规则框
-- （甚至已隐藏的旧框），酒瓶确认就落空了。
local function stage_chooser(kind)
    kind = kind or stage_now()
    if kind == nil then return nil, nil, nil end
    local ab = stage_ability(kind)
    local w = nil
    local fa = active_choice()
    if fa ~= nil and visible_of(fa) ~= false and chooser_kind(fa) == kind then w = fa end
    if w == nil then
        local nw = newest_chooser()
        if nw ~= nil and chooser_kind(nw) == kind then w = nw end
    end
    if w == nil and ab ~= nil then
        for _, key in ipairs({ 'WB_Choise', 'WB Choise', 'WBChoise', 'Choise' }) do
            local cand = U.safe(function() return ab[key] end, nil)
            if cand ~= nil and U.safe(function() return cand:IsValid() end, false) == true
                and visible_of(cand) ~= false then
                w = cand break
            end
        end
    end
    if w == nil then w = newest_chooser() end
    return w, kind, ab
end

-- 文字判据只作兜底：能力实例不在时（旧版本存档、异常帧）才看文字。
local function has_rule_marker(items)
    local kind = stage_now()
    if kind == 'rule' then return true end
    if kind == 'bottle' then return false end
    for _, item in ipairs(items) do
        local owner = item.owner or ''
        local text = U.trim(item.text or '')
        if owner:find('WB_Choise', 1, true) and RULE_MARK[text] then return true end
    end
    if not chooser_active() then return false end
    local F = focus_mod()
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        local t = F ~= nil and U.trim(F.text_of(w) or '') or ''
        for mark in pairs(RULE_MARK) do
            if t:find(mark, 1, true) then return true end
        end
    end
    return false
end

local function has_bottle_marker(items)
    local kind = stage_now()
    if kind == 'bottle' then return true end
    if kind == 'rule' then return false end
    for _, item in ipairs(items) do
        local owner = item.owner or ''
        local text = U.trim(item.text or '')
        if owner:find('WB_Choise', 1, true) and U.BOTTLE_MARK[text] then
            return true
        end
    end
    if not chooser_active() then return false end
    local F = focus_mod()
    for _, w in ipairs(all_instances('WB_Choise_C')) do
        local t = F ~= nil and U.trim(F.text_of(w) or '') or ''
        if looks_like_bottle_text(t) then return true end
    end
    return false
end

-- 诊断：把主状态机能力与二选一控件全部列出来，供读屏排查/实测对表。
function M.diag_stage()
    local states = {
        'GA_MainGameState_PlayDrinkToBoard_C', 'GA_MainGameState_SuggestChangeRules_C',
        'GA_MainGameState_SelectGlassPlayer_C', 'GA_MainGameState_SelectGlassBartender_C',
        'GA_MainGameState_1stCheers_C', 'GA_MainGameState_Cheer_C',
        'GA_MainGameState_SelectedGlassBoth_C', 'GA_MainGameState_DrawCard_C',
        'GA_MainGameState_SelectTrickCard_C', 'GA_MainGameState_ShuffleDrinksOnBoard_C',
        'GA_MainGameState_CoinFlip_C', 'GA_MainGameState_ReduceAlcohol_C',
        'GA_MainGameState_Start_C', 'GA_MainGameState_ChoiseSkillItem_C',
        'GA_MainGameState_CustomDeck_C', 'GA_MainGameState_GameOver_C',
        'GA_MainGameState_BustPlayer_C', 'GA_MainGameState_BustBartender_C',
        'GA_MainGameState_BustBoth_C', 'GA_MainGameState_Ending_C',
        'GA_MainGameState_Ending_01_C',
    }
    local live = {}
    for _, cls in ipairs(states) do
        if live_instance_of(cls, 'PersistentLevel') ~= nil then
            live[#live + 1] = (cls:gsub('^GA_MainGameState_', ''):gsub('_C$', ''))
        end
    end
    local ab = stage_ability(stage_now())
    return string.format('stage=%s ability=%s live_states=[%s] choosers[%s]',
        tostring(stage_now()),
        ab ~= nil and (U.path_of(ab) or '?') or '-',
        table.concat(live, ','),
        chooser_inventory())
end

-- 剧情选项走 BCS_ChoiceListWidget（WB_ChoiseSimple_C 等）：它自己带
-- ChoiceButtons / PreviewChoices，不依赖屏幕上恰好能扫到的文字。
local function choice_list_widget()
    for _, w in ipairs(all_instances('BCS_ChoiceListWidget')) do
        local btns = read_array(w, 'ChoiceButtons')
        local preview = read_array(w, 'PreviewChoices')
        if #btns > 0 or #preview > 0 then return w, btns, preview end
    end
    return nil
end

local function choice_list_labels(btns, preview)
    local F = focus_mod()
    local labels = {}
    for _, b in ipairs(btns or {}) do
        local t = ''
        if F ~= nil then
            t = U.trim(F.text_of(b) or '')
        else
            t = text_value(prop(b, 'ComponentText', nil))
        end
        if t ~= '' then labels[#labels + 1] = t end
    end
    if #labels == 0 then
        for _, t in ipairs(preview or {}) do
            local s = text_value(t)
            if s ~= '' then labels[#labels + 1] = s end
        end
    end
    return labels
end

local function choice_labels(items)

    local labels, seen = {}, {}
    for _, item in ipairs(items) do
        local owner = item.owner or ''
        local text = U.trim(item.text or '')
        local noise = U.is_hud_noise(text)
            or owner:find('Score', 1, true) ~= nil
            or owner:find('Coin', 1, true) ~= nil
            or owner:find('DrinkDeckBonus', 1, true) ~= nil
        if owner:find('WB_Choise', 1, true) and not noise and not seen[text] then
            seen[text] = true
            labels[#labels + 1] = text
        end
    end
    return labels
end

-- 返回 { kind='list'|'choise', widget=, buttons=, labels= }；没有选项时返回 nil。
-- 残留的 WB_Choise_C（没有任何文案、绑定还停在奖励按钮上）不算选项。
local function choice_info(items)
    local w, btns, preview = choice_list_widget()
    if w ~= nil then
        return { kind = 'list', widget = w, buttons = btns, labels = choice_list_labels(btns, preview) }
    end
    local F = focus_mod()
    -- 这一类控件只用于「更改 / 就是它了」这种二选一；没有这两句文案就说明
    -- 它只是界面上残留的旧实例（选完杯后实测仍会存在几秒），不能当成选项。
    for _, cand in ipairs(all_instances('WB_Choise_C')) do
        local t = F ~= nil and U.trim(F.text_of(cand) or '') or ''
        local labels = choice_labels(items)
        if t ~= '' and #labels > 0 then
            return { kind = 'choise', widget = cand, labels = labels }
        end
    end
    return nil
end

local function has_choice(items)
    return choice_info(items) ~= nil
end

local function choice_widget()
    local info = choice_info(ui_items())
    return info and info.widget or nil
end

local function any_glass_selected(glasses)
    for _, item in ipairs(glasses) do
        if item.selected then return true end
    end
    return false
end

-- 选杯时游戏会显示 SelectGlassGuide；这个标志比杯子上的 IsSelected 可靠：
-- IsSelected 会粘住（上一轮选过的杯子还留着 true），而 Guide 只在本轮选杯时出现。
-- 选杯阶段的权威标志：GA_MainGameState_SelectGlassPlayer 能力实例活着，
-- 说明游戏正停在「请选杯」这一步（比 UMG 的 bIsShown/IsVisible 稳）。
local function select_glass_active()
    for _, a in ipairs(all_instances('GA_MainGameState_SelectGlassPlayer_C')) do
        if U.safe(function() return a:IsValid() end) == true then
            local p = U.path_of(a)
            if p ~= '' and p:find('PersistentLevel', 1, true) then return true end
        end
    end
    return false
end

-- 技能卡选择（酩酊トリック選択）的权威标志：统一由 trick 模块判断
-- （能力实例常驻整场对局，不能只看它；trick.active 会排除对决准备并检查返回按钮）。
local function trick_active()
    local ok, res = pcall(function() return require('trick').active() end)
    return ok and res == true
end

local function glass_guide_shown()
    for _, w in ipairs(all_instances('WB_MainGame_SelectGlassGuide_C')) do
        local raw = U.safe(function() return w.bIsShown end, nil)
        if raw == true then
            return true
        elseif raw == nil then
            if U.safe(function() return w:IsVisible() end, false) == true then
                return true
            end
        end
    end
    return false
end

local function has_story_text(items)
    for _, item in ipairs(items) do
        local owner = item.owner or ''
        local text = U.trim(item.text or '')
        if owner:find('WB_MainGame_DialogueText', 1, true) and text ~= '' then
            return true
        end
    end
    return false
end

local function dialogue_visible()
    local d = require('dialogue').read()
    return d ~= nil and d.visible == true and U.trim(d.text or '') ~= ''
end

function M.phase_now()
    return M.phase(ui_items())
end

local function glass_opened(glasses)
    for _, x in ipairs(glasses or {}) do
        if x.opened then return true end
    end
    return false
end

function M.phase(items)
    items = items or ui_items()
    local glasses = M.glasses()
    -- 选卡阶段优先：卡牌界面开着时，桌上的杯子和残留的选杯引导都不代表「在选杯」。
    -- 技能卡选杯屏（查验/祈祷/砸杯…）顶部也是「返回」按钮（trick_active 为真），
    -- 但桌上摆的是三杯、没有手牌：它既不是选卡（B 不该用卡），也不是本回合的
    -- 选杯（Z/X/C 不该喝），单独一档 effect_glass。
    if trick_active() then
        if M.effect_glass_stage() then return 'effect_glass' end
        return 'trick'
    end
    -- 对决准备/弃牌同理：手牌界面里按 Z/X/C 不能落到杯子上去。
    local okp, prep_mod = pcall(require, 'prep')
    if okp and prep_mod ~= nil and type(prep_mod.visible) == 'function' then
        local pv = U.safe(function() return prep_mod.visible() end, false)
        local pd = U.safe(function() return prep_mod.discard_active() end, false)
        if pv == true or pd == true then return '' end
    end
    -- 倒酒/结算窗口：杯子已经翻到桌面、但选杯引导还没出现，这不是「选杯」。
    -- 13:44 实测：倒酒动画期间旧的 PlayDrinkToBoard 能力还活着；15:01 又实测到旧的
    -- SelectGlassPlayer 能力也还活着（select_glass_active=true 但 guide 没出现），
    -- 于是 phase() 抢报「选杯」，盲人按 Z/X/C 全部落空。所以「杯子已翻开且引导没出现」
    -- 必须排在选杯判定之前——15:02 实机确认倒酒时引导未出现、随后升出的是准备界面。
    if #glasses > 0 and not glass_picked and glass_opened(glasses) and not glass_guide_shown() then
        return 'pour'
    end
    -- 选杯能力/选杯引导在场才算选杯：瓶子刚倒好、酒还在动画里时不能报选杯。
    -- 12:51 实测：选杯能力实例在离开选杯后还能残留几十秒（IsValid=true 但状态早已切走），
    -- 只剩能力、桌上 0 杯时必须当它是残留——否则会在规则牌/酒瓶阶段误报「选杯」，
    -- 盲人按 Z/X/C 全部落空（和 09:13 的「误判阶段」是同一类伤害）。
    if (glass_guide_shown() or select_glass_active()) and #glasses > 0 then return 'glass' end
    -- 规则牌/酒瓶板：以状态机能力实例为准（文字和控件都会残留，见文件上方说明）。
    local stage = stage_now()
    if stage ~= nil then return stage end
    if has_bottle_marker(items) then return 'bottle' end
    if has_choice(items) or dialogue_visible() then return 'story' end
    if any_glass_selected(glasses) then return 'story' end
    -- 三杯已经倒好、但游戏还没把选杯能力交出来：这是「倒酒/等待」窗口，不是选杯。
    -- 这时报「选杯」会诱导盲人按 Z/X/C，而 take_glass 会被能力检查拒掉；最糟的
    -- 情况是游戏本身停在 limbo（实测 09:13、11:02 各一次，回车/ESC 都救不回来）。
    -- 选完杯后的结算窗口里杯子和台词也都会在桌上，但这时绝不该再提示「三杯已倒好」。
    if #glasses > 0 and not glass_picked then return 'pour' end
    -- 规则牌接受之后那张牌还挂在左上角、上面仍有「接受」字样，所以放在最后判。
    if has_rule_marker(items) then return 'rule' end
    if has_choice(items) or dialogue_visible() then return 'story' end
    if has_story_text(items) then return 'story' end
    return ''
end

-- 回合号：游戏自己的 BCS_MainGameSubsystem.CurrentTurn，每回合递增。
-- 用它来清「本回合已经选过杯」，不要用 UMG 的引导控件（bIsShown 会闪烁，
-- 一闪烁 Z/X/C 就能重复广播 Select，用户实测会白喝两杯）。
function M.round_id()
    local ss = main_game_subsystem()
    if ss == nil then return nil end
    local turn = U.safe(function() return ss.CurrentTurn end, nil)
    if type(turn) == 'number' then return turn end
    return nil
end

-- 回合号变了就清「本回合已选杯」。游戏进入新回合并等待选杯时，旧标志会让
-- U 误报「已选好第 N 杯；等魔女」，实际游戏在等玩家选杯（实测卡住一整轮）。
function M.sync_glass_round()
    local rid = M.round_id()
    if rid == nil then return end
    if glass_round ~= rid then
        if glass_round ~= nil and glass_picked then
            U.log('glass: round %s -> %s, clear picked', tostring(glass_round), tostring(rid))
        end
        glass_round = rid
        glass_picked = false
        glass_picked_idx = nil
    end
end

-- 开发期诊断：选杯阶段判定为什么失败（用户实测「玻璃阶段被当成剧情」时用）。
function M.diag_glass()
    local out = {}
    out[#out + 1] = 'phase=' .. tostring(U.safe(function() return M.phase_now() end))
    out[#out + 1] = 'round=' .. tostring(M.round_id())
    out[#out + 1] = 'picked=' .. tostring(glass_picked) .. '/' .. tostring(glass_picked_idx)
    local gs = M.glasses() or {}
    out[#out + 1] = 'glasses=' .. tostring(#gs)
    for i, it in ipairs(gs) do
        out[#out + 1] = string.format(' g%d open=%s sel=%s foc=%s x=%s', i,
            tostring(it.opened), tostring(it.selected), tostring(it.focused), tostring(it.x))
    end
    local guides = all_instances('WB_MainGame_SelectGlassGuide_C')
    out[#out + 1] = 'guide_n=' .. tostring(#guides)
    for _, w in ipairs(guides) do
        out[#out + 1] = string.format(' gd vis=%s shown=%s path=%s',
            tostring(U.safe(function() return w:IsVisible() end, nil)),
            tostring(U.safe(function() return w.bIsShown end, nil)),
            tostring(U.path_of(w)))
    end
    local ab = all_instances('GA_MainGameState_SelectGlassPlayer_C')
    out[#out + 1] = 'selectglass_ability_n=' .. tostring(#ab)
    for _, a in ipairs(ab) do
        out[#out + 1] = ' ab valid=' .. tostring(U.safe(function() return a:IsValid() end, nil))
            .. ' path=' .. tostring(U.path_of(a))
    end
    local oktr, tr = pcall(function() return require('trick').active() end)
    out[#out + 1] = 'trick=' .. tostring(oktr and tr)
    local okp, pm = pcall(require, 'prep')
    if okp and pm ~= nil then
        out[#out + 1] = 'prep_vis=' .. tostring(U.safe(function() return pm.visible() end, nil))
            .. ' discard=' .. tostring(U.safe(function() return pm.discard_active() end, nil))
    end
    local ss = main_game_subsystem()
    if ss ~= nil then
        out[#out + 1] = 'game_phase=' .. tostring(U.safe(function() return ss.CurrentPhase end, nil))
            .. ' turn=' .. tostring(U.safe(function() return ss.CurrentTurn end, nil))
    end
    return table.concat(out, ' | ')
end

function M.scores()
    local out = { fam = {}, you = {}, coin = {}, bonus = {} }
    for _, item in ipairs(ui_items()) do
        local owner = item.owner or ''
        local name = item.name or ''
        local text = item.text or ''
        local function fill(bucket)
            if name:find('TextBlock_MAX', 1, true) then bucket.max = text
            elseif name:find('TextBlock_Score', 1, true) then bucket.score = text
            else bucket.name = text end
        end
        if owner:find('Score_Fam', 1, true) then
            fill(out.fam)
        elseif owner:find('Score_Player', 1, true) then
            fill(out.you)
        elseif owner:find('WB_Coin', 1, true) then
            if text:sub(1, 1) == '+' then
                out.bonus[#out.bonus + 1] = text
            else
                out.coin[#out.coin + 1] = text
            end
        elseif owner:find('WB_MainGame_DrinkDeckBonus', 1, true) then
            out.bonus[#out.bonus + 1] = text
        end
    end
    return out
end

local function score_text(label, s)
    if s == nil or (s.name == nil and s.score == nil) then return nil end
    local hp = s.score or '?'
    if s.max ~= nil then hp = hp .. '/' .. s.max end
    return label .. (s.name and (' ' .. s.name) or '') .. ' ' .. hp
end

local function name_of(item)
    if item.name ~= nil and item.name ~= '' then return item.name end
    return L.t('unknown_drink')
end

local function tidy(text)
    if text == nil then return '' end
    local t = tostring(text)
    t = t:gsub('%s*:%s*', '：')
    t = t:gsub('%s+', ' ')
    t = t:gsub('挑战加成$', '')
    return U.trim(t)
end

-- 规则牌的名字与正文：规则牌阶段（WB_MainGame_SuggestFamRule 的 Dialogue）和选酒阶段
-- 左上角的 CurrentFamRule 都可能显示，两处都收。名字/正文用离线 FamRule 表归一成
-- 本地化的「双倍；获得的硬币…」：19:46 实机 F2 证实，规则牌上只读得到正文（在
-- SuggestFamRule 的 Dialogue 里），「双倍」这种名字与「更改规则」标题读不到控件文本；
-- 旧实现只收 CurrentFamRule，规则牌阶段拿不到任何文字，只剩一句「B 接受」。
-- 自动播报和 U 共用这一份，避免两处各拼一份、口径漂移。
local function rule_texts(items)
    -- 优先直接从活体 WB_MainGame_SuggestFamRule_C（Skill Item Data / Dialogue）取完整规则名+正文，
    -- 首帧就能拿到，避免淡入动画期间 ui.collect() 还没扫到正文导致只念「B 接受」。
    local ok_s, direct = pcall(function() return require('screens').suggest_fam_rule() end)
    if ok_s and type(direct) == 'string' and direct ~= '' then
        return { direct }
    end
    local raw, seen = {}, {}
    for _, item in ipairs(items) do
        local owner = item.owner or ''
        local v = tidy(item.text or '')
        if (owner:find('SuggestFamRule', 1, true) or owner:find('CurrentFamRule', 1, true))
            and v ~= '' and not U.is_placeholder(v) and not seen[v] then
            seen[v] = true
            raw[#raw + 1] = v
        end
    end
    if #raw == 0 then return {} end
    local fam = require('famrule')
    local name, body, rest = nil, nil, {}
    for _, v in ipairs(raw) do
        if v ~= '更改规则' then
            local id = fam.find(v)
            if id ~= nil then
                local r = fam.get(id)
                if r ~= nil then
                    if name == nil and r.name ~= '' then name = r.name end
                    if body == nil and r.desc ~= '' then body = r.desc end
                end
            else
                local by_desc = fam.name_for_desc and fam.name_for_desc(v) or nil
                if by_desc ~= nil then
                    if name == nil then name = by_desc end
                    if body == nil then body = v end
                else
                    local b = fam.body_of(v)
                    if b ~= nil and b ~= '' then
                        if body == nil then body = b end
                    else
                        rest[#rest + 1] = v
                    end
                end
            end
        end
    end
    -- 正文自带句号（「…默认度数为 9。」），模板还会再加一句号，会念成「9。。B 接受」。
    if body ~= nil then body = body:gsub('。$', '') end
    local out = {}
    if name ~= nil and name ~= '' then
        out[#out + 1] = name
        if body ~= nil and body ~= '' then out[#out + 1] = body end
    elseif body ~= nil and body ~= '' then
        out[#out + 1] = body
    end
    -- 认不出名字时保留读到的原文（例如只剩「梵诡」这种标签）；认出名字后不把
    -- 「梵诡」这类标签混进规则句里（「梵诡」是魔女技名，不是规则名）。
    if name == nil then
        for _, v in ipairs(rest) do out[#out + 1] = v end
    end
    return out
end

local function glass_text(item, ordinal)
    -- 未翻开的杯子（问号）不能报酒名和度数：那是游戏故意藏起来的信息，
    -- 报出来就等于透视（用户实测：U 能看见问号杯的酒精度）。
    -- 显示门槛只看 bIsOpenedToPlayer（BP_Glass.Update Text V2 的 JumpIfNot 条件）；
    -- bIsKnownToPlayer 与画面显示无关，用它会把问号杯的真实度数报出来（A2）。
    if item.opened ~= true then return L.t('glass_unknown', ordinal) end
    local parts = { L.t('glass_n', ordinal), name_of(item), L.t('alcohol', tostring(item.alcohol)), L.t('points', tostring(item.tp)) }
    if item.special then parts[#parts + 1] = L.t('special_drink') end
    if item.lie and not item.opened then parts[#parts + 1] = L.t('unconfirmed') end
    return table.concat(parts, '，')
end

local function bottle_text(item, ordinal)
    local parts = { L.t('bottle_n', ordinal), name_of(item), L.t('alcohol', tostring(item.alcohol)), L.t('points', tostring(item.tp)) }
    if item.special then parts[#parts + 1] = L.t('special_drink') end
    return table.concat(parts, '，')
end

local function has_explore_icons(items)
    for _, item in ipairs(items) do
        local text = U.trim(item.text or '')
        local owner = item.owner or ''
        if (text == '␯' or text == '␤' or text == '␮' or text == 'ＷＡＳＤ')
            and (owner:find('OperateGuide', 1, true) or owner:find('InteractInputButton', 1, true)) then
            return true
        end
    end
    return false
end

-- 酒瓶阶段的键盘替代：WB_Choise 上的方向键焦点不一定听键盘（实测按 RIGHT 没反应），
-- 所以直接把「更改 / 就是它了」这两个回调当成按钮来调用，效果与鼠标点它们相同。
local function invoke(choice, name)
    if choice == nil then return false, 'no widget' end
    local d = prop(choice, name, nil)
    if d == nil then return false, 'no delegate' end
    local ok, bindings = pcall(function() return d:GetBindings() end)
    if not ok or type(bindings) ~= 'table' or bindings[1] == nil then return false, 'no binding' end
    local x = bindings[1]
    local fn = U.safe(function() return x.FunctionName:ToString() end, nil)
    if fn == nil or fn == '' or x.Object == nil then return false, 'bad binding' end
    local called, err = pcall(function() return x.Object[fn](x.Object) end)
    return called, err
end

-- 找按钮：choice 子树里名字带 NavButtonLeft / NavButtonRight 的那个 UINavButtonBase。
local function find_button(choice, name)
    local root = U.path_of(choice)
    if root == nil or root == '' then return nil end
    local pref = root .. '.'
    local needle = '.' .. name .. '.'
    for _, b in ipairs(FindAllOf('UINavButtonBase') or {}) do
        local p = U.path_of(b) or ''
        if p ~= '' and p:sub(1, #pref) == pref and p:find(needle, 1, true) then return b end
    end
    return nil
end

-- 按按钮自己的 OnClicked 绑定（和鼠标点下去是同一条路）。
local function press_nav(b)
    if b == nil then return false, 'no button' end
    local d = U.safe(function() return b.OnClicked end, nil)
    if d == nil then return false, 'no OnClicked' end
    local ok, binds = pcall(function() return d:GetBindings() end)
    if not ok or type(binds) ~= 'table' or binds[1] == nil then return false, 'no binding' end
    local x = binds[1]
    local fn = U.safe(function() return x.FunctionName:ToString() end, nil)
    if fn == nil or fn == '' or x.Object == nil then return false, 'bad binding' end
    local called, err = pcall(function() return x.Object[fn](x.Object) end)
    return called, err
end

-- 按「导航按钮被按下」的蓝图事件：鼠标点「就是它了 / 更改」时，Slate 的点击最终调用的就是
-- WB_Choise_C 上 BndEvt__..._NavButtonRight_K2Node_ComponentBoundEvent_6_OnPressedEvent 这类函数。
-- 实测这是唯一能在没有鼠标的情况下真正推进演出的入口（OnPressedRight 广播、ChobiChoice*、
-- 内部按钮 OnClicked 都不会推进）。参数就是那个导航按钮控件自己。
local function bound_press(choice, side)
    local tail = side == 'left' and 'NavButtonLeft' or 'NavButtonRight'
    local root = U.path_of(choice)
    if root == nil or root == '' then return false, 'no root' end
    local pref = root .. '.'
    local nav = nil
    for _, w in ipairs(FindAllOf('WB_UINavButton_NoImage_C') or {}) do
        local p = U.path_of(w) or ''
        if p ~= '' and p:sub(1, #pref) == pref and p:sub(-#tail) == tail then nav = w end
    end
    if nav == nil then return false, 'no nav widget' end
    local fn = nil
    local cls = U.safe(function() return choice:GetClass() end, nil)
    if cls == nil then return false, 'no class' end
    pcall(function()
        cls:ForEachFunction(function(f)
            local nm = U.safe(function() return f:GetFName():ToString() end, nil)
            if nm ~= nil and nm:find('BndEvt__', 1, true) and nm:find(tail, 1, true)
                and nm:find('OnPressedEvent', 1, true) then
                fn = nm
            end
        end)
    end)
    if fn == nil then return false, 'no bound event' end
    local ok, err = pcall(function() return choice[fn](choice, nav) end)
    return ok, ok and fn or err
end

-- 真正的「选择」：优先按导航按钮的绑定事件（= 鼠标点击那条路），
-- 其次 ChobiChoiceLeft/Right，最后才是广播 OnPressedLeft/Right。
-- 只调 OnPressedRight 的话，规则牌那一步会把演出卡住（实测接受后对话不再推进、回车与 ESC 都没反应）。
local function choose(choice, side)
    if choice == nil then return false, 'no widget' end
    local okb, why = bound_press(choice, side)
    if okb then return true, why end
    local name = side == 'left' and 'ChobiChoiceLeft' or 'ChobiChoiceRight'
    local ok, err = pcall(function() choice[name](choice) end)
    if ok then return true, name end
    local btn = find_button(choice, side == 'left' and 'NavButtonLeft' or 'NavButtonRight')
    local okp, errp = press_nav(btn)
    if okp then return true, 'button' end
    local dname = side == 'left' and 'OnPressedLeft' or 'OnPressedRight'
    local okd, errd = invoke(choice, dname)
    if okd then return true, dname end
    return false, why or err or errp or errd
end

-- 念当前三瓶酒（品名 + 度数），换一组之后要重新念。
local function bottle_list_line()
    local list = M.bottles() or {}
    if #list == 0 then return L.t('phase_bottle', (CFG.keys and CFG.keys.board) or 'U') end
    local parts = {}
    for i, item in ipairs(list) do
        local nm = name_of(item)
        if nm == '' then nm = L.t('bottle_n', i) end
        parts[#parts + 1] = nm .. ' ' .. L.t('alcohol', tostring(item.alcohol))
    end
    return L.t('bottle_list_only', table.concat(parts, '；'))
end

-- 金币：ui.collect 里不一定随时有（WB_Coin 只在部分阶段挂出来），再直接读控件字段兜底。
local function coins_text()
    local sc = M.scores()
    if sc.coin[1] ~= nil then return sc.coin[1] end
    local F = focus_mod()
    for _, cls in ipairs({ 'WB_MainGame_Coin_C', 'WB_Coin_C' }) do
        local w = first_instance(cls)
        if w ~= nil and F ~= nil then
            for _, field in ipairs({ 'Money_text', 'MoneyText', 'CoinText', 'ValueText' }) do
                local t = F.field_text(w, field)
                if t ~= nil and t ~= '' then return U.trim(t) end
            end
        end
    end
    return nil
end

-- 金币数字：coins_text 的文本可能是「837」也可能带前缀，取第一个数字。
local function coin_number()
    local t = coins_text()
    if t == nil then return nil, nil end
    local n = tonumber(t:match('(%d+)'))
    return n, t
end

-- 换酒/换规则要花金币：蓝图里游戏只在扣完钱后按余额禁用「更改」按钮
-- （WB_Choise->Disable Press Left()），而模组直接调用绑定委托会绕过这个禁用，
-- 于是金币不够也能换、甚至把金币扣成负数（2026-12-14 用户实测）。
-- 按 V 之前先读当前费用和金币余额，不够就只播报、不按键。
-- 费用以控件上当场显示的数字为准：能力实例的 RerollCost 实测会读回 0
-- （16:10 实测 cost=0(ability) 而控件上写着「更改，10」），退回能力值会漏拦。
local function reroll_cost(ab, choice)
    local from_ability = nil
    if ab ~= nil then
        local v = U.safe(function() return ab.RerollCost end, nil)
        if type(v) == 'number' then from_ability = v end
    end
    local from_chooser = nil
    local F = focus_mod()
    if choice ~= nil and F ~= nil then
        local t = U.trim(F.text_of(choice) or '')
        for _, word in ipairs({ '更改', 'チェンジ', 'Change' }) do
            local pos = t:find(word, 1, true)
            if pos ~= nil then
                local n = tonumber(t:sub(pos + #word):match('^[^%d]*(%d+)'))
                if n ~= nil then from_chooser = n end
                break
            end
        end
    end
    if from_chooser ~= nil and from_chooser > 0 then return from_chooser, 'chooser' end
    if from_ability ~= nil then return from_ability, 'ability' end
    if from_chooser ~= nil then return from_chooser, 'chooser' end
    return nil, 'unknown'
end

local function at_bottle()
    -- 不要把 M.phase() 当守卫：它把「桌上有杯子」也算成选杯阶段。
    local items = ui_items()
    return has_bottle_marker(items) or has_rule_marker(items)
end

-- 防止 Windows 按键连发/长按把同一块板子连按两次：实测一回合里连按两次接受，
-- 游戏会停在「酒倒完了但下一状态没起来」的 limbo（回车、ESC 都无效）。
local last_accept_ms = -10000
-- 接受流程的代际号：连按时只保留最新一条验证链，旧链静默退出。
-- 规则牌绝不能自动重按（文档实测：重复按接受会把对话卡死、回车与 ESC 失效）。
local accept_gen = 0

-- verify 是延迟回调：里面任何一处抛错都不能静默消失（13:34 规则接受后
-- 日志里完全看不到 settled/没生效，就是回调异常被吞了）。统一包 pcall 并记日志。
local function verify_call(verify, attempt)
    local ok, err = pcall(verify, attempt)
    if not ok then U.log('state: accept verify error: %s', tostring(err)) end
end

function M.accept_bottle()
    local items = ui_items()
    if require('modal').visible() then
        S.speak(L.t('modal_confirm_hint', 'F9'), 'ui')
        return false
    end
    local now = U.clock_ms()
    if now - last_accept_ms < 500 then
        U.log('state: accept ignored (debounce %dms)', now - last_accept_ms)
        return false
    end
    -- 守卫以主状态机能力为准：只有规则牌 / 酒瓶板在场时 B 才是「接受」。
    -- 之前只看控件文字，会在规则牌阶段按到残留的酒瓶板（或反过来），
    -- 那正是 limbo 的触发路径。
    local w, kind, ability = stage_chooser()
    local phase_now = M.phase(items)
    if kind == nil then
        -- 兜底：能力实例不在时（旧版本存档、异常帧）退回文字判据。
        local is_rule_t = has_rule_marker(items)
        local is_bottle_t = has_bottle_marker(items)
        if not (is_rule_t or is_bottle_t) then
            U.log('state: accept ignored (no stage ability; phase=%s rule=%s bottle=%s)',
                tostring(phase_now), tostring(is_rule_t), tostring(is_bottle_t))
            S.speak(L.t('bottle_not_now'), 'ui')
            return false
        end
        kind = (is_rule_t and not is_bottle_t) and 'rule' or 'bottle'
        w = active_choice() or choice_by_text(kind == 'rule')
        if w ~= nil then
            U.log('state: accept %s via text fallback %s', kind, U.path_of(w) or '?')
        end
    end
    -- 倒酒窗口里不再按 B：此时酒瓶能力往往还活着（stage=bottle），但它的接受已经处理过。
    -- 13:44 实测第二次「接受」落在倒酒动画上，游戏勉强没卡；旧版本正是这样进的 limbo。
    if kind == 'bottle' and glass_opened(M.glasses()) then
        U.log('state: accept ignored (pour in progress, glasses opened)')
        return false
    end
    -- 真正执行「按接受」：抽成函数，好让「等控件出现」的短轮询复用它。
    local function run(w, where, ability)
        local now2 = U.clock_ms()
        local wpath = U.path_of(w) or '?'
        local wtext = ''
        do
            local F = focus_mod()
            if F ~= nil then wtext = U.trim(F.text_of(w) or '') end
        end
        U.log('state: accept %s target=%s text=%s ability=%s inventory[%s]',
            where, wpath, wtext ~= '' and wtext or '-',
            ability ~= nil and (U.path_of(ability) or '?') or '-', chooser_inventory())
        local ok, err = choose(w, 'right')
        if not ok then
            U.log('state: accept %s failed: %s (%s)', where, tostring(err), wpath)
            S.speak(L.t('accept_fail'))
            return false
        end
        last_accept_ms = now2
        U.log('state: accept %s via %s (%s)', where, tostring(err), wpath)
        -- 回调跑通不等于游戏接受了。判据不能只看「标记还在不在」：接受动画的 2 秒里
        -- 标记本来就还在，会假报「没生效」。所以先看状态机能力有没有换板，其次看
        -- 阶段推进（story/glass/pour）和新台词这两种证据。
        S.speak(L.t('accept_pressed'), 'ui')
        local phase_before = M.phase()
        local dlg_before = nil
        local ok_dlg, DLG = pcall(require, 'dialogue')
        if ok_dlg and DLG ~= nil and DLG.current_text ~= nil then dlg_before = DLG.current_text() end
        local rule_before = table.concat(rule_texts(ui_items()) or {}, '|')
        local round_before = M.round_id()
        local function advanced_now()
            if stage_now() ~= where then return true, 'stage changed' end
            local now_items = ui_items()
            local markers_left
            if where == 'rule' then
                markers_left = has_rule_marker(now_items) and not has_bottle_marker(now_items)
            else
                markers_left = has_bottle_marker(now_items)
            end
            if not markers_left then return true, 'markers gone' end
            -- 规则生效的硬证据：桌面上的规则文字变了。
            local rt = table.concat(rule_texts(now_items) or {}, '|')
            if rt ~= '' and rt ~= rule_before then return true, 'rule text' end
            local rid = M.round_id()
            if rid ~= nil and rid ~= 0 and rid ~= round_before then
                return true, 'round ' .. tostring(rid)
            end
            local ph = M.phase()
            if ph ~= nil and ph ~= (phase_before or '') and
                (ph == 'glass' or ph == 'story' or ph == 'pour' or ph == 'bottle') then
                return true, 'phase=' .. tostring(ph)
            end
            if ok_dlg and DLG ~= nil and DLG.current_text ~= nil then
                local d = DLG.current_text()
                if d ~= nil and d ~= '' and d ~= (dlg_before or '') then return true, 'dialogue' end
            end
            return false
        end
        -- 先把代际号加一，再把它交给 verify：之前写成「先取旧值、后加一」，
        -- 导致每条验证链第一句就因 gen ~= accept_gen 静默退出（14:29 实测无 settled 日志）。
        accept_gen = accept_gen + 1
        local gen = accept_gen
        local function verify(attempt)
            if gen ~= accept_gen then return end
            if S.muted and S.muted() then return end
            local okm, moved, why = pcall(advanced_now)
            if not okm then
                U.log('state: accept verify advanced_now error: %s (stage=%s)', tostring(moved), tostring(stage_now()))
                return
            end
            if moved then
                U.log('state: accept %s settled (%s attempt=%d)', where, tostring(why), attempt)
                if where == 'rule' then S.speak(L.t('rule_accepted'), 'ui') end
                return
            end
            if where == 'bottle' then
                -- 酒瓶板重按是安全的：没生效时板子还是同一块，重按不会碰下一块板。
                if attempt < 2 and stage_now() == where then
                    local w2 = stage_chooser(where)
                    if w2 ~= nil then
                        local ok2, why2 = choose(w2, 'right')
                        U.log('state: accept bottle retry (%s) attempt=%d target=%s',
                            tostring(ok2 and why2 or 'fail'), attempt + 1, U.path_of(w2) or '?')
                        ExecuteWithDelay(2600, function() verify_call(verify, attempt + 1) end)
                        return
                    end
                end
            elseif attempt < 2 then
                -- 规则牌只等，绝不自动重按：文档实测重复按接受会把对话卡死（limbo）。
                ExecuteWithDelay(1600, function() verify_call(verify, attempt + 1) end)
                return
            end
            U.log('state: accept %s did not take effect (stage=%s path=%s)',
                where, tostring(stage_now()), wpath)
            S.speak(where == 'rule' and L.t('rule_not_taken') or L.t('bottle_not_taken'), 'ui')
        end
        ExecuteWithDelay(2600, function() verify_call(verify, 1) end)
        return true
    end
    if w == nil then
        -- 12:08 实测：规则牌的「选择；左，更改」焦点先出现，WB_Choise 的 IsVisible
        -- 晚几百毫秒才变 true。玩家卡这零点几秒按 B 会落空。这里短轮询等它出现，
        -- 出现后只按一次（不是重试风暴）；等不到才提示用户再按。
        local my_gen = accept_gen
        local tries = 0
        local function await_chooser()
            tries = tries + 1
            if my_gen ~= accept_gen then return end
            local w2, kind2, ability2 = stage_chooser()
            if w2 ~= nil then
                U.log('state: accept chooser appeared after %dms (stage=%s)',
                    tries * 250, tostring(kind2 or kind))
                run(w2, kind2 or kind, ability2)
                return
            end
            if tries < 6 then
                ExecuteWithDelay(250, await_chooser)
                return
            end
            U.log('state: accept ignored (no chooser after %dms; stage=%s inventory[%s])',
                tries * 250, tostring(kind), chooser_inventory())
            S.speak(L.t('bottle_retry_hint'), 'ui')
        end
        U.log('state: accept waiting for chooser (stage=%s)', tostring(kind))
        ExecuteWithDelay(250, await_chooser)
        return true
    end
    return run(w, kind, ability)
end

function M.reroll_bottle()
    local items = ui_items()
    local choice, kind, ab = stage_chooser()
    if kind == nil then
        -- 兜底：能力实例不在时看文字。
        if not at_bottle() then
            S.speak(L.t('bottle_not_now'), 'ui')
            U.log('state: reroll ignored (phase=%s)', tostring(M.phase(items)))
            return false
        end
        kind = (has_rule_marker(items) and not has_bottle_marker(items)) and 'rule' or 'bottle'
        choice = active_choice()
        if choice == nil then choice = choice_by_text(false) end
    end
    if choice == nil then
        U.log('state: reroll ignored (no chooser; stage=%s inventory[%s])',
            tostring(kind), chooser_inventory())
        S.speak(L.t('bottle_not_now'), 'ui')
        return false
    end
    -- 金币不够就只播报、不按键（游戏只挡鼠标，不挡绑定的「更改」回调）。
    local cost, csrc = reroll_cost(ab, choice)
    local coin, ctext = coin_number()
    U.log('state: reroll check kind=%s cost=%s(%s) coin=%s(%s)',
        tostring(kind), tostring(cost), tostring(csrc), tostring(coin), tostring(ctext))
    if cost ~= nil and coin ~= nil and coin < cost then
        U.log('state: reroll blocked, not enough coins (coin=%d cost=%d)', coin, cost)
        S.speak(L.t('reroll_no_coin', cost, coin), 'ui')
        return false
    end
    U.log('state: reroll %s target=%s', tostring(kind), U.path_of(choice) or '?')
    local coins_before = coins_text()
    local ok, err = choose(choice, 'left')
    if ok then
        if kind == 'rule' then
            S.speak(L.t('rule_rerolled') .. '；' .. L.t('phase_rule',
                (CFG.keys and CFG.keys.accept) or 'B', (CFG.keys and CFG.keys.reroll) or 'V'), 'ui')
        else
            S.speak(L.t('rerolled') .. '；' .. bottle_list_line(), 'ui')
        end
        U.log('state: reroll %s', tostring(kind))
        if coins_before ~= nil then
            ExecuteWithDelay(900, function()
                if S.muted and S.muted() then return end
                local coins_after = coins_text()
                if coins_after == nil or coins_after == coins_before then return end
                local b, a = tonumber(coins_before), tonumber(coins_after)
                local msg = (b ~= nil and a ~= nil)
                    and L.t('rerolled_coins', b - a, a)
                    or L.t('rerolled_coins_plain', coins_before, coins_after)
                S.speak(msg, 'ui')
                U.log('state: coins %s -> %s', coins_before, coins_after)
            end)
        end
        return true
    end
    U.log('state: reroll bottle failed: %s', tostring(err))
    S.speak(L.t('reroll_fail'))
    return false
end

function M.read_board()
    local items = ui_items()
    M.sync_glass_round()
    -- 弹窗盖住桌面时，先说弹窗：此时画面上的按钮基本按不到。
    local modal = require('modal')
    if modal.visible() then
        local md = modal.current()
        local text = L.t('modal_line', md.text)
        local sel = modal.selection()
        if sel ~= nil then
            text = text .. L.t('modal_current', sel)
        else
            text = text .. L.t('modal_no_selection')
        end
        text = text .. L.t('modal_nav_hint')
        S.speak(text)
        U.log('state: modal %s', text:sub(1, 160))
        return text
    end
    -- 开机/标题这类全屏界面既不是 UINav 菜单、也没有局面：
    -- 直接念屏幕上的文字（免责声明、开始游戏、继续等）。
    local function front_screen_visible(cls)
        for _, w in ipairs(FindAllOf(cls) or {}) do
            local p = U.path_of(w)
            if p and p:find('^/Engine/Transient') then
                local vis = false
                pcall(function() vis = w:IsVisible() end)
                if vis then return true end
            end
        end
        return false
    end
    local Focus = require('focus')
    for _, cls in ipairs({ 'WB_Boot_C' }) do
        if front_screen_visible(cls) then
            local text = Focus.screen_text(8)
            if text ~= nil and text ~= '' then
                text = cls .. '：' .. text
                S.speak(text)
                U.log('state: front %s', cls)
                return text
            end
        end
    end
    -- 覆盖层优先：图鉴/菜单/设置盖在游戏上时，桌面局面已经不是用户看到的画面。
    -- 只认这些“全屏覆盖层”类；桌面/探索的 HUD 控件（WB_Choise、WB_MainGame 等）
    -- 仍交给下面的局面朗读，那里信息更全。
    local OVERLAY_CLASSES = {
        'WB_TrickList_C', 'WB_GameMenu_C', 'WB_Setting_C', 'WB_Title_C',
        'WB_MainGame_BeforeStart_V2_C', 'WB_MainGame_SelectSkillCard_C',
        'WB_MainGame_SelectSkillItem_C',
        'WB_DifficultySelect_C', 'WB_TipsList_C', 'WB_Ending_C',
        'WB_CommonDialogue_ForSearch_C',
    }
    local fw = Focus.active_class()
    local overlay = nil
    if fw ~= nil then
        for _, cls in ipairs(OVERLAY_CLASSES) do
            if fw:find(cls, 1, true) then overlay = cls break end
        end
    end
    if overlay ~= nil then
        local text = nil
        if overlay == 'WB_TrickList_C' then
            text = require('tricklists').read()
        elseif overlay == 'WB_GameMenu_C' then
            text = require('menu').read()
        elseif overlay == 'WB_MainGame_BeforeStart_V2_C' then
            text = require('prep').read()
        elseif overlay == 'WB_DifficultySelect_C' or overlay == 'WB_TipsList_C'
            or overlay == 'WB_CommonDialogue_ForSearch_C'
            or overlay == 'WB_Ending_C' then
            -- 难度选择 / Tips / 结局：结构见 screens.lua 顶部注释，尚未实机验证。
            text = require('screens').read() or Focus.read()
        elseif overlay == 'WB_MainGame_SelectSkillItem_C' then
            -- 卡牌详情页：Dialogue 里有标题/条件/效果文字，优先读它。
            text = require('carddetail').read() or Focus.read()
        elseif overlay == 'WB_MainGame_SelectSkillCard_C' then
            -- 出牌界面：一排卡只显示卡面，名称/效果都在数据里，走 hand 的读取。
            text = require('hand').select_read() or Focus.read()
        else
            text = Focus.read()
        end
        if text ~= nil then
            S.speak(text)
            U.log('state: overlay %s', fw)
            return text
        end
    end
    -- 技能卡选择：手牌摊开等玩家点一张卡，或者点「返回」不用卡。
    -- 这个阶段没有 UINav 焦点、画面上的卡是纯图片，必须走 trick 模块的数据读取。
    if trick_active() then
        local text = require('trick').read()
        if text ~= nil then
            S.speak(text)
            U.log('state: trick %s', text:sub(1, 160))
            return text
        end
    end
    -- 过场漫画/演出：桌面控件还留在后台（三杯、酒瓶仍在），但玩家看到的是演出画面，
    -- 必须优先念演出文本，否则 U 会把上一拍的杯/瓶数据当成当前局面念出来。
    local comic = U.safe(function() return require('screens').comic() end)
    if comic ~= nil then
        S.speak(comic)
        U.log('state: comic')
        return comic
    end
    local trick = require('tricklists')
    if trick.visible() then
        local text = trick.read()
        if text ~= nil then
            S.speak(text)
            U.log('state: tricklist')
            return text
        end
    end
    local menu = require('menu')
    if menu.visible() then
        local text = menu.read()
        if text ~= nil then
            S.speak(text, 'ui')
            U.log('state: gamemenu')
            return text
        end
    end
    -- 灵魂 BUFF 选择屏（WB_CommonDialogue_ForSearch_C）开启时，按 U 优先读完整 BUFF 正文 + 选项，
    -- 不再只报「桌面；2 个选项：不喝 / 喝下」。
    local ok_sd, sd_vis = pcall(function() return require('screens').search_dialogue_visible() end)
    if ok_sd and sd_vis then
        local sd_txt = U.safe(function() return require('screens').read() end, nil)
        if sd_txt ~= nil and sd_txt ~= '' then
            S.speak(sd_txt, 'ui')
            U.log('state: search_dialogue %s', sd_txt:sub(1, 180))
            return sd_txt
        end
    end
    -- 未知的全屏 UINav 界面（难度选择、结算、GameOver、灵魂结果等）：
    -- 有 ActiveWidget 且不属于游戏内 HUD 时按控件朗读，避免把整屏弹窗当成桌面。
    if fw ~= nil
        and not fw:find('^WB_MainGame')
        and not fw:find('^BCS_MainGame')
        and not fw:find('WB_Choise')
        and not fw:find('WB_MainGame_Board') then
        local text = Focus.read()
        if text ~= nil then
            S.speak(text, 'ui')
            U.log('state: screen %s', fw)
            return text
        end
    end
    -- 没有焦点控件的整屏界面（奖励、难度、GameOver 等）：优先用 screens 结构化朗读，再退回整屏文字。
    for _, cls in ipairs({ 'WB_RewardAcceptDialogue_C', 'WB_DifficultySelect_C', 'WB_GameOver_C',
                           'WB_LevelUpOk_C', 'WB_SoulResult_C', 'WB_Ending_C', 'WB_Credits_C', 'WB_TipsList_C' }) do
        if front_screen_visible(cls) then
            local text = nil
            if cls == 'WB_Credits_C' then
                text = require('staffroll').read()
            else
                text = U.safe(function() return require('screens').read() end, nil)
            end
            if text == nil or text == '' then
                text = Focus.screen_text(12)
            end
            if text ~= nil and text ~= '' then
                S.speak(text, 'ui')
                U.log('state: screen_text %s', cls)
                return text
            end
        end
    end
    if require('ui').is_exploring(items) then
        local ex = require('explore').status()
        local scan_key = (CFG.keys and CFG.keys.scan) or 'P'
        local text = ex or L.t('explore_scene_short', scan_key)
        S.speak(text, 'ui')
        U.log('state: exploration')
        return text
    end

    local phase = M.phase(items)
    -- 技能卡选杯屏（查验/祈祷/砸杯…）：三杯是「技能目标」，不能念真实度数；
    -- 只报当前高亮（未翻开 = 未知酒）和操作提示，高亮由 tick 继续跟读。
    if phase == 'effect_glass' then
        local text = L.t('effect_glass_hint')
        local gs = M.glasses() or {}
        local fi, fitem = nil, nil
        if #gs > 0 then fi, fitem = M.focused_glass(gs) end
        if fi ~= nil then text = text .. L.t('glass_focus', glass_text(fitem, fi)) end
        S.speak(text, 'ui')
        U.log('state: effect glass %s', text)
        return text
    end
    -- 查验技能进行中：不论当前被判成哪个阶段，都不能把三杯的数据念出来。
    if M.checking_alcohol() then
        local text = L.t('glass_check_pick')
        local gs = M.glasses() or {}
        local fi, fitem = nil, nil
        if #gs > 0 then fi, fitem = M.focused_glass(gs) end
        if fi ~= nil then text = text .. L.t('glass_focus', glass_text(fitem, fi)) end
        S.speak(text, 'ui')
        U.log('state: checking alcohol')
        return text
    end
    if phase == '' then
        -- 有玩家角色就说明在 3D 场景里：优先报“正对着什么/附近几个可交互”。
        local okf, cls = pcall(function() return Focus.active_class() end)
        local no_ui = (not okf) or cls == nil
        if no_ui and not require('modal').visible() then
            local ex = require('explore').status()
            if ex ~= nil then
                S.speak(ex, 'ui')
                U.log('state: exploration (pawn)')
                return ex
            end
        end
    end
    if phase == '' and has_explore_icons(items) then
        local text = L.t('explore_scene')
        S.speak(text)
        U.log('state: exploration (icons)')
        return text
    end
    local glasses = phase == 'glass' and M.glasses() or {}
    local bottles = phase == 'bottle' and M.bottles() or {}
    local sc = M.scores()
    local parts = { L.t('board') }

    -- 醉度：分数板上的 0/54、0/23 与 BCS_DrinkerStatusComponent 完全一致，
    -- 不再重复念两遍，只念一行带标签的「醉度」。
    local drunk = require('drinker').line()
    if drunk then parts[#parts + 1] = drunk end
    if #sc.coin > 0 then
        local coins = {}
        for _, t in ipairs(sc.coin) do
            local v = tidy(t)
            if v ~= '' then coins[#coins + 1] = v end
        end
        if #coins > 0 then
            local plain, delta = {}, {}
            for _, t in ipairs(coins) do
                if t:find('^%-') then delta[#delta + 1] = t else plain[#plain + 1] = t end
            end
            local text = L.t('coin')
            if #plain > 0 then text = text .. ' ' .. table.concat(plain, ' ') end
            if #delta > 0 then text = text .. L.t('coin_delta', table.concat(delta, ' ')) end
            parts[#parts + 1] = text
        end
    end
    if #sc.bonus > 0 then
        local bonus = {}
        for _, t in ipairs(sc.bonus) do
            local v = tidy(t)
            if v ~= '' then bonus[#bonus + 1] = v end
        end
        if #bonus > 0 then parts[#parts + 1] = L.t('bonus') .. ' ' .. table.concat(bonus, ' ') end
    end

    if phase == 'glass' then
        if #glasses == 0 then
            -- 杯子刚被喝掉/正在转场时列表可能是空的：念台词，别输出「酒杯：」。
            local d = require('dialogue').read()
            local line = d and U.trim(d.text or '') or ''
            if line == '' then
                local wl = U.safe(function() return require('screens').dialogue_text() end)
                if wl ~= nil then line = wl end
            end
            if line ~= '' then
                parts[#parts + 1] = L.t('line_label', line)
                parts[#parts + 1] = L.t('story_enter')
            else
                local K = CFG.keys or {}
                parts[#parts + 1] = L.t('board_wait',
                    K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C')
            end
        elseif M.checking_alcohol() then
            -- 查验技能：玩家正在选一杯查看度数。这里绝不能把三杯的度数一起念出来，
            -- 否则「查一杯再取消」就等于零成本看到全部（用户实测过的作弊路径）。
            parts[#parts + 1] = L.t('glass_check_pick')
        else
            local gs = {}
            for i, item in ipairs(glasses) do gs[#gs + 1] = glass_text(item, i) end
            parts[#parts + 1] = L.t('glass_label', table.concat(gs, '；'))
            local fi, fitem = M.focused_glass(glasses)
            if fi ~= nil then
                parts[#parts + 1] = L.t('glass_focus', glass_text(fitem, fi))
            end
            if glass_picked and glass_picked_idx ~= nil then
                parts[#parts + 1] = L.t('glass_waiting', glass_picked_idx)
            else
                local K = CFG.keys or {}
                parts[#parts + 1] = L.t('glass_hint',
                    K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C')
            end
        end
    elseif phase == 'rule' then
        local rule = rule_texts(items)
        local k_a = (CFG.keys and CFG.keys.accept) or 'B'
        local k_r = (CFG.keys and CFG.keys.reroll) or 'V'
        if #rule > 0 then
            -- rule_texts 已归一成「名字；正文」：规则牌上只读得到正文，名字按 FamRule 表反查。
            parts[#parts + 1] = L.t('rule_line', table.concat(rule, '；'), k_a, k_r)
        else
            parts[#parts + 1] = L.t('phase_rule', k_a, k_r)
        end
    elseif phase == 'bottle' then
        local bs = {}
        for i, item in ipairs(bottles) do bs[#bs + 1] = bottle_text(item, i) end
        if #bs > 0 then
            parts[#parts + 1] = L.t('bottle_label', table.concat(bs, '；'))
            parts[#parts + 1] = L.t('bottle_hint')
        else
            -- 酒瓶列表为空却有酒瓶标记：多半是残留控件。宁可念台词，也不要念「酒瓶：」。
            local d = require('dialogue').read()
            local line = d and U.trim(d.text or '') or ''
            if line == '' then
                local wl = U.safe(function() return require('screens').dialogue_text() end)
                if wl ~= nil then line = wl end
            end
            if line ~= '' then
                parts[#parts + 1] = L.t('line_label', line)
                if glass_picked and glass_picked_idx ~= nil then
                    parts[#parts + 1] = L.t('glass_waiting', glass_picked_idx)
                else
                    parts[#parts + 1] = L.t('story_enter')
                end
            else
                local K = CFG.keys or {}
                parts[#parts + 1] = L.t('board_wait',
                    K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C')
            end
        end
    elseif phase == 'pour' then
        -- 三杯倒好/还留在桌上，但游戏没进入选杯：这是倒酒和过场的窗口。
        -- 不报「按 Z/X/C 喝」——选杯能力不在，按了也会被拒；只念台词和等待提示。
        local d = require('dialogue').read()
        local line = d and U.trim(d.text or '') or ''
        if line == '' then
            local wl = U.safe(function() return require('screens').dialogue_text() end)
            if wl ~= nil then line = wl end
        end
        if line ~= '' then
            parts[#parts + 1] = L.t('line_label', line)
        end
        parts[#parts + 1] = L.t('pour_wait', (CFG.keys and CFG.keys.board) or 'U')
    elseif phase == 'story' then
        local info = choice_info(items)
        local labels = info ~= nil and info.labels or {}
        if #labels == 0 then labels = choice_labels(items) end
        if #labels > 0 then
            -- choice_list 的占位是「%d 个选项。当前第 %d 个：%s。其余：%s」，
            -- 少传一个参数 string.format 会失败、原样吐出模板（实测 U 读到 '%%d 个选项…'）。
            local cur_i = 1
            local cur = U.choice_current
            if cur ~= nil and cur ~= '' then
                for i, lab in ipairs(labels) do
                    if lab == cur then cur_i = i break end
                end
            end
            local rest = {}
            for i, lab in ipairs(labels) do
                if i ~= cur_i then rest[#rest + 1] = lab end
            end
            parts[#parts + 1] = L.t('choice_list', #labels, cur_i, labels[cur_i],
                table.concat(rest, '、'))
        else
            local d = require('dialogue').read()
            local line = d and U.trim(d.text or '') or ''
            if line == '' then
                local wl = U.safe(function() return require('screens').dialogue_text() end)
                if wl ~= nil then line = wl end
            end
            if line ~= '' then
                parts[#parts + 1] = L.t('line_label', line)
                if glass_picked and glass_picked_idx ~= nil then
                    parts[#parts + 1] = L.t('glass_waiting', glass_picked_idx)
                else
                    parts[#parts + 1] = L.t('story_enter')
                end
            else
                local K = CFG.keys or {}
                parts[#parts + 1] = L.t('board_wait',
                    K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C')
            end
        end
    else
        local screen = require('focus').screen_text(10)
        if screen ~= nil and screen ~= '' then
            parts[#parts + 1] = L.t('current_screen', screen)
        else
            parts[#parts + 1] = L.t('no_table')
        end
    end

    local text = table.concat(parts, '；')
    S.speak(text)
    U.log('state: %s', text:sub(1, 200))
    return text
end

-- 选杯：游戏原生的键盘做法是「方向键在杯子之间移动高亮（数值或问号跟着亮），
-- 空格或回车喝掉」；鼠标点一下等于立刻喝。模组不替游戏做选择，只负责
-- 把「第几杯、什么酒、怎么喝」念清楚。Z / X / C 保留为「读第 N 杯」的信息键。
-- 技能卡选杯屏（查验 / 祈祷 / 砸杯 / 双杯…）：三杯在桌上、顶部是「返回」按钮，
-- 游戏在等你选一杯「技能目标」。它和「本回合喝哪杯」不是一回事：Z/X/C 不能走喝杯
-- 分支（否则把技能目标当成酒喝掉），而 A/D 移动的杯子高亮又必须念出来。
-- 实测（12-16 09:37–09:48）查验屏：trick.active()=true（返回按钮可见）、
-- prep.visible()=false、桌上 3 杯全未知；游戏原生只认鼠标点杯（回车无效），
-- 点杯走 BP_Glass:Select(player)；「返回」就挂在这块 WB_Common_TrickCancelButton 上。
function M.effect_glass_stage()
    if require('prep').visible() then return false end
    if not trick_active() then return false end
    return #(M.glasses() or {}) > 0
end

-- 查验技能的真实行为（GA_SkillEffect_SelectGlass_CheckGlassAlcohol）：
-- SetSelectionEnabled(true) 后在桌上选杯，选中的那杯 OpenToPlayer(true) → 度数翻开。
-- 能力实例不在 /Engine/Transient 而在 PersistentLevel 的导演对象上（12-16 实测），
-- 旧写法只找 Transient 永远找不到；现在先认「技能卡选杯屏」再认能力，双保险。
function M.checking_alcohol()
    if not M.effect_glass_stage() then return false end
    local ok, list = pcall(function() return FindAllOf('GA_SkillEffect_SelectGlass_CheckGlassAlcohol_C') end)
    if ok and type(list) == 'table' then
        for _, a in ipairs(list) do
            if U.safe(function() return a:IsValid() end) == true then return true end
        end
    end
    return false
end

-- B：确认当前高亮的杯子（技能卡选杯屏用）。原生只认鼠标点杯，键盘玩家靠这里补上。
function M.take_glass_focused()
    local glasses = M.glasses() or {}
    if #glasses == 0 then
        S.speak(L.t('glass_none_shown'), 'ui')
        return false
    end
    local fi = M.focused_glass(glasses)
    if fi == nil then
        S.speak(L.t('glass_none_focused'), 'ui')
        return false
    end
    return M.take_glass(fi)
end

function M.show_glass(idx)
    if require('prep').visible() then
        S.speak(L.t('glass_not_now'), 'ui')
        return false
    end
    local glasses = M.glasses()
    if #glasses == 0 then
        S.speak(L.t('glass_none_shown'), 'ui')
        return false
    end
    if idx < 1 or idx > #glasses then
        S.speak(L.t('glass_only_n', #glasses, idx), 'ui')
        return false
    end
    local K = CFG.keys or {}
    S.speak(L.t('glass_show', glass_text(glasses[idx], idx))
        .. L.t('glass_hint', K.glass1 or 'Z', K.glass2 or 'X', K.glass3 or 'C'), 'ui')
    return true
end

-- 游戏自己的选杯（BP_Glass 蓝图事件 40）就是 UBCS_Glass::Select(Subsystem->Player)：
-- Select 的 Selector 是「喝这杯的人」。乾杯（Cheer）时先 TakeSelectedGlass(Player)，
-- 取不到才退给魔女——之前模组传错对象，结果整杯酒都记在魔女头上，玩家的醉度一直是 0，
-- 这就是用户报的「用 Z/X/C 选酒，酒精度都变成 0 度」。
-- 这里直接把 MainGameSubsystem.Player 传给 Select，等于玩家亲手点了这杯，不模拟键鼠。
main_game_subsystem = function()
    return first_instance('BCS_MainGameSubsystem')
end

function M.player_drinker()
    local ss = main_game_subsystem()
    if ss == nil then return nil end
    local player = prop(ss, 'Player', nil)
    if player == nil then return nil end
    local valid = U.safe(function() return player:IsValid() end, false)
    if not valid or U.path_of(player) == '' then return nil end
    return player
end

-- 本次选杯阶段玩家是否已经选过（选完等魔女选杯，选杯引导还在屏幕上）。

function M.reset_glass_pick()
    glass_picked = false; glass_picked_idx = nil
end

-- Z/X/C：选第 N 杯。查验阶段同样的调用会把这一杯翻开给玩家看。
function M.take_glass(idx)
    M.sync_glass_round()
    -- 只在「游戏真的在等选杯」时允许：Select(player) 会真的喝。
    -- 选卡/对决准备/弃牌界面里按 Z/X/C 绝不能碰杯子——之前没有这层检查，
    -- 卡牌界面里连按 ZXC 会把 Select 广播出去，等卡牌结算后白喝两杯（用户实测）。
    -- 技能卡选杯屏（查验/祈祷/砸杯…）：Z/X/C 选的是技能目标，不是本回合喝的酒；
    -- 不能走 trick 的「不能选杯」分支，后面按 effect 分支单独处理。
    local effect = M.effect_glass_stage()
    if trick_active() and not effect then
        U.log('take_glass: blocked by trick phase (idx=%d)', idx)
        S.speak(L.t('glass_not_now'), 'ui')
        return false
    end
    local okp, prep_mod = pcall(require, 'prep')
    if okp and prep_mod ~= nil and type(prep_mod.visible) == 'function' then
        local pv = U.safe(function() return prep_mod.visible() end, false)
        local pd = U.safe(function() return prep_mod.discard_active() end, false)
        if pv == true or pd == true then
            U.log('take_glass: blocked by prep (visible=%s discard=%s idx=%d)', tostring(pv), tostring(pd), idx)
            S.speak(L.t('glass_not_now'), 'ui')
            return false
        end
    end
    if not (select_glass_active() or glass_guide_shown() or effect) then
        U.log('take_glass: blocked, glass stage not active (idx=%d guide=%s)', idx, tostring(glass_guide_shown()))
        U.log('take_glass: diag %s', M.diag_glass())
        S.speak(L.t('glass_not_now'), 'ui')
        return false
    end
    -- 换回合才清「已选」：引导控件会闪烁，靠它清会被同一回合重复选杯（多喝一杯）。
    -- 统一走 M.sync_glass_round（read_board / take_glass 共用）。
    local glasses = M.glasses()
    if #glasses == 0 then
        -- 没有杯子：要么还没到选杯，要么停在「对决准备」屏。
        if require('prep').visible() then
            S.speak(L.t('glass_not_now'), 'ui')
        else
            S.speak(L.t('glass_none_shown'), 'ui')
        end
        return false
    end
    if idx < 1 or idx > #glasses then
        S.speak(L.t('glass_only_n', #glasses, idx), 'ui')
        return false
    end
    local checking = M.checking_alcohol()
    if glass_picked and not checking and not effect then
        S.speak(L.t('glass_already'), 'ui')
        return false
    end
    local player = M.player_drinker()
    if player == nil then
        S.speak(L.t('glass_no_drinker'), 'ui')
        return false
    end
    local glass = glasses[idx].glass
    local ok = U.safe(function()
        glass:Select(player)
        return true
    end, false) == true
    if not ok then
        S.speak(L.t('glass_fail'), 'ui')
        return false
    end
    U.log('state: select glass %d via Select(player)', idx)
    if checking then
        -- 查验：选中的那杯会被 OpenToPlayer(true) 翻开，但游戏约 5 秒后才翻开
        -- （12:16 实测：11:58:15 按 B → 11:58:20「Burn。」→ 11:58:21 才 opened）。
        -- 旧实现只在 600ms 看一次，那时还没翻开，于是只念一句「正在查验」、从不报结果。
        -- 改成轮询界面真实状态：一翻开就报「查验结果」，最多等 8 秒。
        local tries = 0
        local function poll_check()
            tries = tries + 1
            local now = M.glasses()
            local item = now[idx]
            if item ~= nil and item.opened then
                -- 晚 0.9 秒再报：让「Burn。」那句台词先说完，免得被结果掐掉。
                ExecuteWithDelay(900, function()
                    local cur = M.glasses()[idx]
                    local text = L.t('glass_checked', glass_text(cur or item, idx))
                    S.speak(text)
                    U.log('state: %s', text)
                end)
                return
            end
            if tries < 27 then
                ExecuteWithDelay(300, poll_check)
            else
                S.speak(L.t('glass_check_pick'), 'ui')
                U.log('state: check result not opened (waited %d ms)', tries * 300)
            end
        end
        ExecuteWithDelay(300, poll_check)
        S.speak(L.t('effect_glass_picked', idx), 'ui')
        return true
    end
    if effect then
        -- 其它技能卡选杯（祈祷/砸杯/双杯…）：这杯是技能目标，不是本回合要喝的酒；
        -- 不置 glass_picked，否则接下来真正的选杯会被「这一杯已经选好了」拦下。
        ExecuteWithDelay(700, function()
            local text = L.t('effect_glass_picked', idx)
            S.speak(text)
            U.log('state: %s', text)
        end)
        return true
    end
    glass_picked = true
    glass_picked_idx = idx
    local text = L.t('glass_selected', glass_text(glasses[idx], idx))
    S.speak(text, 'ui')
    U.log('state: %s', text)
    return true
end

-- 兼容旧调用点。
function M.pick_glass(idx)
    return M.take_glass(idx)
end

-- 选杯阶段的高亮变化由游戏自己处理（左右方向键），模组只跟踪 IsFocused
-- 并在切换时补一句「当前第 N 杯」，这样盲人按方向键也能知道选到了哪杯。
local last_glass_focus = nil
local last_glass_none_ticks = 0
local last_glass_spoken_key = nil
local last_glass_spoken_ms = 0
local glass_stage_entered = false
-- 规则牌阶段「当前这句规则」的签名：牌面内容变了（按 V 换了一张、正文刚刷出来）
-- 时要补念——阶段名没变时 observe 会提前 return，必须单独看签名。
local last_rule_sig = nil
-- 阶段播报用的三杯快照；离开选杯阶段时清掉。
local glass_snapshot = nil
local glass_wait_count = 0

local phase_tick_n = 0
-- 喝完等结算念完再报下一阶段，否则「本回合结束」会被新回合的选酒阶段挤到后面。
local settle_pending = false
-- 结算后先等「第 N 轮」那句话出来，再报酒瓶：否则「第 2 轮」会落在酒瓶后面。
-- await_round 由 round_line 成功播报时清掉；settle_until 只是兜底（万一回合号一直没刷新）。
local await_round = false
local await_round_since = 0
-- 第一次看到「等轮次句」的瓶板时刻：从这时起算兜底，规则屏会拖很久。
local await_round_defer = nil
local settle_until = 0
local round_hold_until = 0
-- limbo 观测：倒完酒之后长时间没有任何「能操作」的证据、台词也不变，就是可疑状态。
-- 只用于记日志 + 提示一次，不参与任何按键决策（游戏卡住时模组不能替它决策）。
local limbo_sig = nil
local limbo_since = 0
local limbo_said = false

function M.tick()
    -- 阶段播报：每 4 拍（约 2 秒）看一次界面文本，只在阶段真的变了时说一句。
    -- ui_tick 默认关着（整屏朗读太吵），所以这里自己按低频采样。
    phase_tick_n = phase_tick_n + 1
    -- 游戏自己的阶段编号：只有变化时写一行日志，方便实测时对表（开销极小）。
    local ss = main_game_subsystem()
    if ss ~= nil then
        local cp = U.safe(function() return ss.CurrentPhase end, nil)
        if type(cp) == 'number' and cp ~= last_game_phase then
            last_game_phase = cp
            U.log('state: game phase int=%d turn=%s', cp, tostring(M.round_id()))
        end
    end
    if CFG.phase_tick ~= false and phase_tick_n % 4 == 0 then
        local ok, items = pcall(function() return require('ui').collect() end)
        if ok and type(items) == 'table' then M.observe(items) end
    end
    -- 选杯阶段的高亮会随方向键移动，念出来盲人才能知道现在选的是哪杯。
    -- 技能卡选杯屏（查验/祈祷/砸杯…）同样要念：那一屏高亮的是「技能目标」，
    -- 三杯没翻开时 glass_text 只会说「未知酒」，不会泄密度数。
    if CFG.glass_tick == false then return end
    if not (glass_guide_shown() or M.effect_glass_stage()) then
        last_glass_focus = nil
        last_glass_none_ticks = 0
        glass_stage_entered = false
        -- 不要在这里清 glass_picked：引导控件会闪烁，清了同一回合就能重复选杯
        -- （用户实测 Z/X/C 连按会白喝两杯）。清标记交给回合号变化。
        return
    end
    if glass_picked and not M.effect_glass_stage() then
        -- 已经选过一杯，等魔女选杯/乾杯，屏幕上的高亮不再念（避免两杯都报成"当前"）。
        last_glass_focus = nil
        last_glass_none_ticks = 0
        glass_stage_entered = false
        return
    end
    local glasses = M.glasses()
    if #glasses == 0 then return end
    local idx, item = M.focused_glass(glasses)
    if idx == nil then
        -- 连续两拍以上焦点不在杯子上才清记录，防止动画瞬间抖动导致同一杯复读。
        last_glass_none_ticks = last_glass_none_ticks + 1
        if last_glass_none_ticks >= 2 then
            last_glass_focus = nil
        end
        return
    end
    last_glass_none_ticks = 0
    local key = tostring(idx) .. ':' .. tostring(item.id)
    if key == last_glass_focus then return end
    local now_ms = U.clock_ms()
    if key == last_glass_spoken_key and (now_ms - last_glass_spoken_ms) < 2500 then
        last_glass_focus = key
        return
    end
    local first_focus = not glass_stage_entered
    glass_stage_entered = true
    last_glass_focus = key
    last_glass_spoken_key = key
    last_glass_spoken_ms = now_ms
    local text = L.t('glass_focus', glass_text(item, idx))
    S.speak(text, first_focus and 'panel' or 'nav')
    U.log('state: %s', text)
end

-- 只根据已经采集到的文本提示阶段，不额外查询任何 UObject。
function M.observe(list)
    -- 3D 探索时画面上还留着「选吧」这类残留文本，不能当成选杯阶段。
    if require('ui').is_exploring(list) then
        last_phase = ''
        return
    end
    -- 选杯只认「现在能选」的证据：引导控件显示中，或选杯状态机能力在场。
    -- 但这两样都可能是上一回合的残留（PersistentLevel 里的能力对象不会立刻失效），
    -- 桌上没有酒杯时绝不可能是选杯阶段；否则「规则牌」会被读成「按 Z/X/C 喝」。
    local glasses = M.glasses()
    local guide = (glass_guide_shown() or select_glass_active()) and #glasses > 0
    local choice = false
    choice = choice_info(list) ~= nil
    local rule = has_rule_marker(list)
    local bottle = has_bottle_marker(list)
    -- 技能卡选杯屏：顶部有「返回」按钮（trick_active 为真），但桌上摆的是杯子；
    -- 它不是选卡、也不是本回合的选杯，单独一档。
    local effect_ui = M.effect_glass_stage()
    -- 选卡/准备界面有自己的播报（trick.tick / prep.tick），这里不要抢话。
    local trick_ui = trick_active()
    local prep_ui = false
    do
        local okp, prep_mod = pcall(require, 'prep')
        if okp and prep_mod ~= nil then
            prep_ui = U.safe(function() return prep_mod.visible() end, false) == true
                or U.safe(function() return prep_mod.discard_active() end, false) == true
        end
    end
    -- 顺序即优先级：能选 > 规则牌/酒瓶板 > 选项 > 倒酒等待。
    -- 以前「桌上只要还有杯子就报选杯」，会在倒酒动画、准备屏里误报
    -- 「按 Z/X/C 喝」；09:13 与 11:02 两次卡死现场听到的正是这句。
    local phase
    local ok_sd0, sd_open = pcall(function() return require('screens').search_dialogue_visible() end)
    local in_explore_ui = U.safe(function() return require('ui').is_exploring(list or {}) end, false) == true
    if (ok_sd0 and sd_open) or in_explore_ui then
        -- 3D 探索与灵魂 BUFF 选择屏期间严禁误判对局阶段（防止残留规则/确认框在探索里误报 phase=rule 撞车）
        phase = ''
    elseif effect_ui then
        phase = 'effect_glass'
    elseif trick_ui or prep_ui then
        phase = ''
    elseif guide then
        phase = 'glass'
    elseif rule then
        phase = 'rule'
    elseif bottle then
        phase = 'bottle'
    elseif choice then
        phase = 'story'
    elseif #glasses > 0 then
        phase = 'pour'
    else
        phase = ''
    end
    -- limbo 观测：有杯子、有台词，但没有任何能操作的东西，且台词长时间不变。
    -- 09:13 / 11:02 卡死现场就是「三杯在桌、台词『不错！』、没有能力/引导」，回车无效。
    do
        local dlg_txt = nil
        if #glasses > 0 and (phase == 'pour' or phase == 'story')
            and not guide and not rule and not bottle and not choice then
            local d = require('dialogue').read()
            if d ~= nil and d.visible == true then dlg_txt = U.trim(d.text or '') end
        end
        local suspicious = dlg_txt ~= nil and dlg_txt ~= '' and not trick_ui and not prep_ui
        if suspicious then
            local sig = tostring(phase) .. '|' .. dlg_txt
            if limbo_sig ~= sig then
                limbo_sig, limbo_since, limbo_said = sig, U.clock_ms(), false
            elseif not limbo_said and U.clock_ms() - limbo_since > 20000 then
                limbo_said = true
                U.log('state: limbo text=%s phase=%s stage=%s diag=%s',
                    dlg_txt, tostring(phase), tostring(stage_now()), M.diag_glass())
                S.speak(L.t('limbo_hint'))
            end
        else
            limbo_sig, limbo_since, limbo_said = nil, 0, false
        end
    end
    if phase ~= 'story' then U.choice_visible = false end
    -- 喝完离开选杯：等动画结算完，补一句「本回合两边醉度」，再放行下一阶段。
    -- 只调度一次：settle_pending 期间 last_phase 仍是 'glass'，不加这个判断每个 tick 都会再排一个 settle_try
    -- （13:37:22 与 13:37:24 实测「本回合结束」念了两遍）。
    if last_phase == 'glass' and phase ~= 'glass' and not settle_pending then
        glass_snapshot = nil
        glass_wait_count = 0
        -- 喝完这一杯就进入结算/下一回合：选杯标记必须清掉，否则下一轮 Z/X/C
        -- 会被「这一杯已经选好了」拦下（向导控件整轮不消失时 tick 里的重置不生效）。
        glass_picked = false; glass_picked_idx = nil
        settle_pending = true
        await_round = true
        await_round_since = U.clock_ms()
        await_round_defer = nil
        settle_until = U.clock_ms() + 4000
        -- 结算数字要等动画：固定 1.2 秒读到的可能是旧值（S5），报错数字比不报更糟。
        -- 做法：先记基线，再每 300ms 轮询，读到「和基线不同」或超 10 次才开口。
        local base = nil
        local okb, DB = pcall(require, 'drinker')
        if okb and DB ~= nil and DB.values ~= nil then base = DB.values() end
        local function settle_try(n)
            if S.muted and S.muted() then settle_pending = false return end
            if CFG.phase_tick == false then settle_pending = false return end
            local D, v = nil, nil
            local okd, mod = pcall(require, 'drinker')
            if okd then D = mod; v = mod.values() end
            local ready = v ~= nil and v.you ~= nil and v.fam ~= nil
            if ready and base ~= nil and base.you ~= nil and base.fam ~= nil then
                if v.you.cur == base.you.cur and v.fam.cur == base.fam.cur and n < 10 then
                    ready = false
                end
            end
            if not ready and n < 10 then
                ExecuteWithDelay(300, function() settle_try(n + 1) end)
                return
            end
            settle_pending = false
            last_phase = ''
            if v == nil then return end
            local yc, ym = D.pair(v.you)
            local fc, fm = D.pair(v.fam)
            local txt = L.t('round_settle', yc, ym, fc, fm)
            -- 补一句「离上限还差多少」：只给四个数字，盲人得跨句心算才知道危险程度。
            local left = tonumber(ym) - tonumber(yc)
            if left ~= nil and left > 0 then txt = txt .. L.t('round_left', left) end
            S.speak(txt, 'choice')
            U.log('state: %s', txt)
        end
        ExecuteWithDelay(900, function() settle_try(1) end)
    end
    if settle_pending then return end
    -- 新一轮先报「第几轮、双方醉度、手牌」，再报阶段（「选酒阶段…」）。
    local ar_ok, ar = pcall(require, 'announce')
    if ar_ok and ar.round_line then
        local rl = ar.round_line(list)
        if rl ~= nil and rl ~= '' and CFG.phase_tick ~= false then
            S.speak(rl)
            await_round = false
            await_round_defer = nil
            -- 新回合：选杯标记归零（上一杯已经喝掉了）。
            glass_picked = false; glass_picked_idx = nil
            -- 新回合的三瓶酒要重报一次：阶段名没变，但内容是新的。
            -- 但瓶板若已念过（await_round 兜底超时后先报了），就不能清，否则轮次句念完再报一遍。
            if last_phase ~= 'bottle' then last_phase = '' end
            -- 但回合句本身要先念完：桥没有队列，下一条会直接掐掉它。
            -- 按句子长度估个读播时长，别用固定 3.5 秒拍脑袋。
        round_hold_until = U.clock_ms() + 1200 + math.floor(#rl / 3) * 90
            return
        end
    end
    if U.clock_ms() < round_hold_until then
        if last_phase ~= 'bottle' then last_phase = '' end
        return
    end
    -- 规则牌阶段内容变了（按 V 换了一张、正文刚刷出来）要补念：
    -- 阶段名没变时下面的 `phase == last_phase` 会直接 return，所以单独看签名。
    if phase == 'rule' and last_phase == 'rule' then
        local sig = table.concat(rule_texts(list or ui_items() or {}), '；')
        if sig ~= '' and sig ~= last_rule_sig then
            last_rule_sig = sig
            local k_a = (CFG.keys and CFG.keys.accept) or 'B'
            local k_r = (CFG.keys and CFG.keys.reroll) or 'V'
            local txt = L.t('phase_rule_text', sig, k_a, k_r)
            if CFG.phase_tick ~= false then S.speak(txt) end
            U.log('state: phase=rule %s', txt)
        end
        return
    end
    -- 刚喝完、回合句还没出来（await_round）：桌上留下的那杯是「正在喝」的，
    -- 不是倒好了等选杯（13:23:28 实测误报「三杯酒已经倒好」）。
    if await_round and phase == 'pour' then return end
    if phase == '' or phase == last_phase then return end
    last_phase = phase
    -- 离开规则牌阶段后清掉签名：下一张规则牌（哪怕同名）应当重新播报、重新去重。
    if phase ~= 'rule' then last_rule_sig = nil end
    if CFG.phase_tick == false then return end
    local said
    if phase == 'glass' then
        cursor = 1
        local K = CFG.keys or {}
        local glasses = M.glasses()
        local parts = {}
        for i, item in ipairs(glasses) do
            local nm = name_of(item)
            if nm == '' then nm = L.t('glass_n', i) end
            parts[#parts + 1] = nm .. ' ' .. L.t('alcohol', tostring(item.alcohol))
        end
        if #parts > 0 then
            -- 列表在 when_stable 里念；这里不再先念一句「选杯阶段。」，避免把三杯挤掉。
            -- 杯子是滑进桌面的：x 坐标要等它停稳，否则念出来的左右顺序是错的。
            local last_sig, tries = nil, 0
            local function when_stable()
                tries = tries + 1
                local now = M.glasses()
                if #now == 0 then
                    if tries < 12 then ExecuteWithDelay(400, when_stable) end
                    return
                end
                local sig, list = {}, {}
                for i, item in ipairs(now) do
                    -- 问号杯不能报酒名和度数（A2）：游戏故意藏起来的信息，报出来就是透视。
                    if item.opened ~= true then
                        sig[#sig + 1] = string.format('?@%.0f', item.x or 0)
                        list[#list + 1] = L.t('glass_unknown', i)
                    else
                        local nm = name_of(item)
                        if nm == '' then nm = L.t('glass_n', i) end
                        sig[#sig + 1] = string.format('%s@%.0f', nm, item.x or 0)
                        -- 已翻开的杯子也带「第 N 杯」编号（之前只有未知杯带，像两套格式）。
                        list[#list + 1] = glass_text(item, i)
                    end
                end
                local joined = table.concat(sig, '|')
                if joined ~= last_sig and tries < 12 then
                    last_sig = joined
                    ExecuteWithDelay(500, when_stable)
                    return
                end
                glass_snapshot = now
                local kg1 = (CFG.keys and CFG.keys.glass1) or 'Z'
                local kg2 = (CFG.keys and CFG.keys.glass2) or 'X'
                local kg3 = (CFG.keys and CFG.keys.glass3) or 'C'
                local txt = L.t('phase_glass_list', kg1, kg2, kg3, table.concat(list, '；'))
                S.speak(txt)
                U.log('state: glass list %s', txt)
            end
            ExecuteWithDelay(600, when_stable)
        else
            local kg1 = (CFG.keys and CFG.keys.glass1) or 'Z'
            local kg2 = (CFG.keys and CFG.keys.glass2) or 'X'
            local kg3 = (CFG.keys and CFG.keys.glass3) or 'C'
            said = L.t('phase_glass', kg1, kg2, kg3, K.board or 'U')
            -- 12:46:14 现场：phase=glass 但桌上 0 个杯子，实际游戏在规则/酒瓶过场。
            -- 这里只记证据（证物：哪条判据把 phase 判成了 glass），不改行为。
            U.log('state: suspect glass n=0 stage=%s rule=%s bottle=%s diag=%s',
                tostring(stage_now()), tostring(has_rule_marker(list or ui_items() or {})),
                tostring(has_bottle_marker(list or ui_items() or {})), M.diag_glass())
        end
        if said ~= nil then S.speak(said) end
    elseif phase == 'rule' then
        local k_a = (CFG.keys and CFG.keys.accept) or 'B'
        local k_r = (CFG.keys and CFG.keys.reroll) or 'V'
        local rule = rule_texts(list or ui_items() or {})
        local sig = #rule > 0 and table.concat(rule, '；') or nil
        -- 同一张规则牌不重复念：settle_try 会把 last_phase 清成 ''，随后同一条规则
        -- 又会走一次「阶段变化」分支（12:34:42 与 12:34:45 实测播了两遍）。
        if sig ~= nil and sig == last_rule_sig then
            last_rule_sig = sig
            return
        end
        -- 规则正文必须自动念（S6）：改的是这一局算法，要求玩家没听到规则就按 B
        -- 等于签没读过的合同；「按 U 才能知道」还得先猜到 U 能问。
        last_rule_sig = sig
        if #rule > 0 then
            said = L.t('phase_rule_text', sig, k_a, k_r)
        else
            said = L.t('phase_rule', k_a, k_r)
        end
        S.speak(said)
    elseif phase == 'bottle' then
        -- 到酒瓶阶段说明上一杯已经喝完：选杯标记归零（新一轮的 Z/X/C 才能用）。
        glass_picked = false; glass_picked_idx = nil
        -- 刚喝完：先等「第 N 轮」那句话。round_line 可能比酒瓶板晚：13:23:36 先报了瓶、
        -- 13:23:43 又报一遍；接过规则屏时轮次句可能晚 60 秒以上，13:30:56 先报旧瓶、
        -- 13:31:03 又报新瓶。只从「第一次看到等轮次的瓶板」起算兜底 20 秒。
        if await_round then
            if await_round_defer == nil then await_round_defer = U.clock_ms() end
            if U.clock_ms() < await_round_defer + 20000 then
                last_phase = ''
                return
            end
        end
        await_round_defer = nil
        local list = M.bottles() or {}
        if #list > 0 then
            local parts = {}
            for i, item in ipairs(list) do
                local nm = name_of(item)
                if nm == '' then nm = L.t('bottle_n', i) end
                parts[#parts + 1] = nm .. ' ' .. L.t('alcohol', tostring(item.alcohol))
            end
            said = L.t('phase_bottle_list', table.concat(parts, '；'))
        else
            said = L.t('phase_bottle', (CFG.keys and CFG.keys.board) or 'U')
        end
        S.speak(said)
    elseif phase == 'pour' then
        -- 三杯倒在桌上、但选杯能力还没出现：这是倒酒动画和过场的窗口。
        -- 只说「等游戏开门」，不说喝法——说了玩家按 Z/X/C 只会被拒。
        said = L.t('pour_wait', (CFG.keys and CFG.keys.board) or 'U')
        S.speak(said)
    elseif phase == 'effect_glass' then
        -- 技能卡选杯（查验/祈祷/砸杯/双杯…）：先说明这是选「技能目标」而不是喝哪杯，
        -- 再报当前高亮；三杯未翻开时 glass_text 只说「未知酒」，不泄密度数。
        local gs = M.glasses() or {}
        local fi, fitem = nil, nil
        if #gs > 0 then fi, fitem = M.focused_glass(gs) end
        local txt = L.t('effect_glass_hint')
        if fi ~= nil then
            txt = txt .. L.t('glass_focus', glass_text(fitem, fi))
            last_glass_focus = tostring(fi) .. ':' .. tostring(fitem.id)
        end
        said = txt
        S.speak(said)
    else
        -- 灵魂 BUFF 选择屏（WB_CommonDialogue_ForSearch_C）弹出时，screens.tick 已完整播报
        -- 「灵魂名 + BUFF 正文 + 不喝/喝下与金币花费」，这里不重复念裸选项把正文掐断。
        local ok_sd, sd_vis = pcall(function() return require('screens').search_dialogue_visible() end)
        if ok_sd and sd_vis then
            U.choice_visible = false
            return
        end
        local ci = choice_info(list)
        local labels = ci and ci.labels or {}
        -- 给 focus 留个记号：这一段由这里播报，控件那边别再念一遍。
        U.choice_visible = (#labels > 0)
        if #labels > 0 then
            local cur = U.choice_current
            local cur_i = 1
            if cur ~= nil and cur ~= '' then
                for i, l in ipairs(labels) do if l == cur then cur_i = i end end
            end
            local others = {}
            for i, l in ipairs(labels) do
                if i ~= cur_i then others[#others + 1] = string.format('%d. %s', i, l) end
            end
            said = L.t('choice_list', #labels, cur_i,
                string.format('%d. %s', cur_i, labels[cur_i]),
                table.concat(others, '；'))
        else
            said = L.t('phase_story', (CFG.keys and CFG.keys.board) or 'U')
        end
        S.speak(said)
    end
    U.log('state: phase=%s %s', phase, tostring(said))
    if phase == 'story' then
        local okf, F = pcall(require, 'focus')
        if okf and F.note_choice then F.note_choice(U.choice_current) end
    end
end

-- 主动播报用：当前选项（没有选项时返回 nil）。
function M.choice_now(items)
    local info = choice_info(items or ui_items())
    if info == nil then return nil, nil end
    return info.kind, info.labels or {}
end

function M.reset_cursor()
    cursor = 1
end

return M

