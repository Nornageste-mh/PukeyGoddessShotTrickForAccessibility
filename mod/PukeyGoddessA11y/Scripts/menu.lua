-- 游戏菜单（Esc）朗读：按钮 + 右侧数值面板 + 灵魂弹窗。
-- 菜单是 UINavWidget（BCS_MenuRootWidget），数值是具名 TextBlock，直接读属性。

local U = require('util')
local CFG = require('config')
local L = require('lang')

local M = { }

local function flatten(s)
    return U.lines(tostring(s or ''))
end

local function visible(obj)
    if obj == nil then return false end
    if not U.safe(function() return obj:IsValid() end) then return false end
    if U.safe(function() return obj:IsVisible() end) then return true end
    if U.safe(function() return obj:IsInViewport() end) then return true end
    return false
end

function M.find()
    local all = FindAllOf('WB_GameMenu_C')
    if all == nil then return nil end
    for _, w in ipairs(all) do
        if U.path_of(w):find('/Engine/Transient', 1, true) and visible(w) then return w end
    end
    return nil
end

function M.visible() return M.find() ~= nil end

-- 读具名 TextBlock 的文字
local function field_text(w, name)
    local tb = U.safe(function() return w[name] end)
    if tb == nil then return nil end
    local s = U.call(tb, 'GetText')
    if s ~= nil then s = U.call(s, 'ToString') end
    if type(s) ~= 'string' then return nil end
    s = flatten(s)
    if s == '' or U.is_placeholder(s) then return nil end
    return s
end

-- 按钮：先看当前组件，再列出全部
local BUTTON_FIELDS = {
    { 'TrickListButton', 'menu_button_trick' },
    { 'SettingButton', 'menu_button_setting' },
    { 'TitleButton', 'menu_button_title' },
    { 'QuitButton', 'menu_button_quit' },
    { 'BackButton', 'button_back' },
}

local function component_label(w, comp)
    if comp == nil then return nil end
    local s = U.safe(function() return comp.ComponentText end)
    if s ~= nil then
        s = U.call(s, 'ToString')
        if type(s) == 'string' then
            s = flatten(s)
            if s ~= '' and not U.is_placeholder(s) and s ~= 'Button Text' then return s end
        end
    end
    -- 灵魂按钮没有文字，用弹窗标题代替
    local soul = field_text(w, 'SoulPopupNameText')
    if soul ~= nil then return soul end
    return nil
end

function M.stats(w)
    w = w or M.find()
    if w == nil then return {} end
    local out = {}
    -- 游戏给的进度/回合文字带语言（如“等级 2 轮 2”“TURN 1”），抽出数字后按模组语言重排。
    local function nums(text)
        local out_n = {}
        for n in tostring(text):gmatch('%d+') do out_n[#out_n + 1] = tonumber(n) end
        return out_n
    end
    local function add(label, field, fmt_key)
        local v = field_text(w, field)
        if v == nil then return end
        if fmt_key ~= nil then
            local ns = nums(v)
            if fmt_key == 'stat_progress_value' and #ns >= 2 then
                v = L.t(fmt_key, ns[1], ns[2])
            elseif fmt_key == 'stat_turn_value' and #ns >= 1 then
                v = L.t(fmt_key, ns[1])
            end
        end
        out[#out + 1] = label .. ' ' .. v
    end
    add(L.t('stat_coin'), 'CoinText')
    add(L.t('stat_progress'), 'GameLevelRoundText', 'stat_progress_value')
    add(L.t('stat_turn'), 'TurnText', 'stat_turn_value')
    add(L.t('stat_level'), 'PlayerLevelText')
    add(L.t('stat_xp'), 'XPText')
    add(L.t('stat_alcohol_max'), 'AlcoholMaxValueText')
    add(L.t('stat_alcohol_max_bonus'), 'AlcoholMaxBonusText')
    add(L.t('stat_lp'), 'LPValueText')
    add(L.t('stat_lp_bonus'), 'LPBonusText')
    add(L.t('stat_hand_initial'), 'InitialHandValueText')
    add(L.t('stat_hand_initial_bonus'), 'InitialHandBonusText')
    add(L.t('stat_hand_limit'), 'HandLimitValueText')
    add(L.t('stat_hand_limit_bonus'), 'HandLimitBonusText')
    return out
end

function M.soul_popup(w)
    w = w or M.find()
    if w == nil then return nil end
    local name = field_text(w, 'SoulPopupNameText')
    if name == nil then return nil end
    local desc = field_text(w, 'SoulPopupDescriptionText')
    if desc ~= nil then return name .. '：' .. desc end
    return name
end

function M.read(w)
    w = w or M.find()
    if w == nil then return nil end
    local parts = { L.t('menu_title') }
    local cur = U.safe(function() return w.CurrentComponent end)
    local label = component_label(w, cur)
    if label ~= nil then parts[#parts + 1] = L.t('current_item', label) end
    local stats = M.stats(w)
    if #stats > 0 then parts[#parts + 1] = table.concat(stats, '；') end
    local popup = M.soul_popup(w)
    if popup ~= nil then parts[#parts + 1] = L.t('soul', popup) end
    return table.concat(parts, '；')
end

function M.buttons(w)
    w = w or M.find()
    if w == nil then return nil end
    local list = {}
    for _, e in ipairs(BUTTON_FIELDS) do
        local comp = U.safe(function() return w[e[1]] end)
        if comp ~= nil then list[#list + 1] = component_label(w, comp) or L.t(e[2]) end
    end
    return list
end

function M.read_buttons(w)
    w = w or M.find()
    if w == nil then return nil end
    local list = M.buttons(w)
    if #list == 0 then return nil end
    return L.t('menu_buttons', table.concat(list, '，'))
end

M._last = nil
M._last_item = nil
M._last_popup = nil

function M.tick()
    if CFG.menu_tick == false then return end
    -- 弹窗盖住菜单时由 modal 播报
    if require('modal').visible() then
        M._last = nil
        M._last_item = nil
        return
    end
    -- 菜单被设置/图鉴盖住时，导航焦点已经不在菜单里，读菜单只会念旧值。
    local cls = require('focus').active_class()
    if cls == nil or not cls:find('WB_GameMenu_C', 1, true) then
        M._last = nil
        M._last_item = nil
        return
    end
    local w = M.find()
    if w == nil then
        M._last = nil
        M._last_item = nil
        return
    end
    -- tick 只念“焦点换了哪个按钮”，数值面板留给 U/H 主动读，避免每拍刷屏。
    local cur = U.safe(function() return w.CurrentComponent end)
    local label = component_label(w, cur)
    if label == nil then return end
    -- 灵魂说明（游戏里的日文长文）只在它自己变化时念一次；在按钮之间移动不重复刷屏。
    -- 同一次打开菜单里，按钮没变就什么都不念（避免“长句+短句”连播两遍）。
    local popup = M.soul_popup(w)
    local popup_new = popup ~= nil and popup ~= M._last_popup
    M._last_popup = popup
    if label == M._last_item and not popup_new then return end
    M._last_item = label
    local text = L.t('current_item', label)
    if popup_new then text = text .. '；' .. L.t('soul', popup) end
    if text ~= M._last then
        M._last = text
        U.log('menu: %s', text)
        require('speech').speak(text, 'nav')
    end
end

return M
