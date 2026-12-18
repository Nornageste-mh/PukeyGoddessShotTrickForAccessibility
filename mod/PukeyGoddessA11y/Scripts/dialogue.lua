-- 引擎级对话读取（UE 5.8 / 酒鬼女神的酒诡）。
--
-- 为什么用 BCS_DialogueSubsystem：
--   * 它是 UWorld 子系统，常驻，不随 UI 控件生成/销毁而失效；
--   * CurrentDialogueText 是“整句”FText，打字机逐字显示只发生在控件上，
--     子系统里的文本一次到位，不会读到半句；
--   * CurrentDialogueRequest 还带 Speaker / RequestID / Style / TextSpeed；
--   * CurrentDialogueVoice 有效即表示这句有配音（用于“有配音就不自动读”）。
-- 读属性不会触发蓝图反射，已实测 FindFirstOf + 属性直读 + IsValid 稳定。
local M = {}

local U = require('util')
local L = require('lang')
local S = require('speech')
local CFG = require('config')

local SUBSYSTEM_CLASS = 'BCS_DialogueSubsystem'

local cached = nil
local last_reqid = nil
local last_text = ''
local last_spoke_at = 0
local spoken = {}      -- 最近读过的时间戳，防止同一句反复读

local function is_valid(obj)
    if type(obj) ~= 'userdata' then return false end
    local ok, v = pcall(function() return obj:IsValid() end)
    return ok and v == true
end

local function ftext(v)
    if type(v) ~= 'userdata' then return nil end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == 'string' then return s end
    return nil
end

local function subsystem()
    if is_valid(cached) then return cached end
    cached = nil
    local ok, obj = pcall(function() return FindFirstOf(SUBSYSTEM_CLASS) end)
    if ok and is_valid(obj) then cached = obj end
    return cached
end

local function now_ms()
    return os.time() * 1000
end

-- 当前是否有“人声文件”在播放。语音资产都在 /Audio/Voice/ 下，
-- 其它 BGM/音效不会误判。
function M.voice_playing()
    local ok, list = pcall(function() return FindAllOf('AudioComponent') end)
    if not ok or list == nil then return false end
    for _, c in ipairs(list) do
        local okp, playing = pcall(function() return c:IsPlaying() end)
        if okp and playing == true then
            local oks, snd = pcall(function() return c.Sound end)
            if oks and is_valid(snd) then
                local p = U.path_of(snd) or ''
                if p:find('/Audio/Voice/', 1, true) then return true end
            end
        end
    end
    return false
end

-- 读取当前对话状态；子系统不存在时返回 nil（加载中/菜单里）。
function M.read()
    local ds = subsystem()
    if ds == nil then return nil end
    local r = { has_voice = false }
    local ok, v = pcall(function() return ds.CurrentDialogueText end)
    if ok then r.text = ftext(v) end
    ok, v = pcall(function() return ds.bDialogueVisible end)
    if ok then r.visible = v == true end
    ok, v = pcall(function() return ds.DialogueRequestId end)
    if ok then r.reqid = tonumber(v) end
    -- CurrentDialogueVoice 是本地化性别元数据（DialogueVoice 类），每句都有，
    -- 不能代表有没有配音；真正的判断放到 tick 里看实际播放的人声。
    ok, v = pcall(function() return ds.CurrentDialogueVoice end)
    if ok and is_valid(v) then r.voice_meta = U.path_of(v) end
    ok, v = pcall(function() return ds.CurrentDialogueRequest end)
    if ok and type(v) == 'userdata' then
        local ok2, sp = pcall(function() return v.Speaker end)
        if ok2 then r.speaker = ftext(sp) end
        local ok3, st = pcall(function() return v.Style end)
        if ok3 and type(st) == 'number' then r.style = st end
        -- 请求里的 Text 是“整句原文”，在请求创建时就写好，不受打字机影响。
        local ok4, rt = pcall(function() return v.Text end)
        if ok4 then r.request_text = ftext(rt) end
    end
    return r
end

local function is_extension(a, b)
    if a == nil or b == nil or a == '' or b == '' then return false end
    return #b > #a and b:sub(1, #a) == a
end

-- 同一请求内“只长出半句”的情况需要等稳定两拍再读（见 tick 里的 pending）。
local pending_text, pending_ticks = nil, 0

-- 每帧调用：发现新句就朗读，返回刚读的文本（没有新句返回 nil）。
-- 关键：优先用 CurrentDialogueRequest.Text（请求创建时就是整句），
-- 这样不必等控件上的打字机把字一个个吐完，朗读延迟只受轮询间隔影响。
function M.tick()
    local r = M.read()
    if r == nil then return nil end
    if r.visible == false then return nil end

    local req_text = U.trim(r.request_text or '')
    if U.is_placeholder(req_text) then req_text = '' end
    local live_text = U.trim(r.text or '')
    if U.is_placeholder(live_text) then live_text = '' end
    local text = req_text ~= '' and req_text or live_text
    if text == '' then return nil end

    local same_req = (r.reqid ~= nil and last_reqid ~= nil and r.reqid == last_reqid)
    if same_req and text == last_text then
        pending_text, pending_ticks = nil, 0
        return nil
    end

    -- 没有请求原文、同一请求内文本变长：等它连续两拍不再变化再读，
    -- 既不会漏掉整句，也不会把半句念出来。
    if same_req and req_text == '' and is_extension(last_text, text) then
        if pending_text == text then
            pending_ticks = pending_ticks + 1
        else
            pending_text, pending_ticks = text, 0
        end
        if pending_ticks < 2 then return nil end
    end
    pending_text, pending_ticks = nil, 0

    local stamp = now_ms()
    if spoken[text] ~= nil and stamp - spoken[text] < 4000 then
        last_reqid, last_text = r.reqid, text
        return nil
    end

    if CFG.latency_log then
        U.log('dialogue: new req=%s live_len=%d req_len=%d at=%.3f',
            tostring(r.reqid), #live_text, #req_text, os.clock())
    end
    last_reqid, last_text = r.reqid, text
    spoken[text] = stamp
    last_spoke_at = stamp

    if CFG.auto_story ~= 'all' then
        r.has_voice = M.voice_playing()
        if r.has_voice then U.log('dialogue: voice playing, skip: %s', text:sub(1, 40)) end
    end
    if r.has_voice and CFG.auto_story ~= 'all' then
        U.log('dialogue: voiced, silent: %s', text:sub(1, 80))
        return text
    end
    S.speak(text, 'story')
    U.log('dialogue: %s', text:sub(1, 120))
    return text
end

-- 注视/靠近可交互物时，引擎会给出提示句（例：“这是通往厕所的门。现在似乎打不开。”）。
-- 这是原生交互提示，比 UI 上的 FocusingText 完整，也不需要模拟鼠标悬停。
local last_approach = ''

function M.approach_text()
    local ds = subsystem()
    if ds == nil then return '' end
    local ok, v = pcall(function() return ds:GetApproachMessage() end)
    if not ok then return '' end
    local s = ftext(v) or ''
    s = U.trim(s)
    if U.is_placeholder(s) then return '' end
    return s
end

-- 提示句变化时朗读；返回刚读的文本，没有变化返回 nil。
function M.tick_approach()
    local text = M.approach_text()
    if text == last_approach then return nil end
    last_approach = text
    if text == '' then return nil end
    S.speak(text, 'ambient')
    U.log('approach: %s', text:sub(1, 120))
    return text
end

-- 供 story.lua 去重：UI 扫到的同一句不再二次朗读。
function M.current_text()
    return last_text
end

function M.re_read()
    -- 重读只读重读缓冲区（剧情/选项），没有才退回“当前台词”。
    if S.re_read() then return end
    local r = M.read()
    local text = r and U.trim(r.text or '') or ''
    if text == '' then
        S.speak(L.t('reread_empty'), 'ui')
        return
    end
    S.speak(text, 'story', true)
    U.log('dialogue: re-read %s', text:sub(1, 120))
end

function M.status_suffix()
    local r = M.read()
    if r == nil then return L.t('dialogue_off') end
    local parts = {}
    if r.text and r.text ~= '' then
        parts[#parts + 1] = L.t('current_line', r.text)
    else
        parts[#parts + 1] = L.t('no_line')
    end
    parts[#parts + 1] = r.has_voice and L.t('voice_yes') or L.t('voice_no')
    return table.concat(parts, '，')
end

return M
