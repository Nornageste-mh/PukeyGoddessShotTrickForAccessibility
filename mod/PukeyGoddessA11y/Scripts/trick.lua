-- 技能卡（酩酊トリック）选择：游戏在 GA_MainGameState_SelectTrickCard 里把手牌摊开，
-- 等玩家点一张卡（或点「返回」不用卡）。卡面是纯图片，文字只在数据资产里。
-- 本模块提供：读手牌、选第 N 张、确认使用、跳过（不选卡）。
-- 实机依据：WB_MainGame_SkillCard_C 的 OnPressed -> Pressed() -> OnSelected 广播；
-- 跳过按钮 WB_Common_TrickCancelButton_C（父类 BCS_SkipButton）的 OnSkipRequested 广播。
local M = {}

local L = require('lang')
local U = require('util')
local S = require('speech')

local selected_idx = nil

local function live(o)
    if o == nil then return false end
    if U.safe(function() return o:IsValid() end) == false then return false end
    return U.path_of(o) ~= ''
end

local function instances(cls)
    local out = {}
    for _, o in ipairs(FindAllOf(cls) or {}) do
        if live(o) then out[#out + 1] = o end
    end
    return out
end

-- 当前是否停在「选择技能卡」。
-- 只认能力实例不够：每回合开始前游戏就把 GA_MainGameState_SelectTrickCard 挂上了，
-- 对决准备/酒瓶/选杯阶段它都活着（实测 prep 阶段 abilities=1）。
-- 真正的判据：返回按钮可见（trick 阶段 cancel_vis=1、prep 阶段 0），
-- 且不是对决准备界面（prep 里也会显示手牌卡面）。
function M.active()
    if require('prep').visible() then return false end
    for _, w in ipairs(instances('WB_Common_TrickCancelButton_C')) do
        if U.safe(function() return w:IsVisible() end) == true then return true end
    end
    return false
end

local function ftext(v)
    if v == nil then return nil end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and s ~= nil and s ~= '' then return s end
    return nil
end

local function asset_info(a)
    if a == nil then return nil end
    local id = U.safe(function() return a.SkillItemID end)
    local name = ftext(U.safe(function() return a.ItemName end))
    local need = U.safe(function() return a.RequiredAlcohol end)
    local special = U.safe(function() return a.bIsSpecial end)
    local sealed = U.safe(function() return a.bIsSilence end)
    if name ~= nil and (name:find('MISSING STRING TABLE', 1, true) or name:find('^%s*$')) then
        name = nil
    end
    if name == nil and id ~= nil then
        local DATA = require('trickdata')
        local entry = DATA.items and DATA.items[id]
        if entry ~= nil then
            local col = L.data_index and L.data_index() or 3
            local names = entry.name
            if names ~= nil then name = names[col] or names[3] or names[2] end
        end
    end
    return {
        obj = a, id = id, name = name,
        need = type(need) == 'number' and need or nil,
        special = special == true, sealed = sealed == true,
    }
end

-- 手牌：优先可见的卡面控件（trick 阶段真正的界面顺序）。
-- 实测 trick 阶段 GetCurrentSkillItems() 会返回空表，卡面控件里才有 SkillData；
-- 而卡面按「Card_N」编号铺开，N 越大越靠右。
local function widget_cards()
    local out = {}
    local seen = {}
    for _, w in ipairs(instances('WB_MainGame_SkillCard_C')) do
        if U.safe(function() return w:IsVisible() end) == true then
            local sd = U.safe(function() return w.SkillData end)
            if sd ~= nil then
                local key = U.path_of(sd)
                if key == '' then key = 'id' .. tostring(U.safe(function() return sd.SkillItemID end)) end
                if key ~= '' and not seen[key] then
                    seen[key] = true
                    local info = asset_info(sd)
                    info.widget = w
                    local wn = U.path_of(w)
                    local num = tonumber(wn:match('Card_(%d+)$') or '')
                    info.order = num or 999
                    out[#out + 1] = info
                end
            end
        end
    end
    table.sort(out, function(a, b) return (a.order or 999) < (b.order or 999) end)
    return out
end

function M.cards()
    local list = widget_cards()
    if #list > 0 then return list end
    local items = {}
    local pps = U.safe(function() return FindFirstOf('BCS_PlayerProgressSubsystem') end)
    if pps ~= nil then
        local arr = U.safe(function() return pps:GetCurrentSkillItems() end)
        if type(arr) == 'table' then
            for i = 1, 12 do
                local it = U.safe(function() return arr[i] end)
                if it == nil then break end
                items[#items + 1] = asset_info(it)
            end
        end
    end
    return items
end

function M.count()
    return #M.cards()
end

local function desc(card, idx)
    local parts = { tostring(idx) .. '，' .. (card.name or L.t('card_unknown')) }
    if card.need ~= nil then parts[#parts + 1] = L.t('need_alcohol', card.need) end
    if card.special then parts[#parts + 1] = L.t('special_drink') end
    if card.sealed then parts[#parts + 1] = L.t('hand_locked') end
    return table.concat(parts, '，')
end

function M.read()
    local cards = M.cards()
    local k1 = (require('config').keys or {}).glass1 or 'Z'
    local k2 = (require('config').keys or {}).glass2 or 'X'
    local k3 = (require('config').keys or {}).glass3 or 'C'
    local kb = (require('config').keys or {}).accept or 'B'
    local kskip = (require('config').keys or {}).modal_cancel or 'BACKSPACE'
    local text = L.t('trick_title', #cards)
    if #cards == 0 then
        text = text .. L.t('trick_no_cards', kskip)
    else
        local parts = {}
        for i, c in ipairs(cards) do
            if i <= 7 then parts[#parts + 1] = desc(c, i) end
        end
        text = text .. table.concat(parts, L.t('list_sep')) .. L.t('sentence_end')
        if selected_idx ~= nil and cards[selected_idx] ~= nil then
            text = text .. L.t('trick_selected', desc(cards[selected_idx], selected_idx))
        end
        text = text .. L.t('trick_stage_hint', k1, k2, k3, kb, kskip)
    end
    return text
end

function M.status()
    if not M.active() then return nil end
    return M.read()
end

function M.reset()
    selected_idx = nil
end

-- 选第 n 张（只在本模块里记住，不改游戏状态；避免误按直接出牌）。
function M.select(n)
    if not M.active() then
        return false, L.t('trick_not_now')
    end
    local cards = M.cards()
    if n > #cards then
        return false, L.t('trick_out_of_range', n, #cards)
    end
    selected_idx = n
    return true, L.t('trick_selected', desc(cards[n], n)) .. L.t('trick_confirm_hint', (require('config').keys or {}).accept or 'B')
end

-- 找到第 n 张卡对应的可见控件（卡面控件随列表一起缓存）。
local function widget_for(card)
    if card.widget ~= nil then return card.widget end
    local target = U.path_of(card.obj)
    local fallback = nil
    for _, w in ipairs(instances('WB_MainGame_SkillCard_C')) do
        local okv, vis = pcall(function() return w:IsVisible() end)
        if okv and vis then
            local sd = U.safe(function() return w.SkillData end)
            local sid = U.safe(function() return w.SkillData and w.SkillData.SkillItemID end)
            if sd ~= nil and target ~= '' and U.path_of(sd) == target then
                return w
            end
            if sid ~= nil and card.id ~= nil and sid == card.id then
                fallback = fallback or w
            end
        end
    end
    return fallback
end

-- 使用选中的卡（走游戏自己的 Pressed -> OnSelected 路径）。
function M.use(n)
    n = n or selected_idx
    if not M.active() then
        return false, L.t('trick_not_now')
    end
    local cards = M.cards()
    if n == nil then
        if #cards == 0 then
            return false, L.t('trick_need_select')
        end
        n = 1
    end
    local card = cards[n]
    if card == nil then
        return false, L.t('trick_out_of_range', n, #cards)
    end
    local w = widget_for(card)
    if w == nil then
        return false, L.t('trick_widget_missing', card.name or L.t('card_unknown'))
    end
    local ok, err = pcall(function() w:Pressed() end)
    if not ok then
        return false, L.t('trick_use_fail', tostring(err))
    end
    U.log('trick: use card %d %s', n, tostring(card.name))
    selected_idx = nil
    return true, L.t('trick_use_ok', card.name or L.t('card_unknown'))
end

-- 跳过这次选卡（不消耗手牌）。优先级：
-- 1) 跳过按钮的 OnSkipRequested 广播；2) 按钮控件的 OnClicked 原生绑定；3) 失败。
function M.skip()
    if not M.active() then
        return false, L.t('trick_not_now')
    end
    local btn = nil
    for _, w in ipairs(instances('WB_Common_TrickCancelButton_C')) do
        local okv, vis = pcall(function() return w:IsVisible() end)
        if okv and vis then btn = w end
    end
    if btn == nil then
        -- 有些规则不显示返回按钮：试直接结束这个能力（等同不选卡）。
        local done = false
        for _, a in ipairs(instances('GA_MainGameState_SelectTrickCard_C')) do
            local p = U.path_of(a)
            if p:find('PersistentLevel', 1, true) then
                local ok = U.safe(function() a:K2_EndAbility(); return true end, false) == true
                if ok then done = true end
            end
        end
        if done then
            U.log('trick: skip via K2_EndAbility')
            selected_idx = nil
            return true, L.t('trick_skip_ok')
        end
        return false, L.t('trick_skip_fail')
    end
    local ok = U.safe(function() btn.OnSkipRequested:Broadcast(); return true end, false) == true
    if not ok then
        -- 回退：按钮控件自己的点击绑定（和鼠标点击同一条路）。
        local child = U.safe(function() return btn.SkipButton end)
        if child ~= nil then
            local bd = U.safe(function() return child.OnClicked end)
            local binds = bd ~= nil and U.safe(function() return bd:GetBindings() end) or nil
            local bound = binds ~= nil and binds[1] or nil
            if bound ~= nil then
                local fn = bound.FunctionName and bound.FunctionName:ToString()
                local target = bound.Object
                if fn ~= nil and target ~= nil then
                    ok = U.safe(function() target[fn](target); return true end, false) == true
                end
            end
        end
    end
    if ok then
        U.log('trick: skip via OnSkipRequested/click')
        selected_idx = nil
        return true, L.t('trick_skip_ok')
    end
    return false, L.t('trick_skip_fail')
end

return M
