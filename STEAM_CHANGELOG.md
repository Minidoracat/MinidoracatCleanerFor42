[h1]Minidoracat Cleaner for B42 42.23.0-0.12.1[/h1]
[i]2026-12-14[/i]

[b]English summary[/b]
[list]
[*] Now supports Build 42.23.0: requires game version 42.23.0 or later and Minidoracat UI 42.23.0-0.24.0 or later. Settings, cleanup logs and reward data stay where they were, so nothing needs to be moved.
[*] List manager: in singleplayer, applied lists take effect at once and show up when you reopen the window.
[*] List manager: in multiplayer, admins with sandbox permission now see the right-click entry; permission is checked again before sending, and "submitted" is no longer shown as "applied".
[*] Animal cleanup: changing a limit or removing a group mid-cleanup stops the old removal plan for that group.
[*] Dedicated servers with 1, 2 or 5-minute days: applying sandbox settings in game (list manager or admin panel) resets the day length to the client's value. Edit the settings file instead.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]改為支援 Build 42.23.0[/b]：需要 42.23.0 以上的遊戲版本與 Minidoracat UI 42.23.0-0.24.0 以上，單機與多人皆可。設定、清理紀錄與清理獎勵的資料位置都不變，升級不必搬檔。
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]清單管理器[/b]
[list]
[*] 單機套用後，清理器會立即使用新清單，重新開窗也看得到。
[*] 修正多人遊戲中有沙盒權限卻找不到右鍵選單的問題。送出前會再確認權限。
[*] 多人現在會分清楚「已送出」和「未送出」，不再提前顯示套用成功。若有人改過同一份清單，請先複製草稿、重開清單核對。
[*] 服主注意：專服的「每日長度」設成 1、2 或 5 分鐘時，從遊戲內送出沙盒設定（清單管理器或原版管理員面板都一樣）會把每日長度改成客戶端的值，這是 42.23.0 遊戲本身的限制。這類伺服器請複製清單，停服備份後直接編輯設定檔。
[/list]
[*] [b]動物清理[/b]：清理途中改了散養或全域上限，或把動物移出清理清單，清理器就會停用該群組的舊計畫，不再按舊設定繼續移除。
[/list]
