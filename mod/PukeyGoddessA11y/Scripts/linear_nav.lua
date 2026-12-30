-- 菜单 1D 线性光标导航与进度条/选项调节（严格白名单 + 游戏线程安全版）：
--   * 仅对白名单内的纯菜单控件（标题/暂停菜单/设置/难度/语言/确认/GameOver）接管上下 1D 线性导航，
--     绝不拦截灵魂选择（WB_CommonDialogue_ForSearch_C）、选酒/规则牌（WB_Choise_C）、
--     酒诡解锁/卡牌网格（WB_TrickList_C）等游戏内界面，避免封死游戏原生 W/A/S/D；
--   * 严格过滤嵌套子控件的 WidgetTree 与折叠/隐藏祖先，避免设置页混入语言下拉项导致跳项或死循环；
--   * 上/下方向键（UP_ARROW / DOWN_ARROW）在当前菜单顶层可导航控件间 1D 线性移动，
--     附带 220ms 焦点防抖与弹回自愈（若某项拒绝聚焦则自动跳过，不卡死）；
--   * 左/右方向键（LEFT_ARROW / RIGHT_ARROW）对当前聚焦的横向控件（UINavHorizontalComponent）
--     调用原生 NavigateLeft() / NavigateRight() 并立即报新值。
local M = {}

local U = require('util')
local S = require('speech')
local Focus = require('focus')

-- 严格白名单：只有明确属于常规菜单的 UINavWidget 才启用 1D 线性导航并挂起 2D 方向输入
local ALLOW_CLASSES = {
    WB_Title_C = true,
    WB_GameMenu_C = true,
    WB_Setting_C = true,
    WB_Setting_Confirm_C = true,
    WB_DifficultySelect_C = true,
    WB_LanguageSelect_C = true,
    WB_GameOver_C = true,
}

local directional_suspended = false
local last_widget_path = ''
local disabled_widget_path = ''
local expected_path = ''
local expected_at = 0
local rejected_paths = {}

local function alive(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function reset_widget_state(wpath)
    if wpath == last_widget_path then return end
    last_widget_path = wpath
    disabled_widget_path = ''
    expected_path = ''
    expected_at = 0
    rejected_paths = {}
end

local function set_directional_allowed(allowed)
    local pc = Focus.nav_pc and Focus.nav_pc() or nil
    if not alive(pc) then
        if allowed then directional_suspended = false end
        return
    end
    local want_suspend = (not allowed)
    if want_suspend == directional_suspended then return end
    local ok = pcall(function() pc:SetAllowDirectionalInput(allowed) end)
    if ok then
        directional_suspended = want_suspend
        U.log('linear_nav: SetAllowDirectionalInput(%s)', tostring(allowed))
    end
end

local function ancestors_visible(c, root_path)
    local cur = c
    for _ = 1, 16 do
        local p = U.safe(function() return cur:GetParent() end, nil)
        if not alive(p) then return true end
        local pp = U.path_of(p)
        if pp == root_path then return true end
        if U.class_name(p) == 'WidgetSwitcher' then
            local aidx = U.safe(function() return p.ActiveWidgetIndex end, -1)
            local cidx = U.safe(function() return p:GetChildIndex(cur) end, -2)
            if aidx >= 0 and cidx >= 0 and aidx ~= cidx then return false end
        end
        local vis = U.safe(function() return p:IsVisible() end, true)
        if vis == false then return false end
        local vprop = U.safe(function() return p.Visibility end, nil)
        if vprop == 1 or vprop == 2 then return false end
        cur = p
    end
    return true
end

local function is_navigable(c, root_path)
    if not alive(c) then return false end
    local can = U.safe(function() return c:CanBeNavigated() end, nil)
    if can == false then return false end
    local vis = U.safe(function() return c:IsVisible() end, false)
    if vis ~= true then return false end
    local en = U.safe(function() return c:GetIsEnabled() end, true)
    if en == false then return false end
    local vprop = U.safe(function() return c.Visibility end, nil)
    if vprop == 1 or vprop == 2 then return false end
    if not ancestors_visible(c, root_path) then return false end
    return true
end

local function label_of(c)
    local lbl = Focus.component_speech and Focus.component_speech(c) or nil
    if lbl ~= nil and lbl ~= '' then return lbl end
    local ok, ct = pcall(function()
        local t = c.ComponentText
        if t ~= nil then return t:ToString() end
    end)
    if ok and type(ct) == 'string' and ct ~= '' and not U.is_placeholder(ct) and ct ~= 'Button Text' then
        return U.trim(ct)
    end
    return nil
end

local function collect_components(w)
    if not alive(w) then return {} end
    local wpath = U.path_of(w)
    local pre = wpath .. '.'
    if pre == '.' then return {} end
    local out = {}
    local seen = {}
    for _, c in ipairs(FindAllOf('UINavComponent') or {}) do
        local p = U.path_of(c)
        if p:sub(1, #pre) == pre and not seen[p] and not rejected_paths[p] then
            -- 排除嵌套子 UINavWidget 的 WidgetTree（如设置页内嵌语言下拉 WB_Setting_ChoiceButtonLang_C）
            local rel = p:sub(#pre + 1)
            local _, tree_cnt = rel:gsub('WidgetTree', '')
            if tree_cnt <= 1 and is_navigable(c, wpath) then
                local lbl = label_of(c)
                if lbl ~= nil and lbl ~= '' then
                    seen[p] = true
                    out[#out + 1] = { obj = c, path = p, label = lbl }
                end
            end
        end
    end
    return out
end

-- 仅在游戏线程安全设置 Slate 键盘焦点（NavButton:SetKeyboardFocus -> UINavigation 自动同步 CurrentComponent）
local function focus_component(comp)
    if not alive(comp) then return false end
    local btn = U.safe(function() return comp.NavButton end, nil)
    if alive(btn) then
        local ok = pcall(function() btn:SetKeyboardFocus() end)
        if ok then return true end
    end
    local ok2 = pcall(function() comp:SetKeyboardFocus() end)
    return ok2 == true
end

function M.active()
    if require('modal').visible() then return false end
    if require('story').choice_active() or U.choice_visible then return false end
    if require('explore').in_explore() then return false end
    local w = Focus.active_widget()
    if not alive(w) then return false end
    local cls = U.class_name(w) or ''
    if not ALLOW_CLASSES[cls] then return false end
    local wpath = U.path_of(w)
    reset_widget_state(wpath)
    if wpath ~= '' and wpath == disabled_widget_path then return false end
    return true
end

function M.sync_gate()
    if M.active() then
        set_directional_allowed(false)
    else
        set_directional_allowed(true)
    end
end

-- 上/下方向键：1D 线性焦点移动（由 main.lua 在游戏线程调用）
function M.step(dir)
    if not M.active() then
        set_directional_allowed(true)
        return false
    end
    local w = Focus.active_widget()
    if not alive(w) then
        set_directional_allowed(true)
        return false
    end
    local wpath = U.path_of(w)
    reset_widget_state(wpath)
    local list = collect_components(w)
    if #list < 2 then
        -- 可导航项不足 2 个时不接管，立刻把方向输入还给游戏
        disabled_widget_path = wpath
        set_directional_allowed(true)
        return false
    end
    set_directional_allowed(false)

    local now = U.clock_ms()
    local cur_path = ''
    if expected_path ~= '' and (now - expected_at) < 220 then
        cur_path = expected_path
    else
        local cur = U.safe(function() return w.CurrentComponent end, nil)
        cur_path = cur ~= nil and U.path_of(cur) or ''
    end

    local idx = nil
    for i = 1, #list do
        if list[i].path == cur_path then
            idx = i
            break
        end
    end

    local next_idx
    if idx == nil then
        next_idx = (dir < 0) and #list or 1
    else
        next_idx = idx + (dir < 0 and -1 or 1)
    end

    if next_idx < 1 or next_idx > #list then
        local edge_item = list[math.max(1, math.min(#list, idx or 1))]
        S.sfx('edge')
        if edge_item ~= nil then
            S.speak(edge_item.label, 'nav', true)
            Focus.sync_spoken(edge_item.label, 220)
        end
        return true
    end

    local target = list[next_idx]
    if focus_component(target.obj) then
        expected_path = target.path
        expected_at = now
        S.sfx('tick')
        S.speak(target.label, 'nav', true)
        Focus.sync_spoken(target.label, 220)
        U.log('linear_nav: %d/%d %s', next_idx, #list, target.label)
        -- 弹回检测：若 140ms 后游戏拒绝聚焦并把 CurrentComponent 弹回旧项，则标记跳过防止死循环
        local check_wpath = wpath
        local check_target = target.path
        local check_label = target.label
        ExecuteWithDelay(140, function()
            if last_widget_path ~= check_wpath or expected_path ~= check_target then return end
            local w2 = Focus.active_widget()
            if not alive(w2) or U.path_of(w2) ~= check_wpath then return end
            local cur2 = U.safe(function() return w2.CurrentComponent end, nil)
            local cur2_path = cur2 ~= nil and U.path_of(cur2) or ''
            if cur2_path ~= '' and cur2_path ~= check_target then
                rejected_paths[check_target] = true
                expected_path = cur2_path
                U.log('linear_nav: bounce detected on %s, skipped', check_label)
            end
        end)
        return true
    end
    return false
end

-- 左/右方向键：调整当前聚焦的横向控件（UINavHorizontalComponent 或内嵌 USlider 的滑条行）
function M.adjust(dir)
    if not M.active() then return false end
    local w = Focus.active_widget()
    if not alive(w) then return false end
    local cur = U.safe(function() return w.CurrentComponent end, nil)
    if not alive(cur) then return false end

    -- 1. UINavHorizontalComponent 原生横向调节
    local fn_name = (dir < 0) and 'NavigateLeft' or 'NavigateRight'
    local has_fn = U.safe(function() return type(cur[fn_name]) == 'function' end, false)
    if has_fn then
        local ok = pcall(function() cur[fn_name](cur) end)
        if not ok then return false end
        ExecuteWithDelay(35, function()
            if not alive(cur) then return end
            local updated = label_of(cur)
            if updated ~= nil and updated ~= '' then
                S.sfx('tick')
                S.speak(updated, 'nav', true)
                Focus.sync_spoken(updated, 180)
                U.log('linear_nav: adjust(%d) -> %s', dir, updated)
            end
        end)
        return true
    end

    -- 2. 内嵌 USlider 的滑条行（如 WB_Setting_VolumeRow_C：镜头灵敏度 / 探索视野 / 移动速度 / 音量）
    local rp = U.path_of(cur) .. '.'
    if rp == '.' then return false end
    local sl = nil
    for _, s in ipairs(FindAllOf('Slider') or {}) do
        if alive(s) and U.path_of(s):sub(1, #rp) == rp then
            sl = s
            break
        end
    end
    if not alive(sl) then return false end

    local v0 = U.safe(function() return sl:GetValue() end, nil)
    if type(v0) ~= 'number' then return false end
    local minv = U.safe(function() return sl.MinValue end, 0.0)
    local maxv = U.safe(function() return sl.MaxValue end, 1.0)
    if type(minv) ~= 'number' then minv = 0.0 end
    if type(maxv) ~= 'number' or maxv <= minv then maxv = 1.0 end
    local step = U.safe(function() return sl.StepSize end, 0.05)
    if type(step) ~= 'number' or step <= 0 then step = (maxv - minv) / 20.0 end

    local v1 = math.max(minv, math.min(maxv, v0 + (dir < 0 and -step or step)))
    if math.abs(v1 - v0) < 1e-5 then
        S.sfx('edge')
        local lbl = label_of(cur)
        if lbl ~= nil and lbl ~= '' then
            S.speak(lbl, 'nav', true)
            Focus.sync_spoken(lbl, 180)
        end
        return true
    end

    local ok = pcall(function()
        sl:SetValue(v1)
        if sl.OnValueChanged ~= nil then
            pcall(function() sl.OnValueChanged:Broadcast(v1) end)
        end
    end)
    if not ok then return false end

    local updated = label_of(cur)
    S.sfx('tick')
    if updated ~= nil and updated ~= '' then
        S.speak(updated, 'nav', true)
        Focus.sync_spoken(updated, 180)
        U.log('linear_nav: slider(%d) -> %s', dir, updated)
    end
    return true
end

return M
