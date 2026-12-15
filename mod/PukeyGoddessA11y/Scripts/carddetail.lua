-- 卡牌详情页朗读（WB_MainGame_SelectSkillItem_C）。
--
-- 结构（KismetDump 静态确认 + 之前实机确认）：
--   WB_MainGame_SelectSkillItem_C
--     + Dialogue : WB_CommonDialogue_C
--          - Text_Heading        「酒诡名 Lv.N」/「魔女规则」标题
--          - Text_Type           类型（酒诡 / 魔女诡计 …）
--          - 00_Text_NeedValue_00 「醉酒度要求」标签
--          - 00_Text_NeedValue_01 具体数值（": 2"）
--          - 00_Text_Main        卡牌效果正文（正文即 SkillDataMap[rank].SkillDescriptionMain）
--          - Text_TrickCost      费用
--          - SkillItemData       BCS_SkillItemDataAsset（权威数据源）
--          - Is Fam Skill        是否是魔女规则
--     + Button_Accept / ButtonCancel
--
-- 设计：数据先行（SkillItemData → 名字/需要醉酒度/当前等级效果），
--       数据缺字段时才用界面上的实时文字兜底；界面文字全空时至少说明「卡牌详情」。
local M = { }

local U = require('util')
local L = require('lang')
local TL = require('tricklists')

local CLASS = 'WB_MainGame_SelectSkillItem_C'
local last_sig = nil

local function live(w)
    if w == nil then return false end
    if not U.safe(function() return w:IsValid() end) then return false end
    local p = U.path_of(w)
    return p ~= nil and p:find('/Engine/Transient', 1, true) ~= nil
end

function M.find()
    local all = FindAllOf(CLASS)
    if all == nil then return nil end
    for _, w in ipairs(all) do
        if live(w) and U.is_visible(w) then return w end
    end
    return nil
end

function M.visible() return M.find() ~= nil end

local function flatten(s)
    return U.lines(tostring(s or ''))
end

-- 读一个具名 TextBlock（w 可以是任意 widget，字段名带空格/数字也可）
local function field_text(w, name)
    if w == nil then return nil end
    local tb = U.safe(function() return w[name] end)
    if tb == nil then return nil end
    local ok, s = pcall(function() return tb:GetText() end)
    if ok and s ~= nil then
        local ok2, str = pcall(function() return s:ToString() end)
        if ok2 and type(str) == 'string' then s = str end
    end
    if type(s) ~= 'string' then return nil end
    s = flatten(s)
    if s == '' or U.is_placeholder(s) then return nil end
    return s
end

-- 进度子系统里已解锁/当前等级信息
local function progress()
    local sub = U.safe(function() return FindFirstOf('BCS_PlayerProgressSubsystem') end)
    if sub == nil or not U.safe(function() return sub:IsValid() end) then return nil end
    return sub
end

-- 当前卡牌等级（1 基）：SkillItemRanks[id] 存的是 0 基等级，没有就是 1 级
local function rank_of(si, id)
    local sub = progress()
    if sub == nil or id == nil then return 1 end
    local map = U.safe(function() return sub.SkillItemRanks end)
    if map == nil then return 1 end
    local found = nil
    U.safe(function()
        map:ForEach(function(k, v)
            local kv = U.safe(function() return k:get() end)
            if kv == id then
                local vv = U.safe(function() return v:get() end)
                if type(vv) == 'number' then found = vv + 1 end
            end
        end)
    end)
    return found or 1
end

local function is_unlocked(id)
    if id == nil then return nil end
    local set = TL.unlocked()
    if set == nil then return nil end
    return set[id] == true
end

local function info_of(si)
    if si == nil then return nil end
    local id = U.safe(function() return si.SkillItemID end)
    if type(id) ~= 'number' then id = nil end
    local need = U.safe(function() return si.RequiredAlcohol end)
    if type(need) ~= 'number' then need = nil end
    local name = U.call(si.ItemName, 'ToString')
    if type(name) == 'string' then
        name = flatten(name)
        if name == '' or U.is_placeholder(name) then name = nil end
    else
        name = nil
    end
    return { id = id, need = need, name = name, si = si }
end

-- 卡片详情文本（不重复「第N张」，只讲这张卡本身）
function M.read(w)
    w = w or M.find()
    if w == nil then return nil end
    local d = U.safe(function() return w.Dialogue end)
    if d == nil then d = U.safe(function() return w:GetWidgetFromName('Dialogue') end) end

    local si = nil
    if d ~= nil then si = U.safe(function() return d.SkillItemData end) end
    local inf = info_of(si)

    local parts = { }
    parts[#parts + 1] = L.t('card_detail')

    -- 标题 / 名字
    local heading = d ~= nil and field_text(d, 'Text_Heading') or nil
    local name = inf and inf.name or nil
    if name == nil then name = heading end

    local locked = inf and is_unlocked(inf.id) == false or false
    if locked then
        parts[#parts + 1] = L.t('card_unknown')
    elseif name ~= nil then
        local rank = inf and rank_of(inf.si, inf.id) or 1
        local with_rank = false
        local raw = heading or ''
        if name == heading and heading:find('Lv%.') ~= nil then
            -- 标题里已经带等级，不再重复
            with_rank = true
        end
        if with_rank then
            parts[#parts + 1] = heading
        else
            parts[#parts + 1] = L.t('card_detail_name', name, rank)
        end
    end

    -- 类型
    local kind = d ~= nil and field_text(d, 'Text_Type') or nil
    if kind ~= nil then
        parts[#parts + 1] = L.t('card_detail_type', kind)
    end

    -- 需要醉酒度：优先数据，其次界面标签+数值
    local need_txt = nil
    if inf ~= nil and inf.need ~= nil then
        need_txt = tostring(inf.need)
    else
        local a = d ~= nil and field_text(d, '00_Text_NeedValue_00') or nil
        local b = d ~= nil and field_text(d, '00_Text_NeedValue_01') or nil
        if a ~= nil or b ~= nil then
            need_txt = table.concat({ a or '', b or '' }, '')
        end
    end
    if need_txt ~= nil and need_txt ~= '' then
        parts[#parts + 1] = L.t('need_alcohol', need_txt)
    end

    -- 效果正文：优先实时文字，其次数据表
    local main = d ~= nil and field_text(d, '00_Text_Main') or nil
    if main == nil and inf ~= nil and inf.id ~= nil then
        local rank = rank_of(inf.si, inf.id)
        main = TL.desc_of(inf.si, inf.id, rank)
    end
    if main ~= nil then
        parts[#parts + 1] = L.t('hand_effect', main)
    end

    -- 费用（魔女规则卡才有意义，别念 0）
    local cost = d ~= nil and field_text(d, 'Text_TrickCost') or nil
    if cost ~= nil and tonumber(cost) ~= nil and tonumber(cost) > 0 then
        parts[#parts + 1] = L.t('prep_cost', cost)
    end

    parts[#parts + 1] = L.t('card_detail_buttons')
    local line = table.concat(parts, '；')
    line = line:gsub('。；', '。')
    return line
end

function M.status()
    return M.read()
end

-- 出现/变化时自动播报（同一张卡只念一次）
function M.tick()
    local w = M.find()
    if w == nil then
        last_sig = nil
        return
    end
    local text = M.read(w)
    if text == nil or text == '' then return end
    local sig = text
    if sig ~= last_sig then
        last_sig = sig
        U.log('carddetail: %s', text)
        require('speech').speak(text, 'ui')
    end
end

return M
