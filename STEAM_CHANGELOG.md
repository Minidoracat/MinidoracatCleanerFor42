[h1]Minidoracat Cleaner for B42 42.23.0-0.13.0[/h1]
[i]2026-12-24[/i]

[b]English summary[/b]
[list]
[*] Multiplayer: items dragged to the ground from bags, crates, corpses or vehicle trunks now count as player drops, so big piles hit the normal limits (100 per 8×8 area by default) instead of 300. Players are still warned first.
[*] Protected items, favorites and items placed with "Place Item" are still never cleaned. Items already on the ground before this update keep the higher limit, and so do items on the High Tolerance list.
[*] A list that is too long is now refused with a message showing how far over the limit it is, and your text is kept. Before, the settings could silently fail to apply or be wiped.
[*] The list manager, warnings and cleanup notices now show which vehicle type a part is for, so the three kinds of tires, tanks and brakes are no longer mixed up.
[*] Several sandbox option descriptions were corrected in all languages to match what the options really do.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]多人：從背包、箱子、車廂倒在地上的東西，現在也算玩家丟的，會比以前早清[/b]：
[list]
[*] 以前只有從主背包丟下的才算。從身上的背包、箱子、屍體、地上的袋子或車廂直接拖到地上的，會當成原生物品，用比較寬的高容忍上限。
[*] 現在用一般上限。預設同一小塊地（8×8 格）同一種超過 100 件就處理，不是 300 件；玩家周圍的掃描區域是 400 件，不是 2,000 件。
[*] 一樣先警告附近玩家，下一次掃描仍超過才清。物品提示和清理紀錄檔也看得到是誰丟的。
[*] 一樣不會被清：保護清單、最愛、用「放置物品」擺的東西。
[*] 照舊：更新前就在地上的東西、高容忍清單，還有單機（單機本來就全部算）。
[*] 分不清是誰丟的就不記：例如兩個人搶著搬同一件、站在同一格從箱子丟東西，或卸貨時有人坐在那台車的駕駛座。
[/list]
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]清單太長會先擋下，並寫出超過多少[/b]：一份清單最多 32,767 位元組，大約 1,500 個物品 ID。你填的內容會留著，縮短後可以直接再套用。
[list]
[*] 會檢查的地方：清單管理器，以及遊戲裡管理員面板的沙盒選項（連原版和其他 MOD 的文字欄位一起看）。
[*] 不會檢查的地方：主選單開新存檔和設定伺服器時的沙盒畫面，以及直接改設定檔。長清單請進遊戲後用清單管理器套用。
[*] 以前照樣送出：多人伺服器不會套用這次設定，清單還可能被清空，清單管理器也會卡在等同步。單機存檔後再讀，清單會變空，有時整份沙盒設定變回預設值。
[/list]
[*] [b]清單管理器分得出同一種零件的三種車型[/b]：油箱、輪胎、煞車等零件以前三種車型都叫同一個名字，現在名稱後面會寫車型，也可以用車型搜尋。清單裡存的仍是物品 ID，舊清單不用改；手寫關鍵字比對不到車型。
[*] [b]沙盒選項說明改成和實際行為一致[/b]（全部語言）：
[list]
[*] 圈地外動物的清除上限：平常先警告附近玩家，超過上限 2 倍時不先警告、直接分批清。全服上限不會警告玩家，只寫伺服器紀錄。
[*] 高容忍物品：把「每區塊上限」設 0 只關掉這一項，「掃描區域上限」不是 0 時照樣會清；兩項都設 0 才永不清理。關閉「記錄物品丟棄者與操作者」後，只有清單裡的物品算高容忍。
[*] 清除上限與繁殖上限：設 0 只停用共用的預設值，個別群組另外填的上限仍然有效。
[*] 允許手動刪除：多人關掉後所有人都不能刪，管理員也一樣，地上的物品也不能刪。
[*] 記錄物品丟棄者與操作者：關掉後，沒列進高容忍清單的原生木頭、石頭和舊物品改用一般上限，更早被清理。
[*] 繁中、簡中、日文的長說明現在會換行，以前會超出畫面右邊，看不到句尾。
[/list]
[*] [b]清理警告與完成通知寫出零件的車型[/b]：油箱、輪胎這類零件以前三種車型顯示同一個名字，分不出是哪一種超量。
[/list]
