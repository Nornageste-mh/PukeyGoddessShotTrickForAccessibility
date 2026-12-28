-- 手牌（技能卡）朗读：卡面是纯图片，文字只在数据资产里。
-- 数据源优先级：
--   1. 手牌控件 BCS_HandCardsWidget.Cards（数组顺序就是界面顺序，最可靠）
--   2. 场景里的 BP_SkillCard_C Actor（按世界坐标 X 排序）
-- 每张卡的名字来自 BCS_SkillItemDataAsset.ItemName；如果游戏语言缺本地化
-- （中文表里第 3 张起是 MISSING STRING TABLE ENTRY），退回 trickdata 的离线文本。
local M = {}

local U = require('util')
local L = require('lang')
local CFG = require('config')

local DATA = require('trickdata')

local function live(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    if not ok or v ~= true then return false end
    local path = U.path_of(o)
    if path == '' or path:sub(1, 6) == '/Game/' then return false end
    return true
end

-- 数据资产不一定是 /Engine/Transient（可能直接是 /Game/ 里加载好的资产），
-- 所以这里只排除空路径和 CDO（Default__ 开头）。
local function valid_obj(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    if not ok or v ~= true then return false end
    local path = U.path_of(o)
    if path == '' or path:find('Default__', 1, true) then return false end
    return true
end

local function prop(o, name)
    local ok, v = pcall(function() return o[name] end)
    if not ok then return nil end
    if v == nil then return nil end
    local ok2, valid = pcall(function() return v:IsValid() end)
    if ok2 and valid == false then return nil end
    return v
end

local function num(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok and type(v) == 'number' then return v end
    return nil
end

local function flag(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok and type(v) == 'boolean' then return v end
    return nil
end

local function ftext(v)
    if v == nil then return nil end
    local ok, s = pcall(function() return v:ToString() end)
    if not ok or type(s) ~= 'string' then return nil end
    s = U.trim(s)
    if s == '' or U.is_placeholder(s) or s:find('MISSING STRING TABLE', 1, true) then return nil end
    return s
end

local function lang_index()
    local ok, idx = pcall(function() return L.data_index() end)
    if ok and type(idx) == 'number' then return idx end
    return 3
end

-- 离线兜底：按真实等级（1 基）取整段多行说明并按「；」连接。
local function offline(id, rank)
    if type(id) ~= 'number' then return nil, nil, nil end
    local e = DATA.items and DATA.items[id]
    if e == nil then return nil, nil, nil end
    local i = lang_index()
    local r = (type(rank) == 'number' and rank >= 1) and rank or 1
    local name = e.name and e.name[i]
    local need = e.need
    local eff = nil
    local d_row = e.desc and (e.desc[r] or e.desc[1])
    local d = d_row and d_row[i]
    if type(d) == 'string' then
        local one = d:gsub('\r', ''):gsub('\n+', '；')
        one = U.trim(one):gsub('；+', '；'):gsub('^；', ''):gsub('；$', '')
        if one ~= '' then eff = one end
    end
    return name, need, eff
end

-- 当前卡牌等级（1 基）：从 BCS_PlayerProgressSubsystem.SkillItemRanks[id] 读 0 基等级。
local rank_cache, rank_cache_at = nil, 0
local function rank_of(id)
    if type(id) ~= 'number' then return 1 end
    local now = U.clock_ms()
    if rank_cache ~= nil and (now - rank_cache_at) < 2000 then
        return rank_cache[id] or 1
    end
    local sub = U.safe(function() return FindFirstOf('BCS_PlayerProgressSubsystem') end, nil)
    if not valid_obj(sub) then return 1 end
    local map = prop(sub, 'SkillItemRanks')
    if map == nil then return 1 end
    local fresh = {}
    U.safe(function()
        map:ForEach(function(k, v)
            local kv = U.safe(function() return k:get() end, nil)
            local vv = U.safe(function() return v:get() end, nil)
            if type(kv) == 'number' and type(vv) == 'number' then
                fresh[kv] = vv + 1
            end
        end)
    end)
    rank_cache, rank_cache_at = fresh, now
    return fresh[id] or 1
end

-- 实时效果：卡的数据资产（BCS_SkillItemDataAsset）里 SkillDataMap → RankDataMap[rank-1]
-- 的 SkillDescriptionMain 才是游戏真正显示的效果文本（图鉴与详情页已验证这条路径）。
local function live_effect(a, id, rank)
    if a == nil then return nil end
    local ok, T = pcall(require, 'tricklists')
    if not ok or T == nil or T.desc_of == nil then return nil end
    local text = nil
    local ok2, v = pcall(T.desc_of, a, id, rank or 1)
    if ok2 and type(v) == 'string' and v ~= '' then text = v end
    return text
end

-- 按当前等级读取 RankRequiredAlcohol[rank]（1 基数组），读不到再退回 RequiredAlcohol。
local function need_for_rank(a, rank)
    if a == nil then return nil end
    if type(rank) == 'number' and rank >= 1 then
        local arr = prop(a, 'RankRequiredAlcohol')
        if arr ~= nil then
            local v = U.safe(function() return arr[rank] end, nil)
            if type(v) == 'number' and v > 0 then return v end
        end
    end
    return num(a, 'RequiredAlcohol')
end

-- 卡上的数据资产（属性名在不同类里是 SkillData / 'Skill Data'，都试一遍）
local function asset_of(card)
    for _, name in ipairs({ 'SkillData', 'Skill Data', 'SkillItem', 'SkillItemData' }) do
        local a = prop(card, name)
        if valid_obj(a) then return a end
    end
    -- 传进来的本身就是数据资产（子系统的数组元素常见这种）
    if valid_obj(card) then return card end
    return nil
end

-- 数据资产 → { id, name, need, special, rank }
local function info_of(card)
    local a = asset_of(card)
    local id, name, need, special = nil, nil, nil, nil
    if a ~= nil then
        id = num(a, 'SkillItemID')
        name = ftext(prop(a, 'ItemName'))
        special = flag(a, 'bIsSpecial')
    end
    local rank = rank_of(id)
    if a ~= nil then
        need = need_for_rank(a, rank)
    end
    local off_name, off_need, off_eff = offline(id, rank)
    if name == nil then name = off_name end
    if need == nil then need = off_need end
    local eff = live_effect(a, id, rank) or off_eff
    return { id = id, name = name, need = need, special = special == true, rank = rank, effect = eff, asset = a }
end

local function drunk_now()
    local ok, D = pcall(require, 'drinker')
    if not ok or D == nil then return nil end
    local ok2, you = pcall(D.values)
    if not ok2 or you == nil then return nil end
    return you.cur
end

local function describe(card, idx, brief)
    local e = info_of(card)
    local name = e.name or L.t('hand_unknown_card')
    if e.rank ~= nil and e.rank > 1 and not name:find('Lv', 1, true) then
        name = string.format('%s Lv.%d', name, e.rank)
    end
    local parts = { string.format('%d，%s', idx, name) }
    if e.need ~= nil and e.need > 0 then
        parts[#parts + 1] = L.t('need_alcohol', e.need)
        local cur = drunk_now()
        if cur ~= nil and e.need > cur then
            parts[#parts + 1] = L.t('hand_need_now', e.need - cur)
        end
    end
    if e.special then parts[#parts + 1] = L.t('special_drink') end
    local can = flag(card, 'CanSelect')
    if can == false then parts[#parts + 1] = L.t('hand_locked') end
    if not brief and e.effect ~= nil and e.effect ~= '' then
        parts[#parts + 1] = L.t('hand_effect_base', e.effect)
    end
    return table.concat(parts, '，'), e
end

-- 手牌控件里的卡（顺序即界面顺序）
local function widget_cards()
    for _, w in ipairs(FindAllOf('BCS_HandCardsWidget') or {}) do
        if live(w) then
            local ok, arr = pcall(function() return w.Cards end)
            if ok and arr ~= nil then
                local out = {}
                local n = 0
                pcall(function() n = #arr end)
                for i = 1, n do
                    local c = nil
                    pcall(function() c = arr[i] end)
                    if live(c) then out[#out + 1] = c end
                end
                if #out > 0 then return out end
            end
        end
    end
    return nil
end

-- 场景里的卡 Actor，按 X 坐标排序（手牌从左到右）
local function actor_cards()
    local list = {}
    for _, c in ipairs(FindAllOf('BP_SkillCard_C') or {}) do
        if live(c) then
            local x = nil
            pcall(function() x = c:K2_GetActorLocation().X end)
            list[#list + 1] = { card = c, x = x or 0 }
        end
    end
    table.sort(list, function(a, b) return a.x < b.x end)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = e.card end
    return out
end

-- 「对决准备」画面上的技能卡（WB_MainGame_SkillCard_C 是 UINavComponent，
-- 卡名只在 SkillData 资产里，卡面本身是图片）。按 Card_1、Card_2 … 排序。
local function prep_cards()
    local list, seen = {}, {}
    for _, c in ipairs(FindAllOf('WB_MainGame_SkillCard_C') or {}) do
        if live(c) then
            local a = asset_of(c)
            if a ~= nil then
                local key = U.full_name(a)
                if not seen[key] then
                    seen[key] = true
                    local path = U.path_of(c)
                    local n = tonumber(path:match('Card_(%d+)$') or '') or 9999
                    list[#list + 1] = { card = c, n = n }
                end
            end
        end
    end
    table.sort(list, function(x, y) return x.n < y.n end)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = e.card end
    return out
end

-- 存档里的技能卡（当前持有）：BCS_PlayerProgressSubsystem.CurrentSkillItems。
-- 这条不依赖任何界面，所以在 3D 探索、对局中途都能读。
local function subsystem(class_name)
    for _, o in ipairs(FindAllOf(class_name) or {}) do
        if valid_obj(o) then return o end
    end
    return nil
end

local function array_of(o, name)
    if o == nil then return nil end
    local ok, arr = pcall(function() return o[name] end)
    if not ok or arr == nil then return nil end
    local out, n = {}, 0
    pcall(function() n = #arr end)
    for i = 1, n do
        local v = nil
        pcall(function() v = arr[i] end)
        if valid_obj(v) then out[#out + 1] = v end
    end
    return out
end

local function owned_cards()
    local pg = subsystem('BCS_PlayerProgressSubsystem')
    local list = array_of(pg, 'CurrentSkillItems')
    if list == nil or #list == 0 then return {} end
    local out = {}
    for _, item in ipairs(list) do
        -- 元素可能是 BCS_SkillItem（带 SkillItemData）或直接是数据资产
        local a = prop(item, 'SkillItemData')
        if valid_obj(a) then
            out[#out + 1] = a
        elseif valid_obj(item) then
            out[#out + 1] = item
        end
    end
    return out
end

local function cards()
    local list = widget_cards()
    if list ~= nil and #list > 0 then return list end
    list = actor_cards()
    if #list > 0 then return list end
    list = prep_cards()
    if #list > 0 then return list end
    return owned_cards()
end

function M.available()
    return #cards() > 0
end

-- 当前手牌张数（给主动播报用；没有手牌时是 0）。
function M.count()
    return #cards()
end

-- full=true 时连基础效果一起念（F2 用）；Y 默认只念卡名与需要的醉度，
-- 否则三四张卡就超过 9 秒，最后一张会被截断。
function M.read(one, full)
    if one ~= nil then
        return describe(one, 1, not full)
    end
    local list = cards()
    if #list == 0 then
        return L.t('hand_empty')
    end
    -- 用户主动按 Y / 焦点落在某张卡上时要念全，自动播报才用 brief。
    local brief = not full and one == nil and #list > 2
    local parts = {}
    for i, card in ipairs(list) do
        local text = describe(card, i, brief)
        parts[#parts + 1] = (text:gsub('[。%.]+$', ''))
    end
    return L.t('hand_n', #list) .. table.concat(parts, '；') .. L.t('sentence_end') .. L.t('hand_hint_use')
end

local function strip_end(s)
    s = U.trim(s or '')
    return (s:gsub('[。%.！!]+$', ''))
end

-- 最后一张卡的一句话（给抽牌播报用）：去掉序号、去掉重复句号。
function M.last_text()
    local list = cards()
    if #list == 0 then return nil end
    local text = describe(list[#list], #list)
    text = text:gsub('^%d+，', '')
    text = U.trim(text)
    text = text:gsub('[。%.！!]+$', '')
    return text
end

function M.read_all()
    return M.read(nil, true)
end

function M.status()
    local list = cards()
    if #list == 0 then return L.t('hand_empty') end
    return L.t('hand_n', #list) .. table.concat((function()
        local out = {}
        for i, c in ipairs(list) do out[#out + 1] = describe(c, i) end
        return out
    end)(), '；')
end

-- 出牌/选卡界面（WB_MainGame_SelectSkillCard_C）：一排卡，左右方向键选、回车或空格定。
function M.select_read()
    local list = prep_cards()
    if #list == 0 then return nil end
    local parts = {}
    for i, c in ipairs(list) do parts[#parts + 1] = describe(c, i) end
    return L.t('hand_select', #list) .. table.concat(parts, '；') .. L.t('sentence_end') .. L.t('hand_use_hint')
end

-- 手牌面板（对局里按「查看手牌」打开）：卡片横向排列，当前卡的效果写在面板底部。
-- 只读结构（Cards / 当前组件 / 底部 Dialogue 文本），不改任何状态。
local function panel()
    for _, w in ipairs(FindAllOf('WB_MainGame_HandCheck_C') or {}) do
        if live(w) then
            local vis = U.safe(function() return w:IsVisible() end, false)
            if vis == true then return w end
        end
    end
    return nil
end

local function panel_cards(w)
    local ok, arr = pcall(function() return w.Cards end)
    if not ok or arr == nil then return {} end
    local out, n = {}, 0
    pcall(function() n = #arr end)
    for i = 1, n do
        local c = nil
        pcall(function() c = arr[i] end)
        if live(c) then out[#out + 1] = c end
    end
    return out
end

-- 面板底部的说明文字：Dialogue 控件（WB_CommonDialogue_C）里的 TextBlock。
local function panel_effect(w)
    local F = require('focus')
    local dlg = prop(w, 'Dialogue')
    local text = nil
    if dlg ~= nil then text = F.text_of(dlg) end
    if text == nil or text == '' then
        text = U.safe(function() return F.text_of(w) end, nil)
    end
    return text
end

local function panel_focus_index(w, list)
    local cur = prop(w, 'CurrentComponent')
    if cur == nil then return nil end
    local cur_path = U.path_of(cur)
    if cur_path == '' then return nil end
    local n = tonumber(cur_path:match('Card_(%d+)') or '')
    for i, card in ipairs(list) do
        local p = U.path_of(card)
        if p ~= '' and (p == cur_path or cur_path:find(p, 1, true) ~= nil) then return i end
        local m = tonumber(p:match('Card_(%d+)') or '')
        if n ~= nil and m ~= nil and n == m then return i end
    end
    return nil
end

function M.panel_open()
    return panel() ~= nil
end

function M.panel_read()
    local w = panel()
    if w == nil then return nil end
    local list = panel_cards(w)
    local idx = panel_focus_index(w, list)
    local parts = {}
    if #list == 0 then
        parts[#parts + 1] = L.t('hand_empty')
    else
        parts[#parts + 1] = L.t('hand_n', #list)
        if idx ~= nil then
            parts[#parts + 1] = L.t('hand_pos', idx, #list)
            parts[#parts + 1] = describe(list[idx], idx)
            local fx = panel_effect(w)
            if fx ~= nil and fx ~= '' then parts[#parts + 1] = L.t('hand_effect', fx) end
        else
            -- 没对上任何一张卡：多半停在最右边的「跳过」按钮上，这一点必须说出来。
            parts[#parts + 1] = L.t('hand_skip_now')
            local names = {}
            for i, c in ipairs(list) do names[#names + 1] = describe(c, i) end
            parts[#parts + 1] = table.concat(names, '；')
        end
    end
    parts[#parts + 1] = L.t('hand_panel_hint')
    return table.concat(parts, '；')
end

local last_panel_sig = nil

function M.panel_tick()
    local w = panel()
    if w == nil then
        last_panel_sig = nil
        return
    end
    local list = panel_cards(w)
    local idx = panel_focus_index(w, list) or 0
    local key = tostring(#list) .. '|' .. tostring(idx)
    if key == last_panel_sig then return end
    last_panel_sig = key
    local text = M.panel_read()
    if text ~= nil then
        require('speech').speak(text)
        U.log('hand: panel %s', key)
    end
end

-- 游戏自带的「查看手牌」面板（HUD 按钮打开）是鼠标专用的展示层：键盘（W/S/A/D、方向键、
-- Tab、Enter、Esc）在里面都不会移动焦点，所以模组不去打开它；只在它已经开着时被动朗读
-- （panel_tick），盲人用 Y 键读手牌即可，信息更全。面板结构见 docs/交互形态判定.md。
return M
