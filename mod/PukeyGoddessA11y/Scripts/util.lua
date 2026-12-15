-- 通用工具：所有可能抛错的 UE 对象调用都走 pcall，避免一个坏控件拖垮整个循环。
local M = {}

local log_path

function M.set_log_path(path)
    log_path = path
end

function M.log(fmt, ...)
    local msg = select('#', ...) > 0 and string.format(fmt, ...) or tostring(fmt)
    print('[PukeyA11y] ' .. msg)
    if log_path then
        local ok, f = pcall(io.open, log_path, 'a')
        if ok and f then
            f:write(os.date('%H:%M:%S ') .. msg .. '\n')
            f:close()
        end
    end
end

function M.trim(s)
    if s == nil then return '' end
    s = tostring(s)
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    return s
end

function M.safe(fn, default)
    local ok, value = pcall(fn)
    if ok then return value end
    return default
end

function M.call(obj, method, ...)
    if obj == nil then return nil end
    local args = table.pack(...)
    local ok, value = pcall(function() return obj[method](obj, table.unpack(args, 1, args.n)) end)
    if ok then return value end
    return nil
end

function M.text_of(obj)
    if obj == nil then return '' end
    local raw = M.call(obj, 'GetText')
    if raw == nil then return '' end
    if type(raw) == 'string' then return raw end
    local s = M.call(raw, 'ToString')
    if type(s) == 'string' then return s end
    return tostring(raw)
end

function M.class_name(obj)
    local cls = M.call(obj, 'GetClass')
    if cls == nil then return '' end
    local name = M.call(cls, 'GetFName')
    if name == nil then return '' end
    local s = M.call(name, 'ToString')
    return type(s) == 'string' and s or tostring(name)
end

function M.full_name(obj)
    local s = M.call(obj, 'GetFullName')
    return type(s) == 'string' and s or ''
end

-- GetFullName 形如 "TextBlock /Engine/Transient...:..."（类名 + 空格 + 对象路径）。
-- 做 /Game 判断、路径前缀匹配、可见性查表时都要去掉类名前缀。
function M.path_of(obj)
    local s = M.full_name(obj)
    return s:match('^%S+%s+(.+)$') or s
end

-- 多行文本折成一句话：按行切、去空行、用中文分号连接，
-- 并清掉“句号后面又跟分号”这类重复标点，避免念出「。；」。
function M.lines(text)
    if type(text) ~= 'string' then return text end
    local parts = {}
    for line in (text .. '\n'):gmatch('([^\r\n]*)[\r\n]') do
        line = M.trim(line)
        if line ~= '' then parts[#parts + 1] = line end
    end
    if #parts == 0 then return '' end
    local s = table.concat(parts, '；')
    s = s:gsub('。；', '。')
    s = s:gsub('！；', '！')
    s = s:gsub('？；', '？')
    s = s:gsub('；；+', '；')
    s = s:gsub('，；', '，')
    return (s:gsub('；$', ''))
end

function M.is_visible(obj)
    local v = M.call(obj, 'IsVisible')
    if type(v) == 'boolean' then return v end
    -- ESlateVisibility: Visible=0, Collapsed=1, Hidden=2, HitTestInvisible=3, SelfHitTestInvisible=4
    local vis = M.call(obj, 'GetVisibility')
    if type(vis) == 'number' then return vis == 0 or vis == 3 or vis == 4 end
    return false
end

function M.outer(obj, levels)
    levels = levels or 1
    local cur = obj
    for _ = 1, levels do
        cur = M.call(cur, 'GetOuter')
        if cur == nil then return nil end
    end
    return cur
end

-- 设计期占位符/模板文本，不能读给用户。
function M.is_placeholder(text)
    if text == nil then return true end
    local t = M.trim(text)
    if t == '' then return true end
    -- 字体缺字时 UMG 会画出“控件图示/私用区”字符（实测 🌀 类乱码显示成 ␯），
    -- 读出来纯噪音：U+2400..U+242F（控制图示）与 U+E000..U+F8FF（私用区）。
    if t:find('\226\144[\128-\175]') then return true end
    if t:find('\238') or t:find('\239\163[\128-\191]') then return true end
    -- 本地化表缺项：游戏里真实出现过 "<MISSING STRING TABLE ENTRY>"，
    -- 读出来只是噪音。
    if t:find('MISSING STRING TABLE ENTRY', 1, true) then return true end
    if #t <= 1 and not t:match('^%d$') then return true end
    if t:match('^[XxWwAa]+$') then return true end
    if t:match('^[XxWwAa]+[%s%d%.]*$') then return true end
    local exact = {
        ['文本块'] = true,
        ['Text Block'] = true,
        ['TextBlock'] = true,
        ['Button Text'] = true,
        ['NEW'] = true,
        ['None'] = true,
        ['Level {0}'] = true,
        ['New Text Block'] = true,
    }
    if exact[t] then return true end
    -- 方向箭头是装饰：设置行靠 NavText/ValueText 已经能读全。
    if t == '◀' or t == '▶' or t == '▲' or t == '▼' or t == '△' or t == '▽' then return true end
    return false
end

-- 桌面/HUD 的固定标签（中/英/日界面都可能出现）：这些文字会混进“选项”候选里，
-- 但它们不是可选项，统一按文字排除。按语言不用改代码。
M.HUD_NOISE = {
    ['更改'] = true, ['就是它了'] = true, ['接受'] = true, ['查看手牌'] = true, ['查看状态'] = true,
    ['选吧'] = true, ['移动'] = true, ['選択'] = true, ['決定 / 引く'] = true,
    ['Change'] = true, ['Change it'] = true, ['Accept'] = true, ['Check hand'] = true, ['Check status'] = true,
    ['Select'] = true, ['Move'] = true, ['That one'] = true,
    ['変更'] = true, ['これにする'] = true, ['受け取る'] = true, ['手札を見る'] = true, ['状態確認'] = true,
    ['選ぶ'] = true, ['移動'] = true,
}

-- 酒瓶确认标记（“就是它了 / 更改”）：用于 state 判断当前是不是选酒瓶阶段。
-- 右半边的确认词会随规则变化（就是它了 / 接受 / …），这里把见过的都列上；
-- 真正的兜底是 state 里只认「更改」那一侧。
M.BOTTLE_MARK = {
    ['就是它了'] = true, ['更改'] = true, ['接受'] = true,
    ['That one'] = true, ['Change'] = true, ['Change it'] = true, ['Accept'] = true,
    ['これにする'] = true, ['変更'] = true, ['受け取る'] = true,
}

function M.is_hud_noise(text)
    local t = M.trim(text or '')
    if t == '' then return true end
    if M.HUD_NOISE[t] then return true end
    if t:match('^[%d%+%-%./×xX]+$') ~= nil then return true end
    -- 纯标点（例如选项列表里的「？」「！」）没有任何信息。
    -- 注意 %p 只含 ASCII 标点，中文全角标点要单独列。
    if t:match('^[%p%s]+$') ~= nil then return true end
    if t:match('^[？?！!。．，,、：:；;…·・—－—]+$') ~= nil then return true end
    return false
end

function M.now_ms()
    -- 注意：这里的 os.clock 是 CPU 时间，只适合粗略保护期；
    -- 要测延迟请用 M.clock_ms()（实测 UE4SS 的 os.clock 是墙钟，1 秒延迟后差 1.009）。
    return os.time() * 1000
end

-- 单调墙钟毫秒（相对进程启动），只用于测延迟/间隔，不要与 os.time 混用。
function M.clock_ms()
    return os.clock() * 1000
end

return M
