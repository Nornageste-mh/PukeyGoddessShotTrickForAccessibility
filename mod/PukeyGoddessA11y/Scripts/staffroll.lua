-- staffroll.lua：制作人员（Staff Roll）分页朗读。
--
-- 画面上的滚动字幕是蓝图从数据表直接渲染出来的，没有任何可读的 TextBlock
-- （实测 WB_Credits_C 里只有标题「制作人员」、返回按钮和 ▲▼ 三个文本），
-- 所以这里用导出的数据表 staffroll_data.lua（来源 DT_StaffRoll）分页朗读。
-- 翻页键：config.keys.credits_prev / credits_next，默认逗号、句号。
--
-- 数据格式：每行是 "左\t中\t右"（制表符分隔），空栏为空串。
-- 左栏是职位、右栏是人名，中栏是标题（CAST、Theme Song 这类）；只有一栏时念那一栏。
local L = require('lang')
local U = require('util')
local S = require('speech')
local CFG = require('config')
local DATA = require('staffroll_data')

local M = {}

-- 每页念多少行：8 行大约 20 秒，太长会让人等得不耐烦；想听全可以按句号一直翻。
M.PAGE_ROWS = 8

M.page = 1
M._seen = false

local KEY_LABELS = {
    OEM_COMMA = 'key_comma', COMMA = 'key_comma',
    OEM_PERIOD = 'key_period', PERIOD = 'key_period',
}

local function key_label(name, default)
    local raw = (CFG.keys or {})[name]
    if raw == nil then raw = default end
    if type(raw) ~= 'string' then return tostring(raw) end
    local k = KEY_LABELS[raw:upper()]
    if k ~= nil then return L.t(k) end
    return raw
end

local function is_live(w)
    local p = U.path_of(w)
    if p == nil or p == '' then return false end
    -- 关卡里的活控件路径是 /Engine/Transient...；/Game/... 是设计期模板。
    if not p:find('^/Engine/Transient') then return false end
    return U.is_visible(w)
end

function M.visible()
    local ok, list = pcall(function() return FindAllOf('WB_Credits_C') end)
    if not ok or type(list) ~= 'table' then return false end
    for _, w in ipairs(list) do
        if is_live(w) then return true end
    end
    return false
end

function M.pages()
    local n = tonumber(DATA.count) or #DATA.rows
    return math.max(1, math.ceil(n / M.PAGE_ROWS))
end

local function row_text(line)
    if type(line) ~= 'string' then return nil end
    local a, b, c = line:match('^(.-)\t(.-)\t(.-)$')
    if a == nil then return nil end
    a, b, c = U.trim(a), U.trim(b), U.trim(c)
    if b ~= '' then return b end
    if a ~= '' and c ~= '' then return L.t('credits_pair', a, c) end
    if a ~= '' then return a end
    if c ~= '' then return c end
    return nil
end

local function page_text()
    local pages = M.pages()
    local first = (M.page - 1) * M.PAGE_ROWS + 1
    local last = M.page * M.PAGE_ROWS
    if last > DATA.count then last = DATA.count end
    local sep = L.t('list_sep')
    -- 标题/页码本身以句号结尾，直接拼，不要再加“；”，否则会念成「。；」。
    local head = L.t('credits_title', DATA.count) .. L.t('credits_page', M.page, pages)
    local rows = {}
    for i = first, last do
        local t = row_text(DATA.rows[i])
        if t ~= nil then rows[#rows + 1] = t end
    end
    local body = head
    if #rows > 0 then body = body .. table.concat(rows, sep) .. sep end
    return body .. L.t('credits_hint',
        key_label('credits_prev', 'OEM_COMMA'), key_label('credits_next', 'OEM_PERIOD'))
end

-- 当前页文本；不在制作人员界面时返回 nil。
function M.read(w)
    if not M.visible() then return nil end
    local pages = M.pages()
    if M.page < 1 then M.page = 1 end
    if M.page > pages then M.page = pages end
    return page_text()
end

function M.next()
    if not M.visible() then return nil end
    if M.page >= M.pages() then return L.t('credits_last') end
    M.page = M.page + 1
    return M.read()
end

function M.prev()
    if not M.visible() then return nil end
    if M.page <= 1 then return L.t('credits_first') end
    M.page = M.page - 1
    return M.read()
end

function M.reset()
    M.page = 1
end

function M.status()
    return M.read() or L.t('no_menu')
end

-- 界面打开的第一拍自动念第 1 页；关闭时复位，下次打开又从头开始。
function M.tick()
    if CFG.credits_tick == false then return end
    local vis = M.visible()
    if vis and not M._seen then
        M._seen = true
        M.page = 1
        local t = M.read()
        if t ~= nil then S.speak(t, 'ui', true) end
        return
    end
    if not vis then
        M._seen = false
    end
end

return M
