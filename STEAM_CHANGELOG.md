[h1]Minidoracat Cleaner for B42 42.23.0-0.12.2[/h1]
[i]2026-12-22[/i]

[b]English summary[/b]
[list]
[*] Overcrowded farms are kept in check even when players only pass by: as soon as a farm loads, every pregnancy above the breeding cap is cancelled, instead of at most 12 per check.
[*] Farms over twice their removal cap start being cleaned in batches as soon as they load, and one huge farm no longer holds up the others.
[*] Animals that go over a cap again right after a cleanup, on farms or elsewhere, now get a new warning first; so do farms whose cap was changed. Groups over twice the cap are still cleaned at once.
[*] When two kinds of animals are over the cap in one farm, the second kind is no longer removed right after its warning.
[*] Farms without caps are not affected.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]動物太多的農場，就算玩家只是路過也壓得住了[/b]：以前玩家只停留十幾秒就離開時，繁殖上限每次最多取消 12 隻的懷孕，其餘照生，農場反而越長越大；清除上限也常常還沒輪到就又卸載了。現在農場剛載入時會優先檢查：
[list]
[*] 超過繁殖上限時，該取消的懷孕一次全部取消。
[*] 數量超過清除上限 2 倍時，不等下一次動物掃描就開始分批清。每個遊戲刻全服合計最多移除 3 隻不變，幾千隻的農場要多載入幾次才清得完。降到 2 倍以內後，剩下的照一般規則先警告、再清到上限（以前是剛警告就接著清完）。
[*] 沒超過 2 倍的農場照舊：先警告附近玩家，下一次檢查仍超過才清。沒設上限的農場不受影響。
[/list]
[*] [b]一座爆量農場不再拖住其他農場[/b]：以前要等它清完才會輪到別座；現在超過 2 倍的農場和其他農場輪流清。
[*] [b]剛警告就被清的情況[/b]：同一座農場有兩種動物都超過上限時，第二種可能剛發出警告就開始被清；現在一定等到下一次檢查。
[*] [b]動物清到上限後很快又超標，會重新警告[/b]：農場和圈地外的動物都一樣。以前會沿用上一次的警告，不再提醒就直接清。現在重新警告附近玩家，下一次檢查仍超過才清；服主改了上限也一樣。超過上限 2 倍的仍然直接開始清。
[*] [b]沙盒選項說明[/b]：農場清除上限的說明補上「超過 2 倍不會先警告」，動物掃描間隔的說明補上剛載入的農場會優先檢查。
[/list]
