-- diag.lua：界面诊断（开发/反馈用）。按 G 把「当前所有可见的整屏控件 + 里面的文本」写进日志。
-- 用途：有些界面朗读空白（例如用户报的“书架/书本只有返回按钮”），先确定是哪个控件类，
-- 再决定是按字段补读法（控件里真有文本）还是只能 OCR（纯图片）。
local L = require('lang')
local U = require('util')

local M = {}

-- 由 tools/dev/gen_diag.py 从资产清单生成，覆盖全部 WB_* 控件。
local CLASSES = {
    'WB_ApproachMessage_C',
    'WB_Boot_C',
    'WB_ChoiseSimple_C',
    'WB_Choise_C',
    'WB_CoinFlipResult_C',
    'WB_CoinFlip_C',
    'WB_Coin_C',
    'WB_ComicEvent_C',
    'WB_CommonDialogue_C',
    'WB_CommonDialogue_ForSearch_C',
    'WB_Credits_C',
    'WB_DifficultyCard_C',
    'WB_DifficultySelect_C',
    'WB_Ending_C',
    'WB_GameMenu_C',
    'WB_GameMenu_QuitDialogue_C',
    'WB_GameOver_C',
    'WB_ItemGet_C',
    'WB_LanguageSelect_C',
    'WB_LetterBox_C',
    'WB_LevelUpOk_C',
    'WB_MainGame_BeforeStart_C',
    'WB_MainGame_BeforeStart_V2_C',
    'WB_MainGame_Board_Back_C',
    'WB_MainGame_Board_C',
    'WB_MainGame_Board_Drink_C',
    'WB_MainGame_Board_Score_C',
    'WB_MainGame_C',
    'WB_MainGame_CurrentFamRule_C',
    'WB_MainGame_DialogueText_C',
    'WB_MainGame_DrawCard_C',
    'WB_MainGame_DrinkDeckBonus_C',
    'WB_MainGame_DrinkResult_C',
    'WB_MainGame_FamTrickHelpDialog_C',
    'WB_MainGame_HandCheck_C',
    'WB_MainGame_RountTurnCount_C',
    'WB_MainGame_RunSkill_C',
    'WB_MainGame_SelectSkillCard_C',
    'WB_MainGame_SelectSkillItem_C',
    'WB_MainGame_SelectSkillItem_Hover_C',
    'WB_MainGame_SkillCard_C',
    'WB_MainGame_SkillCard_Draw_C',
    'WB_MainGame_StatusCheck_C',
    'WB_MainGame_SuggestFamRule_C',
    'WB_MessageBlackBelt_C',
    'WB_OverkillBonus_C',
    'WB_PaperFlipbook_C',
    'WB_PlayerAnimation_C',
    'WB_RewardAcceptDialogue_C',
    'WB_SearchMode_C',
    'WB_Setting_C',
    'WB_Setting_Confirm_C',
    'WB_Setting_OptionList_C',
    'WB_Setting_OptionRow_C',
    'WB_Setting_VolumeRow_C',
    'WB_SharedDialogue_C',
    'WB_ShowImageCommand_C',
    'WB_SoulResult_C',
    'WB_SoulTrickHelpDialog_C',
    'WB_SoulTrickResult_C',
    'WB_TipsList_C',
    'WB_Title_C',
    'WB_TrickList_C',
    'WB_TrickList_Card_C',
    'WB_TutorialDialog_C',
}

local function visible_instances(cls)
    local ok, list = pcall(function() return FindAllOf(cls) end)
    if not ok or type(list) ~= 'table' then return {} end
    local out = {}
    for _, w in ipairs(list) do
        if U.is_visible(w) then out[#out + 1] = w end
    end
    return out
end

function M.run()
    local F = require('focus')
    local lines = {}
    for _, cls in ipairs(CLASSES) do
        for _, w in ipairs(visible_instances(cls)) do
            local text = U.safe(function() return F.text_of(w) end, '')
            local path = U.path_of(w) or ''
            lines[#lines + 1] = cls .. ' ' .. tostring(path) .. ' => ' .. tostring(text)
        end
    end
    local count = #lines
    if count == 0 then
        U.log('diag: no visible WB widget')
        return L.t('diag_empty')
    end
    U.log('diag: %d visible', count)
    for _, line in ipairs(lines) do U.log('diag] %s', line) end
    return L.t('diag_done', count)
end

return M
