-- 空间探索朗读与盲人 3D 导航（真源分级 + 射线避障 + 游戏准星对齐 + 目标引导）。
--
-- 数据真源（均经 KismetDump 蓝图与实机探针确认，不猜逻辑、不模拟键鼠）：
--   * 玩家 Pawn：BP_Player_Search_C（K2_GetActorLocation / GetActorForwardVector / GetVelocity）
--   * 探索子系统：BCS_SearchModeSubsystem（IsCanSearch / CurrentCanSearchCount / MaxSearchCount /
--     bIsWon / bIsEventScene / GetActiveRabbitSpot）
--   * 交互物三态分级（彻底取代旧版 dull 试错黑名单）：
--       0. 不可交互/未激活：bHidden==true、GetActorEnableCollision()~=true（C++ SetCanInteract(false)
--          会关闭碰撞）、bIsInteracted==true、CanAcceptInteractInput()==false；
--       1. 跨房间/当前不可搜：不同楼层（|dZ|>250，如厕所 Z≈-435 vs 酒吧 Z≈96）、
--          魔女房间内外不匹配（bInsideFamRoom）、或探索次数耗尽时消耗次数的奖励点；
--       2. 当前房间此刻真正允许交互的目标：按真实字段标注类型（奖励+金币/兔子/可查看/酒桌凳子/门）；
--       3. 此刻准星已锁定、按 E 立刻触发的唯一对象：直接读游戏技能
--          GA_SearchMode_Player_SearchInteractObject_C 的 Current Intractable Object。
--   * 墙壁与障碍感知：UE 原生只读射线 UKismetSystemLibrary:LineTraceSingle（腰高 Z-15 + 胸高 Z+45
--     双高度取最小值，同时探测低矮吧台/桌子与墙壁/门框），结合位移/速度检测即时报左右可绕行方向。
local M = {}

local U = require('util')
local S = require('speech')
local CFG = require('config')
local L = require('lang')

local FocusMod
local function Focus()
    if FocusMod == nil then FocusMod = require('focus') end
    return FocusMod
end

local TurnMod
local function Turn()
    if TurnMod == nil then TurnMod = require('turn') end
    return TurnMod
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
    Stool = '酒桌凳子',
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
    Stool = 'bar stool',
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
    Stool = 'カウンター席',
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

local DOOR_IDS = {
    BackRoomDoor = true,
    FamRoomDoorInside = true,
    DoorToToilet = true,
    DoorToBar = true,
    BarEntrance = true,
}

local function spot_table()
    local code = L.code()
    if code == 'en' then return SPOT_EN end
    if code == 'ja' then return SPOT_JA end
    return SPOT_ZH
end

local spot_enum = nil
local ksl_cdo = nil

local function is_obj(x)
    if type(x) ~= 'userdata' then return false end
    local ok, v = pcall(function() return x:IsValid() end)
    return ok and v == true
end

local function is_live_obj(x)
    if not is_obj(x) then return false end
    local p = U.safe(function() return U.path_of(x) end, '')
    return p ~= '' and not p:find('Default__', 1, true)
end

local function prop(obj, key)
    if not is_obj(obj) then return nil end
    local ok, v = pcall(function() return obj:GetPropertyValue(key) end)
    if not ok or v == nil then
        ok, v = pcall(function() return obj[key] end)
    end
    if not ok or v == nil then return nil end
    if type(v) == 'userdata' and tostring(v):find('TrivialObject', 1, true) then return nil end
    return v
end

local function ftext(v)
    if v == nil then return '' end
    if type(v) == 'string' then return v end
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
        if arr ~= nil then
            for i = 1, #arr do
                if is_live_obj(arr[i]) then return arr[i] end
            end
        end
    end
    return nil
end

local cached_search_pawn = nil
local cached_search_pawn_at = 0

local function search_pawn()
    if is_live_obj(cached_search_pawn) then return cached_search_pawn end
    local now = U.clock_ms()
    if now - cached_search_pawn_at < 1200 then return nil end
    cached_search_pawn_at = now
    local arr = U.safe(function() return FindAllOf('BP_Player_Search_C') end, nil)
    if arr == nil then
        cached_search_pawn = nil
        return nil
    end
    for i = 1, #arr do
        if is_live_obj(arr[i]) then
            cached_search_pawn = arr[i]
            return cached_search_pawn
        end
    end
    cached_search_pawn = nil
    return nil
end

local function world_loc(obj)
    if not is_obj(obj) then return nil end
    local ok, l = pcall(function() return obj:K2_GetActorLocation() end)
    if ok and l ~= nil then
        local x = U.safe(function() return l.X end, nil)
        local y = U.safe(function() return l.Y end, nil)
        local z = U.safe(function() return l.Z end, nil)
        if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then
            return { X = x, Y = y, Z = z }
        end
    end
    return nil
end

local function control_yaw(p)
    local pc = U.safe(function() return FindFirstOf('BP_PlayerController_MainGame_C') end, nil)
    if is_obj(pc) then
        local r = U.safe(function() return pc:GetControlRotation() end, nil)
        local y = r ~= nil and U.safe(function() return r.Yaw end, nil) or nil
        if type(y) == 'number' then return y end
    end
    if is_obj(p) then
        local f = U.safe(function() return p:GetActorForwardVector() end, nil)
        if f ~= nil then
            local fx = U.safe(function() return f.X end, nil)
            local fy = U.safe(function() return f.Y end, nil)
            if type(fx) == 'number' and type(fy) == 'number' and (fx * fx + fy * fy) > 0.0001 then
                return math.deg(math.atan(fy, fx))
            end
        end
    end
    return 0
end

local function spot_id_raw(actor)
    if not is_obj(actor) then return '' end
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
    return raw:match('::(.+)$') or raw
end

local function spot_name(actor)
    local short = spot_id_raw(actor)
    if short == '' then return '' end
    return spot_table()[short] or short
end

local function action_text(actor)
    local t = clean(ftext(U.safe(function() return actor:GetInteractActionText() end, nil)))
    if t ~= '' then return t end
    return clean(ftext(prop(actor, 'InteractActionText')))
end

local function focus_text(actor)
    return clean(ftext(prop(actor, 'FocusingText')))
end

local function dist_text(d)
    if d < 90 then return L.t('at_feet') end
    return L.t('meters_1', d / 100)
end

local function dist_short(d)
    return L.t('meters_1', math.max(0.1, d / 100))
end

-- ============================================================================
-- 一、探索子系统与游戏准星真源
-- ============================================================================

local function search_subsystem()
    for _, x in ipairs(U.safe(function() return FindAllOf('BCS_SearchModeSubsystem') end, {}) or {}) do
        if is_live_obj(x) then return x end
    end
    return nil
end

local function search_counts(sms)
    sms = sms or search_subsystem()
    if sms == nil then return nil, nil, true, false, false end
    local cur = U.safe(function() return prop(sms, 'CurrentCanSearchCount') end, nil)
    local maxc = U.safe(function() return prop(sms, 'MaxSearchCount') end, nil)
    local can = U.safe(function() return sms:IsCanSearch() end, nil)
    if can == nil then
        can = (type(cur) == 'number' and cur > 0) or (cur == nil)
    end
    local won = prop(sms, 'bIsWon') == true
    local ev = prop(sms, 'bIsEventScene') == true
    return cur, maxc, can == true, won, ev
end

local function search_done()
    local cur, _, can, won = search_counts()
    if can == false then return true end
    if type(cur) == 'number' and cur <= 0 then return true end
    return won == true and can == false
end

function M.search_done() return search_done() end

-- 游戏自己正在锁定的唯一可交互对象（GA_SearchMode_Player_SearchInteractObject_C.Current Intractable Object）。
-- 与玩家按 E 触发的是同一个对象，绝不靠距离猜。
function M.game_target()
    for _, g in ipairs(U.safe(function() return FindAllOf('GA_SearchMode_Player_SearchInteractObject_C') end, {}) or {}) do
        if is_live_obj(g) then
            local cur = prop(g, 'Current Intractable Object')
            if is_live_obj(cur) then return cur end
        end
    end
    return nil
end

-- 屏幕上的交互提示控件文案（「交谈」「查看」等）。
local prompt_cache = { key = '', text = '', t = 0 }

local function prompt_text()
    local root, rp = nil, ''
    for _, w in ipairs(U.safe(function() return FindAllOf('WB_InteractInputButton_C') end, {}) or {}) do
        if is_live_obj(w) and U.safe(function() return w:IsVisible() end, false) == true then
            root, rp = w, U.path_of(w)
            break
        end
    end
    if root == nil then
        prompt_cache.key, prompt_cache.text = '', ''
        return ''
    end
    if prompt_cache.key == rp and prompt_cache.text ~= ''
        and U.clock_ms() - (prompt_cache.t or 0) < 3000 then
        return prompt_cache.text
    end
    local parts = {}
    for _, t in ipairs(U.safe(function() return FindAllOf('TextBlock') end, {}) or {}) do
        local tp = U.safe(function() return U.path_of(t) end, '')
        if tp ~= '' and #tp > #rp and tp:sub(1, #rp) == rp then
            local tail = tp:sub(#rp + 1)
            if not tail:find('KeyGlyph', 1, true) then
                local s = clean(U.safe(function() return U.text_of(t) end, ''))
                if s ~= '' and not U.is_placeholder(s) then parts[#parts + 1] = s end
            end
        end
    end
    prompt_cache.key = rp
    prompt_cache.t = U.clock_ms()
    prompt_cache.text = table.concat(parts, '，')
    return prompt_cache.text
end

-- 判定玩家当前是否在魔女房间内（与酒吧主厅/厕所严格分区，避免隔墙误报）。
-- 实机坐标：酒吧主厅 Z≈96、X>-265；魔女房间入口内侧 (-279,-332) / 室内 (-320..-763,-355..-446)；厕所 Z≈-435..-535。
local function player_in_fam_room(ploc)
    if ploc == nil then return false end
    return ploc.Z >= -200 and ploc.X < -265 and ploc.Y < -310
end

local function table_actor()
    local a = U.safe(function() return FindFirstOf('BP_DrinkBoard_C') end, nil)
    if is_live_obj(a) then return a end
    return nil
end

-- ============================================================================
-- 二、交互物三态真源分级（彻底替代 dull 试错黑名单）
-- ============================================================================

local function actor_semantic_tag(o, raw_id)
    local cls = U.class_name(o) or ''
    if cls:find('Rabbit', 1, true) then
        return 'rabbit', L.t('kind_rabbit')
    end
    if raw_id == 'Stool' then
        return 'seat', L.t('kind_seat')
    end
    if DOOR_IDS[raw_id] then
        return 'door', L.t('kind_door')
    end
    local hint = prop(o, 'bHintOutlineActive') == true
    local data = prop(o, 'InteractPointData')
    local spend = data ~= nil and U.safe(function() return data.bIsSpendSearchCost end, false) == true
    local coin = data ~= nil and U.safe(function() return data.RequiredCoin end, 0) or 0
    if spend or coin > 0 then
        if coin > 0 then
            return 'soul', L.t('kind_reward_coin', coin)
        end
        return 'soul', L.t('kind_reward')
    end
    if hint then
        return 'clue', L.t('kind_clue')
    end
    return 'other', ''
end

local function describe_actor_label(o, include_kind)
    local raw_id = spot_id_raw(o)
    local label = focus_text(o)
    local name = spot_name(o)
    local base = label ~= '' and label or (name ~= '' and name or (U.class_name(o) or L.t('unknown_object')))
    local kind, tag = actor_semantic_tag(o, raw_id)
    if include_kind and tag ~= '' then
        return base .. '（' .. tag .. '）', kind, base
    end
    return base, kind, base
end

-- 严格三态分类：
--   'none'        = 不可交互/隐藏/碰撞已关闭（SetCanInteract(false)）/已交互
--   'other_floor' = 另一层空间（厕所 vs 酒吧）
--   'fam_room'    = 在魔女房间内/外另一侧（需经门进入）
--   'locked'      = 探索次数用完或剧情锁定，当前不允许交互
--   'active'      = 当前房间内、此刻真正允许交互
local function classify_object(o, ploc, sms, in_fam)
    if not is_live_obj(o) then return 'none' end
    if prop(o, 'bHidden') == true then return 'none' end
    if U.safe(function() return o:IsHidden() end, false) == true then return 'none' end
    if U.safe(function() return o:GetActorEnableCollision() end, false) ~= true then return 'none' end
    if prop(o, 'bIsInteracted') == true then return 'none' end
    local accept = U.safe(function() return o:CanAcceptInteractInput() end, true)
    if accept == false then return 'none' end

    local loc = world_loc(o)
    if loc == nil then return 'none' end
    if ploc ~= nil and math.abs(loc.Z - ploc.Z) > 250 then
        return 'other_floor'
    end

    local inside_fam = prop(o, 'bInsideFamRoom') == true
    if ploc ~= nil and inside_fam ~= in_fam then
        return 'fam_room'
    end

    local _, _, can_search, _, is_event = search_counts(sms)
    if is_event then return 'locked' end
    if not can_search then
        local data = prop(o, 'InteractPointData')
        local spend = data ~= nil and U.safe(function() return data.bIsSpendSearchCost end, false) == true
        if spend then return 'locked' end
    end

    return 'active', loc
end

-- 方向工具：返回 { 钟点方向文案, 方向键, 有符号偏角(-180..180) }
local function describe_dir(p, obj_or_loc)
    local pl = world_loc(p)
    local tl = (type(obj_or_loc) == 'table' and obj_or_loc.X ~= nil) and obj_or_loc or world_loc(obj_or_loc)
    if pl == nil or tl == nil then return '', nil, 0 end
    local dx, dy = tl.X - pl.X, tl.Y - pl.Y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 25 then return L.t('under'), 'under', 0 end
    local yaw = control_yaw(p)
    local target_ang = math.deg(math.atan(dy, dx))
    -- rel > 0 表示目标在右侧（顺时针），rel < 0 表示在左侧（逆时针）
    local rel = ((target_ang - yaw + 540) % 360) - 180
    local hour = math.floor(rel / 30 + 0.5) % 12
    if hour == 0 then hour = 12 end
    local ang = math.abs(rel)
    local right = rel > 0
    local key = 'front'
    if ang <= 22.5 then key = 'front'
    elseif ang <= 67.5 then key = right and 'front_right' or 'front_left'
    elseif ang <= 112.5 then key = right and 'right' or 'left'
    elseif ang <= 157.5 then key = right and 'back_right' or 'back_left'
    else key = 'back' end
    return L.t('clock_dir', hour), key, rel
end

-- 收集当前房间内所有真正允许交互的对象（以及魔女房间内额外数量）。
local function collect_targets(radius_cm)
    local p = pawn()
    if p == nil then return nil, nil, 0, 0 end
    local pl = world_loc(p)
    if pl == nil then return nil, nil, 0, 0 end
    local sms = search_subsystem()
    local in_fam = player_in_fam_room(pl)
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil)
    if arr == nil then return p, {}, 0, 0 end

    local out = {}
    local fam_extra = 0
    local locked_count = 0
    local max_cm = radius_cm or ((CFG.explore_radius_m or 14) * 100)

    for i = 1, #arr do
        local o = arr[i]
        local state, loc = classify_object(o, pl, sms, in_fam)
        if state == 'fam_room' and not in_fam then
            fam_extra = fam_extra + 1
        elseif state == 'locked' then
            locked_count = locked_count + 1
        elseif state == 'active' and loc ~= nil then
            local dx, dy, dz = loc.X - pl.X, loc.Y - pl.Y, loc.Z - pl.Z
            local d = math.sqrt(dx * dx + dy * dy + dz * dz)
            if d <= max_cm then
                local text, kind, short_name = describe_actor_label(o, true)
                local dir, dir_key, rel = describe_dir(p, loc)
                out[#out + 1] = {
                    obj = o,
                    loc = loc,
                    text = text,
                    short_name = short_name,
                    kind = kind,
                    dist = d,
                    dir = dir,
                    dir_key = dir_key,
                    rel = rel,
                    action = action_text(o),
                }
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return p, out, fam_extra, locked_count
end

-- ============================================================================
-- 三、原生射线墙壁/障碍感知器（只读 LineTraceSingle，零模拟输入）
-- ============================================================================

local function get_ksl()
    if is_obj(ksl_cdo) then return ksl_cdo end
    ksl_cdo = U.safe(function() return StaticFindObject('/Script/Engine.Default__KismetSystemLibrary') end, nil)
    return is_obj(ksl_cdo) and ksl_cdo or nil
end

-- 射线忽略列表：排除玩家自身以及可交互物的不可见交互触发盒（Box），
-- 避免把交互物自身的触发盒误报成 0.1 米贴脸墙壁，只测真正挡路的实体墙/吧台/家具。
local function ray_ignore_actors(p)
    local ig = { p }
    local arr = U.safe(function() return FindAllOf('BCS_InteractObject') end, nil)
    if arr ~= nil then
        for i = 1, #arr do
            if is_live_obj(arr[i]) then ig[#ig + 1] = arr[i] end
        end
    end
    return ig
end

-- 沿指定世界偏航角发射双高度射线（腰高 Z-15 测桌椅吧台，胸高 Z+45 测墙壁门框），返回最近障碍距离（cm）。
-- 无碰撞返回 max_cm + 1（表示该方向畅通）。
local function ray_clearance(p, pl, world_yaw_deg, max_cm, ignore_list)
    local ksl = get_ksl()
    if ksl == nil or p == nil or pl == nil then return nil end
    local ig = ignore_list or ray_ignore_actors(p)
    local rad = math.rad(world_yaw_deg)
    local ux, uy = math.cos(rad), math.sin(rad)
    local best = max_cm + 1
    for _, dz in ipairs({ -15, 45 }) do
        local sx, sy, sz = pl.X, pl.Y, pl.Z + dz
        local ex, ey, ez = sx + ux * max_cm, sy + uy * max_cm, sz
        local hit = {}
        local ok, res = pcall(function()
            return ksl:LineTraceSingle(
                p,
                { X = sx, Y = sy, Z = sz },
                { X = ex, Y = ey, Z = ez },
                0,     -- Visibility
                false,
                ig,
                0,     -- EDrawDebugTrace::None
                hit,
                true,
                { R = 1, G = 0, B = 0, A = 1 },
                { R = 0, G = 1, B = 0, A = 1 },
                0.0
            )
        end)
        if ok and res == true then
            local hd = U.safe(function() return hit.Distance end, nil)
            if type(hd) == 'number' and hd >= 25 and hd < best then
                best = hd
            end
        end
    end
    return best
end

-- 5 方向障碍扫描：正前、左前(-35°)、右前(+35°)、正左(-85°)、正右(+85°)。
function M.sense_obstacles(max_cm)
    local p = pawn()
    if p == nil then return nil end
    local pl = world_loc(p)
    if pl == nil then return nil end
    local yaw = control_yaw(p)
    local range = max_cm or 360
    local ig = ray_ignore_actors(p)
    local front = ray_clearance(p, pl, yaw, range, ig)
    if front == nil then return nil end
    local fl = ray_clearance(p, pl, yaw - 35, range, ig) or (range + 1)
    local fr = ray_clearance(p, pl, yaw + 35, range, ig) or (range + 1)
    local left = ray_clearance(p, pl, yaw - 85, range, ig) or (range + 1)
    local right = ray_clearance(p, pl, yaw + 85, range, ig) or (range + 1)
    return {
        range = range,
        front = front,
        fl = fl,
        fr = fr,
        left = left,
        right = right,
        left_best = math.max(fl, left),
        right_best = math.max(fr, right),
    }
end

function M.escape_hint(obs)
    if obs == nil then return L.t('explore_escape_both') end
    local lb = obs.left_best or 0
    local rb = obs.right_best or 0
    local ok_l = lb >= 120
    local ok_r = rb >= 120
    if ok_r and (not ok_l or rb > lb + 35) then
        return L.t('explore_escape_right')
    elseif ok_l and (not ok_r or lb > rb + 35) then
        return L.t('explore_escape_left')
    elseif ok_l and ok_r then
        return L.t('explore_escape_both')
    end
    return L.t('explore_escape_back')
end

-- ============================================================================
-- 四、锁定导航目标（nav_target）与按键操作（F / T / K / P / U / J-L 联动）
-- ============================================================================

local nav_target = nil
local cycle_index = 0
local beacon_on = false
local last_beacon_ms = 0
local last_bump_sfx_ms = 0
local last_game_target_path = ''
local last_lock_ready_path = ''
local last_lock_ready_ms = 0
local last_guide_ms = 0
local last_guide_dist = nil
local last_guide_hour = nil
local last_wall_warn_ms = 0
local wall_warn_armed = true

local function nav_target_alive()
    if nav_target == nil then return nil end
    local p = pawn()
    if p == nil then return nil end
    local pl = world_loc(p)
    if pl == nil then return nil end
    local state, loc = classify_object(nav_target, pl, search_subsystem(), player_in_fam_room(pl))
    if state ~= 'active' or loc == nil then
        nav_target = nil
        return nil
    end
    local dx, dy, dz = loc.X - pl.X, loc.Y - pl.Y, loc.Z - pl.Z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local dir, dir_key, rel = describe_dir(p, loc)
    local text, kind, short_name = describe_actor_label(nav_target, false)
    return {
        obj = nav_target,
        loc = loc,
        dist = d,
        dir = dir,
        dir_key = dir_key,
        rel = rel,
        text = text,
        short_name = short_name,
        kind = kind,
    }
end

function M.nav_target_info()
    return nav_target_alive()
end

-- [ / ] 键：在当前房间可交互目标列表中线性前后浏览，只报目标名、方位与距离，不强行转动视角。
function M.browse_target(dir)
    local p, list, fam_extra = collect_targets(2200)
    if p == nil then return nil end
    if list == nil or #list == 0 then
        local msg = M.table_hint()
        if fam_extra and fam_extra > 0 then
            msg = msg .. '；' .. L.t('explore_fam_extra', fam_extra)
        end
        S.speak(msg, 'ui')
        return nil
    end
    local step = (dir ~= nil and dir < 0) and -1 or 1
    if cycle_index < 1 or cycle_index > #list then
        cycle_index = (step > 0) and 1 or #list
    else
        cycle_index = ((cycle_index - 1 + step) % #list) + 1
    end
    local it = list[cycle_index]
    nav_target = it.obj
    last_guide_ms = 0
    last_guide_dist = nil
    last_guide_hour = nil
    S.sfx('tick')
    local pos
    if it.dir_key == 'under' then
        pos = L.t('at_feet')
    else
        local d = it.dir ~= '' and (it.dir .. ' ') or ''
        pos = d .. dist_text(it.dist)
    end
    local msg = L.t('explore_browse_item', it.text, pos)
    S.speak(msg, 'ui')
    U.log('explore: browse %d/%d %s', cycle_index, #list, msg)
    return it
end

-- \ 键：开关对当前选中目标的立体声音频信标（左/右声道声像 + 距离脉冲频率 + 前/后音色区分）。
function M.toggle_beacon()
    if beacon_on then
        beacon_on = false
        S.speak(L.t('explore_beacon_off'), 'ui')
        U.log('explore: beacon off')
        return false
    end
    local nt = nav_target_alive()
    if nt == nil then
        local p, list = collect_targets(2200)
        if p == nil or list == nil or #list == 0 then
            S.speak(L.t('explore_beacon_none'), 'ui')
            return false
        end
        cycle_index = 1
        nav_target = list[1].obj
        nt = nav_target_alive()
        if nt == nil then
            S.speak(L.t('explore_beacon_none'), 'ui')
            return false
        end
    end
    beacon_on = true
    last_beacon_ms = 0
    local msg = L.t('explore_beacon_on', nt.short_name)
    S.speak(msg, 'ui')
    U.log('explore: beacon on -> %s', nt.short_name)
    return true
end

function M.beacon_active()
    return beacon_on
end

-- 兼容接口：保留但不再用 StartFocus 跟游戏射线打架。
function M.focus_object(obj)
    if not is_live_obj(obj) then return false end
    nav_target = obj
    Turn().face_actor(obj)
    return true
end

function M.focused()
    local cur = M.game_target()
    if cur ~= nil then
        local text, _, name = describe_actor_label(cur, false)
        return { obj = cur, text = text, name = name, action = action_text(cur) }
    end
    return nil
end

function M.remaining()
    local _, list = collect_targets()
    if list ~= nil then return #list end
    return 0
end

local function search_count_phrase(sms)
    local cur, maxc, can = search_counts(sms)
    if not can or (type(cur) == 'number' and cur <= 0) then
        return L.t('explore_search_zero')
    end
    if type(cur) == 'number' and type(maxc) == 'number' and maxc > 0 then
        return L.t('explore_search_left', cur, maxc)
    end
    return ''
end

function M.table_hint()
    local pt = prompt_text()
    local tail = nil
    local p = pawn()
    local b = table_actor()
    if p ~= nil and b ~= nil then
        local pl, bl = world_loc(p), world_loc(b)
        if pl ~= nil and bl ~= nil then
            local dx, dy = bl.X - pl.X, bl.Y - pl.Y
            local d = math.sqrt(dx * dx + dy * dy)
            local dir, dir_key = describe_dir(p, bl)
            if dir_key == 'under' or d < 120 then
                tail = L.t('explore_end_none_here')
            else
                tail = L.t('explore_end_none', dir, dist_text(d))
            end
        end
    end
    if tail == nil then tail = L.t('explore_end_none_hint') end
    if pt ~= '' then
        return L.t('explore_end_prompt', pt) .. '；' .. tail
    end
    return tail
end

-- F 键：在当前房间真正允许交互的目标间循环锁定，并自动转向面对它 + 报告前方障碍与绕行建议。
function M.focus_nearest(max_deg, max_m)
    local radius_cm = (max_m or CFG.explore_radius_m or 14) * 100
    local cap = CFG.focus_max_items or 10
    local p, list, fam_extra = collect_targets(radius_cm)
    if p == nil then
        S.speak(L.t('not_walkable'))
        return nil
    end
    if list == nil or #list == 0 then
        local msg = L.t('focus_none')
        if fam_extra > 0 then
            msg = msg .. '；' .. L.t('explore_fam_extra', fam_extra)
        end
        S.speak(msg)
        return nil
    end
    if #list > cap then
        local trimmed = {}
        for i = 1, cap do trimmed[i] = list[i] end
        list = trimmed
    end
    cycle_index = cycle_index % #list + 1
    local it = list[cycle_index]
    nav_target = it.obj
    last_guide_ms = U.clock_ms()
    last_guide_dist = it.dist
    last_guide_hour = it.dir

    -- 用引擎 ControlRotation 面向目标（不是模拟鼠标）
    Turn().face_actor(it.obj)

    local where = it.dir_key == 'under' and L.t('at_feet') or dist_text(it.dist)
    local head = L.t('explore_lock_cycle', cycle_index, #list, it.text, where)

    -- 立刻用射线检测面向目标后的路径是否畅通
    local obs = M.sense_obstacles(350)
    local nav_note = ''
    if obs ~= nil then
        local need_clear = math.min(math.max(it.dist - 55, 70), 180)
        if obs.front < need_clear then
            nav_note = '；' .. L.t('explore_faced_obs', dist_short(obs.front), M.escape_hint(obs))
        else
            nav_note = '；' .. L.t('explore_faced_clear')
        end
    end

    local msg = head .. nav_note
    S.speak(msg, 'ui')
    U.log('focus: lock %s', msg)
    return it
end

-- T 键：与游戏准星此刻锁定的对象交互（与 E 同源调用 Interacted()）；未对准时不瞎点，直接播报锁定目标方向。
function M.interact()
    local cur = M.game_target()
    if cur ~= nil then
        local text = describe_actor_label(cur, false)
        local ok = pcall(function() cur:Interacted() end)
        U.log('interact: game_target %s ok=%s', text, tostring(ok))
        if not ok then
            S.speak(L.t('interact_fail', text), 'ui')
            return false
        end
        S.speak(L.t('interact_ok', text), 'ui')
        return true
    end
    local pt = prompt_text()
    if pt ~= '' then
        S.speak(L.t('prompt_use_e', pt), 'ui')
        return nil
    end
    local nt = nav_target_alive()
    if nt ~= nil then
        local where_dir = nt.dir_key == 'under' and L.t('at_feet') or nt.dir
        S.speak(L.t('explore_interact_far', nt.short_name, where_dir, dist_text(nt.dist)), 'ui')
        return nil
    end
    if search_done() then
        S.speak(M.table_hint(), 'ui')
        return nil
    end
    S.speak(L.t('explore_interact_no_target'), 'ui')
    return nil
end

-- P 键：扫描当前房间所有真正允许交互的目标（含剩余探索次数 + 类型标签 + 魔女房间外置说明）。
function M.scan()
    local radius = (CFG.explore_radius_m or 14) * 100
    local p, list, fam_extra = collect_targets(radius)
    if p == nil then
        S.speak(L.t('not_walkable'))
        return nil
    end
    local parts = {}
    local cnt_str = search_count_phrase()
    if cnt_str ~= '' then parts[#parts + 1] = cnt_str end

    if list == nil or #list == 0 then
        parts[#parts + 1] = M.table_hint()
        if fam_extra > 0 then parts[#parts + 1] = L.t('explore_fam_extra', fam_extra) end
        local hint = table.concat(parts, '；')
        S.speak(hint, 'ui')
        U.log('explore: scan (empty) %s', hint)
        return hint
    end

    local items_s = {}
    for i = 1, math.min(#list, 8) do
        local it = list[i]
        if it.dir_key == 'under' then
            items_s[#items_s + 1] = L.t('at_feet') .. '，' .. it.text
        else
            local dir = it.dir ~= '' and (it.dir .. ' ') or ''
            items_s[#items_s + 1] = dir .. dist_text(it.dist) .. '，' .. it.text
        end
    end
    parts[#parts + 1] = L.t('scan_head', #list) .. table.concat(items_s, '；')
    if fam_extra > 0 then
        parts[#parts + 1] = L.t('explore_fam_extra', fam_extra)
    end
    local text = table.concat(parts, '；')
    S.speak(text, 'ui')
    U.log('explore: scan %s', text:sub(1, 240))
    return text
end

-- 正前方锥形范围内最近的真正可交互物。
function M.ahead(max_deg, max_m)
    local p, list = collect_targets((max_m or 10) * 100)
    if p == nil or list == nil then return nil end
    local deg = max_deg or 35
    for i = 1, #list do
        local it = list[i]
        if math.abs(it.rel) <= deg then
            return it
        end
    end
    return nil
end

-- K 键：盲人探路（前/左/右射线测障 + 锁定目标指引 + 正前最近可交互物）。
function M.ahead_text(max_deg, max_m)
    local p = pawn()
    if p == nil then return nil end
    local parts = {}

    local obs = M.sense_obstacles(400)
    if obs ~= nil then
        local function fmt_clear(d)
            if d > obs.range then return L.t('explore_open') end
            return dist_short(d)
        end
        parts[#parts + 1] = L.t('explore_k_clearance', fmt_clear(obs.front), fmt_clear(obs.left_best), fmt_clear(obs.right_best))
        if obs.front < 100 then
            parts[#parts + 1] = M.escape_hint(obs)
        end
    end

    local cur = M.game_target()
    if cur ~= nil then
        local name = describe_actor_label(cur, false)
        parts[#parts + 1] = L.t('explore_locked_ready', name)
    else
        local nt = nav_target_alive()
        if nt ~= nil then
            if math.abs(nt.rel) <= 20 then
                parts[#parts + 1] = L.t('explore_guide_aligned', nt.short_name, dist_text(nt.dist))
            else
                parts[#parts + 1] = L.t('explore_guide_target', nt.short_name, nt.dir, dist_text(nt.dist))
            end
        end
        local a = M.ahead(max_deg or 35, max_m or 8)
        if a ~= nil and (nt == nil or a.obj ~= nt.obj) then
            local dt = dist_text(a.dist)
            if dt == L.t('at_feet') then
                parts[#parts + 1] = L.t('ahead_here', a.text)
            else
                parts[#parts + 1] = L.t('ahead', dt, a.text)
            end
        elseif a == nil and nt == nil and obs == nil then
            parts[#parts + 1] = L.t('ahead_none', max_m or 8)
        end
    end

    return table.concat(parts, '；')
end

-- 供 turn.lua 在 J/L 短按转身 15° 后追加简短空间提示（是否对准目标 / 前方是否有墙 / 前方物件）。
-- yaw_delta 为本次 AddYawInput 预计叠加的偏航角（同帧内 ControlRotation 尚未更新）。
function M.turn_cue(yaw_delta)
    local p = pawn()
    if p == nil then return '' end
    local pieces = {}

    local cur = M.game_target()
    if cur ~= nil then
        return '；' .. L.t('explore_locked_ready', describe_actor_label(cur, false))
    end

    local pl = world_loc(p)
    local yaw = control_yaw(p) + (yaw_delta or 0)
    local front = pl ~= nil and ray_clearance(p, pl, yaw, 250) or nil

    local nt = nav_target_alive()
    if nt ~= nil and pl ~= nil then
        local dx, dy = nt.loc.X - pl.X, nt.loc.Y - pl.Y
        local tang = math.deg(math.atan(dy, dx))
        local rel = ((tang - yaw + 540) % 360) - 180
        if math.abs(rel) <= 20 then
            pieces[#pieces + 1] = L.t('explore_guide_aligned', nt.short_name, dist_text(nt.dist))
            if front ~= nil and front < 90 then
                pieces[#pieces + 1] = L.t('explore_obs_wall', dist_short(front))
            elseif front ~= nil and front >= 130 then
                pieces[#pieces + 1] = L.t('explore_obs_clear')
            end
            return '；' .. table.concat(pieces, '，')
        end
    end

    if front ~= nil and front < 85 then
        pieces[#pieces + 1] = L.t('explore_obs_wall', dist_short(front))
    end
    local _, list = collect_targets(600)
    if list ~= nil and pl ~= nil then
        for i = 1, #list do
            local it = list[i]
            local dx, dy = it.loc.X - pl.X, it.loc.Y - pl.Y
            local tang = math.deg(math.atan(dy, dx))
            local rel = ((tang - yaw + 540) % 360) - 180
            if math.abs(rel) <= 25 then
                pieces[#pieces + 1] = L.t('ahead', dist_text(it.dist), it.text)
                break
            end
        end
    end
    if #pieces == 0 then return '' end
    return '；' .. table.concat(pieces, '；')
end

-- ============================================================================
-- 五、走近提醒 + 高频避障与导航引导循环（tick_fast 120ms / tick 慢循环）
-- ============================================================================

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
    local p, list = collect_targets((CFG.explore_near_m or 2.8) * 100)
    if p == nil or list == nil then return nil end
    local seen = {}
    local fresh = nil
    for i = 1, #list do
        local it = list[i]
        local key = U.path_of(it.obj)
        seen[key] = true
        if not near_announced[key] then
            near_announced[key] = true
            if fresh == nil then fresh = it end
        end
    end
    local first = not near_primed
    near_primed = true
    for key in pairs(near_announced) do
        if not seen[key] then near_announced[key] = nil end
    end
    if fresh == nil or first then return nil end
    -- 若已有游戏准星锁定，不抢话
    if M.game_target() ~= nil then return nil end
    local msg = near_phrase(fresh)
    S.speak(msg, 'ambient')
    U.log('explore: near %s', msg)
    return msg
end

function M.reset_nearby()
    near_announced = {}
    near_primed = false
    nav_target = nil
    beacon_on = false
    last_game_target_path = ''
end

-- 兼容保留：不再使用试错拉黑机制
function M.mark_dull() end
function M.clear_dull() end

local function ui_blocking_explore()
    if require('modal').visible() then return true end
    local cls = Focus().active_class and Focus().active_class() or nil
    if cls ~= nil and cls ~= '' then return true end
    return false
end

local cached_exploring = false
local cached_exploring_ms = 0

local function in_explore_fast()
    local now = U.clock_ms()
    if now - cached_exploring_ms < 450 then
        return cached_exploring
    end
    cached_exploring_ms = now
    if ui_blocking_explore() then
        cached_exploring = false
        return false
    end
    local p = search_pawn()
    if p == nil then
        cached_exploring = false
        return false
    end
    -- 正在与交互物对话/选择奖励期间（CurrentInteractingObject 非空）暂停 3D 探索快循环，
    -- 防止「已对准 X，按 E 查看」把刚弹出的灵魂开场台词掐断。
    local sms = search_subsystem()
    if sms ~= nil and is_live_obj(prop(sms, 'CurrentInteractingObject')) then
        cached_exploring = false
        return false
    end
    -- 直接以活体探索 Pawn + 无前景 UI + 无交互占用判定，避免每 450ms 全量扫描 FindAllOf('TextBlock') 引起卡顿。
    cached_exploring = true
    return true
end

-- 供 main.lua 做按键场景作用域隔离：仅在真正 3D 探索且无弹窗/菜单/交互对话时返回 true。
function M.in_explore()
    return in_explore_fast()
end

-- 低延迟撞墙/避障检测状态
local block_hits = 0
local block_last_ms = 0
local prev_pos = nil

local function vec2(v)
    if v == nil then return nil end
    local x = U.safe(function() return v.X end, nil)
    local y = U.safe(function() return v.Y end, nil)
    if type(x) ~= 'number' or type(y) ~= 'number' then return nil end
    return x, y
end

-- 高频快循环（约 120ms，由 main.lua fast_tick 调用）：
--   1) 游戏准星锁定变化 → 即刻播报「已对准 X，按 E 交互」
--   2) 低延迟撞墙/阻挡检测（~240ms 即出声）+ 5 方向射线给出左/右绕行建议
--   3) 向前逼近障碍预警（<85cm 提前提醒，避免撞上去才反应）
--   4) 锁定目标的行进纠偏引导
function M.tick_fast()
    if CFG.explore_tick == false then return nil end
    if not in_explore_fast() then
        block_hits = 0
        prev_pos = nil
        last_game_target_path = ''
        beacon_on = false
        return nil
    end
    local p = search_pawn()
    if p == nil then return nil end
    local now = U.clock_ms()

    -- 1. 游戏准星锁定真源（Tier 3）：同一目标 2.5 秒内防准星抖动连报
    local cur = M.game_target()
    local cur_path = cur ~= nil and U.path_of(cur) or ''
    if cur_path ~= last_game_target_path then
        last_game_target_path = cur_path
        if cur ~= nil then
            if cur_path == last_lock_ready_path and (now - last_lock_ready_ms) < 2500 then
                return nil
            end
            local name = describe_actor_label(cur, false)
            local act = action_text(cur)
            if act == '' then act = prompt_text() end
            local msg = act ~= '' and L.t('explore_locked_ready_act', name, act) or L.t('explore_locked_ready', name)
            S.speak(msg, 'ui')
            U.log('explore: lock_ready %s', msg)
            last_lock_ready_path = cur_path
            last_lock_ready_ms = now
            -- 锁定到目标后顺便清空已达成的导航引导计时
            if nav_target == cur then last_guide_ms = now end
            return msg
        end
    end

    -- 2. 撞墙与接近障碍感知
    if CFG.blocked_tick ~= false then
        local pl = world_loc(p)
        local ix, iy = vec2(U.safe(function() return p:GetLastMovementInputVector() end, nil))
        local vx, vy = vec2(U.safe(function() return p:GetVelocity() end, nil))
        local ilen = (ix ~= nil) and math.sqrt(ix * ix + iy * iy) or 0
        local speed = (vx ~= nil) and math.sqrt(vx * vx + vy * vy) or 0
        local moved = 999
        if pl ~= nil and prev_pos ~= nil then
            local mdx, mdy = pl.X - prev_pos.X, pl.Y - prev_pos.Y
            moved = math.sqrt(mdx * mdx + mdy * mdy)
        end
        prev_pos = pl

        local yaw = control_yaw(p)
        local fx, fy = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
        local input_forward = (ilen > 0.15) and ((ix * fx + iy * fy) / ilen) or 0

        local fdist = (pl ~= nil and (ilen >= 0.1 or speed >= 20)) and ray_clearance(p, pl, yaw, 200) or nil
        local pushing_wall = (ilen >= 0.1 and input_forward > 0.35 and fdist ~= nil and fdist < 62)
        local stalled = (ilen >= 0.1 and (speed < 45 or moved < 6))

        if stalled or pushing_wall then
            block_hits = block_hits + 1
            -- 首次受阻或贴墙前推/斜向蹭墙即刻播报清晰撞墙闷响（450ms 间隔），确保一撞就有触觉反馈。
            if block_hits >= 1 and (now - last_bump_sfx_ms) >= 450 and (now - last_lock_ready_ms) >= 900 then
                last_bump_sfx_ms = now
                S.sfx('bump')
            end
            -- 持续顶墙 3 拍以上再给一次简短绕行语音，避免撞墙时反复念长句。
            if block_hits >= 3 and (now - block_last_ms) >= 2600 and (now - last_lock_ready_ms) >= 1800 then
                block_hits = 0
                block_last_ms = now
                local obs = M.sense_obstacles(350)
                local msg
                if input_forward < -0.5 then
                    msg = L.t('blocked_back')
                elseif cur ~= nil then
                    -- 已对准目标仍往前顶：提醒直接交互，同时给绕行方向
                    local name = describe_actor_label(cur, false)
                    msg = L.t('explore_locked_ready', name) .. '；' .. M.escape_hint(obs)
                elseif obs ~= nil then
                    msg = L.t('explore_blocked_escape', M.escape_hint(obs))
                elseif input_forward > 0.5 then
                    msg = L.t('blocked_front')
                else
                    msg = L.t('blocked_side')
                end
                S.speak(msg, 'ui')
                U.log('explore: blocked %s', msg)
                return msg
            end
        else
            block_hits = 0
            -- 正在向前行走时贴近障碍（< 90cm）提前给方向性近障轻响
            if fdist ~= nil and speed >= 30 and input_forward > 0.4 then
                if fdist > 120 then
                    wall_warn_armed = true
                elseif fdist < 90 and wall_warn_armed and (now - last_wall_warn_ms) >= 1200 and cur == nil then
                    wall_warn_armed = false
                    last_wall_warn_ms = now
                    local obs = M.sense_obstacles(350)
                    local wpan = 0.0
                    if obs ~= nil then
                        if (obs.left_best or 0) > (obs.right_best or 0) + 40 then wpan = 0.55
                        elseif (obs.right_best or 0) > (obs.left_best or 0) + 40 then wpan = -0.55 end
                    end
                    S.sfx('wall', string.format('%.2f', wpan))
                    U.log('explore: wall_sfx dist=%.0fcm pan=%.2f', fdist, wpan)
                end
            end
        end

        -- 3. 立体声音频信标（\ 开关）：按目标相对方位与距离发出立体声脉冲，抵达准星时自动关闭。
        if beacon_on then
            local nt = nav_target_alive()
            if nt == nil then
                beacon_on = false
                S.speak(L.t('explore_beacon_lost'), 'ambient')
            elseif cur ~= nil and cur == nt.obj then
                beacon_on = false
                S.sfx('beacon', '0.00', '0.50', 1, 1)
                U.log('explore: beacon arrived -> %s', nt.short_name)
            else
                local dist_m = (nt.dist or 300) / 100.0
                local rel = nt.rel or 0
                local abs_rel = math.abs(rel)
                local aligned = (abs_rel <= 15) and 1 or 0
                local front = (abs_rel <= 90) and 1 or 0
                local pan = math.sin(math.rad(rel))
                local interval = math.floor(math.max(320, math.min(850, 260 + dist_m * 65)))
                if aligned == 1 then interval = math.floor(interval * 0.8) end
                if (now - last_beacon_ms) >= interval then
                    last_beacon_ms = now
                    S.sfx('beacon', string.format('%.2f', pan), string.format('%.2f', dist_m), front, aligned)
                end
            end
        end

        -- 4. 锁定目标行进引导（信标关闭时才走温和文字纠偏，避免与信标叠音）
        if not beacon_on and cur == nil and speed >= 30 then
            local nt = nav_target_alive()
            if nt ~= nil then
                local dist_changed = last_guide_dist == nil or math.abs(nt.dist - last_guide_dist) >= 100
                local dir_changed = last_guide_hour ~= nil and nt.dir ~= last_guide_hour
                local due = (now - last_guide_ms) >= 2000 and (dist_changed or dir_changed)
                local periodic = (now - last_guide_ms) >= 3500
                if due or periodic then
                    last_guide_ms = now
                    last_guide_dist = nt.dist
                    last_guide_hour = nt.dir
                    local msg
                    if math.abs(nt.rel) <= 20 then
                        msg = L.t('explore_guide_aligned', nt.short_name, dist_text(nt.dist))
                    else
                        msg = L.t('explore_guide_target', nt.short_name, nt.dir, dist_text(nt.dist))
                    end
                    S.speak(msg, 'ambient')
                    U.log('explore: guide %s', msg)
                    return msg
                end
            end
        end
    end
    return nil
end

-- 保留兼容入口（已由 tick_fast 低延迟接管，避免 500ms 重复检测）
function M.tick_blocked()
    return nil
end

local scene_intro_done = false

function M.tick()
    if CFG.explore_tick == false then return end
    if ui_blocking_explore() then return end
    if not require('ui').is_exploring(require('ui').collect()) then
        scene_intro_done = false
        nav_target = nil
        last_game_target_path = ''
        return
    end
    if not scene_intro_done then
        local _, list, fam_extra = collect_targets()
        local n = #(list or {})
        local done = search_done()
        if n > 0 or done or fam_extra > 0 then
            scene_intro_done = true
            local cnt_str = search_count_phrase()
            if cnt_str == '' then cnt_str = L.t('explore_search_zero') end
            local said = L.t('explore_intro_v2', cnt_str, n)
            if fam_extra > 0 then
                said = said .. '；' .. L.t('explore_fam_extra', fam_extra)
            end
            S.speak(said, 'phase')
            U.log('explore: intro %s', said)
            return said
        end
    end
    return M.tick_nearby()
end

-- 给 U / F10 用的探索状态摘要。
function M.status()
    local cur = M.game_target()
    local _, list, fam_extra = collect_targets()
    local n = #(list or {})
    local parts = {}
    local cnt_str = search_count_phrase()
    if cnt_str ~= '' then parts[#parts + 1] = cnt_str end

    if cur ~= nil then
        parts[#parts + 1] = L.t('explore_locked_ready', describe_actor_label(cur, false))
    else
        local nt = nav_target_alive()
        if nt ~= nil then
            parts[#parts + 1] = L.t('explore_guide_target', nt.short_name, nt.dir, dist_text(nt.dist))
        end
    end

    if n > 0 then
        local key = (CFG.keys and CFG.keys.scan) or 'P'
        parts[#parts + 1] = L.t('scan_hint_left', n, key)
    else
        parts[#parts + 1] = M.table_hint()
    end
    if fam_extra > 0 then
        parts[#parts + 1] = L.t('explore_fam_extra', fam_extra)
    end
    return table.concat(parts, '；')
end

return M
