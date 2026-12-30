-- 菜单 1D 线性光标导航与进度条/选项调节（遵循 UINavigation 原生接口实测结果）：
--   * 上/下方向键（UP_ARROW / DOWN_ARROW）：在当前 UINavWidget 的所有可导航控件间 1D 线性移动，
--     不依赖屏幕 2D 坐标；通过 UINavPCComponent:NotifyNavigatedTo(comp) + NavButton:SetKeyboardFocus()
--     真正切换游戏原生焦点，Enter 依然走游戏原生确认链；
--   * 左/右方向键（LEFT_ARROW / RIGHT_ARROW）：对当前聚焦的横向控件（UINavHorizontalComponent：
--     音量进度条、画质/分辨率/语言等选项行）调用原生 NavigateLeft() / NavigateRight() 并立即报新值；
--   * 在菜单线性导航激活期间，调用 UINavPCComponent:SetAllowDirectionalInput(false) 挂起游戏自身的
--     2D 坐标方向导航，离开菜单/进入弹窗/选项/探索时成对恢复为 true（Select/Return 始终保持原生）。
local M = {}

local U = require('util')
local S = require('speech')
local Focus = require('focus')

-- 这些界面有各自独立的导航/交互逻辑，线性导航自动让位并恢复游戏原生方向输入
local SKIP_CLASSES = {
    WB_ChoiseSimple_C = true,
    WB_MainGame_BeforeStart_V2_C = true,
    WB_MainGame_SkillCard_C = true,
    WB_Credits_C = true,
}

local directional_suspended = false

local function alive(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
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

local function is_navigable(c)
    if not alive(c) then return false end
    local can = U.safe(function() return c:CanBeNavigated() end, nil)
    if can == false then return false end
    local vis = U.safe(function() return c:IsVisible() end, false)
    if vis ~= true then return false end
    local en = U.safe(function() return c:GetIsEnabled() end, true)
    if en == false then return false end
    local vprop = U.safe(function() return c.Visibility end, nil)
    if vprop == 1 or vprop == 2 then return false end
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

-- 收集当前 UINavWidget 下所有可导航组件（线性列表，按稳定路径顺序）
local function collect_components(w)
    if not alive(w) then return {} end
    local pre = U.path_of(w) .. '.'
    if pre == '.' then return {} end
    local out = {}
    local seen = {}
    for _, c in ipairs(FindAllOf('UINavComponent') or {}) do
        local p = U.path_of(c)
        if p:sub(1, #pre) == pre and not seen[p] and is_navigable(c) then
            local lbl = label_of(c)
            if lbl ~= nil and lbl ~= '' then
                seen[p] = true
                out[#out + 1] = { obj = c, path = p, label = lbl }
            end
        end
    end
    return out
end

-- 通过游戏原生 UINavPCComponent:NotifyNavigatedTo + Slate 键盘焦点切换当前选中控件
local function focus_component(w, comp)
    if not alive(w) or not alive(comp) then return false end
    local pc = Focus.nav_pc and Focus.nav_pc() or nil
    local ok_nav = false
    if alive(pc) then
        ok_nav = pcall(function() pc:NotifyNavigatedTo(comp) end)
    end
    local btn = U.safe(function() return comp.NavButton end, nil)
    if alive(btn) then
        pcall(function() btn:SetKeyboardFocus() end)
    else
        pcall(function() comp:SetKeyboardFocus() end)
    end
    return ok_nav or alive(btn)
end

function M.active()
    if require('modal').visible() then return false end
    if require('story').choice_active() or U.choice_visible then return false end
    if require('explore').in_explore() then return false end
    local w = Focus.active_widget()
    if not alive(w) then return false end
    local cls = U.class_name(w) or ''
    if cls == '' or SKIP_CLASSES[cls] then return false end
    return true
end

-- 由 main.lua 主循环调用：成对挂起/恢复游戏原生 2D 方向导航，保证退出菜单绝不残留禁用状态。
function M.sync_gate()
    if M.active() then
        set_directional_allowed(false)
    else
        set_directional_allowed(true)
    end
end

-- 上/下方向键：1D 线性焦点移动（dir = -1 上一项，+1 下一项）
function M.step(dir)
    if not M.active() then
        set_directional_allowed(true)
        return false
    end
    set_directional_allowed(false)
    local w = Focus.active_widget()
    if not alive(w) then return false end
    local list = collect_components(w)
    if #list == 0 then return false end

    local cur = U.safe(function() return w.CurrentComponent end, nil)
    local cur_path = cur ~= nil and U.path_of(cur) or ''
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
            Focus.sync_spoken(edge_item.label)
        end
        return true
    end

    local target = list[next_idx]
    if focus_component(w, target.obj) then
        S.sfx('tick')
        S.speak(target.label, 'nav', true)
        Focus.sync_spoken(target.label)
        U.log('linear_nav: %d/%d %s', next_idx, #list, target.label)
        return true
    end
    return false
end

-- 左/右方向键：调整当前聚焦的横向控件（音量进度条 / 设置选项行），调用原生 NavigateLeft / NavigateRight
function M.adjust(dir)
    if not M.active() then return false end
    local w = Focus.active_widget()
    if not alive(w) then return false end
    local cur = U.safe(function() return w.CurrentComponent end, nil)
    if not alive(cur) then return false end

    local fn_name = (dir < 0) and 'NavigateLeft' or 'NavigateRight'
    local ok = pcall(function() cur[fn_name](cur) end)
    if not ok then return false end

    -- 等待游戏原生控件刷新显示值（35ms），只朗读更新后的当前项与新值
    ExecuteWithDelay(35, function()
        if not alive(cur) then return end
        local updated = label_of(cur)
        if updated ~= nil and updated ~= '' then
            S.speak(updated, 'nav', true)
            Focus.sync_spoken(updated)
            U.log('linear_nav: adjust(%d) -> %s', dir, updated)
        end
    end)
    return true
end

return M
