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
local BUFFERED = { story = true, choice = true, rule = true, panel = true }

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

-- ── 四级语音优先级 + NVDA/SAPI 原生排队 ───────────────────────────────────
-- 语音桥支持两条指令：
--   SPEAK|<文本> ：先调 Nvda.Stop() 再说（立即打断，0 延迟响应玩家按键）；
--   QUEUE|<文本> ：不调 Nvda.Stop()，直接交给 NVDA/SAPI 原生队列无缝衔接，
--                  按玩家自己的真实语速连续念完，绝不掐死前句、绝不丢弃。
--
-- 四级优先级（与作者对齐）：
--   P0（最高 · 立即打断 SPEAK|）：玩家主动操作、焦点手动切换、3D 撞墙与准星锁定
--       kind = 'ui' / 'nav' / 'urgent' 或 force = true
--   P1（高 · 排队不丢弃 QUEUE|）：剧情台词（kind = 'story'）
--   P2（中 · 排队不丢弃 QUEUE|）：实时规则、卡牌/解锁、灵魂 BUFF、升级结算、弹窗、核心阶段
--       kind = 'rule' / 'choice' / 'panel' / 'phase' / 'card' / 'modal' / 默认 nil
--   P3（低 · 忙时跳过、闲时 QUEUE|）：3D 走近提醒、行进纠偏、靠近门提示
--       kind = 'ambient'
local queue = {}
local busy_until = 0
local recent_at = {}

local IMMEDIATE_KINDS = { ui = true, nav = true, urgent = true }

local function text_len(text)
    local ok, n = pcall(utf8.len, text)
    if ok and n ~= nil then return n end
    return #text
end

-- 仅用于估算 NVDA 是否正在忙（供 P3 ambient 决定是否跳过），不用于延迟投递 P1/P2。
local function estimate_ms(text)
    local n = text_len(text)
    local ms = 300 + n * 85
    if ms < 500 then ms = 500 end
    if ms > 9000 then ms = 9000 end
    return ms
end

local function deliver(text, kind, interrupt)
    local now_ms = U.clock_ms()
    last_text, last_at = text, os.time()
    recent_at[text] = now_ms
    local est = estimate_ms(text)
    if interrupt then
        busy_until = now_ms + est
    else
        local base = busy_until > now_ms and busy_until or now_ms
        busy_until = math.min(base + est, now_ms + 20000)
    end
    remember(text, kind)
    say_record(text, kind)
    if CFG.latency_log then
        U.log('speak@ %.0f [%s/%s] %s', now_ms, interrupt and 'INT' or 'QUE', tostring(kind or '-'), text:sub(1, 40))
    end
    local cmd = interrupt and 'SPEAK|' or 'QUEUE|'
    return append(cmd .. text)
end

function M.speak(text, kind, force)
    text = U.trim(text)
    if text == '' then return false end
    if not M.queue_path then return false end
    text = text:gsub('[\r\n]+', ' ')
    local now_ms = U.clock_ms()
    local is_p0 = (force == true) or (kind ~= nil and IMMEDIATE_KINDS[kind] == true)

    -- 用户按 F6 停止后的短静音窗口：只有明确按键反馈（P0）允许出声。
    if muted_until ~= nil and now_ms < muted_until then
        if not is_p0 then return false end
    end

    -- 近期去重（防同一句在队列里连发两遍；R/强制重读走 force 不受限）
    local win_ms = (kind == 'story') and 12000 or 1800
    local prev_ms = recent_at[text]
    if not force and prev_ms ~= nil and (now_ms - prev_ms) <= win_ms then
        return true
    end
    -- 定期清理过期去重记录
    if (now_ms % 5000) < 150 then
        for k, t in pairs(recent_at) do
            if now_ms - t > 15000 then recent_at[k] = nil end
        end
    end

    -- P0：玩家主动操作 / 紧急安全提示 → 立即打断并播报
    if is_p0 then
        queue = {}
        return deliver(text, kind, true)
    end

    -- P3：低优先级环境提示 → NVDA 正在念 P0/P1/P2 时直接跳过，绝不排队添乱
    if kind == 'ambient' then
        if now_ms < busy_until then return false end
        return deliver(text, kind, false)
    end

    -- P1（story）与 P2（rule/choice/panel/phase/card/modal/默认 nil）：
    -- 全部走 NVDA/SAPI 原生队列（QUEUE|），绝不互相掐死、绝不丢弃！
    return deliver(text, kind, false)
end

-- 原生队列由 SpeechBridge/NVDA 自身按真实语速调度，tick 仅作兼容保留。
function M.tick()
    return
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

-- 触发空间/提示短音效（走语音桥内置 WinMM 立体声合成，不干扰语音队列）。
function M.sfx(kind, ...)
    if type(kind) ~= 'string' or kind == '' then return false end
    local n = select('#', ...)
    if n == 0 then
        return append('SFX|' .. kind)
    end
    local args = { 'SFX', kind }
    for i = 1, n do
        args[#args + 1] = tostring(select(i, ...))
    end
    return append(table.concat(args, '|'))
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
