-- NVDA 语音桥（外部 C# 进程）的 Lua 端。
local M = {}

local U = require('util')
local CFG = require('config')

local mod_dir
do
    local src = debug.getinfo(1, 'S').source or ''
    local script = src:sub(1, 1) == '@' and src:sub(2) or src
    mod_dir = script:match('^(.*)[/\\]Scripts[/\\][^/\\]+$')
end

M.mod_dir = mod_dir
M.bridge_dir = mod_dir and (mod_dir .. '\\bridge') or nil
M.queue_path = M.bridge_dir and (M.bridge_dir .. '\\speech_queue.txt') or nil
M.status_path = M.bridge_dir and (M.bridge_dir .. '\\speech_status.txt') or nil
M.exe_path = M.bridge_dir and (M.bridge_dir .. '\\SpeechBridge.exe') or nil

local started = false
local last_text = ''
local last_at = 0
-- 用户按 M 之后的静音窗口：这段时间里只有按键反馈（kind == 'ui'）能出声。
local muted_until = 0

-- 重读缓冲区：只有“剧情文本(story)”和“选项(choice)”会进来，其余朗读（局面、
-- 扫描、控件、播报、确认提示）一律不占用缓冲区，R 只读最后一条。
local history = {}
local HISTORY_MAX = 40
local BUFFERED = { story = true, choice = true }

local function remember(text, kind)
    if not BUFFERED[kind] then return false end
    history[#history + 1] = { text = text, at = os.time(), kind = kind }
    while #history > HISTORY_MAX do table.remove(history, 1) end
    return true
end

local function append(line)
    if not M.queue_path then return false end
    local ok, f = pcall(io.open, M.queue_path, 'a')
    if not ok or not f then
        U.log('speech: cannot open queue %s', tostring(M.queue_path))
        return false
    end
    f:write(line .. '\n')
    f:flush()
    f:close()
    return true
end

function M.start()
    if started then return end
    started = true
    if not M.exe_path then
        U.log('speech: cannot resolve mod dir')
        return
    end
    local ok, exists = pcall(io.open, M.exe_path, 'r')
    if not ok or not exists then
        U.log('speech: bridge exe missing: %s', M.exe_path)
        return
    end
    exists:close()
    local cmd = string.format('start "" /min "%s" --dir "%s"', M.exe_path, M.bridge_dir)
    U.log('speech: starting bridge')
    pcall(os.execute, cmd)
end

-- kind: 'story' / 'choice' 才进重读缓冲区；其它调用不传。
-- 开发期字幕稿：把每一条真正投递给语音桥的文本按时间记到 bridge\say.log，
-- 用于“盲人视角”回放（say_log = true 时才写，正式包默认关）。
local say_path = M.bridge_dir and (M.bridge_dir .. '\\say.log') or nil

local function say_record(text, kind)
    if say_path == nil or CFG.say_log ~= true then return end
    local ok, f = pcall(io.open, say_path, 'a')
    if not ok or not f then return end
    f:write(string.format('[%s]%s %s\n', os.date('%H:%M:%S'), kind and ('/' .. kind) or '', text:gsub('[\r\n]+', ' ')))
    f:flush()
    f:close()
end

-- ── 朗读排程 ─────────────────────────────────────────────────────────────
-- 语音桥每收到一条 SPEAK 就先 Stop 掉上一条，所以「长句还没念完就被下一条掐掉」
-- 是所有长播报的共同问题（回合结算、选杯三杯、酒瓶三瓶……）。
-- 这里按「预估朗读时长」排队：上一条没念完就先攒着，攒着的每拍放一条。
-- 用户主动按键（kind == 'ui'）和剧情/选项不排队——按键必须立刻有反应，
-- 剧情是玩家正等着听的东西，宁可打断前一條播报。
local queue = {}
local QUEUE_MAX = 4
local QUEUE_TTL = 8000
local busy_until = 0

local function text_len(text)
    local ok, n = pcall(utf8.len, text)
    if ok and n ~= nil then return n end
    return #text
end

-- NVDA 中文大约 10 字/秒，加 0.3 秒启动开销；长句封顶 7 秒（再长就让它被打断）。
local function estimate_ms(text)
    local n = text_len(text)
    local ms = 300 + n * 100
    if ms < 600 then ms = 600 end
    if ms > 7000 then ms = 7000 end
    return ms
end

local function deliver(text, kind)
    last_text, last_at = text, os.time()
    busy_until = U.clock_ms() + estimate_ms(text)
    remember(text, kind)
    say_record(text, kind)
    if CFG.latency_log then
        -- 与语音桥日志对齐：桥在同一次投递里打印 "speak ... text=..."，
        -- 两者相减就是“排队 → NVDA”的交接时间（我们能控制的那一段）。
        U.log('speak@ %.0f %s', U.clock_ms(), text:sub(1, 40))
    end
    return append('SPEAK|' .. text)
end

function M.speak(text, kind, force)
    text = U.trim(text)
    if text == '' then return false end
    if not M.queue_path then return false end
    text = text:gsub('[\r\n]+', ' ')
    local now = os.time()
    -- 剧情台词在界面上会停留很久，游戏偶尔会把它再推一次；窗口给长一点，
    -- 避免同一句台词八秒后又念一遍。
    -- 用户按 M 叫停后的一小段时间里，只有明确按键反馈才允许出声：
    -- 否则自动播报/延迟补报会在「别念了」之后接着念，听起来像没听懂指令。
    if muted_until ~= nil and U.clock_ms() < muted_until then
        local explicit = force or kind == 'ui'
        if not explicit then return false end
    end
    -- 按键触发的朗读在 5 秒内重按会一声不出，玩家会以为键坏了：压到 2 秒。
    local window = (kind == 'story') and 14 or 2
    if not force and text == last_text and now - last_at <= window then
        return true -- 同一句不重念（R 键重读走 force，不受影响）
    end
    -- 没传 kind 的多是状态播报/延迟回调：排队会互相覆盖，直接说。
    local immediate = force or kind == nil or kind == 'ui' or kind == 'story' or kind == 'choice'
    if immediate then
        -- 立即类（按键反馈、剧情、选项）插播，但不丢掉还在排队的阶段播报：
        -- 那些信息玩家还没听过，扔了就再也听不到了。
        return deliver(text, kind)
    end
    if U.clock_ms() >= busy_until then return deliver(text, kind) end
    -- 排队：同一个 kind 只留最新的一条（旧的状态已经过时了）。
    for i = #queue, 1, -1 do
        if queue[i].kind == kind then table.remove(queue, i) end
    end
    queue[#queue + 1] = { text = text, kind = kind, t = U.clock_ms() }
    while #queue > QUEUE_MAX do table.remove(queue, 1) end
    last_text, last_at = text, now
    if CFG.latency_log then U.log('speak~ queued %s', text:sub(1, 40)) end
    return true
end

-- 主循环每拍调用：上一条念完就放下一条。
-- 排队超过 QUEUE_TTL 的信息一律作废：阶段早就变了，念出来只会误导玩家。
function M.tick()
    if #queue == 0 then return end
    local now = U.clock_ms()
    while #queue > 0 and now - (queue[1].t or 0) > QUEUE_TTL do
        local stale = table.remove(queue, 1)
        U.log('speak~ drop stale %s', tostring(stale and stale.text or ''):sub(1, 30))
    end
    if #queue == 0 then return end
    if now < busy_until then return end
    local item = table.remove(queue, 1)
    if item ~= nil then deliver(item.text, item.kind) end
end

function M.queue_size()
    return #queue
end

-- 重读：只读最后一条进缓冲区的文本（没有就返回 false）。
function M.re_read()
    local last = history[#history]
    if last == nil then return false end
    return append('SPEAK|' .. last.text)
end

function M.last_text()
    local last = history[#history]
    return last and last.text or ''
end

function M.last_kind()
    local last = history[#history]
    return last and last.kind or nil
end

function M.history_size()
    return #history
end

function M.muted()
    return muted_until ~= 0 and U.clock_ms() < muted_until
end

function M.stop()
    -- 停止要真的停：清掉排队、清掉占位，否则几秒后旧播报还会从队列里冒出来。
    queue = {}
    busy_until = 0
    muted_until = U.clock_ms() + 1500
    append('STOP')
end

function M.ping()
    append('PING')
end

function M.status()
    if not M.status_path then return nil end
    local ok, f = pcall(io.open, M.status_path, 'r')
    if not ok or not f then return nil end
    local body = f:read('*a')
    f:close()
    local t = {}
    for k, v in body:gmatch('([%w_]+)=([^\n]*)') do t[k] = v end
    return t
end

return M
