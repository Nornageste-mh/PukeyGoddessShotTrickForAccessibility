-- 弹窗（教程/规则/确认框）读取与确认。
--
-- 为什么单独一个模块：
--   * 剧情文本在 BCS_DialogueSubsystem 里，弹窗文本只在 UMG 控件里；
--   * 弹窗会挡住游戏，读不到就等于没法继续，优先级比普通 UI 高；
--   * 只需要“读 + 确认”两个动作，不需要扫全部 UI，稳定得多。
--
-- 结构（UE 5.8 / 酒鬼女神的酒诡，已实测）：
--   WB_TutorialDialog_C_xxx.WidgetTree_xxx.Text_Title / Text_Body
--   WB_TutorialDialog_C_xxx.WidgetTree_xxx.OkButton.WidgetTree_xxx.NavButton (UINavButtonBase)
--   确认框 WB_Setting_Confirm_C_xxx 的 YesButton / NoButton 同样是 UINavButtonBase。
--   规则说明弹窗不是 WB_TutorialDialog，所以除了类名白名单，还按
--   “哪个控件里挂着 OkButton/YesButton”做通用发现。
local M = {}

local U = require('util')
local L = require('lang')
local S = require('speech')
local CFG = require('config')

-- 已知弹窗：命中就走快路径，省一次全量扫描。
local DIALOG_CLASSES = {
    'WB_TutorialDialog_C',
    'WB_Setting_Confirm_C',
}

-- 通用发现用的按钮名（NavButton 太常见，会导致误判，不放进来）。
local CONFIRM_BUTTONS = { 'OkButton', 'YesButton', 'ConfirmButton' }

local last_sig = ''
local suppress_until = 0
local last_sel = nil
local last_at = 0

-- 运行时实例的判定：/Game 下的是类默认对象（CDO），文字是设计期占位。
local function live(obj)
    local p = U.path_of(obj)
    return p ~= '' and p:sub(1, 6) ~= '/Game/'
end

-- UMG 的 Visibility 属性在弹窗关闭动画后仍会停留在 Visible，
-- 实测 SubmitAnswer(false) 关闭后 IsVisible() 才是可靠的 false（根控件在
-- 可视层级里的真实状态）。两者结合：折叠/隐藏 或 IsVisible()=false 都算没显示。
local function shown(obj)
    local vbl = U.safe(function() return obj.Visibility end)
    if vbl == 1 or vbl == 2 then return false end
    local vis = U.safe(function() return obj:IsVisible() end)
    if vis == false then return false end
    local op = U.safe(function() return obj.RenderOpacity end)
    if op ~= nil and op == 0 then return false end
    return true
end

-- 收集某个控件子树里的文本（按全名前缀过滤，不碰其它 UI）。
local function texts_under(widget)
    local out, seen = {}, {}
    local prefix = U.path_of(widget)
    if prefix == '' then return out end
    local arr = U.safe(function() return FindAllOf('TextBlock') end)
    if arr == nil then return out end
    -- FindAllOf 的顺序不稳定，同一段对话两次读出来字段顺序会不一样；
    -- 先按控件路径排序，再按路径去重，同一弹窗每次念出来的顺序就固定了。
    local rows = {}
    for i = 1, #arr do
        local b = arr[i]
        local full = U.path_of(b)
        -- 按钮里的文字（OK / 是 / 否）不是正文，跳过。
        if full ~= '' and full:sub(1, #prefix) == prefix and not full:find('Button', 1, true) then
            local text = U.trim(U.text_of(b))
            text = U.lines(text)
            if text ~= '' and not U.is_placeholder(text) then
                rows[#rows + 1] = { path = full, text = text }
            end
        end
    end
    table.sort(rows, function(a, b) return a.path < b.path end)
    for _, row in ipairs(rows) do
        if not seen[row.text] then
            seen[row.text] = true
            out[#out + 1] = row.text
        end
    end
    return out
end

-- 某个控件自己的文字：先用它的 TextBlock，再退回 ComponentText。
local function label_of(o)
    local prefix = U.path_of(o) .. '.'
    local arr = U.safe(function() return FindAllOf('TextBlock') end) or {}
    for i = 1, #arr do
        local t = arr[i]
        local p = U.path_of(t)
        if p:sub(1, #prefix) == prefix then
            local s = U.lines(U.text_of(t))
            if s ~= '' and not U.is_placeholder(s) then return s end
        end
    end
    local s = U.safe(function() return o.NavText:GetText():ToString() end)
    if type(s) == 'string' and U.trim(s) ~= '' and not U.is_placeholder(U.trim(s)) then
        return U.trim(s)
    end
    s = U.safe(function() return o.ComponentText:ToString() end)
    if type(s) == 'string' and U.trim(s) ~= '' and not U.is_placeholder(U.trim(s)) then
        return U.trim(s)
    end
    return nil
end

-- 弹窗里的选择按钮文字（是/否/确定…），按出现顺序。
local function option_labels(widget)
    local prefix = U.path_of(widget)
    local out, seen = {}, {}
    local arr = U.safe(function() return FindAllOf('UINavComponent') end) or {}
    for i = 1, #arr do
        local n = arr[i]
        local p = U.path_of(n)
        if p:sub(1, #prefix) == prefix and shown(n) then
            local s = label_of(n)
            if s ~= nil and not seen[s] then
                seen[s] = true
                out[#out + 1] = s
            end
        end
    end
    return out
end

local function dialog_from(widget, class)
    local texts = texts_under(widget)
    if #texts == 0 then return nil end
    local body = table.concat(texts, '；')
    -- 是/否这类选择按钮的文字不在正文里，单独补一句，否则用户不知道能选什么。
    local opts = option_labels(widget)
    if #opts >= 2 then
        body = body .. '；' .. L.t('dialog_buttons', table.concat(opts, '，'))
    end
    return {
        class = class or U.class_name(widget),
        widget = widget,
        texts = texts,
        options = opts,
        text = body,
    }
end

-- 已知类名白名单。
local function known_dialog()
    for _, class in ipairs(DIALOG_CLASSES) do
        local arr = U.safe(function() return FindAllOf(class) end)
        if arr ~= nil then
            for i = #arr, 1, -1 do
                local w = arr[i]
                if live(w) and shown(w) then
                    local d = dialog_from(w, class)
                    if d ~= nil then return d end
                end
            end
        end
    end
    return nil
end

-- 通用发现：谁挂着 OkButton/YesButton，谁就是弹窗；取最深的那个控件当根。
local function generic_dialog()
    local buttons = U.safe(function() return FindAllOf('UINavButtonBase') end)
    if buttons == nil then return nil end
    local roots = {}
    for i = 1, #buttons do
        local b = buttons[i]
        local p = U.path_of(b)
        if p ~= '' and p:sub(1, 6) ~= '/Game/' then
            for _, key in ipairs(CONFIRM_BUTTONS) do
                if p:find(key, 1, true) then
                    roots[#roots + 1] = p
                    break
                end
            end
        end
    end
    if #roots == 0 then return nil end

    local widgets = U.safe(function() return FindAllOf('UserWidget') end)
    if widgets == nil then return nil end
    local best, best_len = nil, 0
    for i = 1, #widgets do
        local w = widgets[i]
        local wp = U.path_of(w)
        if wp ~= '' and wp:sub(1, 6) ~= '/Game/' and #wp > best_len then
            for _, bp in ipairs(roots) do
                if bp:sub(1, #wp) == wp and shown(w) then
                    best, best_len = w, #wp
                    break
                end
            end
        end
    end
    if best == nil then return nil end
    return dialog_from(best, nil)
end

-- 当前可见的弹窗：{ class=..., widget=..., texts=..., text=... }
function M.current()
    return known_dialog() or generic_dialog()
end

-- 弹窗里当前高亮的按钮。原生 UI 导航（W/A/S/D + Enter，见 IMC_Menu 的
-- IA_MenuUp/Down/Left/Right/Select）会改写 UINavWidget.CurrentComponent，
-- 所以这个值是可信的；盲人用户必须知道现在选中的是“是”还是“否”。
local BTN_KEYS = {
    YesButton = 'dialog_yes', NoButton = 'dialog_no',
    OkButton = 'dialog_ok', CancelButton = 'dialog_cancel',
    BackButton = 'button_back',
}

function M.selection()
    local d = M.current()
    if d == nil then return nil end
    local w = d.widget
    local cur = U.safe(function() return w.CurrentComponent end)
    if cur == nil then cur = U.safe(function() return w.SelectedComponent end) end
    if cur == nil then return nil end
    local full = U.path_of(cur)
    if full == '' then return nil end
    local tail = full:match('([%w_]+)$')
    local key = tail ~= nil and BTN_KEYS[tail] or nil
    if key ~= nil then return L.t(key) end
    local lab = label_of(cur)
    if lab ~= nil and lab ~= '' then return lab end
    return tail
end

function M.visible()
    return M.current() ~= nil
end

-- 朗读当前弹窗；同一内容不重复读。原生 W/S 改选中项时只补念“当前选中”。
function M.tick()
    -- 确认/取消后一两帧内弹窗还挂在视口里，先压住播报，
    -- 免得“已取消弹窗”之后又整段念一遍同一个弹窗。
    if U.clock_ms() < suppress_until then return nil end
    local d = M.current()
    if d == nil then
        last_sig = ''
        last_sel = nil
        return nil
    end
    if d.text == '' then return nil end
    local sel_now = M.selection()
    local sig = d.class .. '|' .. d.text
    if sig == last_sig then
        -- 同一条弹窗里用户按了 W/S：只报新的选中项，不整段重念。
        if sel_now ~= nil and sel_now ~= last_sel then
            last_sel = sel_now
            S.speak(L.t('modal_sel_changed', sel_now), 'ui')
            U.log('modal: sel %s', sel_now)
        end
        return nil
    end
    last_sig = sig
    last_sel = sel_now
    -- 教学弹窗会教「点击更改」，而酒瓶/规则牌阶段必须提醒别按回车。
    -- 只在真正对局界面（当前活动控件是牌桌/选择控件）才加，否则标题/设置里的
    -- 旧局面残留会把这句话串进无关弹窗（实测标题画面被串过）。
    local hint = ''
    local at_board = U.safe(function()
        local cls = require('focus').active_class() or ''
        return cls:find('WB_Choise') ~= nil or cls:find('MainGame') ~= nil
    end, false)
    if at_board then hint = '；' .. L.t('modal_bottle_hint') end
    local cur = sel_now ~= nil and L.t('modal_current', sel_now) or L.t('modal_no_selection')
    S.speak(d.text .. hint .. cur .. L.t('modal_nav_hint'), 'modal')
    U.log('modal: %s', d.text:sub(1, 120))
    return d.text
end

-- 按一次“确定/是”。返回 true 表示确实按到了。
local function press(nav)
    local d = U.safe(function() return nav.OnClicked end)
    if d == nil then return false end
    local binds = U.safe(function() return d:GetBindings() end)
    if binds ~= nil then
        local x = binds[1]
        if x ~= nil then
            local fname = U.safe(function() return x.FunctionName:ToString() end)
            if fname ~= nil then
                local ok = U.safe(function()
                    x.Object[fname](x.Object)
                    return true
                end, false)
                if ok then return true end
            end
        end
    end
    return U.safe(function()
        d:Broadcast()
        return true
    end, false) == true
end

-- 在弹窗子树里找按钮。关键字：'OkButton' / 'YesButton' / 'NavButton'。
local function press_in(widget, keyword)
    local prefix = U.path_of(widget)
    if prefix == '' then return false end
    local arr = U.safe(function() return FindAllOf('UINavButtonBase') end)
    if arr == nil then return false end
    local fallback = nil
    for i = 1, #arr do
        local n = arr[i]
        local full = U.path_of(n)
        if full ~= '' and full:sub(1, #prefix) == prefix then
            if shown(n) then
                if full:find(keyword, 1, true) then
                    return press(n)
                end
                fallback = fallback or n
            end
        end
    end
    if keyword == 'NavButton' and fallback ~= nil then
        return press(fallback)
    end
    return false
end

-- 确认当前弹窗（“是 / 确定”）。同样优先走原生 SubmitAnswer(true)。
function M.confirm()
    local d = M.current()
    if d == nil then return false end
    local native = U.safe(function()
        d.widget:SubmitAnswer(true)
        return true
    end, false)
    if native then
        last_sig = ''
        suppress_until = U.clock_ms() + 1500
        U.log('modal: confirmed %s (SubmitAnswer)', tostring(d.class))
        return true
    end
    local ok = press_in(d.widget, 'YesButton')
    if not ok then ok = press_in(d.widget, 'OkButton') end
    if not ok then ok = press_in(d.widget, 'NavButton') end
    if ok then
        last_sig = ''
        U.log('modal: confirmed %s', tostring(d.class))
    end
    return ok
end

-- 取消当前弹窗：优先调原生 SubmitAnswer(false)，再退回按“否 / 取消 / 返回”。
-- 为什么不用按钮回调：WB_Setting_Confirm_C 的 NavButton.OnClicked 绑定
-- （OnButtonClicked）在运行时是“没有提示、也不关窗”的；而 C++ 基类
-- BCS_SettingConfirmDialog 暴露了 SubmitAnswer(bApply)，传 false 就是“否”。
function M.cancel()
    local d = M.current()
    if d == nil then return false end
    local native = U.safe(function()
        d.widget:SubmitAnswer(false)
        return true
    end, false)
    if native then
        last_sig = ''
        suppress_until = U.clock_ms() + 1500
        U.log('modal: cancelled %s (SubmitAnswer)', tostring(d.class))
        return true
    end
    local ok = press_in(d.widget, 'NoButton')
    if not ok then ok = press_in(d.widget, 'CancelButton') end
    if not ok then ok = press_in(d.widget, 'BackButton') end
    if ok then
        last_sig = ''
        U.log('modal: cancelled %s', tostring(d.class))
    end
    return ok
end

-- F3 用：重读当前弹窗。
function M.reread()
    local d = M.current()
    if d == nil or d.text == '' then
        S.speak(L.t('confirm_none'), 'ui')
        return false
    end
    local sel = M.selection()
    local cur = sel ~= nil and L.t('modal_current', sel) or L.t('modal_no_selection')
    S.speak(d.text .. cur .. L.t('modal_nav_hint'), 'ui', true)
    last_sig = d.class .. '|' .. d.text
    last_sel = sel
    return true
end

function M.status()
    local d = M.current()
    if d == nil then return nil end
    return tostring(d.class) .. '：' .. d.text
end

return M
