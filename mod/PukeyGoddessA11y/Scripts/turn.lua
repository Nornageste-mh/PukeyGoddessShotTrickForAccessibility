-- 键盘转身：调用 APlayerController:AddYawInput（引擎的输入接口，不是模拟鼠标）。
-- 实测本作 InputYawScale = 2.5，即 AddYawInput(20) ≈ 转 50°。
local M = {}

local U = require('util')
local S = require('speech')
local CFG = require('config')
local L = require('lang')

local DEG_PER_UNIT = 2.5

local STEP_DEG = 15        -- 短按一次转多少
local HOLD_GAP_MS = 320    -- 两次回调间隔小于这个值，认为是按住产生的重复
local HOLD_STEP_DEG = 6    -- 按住时每次回调转多少
local HOLD_REPORT_DEG = 45 -- 按住时每累计多少度报一次

local PITCH_STEP_DEG = 10
local PITCH_HOLD_STEP_DEG = 4
local PITCH_HOLD_REPORT_DEG = 20
local PITCH_MIN_DEG = -60
local PITCH_MAX_DEG = 60

local last_at = 0
local hold_total = 0
local hold_reported = 0

local pitch_last_at = 0
local pitch_hold_total = 0
local pitch_hold_reported = 0

local function pc()
    local p = U.safe(function() return FindFirstOf('BP_PlayerController_MainGame_C') end, nil)
    if p ~= nil and p:IsValid() then return p end
    return nil
end

function M.available()
    return pc() ~= nil
end

function M.yaw()
    local p = pc()
    if p == nil then return nil end
    local r = U.call(p, 'GetControlRotation')
    local y = r ~= nil and U.safe(function() return r.Yaw end, nil) or nil
    if type(y) == 'number' then return y end
    return nil
end

local function normalize_pitch(raw)
    if type(raw) ~= 'number' then return nil end
    local p = raw % 360
    if p > 180 then p = p - 360 end
    return p
end

function M.pitch()
    local p = pc()
    if p == nil then return nil end
    local r = U.call(p, 'GetControlRotation')
    -- UE4SS 4.0.0 (UE5.8) 的 FRotator 表里 Pitch 字段实测是小写 r.pitch（Yaw/Roll 为大写）。
    local raw = r ~= nil and U.safe(function() return r.pitch or r.Pitch end, nil) or nil
    return normalize_pitch(raw)
end

local function set_pitch(new_pitch)
    local p = pc()
    if p == nil then return false, nil end
    local r = U.call(p, 'GetControlRotation')
    if r == nil then return false, nil end
    local yaw = U.safe(function() return r.Yaw end, 0) or 0
    local clamped = new_pitch
    if clamped > PITCH_MAX_DEG then clamped = PITCH_MAX_DEG
    elseif clamped < PITCH_MIN_DEG then clamped = PITCH_MIN_DEG end
    local ok = pcall(function()
        p:SetControlRotation({ Roll = 0, Yaw = yaw, Pitch = clamped, pitch = clamped })
    end)
    return ok, clamped
end

local function pitch_label(deg)
    local d = math.floor(deg + 0.5)
    if d == 0 then return L.t('look_level') end
    if d > 0 then return L.t('look_pitch', d) end
    return L.t('look_pitch_down', -d)
end

local function pitch_target_suffix()
    local ex = require('explore')
    if ex.game_target == nil then return '' end
    local cur = ex.game_target()
    if cur == nil then return '' end
    local status = ex.status and ex.status() or nil
    if type(status) == 'string' and status ~= '' then
        local locked = status:match('([^；]*已对准[^；]*)') or status:match('([^；]*Aimed at[^；]*)') or status:match('([^；]*照準[^；]*)')
        if locked ~= nil and locked ~= '' then return '；' .. locked end
    end
    return ''
end

-- dir: +1 抬头，-1 低头；通过玩家控制器原生 SetControlRotation 调整俯仰角（不模拟鼠标、不受 Y 轴反转影响）。
function M.pitch_step(dir)
    if not M.available() then return nil end
    local cur = M.pitch()
    if cur == nil then return nil end
    local now = U.now_ms()
    local gap = now - pitch_last_at
    pitch_last_at = now

    local step = (gap <= HOLD_GAP_MS) and PITCH_HOLD_STEP_DEG or PITCH_STEP_DEG
    local target = cur + step * dir
    local hit_limit = (dir > 0 and cur >= PITCH_MAX_DEG - 0.5) or (dir < 0 and cur <= PITCH_MIN_DEG + 0.5)
    if hit_limit then
        local msg = L.t(dir > 0 and 'look_limit_up' or 'look_limit_down')
        S.speak(msg, 'ui')
        U.log('turn: pitch %s', msg)
        return msg
    end
    local ok, after = set_pitch(target)
    if not ok or after == nil then return nil end

    if gap <= HOLD_GAP_MS then
        pitch_hold_total = pitch_hold_total + step
        if pitch_hold_total - pitch_hold_reported >= PITCH_HOLD_REPORT_DEG then
            pitch_hold_reported = math.floor(pitch_hold_total / PITCH_HOLD_REPORT_DEG) * PITCH_HOLD_REPORT_DEG
            local msg = pitch_label(after) .. pitch_target_suffix()
            S.speak(msg, 'ui')
            U.log('turn: pitch %s', msg)
        end
        return after
    end

    pitch_hold_total, pitch_hold_reported = step, 0
    local msg = pitch_label(after) .. pitch_target_suffix()
    S.speak(msg, 'ui')
    U.log('turn: pitch %s', msg)
    return msg
end

function M.look_up()
    return M.pitch_step(1)
end

function M.look_down()
    return M.pitch_step(-1)
end

function M.look_reset()
    if not M.available() then return nil end
    local ok = set_pitch(0)
    if not ok then return nil end
    local msg = L.t('look_level') .. pitch_target_suffix()
    S.speak(msg, 'ui')
    U.log('turn: pitch reset -> %s', msg)
    return msg
end

local function add_yaw(units)
    local p = pc()
    if p == nil then return false end
    local ok = pcall(function() p:AddYawInput(units) end)
    return ok
end

local function ahead_suffix(delta_deg)
    local ex = require('explore')
    if ex.turn_cue ~= nil then
        return ex.turn_cue(delta_deg)
    end
    if ex.ahead == nil then return '' end
    local a = ex.ahead(30, 6)
    if a == nil then return '' end
    return '；' .. L.t('ahead', L.t('meters', a.dist / 100), a.text)
end

-- dir: -1 左转，+1 右转
function M.turn(dir)
    local now = U.now_ms()
    local gap = now - last_at
    last_at = now

    if gap <= HOLD_GAP_MS then
        -- 按住：小步连续转，不每步都报
        hold_total = hold_total + HOLD_STEP_DEG
        add_yaw(HOLD_STEP_DEG * dir / DEG_PER_UNIT)
        if hold_total - hold_reported >= HOLD_REPORT_DEG then
            hold_reported = math.floor(hold_total / HOLD_REPORT_DEG) * HOLD_REPORT_DEG
            S.speak(L.t('turned', math.floor(hold_total)) .. ahead_suffix(HOLD_STEP_DEG * dir), 'ui')
        end
        return HOLD_STEP_DEG * dir
    end

    -- 短按：一步 15 度，并说出这一步和前方障碍/目标
    hold_total, hold_reported = STEP_DEG, 0
    add_yaw(STEP_DEG * dir / DEG_PER_UNIT)
    local msg = L.t(dir < 0 and 'turn_left' or 'turn_right', STEP_DEG) .. ahead_suffix(STEP_DEG * dir)
    S.speak(msg, 'ui')
    U.log('turn: %s', msg)
    return msg
end

function M.left()
    if not M.available() then return nil end
    return M.turn(-1)
end

function M.right()
    if not M.available() then return nil end
    return M.turn(1)
end

-- 正前方一句话（K 键）。
function M.ahead()
    local ex = require('explore')
    local text = ex.ahead_text(40, 8)
    if text == nil then
        S.speak(L.t('not_walkable'), 'ui')
        return nil
    end
    S.speak(text, 'ui')
    U.log('turn: ahead %s', text)
    return text
end

-- 当前朝向的粗略描述（给状态用）。
function M.facing_text()
    local y = M.yaw()
    if y == nil then return '' end
    local d = math.floor((y % 360) + 0.5) % 360
    local keys = { [0] = 'east', 'southeast', 'south', 'southwest', 'west', 'northwest', 'north', 'northeast' }
    local idx = math.floor((d + 22.5) / 45) % 8
    return L.t('facing', d, L.t(keys[idx]))
end


-- 把视角对准某个物件：直接设 PlayerController 的 ControlRotation（引擎状态，不是模拟鼠标）。
-- 对准后游戏自己的搜索系统会在下一拍把 bIsFocused 置真，HUD 出现交互提示，玩家按 E 即可。
local function atan2(y, x)
    -- Lua 5.3+ 的 math.atan 接受两个参数（本作 UE4SS 是 5.4）；旧版才需要手写。
    return math.atan(y, x)
end

local function camera_location()
    local pawns = FindAllOf('BP_Player_Search_C') or {}
    for _, a in ipairs(pawns) do
        local path = U.safe(function() return U.path_of(a) end, '')
        if path:find('PersistentLevel', 1, true) and U.safe(function() return a:IsValid() end, false) then
            local loc = U.safe(function() return a:K2_GetActorLocation() end, nil)
            if loc ~= nil then
                -- 瞄准要用眼睛高度（胶囊中心 + BaseEyeHeight），不是脚底/胶囊中心。
                local eye = U.safe(function() return a.BaseEyeHeight end, 64) or 64
                local v = { X = loc.X, Y = loc.Y, Z = loc.Z + eye }
                return v
            end
        end
    end
    return nil
end

-- 对准指定 Actor，返回 true/false。
function M.face_actor(actor)
    local p = pc()
    if p == nil or actor == nil then return false end
    local from = camera_location()
    local to = U.safe(function() return actor:K2_GetActorLocation() end, nil)
    if from == nil or to == nil then return false end
    local lift = U.safe(function() return actor.FocusLiftHeight end, 0) or 0
    local dx, dy = to.X - from.X, to.Y - from.Y
    local dz = (to.Z + lift) - from.Z
    local planar = math.sqrt(dx * dx + dy * dy)
    local yaw = math.deg(atan2(dy, dx))
    local pitch = math.deg(atan2(dz, planar))
    -- 俯仰角限制在 [-25°, +25°]，避免对准高处的画或地面的兔子时把视线抬/压得太极端
    if pitch > 25 then pitch = 25 elseif pitch < -25 then pitch = -25 end
    local ok = pcall(function()
        p:SetControlRotation({ Roll = 0, Yaw = yaw, Pitch = pitch, pitch = pitch })
    end)
    if ok then U.log('face: yaw=%.1f pitch=%.1f target=%s', yaw, pitch, U.safe(function() return actor:GetName() end, '?')) end
    return ok
end

-- F 键：把视角对准正前方最近的可交互物；没有就提示。
function M.face_nearest()
    local ex = require('explore')
    local item = ex.ahead(45, 10)
    if item == nil then
        local msg = L.t('face_none')
        S.speak(msg)
        return nil
    end
    M.face_actor(item.obj)
    local msg = L.t('face_ok', item.text)
    S.speak(msg)
    U.log('face: %s', msg)
    return item
end

return M
