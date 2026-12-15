-- 剧情/选项缓冲与 1 秒保护。
-- 设计语义（用户确认）：
--   * 缓冲只保留“最新一条”可重读文本；
--   * 新句在保护期内出现 -> 排队，不覆盖；
--   * 被保护句消失满 protect_ms 后，若队列仍有内容，保护继续延长，直到可推进；
--   * 选项自动朗读，与剧情共享缓冲；
--   * 有配音句默认静默（voiced=true 时不自动读），但仍进入缓冲。
local M = {}

local U = require('util')
local L = require('lang')
local S = require('speech')
local CFG = require('config')
local Dialogue = require('dialogue')

local current = nil          -- { text, voiced, hidden_at, choice }
local queue = {}             -- 等待成为 current 的句子
local protected_until = 0
local last_seen_text = nil
local pending_text = nil
local pending_hits = 0
local last_choice_sig = nil
local tick_count = 0

-- 选项正在显示时为 true：此时 focus 不要再念一遍「选项；…；当前：…」。
M.choice_shown = false
function M.choice_active() return M.choice_shown == true end

local function now_ms()
    -- 墙钟毫秒；os.clock 是 CPU 时间，不能用于 1 秒保护期。
    return os.time() * 1000
end

function M.set_enabled(v)
    M.enabled = v and true or false
end

local function speak_line(line, force)
    if line == nil then return end
    if not M.enabled and not force then return end
    if line.voiced and CFG.auto_story ~= 'all' then
        U.log('story: voiced, silent: %s', line.text:sub(1, 80))
        return
    end
    S.speak(line.text, line.choice and 'choice' or 'story')
end

local function promote_if_ready()
    if current == nil then
        if #queue > 0 then
            current = table.remove(queue, 1)
            protected_until = 0
            speak_line(current, current.force)
        end
        return
    end
    if current.hidden_at == nil then return end
    if now_ms() < protected_until then return end

    -- 队列还有内容时延长保护，避免“新句还没轮到就被下一条顶掉”。
    if #queue == 0 then
        -- 没有排队句：保护期结束即可，current 仍保留供重读。
        return
    end
    current = table.remove(queue, 1)
    current.hidden_at = nil
    protected_until = 0
    speak_line(current, current.force)
end

function M.push(text, opts)
    text = U.trim(text)
    if text == '' then return end
    if text:find('MISSING STRING TABLE', 1, true) then return end
    opts = opts or {}

    -- 对话子系统已经读过这一句（整句），UI 扫到的半句/分行版不再重复朗读。
    if not opts.choice then
        local cur = Dialogue.current_text()
        if cur ~= '' and (text == cur
            or text:sub(1, #cur) == cur
            or cur:sub(1, #text) == text) then
            U.log('story: skip (dialogue already read): %s', text:sub(1, 60))
            return
        end
    end
    local line = {
        text = text,
        voiced = opts.voiced ~= false,
        choice = opts.choice or false,
        force = opts.force or false,
    }
    local now = now_ms()

    if current == nil then
        current = line
        protected_until = 0
        speak_line(current, current.force)
        return
    end

    -- 保护期内，或队列里已有等待句：新句排队。
    if (current.hidden_at ~= nil and now < protected_until) or #queue > 0 then
        queue[#queue + 1] = line
        U.log('story: queued (%d): %s', #queue, text:sub(1, 60))
        return
    end

    -- 旧句仍在显示、但文本已经换了：把旧句标记为消失，从此刻起保护 1s。
    if current.hidden_at == nil then
        current.hidden_at = now
    end
    protected_until = now + CFG.protect_ms
    queue[#queue + 1] = line
    U.log('story: protected old, queued new: %s', text:sub(1, 60))
end

function M.mark_hidden()
    if current and current.hidden_at == nil then
        current.hidden_at = now_ms()
        protected_until = current.hidden_at + CFG.protect_ms
        U.log('story: hidden, protect until +%dms', CFG.protect_ms)
    end
end

function M.re_read()
    -- 统一走 speech 的重读缓冲区：只包含剧情与选项。
    if S.re_read() then return end
    promote_if_ready()
    if current == nil then
        S.speak(L.t('reread_empty'))
        U.log('story: re-read empty')
        return
    end
    S.speak(current.text, current.choice and 'choice' or 'story')
    U.log('story: re-read: %s', current.text:sub(1, 100))
end

function M.status()
    return {
        text = current and current.text or '',
        queued = #queue,
        protected = current and current.hidden_at ~= nil and now_ms() < protected_until or false,
        voiced = current and current.voiced or false,
    }
end

-- 从一个 UMG 根控件收集其子 TextBlock/RichTextBlock 文本。
local function owned_texts(root)
    local out, seen = {}, {}
    local function visit(class_name)
        local objs = U.safe(function() return FindAllOf(class_name) end, nil) or {}
        for _, obj in ipairs(objs) do
            if U.is_visible(obj) then
                local cur, hit = obj, false
                for _ = 1, 8 do
                    cur = U.call(cur, 'GetOuter')
                    if cur == nil then break end
                    if cur == root then hit = true; break end
                end
                if hit then
                    local text = U.trim(U.text_of(obj))
                    if not U.is_placeholder(text) and not seen[text] then
                        seen[text] = true
                        out[#out + 1] = text
                    end
                end
            end
        end
    end
    visit('TextBlock')
    visit('RichTextBlock')
    return out
end

local function find_visible(class_name)
    local w = U.safe(function() return FindFirstOf(class_name) end, nil)
    if w and U.is_visible(w) then return w end
    return nil
end

local function owned_by(obj, needle)
    local cur = obj
    for _ = 1, 8 do
        cur = U.call(cur, 'GetOuter')
        if cur == nil then break end
        local name = U.full_name(cur)
        if name and name:find(needle, 1, true) then return true end
    end
    return false
end

local function same_line(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    -- 打字机逐字显示：新旧文本互为前缀，视为同一句。
    return b:sub(1, #a) == a or a:sub(1, #b) == b
end

-- 从 UI.tick 已经扫到的条目中提取剧情，绝不额外查 UObject。
-- 这是当前唯一稳定的采集方式：F2 同路径扫描可长期存活，
-- 而 FindFirstOf(root) / Story 自己再 FindAllOf 会在转场时崩游戏。
function M.observe(items)
    if type(items) ~= 'table' then return end

    -- 选项：与剧情共享同一个缓冲；即使 auto_story=off 也强制朗读。
    -- WB_Choise 下既有按钮文字，也有金币/数值等装饰文本，必须去掉数字与重复项。
    local choices, choice_seen = {}, {}
    for _, item in ipairs(items) do
        local o = item.owner or ''
        local t = U.trim(item.text or '')
        local is_noise = U.is_hud_noise(t)
            or o:find('Score', 1, true) ~= nil
            or o:find('Coin', 1, true) ~= nil
            or o:find('DrinkDeckBonus', 1, true) ~= nil
        local ghost = (t == '？' or t == '?' or U.is_placeholder(t) == true)
        if o:find('WB_Choise', 1, true) and t ~= '' and not is_noise and not ghost
            and not choice_seen[t] then
            choice_seen[t] = true
            choices[#choices + 1] = t
        end
    end
    -- 酒瓶界面也是 WB_Choise，但它只有「更改 / 就是它了」两块；
    -- 那不是剧情选项，交给 focus 念「左：更改，右：就是它了」，否则同一个界面会被念两遍。
    local bottle_only = #choices > 0
    for _, t in ipairs(choices) do
        if not U.BOTTLE_MARK[t] then bottle_only = false end
    end
    if bottle_only then choices = {} end
    local choice_sig = table.concat(choices, '\n')
    if choice_sig ~= M.choice_sig then
        M.choice_sig = choice_sig
        M.choice_shown = (#choices > 0)
        if #choices > 0 and CFG.auto_choices ~= false then
            local rest, n = {}, #choices
            if n > 1 then
                for i = 2, n do rest[#rest + 1] = choices[i] end
            end
            local text = n > 1 and L.t('choice_list', n, 1, choices[1], table.concat(rest, '、'))
                or L.t('choice_single', choices[1])
            M.push(text, { choice = true, voiced = false, force = true })
        end
    end

    local text = nil
    for _, item in ipairs(items) do
        local o = item.owner or ''
        if o:find('WB_MainGame_DialogueText', 1, true) then
            text = item.text
            break
        end
    end
    if text == nil or text == '' then
        pending_text = nil
        pending_hits = 0
        return
    end
    text = U.trim(text)
    if text == last_seen_text then return end

    -- 打字机效果：同一句会逐帧变长。连续两次扫描（约 1.4s）文本稳定后
    -- 才提交，避免把“这”“太好”这种半句读出来。
    if text == pending_text then
        pending_hits = pending_hits + 1
    else
        pending_text = text
        pending_hits = 1
    end
    if pending_hits < 2 then return end

    if same_line(last_seen_text, text) then
        -- 同一句在逐字变长：只更新缓存，不重复入队。
        last_seen_text = text
        pending_text = nil
        pending_hits = 0
        if current and same_line(current.text, text) then
            current.text = text
        end
        return
    end
    last_seen_text = text
    pending_text = nil
    pending_hits = 0
    M.push(text, { voiced = true })
end

function M.poll_once()
    -- 只有剧情根存在时才扫描（不在电影/加载阶段遍历对象树）。
    local root = find_visible('WB_SharedDialogue_C')
    if not root then
        if last_seen_text ~= nil then
            last_seen_text = nil
            M.mark_hidden()
        end
        return false
    end

    local objs = U.safe(function() return FindAllOf('TextBlock') end, nil) or {}
    local parts = {}
    for _, obj in ipairs(objs) do
        if U.is_visible(obj) and owned_by(obj, 'WB_MainGame_DialogueText') then
            local text = U.trim(U.text_of(obj))
            if text ~= '' and not U.is_placeholder(text) then
                parts[#parts + 1] = text
            end
        end
    end

    local dlg_text = #parts > 0 and table.concat(parts, ' ') or nil
    if dlg_text and dlg_text ~= last_seen_text then
        last_seen_text = dlg_text
        M.push(dlg_text, { voiced = true })
        return true
    end
    promote_if_ready()
    return false
end

function M.tick()
    -- 只推进队列，不再扫描 UObject。
    promote_if_ready()
end

-- 事件驱动的剧情采集：不轮询 FindAllOf，避免在电影/关卡切换时
-- 遍历不断变化的对象树导致引擎崩溃。
local hooked = false

local function ftext_to_string(v)
    if v == nil then return '' end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == 'string' then return s end
    ok, s = pcall(function() return tostring(v) end)
    if ok and type(s) == 'string' then return s end
    return ''
end

local function owner_has(self, needle)
    local cur = self
    for _ = 1, 8 do
        cur = U.call(cur, 'GetOuter')
        if cur == nil then break end
        local name = U.full_name(cur)
        if name and name:find(needle, 1, true) then return true end
    end
    return false
end

local function install_hook()
    if hooked then return end
    hooked = true
    local ok, err = pcall(function()
        RegisterHook('/Script/UMG.TextBlock:SetText', function(self, in_text)
            local ok2 = pcall(function()
                local text = U.trim(ftext_to_string(in_text))
                if text == '' or U.is_placeholder(text) then return end
                if owner_has(self, 'WB_MainGame_DialogueText') or owner_has(self, 'WB_SharedDialogue') then
                    U.log('story hook: %s', text:sub(1, 100))
                    M.push(text, { voiced = true })
                elseif owner_has(self, 'WB_Choise') then
                    U.log('choice hook: %s', text:sub(1, 100))
                    M.push(text, { choice = true, voiced = false })
                end
            end)
            if not ok2 then U.log('story hook callback error') end
        end)
    end)
    U.log('story: hook installed=%s err=%s', tostring(ok), tostring(err))
end

-- install_hook()  -- 禁用

return M

