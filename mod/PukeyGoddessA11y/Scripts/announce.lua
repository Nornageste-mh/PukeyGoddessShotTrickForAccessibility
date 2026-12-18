-- 主动播报：金币/点数、场上规则、轮次、剧情选项出现时自动朗读，不用按 F2 追问。
-- 数据来源只用 ui.collect()（与 F2 同一条爆发路径，已做可见性过滤），
-- 不额外遍历对象树。数值要做“稳定两拍”确认：+1 累加的打字机效果只报最终值。
local M = {}

local U = require('util')
local S = require('speech')
local CFG = require('config')
local L = require('lang')

local tick_n = 0
local primed = false
local last_value = {}   -- key -> 已播报的文本
local pending = {}      -- key -> { value = ..., n = ... }
local last_choice_sig = ''
local last_hand_n = nil

-- 优先按 owner 精确定位（名字来自界面控件），owner 匹配不到再退回文本特征。
local OWNER_RULES = {
    { key = 'rule', owner = 'CurrentFamRule', prefix = L.t('tag_rule') },
}


local TEXT_RULES = {
    -- 轮次不在这里匹配：同一控件里「轮 2」和「1」是两块文字，单独匹配只能念出「轮 2」，
    -- 统一交给下面的 parse_turn 拼成「第 2 轮，第 1 回合」。
    { key = 'rule',  pat = '规则',       prefix = '' },
}

local SKIP_OWNER = { 'Dialogue', 'SelectGlassGuide', 'OperateGuide', 'SearchMode' }

local function owner_skipped(owner)
    for _, pat in ipairs(SKIP_OWNER) do
        if owner:find(pat, 1, true) then return true end
    end
    return false
end

local function clean(text)
    text = U.trim(text or '')
    text = text:gsub('[\r\n]+', ' ')
    return text
end

-- 轮次控件 WB_MainGame_RountTurnCount_C 里是四块独立文字：
-- 「等级 2」「轮 2」「TURN」「1」——直接取第一块会念成「轮次 等级 2」，必须自己拼。
local function parse_turn(list)
    local round, count = nil, nil
    for _, item in ipairs(list) do
        local owner = item.owner or ''
        local text = clean(item.text)
        if owner:find('RoundTurnCount', 1, true) then
            local r = text:match('^轮%s*(%d+)')
                or text:match('^Round%s*(%d+)')
                or text:match('^ラウンド%s*(%d+)')
            if r ~= nil then round = tonumber(r) end
            local n = text:match('^(%d+)$')
            if n ~= nil then count = tonumber(n) end
        end
    end
    local parts = {}
    if round ~= nil then parts[#parts + 1] = L.t('tag_turn_round', round) end
    if count ~= nil then parts[#parts + 1] = L.t('tag_turn_count', count) end
    if #parts == 0 then return nil end
    return table.concat(parts, '，')
end

-- 从一次采集结果里抽出“值得播报”的值：返回 key -> text
local function snapshot(list)
    local found = {}
    for _, item in ipairs(list) do
        local text = clean(item.text)
        local owner = item.owner or ''
        if text ~= '' and #text <= 40 and not owner_skipped(owner) then
            for _, r in ipairs(OWNER_RULES) do
                if owner:find(r.owner, 1, true) then
                    -- 规则卡只有名字，效果正文从离线数据补（A3）。
                    -- CurrentFamRule 下「梵诡」和「ダブル」是两块文字：名字那块查不到正文，
                    -- 所以查到正文时要升级已有值，别被先到的「梵诡」占住。
                    local body = nil
                    if r.key == 'rule' then body = require('famrule').body_of(text) end
                    local val = r.prefix .. text
                    if body ~= nil and body ~= '' then val = val .. '；' .. body end
                    local cur = found[r.key]
                    if cur == nil or (body ~= nil and body ~= '' and not cur:find(body, 1, true)) then
                        found[r.key] = val
                    end
                end
            end
            -- 文本特征规则是按中文界面写的；其他语言只靠 owner 精确匹配。
            local code = L.code() 
            if code == 'zh' or code == 'zh-hant' then
                for _, r in ipairs(TEXT_RULES) do
                    if found[r.key] == nil and text:find(r.pat) then
                        found[r.key] = r.prefix .. text
                    end
                end
            end
        end
    end
    -- 分数板（Score_Fam / Score_Player）里的 0/54、0/23 其实就是醉度，
    -- 和 BCS_DrinkerStatusComponent 的 AlcoholCurrent/AlcoholMax 完全一致（已实测）。
    -- 所以这里不再单独播报分数，统一由 announce_alcohol 念「醉度」，避免同一串数字念两遍。
    return found
end

local function say_if_changed(key, value, kind)
    if last_value[key] == value then
        pending[key] = nil
        return
    end
    local p = pending[key]
    if p == nil or p.value ~= value then
        pending[key] = { value = value, n = 1 }
        return
    end
    p.n = p.n + 1
    if p.n < 2 then return end
    pending[key] = nil
    last_value[key] = value
    S.speak(value, kind)
    U.log('announce: %s=%s', key, value)
end

-- 直接读活体 WB_MainGame_CurrentFamRule_C 的两个规则槽（TextBlock_SkillName 与 TextBlock_SkillName2），
-- 补全 famrule 本地化名字+效果正文；两槽独立跟踪，魔女新增第二条规则或修改规则时都能立刻自动朗读。
local last_fam_slots = { [1] = nil, [2] = nil }

local function tb_text(w, field)
    local tb = U.safe(function() return w[field] end, nil)
    if tb == nil then return '' end
    local vis = U.safe(function() return tb:IsVisible() end, true)
    if vis == false then return '' end
    local s = clean(U.text_of(tb))
    if s == '' or U.is_placeholder(s) then return '' end
    return s
end

local function announce_fam_rules(only_prime)
    local fam = require('famrule')
    local cur1, cur2 = nil, nil
    local arr = U.safe(function() return FindAllOf('WB_MainGame_CurrentFamRule_C') end, nil) or {}
    for _, w in ipairs(arr) do
        local p = U.path_of(w) or ''
        if p ~= '' and not p:find('Default__', 1, true) and U.safe(function() return w:IsVisible() end, false) == true then
            local t1 = tb_text(w, 'TextBlock_SkillName')
            local t2 = tb_text(w, 'TextBlock_SkillName2')
            if t1 ~= '' and fam.find(t1) ~= nil then cur1 = fam.describe(t1) end
            if t2 ~= '' and fam.find(t2) ~= nil then cur2 = fam.describe(t2) end
            if cur1 ~= nil or cur2 ~= nil then break end
        end
    end
    -- 兜底：也看一眼 BCS_MainGameSubsystem.CurrentFamSkill（HUD 刚出现前就已写入）
    if cur1 == nil then
        for _, sub in ipairs(U.safe(function() return FindAllOf('BCS_MainGameSubsystem') end, nil) or {}) do
            local p = U.path_of(sub) or ''
            if p ~= '' and not p:find('Default__', 1, true) then
                local sk = U.safe(function() return sub.CurrentFamSkill end, nil)
                local nm = sk ~= nil and U.safe(function() return sk.ItemName:ToString() end, '') or ''
                nm = clean(nm)
                if nm ~= '' and fam.find(nm) ~= nil then
                    cur1 = fam.describe(nm)
                    break
                end
            end
        end
    end
    local slots = { cur1, cur2 }
    for idx = 1, 2 do
        local v = slots[idx]
        if v ~= nil and v ~= '' and v ~= last_fam_slots[idx] then
            last_fam_slots[idx] = v
            if not only_prime then
                local line = L.t('fam_rule_active', v)
                S.speak(line, 'rule')
                U.log('announce: rule%d=%s', idx, line)
            end
        elseif v == nil then
            last_fam_slots[idx] = nil
        end
    end
end

local function announce_values(list)
    local found = snapshot(list)
    for key, value in pairs(found) do
        if key ~= 'rule' then
            say_if_changed(key, value)
        end
    end
    -- 某项从界面上消失时清掉待定值，下次出现再报。
    for key in pairs(pending) do
        if found[key] == nil then pending[key] = nil end
    end
end

-- 醉度变化：数值在 BCS_DrinkerStatusComponent 上，不经过 ui.collect。
-- 喝一杯会同时改双方醉度，这里各自独立播报，谁变了说谁。
local alcohol_primed = false
local last_alcohol = {}
local function announce_alcohol(list)
    -- 只有对局界面（分数板在场）才念醉度；标题/加载时组件也在，但那时念没有意义。
    local on_board = false
    for _, item in ipairs(list or {}) do
        local o = item.owner or ''
        if o:find('Score_Fam', 1, true) or o:find('Score_Player', 1, true) then on_board = true; break end
    end
    if not on_board then return false end
    local D = require('drinker')
    local v = D.values()
    if v == nil then return end
    local parts = {}
    local function one(key, label, value)
        local text = string.format('%s %s', label, value)
        if last_alcohol[key] == text then return end
        last_alcohol[key] = text
        if alcohol_primed then parts[#parts + 1] = text end
    end
    if v.you then
        one('you_alcohol', L.t('tag_drunk_you'), string.format('%d/%d', v.you.cur, v.you.max))
    end
    if v.fam then
        one('fam_alcohol', L.t('tag_drunk_fam'), string.format('%d/%d', v.fam.cur, v.fam.max))
    end
    alcohol_primed = true
    if #parts == 0 then return false end
    local said = table.concat(parts, '，')
    S.speak(said)
    U.log('announce: alcohol=%s', said)
    return true
end

-- 由 main.tick 调用；内部按 announce_every 节流（默认 6 拍 ≈ 1.8 秒）。
-- 回合开始一句话：把盲人最需要的三件事（回合、双方醉度、手牌数）一次说清。
local last_turn = nil
-- 回合开始的一句话由 state.observe 在阶段播报之前取走（保证「先回合、后阶段」）。
local function round_line(list)
    local turn = parse_turn(list)
    if turn == nil then return end
    if last_turn == turn then return end
    -- 第一回合也要报（S2）：旧代码把首个回合号当基线吞掉，玩家开局听到的第一条
    -- 是「醉度变化」或酒瓶，坐标是空白的。载入/热重载时可能已经在第 5 回合，
    -- 所以仍用 round_start 的句式，不假称「比赛开始」。
    last_turn = turn
    local you, fam = '?/?', '?/?'
    local ok, D = pcall(require, 'drinker')
    if ok then
        local v = D.values()
        if v ~= nil then
            if v.you then you = string.format('%d/%d', v.you.cur, v.you.max) end
            if v.fam then fam = string.format('%d/%d', v.fam.cur, v.fam.max) end
        end
    end
    local hand_n = 0
    local ok2, n = pcall(function() return require('hand').count() end)
    if ok2 and type(n) == 'number' then hand_n = n end
    local said = L.t('round_start', turn, you, fam, hand_n)
    U.log('announce: round=%s', said)
    return said
end

-- 当前读到的回合号与「上一次已经播报过的回合号」，给 state 判断该不该等。
function M.turn(list)
    local ok, t = pcall(parse_turn, list)
    if ok then return t end
    return nil
end

function M.last_turn()
    return last_turn
end

-- 返回「新一轮开始了」的那句话（只返回一次），由调用方决定什么时候念。
function M.round_line(list)
    local ok, said = pcall(round_line, list)
    if ok then return said end
    return nil
end

function M.tick()
    if CFG.announce_tick == false then return end
    tick_n = tick_n + 1
    local every = CFG.announce_every or 6
    if tick_n % every ~= 0 then return end
    local UI = require('ui')
    local list = UI.collect()
    if not primed then
        -- 载入后先记住当前数值，不把一屏旧状态全念一遍。
        local found = snapshot(list)
        for key, value in pairs(found) do
            last_value[key] = value
        end
        announce_fam_rules(true)
        primed = true
        announce_alcohol(list)
        U.log('announce: primed (%d items)', #list)
        return
    end
    announce_fam_rules(false)
    announce_values(list)
    announce_alcohol(list)
    -- 手牌数量变化（抽牌/弃牌）也念一句，盲人不用按 Y 追问。
    if CFG.announce_hand ~= false then
        local ok, n = pcall(function() return require('hand').count() end)
        if ok and type(n) == 'number' then
            if last_hand_n ~= nil and n ~= last_hand_n then
                local ok2, text = pcall(function() return require('hand').last_text() end)
                if ok2 and text ~= nil and text ~= '' then
                    S.speak(L.t('hand_draw', text, (CFG.keys and CFG.keys.hand) or 'Y'))
                else
                    S.speak(L.t('tag_hand', n))
                end
                U.log('announce: hand=%d', n)
            end
            last_hand_n = n
        end
    end
end

-- 重新基线（读档/切关调用），避免把旧局面当成新变化。
function M.reset()
    primed = false
    last_turn = nil
    pending = {}
    last_choice_sig = ''
    alcohol_primed = false
    last_alcohol = {}
    last_fam_slots = { [1] = nil, [2] = nil }
end

function M.status()
    local parts = {}
    for key, value in pairs(last_value) do
        parts[#parts + 1] = key .. '=' .. value
    end
    table.sort(parts)
    if #parts == 0 then return L.t('announce_none') end
    return L.t('announce_recent', table.concat(parts, '，'))
end

return M
