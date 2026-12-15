-- 由 tools/gen/gen_trickitems.py 从游戏 pak 生成，请勿手改。
-- 酒诡（技能卡）多语言文本：name / desc[rank]，rank 从 1 开始。
return {
	langs = { 'ja', 'en', 'zh-hans', 'zh-hant' },
	items = {
		[1] = {
			need = 1,
			ranks = { 1, 13, 25, 37 },
			special = false,
			name = { 'チェック', 'Check', '查验', '檢查' },
			desc = {
				[1] = { '火をつけて、グラスひとつの中身を確認する', 'Light a fire to check the contents of a glass.', '点燃火焰，辨认一只酒杯里酒的种类。', '點火，確認一個酒杯裡的內容物。' },
				[2] = { '火をつけて、グラスひとつの中身を確認する\n30%の確率でランダムにもうひとつ確認する', 'Light a fire to check the contents of a glass.\n30% chance to check another random glass.', '点燃火焰，辨认一只酒杯里酒的种类。\n有30%的概率额外随机辨认出一杯酒。', '點火，確認一個酒杯裡的內容物。\n有30%的機率隨機再確認一杯。' },
				[3] = { '火をつけて、グラスひとつの中身を確認する\n60%の確率でランダムにもうひとつ確認する', 'Light a fire to check the contents of a glass.\n60% chance to check another random glass.', '点燃火焰，辨认一只酒杯里酒的种类。\n有60%的概率额外随机辨认出一杯酒。', '點火，確認一個酒杯裡的內容物。\n有60%的機率隨機再確認一杯。' },
				[4] = { '火をつけて、グラスひとつの中身を確認する\n90%の確率でランダムにもうひとつ確認する', 'Light a fire to check the contents of a glass.\n90% chance to check another random glass.', '点燃火焰，辨认一只酒杯里酒的种类。\n有90%的概率额外随机辨认出一杯酒。', '點火，確認一個酒杯裡的內容物。\n有90%的機率隨機再確認一杯。' },
			},
		},
		[2] = {
			need = 2,
			ranks = { 2, 14, 26, 38 },
			special = false,
			name = { 'トゥーハンド', 'Double-Fist', '双杯双饮', '雙手' },
			desc = {
				[1] = { 'グラスをふたつ選んで飲む\n※使うと即座にグラス選択フェーズへ', 'Choose two glasses to drink.\nUsing this card will immediately start the glass selection phase.', '选定2杯酒饮用。\n※使用后立即进入选杯环节。', '選擇兩個酒杯並飲用。\n※使用後立即進入酒杯選擇階段。' },
				[2] = { 'グラスをふたつ選んで飲む。10%の確率で酔い度上昇値が半減する\n※使うと即座にグラス選択フェーズへ', 'Choose two glasses to drink. 10% chance to halve your intoxication gain from them.\nUsing this card will immediately start the glass selection phase.', '选定2杯酒饮用，有10%的概率使醉酒度上升量减半。\n※使用后立即进入选杯环节。', '選擇兩個酒杯並飲用。有10%的機率使醉意值上升量減半。\n※使用後立即進入酒杯選擇階段。' },
				[3] = { 'グラスをふたつ選んで飲む。25%の確率で酔い度上昇値が半減する\n※使うと即座にグラス選択フェーズへ', 'Choose two glasses to drink. 25% chance to halve your intoxication gain from them.\nUsing this card will immediately start the glass selection phase.', '选定2杯酒饮用，有25%的概率使醉酒度上升量减半。\n※使用后立即进入选杯环节。', '選擇兩個酒杯並飲用。有25%的機率使醉意值上升量減半。\n※使用後立即進入酒杯選擇階段。' },
				[4] = { 'グラスをふたつ選んで飲む。50%の確率で酔い度上昇値が半減する\n※使うと即座にグラス選択フェーズへ', 'Choose two glasses to drink. 50% chance to halve your intoxication gain from them.\nUsing this card will immediately start the glass selection phase.', '选定2杯酒饮用，有50%的概率使醉酒度上升量减半。\n※使用后立即进入选杯环节。', '選擇兩個酒杯並飲用。有50%的機率使醉意值上升量減半。\n※使用後立即進入酒杯選擇階段。' },
			},
		},
		[3] = {
			need = 2,
			ranks = { 2, 14, 26, 38 },
			special = false,
			name = { 'クールダウン', 'Cool Off', '冷静', '醒酒' },
			desc = {
				[1] = { 'アイスピックでクールダウン\n自分の酔い度を -8し、酔い度上限を恒常的に -3 する', 'Use an ice pick to cool off.\nReduce your intoxication by 8. Reduce your max intoxication by 3', '用冰锥来冷静一下。\n自身醉酒度 -8，醉酒度上限 -3。', '用冰錐醒酒。\n自身醉意值 -8、醉意值上限 -3。' },
				[2] = { 'アイスピックでクールダウン\n自分の酔い度を -8し、酔い度上限を恒常的に -2 する', 'Use an ice pick to cool off.\nReduce your intoxication by 8. Reduce your max intoxication by 2.', '用冰锥来冷静一下。\n自身醉酒度 -8，醉酒度上限 -2。', '用冰錐醒酒。\n自身醉意值 -8、醉意值上限 -2。' },
				[3] = { 'アイスピックでクールダウン\n自分の酔い度を -8し、酔い度上限を恒常的に -1 する', 'Use an ice pick to cool off.\nReduce your intoxication by 8. Reduce your max intoxication by 1.', '用冰锥来冷静一下。\n自身醉酒度 -8，醉酒度上限 -1。', '用冰錐醒酒。\n自身醉意值 -8、醉意值上限 -1。' },
				[4] = { 'アイスピックでクールダウン\n自分の酔い度を -10し、酔い度上限を恒常的に -1 する', 'Use an ice pick to cool off.\nReduce your intoxication by 10. Reduce your max intoxication by 1.', '用冰锥来冷静一下。\n自身醉酒度 -10，醉酒度上限 -1。', '用冰錐醒酒。\n自身醉意值 -10、醉意值上限 -1。' },
			},
		},
		[4] = {
			need = 10,
			ranks = { 10, 22, 34, 46 },
			special = true,
			name = { '悪魔の祝福', 'Demon\'s Blessing', '恶魔的祝福', '惡魔的祝福' },
			desc = {
				[1] = { '悪魔にお祈り\n選んだグラスひとつの度数が2倍になる', 'Pray to the demon.\nDoubles the ABV of one glass of your choice.', '向恶魔祈祷，\n使所选的一杯酒度数变为2倍。', '向惡魔祈禱。\n所選的一個酒杯，酒精濃度變為2倍。' },
				[2] = { '悪魔にお祈り\n選んだグラスひとつの度数が3倍になる', 'Pray to the demon.\nTriples the ABV of one glass of your choice.', '向恶魔祈祷，\n使所选的一杯酒度数变为3倍。', '向惡魔祈禱。\n所選的一個酒杯，酒精濃度變為3倍。' },
				[3] = { '悪魔にお祈り\n選んだグラスひとつの度数が4倍になる', 'Pray to the demon.\nQuadruples the ABV of one glass of your choice.', '向恶魔祈祷，\n使所选的一杯酒度数变为4倍。', '向惡魔祈禱。\n所選的一個酒杯，酒精濃度變為4倍。' },
				[4] = { '悪魔にお祈り\n選んだグラスひとつの度数が5倍になる', 'Pray to the demon.\nQuintuples the ABV of one glass of your choice.', '向恶魔祈祷，\n使所选的一杯酒度数变为5倍。', '向惡魔祈禱。\n所選的一個酒杯，酒精濃度變為5倍。' },
			},
		},
		[5] = {
			need = 10,
			ranks = { 10, 22, 34, 46 },
			special = true,
			name = { '錯乱の鐘', 'Bell of Confusion', '错乱之钟', '錯亂之鐘' },
			desc = {
				[1] = { '錯乱したファムが2杯飲む。50%の確率で失敗する\n※即座にグラス選択へ移行', 'Femme gets confused and drinks 2 glasses. 50% chance to fail.\nUsing this card will immediately start the glass selection phase.', '使梵陷入精神错乱，令其喝下两杯酒。有50%的概率失败。\n※使用后立即进入选杯环节。', '錯亂的法姆會喝下2杯。有50%的機率失敗。\n※使用後立即進入酒杯選擇階段。' },
				[2] = { '錯乱したファムが2杯飲む。30%の確率で失敗する\n※即座にグラス選択へ移行', 'Femme gets confused and drinks 2 glasses. 30% chance to fail.\nUsing this card will immediately start the glass selection phase.', '使梵陷入精神错乱，令其喝下两杯酒。有30%的概率失败。\n※使用后立即进入选杯环节。', '錯亂的法姆會喝下2杯。有30%的機率失敗。\n※使用後立即進入酒杯選擇階段。' },
				[3] = { '錯乱したファムが2杯飲む。10%の確率で失敗する\n※即座にグラス選択へ移行', 'Femme gets confused and drinks 2 glasses. 10% chance to fail.\nUsing this card will immediately start the glass selection phase.', '使梵陷入精神错乱，令其喝下两杯酒。有10%的概率失败。\n※使用后立即进入选杯环节。', '錯亂的法姆會喝下2杯。有10%的機率失敗。\n※使用後立即進入酒杯選擇階段。' },
				[4] = { '錯乱したファムが2杯飲む。必ず成功する\n※即座にグラス選択へ移行', 'Femme gets confused and drinks 2 glasses. Always succeeds.\nUsing this card will immediately start the glass selection phase.', '使梵陷入精神错乱，令其喝下两杯酒。必定成功。\n※使用后立即进入选杯环节。', '錯亂的法姆會喝下2杯。必定成功。\n※使用後立即進入酒杯選擇階段。' },
			},
		},
		[6] = {
			need = 2,
			ranks = { 2, 14, 26, 38 },
			special = true,
			name = { 'ブレイクスルー', 'Breakthrough', '碎杯破局', '突破' },
			desc = {
				[1] = { '叩き割ってグラス選択をスキップする\n※即座にグラス選択へ移行', 'Smash a glass of your choice. You no longer get to pick your glass.\nUsing this card will immediately start the glass selection phase.', '砸碎一个酒杯，跳过玩家的选杯。\n※使用后立即进入选杯环节。', '砸碎一個酒杯，跳過酒杯選擇。\n※使用後立即進入酒杯選擇階段。' },
				[2] = { '叩き割ってグラス選択をスキップする。ドロー時に50%の確率でチェックを1枚獲得する\n※即座にグラス選択へ移行', 'Smash a glass of your choice. You no longer get to pick your glass. 50% chance to gain a Check during the draw phase.\nUsing this card will immediately start the glass selection phase.', '砸碎一个酒杯，跳过玩家的选杯。抽牌时有50%的概率获得1张查验。\n※使用后立即进入选杯环节。', '砸碎一個酒杯，跳過酒杯選擇。抽牌時有50%的機率獲得1張「檢查」。\n※使用後立即進入酒杯選擇階段。' },
				[3] = { '叩き割ってグラス選択をスキップする。ドロー時にチェックを1枚獲得する\n※即座にグラス選択へ移行', 'Smash a glass of your choice. You no longer get to pick your glass. Gain a Check during the draw phase.\nUsing this card will immediately start the glass selection phase.', '砸碎一个酒杯，跳过玩家的选杯。抽牌时获得1张查验。\n※使用后立即进入选杯环节。', '砸碎一個酒杯，跳過酒杯選擇。抽牌時獲得1張「檢查」。\n※使用後立即進入酒杯選擇階段。' },
				[4] = { '叩き割ってグラス選択をスキップする。ドロー時にチェックを2枚獲得する\n※使うと即座にグラス選択フェーズへ', 'Smash a glass of your choice. You no longer get to pick your glass. Gain 2 Checks during the draw phase.\nUsing this card will immediately start the glass selection phase.', '砸碎一个酒杯，跳过玩家的选杯。抽牌时获得2张查验。\n※使用后立即进入选杯环节。', '砸碎一個酒杯，跳過酒杯選擇。抽牌時獲得2張「檢查」。\n※使用後立即進入酒杯選擇階段。' },
			},
		},
		[7] = {
			need = 1,
			ranks = { 1, 13, 25, 37 },
			special = true,
			name = { 'ドーピング', 'Doping', '兴奋剂', '禁藥' },
			desc = {
				[1] = { '飲んだグラスの数だけ悪魔の肝臓 Lv. 1をドローできる\n※悪魔の肝臓は酔い度上昇値を -1する', 'Draw a "Demon\'s Liver Lv. 1" for each glass you\'ve drunk.\nEach "Demon\'s Liver Lv. 1" reduces intoxication gain by 1.', '根据饮用的酒杯数量，抽取等量的“恶魔之肝”。\n※“恶魔之肝”使醉酒度上升量 -1。', '可抽取與飲用的酒杯數量相同數量的「惡魔肝臟」。\n※「惡魔肝臟」會使醉意值上升量 -1。' },
				[2] = { '飲んだグラスの数だけ悪魔の肝臓 Lv. 2をドローできる\n※悪魔の肝臓 Lv. 2は酔い度上昇値を -2する', 'Draw a "Demon\'s Liver Lv. 2" for each glass you\'ve drunk.\nEach "Demon\'s Liver Lv. 2" reduces intoxication gain by 2.', '根据饮用的酒杯数量，抽取等量的“恶魔之肝 Lv. 2”。\n※“恶魔之肝 Lv. 2”使醉酒度上升量 -2。', '可抽取與飲用的酒杯數量相同數量的「惡魔肝臟 Lv. 2」。\n※「惡魔肝臟 Lv. 2」會使醉意值上升量 -2。' },
				[3] = { '飲んだグラスの数だけ悪魔の肝臓 Lv. 3をドローできる\n※悪魔の肝臓 Lv. 3は酔い度上昇値を -3する', 'Draw a "Demon\'s Liver Lv. 3" for each glass you\'ve drunk.\nEach "Demon\'s Liver Lv. 3" reduces intoxication gain by 3.', '根据饮用的酒杯数量，抽取等量的“恶魔之肝 Lv. 3”。\n※“恶魔之肝 Lv. 3”使醉酒度上升量 -3。', '可抽取與飲用的酒杯數量相同數量的「惡魔肝臟 Lv. 3」。\n※「惡魔肝臟 Lv. 3」會使醉意值上升量 -3。' },
				[4] = { '飲んだグラスの数だけ悪魔の肝臓 Lv. MAXをドローできる\n※悪魔の肝臓 Lv. MAXは酔い度上昇値を -4する', 'Draw a "Demon\'s Liver Lv. MAX" for each glass you\'ve drunk.\nEach "Demon\'s Liver Lv. MAX" reduces intoxication gain by 4.', '根据饮用的酒杯数量，抽取等量的“恶魔之肝 Lv. MAX”。\n※“恶魔之肝 Lv. MAX”使醉酒度上升量 -4。', '可抽取與飲用的酒杯數量相同數量的「惡魔肝臟 Lv. MAX」。\n※「惡魔肝臟 Lv. MAX」會使醉意值上升量 -4。' },
			},
		},
		[8] = {
			need = 2,
			ranks = { 2, 14, 26, 38 },
			special = true,
			name = { '天国地獄', 'Heaven or Hell', '天堂地狱', '天堂地獄' },
			desc = {
				[1] = { 'コイントスの表裏でグラスひとつをお水かヘルスピリタスに変化させる', 'Flip a coin to turn one glass into either Water or Hellspirytus.', '抛一枚硬币，视其正反，将一杯酒变为水或地狱生命之水。', '依投擲硬幣的正反面，將一個酒杯變為水或地獄生命之水。' },
				[2] = { 'コイントスの表裏でグラスひとつをお水かヘルスピリタスに変化させる\n※コインの回転速度が50%になる', 'Flip a coin to turn one glass into either Water or Hellspirytus.\nThe coin spins at 50% speed.', '抛一枚硬币，视其正反，将一杯酒变为水或地狱生命之水。\n※硬币旋转速度降至50%。', '依投擲硬幣的正反面，將一個酒杯變為水或地獄生命之水。\n※硬幣的旋轉速度變為50%。' },
				[3] = { 'コイントスの表裏でグラスひとつをお水かヘルスピリタスに変化させる\n※コインの回転速度が25%になる', 'Flip a coin to turn one glass into either Water or Hellspirytus.\nThe coin spins at 25% speed.', '抛一枚硬币，视其正反，将一杯酒变为水或地狱生命之水。\n※硬币旋转速度降至25%。', '依投擲硬幣的正反面，將一個酒杯變為水或地獄生命之水。\n※硬幣的旋轉速度變為25%。' },
				[4] = { 'コイントスの表裏でグラスひとつをお水かヘルスピリタスに変化させる\n※コインの回転速度が10%になる', 'Flip a coin to turn one glass into either Water or Hellspirytus.\nThe coin spins at 10% speed.', '抛一枚硬币，视其正反，将一杯酒变为水或地狱生命之水。\n※硬币旋转速度降至10%。', '依投擲硬幣的正反面，將一個酒杯變為水或地獄生命之水。\n※硬幣的旋轉速度變為10%。' },
			},
		},
		[9] = {
			need = 0,
			ranks = { -4, -3, -2, -1 },
			special = true,
			name = { 'ピューキーキス', 'Pukey Kiss', '呕吐之吻', '嘔吐之吻' },
			desc = {
				[1] = { 'このターンの酔い度上昇をすべてファム・スールに転嫁\n※即座にグラス選択へ移行。次のドロー後、手札は0枚になる', 'Shifts this turn\'s intoxication gain onto Femme Soule and moves straight to glass selection; after the next draw, your hand will be empty.', '将本回合上升的全部醉酒度转移给梵·醺儿，并立即进入选杯阶段，下次抽牌后手牌清空。', '將本回合的醉意值上升量全部推給法姆・蘇爾，並立即進入選杯階段，下次抽牌後手牌清空。' },
				[2] = { 'このターンの酔い度上昇をすべてファム・スールに転嫁\n※即座にグラス選択へ移行。次のドロー後、手札はチェック1枚のみになる', 'Shifts this turn\'s intoxication gain onto Femme Soule and moves straight to glass selection; after the next draw, your hand will hold only 1 Check.', '将本回合上升的全部醉酒度转移给梵·醺儿，并立即进入选杯阶段，下次抽牌后手牌仅剩1张查验。', '將本回合的醉意值上升量全部推給法姆・蘇爾，並立即進入選杯階段，下次抽牌後手牌僅剩1張「檢查」。' },
				[3] = { 'このターンの酔い度上昇をすべてファム・スールに転嫁\n※即座にグラス選択へ移行。次のドロー後、手札はチェック2枚のみになる', 'Shifts this turn\'s intoxication gain onto Femme Soule and moves straight to glass selection; after the next draw, your hand will hold only 2 Checks.', '将本回合上升的全部醉酒度转移给梵·醺儿，并立即进入选杯阶段，下次抽牌后手牌仅剩2张查验。', '將本回合的醉意值上升量全部推給法姆・蘇爾，並立即進入選杯階段，下次抽牌後手牌僅剩2張「檢查」。' },
				[4] = { 'このターンの酔い度上昇をすべてファム・スールに転嫁\n※即座にグラス選択へ移行。次のドロー後、手札はチェック3枚のみになる', 'Shifts this turn\'s intoxication gain onto Femme Soule and moves straight to glass selection; after the next draw, your hand will hold only 3 Checks.', '将本回合上升的全部醉酒度转移给梵·醺儿，并立即进入选杯阶段，下次抽牌后手牌仅剩3张查验。', '將本回合的醉意值上升量全部推給法姆・蘇爾，並立即進入選杯階段，下次抽牌後手牌僅剩3張「檢查」。' },
			},
		},
		[10] = {
			need = 2,
			ranks = { 2, 14, 26, 38 },
			special = true,
			name = { 'リセットショット', 'Resetting Shot', '重置一饮', '重置槍擊' },
			desc = {
				[1] = { '手札の酩酊トリックカードが出現可能なランダムなものに変化する', 'Drunken Deception cards in your hand will turn into random ones from the current card pool.', '手牌中的酒诡卡变为可出现的随机卡牌。', '手牌中的醉酒把戲卡，會隨機變為其他可出現的卡片。' },
				[2] = { '手札の酩酊トリックカードが出現可能なランダムなものに変化する\n25%の確率でチェックを1枚獲得する', 'Drunken Deception cards in your hand will turn into random ones from the current card pool.\n25% chance to also gain a Check.', '手牌中的酒诡卡变为可出现的随机卡牌。\n有25%的概率额外获得一张查验。', '手牌中的醉酒把戲卡，會隨機變為其他可出現的卡片。\n有25%的機率獲得1張「檢查」。' },
				[3] = { '手札の酩酊トリックカードが出現可能なランダムなものに変化する\n50%の確率でチェックを1枚獲得する', 'Drunken Deception cards in your hand will turn into random ones from the current card pool.\n50% chance to also gain a Check.', '手牌中的酒诡卡变为可出现的随机卡牌。\n有50%的概率额外获得一张查验。', '手牌中的醉酒把戲卡，會隨機變為其他可出現的卡片。\n有50%的機率獲得1張「檢查」。' },
				[4] = { '手札の酩酊トリックカードが出現可能なランダムなものに変化する\nチェックを必ず1枚獲得する', 'Drunken Deception cards in your hand will turn into random ones from the current card pool.\nAlso gain a Check.', '手牌中的酒诡卡变为可出现的随机卡牌。\n额外获得一张查验。', '手牌中的醉酒把戲卡，會隨機變為其他可出現的卡片。\n必定獲得1張「檢查」。' },
			},
		},
	},
}
