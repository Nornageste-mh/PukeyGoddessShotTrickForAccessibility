-- 醉酒度（醉度）数据源。
-- 界面上没有能读的文本控件：分数板只有 Name/Score/MAX，
-- 真正的醉度在 BCS_DrinkerStatusComponent 上（AlcoholCurrent / AlcoholMax）。
-- 场上固定两个：玩家（owner 类名 BP_Drinker_Player_C）与魔女（BP_BT0000_C）。
local M = {}

local U = require('util')
local L = require('lang')

-- 读一个组件的醉度，返回 { cur = number, max = number, player = boolean } 或 nil
local function read_component(c)
    local path = U.path_of(c)
    if path == '' or path:find('Default__', 1, true) then return nil end
    local cur = tonumber(U.safe(function() return c.AlcoholCurrent end, nil))
    local max = tonumber(U.safe(function() return c.AlcoholMax end, nil))
    if cur == nil then return nil end
    local player = false
    local ok, owner = pcall(function() return c:GetOwner() end)
    if ok and owner ~= nil then
        local cls = U.class_name(owner)
        if cls:find('Drinker_Player', 1, true) or cls:find('Player', 1, true) then player = true end
    end
    return { cur = cur, max = max or 0, player = player, path = path }
end

-- 返回 { you = {cur,max}, fam = {cur,max} }；缺的一侧为 nil
function M.values()
    local out = {}
    local ok = pcall(function()
        for _, c in ipairs(FindAllOf('BCS_DrinkerStatusComponent') or {}) do
            local v = read_component(c)
            if v ~= nil then
                if v.player and out.you == nil then
                    out.you = v
                elseif not v.player and out.fam == nil then
                    out.fam = v
                end
            end
        end
    end)
    if not ok then return nil end
    if out.you == nil and out.fam == nil then return nil end
    return out
end

-- 「你 醉度 0/23；魔女 醉度 1/63」，缺的一侧跳过
-- 取「当前 / 上限」，缺一侧就返回问号（宁可说不知道，也不报一个假的 0）。
function M.pair(v)
    if v == nil then return '?', '?' end
    return v.cur, v.max
end

function M.line()
    local v = M.values()
    if v == nil then return nil end
    local parts = {}
    if v.you then
        parts[#parts + 1] = L.t('alcohol_line', L.t('score_you'), v.you.cur, v.you.max)
    else
        parts[#parts + 1] = L.t('alcohol_you_unknown')
    end
    if v.fam then parts[#parts + 1] = L.t('alcohol_line', L.t('score_fam'), v.fam.cur, v.fam.max) end
    if #parts == 0 then return nil end
    return table.concat(parts, '；')
end

return M
