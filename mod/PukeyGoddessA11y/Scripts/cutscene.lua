-- 场景动画、过场影片与漫画分镜的影像口述（遵循 Framework game-audio-description 规范）。
--
-- 运行时数据真源（均为 UE5 原生只读状态，不猜秒数、不模拟输入、不抢读对白）：
--   1. UMediaPlayer（MP_EventScript / MP_Comic_Movie / MP_MainGame_Runskill）：
--      通过 IsPlaying() + GetUrl() 读取当前正在播放的 FileMediaSource 文件名。
--      排除背景待机播放器（MP_MainGame_Fam_* / MP_Boot_Fam），避免战斗待机循环刷屏。
--   2. LevelSequenceActor（如 LS_PukePlayer）：
--      检查 SequencePlayer:IsPlaying() 与 LevelSequence 资产名。
--   3. WB_ShowImageCommand_C / WB_ComicEvent_C：
--      读取可见控件子树内 UImage 的 Brush.ResourceObject 贴图名（跳过 Black 遮罩与占位图）。
--
-- 口述原则：
--   * 每条口述均有游戏官方事件脚本注释或已核实文本依据，不凭文件名猜剧情、不提前剧透；
--   * 播报走 P2（kind = 'panel'）原生排队，不打断 P0 玩家操作与 P1 剧情对白；
--   * 带「画面：」前缀明确标示为模组影像口述，与游戏原文区分；
--   * 未收录但正在播放的资产只写一次去重诊断日志，便于后续逐图核验补充。
local M = {}

local U = require('util')
local L = require('lang')
local S = require('speech')
local CFG = require('config')

-- 忽略的背景/待机播放器（非场景过场动画）
local IGNORED_PLAYERS = {
    'MP_MainGame_Fam_',
    'MP_Boot_Fam',
}

local function is_ignored_player(path)
    for _, pat in ipairs(IGNORED_PLAYERS) do
        if path:find(pat, 1, true) ~= nil then return true end
    end
    return false
end

-- 已核实的资产短名 → lang.lua 口述键（均在 docs/audio-description-records.md 登记来源与边界）
local ASSET_KEYS = {
    -- 探索与主流程过场影片（MediaPlayer）
    T_PRERENDER_TOILET_STAIRS = 'ad_toilet_stairs',
    T_PRERENDER_TOILET_STAIRS_DEATH = 'ad_toilet_stairs_death',
    T_PRERENDER_CRIME = 'ad_crime_pray',
    T_PRERENDER_PUNISHMENT = 'ad_punishment',
    T_PRERENDER_CORRIDO = 'ad_corridor',
    T_PRERENDER_PUKEY_CORRIDO = 'ad_pukey_corridor',
    T_PRERENDER_PAINFUL = 'ad_painful',
    T_PRERENDER_PUKEY = 'ad_pukey',
    T_PRERENDER_TITLE = 'ad_title_movie',
    T_PRERENDER_DOOR_OPEN = 'ad_door_open',
    T_FAM_RULE_CUTIN = 'ad_fam_rule_cutin',
    -- 玩家动作/技能影片（MP_MainGame_Runskill / MP_EventScript）
    T_PLAYER_PRAY_SOUL_A = 'ad_pray_soul',
    T_PLAYER_BLOODVOMIT_A = 'ad_blood_vomit',
    T_PLAYER_LIGHTER_A_ = 'ad_skill_lighter',
    T_PLAYER_LIGHTER_A = 'ad_skill_lighter',
    T_PLAYER_HAMMER_A_ = 'ad_skill_hammer',
    T_PLAYER_HAMMER_A = 'ad_skill_hammer',
    T_PLAYER_ICEPICK_A = 'ad_skill_icepick',
    T_PLAYER_BELL_A = 'ad_skill_bell',
    T_PLAYER_COINTOSS_A_01 = 'ad_skill_cointoss',
    T_PLAYER_DOPING_A = 'ad_skill_doping',
    T_PLAYER_PRAY_A = 'ad_skill_pray',
    T_PLAYER_PUKEYKISS_A = 'ad_skill_pukeykiss',
    -- LevelSequence
    LS_PukePlayer = 'ad_seq_puke_player',
    -- 关键物品展示图（WB_ShowImageCommand_C）
    T_KEY_I_00_SilverKey = 'ad_key_silver',
    T_KEY_I_01_GoldKey = 'ad_key_gold',
    -- 已由脚本注释核实的漫画分镜静图（WB_ComicEvent_C）
    T_EVENT_000_050 = 'ad_ev000_050',
    T_EVENT_000_080 = 'ad_ev000_080',
    T_EVENT_030_005 = 'ad_ev030_005',
    T_EVENT_030_040 = 'ad_ev030_040',
    T_EVENT_030_050 = 'ad_ev030_050',
    T_EVENT_030_060 = 'ad_ev030_060',
    T_EVENT_060_020 = 'ad_ev060_020',
    T_EVENT_060_010 = 'ad_ev060_010',
    T_EVENT_060_030 = 'ad_ev060_030',
}

local function valid_obj(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function extract_stem(url_or_path)
    if type(url_or_path) ~= 'string' or url_or_path == '' then return nil end
    local clean = url_or_path:gsub('\\', '/')
    local tail = clean:match('([^/]+)$') or clean
    -- 去掉扩展名（.mp4 / .wmv / .uasset）或 UE 对象的 .SubName
    local stem = tail:gsub('%.[%w_]+$', '')
    if stem == '' then return nil end
    return stem
end

local function lookup_description(stem)
    if stem == nil or stem == '' then return nil end
    local key = ASSET_KEYS[stem]
    if key == nil then
        -- 尝试大小写不敏感匹配或去尾下划线匹配
        local trimmed = stem:gsub('_+$', '')
        key = ASSET_KEYS[trimmed]
    end
    if key == nil then return nil end
    local body = L.t(key)
    if body == nil or body == '' then return nil end
    return L.t('ad_prefix', body)
end

-- 从 UMediaPlayer 提取正在播放的过场影片短名
local function active_media_stem()
    local players = U.safe(function() return FindAllOf('MediaPlayer') end, nil)
    if players == nil then return nil end
    for i = 1, #players do
        local mp = players[i]
        if valid_obj(mp) then
            local path = U.path_of(mp)
            if path ~= '' and not path:find('Default__', 1, true) and not is_ignored_player(path) then
                local playing = U.safe(function() return mp:IsPlaying() end, false)
                if playing == true then
                    local url = U.safe(function()
                        local r = mp:GetUrl()
                        if type(r) == 'string' then return r end
                        if r ~= nil then return r:ToString() end
                        return ''
                    end, '')
                    local stem = extract_stem(url)
                    if stem ~= nil and stem ~= '' then
                        return stem, 'media'
                    end
                end
            end
        end
    end
    return nil, nil
end

-- 从 LevelSequenceActor 提取正在播放的过场序列（如 LS_PukePlayer）
local function active_sequence_stem()
    local actors = U.safe(function() return FindAllOf('LevelSequenceActor') end, nil)
    if actors == nil then return nil, nil end
    for i = 1, #actors do
        local a = actors[i]
        if valid_obj(a) then
            local path = U.path_of(a)
            if path ~= '' and not path:find('Default__', 1, true) then
                local sp = U.safe(function() return a.SequencePlayer end, nil)
                local playing = sp ~= nil and U.safe(function() return sp:IsPlaying() end, false) or false
                if playing == true then
                    local seq = U.safe(function() return a.LevelSequenceAsset end, nil)
                        or U.safe(function() return a:GetSequence() end, nil)
                    local name = seq ~= nil and U.safe(function() return seq:GetFName():ToString() end, '') or ''
                    if name == '' then name = extract_stem(path) or '' end
                    if name ~= '' then return name, 'sequence' end
                end
            end
        end
    end
    return nil, nil
end

-- 从可见控件（WB_ShowImageCommand_C / WB_ComicEvent_C）子树内 UImage 读取当前贴图名
local function widget_image_stem(root)
    if not valid_obj(root) then return nil end
    local pref = U.path_of(root) .. '.'
    if pref == '.' then return nil end
    local imgs = U.safe(function() return FindAllOf('Image') end, nil)
    if imgs == nil then return nil end
    for i = 1, #imgs do
        local img = imgs[i]
        if valid_obj(img) then
            local p = U.path_of(img)
            if p:sub(1, #pref) == pref then
                local vis = U.safe(function() return img:IsVisible() end, false)
                if vis == true then
                    local res = U.safe(function() return img.Brush.ResourceObject end, nil)
                    if valid_obj(res) then
                        local rname = U.safe(function() return res:GetFName():ToString() end, '')
                        if rname ~= '' and rname ~= 'Black' and rname ~= 'White'
                            and not rname:find('MT_Comic_Movie', 1, true)
                            and (ASSET_KEYS[rname] ~= nil or rname:find('^T_EVENT_') or rname:find('^T_KEY_')) then
                            return rname
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function live_visible_widget(cls)
    local arr = U.safe(function() return FindAllOf(cls) end, nil)
    if arr == nil then return nil end
    for i = 1, #arr do
        local w = arr[i]
        if valid_obj(w) then
            local p = U.path_of(w)
            if p:find('/Engine/Transient', 1, true) ~= nil and U.is_visible(w) then
                return w
            end
        end
    end
    return nil
end

-- 供 screens.lua（I 键手动重读）复用：给定控件或自动查找当前图片/漫画页并返回已核实口述。
function M.describe_widget(w)
    local target = w
    if target == nil then
        target = live_visible_widget('WB_ShowImageCommand_C') or live_visible_widget('WB_ComicEvent_C')
    end
    if target ~= nil then
        local stem = widget_image_stem(target)
        if stem ~= nil then
            local desc = lookup_description(stem)
            if desc ~= nil then return desc end
        end
    end
    local mstem = active_media_stem()
    if mstem ~= nil then
        local desc = lookup_description(mstem)
        if desc ~= nil then return desc end
    end
    local sstem = active_sequence_stem()
    if sstem ~= nil then
        local desc = lookup_description(sstem)
        if desc ~= nil then return desc end
    end
    return nil
end

local last_sig = nil
local unmapped_logged = {}

function M.reset()
    last_sig = nil
end

-- 主循环调用（约 500ms 一次，由 main.lua 统一调度）：
-- 只在资产身份变化时提交一次 P2 口述，切场/结束后复位状态。
function M.tick()
    if CFG.audio_description == false then
        last_sig = nil
        return nil
    end

    local stem, kind = active_media_stem()
    if stem == nil then
        stem, kind = active_sequence_stem()
    end
    if stem == nil then
        local w = live_visible_widget('WB_ShowImageCommand_C') or live_visible_widget('WB_ComicEvent_C')
        if w ~= nil then
            stem = widget_image_stem(w)
            if stem ~= nil then kind = 'image' end
        end
    end

    if stem == nil then
        last_sig = nil
        return nil
    end

    local sig = tostring(kind) .. ':' .. stem
    if sig == last_sig then return nil end
    last_sig = sig

    local desc = lookup_description(stem)
    if desc ~= nil then
        S.speak(desc, 'panel')
        U.log('cutscene: [%s] %s -> %s', tostring(kind), stem, desc)
        return desc
    end

    -- 未核实资产不猜不编，仅记一次结构化日志供后续核图
    if not unmapped_logged[sig] then
        unmapped_logged[sig] = true
        U.log('cutscene: unmapped [%s] %s', tostring(kind), stem)
    end
    return nil
end

return M
