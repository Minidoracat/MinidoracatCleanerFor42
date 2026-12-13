# Minidoracat Cleaner

所有容器皆可刪除垃圾；自動清理範圍內過量的地板重複物品與動物

Project Zomboid Build 42 MOD。

## 功能

- **全容器刪除物品**：任何容器（背包、櫃子、車廂、地板…）右鍵單獨或批量刪除；一般物品直接刪，裝著東西的容器與 Pack & Throw 已裝入的膠囊刪除前有確認視窗（開在游標旁、不擋操作）。多人由伺服器端驗證後代為執行；最愛／裝備中的物品自動排除
- **地板物品自動清理**：雙層閾值（每 8×8 區塊上限＋掃描區域總量上限），整堆整堆清除最新丟棄的堆，物品落地即進入偵測佇列
- **動物數量清理**：範圍內同物種過多時清除超額；散養與圈養分開計數、各有獨立上限並可逐物種覆寫。圈養預設永不清理，命名／牽抱／掛鉤動物絕對保護
- **警告機制**：先警告、下一輪仍超量才清理——頭上持續紅字＋聊天室訊息＋音效，清理後綠字通知並顯示剩餘數
- **接觸者追蹤**：記錄物品最後接觸者／丟棄者，顯示於物品提示資訊
- **清理紀錄檔**：警告與清理事件寫入 `<cachedir>/Logs/<啟動時間>_MinidoracatCleanerFor42.txt`（單機／客戶端＝`%USERPROFILE%\Zomboid\Logs\`；專用伺服器預設 `~/Zomboid/Logs/`，有帶 `-cachedir=` 則依該路徑），事件類型 `warn` / `auto_clean` / `animal_clean` / `manual_delete`，含時間、物品／物種、數量、座標、丟棄者
- **清單管理器**：在地面按右鍵，用名稱或 ID 搜尋物品／動物，可複製清單或套用到沙盒。多人有沙盒權限即可開啟和套用，送出後請等伺服器同步。清單請用英文 ID 或群組 key，例如 `Base.Log,Base.Nails`
- **批量生成動物**：右鍵一次生成 10／25／50／100 隻。這是獨立的測試工具，預設隱藏；有沙盒權限不代表能用。多人開啟選項後若仍看不到，可在隔離測試環境用 `-debug` 顯示；伺服器仍會檢查 `AnimalCheats` 權限。
- **沙盒選項**：一般、物品、動物、清理獎勵。專用伺服器的設定檔是伺服器端的 `<cachedir>/Server/<伺服器名稱>_SandboxVars.lua`，不是客戶端的清單檔
- **十二語系**：EN / CH / CN / JP / KO / RU / ES / PTBR / TR / FR / PL / DE（ES 同時用於 AR／ES_CL／ES_MX，PTBR 同時用於 PT）

## 安裝

- Steam Workshop：[Minidoracat Cleaner](https://steamcommunity.com/sharedfiles/filedetails/?id=3779823349)
- 手動安裝：把 `MOD/MinidoracatCleanerFor42/Contents/mods/MinidoracatCleanerFor42` 複製到 `%USERPROFILE%\Zomboid\mods\` 並將資料夾改名為 `MinidoracatCleanerFor42`

## 開發

- `link_workshop.bat`：手動同步、狀態檢查與歸檔卸載（實體副本）
- `PZ_Test.bat`：啟動前自動同步 MOD 與家族依賴；Steam／no-Steam／Debug／多開皆保留。資料邊界見 `../pz-family-docs/tools.md`
- `scripts/poster/finish_poster.py`：把主視覺疊上 PZ 風標題板，輸出 `poster.png` / `preview.png`

## 版本

版本號格式：`{PZ 版本}-{mod 版本}`（例 `42.20.2-0.1.0`），詳見 [CHANGELOG.md](CHANGELOG.md)。

## 授權

本專案採 [MIT License](LICENSE)，Copyright (c) 2026 Minidoracat，涵蓋本 repo 內自製的程式、文件與美術素材（封面主視覺為自行以 AI 影像生成後製，非遊戲擷圖）。

不在本授權範圍內：

- Project Zomboid 本體與其遊戲素材版權屬 The Indie Stone；程式註解中的 `*.java:行號` 僅為相容性研究的出處標註，未收錄原始碼。
- 家族依賴 `MinidoracatUIFor42`（`mod.info` 的 `require`）為獨立專案，不隨本 repo 散布，授權見該專案。
- `scripts/poster/finish_poster.py` 於執行時讀取 Windows 系統字型，字型本身不隨本專案散布。

## 作者

Minidoracat — [Discord](https://discord.gg/Gur2V67) | [Twitch](https://www.twitch.tv/minidoracat)

### 發布到 Workshop

雙擊 `Publish_Workshop.bat`：先確認 Steam 用戶端已以作者帳號登入（未登入會喚起 Steam 並等你登入後重試），
再選擇更新 MOD 內容（含 `STEAM_CHANGELOG.md` 更新說明）／GIF 封面／簡介／全部；提交後回查 Steam，
任一不符即以非零碼結束。設定在 `scripts/workshop_publish.json`（Workshop ID、簡介語言槽來源、GIF 路徑）。

```
uv run --no-project python -B scripts/publish_workshop.py --mode all --yes       # 自動化／AI；或 content / preview / description
uv run --no-project python -B scripts/publish_workshop.py --mode all --dry-run   # 只檢查、顯示計畫
```

退出碼：`0` 成功／`2` 參數或取消／`3` 未登入、帳號不是擁有者／`4` 前置檢查失敗／`5` 提交失敗／`6` 已提交但回查不符。
網頁動態封面放 `MOD/<資料夾>/workshop/preview.gif`（不在 `Contents/`，不會下載給玩家）；遊戲內上傳器仍用 `preview.png`，
且每次會把網頁封面覆回靜態，需要動態封面時一律改用本工具發布。
