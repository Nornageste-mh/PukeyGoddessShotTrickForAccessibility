-- 梵诡（FamRule）名字与效果正文。
-- 数据源：PUKEY_GODDESS_SHOT_TRICK/Content/Bacchus/Text/DA_LocalizeTextData_FamRule.uasset
-- 键：SYS_01RUL_{NN}_00 = 名字，_01 = 效果正文；语言列 ja/en/zh-hans/zh-hant。
-- 规则牌和「对决准备」里的魔女规则只有名字没有正文（A3），正文只能从这里补。
-- 本文件由 tools/dev/gen_famrule.py 生成，勿手改。
local M = {}

local L = require('lang')

-- [id] = { name = {ja,en,zh,hant}, desc = {ja,en,zh,hant} }
M.items = {
    [1] = { name = { "ダブル", "Double", "双倍", "雙倍" }, desc = { "得られるコインと消費するコイン、お酒の度数がすべて2倍になる；ファムトリック発動までのポイントも２倍進む", "Coins earned and spent are doubled. The ABV of every drink is doubled.；Progress toward triggering Femme's Deception is also doubled.", "获得的硬币、消耗的硬币以及酒的度数全部变为2倍。朝触发梵诡的进度也会变为2倍。", "獲得的硬幣、消耗的硬幣與酒精濃度全部變為2倍。朝向觸發法姆把戲的進度也會變為2倍。" } },
    [2] = { name = { "トリプル", "Triple", "三倍", "三倍" }, desc = { "得られるコインと消費するコイン、お酒の度数がすべて3倍になる；次のターンにファムトリックが発動する", "Coins earned and spent are tripled. The ABV of every drink is tripled.；Femme's Deception will trigger next turn.", "获得的硬币、消耗的硬币以及酒的度数全部变为3倍。下一回合将触发梵诡。", "獲得的硬幣、消耗的硬幣與酒精濃度全部變為3倍。下一回合將觸發法姆把戲。" } },
    [3] = { name = { "チェイサー", "Water Chaser", "酒后水", "醒酒水" }, desc = { "ボトル候補にお水が混ざる；※デフォルトの度数 -3", "\"Water\" will be added to the bottle options.；Its default ABV is -3.", "候选酒瓶中会混入“水”。※默认度数为 -3。", "在酒瓶候補中混入水。※預設濃度 -3" } },
    [4] = { name = { "ヘルスピリタス", "Hellspirytus", "地狱生命之水", "地獄生命之水" }, desc = { "ボトル候補にヘルスピリタスが混ざる；※デフォルトの度数 9", "\"Hellspirytus\" will be added to the bottle options.；Its default ABV is 9.", "候选酒瓶中会混入“地狱生命之水”。※默认度数为 9。", "在酒瓶候補中混入地獄生命之水。※預設濃度 9" } },
    [5] = { name = { "インフェルノセブン", "Inferno Seven", "炼狱七宗罪", "煉獄七杯" }, desc = { "特殊なお酒の出現確率が2倍になる", "House Special drinks are twice as likely to show up.", "特殊酒出现的概率变为2倍。", "特殊酒的出現機率變為2倍。" } },
    [6] = { name = { "アスタキーラ", "Astaquila", "阿斯塔龙舌兰", "亞斯塔祿龍舌蘭" }, desc = { "ファムの酔い度が半減し、；ボトル候補に半減後の酔い度と同じ度数のアスタキーラが混ざる", "Femme's intoxication is halved, and \"Astaquila\" will be added to the bottle options.；Its default ABV equals Femme's (now halved) intoxication.", "梵的醉酒度减半，候选酒瓶中会混入“阿斯塔龙舌兰”。※默认度数为梵减半后的醉酒度。", "法姆的醉意值減半，並在酒瓶候補中混入亞斯塔祿龍舌蘭。※預設濃度 與法姆減半後的醉意值相同" } },
    [7] = { name = { "カオストリック", "Chaos Trick", "混沌诡计", "混沌把戲" }, desc = { "手札の酩酊トリックカードがすべてランダムなものに変化する；※悪魔の肝臓と悪酔いは除く", "Every Drunken Deception card in your hand turns into a random one.；(\"Demon's Liver\" and \"Bad Buzz\" are excluded.)", "将手牌中的所有酒诡卡变为随机酒诡卡。※“恶魔之肝”与“烂醉”除外。", "手牌中的醉酒把戲卡全部隨機變化。※惡魔肝臟與惡醉除外。" } },
    [8] = { name = { "サドンデス", "Sudden Death", "殊死一搏", "殊死戰" }, desc = { "ボトル候補が度数5以上のお酒だけになる", "Bottle options will be limited to those with ABV 5 or higher.", "令候选酒瓶中只剩度数5及以上的酒。", "酒瓶候補只剩下濃度5以上的酒。" } },
    [9] = { name = { "ブレインフォグ", "Brain Fog", "脑雾", "腦霧" }, desc = { "酩酊トリックカードの必要酔い度が+20される", "The intoxication requirement for Drunken Deception cards increases by 20.", "使用酒证卡所需醉酒度+20", "醉酒把戲卡的所需醉意值+20" } },
    [11] = { name = { "ハルマゲドン", "Armageddon", "末日决战", "哈米吉多頓" }, desc = { "ボトル候補がお水とヘルスピリタスだけになる；※デフォルトの度数 -3 と 9", "Bottle options will be limited to just \"Water\" and \"Hellspirytus.\"；Their default ABVs are -3 and 9.", "令候选酒瓶中只剩“水”和“地狱生命之水”。※默认度数为 -3 和 9。", "酒瓶候補只剩下水與地獄生命之水。※預設濃度 -3 與 9" } },
    [12] = { name = { "制限", "Limit", "限制", "限制" }, desc = { "このターンに使えるトリックカードはランダムな一種類になる", "You will only be able to use one random type of Drunken Deception card this turn.", "本回合只可使用1种随机的酒诡卡。", "本回合只能使用隨機一種醉酒把戲卡。" } },
    [13] = { name = { "悪魔のお触れ", "Demon's Decree", "恶魔谕令", "惡魔諭令" }, desc = { "ファムの酔い度は、飲んだグラスの数字分だけマイナスされる", "Femme's Intoxication decreases by the ABV number of the drink she consumes.", "梵的醉酒度会按所饮之酒的度数减少。", "法姆的醉意值會依所喝之酒的酒精濃度減少。" } },
    [14] = { name = { "終杯宣告", "Last Call", "终杯宣告", "終杯宣告" }, desc = { "ファムはオーバーキル（上限値 ＋10 ）でしか倒せない；オーバーキルでない場合、上限値を超えても上限値 −6 の酔い度に戻る", "Femme can only be defeated by an Overkill (exceeding Max Intoxication by +10).；If it's not an Overkill, exceeding Max Intoxication will instead reset her Intoxication to Max Intoxication -6.", "法姆只能被超醉（超过醉酒度上限+10）打倒。若非超醉，即使超过醉酒度上限，醉酒度也会恢复为醉酒度上限-6。", "法姆只能被過度灌醉（超過醉意值上限+10）打倒。若非過度灌醉，即使超過醉意值上限，醉意值也會恢復為醉意值上限-6。" } },
    [15] = { name = { "ハングオーバー", "Hangover", "宿醉", "宿醉" }, desc = { "手札のランダムなカードが悪酔いに変化する；※悪酔いは酔い度上昇値を増やす", "A random card in your hand will turn into a \"Bad Buzz.\"；\"Bad Buzz\" increases intoxication gain.", "手牌中的随机卡牌变为“烂醉”。※“烂醉”会提高醉酒度上升量。", "手牌中隨機一張卡會變為惡醉。※惡醉會增加醉意值上升量。" } },
    [16] = { name = { "ブラインドシャッフル", "Blind Shuffle", "障眼洗牌", "盲洗牌" }, desc = { "使用可能な酩酊トリックカードがランダムな配置で裏向きになる", "Your usable Drunken Deception cards are turned face down and shuffled.", "将所有可使用的酒诡卡变为背面朝上并随机排列。", "可使用的醉酒把戲卡會隨機排列並翻為背面。" } },
    [17] = { name = { "ファムの祝福", "Femme's Blessing", "梵的祝福", "法姆的祝福" }, desc = { "ファムよりも強いお酒を飲まないとプレイヤーの酔い度上限は −10 される", "Unless you drink alcohol stronger than Femme's, your Max Intoxication decreases by 10.", "若不喝度数比梵更高的酒，玩家的醉酒度上限就会降低10点。", "若不喝濃度比法姆更高的酒，玩家的醉意值上限就會降低10點。" } },
    [18] = { name = { "禁止", "Prohibition", "禁止", "禁止" }, desc = { "このターンに限り手札がランダムに使用禁止になる", "For this turn only, random cards in your hand will be unusable.", "仅限本回合内，随机手牌将被禁用。", "僅限本回合，手牌會隨機被禁止使用。" } },
    [19] = { name = { "トリック税", "Trick Tax", "诡计税", "把戲稅" }, desc = { "酩酊トリックカードの使用にコインが必要になる", "Drunken Deception cards will require coins to use.", "使用酒诡卡将需要消耗硬币。", "使用醉酒把戲卡需要硬幣。" } },
}

-- 归一化：去空白与标点（含全角标点），只留文字，用来把“界面显示的名字/正文”对回 id。
-- 全角标点要逐个替换：Lua 的 [%p] 只认 ASCII 标点，多字节字符不能混进字符类。
local STRIP_PUNCT = { '。', '、', '，', '；', '：', '！', '？', '「', '」', '『', '』',
    '（', '）', '《', '》', '・', '…', '—', '“', '”', '‘', '’' }
local function norm(s)
    s = tostring(s or '')
    s = s:gsub('%s+', '')
    s = s:gsub('[%p]', '')
    for _, ch in ipairs(STRIP_PUNCT) do s = s:gsub(ch, '') end
    return s
end

local by_name = nil

local function build_index()
    by_name = {}
    for id, item in pairs(M.items) do
        for _, v in pairs(item.name) do
            local k = norm(v)
            if k ~= '' then by_name[k] = id end
        end
    end
end

-- 取当前语言列；该语种缺失时退日文/英文（数据偶有缺列）。
local function column(tbl)
    if tbl == nil then return '' end
    local i = L.data_index()
    local v = tbl[i]
    if v == nil or v == '' then v = tbl[1] or '' end
    if v == '' then v = tbl[2] or '' end
    return v or ''
end

-- 按界面上显示的名字（任意语言）找规则 id。
function M.find(text)
    if by_name == nil then build_index() end
    local k = norm(text)
    if k == '' then return nil end
    return by_name[k]
end

-- 按 id 取本地化的名字与正文。
function M.get(id)
    local item = M.items[id]
    if item == nil then return nil end
    return { name = column(item.name), desc = column(item.desc) }
end

-- 界面只给了名字时，补一句效果正文；找不到返回 nil。
function M.body_of(text)
    local id = M.find(text)
    if id == nil then return nil end
    local desc = column(M.items[id].desc)
    if desc == '' then return nil end
    return desc
end

function M.name_of(text)
    local id = M.find(text)
    if id == nil then return nil end
    local name = column(M.items[id].name)
    if name == '' then return nil end
    return name
end

-- 规则牌上只读得到效果正文（「双倍」「地狱生命之水」这些名字控件读不到）：
-- 按正文反查本地化名字。归一化后互相包含即算命中，取正文最长的一条（防短句误配）。
function M.name_for_desc(text)
    local n = norm(text)
    if n == '' then return nil end
    local best, best_len = nil, 0
    for _, item in pairs(M.items) do
        local d = norm(column(item.desc))
        if d ~= '' and (n:find(d, 1, true) or d:find(n, 1, true)) then
            local name = column(item.name)
            if #d > best_len then best, best_len = name, #d end
        end
    end
    if best == '' then return nil end
    return best
end

-- “名字；正文”；名字拿不到就给正文。
function M.describe(text)
    local id = M.find(text)
    if id == nil then return nil end
    local item = M.items[id]
    local name = column(item.name)
    local desc = column(item.desc)
    if name == '' and desc == '' then return nil end
    if desc == '' then return name end
    if name == '' then return desc end
    return name .. '；' .. desc
end

return M
