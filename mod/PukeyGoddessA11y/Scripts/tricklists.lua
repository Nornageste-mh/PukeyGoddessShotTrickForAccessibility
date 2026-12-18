-- 酒诡（技能卡）图鉴朗读。
-- 数据源：卡片的 SkillItem 数据资产（BCS_SkillItemDataAsset）+ 生成的 trickdata.lua。
-- 游戏自带的 RankPanel 是占位/日文默认文本，不可信；这里一律读数据资产。

local U = require('util')
local CFG = require('config')
local L = require('lang')
local DATA = require('trickdata')

local M = { }

local LANGS = DATA.langs or { 'ja', 'en', 'zh-hans', 'zh-hant' }
local LANG_ALIAS = {
    ['ja'] = 'ja', ['ja-jp'] = 'ja',
    ['en'] = 'en', ['en-us'] = 'en', ['en-gb'] = 'en',
    ['zh'] = 'zh-hans', ['zh-cn'] = 'zh-hans', ['zh-hans'] = 'zh-hans',
    ['zh-hant'] = 'zh-hant', ['zh-tw'] = 'zh-hant', ['zh-hk'] = 'zh-hant',
}
local ORDINAL = {
    ['zh-hans'] = '%d', ['zh-hant'] = '%d', ['en'] = '%d', ['ja'] = '%d',
}

local function trim(s)
    return U.trim(tostring(s or ''))
end

-- 游戏语言 → 数据表语言下标
function M.lang_index()
    local idx = M._lang_index
    if idx ~= nil then return idx end
    local code = 'zh-hans'
    local lib = U.safe(function()
        return StaticFindObject('/Script/Engine.Default__KismetInternationalizationLibrary')
    end)
    if lib ~= nil then
        local v = U.safe(function() return lib:GetCurrentLanguage() end)
        if type(v) == 'string' and v ~= '' then code = v:lower() end
    end
    local name = LANG_ALIAS[code] or 'zh-hans'
    for i, l in ipairs(LANGS) do
        if l == name then
            M._lang_index = i
            return i
        end
    end
    M._lang_index = #LANGS
    return M._lang_index
end

function M.language() return LANGS[M.lang_index()] or 'zh-hans' end

local function pick(list)
    if list == nil then return nil end
    return list[M.lang_index()] or list[1]
end

-- 多行折成一句，清掉重复标点
local function flatten(s)
    return U.lines(s)
end

local function visible(obj)
    if obj == nil then return false end
    if not U.safe(function() return obj:IsValid() end) then return false end
    if U.safe(function() return obj:IsVisible() end) then return true end
    if U.safe(function() return obj:IsInViewport() end) then return true end
    return false
end

function M.find()
    local all = FindAllOf('BCS_TrickListWidget')
    if all == nil then return nil end
    for _, w in ipairs(all) do
        if U.path_of(w):find('/Engine/Transient', 1, true) and visible(w) then return w end
    end
    return nil
end

function M.visible() return M.find() ~= nil end

function M.cards(w)
    w = w or M.find()
    if w == nil then return nil end
    local arr = U.safe(function() return w.Cards end)
    if arr == nil then return nil end
    return arr
end

-- 当前焦点卡片序号（1 基），找不到返回 nil
function M.index(w, cards)
    w = w or M.find()
    if w == nil then return nil end
    cards = cards or M.cards(w)
    if cards == nil then return nil end
    local comp = U.safe(function() return w.CurrentComponent end)
    if comp ~= nil then
        local cp = U.path_of(comp)
        for i = 1, cards:GetArrayNum() do
            local c = cards[i]
            if c ~= nil and U.path_of(c) == cp then return i end
        end
    end
    local hov = U.safe(function() return w.HoveredComponent end)
    if hov ~= nil then
        local hp = U.path_of(hov)
        for i = 1, cards:GetArrayNum() do
            local c = cards[i]
            if c ~= nil and U.path_of(c) == hp then return i end
        end
    end
    return nil
end

function M.item(card)
    if card == nil then return nil end
    return U.safe(function() return card.SkillItem end)
end

function M.id_of(si)
    if si == nil then return nil end
    local id = U.safe(function() return si.SkillItemID end)
    if type(id) == 'number' then return id end
    return nil
end

-- 名字：优先游戏实时文本，缺失时用生成表
function M.name_of(si, id)
    local live = si ~= nil and U.call(si.ItemName, 'ToString') or nil
    if type(live) == 'string' and live ~= '' and not U.is_placeholder(live) then
        return flatten(live), true
    end
    local e = id ~= nil and DATA.items[id] or nil
    if e ~= nil then return flatten(pick(e.name)), false end
    return nil, false
end

-- 说明：rank 从 1 开始；缺本地化时用生成表
function M.desc_of(si, id, rank)
    rank = rank or 1
    if si ~= nil then
        local sd = nil
        U.safe(function()
            local m = si.SkillDataMap
            if m ~= nil then
                m:ForEach(function(_, v) if sd == nil then sd = v:get() end end)
            end
        end)
        if sd ~= nil then
            local rm = U.safe(function() return sd.RankDataMap end)
            local txt = nil
            if rm ~= nil then
                -- 键是 int 的 userdata，必须 ForEach 比对，不能直接 Find(number)
                U.safe(function()
                    rm:ForEach(function(k, v)
                        local kv = U.safe(function() return k:get() end)
                        if kv == rank - 1 and txt == nil then
                            local rd = U.safe(function() return v:get() end)
                            if rd ~= nil then
                                txt = U.call(rd.SkillDescriptionMain, 'ToString')
                            end
                        end
                    end)
                end)
            end
            if type(txt) == 'string' and txt ~= '' and not U.is_placeholder(txt) then
                return flatten(txt), true
            end
        end
    end
    local e = id ~= nil and DATA.items[id] or nil
    local d = e ~= nil and e.desc[rank] or nil
    if d ~= nil then return flatten(pick(d)), false end
    return nil, false
end

local function need_of(si, id)
    local v = si ~= nil and U.safe(function() return si.RequiredAlcohol end) or nil
    if type(v) == 'number' then return v end
    local e = id ~= nil and DATA.items[id] or nil
    return e ~= nil and e.need or nil
end

-- 已解锁酒诡 id 集合（BCS_PlayerProgressSubsystem.UnlockedSkillItems）。
-- 图鉴会把未解锁的卡也放进 Cards 里，只看 Cards 会把没解锁的卡名和效果念出来。
-- 返回 nil 表示查不到进度子系统（例如标题画面），此时不做过滤，保持旧行为。
local unlocked_cache, unlocked_at = nil, 0

function M.unlocked()
    local now = os.time()
    if unlocked_cache ~= nil and now - unlocked_at < 5 then return unlocked_cache end
    local sub = U.safe(function() return FindFirstOf('BCS_PlayerProgressSubsystem') end)
    if sub ~= nil and U.safe(function() return sub:IsValid() end) then
        local arr = U.safe(function() return sub.UnlockedSkillItems end)
        if arr ~= nil then
            local set = { }
            local n = U.safe(function() return arr:GetArrayNum() end) or 0
            for i = 1, n do
                local it = U.safe(function() return arr[i] end)
                local id = it ~= nil and U.safe(function() return it.SkillItemID end) or nil
                if type(id) == 'number' then set[id] = true end
            end
            unlocked_cache = set
            unlocked_at = now
        end
    end
    return unlocked_cache
end

function M.describe(si, id, display_no)
    local unlocked = M.unlocked()
    if id ~= nil and unlocked ~= nil and unlocked[id] ~= true then
        if display_no ~= nil then return L.t('card_locked', display_no) end
        return L.t('card_unknown')
    end
    local name, live_name = M.name_of(si, id)
    if name == nil then
        return L.t('card_unreadable', display_no or 0)
    end
    local parts = { }
    if display_no ~= nil then parts[#parts + 1] = L.t('card_n', display_no) end
    parts[#parts + 1] = name
    local need = need_of(si, id)
    if need ~= nil and need > 0 then
        parts[#parts + 1] = L.t('need_alcohol', need)
    end
    local desc = M.desc_of(si, id, 1)
    if desc ~= nil then
        parts[#parts + 1] = L.t('rank1', desc)
    end
    local e = id ~= nil and DATA.items[id] or nil
    if e ~= nil and e.ranks ~= nil and #e.ranks >= 2 then
        parts[#parts + 1] = L.t('rank2_need', tostring(e.ranks[2]))
    end
    if not live_name then
        parts[#parts + 1] = L.t('fallback_note')
    end
    local line = table.concat(parts, '；')
    line = line:gsub('。；', '。')
    return line
end

function M.read(w)
    w = w or M.find()
    if w == nil then return nil end
    local cards = M.cards(w)
    local n = cards ~= nil and cards:GetArrayNum() or 0
    if n == 0 then return L.t('no_cards') end
    local i = M.index(w, cards) or 1
    local card = cards[i]
    local si = M.item(card)
    local text = M.describe(si, M.id_of(si), i)
    return L.t('tricklist_n', n) .. L.t('sentence_end') .. text .. L.t('sentence_end') .. L.t('trick_hint')
end

-- 全部卡片（按 F2 第二下用）
function M.read_all(w)
    w = w or M.find()
    if w == nil then return nil end
    local cards = M.cards(w)
    local n = cards ~= nil and cards:GetArrayNum() or 0
    local parts = { L.t('tricklist_n', n) }
    local unlocked = M.unlocked()
    for i = 1, n do
        local si = M.item(cards[i])
        local id = M.id_of(si)
        if id ~= nil and unlocked ~= nil and unlocked[id] ~= true then
            parts[#parts + 1] = string.format('%d，%s', i, L.t('card_unknown'))
        else
            local name = M.name_of(si, id)
            parts[#parts + 1] = string.format('%d，%s', i, name or L.t('unknown'))
        end
    end
    return table.concat(parts, '；')
end

M._last_index = 0
M._last_widget = nil
M._last_btn = nil

local function button_focus_label(w)
    local comp = U.safe(function() return w.CurrentComponent end)
    if comp == nil then return nil end
    local cp = U.path_of(comp) or ''
    if cp == '' then return nil end
    if cp:find('OkButton', 1, true) then return L.t('dialog_ok') end
    if cp:find('BackButton', 1, true) then return L.t('button_back') end
    local nav = U.safe(function() return comp.NavText end)
    if nav ~= nil then
        local s = U.trim(U.text_of(nav) or '')
        if s ~= '' and not U.is_placeholder(s) then return s end
    end
    return nil
end

function M.tick()
    if CFG.trick_tick == false then return end
    local w = M.find()
    if w == nil then
        M._last_index = 0
        M._last_widget = nil
        M._last_btn = nil
        return
    end
    local wp = U.path_of(w) or ''
    local fresh_open = (wp ~= M._last_widget)
    if fresh_open then
        M._last_widget = wp
        M._last_index = 0
        M._last_btn = nil
        -- 新开解锁/图鉴画面时清掉已解锁缓存，防止刚喝下灵魂解锁的新卡被旧缓存判成未解锁。
        unlocked_cache = nil
    end
    local cls = U.class_name(w) or ''
    local is_unlock_screen = cls:find('WB_SoulTrickResult', 1, true) ~= nil
    local cards = M.cards(w)
    local i = M.index(w, cards)
    if i ~= nil and i ~= M._last_index then
        M._last_index = i
        M._last_btn = nil
        local si = M.item(cards[i])
        local text = M.describe(si, M.id_of(si), i)
        if fresh_open and is_unlock_screen then
            text = L.t('soul_trick_unlock', text)
        end
        U.log('trick: %s', text)
        require('speech').speak(text, 'story')
        return
    end
    if i == nil then
        local blab = button_focus_label(w)
        if blab ~= nil and blab ~= M._last_btn then
            M._last_btn = blab
            M._last_index = 0
            local line = L.t('current_item', blab)
            U.log('trick: btn %s', line)
            require('speech').speak(line, 'ui')
        end
    end
end

function M.status()
    local w = M.find()
    if w == nil then return nil end
    return M.read(w)
end

return M
