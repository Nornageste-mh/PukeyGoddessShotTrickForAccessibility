-- 调试桥：从磁盘读一小段 Lua，在游戏线程执行，把结果写回。
-- 只用于开发期；发布包默认关闭。它不做 UObject 扫描，空闲时只有文件读取。
local M = {}

local U = require('util')
local CFG = require('config')

local mod_dir
local last_id = nil

function M.set_dir(dir)
    mod_dir = dir
end

local function path(name)
    return mod_dir .. '\\bridge\\' .. name
end

local function write_result(id, status, body)
    local tmp = path('debug_result.tmp')
    local dst = path('debug_result.txt')
    local f = io.open(tmp, 'w')
    if not f then return end
    f:write(tostring(id), '\n', status, '\n', body or '', '\n')
    f:close()
    os.remove(dst)
    os.rename(tmp, dst)
end

function M.tick()
    if CFG.debug_bridge == false or not mod_dir then return end
    local f = io.open(path('debug_cmd.txt'), 'r')
    if not f then return end
    local data = f:read('*a') or ''
    f:close()
    local id, body = data:match('^%s*(%d+)%s*\r?\n(.*)$')
    if not id or id == last_id or body == nil or body == '' then return end
    last_id = id
    -- 先原子改名再执行：即使脚本把游戏打崩，也不会在下次启动时重放。
    local running = path('debug_cmd.running')
    os.remove(running)
    if not os.rename(path('debug_cmd.txt'), running) then return end

    local chunk, err = load(body, 'pukey_bridge', 't', _ENV)
    if not chunk then
        write_result(id, 'COMPILE_ERROR', tostring(err))
        return
    end
    local ok, result = pcall(chunk)
    os.remove(running)
    if ok then
        write_result(id, 'OK', tostring(result))
    else
        write_result(id, 'RUNTIME_ERROR', tostring(result))
    end
end

return M
