-- 空间探索朗读：当前注视的可交互物 + 周围可交互物扫描。
--
-- 数据来源：
--   * 3D 探索时玩家 Pawn 是 BP_Player_Search_C，位置用 K2_GetActorLocation，
--     朝向用 GetActorForwardVector；
--   * 可交互物是 BCS_InteractObject 子类（BP_InteractObjectReward_C /
--     BP_InteractObject_Rabbit_C），带 bIsFocused（当前注视）、
--     InteractActionText（查看/交谈）、InteractPointID（地点枚举）；
--   * 地点名从 EBCS_SearchModeInteractPointID 枚举取，再按界面语言查表。
local M = {}

local U = require('util')
local S = require('speech')
local CFG = require('config')

local nearby        -- 前置声明：M.focus_nearest 定义在它之前
local dist_text     -- 同上
local describe_dir  -- 同上（M.table_hint 也用它）
local L = require('lang')
-- 只在需要时取用，避免与 focus 形成加载期循环依赖。
local FocusMod
local function Focus()
    if FocusMod == nil then FocusMod = require('focus') end
    return FocusMod
end

-- 地点枚举 → 中文 / 英文 / 日文
local SPOT_ZH = {
    BarEntrance = '酒吧入口',
    BackRoomDoor = '后门',
    Gramophone = '留声机',
    GramophoneBox = '留声机柜',
    BookPile = '书堆',
    WallMirror = '墙上的镜子',
    PaintingRight = '右边的画',
    PaintingLeft = '左边的画',
    Armor = '盔甲',
    CounterShelf = '吧台架子',
    FamWallet = '魔女的钱包',
    ToiletMirror = '厕所的镜子',
    Stool = '凳子',
    DoorToToilet = '通往厕所的门',
    DoorToBar = '通往酒吧的门',
    KeyItemSpot00 = '关键物品点一',
    KeyItemSpot01 = '关键物品点二',
    SpecialPoint00 = '特殊地点',
    ToiletPainting = '厕所的画',
    RabbitBarTable = '吧台上的兔子',
    RabbitBox = '箱子里的兔子',
    RabbitFamRoomSide = '魔女房间侧边的兔子',
    RabbitUnderFamTable = '魔女桌下的兔子',
    RabbitToilet = '厕所的兔子',
    RabbitTreasureBox = '宝箱兔子',
    FamRoomDoorInside = '魔女房间内侧的门',
    FamRoomDocuments = '魔女房间的文件',
    RabbitFamRoomChair = '魔女房间椅子上的兔子',
    FamRoomMemo = '魔女房间的便条',
    RabbitArmorStool = '盔甲旁的兔子',
    BarPainting = '吧台的画',
    FamRoomPainting = '魔女房间的画',
    ToiletPaintingDoorSide = '厕所门边的画',
}

local SPOT_EN = {
    BarEntrance = 'bar entrance',
    BackRoomDoor = 'back door',
    Gramophone = 'gramophone',
    GramophoneBox = 'gramophone cabinet',
    BookPile = 'pile of books',
    WallMirror = 'mirror on the wall',
    PaintingRight = 'painting on the right',
    PaintingLeft = 'painting on the left',
    Armor = 'suit of armor',
    CounterShelf = 'bar shelf',
    FamWallet = "witch's wallet",
    ToiletMirror = 'toilet mirror',
    Stool = 'stool',
    DoorToToilet = 'door to the toilet',
    DoorToBar = 'door to the bar',
    KeyItemSpot00 = 'key item spot one',
    KeyItemSpot01 = 'key item spot two',
    SpecialPoint00 = 'special spot',
    ToiletPainting = 'toilet painting',
    RabbitBarTable = 'rabbit on the bar table',
    RabbitBox = 'rabbit in the box',
    RabbitFamRoomSide = "rabbit beside the witch's room",
    RabbitUnderFamTable = "rabbit under the witch's table",
    RabbitToilet = 'toilet rabbit',
    RabbitTreasureBox = 'rabbit in the treasure box',
    FamRoomDoorInside = "inner door of the witch's room",
    FamRoomDocuments = "documents in the witch's room",
    RabbitFamRoomChair = "rabbit on the witch's chair",
    FamRoomMemo = "note in the witch's room",
    RabbitArmorStool = 'rabbit by the armor',
    BarPainting = 'bar painting',
    FamRoomPainting = "painting in the witch's room",
    ToiletPaintingDoorSide = 'painting by the toilet door',
}

local SPOT_JA = {
    BarEntrance = 'バーの入口',
    BackRoomDoor = '奥の扉',
    Gramophone = '蓄音機',
    GramophoneBox = '蓄音機の棚',
    BookPile = '本の山',
    WallMirror = '壁の鏡',
    PaintingRight = '右の絵',
    PaintingLeft = '左の絵',
    Armor = '鎧',
    CounterShelf = 'カウンターの棚',
    FamWallet = '魔女の財布',
    ToiletMirror = 'トイレの鏡',
    Stool = 'スツール',
    DoorToToilet = 'トイレへの扉',
    DoorToBar = 'バーへの扉',
    KeyItemSpot00 = '重要アイテム地点 1',
    KeyItemSpot01 = '重要アイテム地点 2',
    SpecialPoint00 = '特別な地点',
    ToiletPainting = 'トイレの絵',
    RabbitBarTable = 'バーのテーブルのウサギ',
    RabbitBox = '箱の中のウサギ',
    RabbitFamRoomSide = '魔女の部屋の脇のウサギ',
    RabbitUnderFamTable = '魔女のテーブルの下のウサギ',
    RabbitToilet = 'トイレのウサギ',
    RabbitTreasureBox = '宝箱のウサギ',
    FamRoomDoorInside = '魔女の部屋の内側の扉',
    FamRoomDocuments = '魔女の部屋の書類',
    RabbitFamRoomChair = '魔女の部屋の椅子のウサギ',
    FamRoomMemo = '魔女の部屋のメモ',
    RabbitArmorStool = '鎧のそばのウサギ',
    BarPainting = 'バーの絵',
    FamRoomPainting = '魔女の部屋の絵',
    ToiletPaintingDoorSide = 'トイレの扉のそばの絵',
}

local function spot_table()
    local code = L.code()
    if code == 'en' then return SPOT_EN end
    if code == 'ja' then return SPOT_JA end
    return SPOT_ZH
end

local last_focus_key = ''
local spot_enum = nil

local function prop(obj, key)
    if obj == nil then return nil end
    local ok, v = pcall(function() return obj:GetPropertyValue(key) end)
    if not ok or v == nil then return nil end
    if type(v) == 'userdata' and tostring(v):find('TrivialObject', 1, true) then return nil end
    return v
end

local function is_obj(x)
    if type(x) ~= 'userdata' then return false end
    local ok, v = pcall(function() return x:IsValid() end)
    return ok and v == true
end

local function ftext(v)
    if v == nil then return '' end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == 'string' then return s end
    return ''
end

local function clean(t)
    if t == nil then return '' end
    if t:find('MISSING STRING TABLE ENTRY', 1, true) then return '' end
    t = t:gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    return t
end

local function pawn()
    for _, cls in ipairs({ 'BP_Player_Search_C', 'BP_DrinkPlayer_C', 'BP_Player_C' }) do
        local arr = U.safe(function() return FindAllOf(cls) end, nil)
        if arr ~= nil and #arr > 0 and is_obj(arr[1]) then return arr[1] end
    end
    return nil
end

local function world_loc(obj)
    local ok, l = pcall(function() return obj:K2_GetActorLocation() end)
    if ok and l ~= nil then return l end
    return nil
end

local function spot_name(actor)
    if actor == nil then return '' end
    if spot_enum == nil then
        spot_enum = U.safe(function() return StaticFindObject('/Script/Bacchus.EBCS_SearchModeInteractPointID') end, nil)
    end
    local v = prop(actor, 'InteractPointID')
    if v == nil then return '' end
    local raw = ''
    if spot_enum ~= nil then
        local ok, fname = pcall(function() return spot_enum:GetNameByValue(v) end)
        if ok and fname ~= nil then
            local s = U.call(fname, 'ToString')
            if type(s) == 'string' then raw = s end
        end
    end
    if raw == '' then return '' end
    local short = raw:match('::(.+)$') or raw
    return spot_table()[short] or short
end

local function action_text(actor)
    return clean(ftext(prop(actor, 'InteractActionText')))
end

local function focus_text(actor)
    return clean(ftext(prop(actor, 'FocusingText')))
end

-- 视觉锥形范围：bIsFocused 在本作里会“粘住”（转身、走远都不自动清除），
-- 所以再要求目标在身前 55°、6 米内，避免把背后的旧目标当成当前注视。
local STALE_MAX_DEG = 55
local STALE_MAX_CM = 600
local stale_logged = {}

local function view_metrics(o)
    local p = pawn()
    if p == nil then return nil end
    local pl, tl = world_loc(p), world_loc(o)
    if pl == nil or tl == nil then return nil end
    local pc = U.safe(function() return FindFirstOf('BP_PlayerController_MainGame_C') end, nil)
    local yaw = 0
    if pc ~= nil then
        local r = U.safe(function() return pc:GetControlRotation() end, nil)
        if type(r) == 'table' and r.Yaw ~= nil then yaw = r.Yaw end
    end
    local dx, dy = tl.X - pl.X, tl.Y - pl.Y
    local dist = math.sqrt(dx * dx + dy * dy)
    local ang = math.deg(math.atan(dy, dx))
    local diff = math.abs(((ang - yaw + 540) % 360) - 180)
    return diff, dist
end

local function still_focused(o)
    if prop(o, 'bIsFocused') ~= true then return false end
    local diff, dist = view_metrics(o)
    if diff == nil then return true end
    if diff <= STALE_MAX_DEG and dist <= STALE_MAX_CM then return true end
    local key = U.safe(function() return U.path_of(o) end, '?')
    if not stale_logged[key] then
        stale_logged[key] = true
        U.log('focus: drop stale %s (dist=%.0f deg=%.0f)', key, dist, diff)
    end
    return false
end

-- 当前注视的可交互物。
-- 探索小游戏是否已通关（通关后游戏关闭所有可交互点，需要回桌前继续剧情）。
local function search_done()
    for _, x in ipairs(FindAllOf('BCS_SearchModeSubsystem') or {}) do
        local p = U.safe(function() return U.path_of(x) end, '')
        if not p:find('Default__', 1, true) and U.safe(function() return x.bIsWon end, false) == true then
            return true
        end
    end
    return false
end

function M.search_done() return search_done() end

-- 探索结束后，引导玩家走回酒桌（酒桌 = BP_DrinkBoard_C）。
local function table_actor()
    local a = U.safe(function() return FindFirstOf('BP_DrinkBoard_C') end, nil)
    if is_obj(a) then return a end
    return nil
end

-- Some interact points are placeholders that stay in the level but are hidden
-- (rabbits that were not spawned). Never report those.
local function hidden_actor(o)
    if prop(o, 'bHidden') == true then return true end
    local ok, h = pcall(function() return o:GetActorHiddenInGame() end)
    if ok and h == true then return true end
    ok, h = pcall(function() return o:IsHidden() end)
    if ok and h == true then return true end
    return false
end

-- 已经交互过的东西不再算“可以交互”（BCS_InteractObject.bIsInteracted）。
local used_up = function(o)
    return prop(o, 'bIsInteracted') == true
end

-- 屏幕上的交互提示（「Ｅ 交谈」）。有它 = 画面上真的有能交互的东西，
-- 这时不能说“没有可以交互的东西了”（探索次数用完以后照样能跟魔女说话）。
-- 提示控件的文字在它自己的 TextBlock 里，实例每次出现都会换路径，所以按实例缓存。
local prompt_cache = { key = '', text = '', t = 0 }

local function prompt_text()
    local root, rp = nil, ''
    for _, w in ipairs(FindAllOf('WB_InteractInputButton_C') or {}) do
        local p = U.safe(function() return U.path_of(w) end, '')
        if p ~= '' and not p:find('Default__', 1, true) then
            root, rp = w, p
            break
        end
    end
    if root == nil then
        prompt_cache.key, prompt_cache.text = '', ''
        return ''
    end
    -- 同一个控件可能先后显示不同动作（交谈 → 搜查），所以缓存要短命。
    if prompt_cache.key == rp and prompt_cache.text ~= ''
        and U.clock_ms() - (prompt_cache.t or 0) < 6000 then
        return prompt_cache.text
    end
    local parts = {}
    for _, t in ipairs(FindAllOf('TextBlock') or {}) do
        local tp = U.safe(function() return U.path_of(t) end, '')
        if tp ~= '' and #tp > #rp and tp:sub(1, #rp) == rp then
            local tail = tp:sub(#rp + 1)
            -- KeyGlyph 是按键字形（Ｅ），不是动作名。
            if not tail:find('KeyGlyph', 1, true) then
                local s = U.trim(U.safe(function() return U.text_of(t) end, ''))
                if s ~= '' and not U.is_placeholder(s) then parts[#parts + 1] = s end
            end
        end
    end
    prompt_cache.key = rp
    prompt_cache.t = U.clock_ms()
    prompt_cache.text = table.concat(parts, '，')
    return prompt_cache.text
end

-- 探索结束后只报剩余数量（用户要求：不废话）；真的一个不剩时才给酒桌方向。
-- 但画面上还有「Ｅ 交谈」这类提示时不算“没有”，先说这个。
function M.table_hint()
    local pt = prompt_text()
    -- 后半句（还剩几个 / 酒桌方向）先算出来，再和提示拼在一起：
    -- 旧版一见到「Ｅ 交谈」就把酒桌方向吞掉，盲人站在魔女面前永远听不到该往哪走
    -- （实测 drive_to_duel 卡在这一句上 30 步）。
    local tail = nil
    local n = M.remaining()
    if n > 0 then
        tail = L.t('explore_end_left', n)
    else
        local p = pawn()
        local b = table_actor()
        if p ~= nil and b ~= nil then
            local pl, bl = world_loc(p), world_loc(b)
            if pl ~= nil and bl ~= nil then
                local dx, dy = bl.X - pl.X, bl.Y - pl.Y
                local d = math.sqrt(dx * dx + dy * dy)
                local dir, dir_key = describe_dir(p, b)
                if dir_key == 'under' or d < 100 then
                    tail = L.t('explore_end_none_here')
                else
                    tail = L.t('explore_end_none', dir, dist_text(d))
                end
            end
        end
        if tail == nil then tail = L.t('explore_end_none_hint') end
    end
    if pt ~= '' then
        local head = L.t('explore_end_prompt', pt)
        if tail ~= nil and tail ~= '' then return head .. '；' .. tail end
        return head
    end
    return tail
end

local my_focus = nil

-- 学出来的“没有反应”的交互物：T 交互一次没有任何反馈（没台词、没弹窗、没换阶段）
-- 就记住它，之后扫描/前方/注视循环都不再念，免得盲人一直去试凳子这类摆设。
-- 带过期时间：万一它后来变可用了，过一会儿还会回来。
local dull = {}

local function dull_ttl_ms()
    return (CFG.explore_dull_ttl_s or 600) * 1000
end

local function obj_key(o)
    if not is_obj(o) then return '' end
    return U.safe(function() return U.path_of(o) end, '')
end

local function is_dull(o)
    local k = obj_key(o)
    if k == '' then return false end
    local t = dull[k]
    if t == nil then return false end
    if U.clock_ms() - t > dull_ttl_ms() then
        dull[k] = nil
        return false
    end
    return true
end

local function mark_dull(o, text)
    local k = obj_key(o)
    if k == '' then return end
    dull[k] = U.clock_ms()
    U.log('explore: dull %s (%s)', k, tostring(text))
end

-- 还剩几个可以交互的东西：探索小游戏自己记着「还能搜几次」——
-- BCS_SearchModeSubsystem.MaxSearchCount - CurrentCanSearchCount。这个数字比
-- 场景里的 Actor 数量准：通关后 bIsWon 为真，游戏已经把交互全关掉了，此时是 0。
function M.remaining()
    -- Count what the player can actually reach right now. The old version trusted
    -- bIsWon and therefore reported 0 as soon as the search mini-game ended,
    -- while 20+ real interactables were still standing in the room.
    local _, list = nearby((CFG.explore_radius_m or 12) * 100)
    if list ~= nil then return #list end
    local n = 0
    for _, o in ipairs(FindAllOf('BCS_InteractObject') or {}) do
        if is_obj(o) and not is_dull(o) and not used_up(o) and not hidden_actor(o) then
            n = n + 1
        end
    end
    return n
end

-- 自己设置的注视对象是否还有效（不要求它在视觉锥形内）。
local function self_focus()
    local o = my_focus
    if o == nil then return nil end
    if is_obj(o) and not is_dull(o) and prop(o, 'bIsFocused') == true then
        local name = spot_name(o)
        local action = action_text(o)
        local label = focus_text(o)
        local text = label
        if text == '' then text = name end
        if text == '' then return nil end
        return { obj = o, text = text, action = action }
    end
    my_focus = nil
    return nil
end

function M.focused()
    local mine = self_focus()
    if mine ~= nil then return mine end
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil)
    if arr == nil then return nil end
    for i = 1, #arr do
        local o = arr[i]
        if is_obj(o) and not is_dull(o) and still_focused(o) then
            local label = focus_text(o)
            local name = spot_name(o)
            local action = action_text(o)
            local text = label
            if text == '' then
                if name ~= '' then
                    text = name
                    if action ~= '' then text = text .. '，' .. action end
                elseif action ~= '' then
                    text = L.t('can_do', action)
                else
                    text = L.t('nothing_near')
                end
            end
            return { obj = o, text = text, label = label, name = name, action = action }
        end
    end
    return nil
end

-- 主动设置注视：本作用 bIsFocused 表示“当前可交互物”，
-- StartFocus / EndFocus 是它自己的蓝图事件（不是模拟输入）。
function M.focus_object(obj)
    if obj == nil then return false end
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil) or {}
    for i = 1, #arr do
        local o = arr[i]
        if is_obj(o) and o ~= obj and prop(o, 'bIsFocused') == true then
            pcall(function() o:EndFocus() end)
        end
    end
    local ok = pcall(function() obj:StartFocus() end)
    if ok then my_focus = obj end
    U.log('focus: set %s ok=%s', U.safe(function() return U.path_of(obj) end, '?'), tostring(ok))
    return ok
end

-- F 键：把正前方（没有就取最近）的可交互物设为注视对象。
local cycle_index = 0

function M.focus_nearest(max_deg, max_m)
    local radius_m = max_m or CFG.focus_radius_m or 5
    local cap = CFG.focus_max_items or 8
    local p, list = nearby(radius_m * 100)
    if p == nil then
        S.speak(L.t('not_walkable'))
        return nil
    end
    if list == nil or #list == 0 then
        S.speak(L.t('focus_none'))
        return nil
    end
    if #list > cap then
        local trimmed = {}
        for i = 1, cap do trimmed[i] = list[i] end
        list = trimmed
    end
    cycle_index = cycle_index % #list + 1
    local it = list[cycle_index]
    local focused_ok = M.focus_object(it.obj)
    -- 方向与距离合成一句话，别拼出「正前 就在脚下」这种重复词。
    local where
    if it.dir_key == 'under' then
        where = L.t('at_feet')
    else
        where = (it.dir ~= '' and (it.dir .. ' ') or '') .. dist_text(it.dist)
    end
    local msg = L.t('focus_cycle', cycle_index, #list, it.text, where)
    if not focused_ok or prop(it.obj, 'bIsFocused') ~= true then
        msg = msg .. L.t('focus_rejected')
    end
    S.speak(msg)
    U.log('focus: %s', msg)
    return it
end

-- T 键：与当前注视对象交互（调用它自己的 Interacted 事件，等价于按 E）。
function M.interact()
    local pt = prompt_text()
    -- 画面上有交互提示时不能因为“探索次数用完”就拦下来：
    -- 探索结束后跟魔女说话这类交互仍然存在。
    local _, near_list = nearby(200)
    if search_done() and pt == '' and (near_list == nil or #near_list == 0) then
        S.speak(M.table_hint())
        return nil
    end
    -- 屏幕已经显示「Ｅ 交谈」这类提示时，不要用 T 去猜对象：游戏自己认的那个
    -- 交互物和 BCS_InteractObject 列表里的“最近物”经常不是同一个，
    -- 猜错就会对着凳子说“没有反应”。这种时候直接让玩家按游戏自己的 E。
    if pt ~= '' then
        S.speak(L.t('prompt_use_e', pt))
        return nil
    end
    local f = nil
    if f == nil then f = M.focused() end
    if f == nil and my_focus ~= nil and is_obj(my_focus) and not is_dull(my_focus) then
        local name = spot_name(my_focus)
        f = { obj = my_focus, text = name ~= '' and name or L.t('unknown_object') }
    end
    if f == nil then
        local a = M.ahead(60, 8)
        if a ~= nil then
            local t = a.label
            if t == '' then t = a.name end
            if t == '' then t = L.t('unknown_object') end
            f = { obj = a.obj, text = t }
        end
    end
    if f == nil then
        S.speak(L.t('interact_none'))
        return nil
    end
    local obj = f.obj
    local ok = pcall(function() obj:Interacted() end)
    U.log('interact: %s ok=%s', f.text, tostring(ok))
    if not ok then
        S.speak(L.t('interact_fail', f.text))
        return false
    end
    S.speak(L.t('interact_ok', f.text))
    -- 0.7 秒后如果既没有新台词、也没有弹窗，就提示“没反应”。
    local stamp = U.clock_ms()
    ExecuteWithDelay(1200, function()
        if U.clock_ms() - stamp < 300 then return end
        local d = require('dialogue').read()
        local m = require('modal').current()
        if (d ~= nil and type(d.text) == 'string' and d.text ~= '') or m ~= nil then return end
        mark_dull(f.obj, f.text)
        S.speak(L.t('interact_no_effect', f.text))
    end)
    return true
end

-- 返回 { 方向文本, 方向键 }，方向键用于内部判断（语言无关）。
describe_dir = function(p, obj)
    local pl, tl = world_loc(p), world_loc(obj)
    if pl == nil or tl == nil then return '', nil end
    local dx, dy = tl.X - pl.X, tl.Y - pl.Y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 20 then return L.t('under'), 'under' end
    local ok, f = pcall(function() return p:GetActorForwardVector() end)
    if not ok or f == nil then return '', nil end
    local flen = math.sqrt(f.X * f.X + f.Y * f.Y)
    if flen < 0.01 then return '', nil end
    local ux, uy = dx / len, dy / len
    local fx, fy = f.X / flen, f.Y / flen
    local dot = ux * fx + uy * fy
    if dot > 1 then dot = 1 elseif dot < -1 then dot = -1 end
    local ang = math.deg(math.acos(dot))
    local cross = fx * uy - fy * ux
    local right = cross > 0
    -- Clock directions are easier to follow than front-left/back-right.
    local rel = right and ang or -ang
    local hour = math.floor(rel / 30 + 0.5) % 12
    if hour == 0 then hour = 12 end
    local key = 'front'
    if ang <= 22.5 then key = 'front'
    elseif ang <= 67.5 then key = right and 'front_right' or 'front_left'
    elseif ang <= 112.5 then key = right and 'right' or 'left'
    elseif ang <= 157.5 then key = right and 'back_right' or 'back_left'
    else key = 'back' end
    return L.t('clock_dir', hour), key
end

nearby = function(radius_cm)
    local p = pawn()
    if p == nil then return nil, nil end
    local pl = world_loc(p)
    if pl == nil then return nil, nil end
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil)
    if arr == nil then return p, {} end
    local out = {}
    for i = 1, #arr do
        local o = arr[i]
        if is_obj(o) and not is_dull(o) and not used_up(o) and not hidden_actor(o) then
            local l = world_loc(o)
            if l ~= nil then
                local dx, dy, dz = l.X - pl.X, l.Y - pl.Y, l.Z - pl.Z
                local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                if d <= radius_cm then
                    local name = spot_name(o)
                    local action = action_text(o)
                    local label = focus_text(o)
                    local text = ''
                    if label ~= '' then
                        text = label
                    elseif name ~= '' then
                        text = name
                        if action ~= '' then text = text .. '，' .. action end
                    elseif action ~= '' then
                        text = L.t('can_do', action)
                    else
                        text = U.class_name(o)
                    end
                    local dir, dir_key = describe_dir(p, o)
                    out[#out + 1] = { obj = o, text = text, dist = d, dir = dir, dir_key = dir_key }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return p, out
end

dist_text = function(d)
    if d < 100 then return L.t('at_feet') end
    return L.t('meters', d / 100)
end

-- 周围扫描：按距离排序朗读，最多 6 个。
function M.scan()
    -- Trust the real nearby list; only when it is empty fall back to the table hint.
    local radius = (CFG.explore_radius_m or 12) * 100
    local p, list = nearby(radius)
    if p == nil then
        S.speak(L.t('not_walkable'))
        return nil
    end
    if list == nil or #list == 0 then
        local hint = M.table_hint()
        S.speak(hint)
        U.log('explore: scan (empty) %s', hint)
        return hint
    end
    local parts = {}
    for i = 1, math.min(#list, 6) do
        local it = list[i]
        if it.dir_key == 'under' then
            parts[#parts + 1] = L.t('at_feet') .. '，' .. it.text
        else
            local dir = it.dir ~= '' and (it.dir .. ' ') or ''
            parts[#parts + 1] = dir .. dist_text(it.dist) .. '，' .. it.text
        end
    end
    local text = L.t('scan_head', #list) .. table.concat(parts, '；')
    S.speak(text)
    U.log('explore: scan %s', text:sub(1, 200))
    return text
end

-- 正前方锥形范围内最近的可交互物：转身之后用它确认“前面是什么”。
function M.ahead(max_deg, max_m)
    local p = pawn()
    if p == nil then return nil end
    local pl = world_loc(p)
    if pl == nil then return nil end
    local ok, f = pcall(function() return p:GetActorForwardVector() end)
    if not ok or f == nil then return nil end
    local fx, fy = f.X, f.Y
    local flen = math.sqrt(fx * fx + fy * fy)
    if flen < 0.01 then return nil end
    fx, fy = fx / flen, fy / flen
    max_deg = max_deg or 35
    local max_cm = (max_m or 8) * 100
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil)
    if arr == nil then return nil end
    local best = nil
    for i = 1, #arr do
        local o = arr[i]
        if is_obj(o) and not is_dull(o) and not used_up(o) and not hidden_actor(o) then
            local l = world_loc(o)
            if l ~= nil then
                local dx, dy, dz = l.X - pl.X, l.Y - pl.Y, l.Z - pl.Z
                local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                if d <= max_cm and d > 1 then
                    local ux, uy = dx, dy
                    local ul = math.sqrt(ux * ux + uy * uy)
                    if ul > 0.5 then
                        ux, uy = ux / ul, uy / ul
                        local dot = ux * fx + uy * fy
                        if dot > 1 then dot = 1 elseif dot < -1 then dot = -1 end
                        if math.deg(math.acos(dot)) <= max_deg and (best == nil or d < best.dist) then
                            best = { obj = o, dist = d, name = spot_name(o), action = action_text(o), label = focus_text(o) }
                        end
                    end
                end
            end
        end
    end
    if best == nil then return nil end
    local text = best.label
    if text == '' then
        if best.name ~= '' then
            text = best.name
            if best.action ~= '' then text = text .. '，' .. best.action end
        elseif best.action ~= '' then
            text = L.t('can_do', best.action)
        else
            text = L.t('interactable')
        end
    end
    best.text = text
    return best
end

-- 正前方一句话（转身/看路用）。
function M.ahead_text(max_deg, max_m)
    if pawn() == nil then return nil end
    local a = M.ahead(max_deg, max_m)
    if a == nil then
        return L.t('ahead_none', max_m or 8)
    end
    local dt = dist_text(a.dist)
    if dt == L.t('at_feet') then return L.t('ahead_here', a.text) end
    return L.t('ahead', dt, a.text)
end

-- 走近提醒：进入半径时只报一次；首次扫描只登记现存物件，不把开局身边的东西全念一遍。
local near_announced = {}
local near_primed = false

local function near_phrase(it)
    if it.dir_key == 'under' then return L.t('ahead_here', it.text) end
    local dt = dist_text(it.dist)
    local head = it.dir ~= '' and (it.dir .. '，') or ''
    return head .. dt .. '，' .. it.text
end

function M.tick_nearby()
    if CFG.explore_nearby == false then return nil end
    if search_done() then return nil end
    local p, list = nearby((CFG.explore_near_m or 3) * 100)
    if p == nil or list == nil then return nil end
    local seen = {}
    local fresh = nil
    for i = 1, #list do
        local it = list[i]
        local key = U.full_name(it.obj)
        seen[key] = true
        if not near_announced[key] then
            near_announced[key] = true
            if fresh == nil then fresh = it end
        end
    end
    local first = not near_primed
    near_primed = true
    -- 离开半径后允许重新提醒
    for key in pairs(near_announced) do
        if not seen[key] then near_announced[key] = nil end
    end
    if fresh == nil or first then return nil end
    local msg = near_phrase(fresh)
    S.speak(msg)
    U.log('explore: near %s', msg)
    return msg
end

-- 切关/重生时重置提醒基线。
function M.reset_nearby()
    near_announced = {}
    near_primed = false
end

-- 走不动提醒：按住方向时位移一直是 0，就说明前面被挡住了。
-- 只读 Pawn 自己的移动输入和速度，不模拟任何按键。
local block_hits = 0
local block_last_ms = 0

local function ui_open()
    if require('modal').visible() then return true end
    local f = require('focus')
    local cls = f.active_class and f.active_class() or ''
    if cls:find('WB_GameMenu_C', 1, true) or cls:find('WB_Setting_C', 1, true) or cls:find('WB_Title_C', 1, true) then
        return true
    end
    return false
end

function M.tick_blocked()
    if CFG.blocked_tick == false then return nil end
    local p = pawn()
    if p == nil then return nil end
    local lmi = U.safe(function() return p:GetLastMovementInputVector() end, nil)
    local vel = U.safe(function() return p:GetVelocity() end, nil)
    -- UE4SS returns FVector as table OR userdata; the old table-only check made
    -- the blocked detector dead code (user: walking into a wall gives no warning).
    local function vec2(v)
        if v == nil then return nil end
        local x = U.safe(function() return v.X end, nil)
        local y = U.safe(function() return v.Y end, nil)
        if type(x) ~= 'number' or type(y) ~= 'number' then return nil end
        return x, y
    end
    local ix, iy = vec2(lmi)
    local vx, vy = vec2(vel)
    if ix == nil or vx == nil then return nil end
    local ilen = math.sqrt(ix * ix + iy * iy)
    local speed = math.sqrt(vx * vx + vy * vy)
    if ilen < 0.15 or speed > 40 then
        block_hits = 0
        return nil
    end
    block_hits = block_hits + 1
    if block_hits < (CFG.blocked_samples or 4) then return nil end
    block_hits = 0
    if U.clock_ms() - block_last_ms < 5000 then return nil end
    if ui_open() then return nil end
    block_last_ms = U.clock_ms()
    local dot = 1
    local ok, fv = pcall(function() return p:GetActorForwardVector() end)
    if ok and fv ~= nil then
        local flen = math.sqrt(fv.X * fv.X + fv.Y * fv.Y)
        if flen > 0.01 and ilen > 0.01 then
            dot = (ix * fv.X + iy * fv.Y) / (ilen * flen)
        end
    end
    local msg
    if dot > 0.5 then
        msg = L.t('blocked_front')
    elseif dot < -0.5 then
        msg = L.t('blocked_back')
    else
        msg = L.t('blocked_side')
    end
    S.speak(msg)
    U.log('explore: blocked %s', msg)
    return msg
end

-- 给测试和其它模块用：手动标记/清空“没反应”的交互物。
function M.mark_dull(obj, text) mark_dull(obj, text) end
function M.clear_dull() dull = {} end

-- 关注点变化时朗读当前注视物的提示。
local scene_intro_done = false

function M.tick()
    if CFG.explore_tick == false then return end
    -- 标题/菜单/弹窗里也有玩家 Actor，但没有 3D 探索这回事：
    -- 一旦在标题就播了定场句，真正的探索开场就永远不会再念（critic-6 实测过）。
    if Focus().active_class() ~= nil then return end
    if require('modal').visible() then return end
    -- 只在这屏真有“可交互”图标时才算 3D 探索：标题画面也是酒吧场景渲染的，
    -- 光看有没有玩家 Actor / 有没有酒桌会把它当探索（实测每次启动都误播定场句）。
    if not require('ui').is_exploring(require('ui').collect()) then
        -- 离开探索（回标题/进对局/进菜单）就把定场句复位：再进 3D 时要重新报方位。
        scene_intro_done = false
        return
    end
    -- 第一次进入探索时给一句定场：我在哪、附近有多少东西、有哪些键。
    if not scene_intro_done then
        local _, nearby_list = nearby(1200)
        local n = #(nearby_list or {})
        local done = search_done()
        if n > 0 or done then
            scene_intro_done = true
            -- 本存档的搜索阶段可能已经被游戏关掉（bIsWon），这时定场句
            -- 不能再说「附近有 N 个」，要直接说「去桌前按回车」。
            -- 本存档的搜索阶段常常一开始就已经结束（bIsWon），这时不能只说
            -- 「没有可以交互的东西了」，还得把键位说清楚，否则盲人不知道下一步按什么。
            local said = done and (M.table_hint() .. '；' .. L.t('scene_intro_keys'))
                or L.t('scene_intro', n)
            S.speak(said)
            U.log('explore: intro %s', said)
            return said
        end
    end
    local f = M.focused()
    if f == nil then
        last_focus_key = ''
    else
        local key = U.full_name(f.obj) .. '|' .. f.text
        if key ~= last_focus_key then
            last_focus_key = key
            local ptext = ''
            local okp, pt = pcall(function() return prompt_text() end)
            if okp and pt ~= nil then ptext = pt end
            local use_key = ptext ~= '' and 'E' or ((CFG.keys and CFG.keys.interact) or 'T')
            local said = ptext ~= '' and L.t('prompt_use_e', ptext) or L.t('prompt_focus', f.text, use_key)
            S.speak(said)
            U.log('explore: %s', said:sub(1, 160))
            return said
        end
    end
    return M.tick_nearby()
end

-- 给 F10 用的一句话：当前注视物 + 附近数量。
function M.status()
    local f = M.focused()
    if search_done() and f == nil then
        local _, list = nearby((CFG.explore_radius_m or 12) * 100)
        if list == nil or #list == 0 then return M.table_hint() end
    end
    local n = M.remaining()
    local head = f and L.t('focused_on', f.text) or L.t('not_facing')
    local key = (CFG.keys and CFG.keys.scan) or 'P'
    return head .. '；' .. L.t('scan_hint_left', n, key)
end

return M
