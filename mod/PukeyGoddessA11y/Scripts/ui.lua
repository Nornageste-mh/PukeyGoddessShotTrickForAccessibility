-- 可见 UMG 文本采集。
local M = {}

local U = require('util')
local L = require('lang')

local last_sig = ''
local last_read_at = 0
local auto_read = false

local function owner_chain(obj)
    local parts = {}
    local cur = obj
    for _ = 1, 6 do
        cur = U.call(cur, 'GetOuter')
        if cur == nil then break end
        parts[#parts + 1] = U.full_name(cur)
    end
    return table.concat(parts, ' <- ')
end

-- 一个 TextBlock 的 IsVisible() 只看它自己，父控件隐藏时它依然报 true，
-- 于是“上一局残留的 HUD 文案”会被当成当前界面。这里从对象路径里取出
-- 各级 WB_xxx_C_123 控件实例，按名字找回实例再问它是否可见；任何一级
-- 明确不可见就丢弃这条文字。注意：绝不走 GetOuter 链（会让游戏崩溃）。
local vis_cache = {}

local function instance_visible(cls, num)
    local key = cls .. '_' .. num
    local hit = vis_cache[key]
    if hit ~= nil then return hit end
    local vis = nil
    local objs = U.safe(function() return FindAllOf(cls) end, nil)
    if objs ~= nil then
        local tail = '.' .. key
        for _, o in ipairs(objs) do
            local fn = U.full_name(o)
            if fn:sub(-#tail) == tail then
                local v = false
                pcall(function() v = o:IsVisible() end)
                vis = v == true
                break
            end
        end
    end
    vis_cache[key] = vis
    return vis
end

local function hidden_by_ancestor(path)
    for cls, num in path:gmatch('([%w_]+_C)_(%d+)') do
        local vis = instance_visible(cls, num)
        if vis == false then return true end
    end
    return false
end

-- 上面那层只覆盖“类实例”；HUD 的子控件是具名实例（...WidgetTree_1.SelectGlassGuide），
-- 它们各自的 Visibility 才决定这一块 HUD 现在是否真的在画。
-- 一次性把 UserWidget 全收进表，按完整名前缀判断，避免任何 GetOuter 遍历。
local widget_state = nil

local function build_widget_state()
    local map = {}
    local list = U.safe(function() return FindAllOf('UserWidget') end, nil)
    if list ~= nil then
        for _, w in ipairs(list) do
            local fn = U.path_of(w)
            if fn ~= '' and fn:sub(1, 6) ~= '/Game/' then
                local vis, vbl, op = nil, nil, nil
                pcall(function() vis = w:IsVisible() end)
                pcall(function() vbl = w.Visibility end)
                pcall(function() op = w.RenderOpacity end)
                map[fn] = { vis = vis, vbl = vbl, op = op }
            end
        end
    end
    return map
end

local function hidden_by_widget_state(path)
    if widget_state == nil then return false end
    local pos = #path
    while true do
        pos = path:sub(1, pos):match('.*()%.')
        if pos == nil then break end
        local prefix = path:sub(1, pos - 1)
        local st = widget_state[prefix]
        if st ~= nil then
            -- Visibility: 0=Visible 1=Collapsed 2=Hidden 3=HitTestInvisible 4=SelfHitTestInvisible
            if st.vbl == 1 or st.vbl == 2 then return true end
            if st.op ~= nil and st.op == 0 then return true end
            if st.vis == false then return true end
        end
        pos = pos - 1
        if pos <= 0 then break end
    end
    return false
end

local function collect_one(class_name, out, seen)
    local objs = U.safe(function() return FindAllOf(class_name) end, nil)
    if not objs then return end
    for _, obj in ipairs(objs) do
        local obj_name = U.path_of(obj)
        -- 只收运行时实例：类默认对象（CDO）住在 /Game 包里，文字是设计期占位
        -- （例如 WB_TutorialDialogButton 的 "OK"、WB_Choise 的 "对决"），
        -- 会把界面朗读带偏。活实例都在 /Engine/Transient 下。
        if obj_name:sub(1, 6) == '/Game/' then goto continue end
        if hidden_by_ancestor(obj_name) then goto continue end
        if hidden_by_widget_state(obj_name) then goto continue end
        if U.is_visible(obj) then
            local text = U.trim(U.text_of(obj))
            if not U.is_placeholder(text) and not seen[obj_name] then
                seen[obj_name] = true
                out[#out + 1] = {
                    text = text,
                    name = obj_name,
                    owner = owner_chain(obj),
                    class = class_name,
                }
            end
        end
        ::continue::
    end
end

function M.collect()
    local out, seen = {}, {}
    vis_cache = {}
    widget_state = build_widget_state()
    collect_one('TextBlock', out, seen)
    collect_one('RichTextBlock', out, seen)
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function M.signature(list)
    local t = {}
    for i, item in ipairs(list) do t[i] = item.text end
    return table.concat(t, '\n')
end

-- 3D 探索时，桌面 Board 控件仍然存在（IsVisible 为 true），
-- 但上面的分数/酒名是上一局的陈旧值。用“WASD 移动”提示判断当前是探索场景。
function M.is_exploring(list)
    for _, item in ipairs(list) do
        local o = item.owner or ''
        if o:find('OperateGuide', 1, true) or o:find('InteractInputButton', 1, true) then
            return true
        end
    end
    return false
end

function M.without_stale_board(list)
    local out = {}
    for _, item in ipairs(list) do
        local o = item.owner or ''
        if not o:find('WB_MainGame_Board', 1, true) then out[#out + 1] = item end
    end
    return out
end

function M.read_all(reason)
    local list = M.collect()
    if M.is_exploring(list) then list = M.without_stale_board(list) end
    if #list == 0 then
        require('speech').speak(L.t('no_visible'))
        U.log('ui: no visible text (%s)', tostring(reason))
        return 0
    end
    local parts = {}
    for i, item in ipairs(list) do
        if i > 40 then break end
        parts[#parts + 1] = item.text
    end
    local text = table.concat(parts, '，')
    require('speech').speak(text)
    U.log('ui: read %d items (%s): %s', #parts, tostring(reason), text:sub(1, 120))
    for i = 1, math.min(#list, 12) do
        U.log('ui[%d] %s | owner=%s | obj=%s', i, list[i].text:sub(1, 40), list[i].owner:sub(1, 160), list[i].name:sub(1, 120))
    end
    last_read_at = os.time()
    return #parts
end

function M.read_state()
    local list = M.collect()
    if M.is_exploring(list) then
        require('speech').speak(L.t('explore_board', 'F2'))
        U.log('ui: state in exploration')
        return L.t('explore_board_short')
    end
    local buckets = { drink = {}, rule = {}, coin = {}, hint = {}, bonus = {}, guide = {} }
    local fam_name, fam_score, fam_max, you_name, you_score, you_max
    for _, item in ipairs(list) do
        local o = item.owner or ''
        local obj = item.name or ''
        if o:find('Score_Fam', 1, true) then
            if obj:find('TextBlock_MAX', 1, true) then fam_max = item.text
            elseif obj:find('TextBlock_Score', 1, true) then fam_score = item.text
            else fam_name = item.text end
        elseif o:find('Score_Player', 1, true) then
            if obj:find('TextBlock_MAX', 1, true) then you_max = item.text
            elseif obj:find('TextBlock_Score', 1, true) then you_score = item.text
            else you_name = item.text end
        elseif o:find('WB_MainGame_Board_Drink', 1, true) then
            buckets.drink[#buckets.drink + 1] = item.text
        elseif o:find('CurrentFamRule', 1, true) then
            buckets.rule[#buckets.rule + 1] = item.text
        elseif o:find('WB_Coin', 1, true) then
            buckets.coin[#buckets.coin + 1] = item.text
        elseif o:find('WB_MainGame_DrinkDeckBonus', 1, true) then
            buckets.bonus[#buckets.bonus + 1] = item.text
        elseif o:find('SelectGlassGuide', 1, true) then
            buckets.guide[#buckets.guide + 1] = item.text
        elseif o:find('InteractInputButton', 1, true) then
            buckets.hint[#buckets.hint + 1] = item.text
        end
    end
    local parts = {}
    local function add(label, t)
        if #t > 0 then parts[#parts + 1] = label .. table.concat(t, ' ') end
    end
    add(L.t('board_rule'), buckets.rule)
    if fam_name or fam_score then
        local hp = (fam_score or '?') .. (fam_max and ('/' .. fam_max) or '')
        parts[#parts + 1] = L.t('score_fam') .. ' ' .. (fam_name or '') .. ' ' .. hp
    end
    if you_name or you_score then
        local hp = (you_score or '?') .. (you_max and ('/' .. you_max) or '')
        parts[#parts + 1] = L.t('score_you') .. ' ' .. (you_name or '') .. ' ' .. hp
    end
    add(L.t('board_drink'), buckets.drink)
    add(L.t('coin'), buckets.coin)
    add(L.t('bonus'), buckets.bonus)
    add(L.t('board_guide'), buckets.guide)
    add(L.t('board_hint'), buckets.hint)
    local text = #parts > 0 and table.concat(parts, '；') or L.t('board_none')
    require('speech').speak(text)
    U.log('ui: state: %s', text:sub(1, 160))
    return text
end

function M.debug_dump()
    local list = M.collect()
    U.log('ui: debug dump %d items', #list)
    for i, item in ipairs(list) do
        U.log('dump[%d] text=%s | owner=%s | obj=%s', i, item.text:sub(1, 60), item.owner, item.name)
    end
    return #list
end

local function value_desc(v)
    if v == nil then return 'nil' end
    local t = type(v)
    if t == 'string' or t == 'number' or t == 'boolean' then return tostring(v) end
    local ok, name = pcall(function() return v:GetFullName() end)
    if ok and name then return name end
    return tostring(v)
end

-- 调试：列出对象所属类的全部反射属性及当前值。
function M.debug_props(obj, label)
    if obj == nil then return end
    local cls = obj:GetClass()
    U.log('props[%s] class=%s', label, cls:GetFullName())
    local n = 0
    U.safe(function()
        cls:ForEachProperty(function(prop)
            n = n + 1
            local name = prop:GetFName():ToString()
            local value = U.safe(function() return obj[name] end, nil)
            U.log('prop[%s] %s | %s | %s', label, name, prop:GetFullName(), value_desc(value))
        end)
    end)
    U.log('props[%s] total=%d', label, n)
end

local function dump_array(label, arr)
    if not arr then U.log('%s: nil', label); return end
    local n = U.safe(function() return arr:GetArrayNum() end, -1)
    U.log('%s: num=%s', label, tostring(n))
    if type(n) ~= 'number' or n <= 0 then return end
    local ok, err = pcall(function()
        arr:ForEach(function(i, elem)
            local idx = i - 1
            U.log('%s[%d] type=%s tostring=%s', label, idx, type(elem), tostring(elem))
            -- TArray<struct> 的元素是 RemoteUnrealParam，必须先 :get() 取出真正的 struct。
            local raw = elem
            local got, unwrapped = pcall(function() return elem:get() end)
            if got and unwrapped ~= nil then raw = unwrapped end
            U.log('  raw type=%s tostring=%s', type(raw), tostring(raw))
            U.safe(function() U.log('  raw full=%s', raw:GetFullName()) end)
            U.safe(function() U.log('  raw class=%s', raw:GetClass():GetFullName()) end)
            if type(raw) == 'table' then
                for k, v in pairs(raw) do U.log('  raw[%s]=%s', tostring(k), value_desc(v)) end
            else
                U.safe(function()
                    raw:ForEachProperty(function(name, prop)
                        U.log('  raw.prop %s | %s', name, prop:GetFullName())
                    end)
                end)
                for _, key in ipairs({
                    'DrinkData', 'Drink', 'Name', 'DrinkName', 'Alcohol', 'AlcoholDegree', 'Degree',
                    'Type', 'AlcoholType', 'IsPoison', 'Poison', 'Color', 'Level', 'ID', 'DrinkID',
                    'Quantity', 'Amount', 'Icon', 'Description', 'Point', 'Points', 'Index',
                }) do
                    local vok, value = pcall(function() return raw:GetPropertyValue(key) end)
                    if vok and value ~= nil and not tostring(value):find('TrivialObject') then
                        U.log('  %s=%s', key, value_desc(value))
                    end
                end
            end
        end)
    end)
    if not ok then U.log('%s ForEach failed: %s', label, tostring(err)) end
end

-- 调试：按已知属性名精确读取，避免 ForEachProperty 遍历 Director（会崩）。
local function probe_props(obj, label, keys)
    if obj == nil then return end
    U.safe(function() U.log('probe[%s] full=%s', label, obj:GetFullName()) end)
    U.safe(function() U.log('probe[%s] class=%s', label, obj:GetClass():GetFullName()) end)
    for _, key in ipairs(keys) do
        local ok, value = pcall(function() return obj:GetPropertyValue(key) end)
        if ok and value ~= nil then
            U.log('probe[%s] %s=%s', label, key, tostring(value))
            if type(value) == 'userdata' then
                U.safe(function() U.log('  value full=%s', value:GetFullName()) end)
            end
            U.safe(function() dump_array(label .. '.' .. key, value) end)
        end
    end
end

-- 调试：找 BCS 数据组件/资产。Gameplay 数据很可能在这些对象上，而不是 Actor 属性。
function M.debug_board()
    local keys = {
        'GlassesOnBoard', 'DrinkData', 'DrinkDatas', 'DrinkDataList',
        'Drink Options', 'Spawned Drinks', 'Points', 'PlacedDrinks',
        'CurrentAlcohol', 'FamCurrentAlcohol', 'AlcoholMax', 'AlcoholMaxBonus',
        'DrinkID', 'DrinkId', 'DrinkName', 'AlcoholDegree', 'Degree', 'Poison',
    }
    local direct = {
        { 'BP_DrinkBoard_C', 'Board' },
        { 'BP_DrinkPlacementHandler_C', 'Placement' },
        { 'BP_Drinker_Player_C', 'Drinker' },
        { 'BP_BT0000_C', 'Fam' },
    }
    for _, ent in ipairs(direct) do
        local cls, label = ent[1], ent[2]
        local obj = U.safe(function() return FindFirstOf(cls) end, nil)
        U.log('direct %s found=%s', cls, tostring(obj ~= nil))
        if obj then probe_props(obj, label, keys) end
    end

    -- BCS 组件/数据资产通常是独立 UObject，不在 Actor 的反射属性表里。
    for _, cls in ipairs({
        'BCS_DrinkDataList', 'BCS_DrinkDataList_C',
        'BCS_DrinkData', 'BCS_DrinkData_C',
        'BCS_BoardLiquidSettings', 'BCS_BoardLiquidSettings_C',
        'BCS_SelectableEntry', 'BCS_SelectableEntry_C',
    }) do
        local objs = U.safe(function() return FindAllOf(cls) end, nil) or {}
        U.log('class %s count=%d', cls, #objs)
        for i, obj in ipairs(objs) do
            if i > 4 then break end
            U.log('class %s [%d] %s', cls, i, U.safe(function() return obj:GetFullName() end, '?'))
            M.debug_props(obj, cls .. '[' .. i .. ']')
        end
    end
end

-- 调试：找场景里与桌面/酒杯/酒客相关的 Actor，并打印其属性。
function M.debug_actors()
    local actors = U.safe(function() return FindAllOf('Actor') end, {}) or {}
    local hits = 0
    for _, actor in ipairs(actors) do
        local name = actor:GetFullName()
        if name:find('Board') or name:find('Drink') or name:find('Glass')
            or name:find('Drinker') or name:find('Bacchus') or name:find('Fam') then
            hits = hits + 1
            U.log('actor[%d]: %s', hits, name)
            M.debug_props(actor, 'actor')
        end
    end
    U.log('actors: hits=%d total=%d', hits, #actors)
end

function M.set_auto(v)
    auto_read = v and true or false
    U.log('ui: auto=%s', tostring(auto_read))
end

function M.is_auto() return auto_read end

function M.tick()
    -- 与 F2 完全相同的扫描路径。不要先 FindFirstOf 根控件：
    -- 在关卡/电影切换时对根做 lookup 会崩游戏，而 F2 的全量扫描稳定。
    local list = M.collect()
    require('story').observe(list)
    require('state').observe(list)

    local sig = M.signature(list)
    if sig ~= last_sig then
        last_sig = sig
        if auto_read and os.time() - last_read_at >= 1 then
            M.read_all('auto')
        end
    end
end

return M
