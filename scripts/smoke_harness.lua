--[[
用假的 PZ 全域驅動真正的 Core.lua / WorldScanner.lua / Commands.lua / AnimalScanner.lua /
DropStamp.lua / Client.lua / Tooltip.lua / AnimalBreeding.lua / Picker.lua / WorldAudit.lua / Rewards.lua /
RewardUI.lua／DropWatch.lua，跑五十三個情境並斷言結果。

    lua scripts/smoke_harness.lua        （在 repo 根目錄執行）

情境一：自動清理的 normal／high 雙桶分流（掃描 → 警告 → 下一輪確認 → 刪除）
情境二：批次手動刪除的索引建立與安全邊界（範圍外、被牆阻隔、最愛物品都不得被刪）
情境三：提早退出（只刪背包內物品時不得掃描世界，但也不得因此略過把關）
情境四：拒絕路徑（保險屋拒絕、無所在格）與記憶體配置上限
情境五：週期掃描修復被刪空的容器（三種正常狀態當對照組，確認修復不外溢）
情境六：Kahlua 缺少的標準 Lua 全域（原始碼靜態掃描）
情境七：批量生成動物的右鍵選單預設值（單人／MP／管理員／-debug 四種組合）
情境八：chunk-scope 警告記錄的生命週期——區塊卸載時不得誤判「已解決」，回到上限內要即時
        回收，未觀測超過 staleMs 也要回收（不得無界滯留）
情境九：area-scope 的同款生命週期——判定只看「這筆計數的來源區塊」有沒有本輪未觀測到的，
        而不是「區域內任一區塊未觀測」（後者恆真，掃描盒比引擎載入視窗大一圈）
情境十：area 來源清單必須合併而非覆寫——部分來源卸載時仍超標並清理後，可觀測總數會掉到
        門檻以下，清單若忘掉那個卸載來源就會誤判「已解決」（真實總數仍超標）
情境十一：掃描途中卸載——一個區塊 64 格而每 tick 預算 48 格，掃描必定跨 tick，載入狀態
          必須每個 tick 重查，否則低估的計數會帶著「已觀測」而讓記錄被誤判已解決
情境十二：area 記錄是 per-player——玩家搬家後，舊來源區塊即使還在別人的掃描盒裡（且未載入），
          也不得再算進他的來源集，否則 underCounted 恆真 ⇒ 記錄永遠不會在達標輪被回收 ⇒
          下次超標時直接沿用舊記錄清理、不再給玩家警告
情境十三：area 刪除前的 live recount——佇列跨 tick 消化時，玩家自己把數量撿回上限內，
          後續還排著的 victim 必須被取消，不能刪到低於上限
情境十四：來源集依計數降冪截到 AREA_RECOUNT_CHUNKS_PER_TICK 塊，截斷後的下界若證明不了超標
          就整批不排入（否則每輪都排入註定被取消的 victim），並留下管理員可見的診斷
情境十五：來源集只保留計數最高的 N 塊——保留錯的 N 塊會讓下界證明不了超標，明顯超標的
          熱點被永久放過（同時釘住 top-N 的插入位置與替換決策）
情境十六：單 tick 的載入探測次數受額度封頂，且跨 fullType 有效（0-cache 只在同 bucket ＋
          同 fullType 之間共用，多型別的 victim 會各自重新探測同一批卸載來源）
情境十七：單一格子的物品數超過走訪額度時，計數必須跨 tick 續算（格數封頂不等於成本封頂：
          worldObjects 沒有容量上限），且單 tick 的走訪峰值不得超過額度
情境十八：victim 落在超大同格清單尾端時仍要找得到（find 必須反向掃，因為候選依 item ID
          由大到小挑而掉落物 append 在尾端）；victim 前面隔著超過額度的物件時要觸頂放掉
情境十九：刪除前必須讀**當前**上限而不是排入當時的快照——管理員可在執行期改 sandbox，
          照舊值刪會刪掉當前政策允許保留的物品
情境二十：同型的多個 victim 必須共用「來源讀不到」的結論（0-cache 以 bucket＋fullType 為界，
          否則每個 victim 各自重探同一批卸載來源）
情境二十一：多位玩家的掃描盒重疊時，重疊區塊只能掃一次——去重表必須跨 tick 存活，且
            fixture 要挑到讓「第二次命中」真的落在第二個 tick
情境二十二：玩家站在 z≠0 時，z=0 與當前層都要掃（少了這條，二樓玩家看不到樓下的堆積）
情境二十三：區塊清單的漸進建構——建構期間不掃描，且必須每 tick 前進到完成
情境二十四：物品清理的分類總開關（關閉時連超標也不動，重新開啟後要恢復）
情境二十五：單一熱點落盤失敗不得牽連其他熱點，例外仍要可見，且已寫出的熱點不得被重放
情境二十六：刪除爆發中途被停用時，已刪除的部分仍要落盤（落盤的第二個出口）
情境二十七：章的欄位精簡與舊格式遷移——同一小時同一人的章必須逐 byte 相同（容器封包的
            CompressIdenticalItems 命中前提）、寫新 key 要就地刪舊 key、舊存檔的章仍讀得到，
            且名字裡的欄位分隔符不得用來偽造時間
情境二十八：分桶判定必須讀新 MIC42_d 與舊 lastDroppedBy；少任一路徑就會把玩家丟棄物誤分
            到高容忍桶，而原 fixture 全用舊 key 時這個迴歸會靜默穿過
情境二十九：touch 指令的完整 server 呼叫鏈——首次蓋章、覆蓋偵測、touch_overwrite 聚合 log、
            touchAck 的 server 整點值；釘住 Commands.lua 的 readTouch 呼叫點
情境三十：不同操作歷史最後必須以同一順序插入 MIC42_d→MIC42_t；順序是
          CompressIdenticalItems 逐 byte 比對的一部分
情境三十一：AnimalGroupList 的 `*`／`all` 解析語意（Core 層純函式）
情境三十二：AnimalScanner 的真實掃描——`*` 讓未列群組進清理（釘住 sentinel 消費點）、
            remove 跨 tick 攤平且單 tick 不超過 ANIMALS_PER_TICK、總量仍等於
            ANIMALS_PER_ROUND、NaN 座標跳過並留診斷、清理中關掉開關要停手且已刪部分落盤
情境三十三：server 端 drop 路徑（OnProcessTransaction）真的寫新章格式且不留舊 key；
            釘住 DropStamp 的 stampDrop／stampMove 呼叫點（改名漏改只有實機才炸）
情境三十四：多個 bucket ＝ 多個 job——佇列要逐個推進（Kahlua 上 `#` 會因就地設 nil 而回 0
            的最小反例形態）、每輪額度跨 job 分配、每個 job 各一行 animal_clean，
            以及「額度用盡而根本沒被嘗試的 job」不得寫 animal_protected_over
情境三十五：client 端 touchAck 走 Core 的 writeTouch，寫新章格式且不留舊 key
            （第 1 輪點出的 client 半邊覆蓋缺口）
情境三十六：recount 邊界——原候選走出原玩家半徑後不再計入舊 bucket；單一 plan
            超過 visit budget 時 fail-closed 不刪並寫 animal_recount_unprovable；
            stray／zone 兩份 plan 各有 NaN 時 animal_nan 的 skipped 要加總
情境三十七：Tooltip client 消費端真的讀新章——無章物品退回原 render；有章物品**先讓下游 render
            畫完**（不再整個重畫 vanilla，SRJ 等在 render 加料的 MOD 不會被吃掉），量下游在
            self 上畫的矩形最底，把章貼在其下（下游畫在框外的第二框也算）；本幀沒收到矩形不畫
            孤立框；螢幕底放不下改貼上方、上方也不夠就省略；recorder 用完必還原（含下游拋錯、
            實例原本就有 own drawRect 的情況）；小時章會進 Calendar/SimpleDateFormat 格式化路徑
情境三十八：全域散養上限——離所有玩家超過 AnimalScanRadius 的已載入動物在 per-player
            分桶裡根本不存在，只有全域桶看得到；全域上限只管散養（圈養是玩家資產）、
            不對任何玩家發通知；兩個維度同時超標時同一隻不得被兩個 job 各刪一次
            （remove 之後 getSquare() 仍回原格、isDead() 仍是 false，判定只能靠
            candidate.removed 旗標）
情境三十九：農場繁殖上限——達上限時取消還沒出生的（懷孕、受精蛋）而不刪現有牲畜；
            由 EveryTenMinutes 武裝（遊戲時鐘）、OnTick 分批消化；懷孕按該物種一胎
            最大隻數預留額度；取消時兩個欄位必須成對清零（只關 fertilized 而留著
            fertilizedTime 會讓母禽永久不孕）；地面蛋要發 ItemStats；一整組相連圈地
            與其中所有群組每個 pass 合計只付一次 getAllDZones；逐群組覆寫
            （RanchBreedingOverrides）蓋過共用預設、覆寫 0＝該群組不抑制、
            共用預設 0 時覆寫仍獨自武裝；老年不佔繁殖名額（算進去會讓停在上限的牧場斷代）
情境四十：農場清除——以「每座農場」（連通圈地）計數，兩段式警告（emergency 直清）；
            同 tick 走訪＝天然 recount（不持跨 tick 候選）；與 scanner 共用 3/tick 移除
            預算（各自 3/tick 會推翻活鎖降壓）；保護個體計入現存數但不可刪；NaN 計數
            不刪；雞舍內計數不進候選；老年優先、其次幼體；警告記錄隨群組消失回收
情境四十一：清單產生器直通沙盒——token 級 WYSIWYG（預載原始 token 原樣保留、同 group
            upsert 原位替換、整值寫回）、權限 gate 鏡射封包層 Capability 守門、
            getOptionByName 先擋未宣告選項（set 對未知名拋 Java 例外）、SP 不送封包、
            MP 走 copy→sendToServer 的 vanilla 封包鏈；單一清單超過 32767 bytes 時清單管理器與原版沙盒
            面板都不送出、草稿保留；同一零件三種車型的顯示名不同、寫入的仍是物品 ID
情境四十二：家具搬移與建造的稽核紀錄與放置者查詢——撿／放要分得出來且帶物件名、建造只記
            真的蓋出來的、轉向不改放置者、查詢限半徑、client 只顯示仍存在的物件
情境四十三：物品放進工作站前清章——offerItem 當下新舊章都已清除（vanilla 隨即 sync 並在製作期間
            每秒全服廣播）、不動其他 modData、原回傳值照傳
情境四十四：沙盒清單的全形逗號分隔——真正的 U+FF0C（沙盒 UI 設定）與 SandboxVars.lua 載入後
            被 Kahlua lexer 截成的 "\f" 都要切開
情境四十五：專用伺服器重開截壞非 ASCII 沙盒值的對策——短 token（< 3 byte）只整字比對（PH 不再比中
            Base.Phone、tv 仍比中 Base.TV、中文 token 仍子字串比中翻譯名、動物覆寫同規則）；開機與
            管理員進服的文字檢查報出非 ASCII（\x01、U+FFFD）與比不中任何物品／群組的 token，
            乾淨的 ASCII 設定零回報、沒有沙盒權限的玩家收不到
情境四十六：動物清單選項的解析快取——農場治理每 tick 都讀圈養覆寫與群組清單，沙盒值沒變就
            不重解析（五個讀取函式各自釘住）；執行期改值後下一輪照新值；名稱索引還沒建成時
            算出的結果不快取（否則種類 key 與翻譯名會凍成原樣 token）
情境四十七：手動刪除的確認（client 右鍵→〔主框→膠囊框〕→送出）——一般物品（沒有膠囊、沒有裝著東西的
            容器；空容器也算）不跳框直接送（單機在本機刪），選單選項帶原版垃圾袋圖示，有略過的最愛或超過
            上限的件數時改用右上角提示；有裝著東西的容器或膠囊（只選膠囊也算）才跳主框：主框逐項列出（依名稱
            合併、有內容的在前並寫容器裡的件數、超過 8 種併一列且寫出其中容器裡的件數、寫出略過的最愛件數，
            可刪滿上限後照樣數完、超過上限的寫出「另外 N 件這次不會刪除」）；主框按取消不送；選取裡（含袋子裡，
            不走進膠囊本身）有 PackThrow 已收膠囊時，主框按刪除後再跳膠囊框點名，膠囊框按取消＝整批不送；
            沒有膠囊時主框按刪除就送；框開著時內容變了（多了膠囊、袋子被清空），按刪除時從頭重新確認；
            袋子走訪額度用完時膠囊框寫「沒檢查完」；框不擋操作（退回框開在游標上、夾在畫面裡、手把玩家放在
            自己那塊畫面中央、收框不改遊戲速度；框架 rev 26 時帶 modal = false 與 anchor，舊框架與分割畫面
            第 2–4 位手把玩家走原版框）；伺服器照舊刪膠囊，manual_delete 紀錄帶 contained=
情境四十八：清理獎勵的伺服器端（GitHub #1）——只發 MP 手動刪除、確實從格子移除的安全地上物品；
            伺服器自己觀測落地時間（換格重計、輪替兩代、一個門檻內又滿就不輪替）；每日上限、每件枚數
            與截斷；帳戶各自獨立、換日重算、獎勵日倒退停發、重啟不重領；Economy 拒絕分來源層（全服
            冷卻）與帳戶層（只冷卻那個帳戶並沿用錯誤碼）、rate_limited 不冷卻、拋錯不退額度並全服冷卻；
            rewardResult／rewardStatusQuery／rewardPeek 三則指令（暫停條件、服主設定問題、預查距離與件數上限）
情境四十九：清理獎勵的客戶端介面——進服介紹一次、刪除選項的提示（規則、預查、額度、副座位、門檻 0）、
            預查 token 與逾時、合格物品綠框（原版每幀蓋色後補回）、結算通知的原因與 30 秒節流、狀態重查
            時機與 10 秒節流、服主設定問題與管理台捷徑；右鍵選單與伺服器回覆的接線
情境五十：短暫載入的超標牧場——兩個時鐘都等不到時，載入就取消全部懷孕、超過 2 倍的先清；補算晚到
            的懷孕再取消一次；一般超標照舊等警告；地面蛋的封包額度、刪除前重數、一座爆量農場不卡住
            別座、大農場走訪的成本上限；清到上限後又超標或上限改了要重新警告
            （排在情境四十之後，共用同一套農場 fixture）
情境五十一：說明文字與實際行為一致（卡 #579）——高容忍的兩項上限各自獨立，單一項設 0 照樣清、兩項都 0
            才不清；各語言說明寫出另一項、覆寫的例外（引用的選項名與介面上的標題一致）與超過 2 倍不先警告
            （另含：手動刪除關掉後管理員與地上物品也不能刪、關閉記錄後原生物與舊物改用一般上限）
情境五十二：多人從身上背包、箱子、屍體、地上的袋子、車廂拖到地上也記丟棄者——登記時伺服器親眼看到東西在拿得到的
            容器裡、落地時同一實例落在登記的那一格才蓋；取消、過期、死亡、離線、換手、拆箱、兩人搶同一件、
            封包亂序、偽造的來源一律不蓋；客戶端先送登記再開始搬、取消用原本那位玩家送、補章通知寫回本地
情境五十三：清理警告與完成通知的車輛零件帶車型

為什麼需要它：luac -p 只驗語法，抓不到「改了函式簽章但漏改呼叫點」這類執行期錯誤——
hotspotKey 從兩參數改成三參數時漏改了 processDeleteQueue 的呼叫點，要等第一件物品真的被
刪除才會炸。情境二～四則是守住 buildAccessibleIndex 改寫後的可及性判定不出現漏洞，
以及配置量不隨「範圍內有幾件物品」放大（Kahlua 每個 table 都是獨立的 KahluaTableImpl／
LinkedHashMap，不是標準 Lua 那種輕量 table，10 萬筆 record 實測約 35 MiB）。

限制：這是標準 Lua 5.x，不是遊戲用的 Kahlua。它能抓邏輯／arity／nil 錯誤與可及性回歸，
但**不能**證明 Kahlua 專屬行為（table.sort 遞迴深度、Java field 不暴露、rawget 呼叫形式）。
那些仍然只能靠反編譯查證與實機測試。
]]

local MEDIA = "MOD/MinidoracatCleanerFor42/Contents/mods/MinidoracatCleanerFor42/42/media/lua"

-- ===== 假的 PZ 全域 =====
-- 起始時間必須大於掃描間隔：queuePeriodicScan 的條件是 now - lastPeriodicAt >= interval，
-- 而 lastPeriodicAt 初值為 0。遊戲裡 getTimestampMs() 本來就是很大的系統時間
local nowMs = 5000000
-- epoch 秒（getTimestamp()，LuaManager.java:9259-9264）。刻意與 nowMs 分開：
-- 遊戲裡本來就是不同時鐘。STAMP_HOUR 是測試常數（刻意不用 local：main chunk 已逼近
-- Lua/Kahlua 的 200 locals 上限），情境 27-30 用來驗證小時取整。
STAMP_HOUR = 1787479200
local nowSec = STAMP_HOUR
local logLines = {}
local sentCommands = {}

function getTimestampMs() return nowMs end
function getTimestamp() return nowSec end
function isClient() return false end
function isServer() return true end
function writeLog(_, text) logLines[#logLines + 1] = text end
function getItemNameFromFullType(fullType) return fullType end
function getScriptManager() return { FindItem = function() return nil end } end
function sendServerCommand(playerObj, _, command, args)
    sentCommands[#sentCommands + 1] = { player = playerObj, command = command, args = args }
end
function sendRemoveItemFromContainer() end
function getText(key) return key end

-- getAllZones 供 AnimalScanner 的 buildZoneCache 用。刻意不透過 javaList（它在下面才宣告，
-- 這裡的 closure 抓不到），自己回 java 風格容器。預設無圈地，動物情境自行填 ANIMAL_ZONES
ANIMAL_ZONES = {}
DesignationZoneAnimal = {
    removeItemFromGround = function() end,
    getAllZones = function()
        local items = ANIMAL_ZONES
        return {
            size = function() return #items end,
            get = function(_, i) return items[i + 1] end,
            contains = function(_, zone)
                for _, item in ipairs(items) do
                    if item == zone then return true end
                end
                return false
            end,
        }
    end,
}

-- 這兩個開關供負面測試切換：保險屋拒絕、以及玩家沒有所在格
local safehouseAllows = true
local playerHasSquare = true
SafeHouse = { isSafehouseAllowLoot = function() return safehouseAllows end }

-- instanceof 只需分辨容器；假物件用 _isContainer 標記
function instanceof(obj, class)
    if class == "InventoryContainer" then
        return type(obj) == "table" and obj._isContainer == true
    end
    return false
end

SandboxVars = {
    MinidoracatCleanerFor42 = {
        MaxFloorItemsPerType = 10,
        MaxFloorItemsPerTypeArea = 40,
        HighToleranceMaxPerType = 100,
        HighToleranceMaxPerTypeArea = 400,
        HighToleranceList = "",
        ProtectList = "",
        TouchTraceEnabled = true,
        AllowManualDelete = true,
        ScanRadius = 16,
        ScanIntervalSeconds = 60,
    },
}

local tickHandlers, clientCommandHandlers, worldMenuHandlers = {}, {}, {}
-- OnGameStart／OnProcessTransaction 供 DropStamp 的 server 端 drop 路徑用；
-- OnServerCommand／OnCreatePlayer 供 Client／Tooltip 的 client 消費端用。
-- 全域而非 local：main chunk 的 200 locals 額度已滿（見檔頭 STAMP_HOUR 同註）
GAME_START_HANDLERS, TRANSACTION_HANDLERS, SERVER_COMMAND_HANDLERS, CREATE_PLAYER_HANDLERS = {}, {}, {}, {}
-- EveryTenMinutes 供 AnimalBreeding 的抑制 arming 用（GameTime.java:636-650 的遊戲分鐘事件）
TEN_MINUTE_HANDLERS = {}
-- OnServerStarted 供 WorldAudit 的 hook 安裝用
SERVER_STARTED_HANDLERS = {}
-- 物品右鍵選單（ContextMenu 的手動刪除），情境四十七用
INVENTORY_MENU_HANDLERS = {}
Events = setmetatable({}, {
    __index = function(_, name)
        return {
            Add = function(fn)
                if name == "OnTick" then tickHandlers[#tickHandlers + 1] = fn
                elseif name == "OnClientCommand" then clientCommandHandlers[#clientCommandHandlers + 1] = fn
                elseif name == "OnFillWorldObjectContextMenu" then worldMenuHandlers[#worldMenuHandlers + 1] = fn
                elseif name == "OnFillInventoryObjectContextMenu" then INVENTORY_MENU_HANDLERS[#INVENTORY_MENU_HANDLERS + 1] = fn
                elseif name == "OnGameStart" then GAME_START_HANDLERS[#GAME_START_HANDLERS + 1] = fn
                elseif name == "OnProcessTransaction" then TRANSACTION_HANDLERS[#TRANSACTION_HANDLERS + 1] = fn
                elseif name == "OnServerCommand" then SERVER_COMMAND_HANDLERS[#SERVER_COMMAND_HANDLERS + 1] = fn
                elseif name == "OnCreatePlayer" then CREATE_PLAYER_HANDLERS[#CREATE_PLAYER_HANDLERS + 1] = fn
                elseif name == "EveryTenMinutes" then TEN_MINUTE_HANDLERS[#TEN_MINUTE_HANDLERS + 1] = fn
                elseif name == "OnServerStarted" then SERVER_STARTED_HANDLERS[#SERVER_STARTED_HANDLERS + 1] = fn end
            end,
            -- 只有 OnTick 需要（Client 的 sandboxTextQuery 送出後移除自己）
            Remove = function(fn)
                if name ~= "OnTick" then return end
                for i = #tickHandlers, 1, -1 do
                    if tickHandlers[i] == fn then table.remove(tickHandlers, i) end
                end
            end,
        }
    end,
})

-- java 風格容器（size()/get(i)，0-based）
local function javaList(items)
    local list
    list = {
        size = function() return #items end,
        get = function(_, i) return items[i + 1] end,
        -- ArrayList.addAll：抑制路徑要把 hutch 內的動物併進 getAnimalsConnected 的結果
        -- （照抄 vanilla ISDesignationAnimalZoneUI.lua:373）。真實的 getAnimalsConnected
        -- 回的是**新** ArrayList（DesignationZoneAnimal.java:436），所以 addAll 不會污染
        -- 引擎狀態——mock 的 zone 也必須每次回新 list 才忠於這一點
        addAll = function(_, other)
            local src = other and other._raw
            if src then
                for _, value in ipairs(src) do
                    items[#items + 1] = value
                end
            end
            return true
        end,
        -- HashMap.values()：Lua 端只會拿它去 addAll 或走 iterator
        values = function() return list end,
        iterator = function()
            local index = 0
            return {
                hasNext = function() return index < #items end,
                next = function()
                    index = index + 1
                    return items[index]
                end,
            }
        end,
        _raw = items,
    }
    return list
end

-- java.util.HashSet 的形狀：size()/iterator()，**沒有 get(i)**；Lua 端只能當 addAll 引數或走 iterator。
-- 42.22 DesignationZoneAnimal.getAnimalsInZone() 回這個（DesignationZoneAnimal.java:395-396）
local function javaSet(items)
    local set = javaList(items)
    set.get = nil
    return set
end

-- java.util.ArrayList 的最小暴露：AnimalBreeding 用 ArrayList.new() 當橋接容器
-- （getAnimalInside():values() 回 package-private 的 HashMap$Values，只能當引數不能當
-- receiver）。vanilla Lua 大量用例（ISItemSlot.lua:414 等）
ArrayList = { new = function() return javaList({}) end }

-- ===== 世界模型 =====
local world = {}
local gridLookups = 0   -- 用來證明「提早退出」真的沒去碰世界
-- 卸載輪的活性檢查用：只計 probeChunk 這一個區塊的查詢次數。全域 gridLookups 會被其他
-- 區塊的查詢滿足，證明不了「目標區塊真的被走訪過」——AGENTS.md 踩坑錄記過這個坑：
-- 上限／缺席類斷言必須配活性檢查，否則掃描先在別處返回時測試會空轉假通過
local probeChunk = nil
local probeLookups = 0
-- 掃描器對 probeChunk 查了幾次「載入狀態」。未載入的區塊現在會被整塊跳過（只查一次載入
-- 狀態、不再逐格 getGridSquare），所以活性檢查改成「確實查過載入狀態」＋「確實沒逐格查」
-- 兩條——後者順帶釘住那個省掉 64 次無效查詢的效能改善
local probeChunkChecks = 0
-- 全域載入探測次數（不限特定區塊）：area recount 的單 tick 探測上限用它斷言
local chunkCheckTotal = 0
-- 模擬「區塊未載入」：getGridSquare 一律回 nil（Lua 端走 IsoCell.java:3181-3183 分派，
-- dedicated server 進 ServerMap.java:682-687，單機進 IsoCell.java:3197-3206），但 world 裡的
-- square 與其上的物品原封不動——這正是引擎的真實狀態（資料在存檔裡，只是沒載進記憶體）。
-- 不可改成把 square 從 world 移除：countFloor 是遍歷 world 數的，那樣連「東西還在」都測不到
local unloadedChunks = {}
-- 模擬「掃描途中卸載」：對指定區塊，第一次被查載入狀態時照常回報已載入，第二次起連同
-- getGridSquare 一律回 nil。用「被查幾次載入狀態」而不是「掃了幾格」當門檻，是因為單一區塊
-- 的掃描會從哪一格跨到下一個 tick，取決於前面區塊吃掉多少預算——綁格數的話門檻會跟著浮動。
-- 一個區塊 64 格而每 tick 預算只有 48 格 ⇒ 掃描必定跨 tick，這正是「只在起頭查一次載入狀態」
-- 擋不住、而「每個 tick 重查」才擋得住的情境
local partialUnload = nil
local function partialGone(cx, cy, z)
    return partialUnload ~= nil
        and partialUnload.key == (cx .. "," .. cy .. "," .. z)
        and partialUnload.checks > 1
end
local function squareKey(x, y, z) return x .. "," .. y .. "," .. z end

local function getOrMakeSquare(x, y, z)
    local key = squareKey(x, y, z)
    if world[key] then return world[key] end
    local square = {
        _objs = {}, _containers = {}, _blocked = false,
        getX = function() return x end,
        getY = function() return y end,
        getZ = function() return z end,
        getWorldObjects = function(self) return javaList(self._objs) end,
        getStaticMovingObjects = function() return javaList({}) end,
        getObjects = function(self) return javaList(self._containers) end,
        getVehicleContainer = function() return nil end,
        isBlockedTo = function(self) return self._blocked end,
        transmitRemoveItemFromSquare = function() end,
        removeWorldObject = function(self, worldObj)
            for i, o in ipairs(self._objs) do
                if o == worldObj then table.remove(self._objs, i) break end
            end
        end,
    }
    world[key] = square
    return square
end

function getCell()
    return {
        -- IsoCell.getAnimals()。預設 nil（＝世界沒有動物清單），既有情境因此完全不受
        -- AnimalScanner 的 onTick 影響；動物情境自行填 ANIMAL_ROSTER
        -- IsoCell.getAnimals() 走 cell 的 objectList（IsoCell.java:4573-4582），而
        -- `animal:remove()` → `delete()` → `removeFromWorld()` 會把自己從那份清單移除。
        -- 所以已移除的動物**下一輪掃描就看不到了**——這裡必須跟著過濾，否則已刪動物會
        -- 一直回到新一輪的計數裡（而它們的 getSquare() 仍回原格，見 makeTestAnimal 的
        -- 忠於引擎說明），把「刪到上限」變成永不收斂。
        -- 注意這只涵蓋「跨輪」：同一輪的 plan.list 直接持有 candidate 參照，不經這裡，
        -- 那條由生產程式碼的 candidate.removed 旗標負責。
        getAnimals = function()
            if not ANIMAL_ROSTER then
                return nil
            end
            local alive = {}
            for _, animal in ipairs(ANIMAL_ROSTER) do
                if not animal.isGone() then
                    alive[#alive + 1] = animal
                end
            end
            return javaList(alive)
        end,
        getGridSquare = function(_, x, y, z)
            gridLookups = gridLookups + 1
            local cx, cy = math.floor(x / 8), math.floor(y / 8)
            if probeChunk and z == probeChunk.z and cx == probeChunk.cx and cy == probeChunk.cy then
                probeLookups = probeLookups + 1
            end
            if unloadedChunks[cx .. "," .. cy .. "," .. z] then
                return nil
            end
            if partialGone(cx, cy, z) then
                return nil
            end
            return world[squareKey(x, y, z)]
        end,
        -- IsoCell.getChunkForGridSquare（IsoCell.java:334-358）：參數是 world-square 座標，
        -- 未載入回 nil。harness 以「該 chunk 內建過任何 square」代表引擎已把這塊載入，
        -- 並讓 unloadedChunks 一律視為未載入，與 getGridSquare 的判定保持一致
        getChunkForGridSquare = function(_, x, y, z)
            local cx, cy = math.floor(x / 8), math.floor(y / 8)
            -- 全域計數：area recount 的載入探測上限用它斷言（情境十六）。探測不逐格查 square，
            -- 所以 gridLookups 抓不到這條成本
            chunkCheckTotal = chunkCheckTotal + 1
            if probeChunk and z == probeChunk.z and cx == probeChunk.cx and cy == probeChunk.cy then
                probeChunkChecks = probeChunkChecks + 1
            end
            if partialUnload and partialUnload.key == (cx .. "," .. cy .. "," .. z) then
                partialUnload.checks = partialUnload.checks + 1
            end
            if unloadedChunks[cx .. "," .. cy .. "," .. z] or partialGone(cx, cy, z) then
                return nil
            end
            for px = cx * 8, cx * 8 + 7 do
                for py = cy * 8, cy * 8 + 7 do
                    if world[squareKey(px, py, z)] then
                        return { cx = cx, cy = cy, z = z }
                    end
                end
            end
            return nil
        end,
    }
end

local nextID = 1000
-- dropper 章一律以新格式（MIC42_d）建立。情境一到二十六必須跑真實寫入形狀，
-- 否則只練到 readDrop 的 legacy fallback（review：改回只讀舊 key 時 27 情境全綠）。
-- 舊格式相容讀取由 makeLegacyItem 與情境二十七⑥⑦、二十八覆蓋。
local function makeItemWith(fullType, dropKey, dropper)
    nextID = nextID + 1
    local modData = {}
    if dropper then modData[dropKey] = dropper end
    return {
        _id = nextID, _fullType = fullType, _modData = modData, _favorite = false, _container = nil,
        getID = function(self) return self._id end,
        getFullType = function(self) return self._fullType end,
        isFavorite = function(self) return self._favorite end,
        hasModData = function() return true end,
        getModData = function(self) return self._modData end,
        setWorldItem = function() end,
        getContainer = function(self) return self._container end,
    }
end

local function makeItem(fullType, dropper)
    return makeItemWith(fullType, "MIC42_d", dropper)
end

-- 0.3.0 舊格式 fixture：釘住「沒再被碰過的舊物品」的相容讀取（分桶與顯示）
local function makeLegacyItem(fullType, dropper)
    return makeItemWith(fullType, "MIC42_lastDroppedBy", dropper)
end

-- 哪張 overlay 屬於哪些底圖（ContainerOverlays.java:87-113 建的反查表）。
-- 沒登記在這裡的 overlay＝來路不明，修復必須放過它
local overlayOwners = {
    ["shelf_full"] = { "shelf_base" },
}

-- 家具容器：getParent 非 nil 才通得過 isSyncableContainer 的 MP 檢查。
-- getParent 回傳的是貨架本體（IsoObject），它身上掛著滿／空的 overlay 貼圖
local function makeContainer(owner)
    local c
    local parent = owner == "furniture" and {
        _sprite = "shelf_base",
        _overlay = "shelf_full",
        _inOverlayMap = true,     -- 底圖登記在容器 overlay 表裡＝真的是貨架
        _hotSaves = 0,
        getSprite = function(self) return { getName = function() return self._sprite end } end,
        getOverlaySprite = function(self)
            if not self._overlay then return nil end
            local name = self._overlay
            return { getName = function() return name end }
        end,
        getContainer = function(self) return self._container end,
        getContainerCount = function() return 1 end,
        getContainerByIndex = function(self) return self._container end,
        flagForHotSave = function(self) self._hotSaves = self._hotSaves + 1 end,
    } or nil
    c = {
        _items = {},
        _looted = false,
        _parent = parent,
        getItems = function(self) return javaList(self._items) end,
        isEmpty = function(self) return #self._items == 0 end,
        getCharacter = function() return owner == "player" and true or nil end,
        getParent = function(self) return self._parent end,
        getWorldItem = function() return nil end,
        setHasBeenLooted = function(self, value) self._looted = value end,
        isHasBeenLooted = function(self) return self._looted end,
        DoRemoveItem = function(self, item)
            for i, it in ipairs(self._items) do
                if it == item then table.remove(self._items, i) break end
            end
        end,
        add = function(self, item) self._items[#self._items + 1] = item; item._container = c; return item end,
    }
    if parent then
        -- 反向連結：讓 ItemPicker.updateOverlaySprite 能照 ContainerOverlays.java:147 的規則
        -- （容器空了就把 overlay 清成 nil）重算
        parent._container = c
    end
    return c
end

-- ContainerOverlays.java:139-178 的行為骨架：底圖沒登記在容器 overlay 表裡就把 overlay
-- 清成 nil（這正是誤判會抹掉工作站進度貼圖的原因），登記了則依件數重算
ItemPicker = {
    updateOverlaySprite = function(obj)
        if not obj then return end
        if not obj._inOverlayMap or (obj._container and #obj._container._items == 0) then
            obj._overlay = nil
        end
    end,
}

-- ContainerOverlays.java:131-133 與 :135-137：底圖是否登記在容器 overlay 表裡，
-- 以及某張 overlay 反查得到哪些底圖（用來確認 overlay 真的出自容器系統）
--
-- overlayFetches 數的是「取得 overlay 表」本身的次數。它是引擎單例
-- （LuaManager.java:11976-11982 回 ContainerOverlays.instance），所以整份掃描工作只該取
-- 一次；放進 per-square 的修復函式就會變成每 tick SQUARES_PER_TICK 次 Kahlua→Java 往返。
-- 沒有這個計數器的話，把取得處搬回每格呼叫不會讓任何斷言轉紅（實測過），那條效能契約
-- 就等於沒被釘住
overlayFetches = 0
function getContainerOverlays()
    overlayFetches = overlayFetches + 1
    return {
        hasOverlays = function(_, obj) return obj._inOverlayMap == true end,
        getUnderlyingSpriteNames = function(_, overlayName)
            local owner = overlayOwners[overlayName]
            return owner and javaList(owner) or nil
        end,
    }
end

-- 地板物件被實際讀取的次數。掃描／recount／find 都得先 getItem 才知道那是什麼，所以這個
-- 計數器就是「走訪成本」的直接量測，用來斷言單 tick 的物件走訪額度（情境十七）
local itemReads = 0

local function putOnFloor(x, y, z, item)
    local square = getOrMakeSquare(x, y, z)
    local worldObj = {
        getItem = function(self)
            itemReads = itemReads + 1
            return self._item
        end,
        isIgnoreRemoveSandbox = function() return false end,
        getSquare = function() return square end,
        _item = item,
    }
    square._objs[#square._objs + 1] = worldObj
    return item
end

-- 放進去的是家具本體（IsoObject），容器掛在它身上——`square:getObjects()` 拿到的是它，
-- 容器修復與可及性索引都從這個物件出發，與真實引擎一致
local function putFurniture(x, y, z, container)
    local square = getOrMakeSquare(x, y, z)
    square._containers[#square._containers + 1] = container:getParent()
end

local playerInv = makeContainer("player")
-- 座標用變數而非常數：情境十二要驗「area 記錄是 per-player」——玩家搬家後，舊來源區塊
-- 不再屬於他的掃描盒，就不該再被併進他的來源集。z 也要可變：站在 z≠0 時掃描會同時排入
-- z=0 與當前層（見 newPeriodicBuild），那條分支需要專門的情境。其餘情境都不動這些值
local playerX, playerY, playerZ = 100, 100, 0
local player = {
    getX = function() return playerX end,
    getY = function() return playerY end,
    getZ = function() return playerZ end,
    getUsername = function() return "tester" end,
    getOnlineID = function() return 1 end,
    getCurrentSquare = function() return playerHasSquare and getOrMakeSquare(100, 100, 0) or nil end,
    getInventory = function() return playerInv end,
    isEquipped = function() return false end,
    isAttachedItem = function() return false end,
}
-- 線上玩家清單可換：情境十二會臨時加入第二位玩家，讓「別人的掃描盒」真的存在
local onlineRoster = nil
function getOnlinePlayers() return javaList(onlineRoster or { player }) end
function getPlayer() return player end

-- ===== 載入受測程式碼 =====
local loaded = {}
function require(name)
    if loaded[name] then return true end
    loaded[name] = true
    -- 帶斜線的是原版路徑（如 ISUI/ISCollapsableWindow），本 harness 不載入原版，直接放行
    if name:find("/", 1, true) then return true end
    for _, dir in ipairs({ "shared", "server", "client" }) do
        local chunk = loadfile(MEDIA .. "/" .. dir .. "/" .. name .. ".lua")
        if chunk then chunk() return true end
    end
    error("require 找不到: " .. name)
end

-- ===== 動物 mock（必須在 require AnimalScanner 之前就位）=====
-- 全域而非 local：main chunk 已逼近 Lua/Kahlua 的 200 locals 上限（見 STAMP_HOUR 同註）
ANIMAL_ROSTER = nil
-- Core 的 buildAnimalNameIndex 讀 `.animals` 的 `group` 欄位；AnimalScanner 的
-- getAnimalGroup 走 getDef():getGroup()。兩種形式都要有，否則只練到其中一條
ANIMAL_GROUPS = { rattus = "rat", hen = "chicken", doe = "deer", sow = "pig" }
AnimalDefinitions = { animals = {} }
for atype, group in pairs(ANIMAL_GROUPS) do
    AnimalDefinitions.animals[atype] = { group = group }
end
-- 一胎最大隻數：抑制路徑按它預留額度（AnimalData.java:191-202 的分娩直接建立
-- Rand.Next(minBaby, maxBaby+1) 隻）。取真實 vanilla 值的量級：rat 2-10、pig 5-10、
-- 雞是蛋生（一顆蛋一隻）
ANIMAL_MAX_BABY = { rattus = 10, hen = 1, doe = 1, sow = 10 }
function AnimalDefinitions.getDef(atype)
    local group = ANIMAL_GROUPS[atype]
    if not group then
        return nil
    end
    return {
        getGroup = function() return group end,
        getMaxBaby = function() return ANIMAL_MAX_BABY[atype] or 1 end,
    }
end

-- 地面蛋改完受精狀態後要發的 ItemStats（LuaManager.java:4340-4348）。計數而非只是 stub：
-- 「有沒有同步」是可斷言的行為，漏發會讓附近 client 繼續顯示舊的受精狀態
ITEM_STATS_SENT = {}
function sendItemStats(item)
    ITEM_STATS_SENT[#ITEM_STATS_SENT + 1] = item
end

-- opts：hatch（animalType，nil＝不是蛋）/ fertilized / fertilizedTime
function makeTestEgg(opts)
    return {
        _opts = opts,
        getAnimalHatch = function() return opts.hatch end,
        isFertilized = function() return opts.fertilized == true end,
        setFertilized = function(_, value) opts.fertilized = value end,
        getFertilizedTime = function() return opts.fertilizedTime or 0 end,
        setFertilizedTime = function(_, value) opts.fertilizedTime = value end,
    }
end

-- opts：nests（每個巢箱一份蛋陣列）/ inside（hutch 內的動物）
-- 巢箱以 0-based index 存取，且索引跑到 getMaxNestBox()**含**上界——vanilla 自己
-- 初始化 maxNestBox + 1 個（IsoHutch.java:117-119）
function makeTestHutch(opts)
    local nests = opts.nests or {}
    return {
        _opts = opts,
        getMaxNestBox = function() return #nests - 1 end,
        getNestBox = function(_, index)
            local eggs = nests[index + 1]
            if not eggs then
                return nil
            end
            return {
                getEggsNb = function() return #eggs end,
                getEgg = function(_, i) return eggs[i + 1] end,
            }
        end,
        getAnimalInside = function() return javaList(opts.inside or {}) end,
    }
end

-- opts：id / x / y / z / animals / hutches / ground / component
-- component 省略時就是自己一個元件。
-- **per-zone getter 忠於引擎**：getHutchs/getFoodOnGround 回引擎內部清單的直接參照
-- （DesignationZoneAnimal.java:431/:474，無複製）——mock 回包在 javaList 裡的同一份 opts 表，
-- 生產程式碼若誤 addAll 就會污染 fixture 而被斷言抓到。getAnimalsInZone 是 42.22 的名字
-- （42.21 叫 getAnimals），回 HashSet 複本、沒有 get(i)（:395-396）——mock 只給新名字與 javaSet，
-- 退回舊名或對它 get(i) 都會炸。它過濾已移除的動物：animal:remove() → removeFromWorld →
-- dZone.removeAnimal（IsoAnimal.java:1226-1228），移除後就不在 zone.animals 裡
function makeTestZone(opts)
    local zone
    zone = {
        _opts = opts,
        getId = function() return opts.id end,
        getX = function() return opts.x or 100 end,
        getY = function() return opts.y or 100 end,
        getZ = function() return opts.z or 0 end,
        getW = function() return opts.w or 10 end,
        getH = function() return opts.h or 10 end,
        getAnimalsInZone = function()
            local alive = {}
            for _, animal in ipairs(opts.animals or {}) do
                if not animal.isGone or not animal.isGone() then
                    alive[#alive + 1] = animal
                end
            end
            return javaSet(alive)
        end,
        -- 只看兩個對角格載入了沒（DesignationZone.java:144-151）；opts.partial＝還沒完整載入
        isFullyStreamed = function() return not opts.partial end,
        getHutchs = function() return javaList(opts.hutches or {}) end,
        getFoodOnGround = function()
            local objs = {}
            for _, egg in ipairs(opts.ground or {}) do
                objs[#objs + 1] = { getItem = function() return egg end }
            end
            return javaList(objs)
        end,
        _component = function() return opts.component or { zone } end,
    }
    return zone
end

-- getAllDZones(nil, zone, nil)：回整個連通元件（DesignationZoneAnimal.java:58-110）。
-- 計數器是效能契約的量尺：農場治理每個元件每個 pass 只准付一次（設計評審 codex lane
-- 的成本模型——它的遞迴內部對每個邊界格線性掃全域圈地清單，是最貴的原語）
GETALLDZONES_CALLS = 0
DesignationZoneAnimal.getAllDZones = function(_, zone, _)
    GETALLDZONES_CALLS = GETALLDZONES_CALLS + 1
    if not zone or not zone._component then
        return javaList({})
    end
    return javaList(zone._component())
end

-- vanilla 動作類的最小 stub：installDropHooks 會 deref 它們的方法再包一層，
-- 缺任一個就會在安裝階段 nil-deref 而讓整個 hook 註冊中斷（DropStamp 自己的註解已提過
-- ISGrabItemAction 那條，這裡把 shared/ 的三個補上）
ISDropWorldItemAction = { complete = function() return true end }
ISDropVehicleItemAction = { complete = function() return true end }
ISTransferAction = { transferItem = function() return nil end }
-- 記下 offerItem 當下的 modData 快照：釘住「清章必須發生在放進工作站之前」（之後 vanilla 就立刻 sync）
ISItemSlotAddAction = { complete = function(self)
    SLOT_ADD_SEEN = {}
    for k, v in pairs(self.item:getModData()) do SLOT_ADD_SEEN[k] = v end
    return "original-result"
end }

ANIMAL_REMOVED = {}
-- opts：id / atype / x / y / wild / baby / old / hutch / dzone / named
function makeTestAnimal(opts)
    local gone = false
    local animal
    animal = {
        _opts = opts,
        isGone = function() return gone end,
        getAnimalID = function() return opts.id end,
        getOnlineID = function() return opts.id end,
        getAnimalType = function() return opts.atype end,
        -- 座標刻意每次現算：NaN 情境要能在掃描之後才讓座標壞掉
        getX = function() return opts.x end,
        getY = function() return opts.y end,
        -- z 也要可變：NaN 防護必須三軸都查（vanilla 的比較器把 x/y/z 都送進距離計算），
        -- 寫死 0 的話「只有 z 壞掉」那個變異不會被任何斷言抓到
        getZ = function() return opts.z or 0 end,
        isWild = function() return opts.wild == true end,
        isBaby = function() return opts.baby == true end,
        -- 老年判定（IsoAnimal.java:1977-1984）：引擎按存活天數與該物種壽命算，fixture 直接給結果
        isGeriatric = function() return opts.old == true end,
        -- **忠於引擎**：`IsoAnimal.remove()` → `delete()` → `removeFromSquare()`，而
        -- IsoMovingObject 只清 current/last（IsoMovingObject.java:705）、IsoObject 只把自己
        -- 從該格的清單移除（IsoObject.java:4539-4544）——**兩者都不清 this.square 欄位**，
        -- remove() 也不設 dead。所以移除後 getSquare() 仍回原格、isDead() 仍是 false。
        -- 讓 mock 說謊（移除後回 nil／true）會讓「同一隻被兩個 job 各刪一次」這類迴歸
        -- 靜默穿過：生產程式碼判定已刪除只能靠自己蓋的 candidate.removed 旗標，
        -- 測試必須逼它真的用那個旗標，而不是靠一個引擎不會給的訊號。
        -- isGone 是 harness 自己的統計用（liveAnimals），與引擎 API 無關。
        isDead = function() return opts.dead == true end,
        getSquare = function() return opts.noSquare and nil or getOrMakeSquare(100, 100, 0) end,
        getCustomName = function() return opts.named end,
        isOnHook = function() return false end,
        -- AnimalData。**不能回 nil**：抑制路徑要問 isPregnant／改 setPregnant，而
        -- classifyAnimal 也會問 getAttachedPlayer。欄位都寫回 opts，讓測試能在斷言時
        -- 直接讀 animal._opts 檢查「有沒有真的被取消」
        getData = function()
            return {
                getAttachedPlayer = function() return opts.attachedPlayer end,
                isPregnant = function() return opts.pregnant == true end,
                setPregnant = function(_, value) opts.pregnant = value end,
                getPregnancyTime = function() return opts.pregnancyTime or 0 end,
                setPregnancyTime = function(_, value) opts.pregnancyTime = value end,
                isFertilized = function() return opts.fertilized == true end,
                setFertilized = function(_, value) opts.fertilized = value end,
                getFertilizedTime = function() return opts.fertilizedTime or 0 end,
                setFertilizedTime = function(_, value) opts.fertilizedTime = value end,
            }
        end,
        isHeld = function() return false end,
        getVehicle = function() return nil end,
        getHutch = function() return opts.hutch end,
        getDZone = function() return opts.dzone end,
        remove = function()
            gone = true
            ANIMAL_REMOVED[#ANIMAL_REMOVED + 1] = opts.id
        end,
    }
    return animal
end

require "MinidoracatCleaner_Core"
require "MinidoracatCleaner_WorldScanner"
require "MinidoracatCleaner_Commands"
require "MinidoracatCleaner_DropWatch"
-- AnimalScanner：本次新增的 `*`／`all` sentinel 消費點與 remove 分幀都在它的 onTick 裡，
-- 不載入就只能靠測試自己複製判定式（review 抓到的空轉假通過）。ANIMAL_ROSTER 預設 nil，
-- 所以它掛進 tickHandlers 後對既有情境是 no-op。
require "MinidoracatCleaner_AnimalScanner"
-- AnimalBreeding：圈養抑制繁殖。預設 ANIMAL_ZONES 為空 ⇒ getAllZones():size() == 0 ⇒
-- 它的 onTick 立刻 return，對既有情境是 no-op
require "MinidoracatCleaner_AnimalBreeding"
-- DropStamp：server 端 drop 路徑的 stampDrop／stampMove 呼叫點（改名漏改只有實機才炸）
require "MinidoracatCleaner_DropStamp"

-- ===== 測試工具 =====
local failures = 0
local function check(ok, label)
    if ok then print("  PASS  " .. label)
    else failures = failures + 1; print("  FAIL  " .. label) end
end

local function runTicks(count)
    for _ = 1, count do
        for _, fn in ipairs(tickHandlers) do fn() end
    end
end

-- 觸發 EveryTenMinutes（AnimalBreeding 的抑制 arming 入口）。全域函式：main chunk 的
-- 200 locals 額度已滿
function fireTenMinutes()
    for _, fn in ipairs(TEN_MINUTE_HANDLERS) do fn() end
end

-- ===== 動物情境共用 helper =====
-- 全域函式而非 local：main chunk 已達 Lua 的 200 locals 硬上限（見 STAMP_HOUR 同註），
-- 而情境三十二、三十四都要用同一組工具。定義位置在 runTicks 之後才捕獲得到它
function countLogEvent(name)
    local total = 0
    for _, line in ipairs(logLines) do
        if line:find("[" .. name .. "]", 1, true) then
            total = total + 1
        end
    end
    return total
end

-- 只數動物警告，避免 WorldScanner 的 `[warn] kind=items` 讓生命週期斷言假紅／假綠
function countAnimalWarn()
    local total = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("kind=animals", 1, true) then
            total = total + 1
        end
    end
    return total
end

-- specs：{ { atype = "sow", count = 15, hutch = true, x = 500, y = 500 }, ... }
-- hutch 為真 ⇒ getHutch() 非 nil ⇒ classifyAnimal 回 "zone"（圈養路徑，不必建圈地）
-- x／y 省略時是 (100,100)＝主 player 腳邊。**指定遠座標是全域上限情境的必要條件**：
-- per-player 分桶要先通過 nearestPlayer(radius)，離所有玩家超過 AnimalScanRadius 的動物
-- 在那個維度裡根本不存在，只有全域桶看得到它們。
-- 刻意不動 makeTestAnimal 的 getSquare（仍固定回 100,100 那格）：classifyAnimal 只用它
-- 判「有沒有格子」，stray／zone 的實際判定走 getX/getY，而把座標接進 getSquare 會讓
-- NaN 情境（掃描後才把座標改壞）去建出 key 為 nan 的假格子
function seedAnimals(specs)
    ANIMAL_ROSTER = {}
    ANIMAL_REMOVED = {}
    local nextId = 9000
    for _, spec in ipairs(specs) do
        for _ = 1, spec.count do
            nextId = nextId + 1
            ANIMAL_ROSTER[#ANIMAL_ROSTER + 1] = makeTestAnimal({
                id = nextId,
                atype = spec.atype,
                x = spec.x or 100,
                y = spec.y or 100,
                hutch = spec.hutch and {} or nil,
            })
        end
    end
end

-- 存活隻數；帶 atype 只數該類型
function liveAnimals(atype)
    local total = 0
    for _, animal in ipairs(ANIMAL_ROSTER or {}) do
        if not animal.isGone() and (atype == nil or animal._opts.atype == atype) then
            total = total + 1
        end
    end
    return total
end

-- 清掉 warned：暫時把動物清單抽空跑一 tick，buckets 全空 ⇒ runAnimalScan 尾端的 stale
-- 回收會清掉所有警告記錄。不動 sandbox 上限，所以不會與情境自己的設定打架。
-- 少了這步，後一個子情境會沿用前一個的 warned 而在第一輪就直接確認（前提會漂）
function resetAnimalWarned()
    local saved = ANIMAL_ROSTER
    ANIMAL_ROSTER = {}
    runTicks(1)
    ANIMAL_ROSTER = saved
end

local function countFloor(fullType, stamped)
    local total = 0
    for _, square in pairs(world) do
        for _, worldObj in ipairs(square._objs) do
            local item = worldObj:getItem()
            if item:getFullType() == fullType then
                -- 走生產用的 readDrop（新舊 key 皆認），fixture 換格式時這裡不用跟著改
                local has = MinidoracatCleaner.readDrop(item) ~= nil
                if stamped == nil or has == stamped then total = total + 1 end
            end
        end
    end
    return total
end

-- 地板上該 fullType 現存的最大 item ID。用來驗「最新的先刪」政策：ID 遞增近似落地順序，
-- 所以清理過後剩下的應該都是較舊（ID 較小）的那些
local function maxFloorId(fullType)
    local best = nil
    for _, square in pairs(world) do
        for _, worldObj in ipairs(square._objs) do
            local item = worldObj:getItem()
            if item:getFullType() == fullType and (not best or item:getID() > best) then
                best = item:getID()
            end
        end
    end
    return best
end
-- 只數某一層的地板物品。情境二十二要驗「站在 z≠0 時 z=0 與當前層都會被掃」，而全域的
-- countFloor 把兩層加在一起、看不出哪層被清；分層數才能區分「兩層都清」與「只清一層」
local function countFloorAtZ(fullType, z)
    local n = 0
    for _, square in pairs(world) do
        if square:getZ() == z then
            for _, worldObj in ipairs(square._objs) do
                if worldObj:getItem():getFullType() == fullType then
                    n = n + 1
                end
            end
        end
    end
    return n
end

-- ===== 情境一：混合來源的同種地面物品 =====
-- 全部落在區塊 (12,12,0)（x/y 皆 96..103），玩家站在 (100,100) 也在該區塊內，
-- 讓「每區塊」成為唯一觸發原因：區域上限 40／400 不會被 25／20 件碰到
print("情境一：自動清理的雙桶分流")
for i = 1, 20 do putOnFloor(96 + (i % 8), 96, 0, makeItem("Base.Log", nil)) end
for i = 1, 25 do putOnFloor(96 + (i % 8), 97, 0, makeItem("Base.Log", "griefer")) end

check(countFloor("Base.Log", false) == 20, "起始：無標記 20 件")
check(countFloor("Base.Log", true) == 25, "起始：有標記 25 件")

runTicks(400)
check(countFloor("Base.Log") == 45, "第一輪只警告、不刪")

nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Log", false) == 20, "高容忍桶（無標記）完全沒被動到")
check(countFloor("Base.Log", true) == 10, "一般桶（有標記）刪到剛好等於上限 10")

local cleaned = 0
for _, line in ipairs(logLines) do
    if line:find("auto_clean", 1, true) then cleaned = cleaned + 1 end
end
check(cleaned >= 1, "auto_clean 記錄有寫出（刪除後的聚合輸出路徑沒炸）")

-- ===== 情境二：批次手動刪除與安全邊界 =====
print()
print("情境二：批次手動刪除的可及性判定")

local inBag = playerInv:add(makeItem("Base.Nails"))
local favorite = playerInv:add(makeItem("Base.Hammer"))
favorite._favorite = true

local shelf = makeContainer("furniture")
putFurniture(100, 100, 0, shelf)
local inShelf = { shelf:add(makeItem("Base.Screwdriver")), shelf:add(makeItem("Base.Saw")) }

local onFloor = putOnFloor(101, 100, 0, makeItem("Base.Plank", "tester"))

-- 範圍外（距離 5 格）：不得被刪
local farShelf = makeContainer("furniture")
putFurniture(105, 100, 0, farShelf)
local farItem = farShelf:add(makeItem("Base.Axe"))

-- 相鄰但被牆阻隔：不得被刪
local blockedShelf = makeContainer("furniture")
putFurniture(99, 100, 0, blockedShelf)
getOrMakeSquare(99, 100, 0)._blocked = true
local blockedItem = blockedShelf:add(makeItem("Base.Crowbar"))

local requested = { inBag:getID(), favorite:getID(), inShelf[1]:getID(), inShelf[2]:getID(),
                    onFloor:getID(), farItem:getID(), blockedItem:getID() }
for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "deleteItems", player, { ids = requested })
end

local function inContainer(container, item)
    for _, it in ipairs(container._items) do
        if it == item then return true end
    end
    return false
end

check(not inContainer(playerInv, inBag), "背包內的物品已刪除")
check(inContainer(playerInv, favorite), "最愛物品保留（防手滑保護生效）")
check(not inContainer(shelf, inShelf[1]) and not inContainer(shelf, inShelf[2]), "相鄰家具容器內的物品已刪除")
check(countFloor("Base.Plank") == 0, "地板物品已刪除")
check(inContainer(farShelf, farItem), "範圍外的物品未被刪除（可及性把關）")
check(inContainer(blockedShelf, blockedItem), "被阻隔格上的物品未被刪除（可及性把關）")

-- 刪空貨架必須同時解除兩道「卡住」：重生旗標與外觀貼圖。少任一項，玩家就得放一件
-- 東西進去再拿出來（＝走一次原版搬運）才會恢復正常
check(shelf:isHasBeenLooted(), "刪空的容器已標記 hasBeenLooted（物資重生不被卡住）")
check(shelf:getParent():getOverlaySprite() == nil, "刪空的貨架 overlay 貼圖已清除（外觀不再顯示滿架）")
check(farShelf:getParent():getOverlaySprite() ~= nil, "沒被刪到的貨架 overlay 貼圖保持不變")
check(not farShelf:isHasBeenLooted(), "沒被刪到的容器不會被誤標 hasBeenLooted")

local manual = 0
for _, line in ipairs(logLines) do
    if line:find("manual_delete", 1, true) then manual = manual + 1 end
end
check(manual == 1, "整批只寫一行 manual_delete 記錄（聚合寫入）")

-- ===== 情境三：提早退出 =====
-- 索引化若不帶「要找哪些 id」，右鍵刪背包裡的 1 件東西也會把周遭每個容器全部建成 entry。
-- 舊版 findAccessibleItem 是先查背包、命中就回傳，這個特性必須保住
print()
print("情境三：只刪背包內物品時不應掃描世界")

local solo = playerInv:add(makeItem("Base.Rope"))
-- 每位玩家 250ms 節流：不推進時間的話後續指令會被整包丟棄
nowMs = nowMs + 1000
gridLookups = 0
for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "deleteItems", player, { ids = { solo:getID() } })
end
check(not inContainer(playerInv, solo), "背包內的單件物品已刪除")
check(gridLookups == 0, "完全沒有查詢任何地圖格（提早退出生效）")

-- 反面：要找的 id 有一個搆不到時，不得因為提早退出而略過可及性把關
local reachable = playerInv:add(makeItem("Base.Twine"))
local stillFar = farShelf:add(makeItem("Base.Sledgehammer"))
nowMs = nowMs + 1000
gridLookups = 0
for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "deleteItems", player, { ids = { reachable:getID(), stillFar:getID() } })
end
check(not inContainer(playerInv, reachable), "搆得到的那件仍被刪除")
check(inContainer(farShelf, stillFar), "搆不到的那件仍未被刪除（提早退出沒有開後門）")
check(gridLookups > 0, "有搆不到的 id 時仍會完整掃描（不會誤判為已完成）")

-- ===== 情境四：可及性的負面案例與配置上限 =====
print()
print("情境四：拒絕路徑與記憶體配置上限")

local function indexSize(index)
    local n = 0
    for _ in pairs(index) do n = n + 1 end
    return n
end

-- 保險屋拒絕：世界端全部搆不到，但玩家自己的背包不受影響
local inBagAgain = playerInv:add(makeItem("Base.Nails"))
local shelfItem = shelf:add(makeItem("Base.Hammer"))
safehouseAllows = false
local denied = MinidoracatCleaner.buildAccessibleIndex(player, 1, { inBagAgain:getID(), shelfItem:getID() })
safehouseAllows = true
check(denied[inBagAgain:getID()] ~= nil, "保險屋拒絕時，自己背包內的物品仍可及")
check(denied[shelfItem:getID()] == nil, "保險屋拒絕時，世界容器內的物品不可及")

-- playerSquare 為 nil：世界端 fail-closed，背包仍可用
playerHasSquare = false
local noSquare = MinidoracatCleaner.buildAccessibleIndex(player, 1, { inBagAgain:getID(), shelfItem:getID() })
playerHasSquare = true
check(noSquare[inBagAgain:getID()] ~= nil, "無所在格時，自己背包內的物品仍可及")
check(noSquare[shelfItem:getID()] == nil, "無所在格時，世界端 fail-closed")

-- 配置上限：範圍內塞很多件，但只點名 1 個「不存在」的 id
for i = 1, 300 do shelf:add(makeItem("Base.Screw")) end
local bogus = MinidoracatCleaner.buildAccessibleIndex(player, 1, { 999999999 })
check(indexSize(bogus) == 0, "只點名不存在的 id 時，完全不配置任何 record（300 件在範圍內）")

local oneReal = MinidoracatCleaner.buildAccessibleIndex(player, 1, { shelfItem:getID(), 999999999 })
check(indexSize(oneReal) == 1, "點名 1 實 1 虛時只配置 1 筆 record，不隨範圍內件數放大")

-- 走訪量上限：配置量封頂之外，翻找本身也要有硬天花板。少了它，一個不存在的 id 就能
-- 讓 server 主執行緒翻完範圍內每個容器（ItemNumbersLimitPerContainer 預設 0＝無件數上限）。
-- 這裡把上限暫時調小來驗機制——測的是「會不會停」，不是 20000 這個校準值
local realLimit = MinidoracatCleaner.CONSTANTS.INDEX_VISIT_LIMIT
MinidoracatCleaner.CONSTANTS.INDEX_VISIT_LIMIT = 20

-- 貨架上已有 300+ 件，遠超過調小後的上限；最後才放的這件在走訪順序上排在上限之後
local pastCap = shelf:add(makeItem("Base.Wire"))
local capped = MinidoracatCleaner.buildAccessibleIndex(player, 1, { pastCap:getID() })
check(capped[pastCap:getID()] == nil, "走訪量觸頂即停：上限之後的物品不會被找到（不再翻完整個貨架）")

-- 觸頂是「少做事」不是「亂做事」：背包在世界之前登錄，仍必須命中
local inBagStill = playerInv:add(makeItem("Base.Needle"))
local cappedBag = MinidoracatCleaner.buildAccessibleIndex(player, 1, { inBagStill:getID() })
check(cappedBag[inBagStill:getID()] ~= nil, "觸頂上限不影響背包內物品（先登錄、提早收工）")

-- nil entry 不得成為越過上限的破口。Java 的 ArrayList 可以含 null（size 照算、get 回 null），
-- 而 visited 是無條件遞增的——若停止檢查只寫在 `if item then` 內，一串 nil 就能整段翻過去。
-- 這裡的假清單就是那個形狀：size 回報 30，前 25 筆 get 回 nil，目標排在上限之後。
-- 另附 get() 次數 oracle：只斷言「目標沒被找到」擋不住這個迴歸（少了計數，實作可能是
-- 翻完全部才碰巧沒命中）
local nilProbeGets = 0
local nilProbeTarget = makeItem("Base.Saw")
local nilProbeShelf = makeContainer("furniture")
nilProbeShelf.getItems = function()
    return {
        size = function() return 30 end,
        get = function(_, i)
            nilProbeGets = nilProbeGets + 1
            if i == 25 then return nilProbeTarget end
            return nil
        end,
    }
end
-- 擺在 (100,99,0)：格子掃描順序是 y 由小到大，這格排在玩家腳下那格（100,100,0，
-- 站著 302 件的貨架）**之前**。擺在後面的話會先在貨架上觸頂返回，probe 根本走不到，
-- 兩條斷言就變成空轉的假通過（實測會如此）
putFurniture(100, 99, 0, nilProbeShelf)
-- 拿掉 overlay：這個 fixture 只為了驗走訪上限，不該同時符合情境五「被刪空待修復」的指紋
-- （空 ＋ 未搜刮 ＋ 掛著 overlay），否則會讓那邊的 repaired 計數多一個而誤報失敗
nilProbeShelf._parent._overlay = nil

local nilProbe = MinidoracatCleaner.buildAccessibleIndex(player, 1, { nilProbeTarget:getID() })
-- 活性斷言先行：沒有它，「probe 根本沒被掃到」與「上限正確擋住」在結果上無法區分
check(nilProbeGets > 0, "nil probe 確實被走訪到（活性檢查，避免下面兩條變成空轉的假通過）")
check(nilProbe[nilProbeTarget:getID()] == nil, "一串 nil entry 不能越過走訪上限（上限之後的目標仍找不到）")
check(nilProbeGets <= 20 + 2, "nil entry 確實計入走訪量（取件次數收在上限附近，非翻完 30 筆）")

MinidoracatCleaner.CONSTANTS.INDEX_VISIT_LIMIT = realLimit

-- 還原上限後，同一件搆得到的物品必須重新找得到（證明截斷是上限造成、非其他把關）
local afterRestore = MinidoracatCleaner.buildAccessibleIndex(player, 1, { pastCap:getID() })
check(afterRestore[pastCap:getID()] ~= nil, "還原上限後同一件物品重新可及（截斷確實來自走訪上限）")

-- ===== 情境五：週期掃描順手修復被刪空的容器 =====
-- 指紋＝空 ＋ hasBeenLooted 為 false ＋ 卻還掛著 overlay。三種**不該**被碰的狀態各放一個
-- 當對照組，確認修復不會外溢到原版本來就正常的容器
print()
print("情境五：週期掃描修復被刪空的容器")

-- 放**兩個**壞掉的：只有一個時，「只寫一行 log」無法區分「逐容器輸出」與「整趟聚合」
local damaged = makeContainer("furniture")            -- 預設就是壞掉的指紋
putFurniture(102, 102, 0, damaged)
local damaged2 = makeContainer("furniture")
putFurniture(102, 103, 0, damaged2)

local natural = makeContainer("furniture")            -- 天生骰空：從來沒被賦予 overlay
natural:getParent()._overlay = nil
putFurniture(103, 102, 0, natural)

local lootedClean = makeContainer("furniture")        -- 玩家正常搬空：旗標已設、貼圖已清
lootedClean:getParent()._overlay = nil
lootedClean:setHasBeenLooted(true)
putFurniture(104, 102, 0, lootedClean)

local stocked = makeContainer("furniture")            -- 架上真的有貨：不得動它
stocked:add(makeItem("Base.Apple"))
putFurniture(105, 102, 0, stocked)

-- B42 實體工作站：也有空容器、也掛著 overlay，但那是製作進度貼圖（走 SpriteOverlayConfig，
-- 底圖不在容器 overlay 表裡）。誤判的話會同時「憑空開始重生物資」與「抹掉進度貼圖」
local craftStation = makeContainer("furniture")
craftStation:getParent()._overlay = "leather_drying_50"
craftStation:getParent()._inOverlayMap = false
putFurniture(106, 102, 0, craftStation)

-- 第三方 MOD 在**真正的貨架底圖**上掛了自己的 overlay：底圖檢查會過，但反查表裡沒有
-- 這張 overlay → 來路不明，必須放過（否則等於砸掉別家 MOD 的畫面）
local moddedShelf = makeContainer("furniture")
moddedShelf:getParent()._overlay = "thirdparty_decor_01"
putFurniture(107, 102, 0, moddedShelf)

nowMs = nowMs + 61000
runTicks(600)

check(damaged:isHasBeenLooted() and damaged2:isHasBeenLooted(), "兩個壞掉的容器都補上 hasBeenLooted（重生解鎖）")
check(damaged:getParent():getOverlaySprite() == nil, "壞掉的貨架 overlay 已清除")
check(damaged:getParent()._hotSaves > 0, "修復後有 flagForHotSave（重啟不會打回原形）")
check(not natural:isHasBeenLooted(), "天生骰空的容器未被誤標（沒有無中生有的重生）")
check(not stocked:isHasBeenLooted(), "架上有貨的容器未被誤標")
check(stocked:getParent():getOverlaySprite() ~= nil, "架上有貨的容器 overlay 保持不變")
check(lootedClean:getParent()._hotSaves == 0, "已經正常的容器完全沒被寫入（修復不外溢）")
check(not craftStation:isHasBeenLooted(), "實體工作站未被誤標（不會憑空開始重生物資）")
check(craftStation:getParent():getOverlaySprite() ~= nil, "實體工作站的製作進度貼圖沒被抹掉")
check(not moddedShelf:isHasBeenLooted(), "第三方 overlay 的貨架未被誤標（來路不明就放過）")
check(moddedShelf:getParent():getOverlaySprite() ~= nil, "第三方 MOD 掛的 overlay 沒被抹掉")

local repairLogs = {}
for _, line in ipairs(logLines) do
    if line:find("container_repair", 1, true) then repairLogs[#repairLogs + 1] = line end
end
check(#repairLogs == 1, "整趟掃描只寫一行 container_repair 記錄（聚合寫入）")
check(repairLogs[1] and repairLogs[1]:find("repaired=2", 1, true) ~= nil,
    "那一行涵蓋兩個容器（repaired=2，證明是聚合而非逐容器輸出）")

-- 第二輪：世界已修完，指紋消失，不該再寫任何 container_repair。
-- 同時量 overlay 表的提取次數：它是引擎單例，每份掃描工作只該取一次。
nowMs = nowMs + 61000
local fetchBefore = overlayFetches
gridLookups = 0
runTicks(600)
local fetchDelta = overlayFetches - fetchBefore
local repairLogsAfter = 0
for _, line in ipairs(logLines) do
    if line:find("container_repair", 1, true) then repairLogsAfter = repairLogsAfter + 1 end
end
check(repairLogsAfter == 1, "第二輪掃描零新增（修完即收斂，不會重複處理）")

-- 活性先行：沒有這條，「提取次數很少」也可能只是因為這一輪根本沒有工作跑
check(gridLookups > 0,
    "這一輪真的有掃描（查格 " .. gridLookups .. " 次；沒有這條，下面的少量提取可能只是空轉）")
-- 上限寫死成 4：一輪裡最多一個 periodic 加少數 dirty job，每個 job 取一次。
-- 刻意不寫成「等於 job 數」或去讀常數——自我參照的斷言釘不住任何東西。
-- 若把 getContainerOverlays() 搬回 repairBrokenContainers 內（每格一次），這個數字會
-- 直接變成上面那個查格數的同一量級（上千），斷言立刻轉紅
check(fetchDelta >= 1 and fetchDelta <= 4,
    "overlay 表每份工作只取一次（實際 " .. fetchDelta .. " 次，上限 4）")
check(fetchDelta * 50 < gridLookups,
    "提取次數與走訪格數不同量級（" .. fetchDelta .. " vs 查格 " .. gridLookups
        .. "；釘住『不是 per-square 取得』）")

-- ===== 情境六：Kahlua 沒有的標準 Lua 全域（靜態掃描）=====
-- 這個 harness 跑在標準 Lua 上，next/xpcall 全都存在，所以「執行測試」在架構上
-- 永遠抓不到誤用——0.2.2 的 next(index) 就是這樣溜到正式服，讓動物清理每輪拋
-- 「Object tried to call nil」而整輪中斷（正式服 server-console 累積 91 次）。
-- Kahlua 的 BaseLib 只註冊 collectgarbage/error/getfenv/getmetatable/pcall/print/
-- rawequal/rawget/rawset/select/setfenv/setmetatable/tonumber/tostring/type/unpack；
-- pairs/ipairs 另由 TableLib 註冊，可用。以下兩個在整個 kahlua 樹都找不到；assert 雖然也不在
-- BaseLib，但遊戲根目錄 stdlib.lua 以 Lua 定義了它（J2SEPlatform 每個 Lua 環境都會載入），可用。
print()
print("情境六：Kahlua 缺少的標準 Lua 全域（原始碼掃描）")

local SOURCES = {
    "shared/MinidoracatCleaner_Core.lua",
    "shared/MinidoracatCleaner_DropStamp.lua",
    "server/MinidoracatCleaner_WorldScanner.lua",
    "server/MinidoracatCleaner_AnimalScanner.lua",
    "server/MinidoracatCleaner_Commands.lua",
    "server/MinidoracatCleaner_Rewards.lua",
    "client/MinidoracatCleaner_Client.lua",
    "client/MinidoracatCleaner_ContextMenu.lua",
    "client/MinidoracatCleaner_RewardUI.lua",
    "client/MinidoracatCleaner_Tooltip.lua",
    "client/MinidoracatCleaner_Picker.lua",
    "client/MinidoracatCleaner_Skin.lua",
}
local FORBIDDEN = { "next", "xpcall" }

local hits = {}
for _, rel in ipairs(SOURCES) do
    local fh = io.open(MEDIA .. "/" .. rel)
    if fh then
        local lineNo = 0
        for line in fh:lines() do
            lineNo = lineNo + 1
            local code = line:match("^(.-)%-%-") or line   -- 去掉行註解
            for _, name in ipairs(FORBIDDEN) do
                local pos = 1
                while true do
                    local s, e = code:find(name .. "%s*%(", pos)
                    if not s then break end
                    -- 前一字元若是識別字元／冒號／點，代表是方法或欄位（如 iter:next()），不算
                    local prev = s > 1 and code:sub(s - 1, s - 1) or " "
                    if not prev:match("[%w_:%.]") then
                        hits[#hits + 1] = rel .. ":" .. lineNo .. " 用了 " .. name .. "()"
                    end
                    pos = e + 1
                end
            end
        end
        fh:close()
    else
        hits[#hits + 1] = "讀不到 " .. rel
    end
end

for _, h in ipairs(hits) do print("        " .. h) end
check(#hits == 0, "沒有使用 Kahlua 不存在的全域（next／xpcall）")

-- 同一類「harness 跑標準 Lua 所以永遠測不到」的 Kahlua 差異：**佇列不得就地設 nil**。
-- Kahlua 的 rawset(k, nil) 會從底層 LinkedHashMap 刪掉該 key（KahluaTableImpl.java:59-62），
-- 而 `#` 走 KahluaUtil.len 的二分搜尋、上界只有 2*size（:147-148 → KahluaUtil.java:436-457）
-- ——t[1] 一旦不存在就回 0。標準 Lua 的 luaH_getn 看 t[#array] 非 nil 即回長度，所以
-- 「跑得過測試」完全不代表在遊戲裡正確。實際踩過：移除佇列消化完第一個 job 後把該槽設 nil，
-- 於是 `#removalQueue` 變 0、第二個以後的 job 被整表丟棄且從未落盤。
-- 正解是只推進 head、排空時整表重置（WorldScanner 的 deleteQueue 同款）。
local queueHits = {}
for _, rel in ipairs(SOURCES) do
    local fh = io.open(MEDIA .. "/" .. rel)
    if fh then
        local lineNo = 0
        for line in fh:lines() do
            lineNo = lineNo + 1
            local code = line:match("^(.-)%-%-") or line
            -- `<某某>Queue[ ... ] = nil`
            if code:find("[%w_]+[Qq]ueue%s*%[[^%]]*%]%s*=%s*nil") then
                queueHits[#queueHits + 1] = rel .. ":" .. lineNo
            end
        end
        fh:close()
    end
end
for _, h in ipairs(queueHits) do print("        " .. h) end
check(#queueHits == 0,
    "沒有對佇列就地設 nil（Kahlua 的 # 會因此回 0，把後續項目靜默丟棄）")

-- ===== 情境七：生成選單的預設值 =====
-- 上面的 SandboxVars 存根**故意**不含 DebugMenuEnabled，走的正是「新存檔／管理員沒設過」
-- 那條 DEFAULTS fallback 路徑。這條要是回歸（DEFAULTS 誤寫 true），批量生成動物又會無條件
-- 掛在單人玩家的右鍵選單上——正是 Workshop 上被回報的那個問題。
print()
print("情境七：批量生成動物預設不出現")

local sandbox = SandboxVars.MinidoracatCleanerFor42
check(sandbox.DebugMenuEnabled == nil, "前提：存根未設此選項（走 DEFAULTS）")
check(MinidoracatCleaner.getOption("DebugMenuEnabled") == false, "沒設定時預設關閉")

-- 只驗 getOption 不夠：把 Picker 那行條件式寫反，上面兩條照樣會過。以下把真正的
-- OnFillWorldObjectContextMenu handler 拉進來跑完整顯示矩陣。UI 存根只要撐得住
-- 載入期的 derive 與選單期的 addOption／addSubMenu，不需要真的畫任何東西。
local debugMode, clientMode, adminMode, accessLevel = false, false, false, "player"
function isDebugEnabled() return debugMode end
function isAdmin() return adminMode end
function getAccessLevel() return accessLevel end
function getSpecificPlayer() return player end

local function fakeMenu()
    local menu = { labels = {} }
    function menu:addOption(label)
        self.labels[#self.labels + 1] = label
        return { label = label }
    end
    function menu:addSubMenu() end
    return menu
end

ISCollapsableWindow = { derive = function() return {} end }
-- Picker 的 VirtualList cell 在載入期 derive（實機由 ISCollapsableWindow 的 require 鏈
-- 保證 ISPanel 存在，ISCollapsableWindow.lua:1）；harness 給同款極簡 stub
ISPanel = { derive = function() return {} end }
-- Picker 檔頭在載入期取 UIFont.Medium 當字級常數（實機 client 環境恆有此全域）
UIFont = UIFont or { Small = "Small", Medium = "Medium" }
ISContextMenu = { getNew = function() return fakeMenu() end }
-- 原版管理員沙盒面板：Picker 載入期包住它的套用鈕（情境四十一 ⑫）
PANEL_APPLIED = {}
ISServerSandboxOptionsUI = { onButtonApply = function(self, button)
    PANEL_APPLIED[#PANEL_APPLIED + 1] = { self, button }
end }

local realIsClient, realIsServer = isClient, isServer
require "MinidoracatCleaner_Picker"
check(#worldMenuHandlers == 1, "Picker 已註冊世界右鍵選單 handler")

local fakeSquare = { getX = function() return 0 end, getY = function() return 0 end,
                     getZ = function() return 0 end }
local worldObjects = { { getSquare = function() return fakeSquare end } }

-- 回傳這個情境下右鍵選單實際掛出來的項目標籤（getText 存根原樣回傳 key）
local function menuLabels(opts)
    debugMode = opts.debug or false
    clientMode = opts.mp or false
    adminMode = opts.admin or false
    accessLevel = opts.role or (opts.admin and "admin" or "player")
    local savedRole, savedCap = player.getRole, Capability
    Capability = { SandboxOptions = "SandboxOptions" }
    player.getRole = function()
        return { hasCapability = function(_, cap) return opts.sandbox == true and cap == Capability.SandboxOptions end }
    end
    sandbox.DebugMenuEnabled = opts.option
    isClient = function() return clientMode end
    isServer = function() return clientMode end   -- SP 兩者皆 false，MP 客戶端只看 isClient
    local menu = fakeMenu()
    worldMenuHandlers[1](1, menu, worldObjects, false)
    player.getRole, Capability = savedRole, savedCap
    isClient, isServer = realIsClient, realIsServer
    local has = {}
    for _, label in ipairs(menu.labels) do has[label] = true end
    return has, #menu.labels
end

local PICKER = "IGUI_MinidoracatCleaner_PickerOpen"
local SPAWN = "IGUI_MinidoracatCleaner_BatchSpawn"

local has, n = menuLabels({})
check(has[PICKER] and not has[SPAWN] and n == 1, "單人＋選項關：只有清單產生器，沒有生成選單")

has = menuLabels({ option = true })
check(has[PICKER] and has[SPAWN], "單人＋選項開：生成選單出現")

has = menuLabels({ debug = true })
check(has[PICKER] and has[SPAWN], "單人＋-debug：選項關著也照樣出現")

has, n = menuLabels({ mp = true, option = true })
check(n == 0, "MP 一般玩家：即使選項開著也整個選單都拿不到")

has = menuLabels({ mp = true, admin = true })
check(has[PICKER] and not has[SPAWN], "MP 管理員＋選項關：清單產生器有、生成選單沒有")

has = menuLabels({ mp = true, admin = true, option = true })
check(has[PICKER] and has[SPAWN], "MP 管理員＋選項開：兩者都在")

has = menuLabels({ mp = true, role = "admin", sandbox = true, option = true })
check(has[PICKER] and not has[SPAWN], "MP isAdmin 為假但有沙盒權限：只補清單入口")
has = menuLabels({ mp = true, role = "moderator" })
check(has[PICKER] and not has[SPAWN], "MP moderator 保留檢視與複製清單的入口")

sandbox.DebugMenuEnabled = nil

-- ===== 情境八：警告記錄不因區塊卸載而被誤判「已解決」 =====
-- 舊版 pruneChunkWarnings 把「本輪一格都沒數到」與「數過了、已回到上限內」當成同一件事，
-- 於是玩家一走遠、區塊一卸載，警告記錄就被當成已解決刪掉，下一輪重新從零計時，永遠等不到
-- ensureWarning 的「第二次仍超標」。正式服 log 的症狀是同一個 hotspot 反覆寫出「首次警告」
-- 卻從不清理。這條回歸守住 chunk.observed 判定：沒完整觀測到的區塊一律走閒置年齡回收，不當已解決。
print()
print("情境八：區塊卸載時警告記錄必須存活")

-- 專屬區塊 (14,14)（x/y 皆 112..119，仍落在 ScanRadius 16 涵蓋的 cx/cy 10..14 內）＋一個
-- 其他情境沒用過的 fullType。**世界內容**與前七個情境分離，但 warned／logLines／nowMs 是
-- 全域共用，且這裡每一輪 periodic 都會連帶重掃 cx/cy 10..14 內其他情境的 fixture——目前無
-- 實際污染（Base.Log 剩 10 件恰為上限、不再觸發），但增修斷言時要重新確認這件事
local SHEET_CX, SHEET_CY = 14, 14
for i = 1, 25 do putOnFloor(112 + (i % 8), 112, 0, makeItem("Base.Sheet", "dumper")) end
check(countFloor("Base.Sheet") == 25, "起始：25 件（每區塊上限 10）")

local function sheetWarns()
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("Base.Sheet", 1, true) then n = n + 1 end
    end
    return n
end

nowMs = nowMs + 61000
runTicks(400)
check(countFloor("Base.Sheet") == 25, "第一輪只警告、不刪")
check(sheetWarns() == 1, "第一輪寫出一則警告")

-- 卸載整個區塊：物品一件沒少，只是查不到（見 unloadedChunks 宣告處的說明）
local SHEET_CHUNK = SHEET_CX .. "," .. SHEET_CY .. ",0"
unloadedChunks[SHEET_CHUNK] = true

probeChunk = { cx = SHEET_CX, cy = SHEET_CY, z = 0 }
probeLookups = 0
probeChunkChecks = 0
nowMs = nowMs + 61000
runTicks(400)
check(probeChunkChecks > 0, "活性：卸載輪確實查過該區塊的載入狀態（否則以下兩條是空轉）")
check(probeLookups == 0, "未載入的區塊整塊跳過，沒有逐格做必定回 nil 的查詢")
check(sheetWarns() == 1, "卸載輪沒有重新警告（記錄沒被誤判已解決而刪除）")
check(countFloor("Base.Sheet") == 25, "卸載輪查不到東西，也就沒刪")

-- 重新載入：記錄若存活，這一輪 ensureWarning 就會回 true 而直接執行清理
unloadedChunks[SHEET_CHUNK] = nil
probeChunk = nil
nowMs = nowMs + 61000
runTicks(400)
check(sheetWarns() == 1, "重載輪仍未重新警告（沿用卸載前那一筆記錄）")
check(countFloor("Base.Sheet") == 10, "沿用舊記錄直接清到上限 10（跨卸載的確認鏈沒斷）")

-- 第四輪：世界已回到上限內（10 件）且區塊可觀測 → reasons 不含該 hotspot →
-- pruneChunkWarnings 必須**即時**刪掉警告記錄（reasons 分支）。
-- 這一輪是釘住 consumeScanQueue 裡那個 chunk.observed 標記的唯一手段：少了它判斷式恆假，
-- 記錄改走閒置分支而在 20 分鐘內存活，於是下面補貨後不會重新警告、直接被清掉。
-- 不能省掉這一輪直接補貨：清理發生在 finishJob 之後的 delete queue，執行清理那一輪的
-- reasons 仍然是超標，記錄要等到這個「已達標」的完整輪次才會被回收
nowMs = nowMs + 61000
runTicks(400)
check(countFloor("Base.Sheet") == 10, "已達標輪不再多刪")

for i = 1, 15 do putOnFloor(112 + (i % 8), 113, 0, makeItem("Base.Sheet", "dumper")) end
nowMs = nowMs + 61000
runTicks(400)
check(sheetWarns() == 2, "舊記錄已即時回收，再次超標時重新警告（釘住 chunk.observed 標記）")
check(countFloor("Base.Sheet") == 25, "重新警告的那一輪只警告、不刪")

-- 閒置回收（洩漏端）：未觀測的記錄不會永遠留著——年齡超過 staleMs
-- ＝ScanIntervalSeconds × WARN_STALE_INTERVALS（60s×20＝20 分鐘）就該被丟掉。
-- 這條守住 pruneChunkWarnings 的 elseif 分支；少了它 warned 會隨探索熱點無界滯留。
-- 附帶記錄本次修正的已知限制：正式服一輪實測 8-46 分鐘，超過 20 分鐘的輪次下
-- 未觀測記錄仍會在同一次 finishJob 被回收（見 pruneChunkWarnings 的「已知限制」段）
unloadedChunks[SHEET_CHUNK] = true
nowMs = nowMs + 1300000
runTicks(400)
unloadedChunks[SHEET_CHUNK] = nil
nowMs = nowMs + 61000
runTicks(400)
check(sheetWarns() == 3, "未觀測超過 staleMs 的記錄已被回收（重載後重新警告，不是直接清理）")
check(countFloor("Base.Sheet") == 25, "回收後回到首次警告狀態，本輪不刪")

print()
print("情境九：area-scope 記錄同樣不得因區塊卸載而被誤判「已解決」")

-- 刻意**不**預建其他區塊的空 square：mock 的 getGridSquare 只回 world 裡建過的 square，
-- 所以 ScanRadius 16 涵蓋的 25 個區塊裡，除了本情境的五個之外全是 unseen——這正是正式環境
-- 的常態（掃描盒比引擎載入視窗大一圈，玩家站 z≠0 時整層都回 null，見 finishJob 的 area
-- 回收註解）。回收判定只看「這筆記錄的計數來源」是否有區塊未被觀測，所以在這種永遠不完整
-- 的區域裡照樣能正確分辨；若判定寫成「區域內任一區塊未 seen」，下面「已達標輪即時回收」
-- 那條就會因為恆真而失敗——這個配置就是那個設計錯誤的回歸網

-- 每個區塊 9 件（未達 chunk 上限 10，chunk-scope 全程不參與）、五個區塊共 45 件（超過
-- area 上限 40）。這是唯一能單獨測到 area 路徑的配置。五個區塊都在 cx=10（x 80..87），
-- 落在 ScanRadius 16 算出的 cx/cy 10..14 內，且與情境一（12,12）／情境八（14,14）不重疊
local SOCK_ROWS = { 80, 88, 96, 104, 112 }
for _, y in ipairs(SOCK_ROWS) do
    for i = 1, 9 do putOnFloor(80 + (i % 8), y, 0, makeItem("Base.Sock", "dumper")) end
end
check(countFloor("Base.Sock") == 45, "起始：45 件（每區塊 9 件未達 10，區域總量超過 40）")

-- 分 scope 過濾：情境九要證明的是 area 路徑，而補貨若讓某個區塊超過 chunk 上限就會另外
-- 寫出 scope=chunk 的警告，混進計數會讓預期值失準。同時保留 chunk 版計數當反向對照，
-- 斷言 chunk-scope 全程沒被觸發
local function sockWarnsBy(scope)
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("scope=" .. scope, 1, true)
            and line:find("Base.Sock", 1, true) then
            n = n + 1
        end
    end
    return n
end

-- 某個區塊現有幾件 Base.Sock（補貨時要按實際剩餘補到剛好 10，不能一次全倒進同一塊）
local function sockInRow(y)
    local n = 0
    local cy = math.floor(y / 8)
    for px = 80, 87 do
        for py = cy * 8, cy * 8 + 7 do
            local sq = world[squareKey(px, py, 0)]
            if sq then
                for _, wo in ipairs(sq._objs) do
                    if wo:getItem():getFullType() == "Base.Sock" then n = n + 1 end
                end
            end
        end
    end
    return n
end

nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Sock") == 45, "第一輪只警告、不刪")
check(sockWarnsBy("area") == 1, "第一輪寫出一則 area 警告")

-- 只卸載五個區塊中的一個：可觀測總數掉到 36 < 40，本輪 areaReasons 就不含這個 key。
-- 舊版據此直接刪記錄（連閒置年齡都沒有）；正確行為是「計數來源少了一塊就不能斷言已解決」
local SOCK_CHUNK = "10,10,0"
unloadedChunks[SOCK_CHUNK] = true
probeChunk = { cx = 10, cy = 10, z = 0 }
probeLookups = 0
probeChunkChecks = 0
nowMs = nowMs + 61000
runTicks(600)
check(probeChunkChecks > 0, "活性：卸載輪確實查過該區塊的載入狀態（否則以下兩條是空轉）")
check(probeLookups == 0, "未載入的區塊整塊跳過，沒有逐格做必定回 nil 的查詢")
check(sockWarnsBy("area") == 1, "來源區塊未觀測時沒有重新警告（記錄沒被誤判已解決）")
check(countFloor("Base.Sock") == 45, "卸載輪不刪")

unloadedChunks[SOCK_CHUNK] = nil
probeChunk = nil
nowMs = nowMs + 61000
runTicks(600)
check(sockWarnsBy("area") == 1, "重載輪仍未重新警告（沿用卸載前那一筆記錄）")
check(countFloor("Base.Sock") == 40, "沿用舊記錄直接清到區域上限 40（area 確認鏈沒斷）")

-- 正向對照：來源區塊全部觀測到且已達標（剛好 40，不超過上限）→ 記錄必須被**即時**刪除。
-- 這一輪釘住 underCounted == false 分支；少了它，把判定寫成「永遠不刪」也會全綠。
-- 注意此刻區域仍有 20 個區塊是 unseen（沒預建空 square），能通過正是因為判定只看來源區塊
nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Sock") == 40, "已達標輪不再多刪")

-- 每個區塊按實際剩餘補到剛好 10 件（清理是整堆整堆挑的，五塊剩餘不一定平均）。
-- 10 不大於 chunk 上限 10 ⇒ 不觸發 chunk-scope；總量回到 50 ⇒ 只有 area 超標
for _, y in ipairs(SOCK_ROWS) do
    for _ = sockInRow(y) + 1, 10 do
        putOnFloor(80 + (y % 8), y, 0, makeItem("Base.Sock", "dumper"))
    end
end
check(countFloor("Base.Sock") == 50, "補貨後每區塊剛好 10 件、總量 50")
nowMs = nowMs + 61000
runTicks(600)
check(sockWarnsBy("area") == 2, "舊記錄已即時回收，再次超標時重新警告（釘住 underCounted false 分支）")
check(countFloor("Base.Sock") == 50, "重新警告的那一輪只警告、不刪")

-- 洩漏端：來源區塊持續未觀測的記錄也不能永遠留著——年齡超過 staleMs（60s×20＝20 分鐘）
-- 就該回收。少了這條，把 area 回收的 staleMs 分支整段刪掉仍會全綠（chunk-scope 在情境八
-- 有對應覆蓋，這裡補上對稱的那一半）
unloadedChunks[SOCK_CHUNK] = true
nowMs = nowMs + 1300000
runTicks(600)
unloadedChunks[SOCK_CHUNK] = nil
nowMs = nowMs + 61000
runTicks(600)
check(sockWarnsBy("area") == 3, "來源區塊未觀測超過 staleMs 的記錄已被回收（重載後重新警告）")
check(countFloor("Base.Sock") == 50, "回收後回到首次警告狀態，本輪不刪")
check(sockWarnsBy("chunk") == 0, "全程未觸發 chunk-scope（證明這個情境只走 area 路徑）")

print()
print("情境十：area 來源清單合併——卸載來源不得在重算時被忘掉")

-- 六個區塊各 9 件（真實 54 > 區域上限 40，但每塊 9 < 區塊上限 10 ⇒ 只走 area）。
-- 五個在 cx=11（x 88..95），第六個在 cx=13（x 104..111），都落在 ScanRadius 16 的 cx/cy 10..14
-- 內，且避開情境一（12,12）、情境五（13,12）、情境八（14,14）、情境九（cx=10）的 fixture
local PAIL_ROWS = { 80, 88, 96, 104, 112 }
for _, y in ipairs(PAIL_ROWS) do
    for i = 1, 9 do putOnFloor(88 + (i % 8), y, 0, makeItem("Base.Bucket", "dumper")) end
end
for i = 1, 9 do putOnFloor(104 + (i % 8), 80, 0, makeItem("Base.Bucket", "dumper")) end
check(countFloor("Base.Bucket") == 54, "起始：六個區塊各 9 件、總量 54")

local function pailAreaWarns()
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("scope=area", 1, true)
            and line:find("Base.Bucket", 1, true) then
            n = n + 1
        end
    end
    return n
end

nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Bucket") == 54, "第一輪只警告、不刪")
check(pailAreaWarns() == 1, "第一輪寫出一則 area 警告")

-- 卸載第六塊。可觀測總數 45 仍 > 40，而讀不到的來源一律當 0 ⇒ live 是下界、下界已證明超標，
-- 所以這一輪照樣清理，把**可觀測**部分降到剛好 40（真實總數還有 49，含卸載那塊的 9 件）。
-- 刪到可觀測＝上限就停，總數＝上限＋讀不到的部分 ⇒ 永遠不會刪到低於上限。
-- 這一輪同時讓來源清單被重算一次：合併版會保留那個卸載來源，覆寫版會把它忘掉
local PAIL_CHUNK = "13,10,0"
unloadedChunks[PAIL_CHUNK] = true
nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Bucket") == 49, "可觀測部分被清到上限 40，總量 54→49（不會刪到低於上限）")
check(pailAreaWarns() == 1, "這一輪沿用舊記錄執行清理，不重新警告")

-- 關鍵一輪：可觀測總數已是 40（不超標）⇒ 不進 areaReasons。來源清單若還記得那個卸載來源，
-- 就會判定「來源沒看完整、不能算已解決」而保留記錄；若被覆寫忘掉，記錄會在這裡被誤刪
nowMs = nowMs + 61000
runTicks(600)
check(pailAreaWarns() == 1, "可觀測數達標但來源仍缺一塊時不重新警告（記錄沒被誤刪）")

-- 重載第六塊：真實 49 > 40，且來源全部讀得到 ⇒ recount 通過。記錄若還活著就直接清到 40；
-- 若已被誤刪則會重新首次警告、當輪不清
unloadedChunks[PAIL_CHUNK] = nil
nowMs = nowMs + 61000
runTicks(600)
check(pailAreaWarns() == 1, "重載輪沿用原記錄，未重新警告（釘住合併而非覆寫）")
check(countFloor("Base.Bucket") == 40, "沿用原記錄直接清到區域上限 40")

print()
print("情境十一：掃描途中卸載——載入狀態要每個 tick 重查")

-- 佈局配合 offset → 座標的換算（x = cx*8 + offset%8、y = cy*8 + floor(offset/8)）：
-- 8 件放在 y 偏移 0（offset 0..7，任何一個 tick 只要碰到這塊就會數到），4 件放在 y 偏移 6
-- （offset 48..55，要掃過前 48 格才會碰到）。目標區塊從第幾格跨到下一個 tick 取決於前面
-- 區塊吃掉多少預算，所以這裡不假設固定邊界——卸載門檻綁的是「載入狀態被查第幾次」：
-- 第二次被查時就回 nil，此時後段那 4 件必定還沒被數到。
-- 途中卸載後可觀測數變成 8（低於區塊上限 10），若載入狀態只在起頭查一次，
-- 這筆記錄就會被當成「已回到上限內」而刪除
local CORD_CX, CORD_CY = 12, 14
for i = 1, 8 do putOnFloor(96 + (i % 8), 112, 0, makeItem("Base.Cord", "dumper")) end
for i = 1, 4 do putOnFloor(96 + (i % 8), 118, 0, makeItem("Base.Cord", "dumper")) end
check(countFloor("Base.Cord") == 12, "起始：12 件（每區塊上限 10）")

local function cordChunkWarns()
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("scope=chunk", 1, true)
            and line:find("Base.Cord", 1, true) then
            n = n + 1
        end
    end
    return n
end

nowMs = nowMs + 61000
runTicks(400)
check(countFloor("Base.Cord") == 12, "第一輪只警告、不刪")
check(cordChunkWarns() == 1, "第一輪寫出一則 chunk 警告")

-- 第二輪：第一個 tick 照常掃（8 件都數得到，8 < 上限 10 ⇒ 不進 reasons），第二個 tick 一開頭
-- 重查載入狀態時就會發現這塊讀不到，於是標記為未完整觀測、整塊跳過，記錄改走閒置分支保留。
-- 只在起頭查一次的話，這筆記錄會在這裡被當成「已回到上限內」而刪除
partialUnload = { key = CORD_CX .. "," .. CORD_CY .. ",0", checks = 0 }
nowMs = nowMs + 61000
runTicks(400)
check(partialUnload.checks > 1, "活性：該區塊的載入狀態確實被重查過（否則以下兩條是空轉）")
check(cordChunkWarns() == 1, "掃描途中卸載不算已解決（記錄沒被誤刪）")
check(countFloor("Base.Cord") == 12, "這一輪不刪")

-- 恢復完整讀取：12 > 10。記錄若還活著就直接清到 10；若已被誤刪則會重新首次警告、當輪不清
partialUnload = nil
nowMs = nowMs + 61000
runTicks(400)
check(cordChunkWarns() == 1, "恢復輪沿用原記錄，未重新警告（釘住每 tick 重查載入狀態）")
check(countFloor("Base.Cord") == 10, "沿用原記錄直接清到上限 10")

print()
print("情境十二：area 來源集必須依玩家歸屬——別人的掃描盒不算")

-- 舊區域五塊各 9 件（總 45 > 區域上限 40，每塊 9 < 區塊上限 10 ⇒ 只走 area）。
-- 選的是前十一個情境沒用過的區塊：(12,10)(12,11)(12,13)(13,11)(13,13)
local RAG_OLD = { { 96, 80 }, { 96, 88 }, { 96, 104 }, { 104, 88 }, { 104, 104 } }
for _, p in ipairs(RAG_OLD) do
    for i = 1, 9 do putOnFloor(p[1] + (i % 8), p[2], 0, makeItem("Base.Rag", "dumper")) end
end
check(countFloor("Base.Rag") == 45, "起始：舊區域五塊各 9 件、總量 45")

local function ragAreaWarns()
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("[warn]", 1, true) and line:find("scope=area", 1, true)
            and line:find("Base.Rag", 1, true) then
            n = n + 1
        end
    end
    return n
end

nowMs = nowMs + 61000
runTicks(600)
check(ragAreaWarns() == 1, "第一輪寫出一則 area 警告")

-- 卸載其中一塊，讓它成為「來源集裡未觀測到的那一塊」（可觀測 36 < 40 ⇒ 不進 areaReasons，
-- 記錄靠 underCounted 保留）。這塊接下來就是驗 owner 歸屬的探針
local RAG_UNLOADED = "12,10,0"
unloadedChunks[RAG_UNLOADED] = true
nowMs = nowMs + 61000
runTicks(600)
check(ragAreaWarns() == 1, "來源缺一塊時記錄仍保留（不重新警告）")

-- 玩家搬家到 (300,300)；第二位玩家進駐舊位置，於是那塊未載入的舊來源**仍在全域 chunkSet 內**，
-- 只是不再屬於搬家者的掃描盒。少了 chunkOwnedBy 那道檢查，它會被永久併進搬家者的來源集，
-- 讓 underCounted 恆真 ⇒ 記錄永遠不會在達標輪被回收 ⇒ 下次超標時直接沿用舊記錄清理、
-- 不再給玩家警告。（讀不到的來源本身不擋刪除，因為 recount 用的是下界；見下方 :1145 的說明）
local player2 = {
    getX = function() return 100 end,
    getY = function() return 100 end,
    getZ = function() return 0 end,
    getUsername = function() return "neighbour" end,
    getOnlineID = function() return 2 end,
    getCurrentSquare = function() return getOrMakeSquare(100, 100, 0) end,
    getInventory = function() return makeContainer("player") end,
    isEquipped = function() return false end,
    isAttachedItem = function() return false end,
}
playerX, playerY = 300, 300
onlineRoster = { player, player2 }

-- 新區域五塊各 9 件（cx/cy 35..39 ⇒ x 280..287）：搬家者在新家又堆到超標
local RAG_NEW = { 280, 288, 296, 304, 312 }
for _, y in ipairs(RAG_NEW) do
    for i = 1, 9 do putOnFloor(280 + (i % 8), y, 0, makeItem("Base.Rag", "dumper")) end
end
check(countFloor("Base.Rag") == 90, "新區域也堆了 45 件（總量 90）")

nowMs = nowMs + 61000
runTicks(600)
nowMs = nowMs + 61000
runTicks(600)
-- 改用下界語意之後，讀不到的來源一律當 0，所以「舊來源留在集合裡」不再擋住刪除——
-- 兩種版本都會把新區域清到 40。owner 檢查真正影響的是**記錄能不能收斂**：
check(countFloor("Base.Rag") == 85, "新區域清到上限 40，總量 90→85")

-- 達標輪：新區域剩 40（不超標）⇒ 不進 areaReasons。
-- 有 owner 檢查時來源集只剩新區域那五塊、全部讀得到 ⇒ underCounted 為假 ⇒ 記錄即時回收；
-- 沒有 owner 檢查時，別人掃描盒裡那塊永遠讀不到的舊來源會讓 underCounted 恆真 ⇒ 記錄永不
-- 回收，之後再超標就會沿用舊記錄直接清、不再給玩家警告
nowMs = nowMs + 61000
runTicks(600)
for i = 1, 9 do putOnFloor(280 + (i % 8), 280, 0, makeItem("Base.Rag", "dumper")) end
nowMs = nowMs + 61000
runTicks(600)
check(ragAreaWarns() == 2, "舊記錄已回收，再次超標時重新警告（釘住來源集的 owner 歸屬）")
check(countFloor("Base.Rag") == 94, "重新警告的那一輪只警告、不刪")

onlineRoster = nil
playerX, playerY = 100, 100

print()
print("情境十三：跨 tick 的刪除佇列必須依現況重數")

-- 十五個區塊各 5 件（每塊 5 < 區塊上限 10 ⇒ 只走 area），總量 75 > 區域上限 40 ⇒ 超標 35 件，
-- 遠多於 ITEMS_PER_TICK（16），佇列必然跨 tick 消化。區塊沿用前面情境的位置但換一個沒用過的
-- fullType——area 與 chunk 的計數都是 per-fullType，彼此不干擾
local TWIG_SPOTS = {
    { 80, 80 }, { 80, 88 }, { 80, 96 }, { 80, 104 }, { 80, 112 },
    { 88, 80 }, { 88, 88 }, { 88, 96 }, { 88, 104 }, { 88, 112 },
    { 112, 80 }, { 112, 88 }, { 112, 96 }, { 112, 104 }, { 104, 112 },
}
for _, p in ipairs(TWIG_SPOTS) do
    for i = 1, 5 do putOnFloor(p[1] + (i % 8), p[2], 0, makeItem("Base.Twig", "dumper")) end
end
check(countFloor("Base.Twig") == 75, "起始：十五塊各 5 件、總量 75（區域上限 40）")

nowMs = nowMs + 61000
runTicks(600)
check(countFloor("Base.Twig") == 75, "第一輪只警告、不刪")

-- 第二輪：確認超標並排入 35 件 victim。逐個 tick 跑，停在「第一批剛被刪掉」的那一刻——
-- 佇列還有 19 件排著，這正是 recount 要保護的窗口
nowMs = nowMs + 61000
for _ = 1, 2000 do
    runTicks(1)
    if countFloor("Base.Twig") < 75 then break end
end
check(countFloor("Base.Twig") == 75 - MinidoracatCleaner.CONSTANTS.ITEMS_PER_TICK,
    "第一個 tick 刪掉 ITEMS_PER_TICK 件")

-- 玩家自己把剩下的撿到剛好 40：後續還排在佇列裡的 victim 應該全部被 recount 取消。
-- 少了 recount，它們會照排入時的舊數量繼續刪，把區域刪到遠低於上限
local twigPicked = 0
for _, p in ipairs(TWIG_SPOTS) do
    for px = p[1], p[1] + 7 do
        local sq = world[squareKey(px, p[2], 0)]
        if sq then
            for i = #sq._objs, 1, -1 do
                if countFloor("Base.Twig") <= 40 then break end
                if sq._objs[i]:getItem():getFullType() == "Base.Twig" then
                    table.remove(sq._objs, i)
                    twigPicked = twigPicked + 1
                end
            end
        end
    end
    if countFloor("Base.Twig") <= 40 then break end
end
check(countFloor("Base.Twig") == 40, "玩家自己撿到剛好等於上限 40（撿走 " .. twigPicked .. " 件）")

runTicks(600)
check(countFloor("Base.Twig") == 40, "佇列裡剩下的 victim 全被 recount 取消，沒有刪到低於上限")

print()
print("情境十四：來源數超過走訪上限且下界證明不了超標時，整批不排入並留下診斷")

-- 這條要構造「來源數 > AREA_RECOUNT_CHUNKS_PER_TICK」的稀疏鋪陳，而預設 ScanRadius=16 只涵蓋
-- 25 個區塊，構不出來 ⇒ 放寬半徑與區域上限。
-- **還原時機**：ScanRadius=32 由情境十五、十六共用（它們的佈局都依賴這個半徑），所以三個情境
-- 都跑完才在檔尾一起還原——不要在這裡還原，那會讓後面兩條的 fixture 掉出掃描盒。
-- 佈局：33 個區塊各 1 件（每塊 1 < 區塊上限 10 ⇒ 只走 area），總量 33 > 區域上限 32。
-- 來源集依計數降冪截到 32 塊 ⇒ 可證明的下界只有 32，而 32 > 32 為假 ⇒ 整批不排入。
-- 少了這一刀，每一輪都會排入註定被 recount 取消的 victim（confirmed 恆真），持續燒掃描預算。
-- 沒有截斷時：provable 會是 33 > 32 ⇒ 刪掉 1 件
local savedRadius = sandbox.ScanRadius
local savedAreaLimit = sandbox.MaxFloorItemsPerTypeArea
sandbox.ScanRadius = 32
sandbox.MaxFloorItemsPerTypeArea = 32

-- 情境十二刻意留著一個未還原的未載入區塊（那是它驗 owner 歸屬的前提），而它正好落在下面
-- 要鋪的範圍內 ⇒ 會少數到一件、讓 33 變成 32 而剛好不超標。這裡要精確控制來源數，先全部還原
for key in pairs(unloadedChunks) do
    unloadedChunks[key] = nil
end

local function pebbleUnprovableLogs()
    local n = 0
    for _, line in ipairs(logLines) do
        if line:find("items_area_unprovable", 1, true) and line:find("Base.Pebble", 1, true) then
            n = n + 1
        end
    end
    return n
end

local pebbleSpots = 0
for cx = 8, 16 do
    for cy = 8, 12 do
        if pebbleSpots < 33 then
            putOnFloor(cx * 8, cy * 8, 0, makeItem("Base.Pebble", "dumper"))
            pebbleSpots = pebbleSpots + 1
        end
    end
end
check(countFloor("Base.Pebble") == 33, "起始：33 個區塊各 1 件（區域上限 32）")

nowMs = nowMs + 61000
runTicks(3000)
nowMs = nowMs + 61000
runTicks(3000)

check(countFloor("Base.Pebble") == 33,
    "可證明的下界不足以超標 ⇒ 一件都不刪（釘住來源集截斷）")
-- 活性斷言：上面那條斷言的是「什麼都沒發生」，而那正是假通過的形狀。這行證明 area 路徑
-- 真的偵測到熱點、走到了證明判定並主動放棄，不是整段程式沒被走到
check(pebbleUnprovableLogs() == 1,
    "整批不排入時寫出一則 items_area_unprovable（管理員可見，且每個熱點只記一次）")


print()
print("情境十五：來源集必須依計數降冪挑選")

-- 密度不均且來源數遠超截斷長度時，「保留哪 32 塊」決定得出的下界能不能證明超標。
-- 佈局要與 pairs 的走訪順序無關（Kahlua 是插入序、標準 Lua 是帶隨機種子的雜湊序，兩者都
-- 不可控）：若高密度塊剛好排在前面，top-32 還沒滿就無條件進榜，替換邏輯根本不會被考驗。
-- 所以讓高密度塊的數量**正好等於**截斷長度：
--   62 塊來源——32 塊各 5 件（160）＋30 塊各 1 件（30），總量 190，區域上限 150。
--   正確（保留最大的 32 個）：無論走訪順序，最終榜上就是那 32 塊 ⇒ 160 > 150 ⇒ 排入 10 件。
--   保留最小的 32 個：30 個 1 件 ＋ 2 個 5 件 = 40，遠低於 150 ⇒ 判成「證明不了」而完全不清。
--   插入位置寫錯（榜尾不再是最小值）也會讓替換決策失準、湊不到 160。
local savedChunkLimit = sandbox.MaxFloorItemsPerType
sandbox.MaxFloorItemsPerTypeArea = 150
-- 放寬區塊上限，否則 chunk scope 會搶先清掉、測不到 area 的挑選邏輯
sandbox.MaxFloorItemsPerType = 200

local nailDenseCount, nailSparseCount = 0, 0
for cy = 8, 15 do
    for cx = 8, 15 do
        if nailDenseCount < 32 then
            -- 每塊 5 件全擠同一格：玩家傾倒就是這個形狀，而佇列只存 id/x/y/z、每次刪除前
            -- 都重新 getWorldObjects() 按 ID 尋找，所以同格重複堆是真實核心路徑
            for _ = 1, 5 do
                putOnFloor(cx * 8 + 2, cy * 8 + 2, 0, makeItem("Base.Nails", "dumper"))
            end
            nailDenseCount = nailDenseCount + 1
        elseif nailSparseCount < 30 then
            putOnFloor(cx * 8 + 2, cy * 8 + 2, 0, makeItem("Base.Nails", "dumper"))
            nailSparseCount = nailSparseCount + 1
        end
    end
end
check(countFloor("Base.Nails") == 190,
    "起始：32 塊各 5 件＋30 塊各 1 件，總量 190（區域上限 150、來源 62 塊 > 截斷 32）")

nowMs = nowMs + 61000
runTicks(6000)
check(countFloor("Base.Nails") == 190, "第一輪只警告、不刪")

nowMs = nowMs + 61000
runTicks(6000)
check(countFloor("Base.Nails") == 180,
    "保留最大的 32 塊讓下界達到 160 > 150 ⇒ 排入 10 件並刪掉（釘住 top-N 的替換與排序）")


print()
print("情境十六：單 tick 的載入探測次數必須受額度封頂（跨 fullType）")

-- 0-cache 只在相同 bucket|fullType 之間共用，所以「同一 tick、多個不同 fullType 的 area
-- victim」會各自重新探測同一批卸載來源。若載入探測不計費（walked 只在真的走了 64 格時遞增），
-- 單 tick 的 Java 往返會是 victim 數 × 來源數，而不是額度本身。
--
-- 佈局要滿足三件事：① 每型只排 1 個 victim（否則 ITEMS_PER_TICK=16 會讓單一型別吃掉整個
-- tick，輪不到第二型）② 第一型的 recount 必須走滿 32 塊才耗盡額度（所以下界只能在最後一塊
-- 才超過上限）③ 上限要高於前面所有情境的 fixture，否則它們會一起超標而讓 victim 數失控。
-- 取 3 型 × 32 塊 × 10 件、上限 319：前 31 塊只有 310 ≤ 319 ⇒ 必走滿 32 塊；319 高於既有
-- fixture 的最大量（Nails 101）⇒ 零干擾。
-- 有計費：第一型走滿 32 ⇒ 後兩型 defer ⇒ 卸載後的下一 tick 只有第二型探測 32 次。
-- 無計費：第二、三型各重走整份來源集 ⇒ 64 次
local savedAreaLimit16 = sandbox.MaxFloorItemsPerTypeArea
sandbox.MaxFloorItemsPerTypeArea = 319

local TYPES_16 = { "Base.Wire", "Base.Thread", "Base.Tarp" }
local probeKeys = {}
for index = 0, 31 do
    local cx = 8 + (index % 8)
    local cy = 8 + math.floor(index / 8)
    probeKeys[#probeKeys + 1] = cx .. "," .. cy .. ",0"
    for _, fullType in ipairs(TYPES_16) do
        for _ = 1, 10 do
            putOnFloor(cx * 8 + 5, cy * 8 + 5, 0, makeItem(fullType, "dumper"))
        end
    end
end
local function total16()
    local n = 0
    for _, fullType in ipairs(TYPES_16) do n = n + countFloor(fullType) end
    return n
end
check(total16() == 960, "起始：三個 fullType 各 32 塊各 10 件（各 320 件、區域上限 319）")

nowMs = nowMs + 61000
runTicks(6000)
check(total16() == 960, "第一輪只警告、不刪")

nowMs = nowMs + 61000
-- 跑到佇列真的開始消化就停：第一型的 victim 被刪掉，後兩型因額度耗盡而留在佇列
local t16 = 0
while total16() == 960 and t16 < 6000 do
    runTicks(1)
    t16 = t16 + 1
end
check(total16() == 959, "三型中恰好一型刪掉 1 件（其餘兩型的 victim 因額度耗盡留在佇列）")

for _, ck in ipairs(probeKeys) do
    unloadedChunks[ck] = true
end
-- 活性檢查要綁**recount 專屬**的證據。chunkCheckTotal 是全域計數，consumeScanQueue 每 tick
-- 也會對正在掃的區塊查一次載入狀態，所以「> 0」可能被掃描器滿足——那樣一來 recount 完全
-- 沒跑時上限斷言也無條件成立，整條退化成空轉假通過（AGENTS.md 踩坑錄記過這個形狀）。
-- probeChunk 指向來源集裡的一塊，probeChunkChecks 只在那一塊被查載入狀態時遞增
probeChunk = { cx = 8, cy = 8, z = 0 }
probeChunkChecks = 0
chunkCheckTotal = 0
runTicks(1)
check(probeChunkChecks > 0, "活性：這個 tick 確實對來源集裡的區塊做了載入探測（否則下一條是空轉）")
-- 額度寫死 32 而不是讀常數（讀常數的話斷言會跟著放寬，改成無限大也照樣通過），而且要用
-- **等式**不是 `<=`：若載入探測被錯誤地雙倍計費，走 16 塊就會永久 defer、每個 tick 從頭再來，
-- 而 `<= 32` 對那種退化完全無感
check(chunkCheckTotal == 32,
    "本 tick 恰好用滿額度 32（實際 " .. chunkCheckTotal .. "，釘住載入探測也計費且不重複計費）")
-- 下一個 tick 應該再恰好用滿一次：額度是每 tick 重建的，前一 tick defer 的那件會用完整額度
-- 重數。這條同時排除「額度只在第一個 tick 生效」的實作
chunkCheckTotal = 0
runTicks(1)
check(chunkCheckTotal == 32,
    "下一個 tick 又恰好用滿 32（實際 " .. chunkCheckTotal .. "，釘住額度每 tick 重建）")
-- 最後要證明佇列真的排空、不是每 tick 都在重試同一批 victim（來源全卸載 ⇒ 下界 0 ⇒ 全取消）
runTicks(3000)
chunkCheckTotal = 0
probeChunkChecks = 0
runTicks(1)
check(chunkCheckTotal == 0 and probeChunkChecks == 0,
    "佇列排空後不再有任何探測（沒有殘留 victim 每 tick 空轉）")
probeChunk = nil

for _, ck in ipairs(probeKeys) do
    unloadedChunks[ck] = nil
end
-- 還原順序：情境十四～十六各自存了自己動到的值，這裡由內而外還原。
-- MaxFloorItemsPerTypeArea 被十五（100）與十六（319）都改過，savedAreaLimit 是十四之前的原值
sandbox.MaxFloorItemsPerType = savedChunkLimit
sandbox.ScanRadius = savedRadius
sandbox.MaxFloorItemsPerTypeArea = savedAreaLimit

print()
print("情境十七：單一格子的物品數超過走訪額度時，計數必須跨 tick 續算")

-- SQUARES_PER_TICK 封頂的是格數，不是每格的物件數；單格的 worldObjects 沒有容量上限
-- （IsoGridSquare.java:319），所以掃描另有 SCAN_ITEM_VISITS_PER_TICK 這道物件額度。
-- 額度用完時**不能**前進 squareIndex，否則該格剩下的物件永遠不被計數。
-- 佈局：同一格 700 件（> 額度 512）、區塊上限 100 ⇒ 正確會清到剛好 100。
-- 漏數版本只數到 512 ⇒ 排 412 件 ⇒ 剩 288
local savedChunk17 = sandbox.MaxFloorItemsPerType
local savedArea17 = sandbox.MaxFloorItemsPerTypeArea
sandbox.MaxFloorItemsPerType = 100
sandbox.MaxFloorItemsPerTypeArea = 2000  -- 讓 area 不介入，隔離出 chunk 路徑

for _ = 1, 700 do
    putOnFloor(83, 83, 0, makeItem("Base.Nail", "dumper"))
end
check(countFloor("Base.Nail") == 700, "起始：同一格 700 件（區塊上限 100、單 tick 物件額度 512）")
-- 記下起始的最大 ID，用來驗「最新的先刪」：候選是保留 ID 最大的 N 筆（min-heap），若 heap
-- 的浮上／下沉寫錯，root 就不是最舊那筆 ⇒ 會保留錯的集合、刪掉舊的而留下新的
local nailStartMaxId = maxFloorId("Base.Nail")

-- 量測前先把前面情境殘留的刪除佇列排空：itemReads 是全域計數器，而 recount 與 find 各有
-- 自己的額度也會讀地板物件，佇列沒空的話量到的峰值不是純掃描成本。
-- 不推進 nowMs，所以這裡不會觸發新的掃描
runTicks(6000)

nowMs = nowMs + 61000
-- 逐 tick 量測地板物件讀取次數的峰值：只斷言「最後有數完」的話，把 SCAN_ITEM_VISITS_PER_TICK
-- 整段拿掉照樣會清到 100（一個 tick 全走完也算數完），上限本身就沒被釘住
local maxReads = 0
for _ = 1, 3000 do
    itemReads = 0
    runTicks(1)
    if itemReads > maxReads then
        maxReads = itemReads
    end
end
check(countFloor("Base.Nail") == 700, "第一輪只警告、不刪")
-- 上限寫死 512 而不是讀 MinidoracatCleaner.CONSTANTS.SCAN_ITEM_VISITS_PER_TICK：讀常數的話
-- 斷言會跟著常數一起放寬，把額度改成無限大也照樣通過（自我參照＝沒有釘住任何東西）。
-- 這個數字要跟著 Core.lua 的 SCAN_ITEM_VISITS_PER_TICK 一起改，那正是想要的：調整成本旋鈕
-- 必須是一個有意識的動作
check(maxReads > 0 and maxReads <= 512,
    "單 tick 的地板物件走訪不超過額度 512（實測峰值 " .. maxReads .. "，釘住掃描物件額度）")

-- 候選清單是 per (chunk, fullType) 的 bounded top-N（CANDIDATES_PER_TYPE），所以單一輪最多
-- 排入那麼多件；700 件要清到 100 需要跨輪收斂。這正是記憶體上限的代價，也是設計意圖：
-- 一輪處理不完的下一輪繼續，永遠不會為了「一次清完」而配置與世界內容量成正比的 table
local rounds17 = 0
for _ = 1, 10 do
    nowMs = nowMs + 61000
    runTicks(3000)
    rounds17 = rounds17 + 1
    if countFloor("Base.Nail") == 100 then
        break
    end
end
check(countFloor("Base.Nail") == 100,
    "逐輪收斂到剛好等於上限（釘住格內 offset 跨 tick 續算，沒有漏數）")
-- 輪數本身就是「單輪配置量有上限」的證據：要刪 600 件而每輪最多排 512 件 ⇒ 至少 2 輪。
-- 少了這條，把 CANDIDATES_PER_TYPE 改成無限大也照樣通過（一輪清完也是清到 100）
check(rounds17 >= 2,
    "清理跨了 " .. rounds17 .. " 輪（≥2，釘住每組候選的 bounded top-N 上限）")
check(maxFloorId("Base.Nail") < nailStartMaxId,
    "剩下的都是較舊的（最大 ID 從 " .. nailStartMaxId .. " 降到 " .. maxFloorId("Base.Nail")
        .. "，釘住候選 min-heap 選的是最新的那些）")

print()
print("情境十八：victim 落在超大同格清單的尾端時仍要找得到")

-- 候選依 item ID 由大到小挑，而掉落物是 append 進 worldObjects 的 ⇒ victim 幾乎總在尾端。
-- findQueuedWorldItem 若從 index 0 正向掃，單格件數超過 FIND_ITEM_VISITS_PER_TICK 時每輪都在
-- 前段觸頂、永遠找不到 victim ⇒ 加了額度反而讓清理在最需要它的場景失活。
-- 佈局：同一格 2500 件（> 額度 2048）、區塊上限 100
for _ = 1, 2500 do
    putOnFloor(91, 91, 0, makeItem("Base.Tissue", "dumper"))
end
check(countFloor("Base.Tissue") == 2500, "起始：同一格 2500 件（單 tick find 額度 2048）")

-- 同樣要跨輪收斂（每輪最多排 CANDIDATES_PER_TYPE 件）
local rounds18 = 0
for _ = 1, 15 do
    nowMs = nowMs + 61000
    runTicks(20000)
    rounds18 = rounds18 + 1
    if countFloor("Base.Tissue") == 100 then
        break
    end
end
check(countFloor("Base.Tissue") == 100,
    "逐輪收斂到剛好等於上限（用了 " .. rounds18 .. " 輪；釘住 find 反向掃，尾端的 victim 找得到）")

-- 第二段：讓 find 額度真的觸發。上面那段反向掃第一筆就命中，所以額度多寡都不影響——
-- 要釘住額度本身，得讓 victim 前面隔著超過額度的其他物件。
-- 佈局：同格再堆 2500 個「不同 fullType」的 decoy（ID 全都比 target 新 ⇒ 反向掃會先走它們），
-- 然後讓 target 再次超標。正確版：find 走 2048 筆就觸頂、當成找不到而放掉 ⇒ 這一輪不刪。
-- 沒有額度的版本：一路走完 2500 筆找到 target ⇒ 會刪
for _ = 1, 2500 do
    putOnFloor(91, 91, 0, makeItem("Base.Decoy", "dumper"))
end
for _ = 1, 60 do
    putOnFloor(91, 91, 0, makeItem("Base.Tissue", "dumper"))
end
-- decoy 要比 target 新才會擋在反向掃的前面
for _ = 1, 2500 do
    putOnFloor(91, 91, 0, makeItem("Base.Decoy2", "dumper"))
end
check(countFloor("Base.Tissue") == 160, "起始：target 160 件，尾端隔著 2500 個更新的 decoy")

nowMs = nowMs + 61000
runTicks(3000)
nowMs = nowMs + 61000
runTicks(3000)
check(countFloor("Base.Tissue") == 160,
    "victim 前面隔著超過額度的物件時 find 觸頂放掉、這一輪不刪（釘住 find 物件額度）")

-- 收尾：把這個情境堆的東西從世界移掉。decoy 各 2500 件而區塊上限是 100，它們會**永遠**超標
-- ⇒ 每一輪掃描都排入約 4800 個 victim 佔住全域刪除佇列，讓後面情境的清理時序完全不可控
-- （實測讓情境二十的活性檢查與情境二十二的分層斷言各有一成機率偶發假紅）。
-- 情境之間共用 world／deleteQueue，製造大量永久超標的 fixture 就要自己收乾淨
for _, sq in pairs(world) do
    for i = #sq._objs, 1, -1 do
        local ft = sq._objs[i]:getItem():getFullType()
        if ft == "Base.Decoy" or ft == "Base.Decoy2" or ft == "Base.Tissue" then
            table.remove(sq._objs, i)
        end
    end
end
check(countFloor("Base.Decoy") == 0 and countFloor("Base.Tissue") == 0,
    "收尾：本情境的 fixture 已從世界移除（避免污染後續情境的刪除佇列）")

print()
print("情境十九：刪除前必須讀當前上限，不是排入當時的快照")

-- 管理員可在執行期改 sandbox（server 收到設定封包後 SandboxOptions.load/applySettings/toLua，
-- GameServer.java:1695-1697）。佇列跨 tick 存活時若照排入當時的舊上限刪，就會刪掉當前政策
-- 允許保留的物品。
-- 佈局：同一塊 300 件、上限 100 ⇒ 排 200 件；佇列起步後把上限提高到 400 ⇒ 剩下的 victim
-- 全部應被取消（300 已在新上限內）
for _ = 1, 300 do
    putOnFloor(99, 99, 0, makeItem("Base.Comb", "dumper"))
end
check(countFloor("Base.Comb") == 300, "起始：同一塊 300 件（區塊上限 100）")

nowMs = nowMs + 61000
runTicks(3000)
check(countFloor("Base.Comb") == 300, "第一輪只警告、不刪")

nowMs = nowMs + 61000
local t19 = 0
while countFloor("Base.Comb") == 300 and t19 < 6000 do
    runTicks(1)
    t19 = t19 + 1
end
local comb19 = countFloor("Base.Comb")
check(comb19 < 300 and comb19 > 100, "第二輪開始刪但還沒刪完（剩 " .. comb19 .. " 件）")

-- 管理員把上限提高：佇列裡剩下的 victim 應立刻全部取消
sandbox.MaxFloorItemsPerType = 400
runTicks(3000)
check(countFloor("Base.Comb") == comb19,
    "提高上限後佇列裡剩下的 victim 全被取消（釘住刪除前讀當前上限）")


print()
print("情境二十：同型多個 victim 必須共用「來源讀不到」的結論")

-- recount 對讀不到的來源會把 0 記進本 tick 的 liveCache，讓同一 fullType 的後續 victim 直接
-- 沿用、不必再付一次 Java 往返。這行拿掉不影響正確性（只是變慢），所以要專門釘住——
-- 而情境十六測不到它：那裡每型只排一件 victim，共用的路徑根本不存在。
--
-- 構造要讓「必定走完全部來源」，否則不穩定：下界一超過上限就提早退出，而來源是用 pairs
-- 走訪的（標準 Lua 是帶隨機種子的雜湊序），那塊卸載來源有時根本輪不到 ⇒ 盯它的斷言會偶發
-- 假紅。作法是讓卸載後的可觀測量**低於**上限：此時 live 永遠不超過上限 ⇒ 每件 victim 都會
-- 走完整份來源集（並全部取消），那塊卸載來源必定被碰到。
-- 佈局：4 塊各 10 件 ＋ 1 塊 30 件（總 70）、區域上限 45 ⇒ 排入 25 件（跨 2 個 tick 消化）。
-- 第一個 tick 刪掉 ITEMS_PER_TICK 件之後把那塊 30 件的卸載 ⇒ 可觀測降到 24 ≤ 45。
-- 有 0-cache：第二個 tick 剩下的 victim 共用同一個「讀不到」結論 ⇒ 那塊只被探測 1 次。
-- 沒有 0-cache：每件 victim 各探測一次。
local savedArea20 = sandbox.MaxFloorItemsPerTypeArea
local savedChunk20 = sandbox.MaxFloorItemsPerType
local savedRadius20 = sandbox.ScanRadius
sandbox.MaxFloorItemsPerTypeArea = 45
sandbox.MaxFloorItemsPerType = 200
sandbox.ScanRadius = 16

local BIG_CX, BIG_CY = 14, 10
for index = 0, 3 do
    local cx = 10 + index
    for _ = 1, 10 do
        putOnFloor(cx * 8 + 6, 10 * 8 + 6, 0, makeItem("Base.Shard", "dumper"))
    end
end
for _ = 1, 30 do
    putOnFloor(BIG_CX * 8 + 6, BIG_CY * 8 + 6, 0, makeItem("Base.Shard", "dumper"))
end
check(countFloor("Base.Shard") == 70, "起始：4 塊各 10 件＋1 塊 30 件、總量 70（區域上限 45）")

nowMs = nowMs + 61000
runTicks(3000)
check(countFloor("Base.Shard") == 70, "第一輪只警告、不刪")

nowMs = nowMs + 61000
-- 跑到佇列開始消化（排入 25 件，一個 tick 只消化 ITEMS_PER_TICK 件 ⇒ 必定跨 tick）
local t20 = 0
while countFloor("Base.Shard") == 70 and t20 < 3000 do
    runTicks(1)
    t20 = t20 + 1
end
local shardMid = countFloor("Base.Shard")
check(shardMid < 70 and shardMid > 45,
    "第二輪開始刪但還沒刪完（剩 " .. shardMid .. " 件，佇列裡還有同型的 victim）")

-- 把 30 件那塊卸載：可觀測量掉到上限以下 ⇒ 剩下的 victim 每件都會走完整份來源集後被取消
unloadedChunks[BIG_CX .. "," .. BIG_CY .. ",0"] = true
probeChunk = { cx = BIG_CX, cy = BIG_CY, z = 0 }
probeChunkChecks = 0
runTicks(1)
check(countFloor("Base.Shard") == shardMid,
    "可觀測量低於上限後，剩下的 victim 全被取消（一件都沒再刪）")
-- 上限取 5 而不是等於 1：這個 tick 若掃描器正好在掃那一塊，consumeScanQueue 的每 tick 重查
-- 會另外貢獻一次探測（掃描進度受前面情境殘留的 job 影響，不可控）。差異仍然顯著——少了
-- 0-cache 的話，剩下的每一件 victim 都會各探測一次，量級是 victim 數（這裡約 9）
check(probeChunkChecks > 0 and probeChunkChecks <= 5,
    "同一 tick 內那塊卸載來源最多被探測 " .. probeChunkChecks
        .. " 次（釘住讀不到的來源記 0 進本 tick 快取；沒有它會是 victim 件數）")

unloadedChunks[BIG_CX .. "," .. BIG_CY .. ",0"] = nil
probeChunk = nil

sandbox.MaxFloorItemsPerTypeArea = savedArea20
sandbox.MaxFloorItemsPerType = savedChunk20
sandbox.ScanRadius = savedRadius20
sandbox.MaxFloorItemsPerType = savedChunk17
sandbox.MaxFloorItemsPerTypeArea = savedArea17

print()
print("情境二十一：多位玩家的掃描盒重疊時，重疊區塊只能掃一次")

-- 區塊清單是漸進建構的（每 tick 一批），去重必須跨 tick 存活，否則同一個區塊會被建進
-- chunks 兩次、掃描時計數翻倍。這條之前完全沒被涵蓋——其他情境的玩家都相距很遠
-- （情境十二是 (100,100) 與 (300,300)），去重分支從來沒被走到。
--
-- 半徑要選到讓建構**真的跨 tick**：建構步數是 #玩家 ×(2r/8+1)²×樓層，r=16 只有
-- 2×5×5＝50 步 < CHUNKS_PER_TICK（128），一個 tick 就建完 ⇒ 「跨 tick 存活」這個性質
-- 根本沒被執行（把去重表改成每次呼叫都重建也不會轉紅）。r=32 是 2×9×9＝162 步 > 128，
-- 至少兩個 tick。下面用 gridLookups 當活性證據，證明第一個 tick 真的還在建構而非已在掃描
-- 佈局：兩位玩家相距 8 格（掃描盒大量重疊），重疊區某塊放 6 件、區塊上限 10。
-- 去重正常 ⇒ 數到 6，不清理；去重失效 ⇒ 數到 12 > 10 ⇒ 會清掉 2 件
local savedRadius21 = sandbox.ScanRadius
local savedChunk21 = sandbox.MaxFloorItemsPerType
local savedArea21 = sandbox.MaxFloorItemsPerTypeArea
sandbox.ScanRadius = 32
sandbox.MaxFloorItemsPerType = 10
sandbox.MaxFloorItemsPerTypeArea = 2000  -- 讓 area 不介入，隔離出 chunk 路徑

local neighbour = {
    getX = function() return 108 end,
    getY = function() return 100 end,
    getZ = function() return 0 end,
    getUsername = function() return "overlap" end,
    getOnlineID = function() return 3 end,
    getCurrentSquare = function() return getOrMakeSquare(108, 100, 0) end,
    getInventory = function() return makeContainer("player") end,
    isEquipped = function() return false end,
    isAttachedItem = function() return false end,
}
onlineRoster = { player, neighbour }

-- 座標要挑到讓「同一個 key 被第二次遇到」發生在**另一個 tick**，否則去重命中仍在單一
-- tick 內完成，跨 tick 存活這個性質還是沒被測到。建構順序是 range1（player）整段 81 步、
-- 接著 range2（neighbour）——第一個 tick 的 128 步只吃到 range2 的 offset 0..46。
-- 區塊 (13,13) 在 range1 的 offset 是 50（第一個 tick 建立），在 range2 是 49
-- ⇒ 全域第 130 步 ⇒ 第二個 tick 才碰到它、去重命中因此橫跨 tick 邊界。
-- 兩人的掃描盒（各 ±32 格）都涵蓋這一格：區塊 13 是 x 104..111、y 104..111
for _ = 1, 6 do
    putOnFloor(105, 108, 0, makeItem("Base.Twig2", "dumper"))
end

-- fixture 前提的健全性檢查。下面的主斷言是**缺席型**（沒有警告），它的意義完全建立在
-- 「第二次命中落在第二個 tick」這個算式結果上：全域第 130 步。若 CHUNKS_PER_TICK 日後被
-- 調到 130 以上，建構仍然跨 tick（上面的 gridLookups 活性斷言照樣綠），但去重命中會退回
-- 單一 tick 內完成，被測性質就靜默消失而測試維持全綠。130 是從 offset 算式寫死推導的，
-- 只拿常數來比較，不是拿常數當期望值
local SECOND_HIT_GLOBAL_STEP = 130
check(MinidoracatCleaner.CONSTANTS.CHUNKS_PER_TICK < SECOND_HIT_GLOBAL_STEP,
    "fixture 前提成立：第二次命中在全域第 130 步，而 CHUNKS_PER_TICK＝"
        .. MinidoracatCleaner.CONSTANTS.CHUNKS_PER_TICK .. " 更小，命中確實跨 tick")
check(countFloor("Base.Twig2") == 6, "起始：重疊區某塊 6 件（區塊上限 10）")

-- 先把前面殘留的掃描工作跑完，否則 periodicQueued 還卡著、下面不會排入新工作
runTicks(40000)

-- sentCommands 是全域累積的，只數本情境新發的
local sentBefore21 = #sentCommands
nowMs = nowMs + 61000
gridLookups = 0
runTicks(1)
check(gridLookups == 0,
    "第一個 tick 仍在建構、尚未掃描（162 步 > 128 ⇒ 建構必定跨 tick，實際查格 "
        .. gridLookups .. " 次）")

runTicks(3000)
nowMs = nowMs + 61000
runTicks(3000)

-- 斷言看的是**警告**，不是物品數。去重失效時掃描快照會把這塊數成 12（>上限 10）並發出
-- 超標警告，但物品不會被誤刪——刪除前的 recount 以實體世界重數（liveChunkCount，見
-- WorldScanner 的 processDeleteQueue：live=6 ≤ 10 ⇒ victim 取消）。所以「還剩 6 件」
-- 在去重失效時同樣成立，用它當斷言等於什麼都沒釘住（實測變異不轉紅）。
-- 真正的可觀測後果是玩家收到假警告，加上掃描量從 90 塊變成 162 塊
local twigWarns = 0
for index = sentBefore21 + 1, #sentCommands do
    local sent = sentCommands[index]
    -- Core.warnNearby 送的 command 就是 "warn"，payload.detail 是 fullType
    -- （MinidoracatCleaner_Core.lua:541-542）
    if sent.command == "warn" and sent.args and sent.args.detail == "Base.Twig2" then
        twigWarns = twigWarns + 1
    end
end
check(twigWarns == 0,
    "重疊區塊只被計一次 ⇒ 6 ≤ 10 不發超標警告（實際發了 " .. twigWarns
        .. " 則；釘住跨 tick 的建構去重）")
check(countFloor("Base.Twig2") == 6,
    "且物品一件未動（刪除前 recount 是第二道保險）")

print()
print("情境二十二：玩家站在 z≠0 時，z=0 與當前層都要掃")

-- newPeriodicBuild 對 z≠0 的玩家會把 z=0 與當前層都排進來（levels[2] = playerZ）。
-- 少了這條，站在二樓時樓下的堆積永遠不會被清——而且不會有任何錯誤，只是靜默失效。
-- 佈局：玩家在 z=1，z=0 與 z=1 各堆 15 件（區塊上限 10）⇒ 兩層都該被清到 10
onlineRoster = nil
-- 換 z 之前必須把前一個情境的週期掃描跑完：periodicQueued 在 finishJob 之後才清，若還卡著
-- 未完成的 job，下面 nowMs 推進時 queuePeriodicScan 會直接 return（不排新工作），於是
-- 這一輪用的仍是舊 job 的範圍——那份是 playerZ 還等於 0 時建的，z=1 的 fixture 不在裡面。
-- 實測會讓這條有一半機率量到 25~30 而非 20（不推進 nowMs，所以只消化不新排）。
-- tick 數要給足：情境十八在世界裡留了 5000 個 decoy，它們每輪都會被排進刪除佇列，
-- 而佇列是全域共用的——沒排空就進下一個情境，新的 victim 會卡在後面等，
-- 於是 warn 有寫、auto_clean 卻一直沒發生
runTicks(40000)
playerZ = 1
for _ = 1, 15 do
    putOnFloor(101, 101, 0, makeItem("Base.Twig3", "dumper"))
    putOnFloor(101, 101, 1, makeItem("Base.Twig3", "dumper"))
end
check(countFloor("Base.Twig3") == 30, "起始：z=0 與 z=1 各 15 件（區塊上限 10）")

-- 斷言用「兩層各自都有被清」而不是「總量恰好 20」：dirty job 會插隊（前面情境刪了數千件、
-- 每次刪除都會 markDirty），週期掃描被延後的輪數不可控，寫死總量會有一半機率偶發假紅。
-- 分層檢查已足以抓住要守的迴歸——少了 levels[2] 那行，z=1 會一件都不掉
local rounds22 = 0
for _ = 1, 12 do
    nowMs = nowMs + 61000
    runTicks(3000)
    rounds22 = rounds22 + 1
    if countFloorAtZ("Base.Twig3", 0) < 15 and countFloorAtZ("Base.Twig3", 1) < 15 then
        break
    end
end
check(countFloorAtZ("Base.Twig3", 0) < 15,
    "z=0 那層被清（剩 " .. countFloorAtZ("Base.Twig3", 0) .. " 件）")
check(countFloorAtZ("Base.Twig3", 1) < 15,
    "z=1 那層也被清（剩 " .. countFloorAtZ("Base.Twig3", 1)
        .. " 件，用了 " .. rounds22 .. " 輪；釘住 z≠0 時的雙層掃描）")

playerZ = 0
sandbox.ScanRadius = savedRadius21
sandbox.MaxFloorItemsPerType = savedChunk21
sandbox.MaxFloorItemsPerTypeArea = savedArea21

print()
print("情境二十三：區塊清單必須跨 tick 建構，不可一次建完")

-- 這是本次效能修正的核心，而它需要「區塊數 > CHUNKS_PER_TICK」才會走到——前面所有情境的
-- ScanRadius 都是 16（每位玩家 5×5＝25 個區塊 < 128），stepPeriodicBuild 一個 tick 就建完，
-- 「還沒建完就 return」那條路徑從來沒被執行過。
-- 佈局：ScanRadius 80 ⇒ 21×21＝441 個區塊，在 CHUNKS_PER_TICK=128 之下需要 4 個 tick。
-- 活性證據用 gridLookups：建構期間完全不呼叫 getGridSquare，所以前幾個 tick 必須是 0，
-- 之後才會開始逐格掃描。
-- 放在最後一條：ScanRadius 80 的掃描盒會涵蓋前面情境的 fixture，跑完整輪會干擾它們
local savedRadius23 = sandbox.ScanRadius

-- 先把前面殘留的掃描工作跑完，否則 periodicQueued 還卡著、下面不會排入新工作
runTicks(40000)
sandbox.ScanRadius = 80

nowMs = nowMs + 61000
gridLookups = 0
runTicks(3)
check(gridLookups == 0,
    "建構期間一格都沒查（前 3 個 tick 只在建 441 個區塊的清單，實際 " .. gridLookups .. " 次）")

runTicks(5)
check(gridLookups > 0,
    "建構完成後才開始逐格掃描（實際 " .. gridLookups .. " 次，釘住跨 tick 建構）")

sandbox.ScanRadius = savedRadius23

print()
print("情境二十四：物品清理的分類總開關")

-- 總開關的用途是「不必把四個上限逐一改成 0 就能停用整套物品清理」。
-- 要守兩個方向：關閉時連超標也不動、重新開啟後恢復正常清理（不能因為關過就永久失效）。
-- 動物那個開關走的是同一套判定（AnimalScanner.runAnimalScan 開頭），但 harness 沒有動物的
-- mock（全檔零個動物情境），所以那邊只能靠實機驗證——這裡誠實留下缺口說明，不假裝有覆蓋
local savedChunk24 = sandbox.MaxFloorItemsPerType
local savedArea24 = sandbox.MaxFloorItemsPerTypeArea
sandbox.MaxFloorItemsPerType = 10
sandbox.MaxFloorItemsPerTypeArea = 2000
sandbox.ItemCleanupEnabled = false

for _ = 1, 30 do
    putOnFloor(99, 103, 0, makeItem("Base.Nut", "dumper"))
end
check(countFloor("Base.Nut") == 30, "起始：同一塊 30 件（區塊上限 10、總開關關閉）")

for _ = 1, 3 do
    nowMs = nowMs + 61000
    runTicks(3000)
end
check(countFloor("Base.Nut") == 30,
    "總開關關閉時，超標也完全不清（釘住總開關優先於上限）")

sandbox.ItemCleanupEnabled = true
local rounds24 = 0
for _ = 1, 10 do
    nowMs = nowMs + 61000
    runTicks(3000)
    rounds24 = rounds24 + 1
    if countFloor("Base.Nut") == 10 then
        break
    end
end
check(countFloor("Base.Nut") == 10,
    "重新開啟後恢復清理、清到上限 10（用了 " .. rounds24 .. " 輪；關過不會永久失效）")
sandbox.MaxFloorItemsPerType = savedChunk24
sandbox.MaxFloorItemsPerTypeArea = savedArea24

print()
print("情境二十五：單一熱點落盤失敗，不得牽連其他熱點，也不得重複寫出")

-- 落盤（auto_clean log ＋ 玩家通知）刻意**不重試**：真正該重試的寫檔失敗根本傳不到 Lua
-- （ZLogger.write 把 Exception 全 catch 掉只印 DebugLog，ZLogger.java:48-54），而對 Lua 層
-- 例外重放整張表會每 tick 拋一份堆疊（Event.trigger 逐次 catch 後照常註冊，
-- Event.java:52-59）並重複寫 log／重複通知玩家。設計改成「先從表移除、每個熱點各自 pcall、
-- 首個錯誤最後重拋」，要守的是三件事：
--   ① 壞掉的那一個熱點不會把其他熱點的稽核一起帶走
--   ② 例外仍然可見（不是靜默吞掉）
--   ③ 已寫出的熱點不會被重放（下一個 tick 不再出現第二行）
local savedChunk25 = sandbox.MaxFloorItemsPerType
local savedArea25 = sandbox.MaxFloorItemsPerTypeArea
sandbox.MaxFloorItemsPerType = 10
sandbox.MaxFloorItemsPerTypeArea = 2000
sandbox.ItemCleanupEnabled = true

-- 只讓「指定 fullType 的 auto_clean 那一行」拋錯，其餘 log 照常寫
local failFullType = nil
local realWriteLog = writeLog
function writeLog(logger, text)
    if failFullType and string.find(text, "auto_clean", 1, true)
        and string.find(text, failFullType, 1, true) then
        error("模擬落盤路徑的 Lua 例外")
    end
    return realWriteLog(logger, text)
end

local function countAutoClean(fullType)
    local n = 0
    for _, line in ipairs(logLines) do
        if string.find(line, "auto_clean", 1, true)
            and string.find(line, fullType, 1, true) then
            n = n + 1
        end
    end
    return n
end

local function countCleanedNotices(fullType, fromIndex)
    local n = 0
    for index = fromIndex + 1, #sentCommands do
        local sent = sentCommands[index]
        if sent.command == "cleaned" and sent.args and sent.args.detail == fullType then
            n = n + 1
        end
    end
    return n
end

-- 兩個熱點放在**不同區塊**才會是兩筆 cleanNotify（key 含區塊座標）。
-- 座標要落在玩家 (100,100) 於 ScanRadius 16 之下的區塊範圍（cx/cy 10..14，即格 80..119）：
-- 區塊 (10,14) 與 (12,14)。各 25 件、上限 10 ⇒ 各要刪 15 件。
-- 兩塊合計刪 30 件 > ITEMS_PER_TICK（16）⇒ 跨 tick，排空時一次落盤兩筆
for _ = 1, 25 do
    putOnFloor(81, 113, 0, makeItem("Base.ProbeBad", "dumper"))
    putOnFloor(97, 114, 0, makeItem("Base.ProbeGood", "dumper"))
end
check(countFloor("Base.ProbeBad") == 25 and countFloor("Base.ProbeGood") == 25,
    "起始：兩個不同區塊各 25 件（上限 10，各要刪 15 件）")

local sentBefore25 = #sentCommands
failFullType = "Base.ProbeBad"
nowMs = nowMs + 61000
runTicks(3000)   -- 警告輪
nowMs = nowMs + 61000
runTicks(3000)   -- 清理輪 → 排空 → 落盤（壞熱點拋錯，被逐項 pcall 攔下）

check(countFloor("Base.ProbeBad") == 10 and countFloor("Base.ProbeGood") == 10,
    "兩塊都已刪到上限（刪除在落盤之前，不可逆）")
check(countAutoClean("Base.ProbeBad") == 0,
    "壞掉的那個熱點沒有稽核行（它的 log 寫不出去）")
-- emitCleanEntry 內是「先寫稽核、後發通知」，讓部分成功落在最少害的位置：
-- 稽核優先於通知。順序若被對調，壞熱點會變成「玩家收到清理通知、稽核檔案卻沒有那一行」
check(countCleanedNotices("Base.ProbeBad", sentBefore25) == 0,
    "壞熱點也沒有發出玩家通知（釘住 emitCleanEntry 內先 log 後通知的順序；實際 "
        .. countCleanedNotices("Base.ProbeBad", sentBefore25) .. " 則）")
check(countAutoClean("Base.ProbeGood") == 1,
    "另一個熱點的稽核**照樣寫出**（釘住個別 pcall：少了它這行會一起消失，實際 "
        .. countAutoClean("Base.ProbeGood") .. " 行）")
check(countCleanedNotices("Base.ProbeGood", sentBefore25) == 1,
    "另一個熱點的玩家通知也照樣發出（實際 "
        .. countCleanedNotices("Base.ProbeGood", sentBefore25) .. " 則）")

-- 已寫出的熱點不得被重放。這需要**第二次落盤**才觀察得到：flush 只在刪除佇列排空那一刻
-- 被呼叫，光是空轉幾十輪並不會再進去（佇列空 ⇒ processDeleteQueue 開頭就 return），
-- 所以要另外製造一次爆發。第三個區塊 (13,14)、另一個 fullType：
-- 它排空時會再呼叫一次 flush，屆時若舊熱點還留在 cleanNotify 裡就會被重寫一行
failFullType = nil
for _ = 1, 25 do
    putOnFloor(105, 116, 0, makeItem("Base.ProbeTrigger", "dumper"))
end
local rounds25 = 0
for _ = 1, 20 do
    nowMs = nowMs + 61000
    runTicks(3000)
    rounds25 = rounds25 + 1
    if countAutoClean("Base.ProbeTrigger") > 0 then
        break
    end
end
check(countAutoClean("Base.ProbeTrigger") == 1,
    "第二次爆發確實落盤了（活性：沒有這條，下面的『沒重複』可能只是 flush 從未再被呼叫；"
        .. "用了 " .. rounds25 .. " 輪）")
check(countAutoClean("Base.ProbeGood") == 1,
    "第二次落盤沒有重寫第一批的熱點（釘住處理後即從表移除；實際 "
        .. countAutoClean("Base.ProbeGood") .. " 行）")
check(countCleanedNotices("Base.ProbeGood", sentBefore25) == 1,
    "玩家也沒有收到重複通知（實際 "
        .. countCleanedNotices("Base.ProbeGood", sentBefore25) .. " 則）")
-- **本輪最核心的設計決定就是這一條**：失敗的熱點也在處理前就被移除，所以它不會被重放。
-- 少了這條斷言，把 flushCleanNotify 改成「成功才移除、失敗留回表裡」（＝把重試語意從後門
-- 加回來）不會讓任何斷言轉紅：ProbeGood 成功後照樣被移除，而 ProbeBad 會在這次
-- ProbeTrigger 的 flush 被重放、且此時注入已關閉所以會成功寫出一行——沒有人在看它。
-- 這是移除重試後與舊設計唯一的行為差異，必須有斷言
check(countAutoClean("Base.ProbeBad") == 0,
    "失敗的熱點也沒有被重放（釘住「失敗項同樣不留回表裡」；實際 "
        .. countAutoClean("Base.ProbeBad") .. " 行）")
check(countCleanedNotices("Base.ProbeBad", sentBefore25) == 0,
    "失敗的熱點也沒有補發通知（實際 "
        .. countCleanedNotices("Base.ProbeBad", sentBefore25) .. " 則）")

writeLog = realWriteLog
sandbox.ItemCleanupEnabled = true
sandbox.MaxFloorItemsPerType = savedChunk25
sandbox.MaxFloorItemsPerTypeArea = savedArea25

print()
print("情境二十六：刪除爆發中途被停用，已刪除的部分仍要落盤")

-- 這是落盤的**第二個出口**（resetDisabledState），也是最初促成 flushCleanNotify 存在的
-- 那個問題：刪除在 removeFloorItem 回 true 那刻就不可逆，但稽核要等佇列排空才寫。管理員
-- 若在爆發進行中關掉 ItemCleanupEnabled，舊版會在 reset 裡直接丟掉 cleanNotify ⇒ 已經
-- 刪掉的物品完全沒有 auto_clean 紀錄。
-- 情境二十四測的是「關閉時不動手」（那時還沒有任何刪除），情境二十五走的是正常 queue-drain
-- 出口——兩者都不涵蓋這條路徑：把 resetDisabledState 裡的 flushCleanNotify() 刪掉，
-- 前面 174 條斷言全部照樣綠（實測過）。
local savedChunk26 = sandbox.MaxFloorItemsPerType
local savedArea26 = sandbox.MaxFloorItemsPerTypeArea
sandbox.MaxFloorItemsPerType = 10
sandbox.MaxFloorItemsPerTypeArea = 2000
sandbox.ItemCleanupEnabled = true

-- 區塊 (14,13)（x 112..119、y 104..111），在 ScanRadius 16 的 cx/cy 10..14 內。
-- 這一塊情境十五的 Base.Nails 也用過（它鋪 cx/cy 8..15 全部），但計數是 per-fullType，
-- 兩者不會交叉觸發——隔離靠的是專屬 fullType，不是區塊獨佔。130 件、上限 10 ⇒ 要刪 120 件，
-- 每 tick 只刪 ITEMS_PER_TICK（16）⇒ 必定跨 tick，中途才有窗口可以關開關
for _ = 1, 130 do
    putOnFloor(113, 105, 0, makeItem("Base.ProbeDisable", "dumper"))
end
check(countFloor("Base.ProbeDisable") == 130, "起始：同一塊 130 件（上限 10，要刪 120 件）")

nowMs = nowMs + 61000
runTicks(3000)   -- 警告輪
nowMs = nowMs + 61000
local mid26 = 130
for _ = 1, 3000 do
    runTicks(1)
    mid26 = countFloor("Base.ProbeDisable")
    if mid26 < 130 then
        break
    end
end
check(mid26 > 10 and mid26 < 130,
    "爆發進行中就停手（剩 " .. mid26 .. " 件，介於 130 與上限 10 之間）")
-- 活性：這一條證明後面的 auto_clean 是**停用轉場**寫的，不是正常排空寫的
check(countAutoClean("Base.ProbeDisable") == 0,
    "此刻還沒有任何稽核行（聚合要等佇列排空才寫，所以下面那行只能來自停用轉場）")

sandbox.ItemCleanupEnabled = false
runTicks(1)
check(countAutoClean("Base.ProbeDisable") == 1,
    "中途停用時把已刪除的部分落盤了（釘住 resetDisabledState 裡的 flushCleanNotify；實際 "
        .. countAutoClean("Base.ProbeDisable") .. " 行）")

-- 停用後不得再刪，也不得再寫第二行
for _ = 1, 3 do
    nowMs = nowMs + 61000
    runTicks(1000)
end
check(countFloor("Base.ProbeDisable") == mid26, "停用後一件都沒再刪")
check(countAutoClean("Base.ProbeDisable") == 1,
    "也沒有重複寫出（實際 " .. countAutoClean("Base.ProbeDisable") .. " 行）")

sandbox.ItemCleanupEnabled = true
sandbox.MaxFloorItemsPerType = savedChunk26
sandbox.MaxFloorItemsPerTypeArea = savedArea26

print()
do
print("情境二十七：章的欄位精簡與舊格式遷移")
-- 核心性質：同一小時同一人的章必須逐 byte 相同（CompressIdenticalItems 命中前提）。
local Stamp = MinidoracatCleaner
local savedSec27 = nowSec

-- ① 核心性質：同一小時內的兩次蓋章必須產生完全相同的值。
--    刻意讓兩次相差 61 秒——若時間取整退回分鐘精度，值就會不同、本條轉紅。
--    這是唯一真正防止迴歸的斷言，不可改成同一秒（同一秒下分鐘與小時精度都會通過）
nowSec = STAMP_HOUR
local itemA27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemA27, "ryan")
local valA27 = rawget(itemA27:getModData(), Stamp.KEY_TOUCH)
nowSec = STAMP_HOUR + 61
local itemB27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemB27, "ryan")
check(valA27 ~= nil and valA27 == rawget(itemB27:getModData(), Stamp.KEY_TOUCH),
    "同一小時內同一人的章逐 byte 相同（相差 61 秒；分鐘精度會轉紅）")

-- ② 活性：跨小時必須不同。少了這條，①有可能只是因為時間根本沒被寫進值裡
nowSec = STAMP_HOUR + 3601
local itemC27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemC27, "ryan")
check(rawget(itemC27:getModData(), Stamp.KEY_TOUCH) ~= valA27,
    "跨小時的章不同（活性：證明時間真的寫進值裡，不是常數）")

-- ③ 活性：不同操作者必須不同
nowSec = STAMP_HOUR
local itemD27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemD27, "dandankk")
check(rawget(itemD27:getModData(), Stamp.KEY_TOUCH) ~= valA27,
    "不同操作者的章不同（活性：證明名字真的寫進值裡）")

-- ④ 任一次操作要一次遷移**三個**舊 key。容器搬動本來只改 mover，但舊 dropper 若留著，
--    就會與已完整遷移的同型物品永久分裂；CHANGELOG「下次搬動自動換格式」也會變假話
local itemE27 = makeItem("Base.StampProbe")
itemE27._modData[Stamp.LEGACY_DROPPED] = "legacydropper"
itemE27._modData[Stamp.LEGACY_MOVED] = "olduser"
itemE27._modData[Stamp.LEGACY_MOVED_AT] = 1787400000
Stamp.stampMove(itemE27, "ryan")
check(rawget(itemE27:getModData(), Stamp.LEGACY_DROPPED) == nil
        and rawget(itemE27:getModData(), Stamp.LEGACY_MOVED) == nil
        and rawget(itemE27:getModData(), Stamp.LEGACY_MOVED_AT) == nil
        and rawget(itemE27:getModData(), Stamp.KEY_DROP) == "legacydropper",
    "搬動一次即遷移丟棄者＋操作者＋時間三個舊 key（dropper 已轉 MIC42_d）")

-- ⑤ round-trip：解析回來要拿得到名字與小時整點
local nameE27, atE27 = Stamp.readTouch(itemE27)
check(nameE27 == "ryan" and atE27 == STAMP_HOUR,
    "新格式 round-trip（實際 " .. tostring(nameE27) .. " / " .. tostring(atE27) .. "）")

-- ⑥ 舊存檔的章仍讀得到——換格式不能讓既有紀錄消失
local itemF27 = makeItem("Base.StampProbe")
itemF27._modData[Stamp.LEGACY_MOVED] = "olduser"
itemF27._modData[Stamp.LEGACY_MOVED_AT] = 1787400060
local nameF27, atF27 = Stamp.readTouch(itemF27)
check(nameF27 == "olduser" and atF27 == 1787400060,
    "0.3.0 舊 key 仍讀得到（沒再被碰過的物品不會憑空失去章）")

-- ⑦ 丟棄者章：舊 key 讀得到，蓋新章後改讀新 key 且舊 key 已刪
local itemG27 = makeLegacyItem("Base.StampProbe", "legacydropper")
check(Stamp.readDrop(itemG27) == "legacydropper", "丟棄者舊 key 仍讀得到")
Stamp.stampDrop(itemG27, "newdropper")
check(Stamp.readDrop(itemG27) == "newdropper"
        and rawget(itemG27:getModData(), Stamp.LEGACY_DROPPED) == nil,
    "蓋新丟棄者章後改讀新 key、舊 key 已刪")

-- ⑧ 名字裡的欄位分隔符必須在寫入點就被清掉，否則能偽造時間欄位、或讓解析取到錯的名字。
--    分隔符是 `,`：PZ 引擎層本來就拒收含它的 username（ServerWorldDatabase.java:769），
--    sanitizeName 是第二層，把它換成空白，於是 decode 找到的仍是真正的時間戳
local itemH27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemH27, "evil,9999999999")
local nameH27, atH27 = Stamp.readTouch(itemH27)
check(nameH27 ~= nil and nameH27:find(",", 1, true) == nil and atH27 == STAMP_HOUR,
    "名字裡的 , 被清掉，無法偽造時間欄位（解析出 " .. tostring(nameH27) .. " / " .. tostring(atH27) .. "）")
nowSec = savedSec27
end

do
local Stamp = MinidoracatCleaner
local savedSec27Edges = nowSec
nowSec = STAMP_HOUR

-- ⑨ 新 key 壞值不能遮蔽仍有效的舊 key（readDropFrom / touchValueFrom 的 fail-soft）
local itemI27 = makeLegacyItem("Base.StampProbe", "legacydropper")
itemI27._modData[Stamp.KEY_DROP] = ""
check(Stamp.readDrop(itemI27) == "legacydropper", "空 MIC42_d 不遮蔽仍有效的 legacy dropper")
local itemJ27 = makeItem("Base.StampProbe")
itemJ27._modData[Stamp.KEY_TOUCH] = ",123"
itemJ27._modData[Stamp.LEGACY_MOVED] = "oldmover"
itemJ27._modData[Stamp.LEGACY_MOVED_AT] = STAMP_HOUR + 60
Stamp.stampDrop(itemJ27, "dropper")
local nameJ27, atJ27 = Stamp.readTouch(itemJ27)
check(nameJ27 == "oldmover" and atJ27 == STAMP_HOUR
        and rawget(itemJ27._modData, Stamp.LEGACY_MOVED) == nil,
    "壞 MIC42_t 不遮蔽 legacy mover；下一次操作保留舊章、取整並完成遷移")

-- ⑩ writeTouch 缺 at 必須 fail-closed，不得用 client 本端時鐘鑄造與 server 不同的章
local itemK27 = makeItem("Base.StampProbe")
Stamp.stampMove(itemK27, "server")
local beforeK27 = rawget(itemK27._modData, Stamp.KEY_TOUCH)
check(Stamp.writeTouch(itemK27, "client", nil) == nil
        and rawget(itemK27._modData, Stamp.KEY_TOUCH) == beforeK27,
    "writeTouch 缺 at 直接不寫，保留 server 原章（不從 client 時鐘補值）")

-- ⑪ 遷移路徑也必須消毒 legacy 名字。0.3.0 寫入的章沒有本版的分隔符保證（手改存檔、
--    異版 client 都可能留下含 `,` 的名字）；touchValueFrom 若直接串接，decode 會在
--    第一個分隔符切斷 → 名字截成 `a`、tonumber("b,<hour>") 得 nil 而時間永久掉失。
--    這條在 touchValueFrom 少掉 sanitizeName 時轉紅。
local itemL27 = makeItem("Base.StampProbe")
itemL27._modData[Stamp.LEGACY_MOVED] = "a,b"
itemL27._modData[Stamp.LEGACY_MOVED_AT] = STAMP_HOUR
Stamp.stampDrop(itemL27, "dropper")
local nameL27, atL27 = Stamp.readTouch(itemL27)
check(nameL27 == "a b" and atL27 == STAMP_HOUR,
    "遷移時 legacy 名字也過 sanitizeName（實際 " .. tostring(nameL27) .. " / " .. tostring(atL27) .. "）")

nowSec = savedSec27Edges
end

print()
do
local Stamp = MinidoracatCleaner
print("情境二十八：分桶呼叫點讀新 key（isHighTolerance）")
-- review 抓到的覆蓋空白（實測確認）：把 isHighTolerance 改回只讀 LEGACY_DROPPED，
-- 原本 27 個情境全綠——因為 fixture 全寫舊 key。fixture 已改寫新 key（情境一的整合
-- 路徑現在跑新格式），這裡再對呼叫點語意做直接斷言：四種輸入各釘一條。
local hiSet28 = Stamp.getHighToleranceMatcher()
check(Stamp.isHighTolerance(hiSet28, makeItem("Base.BucketProbe", "ryan"), "Base.BucketProbe", true) == false,
    "新 key（MIC42_d）有章 → 一般桶（變異「改回只讀舊 key」時本條轉紅）")
check(Stamp.isHighTolerance(hiSet28, makeLegacyItem("Base.BucketProbe", "ryan"), "Base.BucketProbe", true) == false,
    "舊 key（lastDroppedBy）有章 → 一般桶（0.3.0 存檔相容）")
check(Stamp.isHighTolerance(hiSet28, makeItem("Base.BucketProbe", nil), "Base.BucketProbe", true) == true,
    "無章 → 高容忍桶")
check(Stamp.isHighTolerance(hiSet28, makeItem("Base.BucketProbe", "ryan"), "Base.BucketProbe", false) == false,
    "追蹤關閉 → fail-closed：不看章一律一般桶")
end

print()
do
local Stamp = MinidoracatCleaner
local savedSec29 = nowSec
print("情境二十九：touch 指令的覆蓋偵測與 ack（Commands 呼叫點）")
-- Commands.lua touchItems 的 readTouch 呼叫點先前零覆蓋（review Important 1）。
-- 流程：tester 先蓋 → rival 覆蓋 → 斷言 touch_overwrite log 與 touchAck payload。
-- 節流 key 是 command:username（Commands.lua:190），兩位玩家不互擋。
local rivalInv29 = makeContainer("player")
local rival29 = {
    getX = function() return playerX end,
    getY = function() return playerY end,
    getZ = function() return playerZ end,
    getUsername = function() return "rival" end,
    getOnlineID = function() return 2 end,
    getCurrentSquare = function() return getOrMakeSquare(100, 100, 0) end,
    getInventory = function() return rivalInv29 end,
    isEquipped = function() return false end,
    isAttachedItem = function() return false end,
}
local shelf29 = makeContainer("furniture")
putFurniture(100, 100, 0, shelf29)
local probe29 = shelf29:add(makeItem("Base.TouchProbe"))
nowSec = STAMP_HOUR
local logBase29 = #logLines
local sentBase29 = #sentCommands

for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "touch", player, { ids = { probe29:getID() } })
end
local n29, at29 = Stamp.readTouch(probe29)
check(n29 == "tester" and at29 == STAMP_HOUR, "tester 蓋章成功且時間為整點（實際 "
    .. tostring(n29) .. " / " .. tostring(at29) .. "）")
local function countOverwriteSince29(base)
    local n = 0
    for i = base + 1, #logLines do
        if logLines[i]:find("touch_overwrite", 1, true) then n = n + 1 end
    end
    return n
end
check(countOverwriteSince29(logBase29) == 0, "首次蓋章（無前手）不寫 touch_overwrite")

nowMs = nowMs + 1100   -- 過 touch:rival 自己的節流窗（不同 key 本不互擋，保險起見仍推進）
for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "touch", rival29, { ids = { probe29:getID() } })
end
local n29b = Stamp.readTouch(probe29)
check(n29b == "rival", "rival 覆蓋成功（變異「readTouch 回 nil」或「改讀舊 key」時本條或下一條轉紅）")
check(countOverwriteSince29(logBase29) == 1, "覆蓋他人章寫出一行 touch_overwrite（洗章偵測的第二份證據）")
local sawOverwriteDetail29 = false
for i = logBase29 + 1, #logLines do
    if logLines[i]:find("overwritten=1", 1, true) and logLines[i]:find("batch=1", 1, true) then
        sawOverwriteDetail29 = true
    end
end
check(sawOverwriteDetail29, "touch_overwrite 的 detail 帶 overwritten=1 batch=1")
local ack29 = 0
local ackAtOk29 = true
for i = sentBase29 + 1, #sentCommands do
    local c = sentCommands[i]
    if c.command == "touchAck" then
        ack29 = ack29 + 1
        if c.args.at ~= STAMP_HOUR then ackAtOk29 = false end
    end
end
check(ack29 >= 2 and ackAtOk29, "兩次 touch 各推送 touchAck 且 at 是 server 的整點值（實際 "
    .. ack29 .. " 則）")
nowSec = savedSec29
end

print()
do
local Stamp = MinidoracatCleaner
local savedSec30 = nowSec
print("情境三十：章的 key 插入順序一致性（壓縮命中前提）")
-- modData 序列化直接迭代 KahluaTableImpl 的 LinkedHashMap（KahluaTableImpl.java:205-231），
-- 插入順序決定 byte 序列；CompressIdenticalItems 逐 byte 比對。rewriteStamps 的契約是
-- 「先全刪、再按 drop→touch 固定順序重插」，於是**不論操作歷史**最終順序一致。
-- harness 的 modData 是標準 Lua table、看不到順序，但 LinkedHashMap 的最終順序由
-- rawset 呼叫序完全決定（rawset(k,nil)=remove、rawset(k,v)=put）——所以攔截全域 rawset
-- 記錄呼叫序，斷言呼叫序即斷言 LinkedHashMap 的最終插入序。
nowSec = STAMP_HOUR
local itemA30 = makeItem("Base.OrderProbe")   -- 歷史 A：先被搬（touch）、後被丟（drop）
local itemB30 = makeItem("Base.OrderProbe")   -- 歷史 B：先被丟（drop）、後被搬（touch）
local logA30, logB30 = {}, {}
local realRawset30 = rawset
rawset = function(t, k, v)
    local entry = (v == nil and "-" or "+") .. tostring(k)
    if t == itemA30._modData then logA30[#logA30 + 1] = entry
    elseif t == itemB30._modData then logB30[#logB30 + 1] = entry end
    return realRawset30(t, k, v)
end
Stamp.stampMove(itemA30, "ryan")
Stamp.stampDrop(itemA30, "ryan")
Stamp.stampDrop(itemB30, "ryan")
Stamp.stampMove(itemB30, "ryan")
rawset = realRawset30
local function finalRewrite30(log)
    -- 每次 rewriteStamps 的完整操作序固定為 5 次 remove＋最多 2 次 put。只看 `+` 不夠：
    -- LinkedHashMap 對既有 key 的 put **不改插入序**，所以「不先刪、只照 d→t put」時
    -- +rawset 記錄照樣是 d,t，但物品 A 的真實順序仍是 t,d（R2 review 抓到的假綠）。
    if #log < 7 then return table.concat(log, ",") end
    local out = {}
    for i = #log - 6, #log do out[#out + 1] = log[i] end
    return table.concat(out, ",")
end
local expected30 = "-MIC42_d,-MIC42_t,-MIC42_lastDroppedBy,-MIC42_lastMovedBy,"
    .. "-MIC42_lastMovedAt,+MIC42_d,+MIC42_t"
check(#logA30 > 0 and #logB30 > 0, "活性：兩件物品的 rawset 都有被攔截記錄")
check(finalRewrite30(logA30) == finalRewrite30(logB30),
    "兩種操作歷史的最終 rewrite 序相同（實際 A=" .. finalRewrite30(logA30)
    .. " B=" .. finalRewrite30(logB30) .. "）")
check(finalRewrite30(logA30) == expected30,
    "每次都先刪新舊五 key，再固定 drop→touch 重插（反序／不先刪任一變異皆轉紅）")
check(rawget(itemA30._modData, "MIC42_t") == rawget(itemB30._modData, "MIC42_t")
        and rawget(itemA30._modData, "MIC42_d") == rawget(itemB30._modData, "MIC42_d"),
    "兩種歷史的最終 key 值也完全相同（同人同小時 → 可與彼此壓縮）")
nowSec = savedSec30
end

print()
print("情境三十一：AnimalGroupList 的 * / all 語意")
do
    -- 動物定義用檔頭的全域 mock（ANIMAL_GROUPS：rattus→rat、hen→chicken、doe→deer、sow→pig）。
    -- 刻意不在這裡重設 AnimalDefinitions：那會蓋掉 AnimalScanner 也在用的同一份表，
    -- 而情境三十二要靠它把 sow 認成 pig
    local savedList = sandbox.AnimalGroupList

    sandbox.AnimalGroupList = ""
    local defSet = MinidoracatCleaner.getAnimalGroupSet()
    check(defSet.rat == true and defSet.mouse == true and defSet.rabbit == true and defSet.chicken == true,
        "留空 → 預設四害獸都在 set 裡")
    check(defSet.deer == nil and defSet.pig == nil and defSet._allowAll == nil,
        "留空 → 不是 all，也不含鹿／豬")

    sandbox.AnimalGroupList = "all"
    local allSet = MinidoracatCleaner.getAnimalGroupSet()
    check(allSet._allowAll == true, "all → _allowAll sentinel")
    check(allSet.rat == nil and allSet.deer == nil,
        "all 模式不逐一列 group key（scanner 看 sentinel）")

    sandbox.AnimalGroupList = "*"
    check(MinidoracatCleaner.getAnimalGroupSet()._allowAll == true, "* 等同 all")

    sandbox.AnimalGroupList = "ALL"
    check(MinidoracatCleaner.getAnimalGroupSet()._allowAll == true, "ALL 不分大小寫")

    sandbox.AnimalGroupList = "all,rat"
    check(MinidoracatCleaner.getAnimalGroupSet()._allowAll == true,
        "清單裡只要出現 all／* 就整份當全部（不必手列其餘）")

    sandbox.AnimalGroupList = "deer,rat"
    local mix = MinidoracatCleaner.getAnimalGroupSet()
    check(mix.deer == true and mix.rat == true, "明示清單解析 deer+rat")
    check(mix._allowAll == nil and mix.chicken == nil and mix.pig == nil,
        "明示清單不是 all，也不帶預設雞／豬")

    -- scanner 端的判定不在這裡驗——測試自己複製一份 `set._allowAll or set[group]` 是套套
    -- 邏輯，把 AnimalScanner 那行變異回舊版也不會轉紅（review 實測）。真實消費端由
    -- 情境三十二驅動 runAnimalScan 覆蓋。

    sandbox.AnimalGroupList = savedList
end
print()
print("情境三十二：AnimalScanner 的真實掃描（* 生效、remove 分幀、NaN 跳過）")
do
local C = MinidoracatCleaner.CONSTANTS
-- 不宣告 savedXxx local（main chunk 的 200 locals 額度已滿）：檔頭的 SandboxVars 存根
-- 本來就沒有任何動物選項（走 DEFAULTS），所以收尾直接設回 nil 就是還原

-- seedPigs／countEvent／livePigs／resetWarned 已提升為共用全域（見 runTicks 之後那一段）：
-- 情境三十四需要同一組工具，而 main chunk 的 local 額度已滿

sandbox.AnimalCleanupEnabled = true
sandbox.MaxAnimalsPerGroup = 10
sandbox.MaxZoneAnimalsPerGroup = 0
-- 掃描間隔 0：本情境的標的是「清除怎麼攤平」，不是「多久掃一次」
sandbox.AnimalScanIntervalSeconds = 0

-- ① 明示清單沒有 pig ⇒ 一隻都不該碰。這條同時是 ② 的對照組：證明 ② 的清理確實來自 `*`
sandbox.AnimalGroupList = "rat"
seedAnimals({ { atype = "sow", count = 30 } })
runTicks(12)
check(#ANIMAL_REMOVED == 0,
    "明示清單未列 pig ⇒ 30 隻豬一隻都沒被清（實際 " .. #ANIMAL_REMOVED .. "）")

-- ② `*` ⇒ pig 進入清理。**這條釘住 AnimalScanner 的 sentinel 消費點**：all 模式下
--    allowedGroups 只有 _allowAll、不含 pig key，所以把判定變異回舊版 allowedGroups[group]
--    會讓清理數變 0 而轉紅——正是情境三十一的複製品斷言擋不住的那個回歸
sandbox.AnimalGroupList = "*"
resetAnimalWarned()
seedAnimals({ { atype = "sow", count = 30 } })
local cleanBefore32 = countLogEvent("animal_clean")
local perTick32 = {}
for _ = 1, 14 do
    local before = #ANIMAL_REMOVED
    runTicks(1)
    perTick32[#perTick32 + 1] = #ANIMAL_REMOVED - before
end
check(#ANIMAL_REMOVED == C.ANIMALS_PER_ROUND,
    "* 讓 pig 進清理，總量等於每輪額度 " .. C.ANIMALS_PER_ROUND
        .. "（實際 " .. #ANIMAL_REMOVED .. "）")
check(liveAnimals() == 30 - C.ANIMALS_PER_ROUND,
    "剩餘等於散養上限 10（實際 " .. liveAnimals() .. "）")
local peak32 = 0
for _, n in ipairs(perTick32) do
    if n > peak32 then
        peak32 = n
    end
end
check(peak32 > 0, "活性：真的有刪（沒有這條，下面的上限斷言可能只是空轉）")
check(peak32 <= C.ANIMALS_PER_TICK,
    "單 tick remove 峰值 " .. peak32 .. " ≤ 上限 " .. C.ANIMALS_PER_TICK
        .. "（舊版是單 tick 直接刪滿 " .. C.ANIMALS_PER_ROUND .. "）")
check(countLogEvent("animal_clean") - cleanBefore32 == 1,
    "跨多個 tick 仍只寫一行 animal_clean（分幀沒有破壞逐 bucket 聚合）")

-- ③ 座標 NaN 的動物必須跳過並留診斷。掃描當時座標仍正常——NaN 會讓 chebyshevDistance
--    回 NaN 而根本進不了 bucket，所以只有「計畫排入後才壞掉」這個形態測得到，而它正是
--    實機的形態（動物狀態在幀之間變壞）。
--    數量刻意用 20 而非 30：30 隻對上限 10 會觸發 ANIMAL_EMERGENCY_MULTIPLIER（>2 倍）
--    的緊急加速而跳過警告確認，第一輪就排入，下面「第二輪才排入」的前提就不成立了
sandbox.AnimalGroupList = "*"
resetAnimalWarned()
seedAnimals({ { atype = "sow", count = 20 } })
local excess32 = 20 - 10
local nanBefore32 = countLogEvent("animal_nan")
runTicks(1)
check(#ANIMAL_REMOVED == 0, "前提：第一輪只警告、不刪")
runTicks(1)
check(#ANIMAL_REMOVED == 0,
    "前提：計畫已排入，但本 tick 還沒開始刪（onTick 先消化再掃描，排入落在尾端）")
ANIMAL_ROSTER[1]._opts.x = 0 / 0
-- 第二隻只讓 z 壞掉：這條釘住「三軸都要查」——只擋 x／y 的版本會照樣把它 remove
ANIMAL_ROSTER[2]._opts.z = 0 / 0
runTicks(14)
check(ANIMAL_ROSTER[1].isGone() == false, "x 座標 NaN 的動物沒有被 remove")
check(ANIMAL_ROSTER[2].isGone() == false, "只有 z 座標 NaN 的動物也沒有被 remove")
check(countLogEvent("animal_nan") - nanBefore32 == 1,
    "兩隻都記在同一行 animal_nan（聚合，不是逐隻寫）")
ANIMAL_NAN_LINE = nil
for i = #logLines, 1, -1 do
    if logLines[i]:find("[animal_nan]", 1, true) then
        ANIMAL_NAN_LINE = logLines[i]
        break
    end
end
check(ANIMAL_NAN_LINE ~= nil and ANIMAL_NAN_LINE:find("skipped=2", 1, true) ~= nil,
    "同兩隻 NaN 跨多個 recount tick 仍各只計一次（nanSeen 去重，實際 skipped=2）")
check(#ANIMAL_REMOVED == excess32,
    "NaN 跳過不佔額度，照樣刪滿超額的 " .. excess32 .. " 隻（實際 " .. #ANIMAL_REMOVED .. "）")
check(liveAnimals() == 20 - excess32,
    "正常座標的動物沒被誤殺、且剛好收在上限 10（x == x 恆真；剩餘 " .. liveAnimals() .. "）")

-- 刪到一半從沙盒改清單，舊計畫不可繼續刪；兩個範圍分開測。
for _, change in ipairs({ "AnimalGroupList", "AnimalLimitOverrides", "AnimalGlobalLimitOverrides" }) do
    local global = change == "AnimalGlobalLimitOverrides"
    sandbox.MaxAnimalsPerGroup = global and 0 or 10
    sandbox.MaxGlobalAnimalsPerGroup = global and 10 or 0
    sandbox.AnimalGroupList = "*"
    resetAnimalWarned()
    seedAnimals({ { atype = "sow", count = 30 } })
    runTicks(3)
    local removed = #ANIMAL_REMOVED
    sandbox[change] = change == "AnimalGroupList" and "rat" or "pig=0"
    runTicks(5)
    check(removed > 0 and removed < C.ANIMALS_PER_ROUND and #ANIMAL_REMOVED == removed,
        "清單變更後停止舊移除計畫：" .. change)
    sandbox[change] = nil
end
-- 改成另一個正數上限也要停手；移出清單再放回時舊警告作廢，下一輪先重新警告、不直接排入移除。
-- 20 隻對上限 10 不到緊急倍數：第 1 輪警告、第 2 輪排入、第 3 輪起每 tick 刪 ANIMALS_PER_TICK。
for _, key in ipairs({ "AnimalLimitOverrides", "AnimalGlobalLimitOverrides" }) do
    local global = key == "AnimalGlobalLimitOverrides"
    sandbox.MaxAnimalsPerGroup = global and 0 or 10
    sandbox.MaxGlobalAnimalsPerGroup = global and 10 or 0
    sandbox.AnimalGroupList = "*"
    resetAnimalWarned()
    seedAnimals({ { atype = "sow", count = 20 } })
    runTicks(3)
    local removed = #ANIMAL_REMOVED
    sandbox[key] = "pig=15"
    runTicks(1)
    check(removed > 0 and #ANIMAL_REMOVED == removed, "改成另一個正數上限後停止舊移除計畫：" .. key)
    sandbox[key] = nil
    resetAnimalWarned()
    seedAnimals({ { atype = "sow", count = 20 } })
    runTicks(3)
    removed = #ANIMAL_REMOVED
    -- 取消那一 tick 不掃描（實機掃描間隔遠大於 tick）：清單在下次掃描前就改回，
    -- 舊警告只能靠取消時清掉，不能靠掃描回收
    sandbox.AnimalGroupList = "rat"
    sandbox.AnimalScanIntervalSeconds = 1e9
    runTicks(1)
    sandbox.AnimalScanIntervalSeconds = 0
    sandbox.AnimalGroupList = "*"
    local warnBefore = countAnimalWarn()
    runTicks(2)
    check(removed > 0 and #ANIMAL_REMOVED == removed and countAnimalWarn() == warnBefore + 1,
        "移出清單再放回：舊警告作廢，先重新警告不直接移除：" .. key)
    -- 上面第 2 tick 剛排入、還沒刪的 job：這時改上限，取消的 job 沒被嘗試，不可寫成「重數後全數受保護」
    local overBefore = countLogEvent("animal_protected_over")
    sandbox[key] = "pig=15"
    runTicks(1)
    check(#ANIMAL_REMOVED == removed and countLogEvent("animal_protected_over") == overBefore,
        "排入後未刪即改上限：取消且不記 animal_protected_over：" .. key)
    sandbox[key] = nil
end
sandbox.MaxAnimalsPerGroup = 10
sandbox.MaxGlobalAnimalsPerGroup = 0

-- ④ 清理進行中關掉總開關：立刻停手，且已刪除的部分仍要落盤（物品側 0.3.0 修過同型問題）
sandbox.AnimalGroupList = "*"
resetAnimalWarned()
seedAnimals({ { atype = "sow", count = 30 } })
local cleanBefore32d = countLogEvent("animal_clean")
runTicks(3)
local partial32 = #ANIMAL_REMOVED
check(partial32 > 0 and partial32 < C.ANIMALS_PER_ROUND,
    "前提：刪了一部分但還沒刪完（實際 " .. partial32 .. "）")
check(countLogEvent("animal_clean") - cleanBefore32d == 0,
    "前提：此刻還沒落盤（聚合要等計畫做完，所以下面那行只能來自停用轉場）")
sandbox.AnimalCleanupEnabled = false
runTicks(5)
check(#ANIMAL_REMOVED == partial32,
    "關掉開關後一隻都沒再刪（實際 " .. #ANIMAL_REMOVED .. "）")
check(countLogEvent("animal_clean") - cleanBefore32d == 1,
    "已刪除的部分仍落盤，且沒有重複寫出")

-- ⑤ scanner 只治理散養：zone 類（這裡用「屬於雞舍」觸發）動物完全不進 per-player
--    候選，即使散養側超標也一隻不動。圈養的清除已搬到 AnimalBreeding 的農場治理
--    （設計評審 A2），這裡沒有圈地 fixture ⇒ 農場治理也不會動它們。
-- ④ 刻意把總開關關掉了，這裡要先開回來——否則 onTick 直接 return，連 resetWarned 都不會
-- 清到任何東西，下面的斷言會全部因為「一隻都沒清」而紅
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.MaxZoneAnimalsPerGroup = 10
resetAnimalWarned()
ANIMAL_ROSTER = {}
for i = 1, 15 do
    ANIMAL_ROSTER[i] = makeTestAnimal({ id = 6000 + i, atype = "sow", x = 100, y = 100 })
end
for i = 16, 30 do
    -- getHutch 非 nil ⇒ classifyAnimal 回 "zone"（圈地外雞舍：不歸 scanner、也沒有農場）
    ANIMAL_ROSTER[i] = makeTestAnimal({ id = 6000 + i, atype = "sow", x = 100, y = 100, hutch = {} })
end
ANIMAL_REMOVED = {}
runTicks(14)
-- 全域而非 local：main chunk 已達 Lua 的 200 locals 硬上限（檔頭 STAMP_HOUR 同註）
ANIMAL_CLEAN_LINE = nil
for i = #logLines, 1, -1 do
    if logLines[i]:find("[animal_clean]", 1, true) then
        ANIMAL_CLEAN_LINE = logLines[i]
        break
    end
end
check(#ANIMAL_REMOVED == 5,
    "散養超 5 ＋ 雞舍 15 隻 ⇒ 只刪散養超額的 5 隻（實際 " .. #ANIMAL_REMOVED .. "）")
HUTCH_ALIVE_32 = 0
for i = 16, 30 do
    if not ANIMAL_ROSTER[i].isGone() then
        HUTCH_ALIVE_32 = HUTCH_ALIVE_32 + 1
    end
end
check(HUTCH_ALIVE_32 == 15,
    "雞舍動物一隻不動（scanner 跳過 zone 類；實際存活 " .. HUTCH_ALIVE_32 .. "）")
check(ANIMAL_CLEAN_LINE ~= nil and ANIMAL_CLEAN_LINE:find("scope=stray", 1, true) ~= nil
        and ANIMAL_CLEAN_LINE:find("zoned=0", 1, true) ~= nil,
    "log 的 scope=stray、zoned=0（scanner 不再有圈養維度）")

ANIMAL_ROSTER = nil
sandbox.AnimalGroupList = nil
sandbox.MaxAnimalsPerGroup = nil
sandbox.MaxZoneAnimalsPerGroup = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.AnimalCleanupEnabled = nil
end

print()
print("情境三十三：server 端 drop 路徑真的寫新章格式")
do
-- installDropHooks 掛在 OnGameStart，而它才註冊 OnProcessTransaction——兩段都要驅動
for _, fn in ipairs(GAME_START_HANDLERS) do
    fn()
end
check(#TRANSACTION_HANDLERS > 0,
    "前提：drop hook 已安裝並註冊 OnProcessTransaction（安裝階段 nil-deref 會讓這條轉紅）")
local savedSec33 = nowSec
-- 刻意用非整點：驗證寫入端有取整，而不是原樣落地
nowSec = STAMP_HOUR + 1234
local item33 = makeItem("Base.StampProbe")
for _, fn in ipairs(TRANSACTION_HANDLERS) do
    fn("dropOnFloor", player, item33, nil, nil, { square = getOrMakeSquare(100, 100, 0) })
end
check(MinidoracatCleaner.readDrop(item33) == "tester",
    "drop 路徑蓋上丟棄者章（釘住 DropStamp 的 stampDrop 呼叫點）")
local mover33, at33 = MinidoracatCleaner.readTouch(item33)
check(mover33 == "tester" and at33 == STAMP_HOUR,
    "同一次 drop 也蓋操作者章、且取整到小時（實際 " .. tostring(mover33)
        .. " / " .. tostring(at33) .. "）")
check(rawget(item33._modData, MinidoracatCleaner.LEGACY_DROPPED) == nil
        and rawget(item33._modData, MinidoracatCleaner.LEGACY_MOVED) == nil
        and rawget(item33._modData, MinidoracatCleaner.LEGACY_MOVED_AT) == nil,
    "drop 路徑寫的是新 key，沒留任何 0.3.0 舊 key")
nowSec = savedSec33
end

print()
print("情境三十四：多個 bucket ＝ 多個 job")
do
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.MaxAnimalsPerGroup = 10
sandbox.MaxZoneAnimalsPerGroup = 0
sandbox.AnimalScanIntervalSeconds = 0

-- ① 兩個群組各超標 ⇒ 兩個 bucket ⇒ 兩個 job。
--    這是 Kahlua 上「就地把消化完的槽設 nil ⇒ #removalQueue 回 0 ⇒ 第二個以後的 job
--    整表被丟棄」的最小反例形態，也是「額度跨 job 分配」與「每個 job 各一行 log」的
--    唯一可執行覆蓋——情境三十二全部只有一個 job（單玩家＋單群組），碰不到這條路徑。
seedAnimals({ { atype = "sow", count = 15 }, { atype = "hen", count = 15 } })
resetAnimalWarned()
ANIMAL_REMOVED = {}
CLEAN_BEFORE = countLogEvent("animal_clean")
runTicks(24)
check(#ANIMAL_REMOVED == 10,
    "兩群各超 5 ⇒ 共刪 10 隻（實際 " .. #ANIMAL_REMOVED .. "）")
check(liveAnimals("sow") == 10 and liveAnimals("hen") == 10,
    "兩群都收在上限 10（實際 sow=" .. liveAnimals("sow") .. " hen=" .. liveAnimals("hen") .. "）")
check(countLogEvent("animal_clean") - CLEAN_BEFORE == 2,
    "兩個 job 各寫一行 animal_clean（只寫一行＝第二個 job 被丟掉了）")

-- chicken 用完整輪額度，pig 的舊警告不能在改限後直接放行。
sandbox.MaxAnimalsPerGroup = 30
resetAnimalWarned()
seedAnimals({ { atype = "hen", count = 50 }, { atype = "sow", count = 35 } })
runTicks(3)
local beforeChange = countLogEvent("warn")
sandbox.AnimalLimitOverrides = "pig=25"
for _ = 1, MinidoracatCleaner.CONSTANTS.ANIMALS_PER_ROUND do
    if liveAnimals("hen") == 30 then break end
    runTicks(1)
end
runTicks(1)
check(liveAnimals("hen") == 30 and liveAnimals("sow") == 35 and countLogEvent("warn") == beforeChange + 1,
    "上一組用完額度：下一組改限後先重新警告，不沿用舊上限")
runTicks(6)
check(liveAnimals("sow") == 25, "新上限已警告且仍超量才移除")
sandbox.AnimalLimitOverrides = nil
sandbox.MaxAnimalsPerGroup = 10

-- 剛清到上限、下一次掃描前又超標：要重新警告，不沿用上一次的警告直接清
-- 掃描間隔要大於 0：間隔 0 時清完那一 tick 就會接著掃描，看到已回上限而撤銷，測不到
sandbox.AnimalScanIntervalSeconds = 60
seedAnimals({ { atype = "sow", count = 15 } })
resetAnimalWarned()
STRAY_ROUNDS = {}
for round = 1, 3 do
    beforeChange = countLogEvent("warn")
    nowMs = nowMs + 60001
    runTicks(5)
    STRAY_ROUNDS[round] = (countLogEvent("warn") - beforeChange) .. ":" .. liveAnimals("sow")
    nowMs = nowMs + 60001
    runTicks(5)
    STRAY_ROUNDS[round] = STRAY_ROUNDS[round] .. ">" .. liveAnimals("sow")
    for i = 1, 5 do
        ANIMAL_ROSTER[#ANIMAL_ROSTER + 1] = makeTestAnimal({ id = 9500 + round * 10 + i, atype = "sow", x = 100, y = 100 })
    end
end
STRAY_ROUNDS = table.concat(STRAY_ROUNDS, " ")
check(STRAY_ROUNDS == "1:15>10 1:15>10 1:15>10",
    "清到上限後馬上又超標：每次都先警告、下一輪才清（實際 " .. STRAY_ROUNDS .. "）")
sandbox.AnimalScanIntervalSeconds = 0

-- ② 總超額大於每輪額度：先排序的 job 吃光額度，後面的 job 根本沒被嘗試。
--    那些 job 不得寫 animal_protected_over——該事件的語意是「候選重驗全數失效」，
--    把「額度用完」記成那樣會讓正式服排障往保護判定的方向找。
--    **必須鎖成單輪掃描**：掃描間隔 0 的話佇列一排空就會立刻重掃、重設額度再刪一輪，
--    「每輪 20」的斷言會變成「20 × 輪數」。這裡把間隔拉長，並靠 30 隻對上限 10
--    （> ANIMAL_EMERGENCY_MULTIPLIER × 10）的緊急加速在第一次掃描就直接確認。
sandbox.AnimalScanIntervalSeconds = 3600
seedAnimals({ { atype = "sow", count = 30 }, { atype = "hen", count = 30 } })
resetAnimalWarned()
-- resetAnimalWarned 那一 tick 也會掃描並更新 lastScanAt，所以要把時鐘推過間隔
nowMs = nowMs + 3600 * 1000 + 1
ANIMAL_REMOVED = {}
CLEAN_BEFORE = countLogEvent("animal_clean")
PROT_BEFORE = countLogEvent("animal_protected_over")
runTicks(30)
check(#ANIMAL_REMOVED == MinidoracatCleaner.CONSTANTS.ANIMALS_PER_ROUND,
    "總量收在每輪額度 " .. MinidoracatCleaner.CONSTANTS.ANIMALS_PER_ROUND
        .. "（實際 " .. #ANIMAL_REMOVED .. "）")
-- 失敗時把整段動物 log 印出來：這條斷言的價值在於「哪個 job、什麼順序」，光看數字查不出
if countLogEvent("animal_protected_over") - PROT_BEFORE ~= 0 then
    for i = 1, #logLines do
        if logLines[i]:find("[animal_", 1, true) then
            print("        LOG " .. i .. ": " .. logLines[i])
        end
    end
end
check(countLogEvent("animal_protected_over") - PROT_BEFORE == 0,
    "額度用盡而未被嘗試的 job 不寫 animal_protected_over（實際多了 "
        .. (countLogEvent("animal_protected_over") - PROT_BEFORE) .. " 行）")
check(countLogEvent("animal_clean") - CLEAN_BEFORE == 1,
    "只有真的刪了東西的那個 job 寫 animal_clean")

ANIMAL_ROSTER = nil
sandbox.AnimalGroupList = nil
sandbox.MaxAnimalsPerGroup = nil
sandbox.MaxZoneAnimalsPerGroup = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.AnimalCleanupEnabled = nil
end

print()
print("情境三十五：client 端 touchAck 走同一套章格式")
do
-- 延後 require：Client.lua 也註冊 OnGameStart（installTouchReporters），而情境三十三
-- 已經把 GAME_START_HANDLERS 跑完了，所以它不會被觸發——那條路徑要 client-only 的
-- vanilla class（ISInventoryTransferAction／ISGrabItemAction），不是本情境的標的。
-- 本情境釘的是持久化契約的 client 半邊：ack 進來時寫的是不是新章格式。
require "MinidoracatCleaner_Client"
check(#SERVER_COMMAND_HANDLERS > 0,
    "前提：client 的 OnServerCommand handler 已註冊（載入失敗會讓這條轉紅）")
-- 全域而非 local：main chunk 已達 Lua 的 200 locals 硬上限（檔頭 STAMP_HOUR 同註）
ACK_SAVED_SEC = nowSec
nowSec = STAMP_HOUR + 777
ACK_SHELF = makeContainer("furniture")

putFurniture(100, 100, 0, ACK_SHELF)
ACK_ITEM = ACK_SHELF:add(makeItem("Base.AckProbe"))
for _, fn in ipairs(SERVER_COMMAND_HANDLERS) do
    fn("MinidoracatCleaner", "touchAck", { ids = { ACK_ITEM:getID() }, name = "tester", at = STAMP_HOUR })
end
ACK_MOVER, ACK_AT = MinidoracatCleaner.readTouch(ACK_ITEM)
check(ACK_MOVER == "tester" and ACK_AT == STAMP_HOUR,
    "client 收到 ack 後寫入新章格式（實際 " .. tostring(ACK_MOVER) .. " / " .. tostring(ACK_AT) .. "）")
check(rawget(ACK_ITEM._modData, MinidoracatCleaner.LEGACY_MOVED) == nil
        and rawget(ACK_ITEM._modData, MinidoracatCleaner.LEGACY_MOVED_AT) == nil,
    "client 端沒留任何 0.3.0 舊 key（釘住 applyTouchAck 走 Core.writeTouch）")
-- ack 缺 at 時不得用 client 本端時鐘鑄造（server 權威）
for _, fn in ipairs(SERVER_COMMAND_HANDLERS) do
    fn("MinidoracatCleaner", "touchAck", { ids = { ACK_ITEM:getID() }, name = "other", at = nil })
end
check(MinidoracatCleaner.readTouch(ACK_ITEM) == "tester",
    "缺 at 的畸形 ack 不覆蓋既有章（不從 client 時鐘補值）")
nowSec = ACK_SAVED_SEC
end
print()
print("情境三十六：recount 的 scope／budget／跨 plan NaN 邊界")
do
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.MaxAnimalsPerGroup = 10
sandbox.MaxZoneAnimalsPerGroup = 0
sandbox.AnimalScanIntervalSeconds = 0

-- ① 原候選走出原玩家半徑後，不得繼續算在舊 bucket。11 隻對上限 10：第一輪警告，
--    第二輪排入；刪除前把 1 隻移到 1000,1000，原 bucket 當下只剩 10 → 不該再刪。
--    少了 nearestPlayer/radius 重驗時會 walkAlive=11、再刪 1 隻而轉紅。
seedAnimals({ { atype = "sow", count = 11 } })
resetAnimalWarned()
ANIMAL_REMOVED = {}
runTicks(1)
runTicks(1)
ANIMAL_ROSTER[1]._opts.x = 1000
ANIMAL_ROSTER[1]._opts.y = 1000
runTicks(8)
check(#ANIMAL_REMOVED == 0,
    "原候選移出玩家半徑後，舊 bucket 已回上限 10，不再補刪（實際 " .. #ANIMAL_REMOVED .. "）")

-- ①b 不能只驗「nearest 不存在」；還要驗「仍有 nearest、但已改歸另一位玩家」。
-- 初始：舊玩家在 100、新玩家在 160，動物在 100 ⇒ 舊玩家最近。排入後把第一隻移到 160，
-- 它仍在舊玩家 64 格半徑內（距離 60），但 nearest 已是新玩家。若 production 只檢查
-- nearest ~= nil、不比對 job.playerObj，仍會把它算進舊 bucket 而補刪 1 隻。
REASSIGN_PLAYER = {
    getX = function() return 160 end,
    getY = function() return 100 end,
    getZ = function() return 0 end,
    getUsername = function() return "reassigned" end,
    getOnlineID = function() return 77 end,
    getCurrentSquare = function() return getOrMakeSquare(160, 100, 0) end,
    getInventory = function() return makeContainer("player") end,
    isEquipped = function() return false end,
    isAttachedItem = function() return false end,
}
onlineRoster = { player, REASSIGN_PLAYER }
seedAnimals({ { atype = "sow", count = 11 } })
resetAnimalWarned()
ANIMAL_REMOVED = {}
runTicks(1)
runTicks(1)
ANIMAL_ROSTER[1]._opts.x = 160
runTicks(8)
check(#ANIMAL_REMOVED == 0,
    "候選仍在舊半徑內但改歸另一 nearest player，也不再算進舊 bucket")
onlineRoster = nil

-- ② 單一 plan 超過 visit budget：無法在同一 tick 完整 recount，跨 tick 攢 walkValid 又會
--    讓前半段驗證過期。正確是本輪 fail-closed 不刪＋專用診斷，不是硬走 513 筆也不是
--    animal_protected_over。間隔拉長避免佇列排空後第二輪又重掃。
sandbox.AnimalScanIntervalSeconds = 3600
seedAnimals({ { atype = "sow", count = MinidoracatCleaner.CONSTANTS.ANIMAL_VISITS_PER_TICK + 1 } })
nowMs = nowMs + 3600 * 1000 + 1
UNPROV_BEFORE = countLogEvent("animal_recount_unprovable")
PROT_BEFORE = countLogEvent("animal_protected_over")
ANIMAL_REMOVED = {}
runTicks(6)
check(#ANIMAL_REMOVED == 0,
    "plan 候選數超過 visit budget 時 fail-closed，一隻不刪")
check(countLogEvent("animal_recount_unprovable") - UNPROV_BEFORE == 1,
    "留一行 animal_recount_unprovable（不是靜默跳過）")
check(countLogEvent("animal_protected_over") - PROT_BEFORE == 0,
    "無法同 tick 重數不冒充『候選重驗全數失效』")

-- 持續同一個 unprovable 狀態不應每輪重寫：共用 ZLogger >10MB 會截斷原檔。
UNPROV_REPEAT = countLogEvent("animal_recount_unprovable")
nowMs = nowMs + 3600 * 1000 + 1
runTicks(6)
check(countLogEvent("animal_recount_unprovable") - UNPROV_REPEAT == 0,
    "持續 > visit budget 的同一 bucket 不重複寫 unprovable（首次診斷已足夠）")

-- partial multi-plan：marker 已存在；下一輪同一 pig bucket 的 stray plan 先刪滿 round budget，
-- 後置 zone plan（513）完全未嘗試。只有**所有 plans 完成**才能解除 marker；job-wide
-- attempted 會因前 plan 成功就誤解除，下一輪 zone 仍 513 時又重寫「首次」診斷。
sandbox.MaxZoneAnimalsPerGroup = 10
seedAnimals({
    { atype = "sow", count = 30 },
    { atype = "sow", count = MinidoracatCleaner.CONSTANTS.ANIMAL_VISITS_PER_TICK + 1, hutch = true },
})
nowMs = nowMs + 3600 * 1000 + 1
runTicks(16)
seedAnimals({
    { atype = "sow", count = MinidoracatCleaner.CONSTANTS.ANIMAL_VISITS_PER_TICK + 1, hutch = true },
})
nowMs = nowMs + 3600 * 1000 + 1
UNPROV_PARTIAL = countLogEvent("animal_recount_unprovable")
runTicks(6)
check(countLogEvent("animal_recount_unprovable") - UNPROV_PARTIAL == 0,
    "前 plan 吃光額度、後置 unprovable plan 未嘗試，不會誤解除 marker")
sandbox.MaxZoneAnimalsPerGroup = 0

-- 恢復可證明且**所有 plans 完成**後才解除狀態；下次再超過應重新記一行。
-- 不能用 512 隻當「恢復」：它雖可同 tick recount，但每輪只刪 20、plan 未完成，marker
-- 正確不該解除。11 隻對上限10只刪1並完成整個 job，才是真正的恢復。
seedAnimals({ { atype = "sow", count = 11 } })
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)  -- 首輪警告
nowMs = nowMs + 3600 * 1000 + 1
runTicks(8)  -- 次輪確認、刪1、plan完成
seedAnimals({ { atype = "sow", count = MinidoracatCleaner.CONSTANTS.ANIMAL_VISITS_PER_TICK + 1 } })
nowMs = nowMs + 3600 * 1000 + 1
UNPROV_REARM = countLogEvent("animal_recount_unprovable")
runTicks(6)
check(countLogEvent("animal_recount_unprovable") - UNPROV_REARM == 1,
    "恢復可證明後再超過，unprovable 首次診斷會重新啟用")

-- 所有上限設 0 代表 bucket 生命週期中斷：兩張狀態表都要清。恢復同 key、仍 513 時，
-- 應重新留一行首次診斷；若 early return 只清 warned，舊 marker 會永久壓掉這行。
sandbox.MaxAnimalsPerGroup = 0
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
sandbox.MaxAnimalsPerGroup = 10
seedAnimals({ { atype = "sow", count = MinidoracatCleaner.CONSTANTS.ANIMAL_VISITS_PER_TICK + 1 } })
nowMs = nowMs + 3600 * 1000 + 1
UNPROV_LIMITS = countLogEvent("animal_recount_unprovable")
runTicks(6)
check(countLogEvent("animal_recount_unprovable") - UNPROV_LIMITS == 1,
    "所有上限 0 → 恢復後，unprovable 首次診斷重新啟用")

-- 無玩家同樣等同所有 bucket 消失；warned 也要清，避免同 key 玩家重連後沿用舊確認直接清。
onlineRoster = {}
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
onlineRoster = nil
nowMs = nowMs + 3600 * 1000 + 1
UNPROV_NOPLAYER = countLogEvent("animal_recount_unprovable")
runTicks(6)
check(countLogEvent("animal_recount_unprovable") - UNPROV_NOPLAYER == 1,
    "無玩家 → 同 key 恢復後，unprovable 首次診斷重新啟用")

-- warned 的 no-player 生命週期要用**非 emergency**數量獨立釘住。513 會被 emergency 短路，
-- 完全不讀 warned，無法證明重連後「重新警告、不得沿用舊確認直接清」。
-- 先以 limits=0 清乾淨，再用 11 隻建立一筆首次警告；玩家全離線後同 key 重連，
-- 第一輪必須再寫一筆 warn 且零 remove。少掉 no-player 分支的 warned={} 時，會沿用舊時間戳
-- 直接確認：warn 不新增（這條轉紅），下一 tick 開始清。
sandbox.MaxAnimalsPerGroup = 0
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
sandbox.MaxAnimalsPerGroup = 10
seedAnimals({ { atype = "sow", count = 11 } })
WARN_SETUP = countAnimalWarn()
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)  -- 建立首次警告
check(countAnimalWarn() - WARN_SETUP == 1,
    "活性：離線前確實已建立一筆動物警告（不是空白 warned 的假通過）")
onlineRoster = {}
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)  -- no-player early return：清兩表
onlineRoster = nil
WARN_REJOIN = countAnimalWarn()
ANIMAL_REMOVED = {}
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
check(countAnimalWarn() - WARN_REJOIN == 1 and #ANIMAL_REMOVED == 0,
    "玩家全離線後同 key 重連：重新警告且第一輪不清（animal warn +"
        .. (countAnimalWarn() - WARN_REJOIN) .. " removed=" .. #ANIMAL_REMOVED .. "）")

-- limits=0 同型：暫停所有上限後恢復，不能沿用暫停前的確認鏈。
sandbox.MaxAnimalsPerGroup = 0
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
sandbox.MaxAnimalsPerGroup = 10
WARN_LIMITS = countAnimalWarn()
ANIMAL_REMOVED = {}
nowMs = nowMs + 3600 * 1000 + 1
runTicks(1)
check(countAnimalWarn() - WARN_LIMITS == 1 and #ANIMAL_REMOVED == 0,
    "所有上限 0 後恢復：重新寫動物警告且第一輪不清")

-- ②b 兩個 plan 合計超過 visit budget，但各自都 ≤512：第一個 chicken plan 用掉 200 visits，
-- 剩 312 不夠走 pig 的 400 → 原封不動留到下一 tick；不是誤判成 >512、也不會永久餓死。
sandbox.AnimalScanIntervalSeconds = 0
sandbox.AnimalLimitOverrides = "pig=399,chicken=199"
seedAnimals({ { atype = "sow", count = 400 }, { atype = "hen", count = 200 } })
resetAnimalWarned()
ANIMAL_REMOVED = {}
runTicks(1)
runTicks(1)
runTicks(1)
check(#ANIMAL_REMOVED == 1,
    "第一個 200-candidate job 用掉部分 visit budget；第二個 400-candidate job 延到下 tick")
runTicks(1)
check(#ANIMAL_REMOVED == 2,
    "延後的 400-candidate job 下 tick 取得完整 budget 並前進（沒有餓死）")
sandbox.AnimalLimitOverrides = nil

-- ③ 散養 plan 的 NaN：候選重驗時座標壞掉 ⇒ 不刪但計入現存數（blocked），且同一 job
--    跨多個 tick 重數也只在 animal_nan 記一次（nanSeen 去重）。圈養側已無 scanner plan
--    （農場治理有自己的 NaN 防護，見情境四十），這裡只驗散養半邊
sandbox.AnimalScanIntervalSeconds = 0
sandbox.MaxZoneAnimalsPerGroup = 0
seedAnimals({ { atype = "sow", count = 12 } })
resetAnimalWarned()
ANIMAL_REMOVED = {}
NAN_BEFORE = countLogEvent("animal_nan")
runTicks(1)
runTicks(1)
ANIMAL_ROSTER[1]._opts.x = 0 / 0
ANIMAL_ROSTER[2]._opts.z = 0 / 0
runTicks(10)
ANIMAL_NAN_LINE = nil
for i = #logLines, 1, -1 do
    if logLines[i]:find("[animal_nan]", 1, true) then
        ANIMAL_NAN_LINE = logLines[i]
        break
    end
end
check(#ANIMAL_REMOVED == 2,
    "散養超 2、其中 2 隻 NaN ⇒ 刪掉 2 隻正常候選收到上限（實際 " .. #ANIMAL_REMOVED .. "）")
check(countLogEvent("animal_nan") - NAN_BEFORE == 1,
    "NaN 聚合成一行（跨 tick 重數不重複寫）")
check(ANIMAL_NAN_LINE ~= nil and ANIMAL_NAN_LINE:find("skipped=2", 1, true) ~= nil,
    "兩隻 NaN 都被計入 skipped（x 壞與 z 壞各一，實際行：" .. tostring(ANIMAL_NAN_LINE) .. "）")

ANIMAL_ROSTER = nil
sandbox.AnimalGroupList = nil
sandbox.MaxAnimalsPerGroup = nil
sandbox.MaxZoneAnimalsPerGroup = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.AnimalCleanupEnabled = nil
end

print()
print("情境三十七：Tooltip client 消費端讀新章")
do
-- 延後 require 並補最小 vanilla stub。OnCreatePlayer 會同時執行 Client 的
-- installTouchReporters，因此它需要兩個 client-only action class；Tooltip 本身只要
-- ISToolTipInv.render 與 ISContextMenu.visibleCheck。visibleCheck=true 讓 render 在
-- getTraceLines 之後直接收工，不必 mock 整套 UI layout，但仍真的跑了 readTouch＋時間格式化。
ISInventoryTransferAction = { perform = function() end }
ISGrabItemAction = { perform = function() end }
TOOLTIP_ORIGINAL_CALLS = 0
FORMAT_CALLS = 0
CALENDAR_MS = nil
ISToolTipInv = {
    render = function(self)
        TOOLTIP_ORIGINAL_CALLS = TOOLTIP_ORIGINAL_CALLS + 1
        return "original"
    end,
}
ISContextMenu = { instance = { visibleCheck = true } }
Locale = { ENGLISH = {} }
SimpleDateFormat = {
    new = function()
        return {
            format = function()
                FORMAT_CALLS = FORMAT_CALLS + 1
                return "2026-08-23 12:00"
            end,
        }
    end,
}
Calendar = {
    getInstance = function()
        return {
            setTimeInMillis = function(_, value) CALENDAR_MS = value end,
            getTime = function() return {} end,
        }
    end,
}
require "MinidoracatCleaner_Tooltip"
for _, fn in ipairs(CREATE_PLAYER_HANDLERS) do
    fn()
end
check(MinidoracatCleaner._tooltipHookInstalled == true,
    "前提：Tooltip hook 已安裝（require／vanilla stub 形狀錯時轉紅）")

-- 無章物品：getTraceLines 回 nil，必須退回原 render
TOOLTIP_ORIGINAL_CALLS = 0
ISToolTipInv.render({ item = makeItem("Base.NoTrace") })
check(TOOLTIP_ORIGINAL_CALLS == 1,
    "無章物品退回 vanilla render")

-- UI stub：drawRect／drawRectBorder／drawText 記進 DRAW_LOG；MAKE_TIP 給完整實例（metatable 指回
-- class，與 ISUIElement.lua:1965-1968 同款）；下游 DOWNSTREAM_RENDER 畫 vanilla 框 0..40，再模仿
-- SRJ 在框外貼第二框 39..99（SRJ Tooltip.lua:260-270 不回寫高度）
DRAW_LOG = {}
ISToolTipInv.drawRect = function(self, x, y, w, h) DRAW_LOG[#DRAW_LOG + 1] = { "rect", x, y, w, h } end
ISToolTipInv.drawRectBorder = function(self, x, y, w, h) DRAW_LOG[#DRAW_LOG + 1] = { "border", x, y, w, h } end
ISToolTipInv.drawText = function(self, str, x, y) DRAW_LOG[#DRAW_LOG + 1] = { "text", x, y, str } end
DOWNSTREAM_RENDER = function(self)
    TOOLTIP_ORIGINAL_CALLS = TOOLTIP_ORIGINAL_CALLS + 1
    self:drawRect(0, 0, 120, 40, 1, 0, 0, 0)
    self:drawRectBorder(0, 0, 120, 40, 1, 1, 1, 1)
    self:drawRect(3, 39, 130, 60, 1, 0, 0, 0)
end
getTextManager = function()
    return {
        getFontHeight = function(_, _) return 16 end,
        MeasureStringX = function(_, _, s) return #s * 4 end,
    }
end
SCREEN_H = 1080
getCore = function() return { getScreenHeight = function() return SCREEN_H end } end
function MAKE_TIP(y)
    return setmetatable({
        item = ACK_ITEM, x = 100, y = y or 100, width = 130,
        tooltip = { getFont = function() return "Small" end },
        backgroundColor = { r = 0, g = 0, b = 0, a = 0.6 },
        borderColor = { r = 1, g = 1, b = 1, a = 1 },
    }, { __index = ISToolTipInv })
end
-- 換下游：hook 內以 upvalue 持有 original，改 stub 的 render 欄位不會影響它，
-- 所以要重裝 hook。清旗標＋重跑 OnCreatePlayer 即是實機的安裝路徑。
function REINSTALL_HOOK(render)
    ISToolTipInv.render = render
    MinidoracatCleaner._tooltipHookInstalled = nil
    for _, fn in ipairs(CREATE_PLAYER_HANDLERS) do
        fn()
    end
end
function OWN_RECTS()
    local rects = {}
    for _, entry in ipairs(DRAW_LOG) do
        if entry[1] == "rect" then rects[#rects + 1] = entry end
    end
    return rects
end

-- ACK_ITEM 來自情境三十五，已由 client touchAck 寫入新格式小時章。
-- 有章時的新契約：先呼叫 original（下游先畫），再看下游畫了什麼。此時的 stub render 不畫
-- 任何矩形（等同 context menu 開著時 vanilla ISToolTipInv.lua:45 整段跳過）⇒ 不得追加孤立框。
-- 若 Tooltip 還在讀舊 key，會誤判無章而走不到 recorder 路徑。
DRAW_LOG = {}
TOOLTIP_ORIGINAL_CALLS = 0
FORMAT_CALLS = 0
CALENDAR_MS = nil
ISToolTipInv.render(MAKE_TIP())
check(TOOLTIP_ORIGINAL_CALLS == 1 and #OWN_RECTS() == 0,
    "有新章的物品也先讓下游 render 畫（舊版整個重畫 vanilla 會吃掉 SRJ 的技能列）；"
        .. "下游本幀沒畫任何矩形就不追加孤立框（實際 rects=" .. #OWN_RECTS() .. "）")
check(FORMAT_CALLS == 1 and CALENDAR_MS == STAMP_HOUR * 1000,
    "小時章進 Calendar/SimpleDateFormat 格式化（實際 calls=" .. FORMAT_CALLS
        .. " ms=" .. tostring(CALENDAR_MS) .. "）")

-- 疊加：換成會畫東西的下游。本 MOD 的框必須從 98（99-1）開始、x=0、寬≥self.width。
REINSTALL_HOOK(DOWNSTREAM_RENDER)
TOOLTIP_ORIGINAL_CALLS = 0
TIP = MAKE_TIP()
ISToolTipInv.render(TIP)
RECTS = OWN_RECTS()
check(TOOLTIP_ORIGINAL_CALLS == 1 and #RECTS == 3,
    "下游先畫完（vanilla 框＋框外第二框），本 MOD 再補一個框（實際 rects=" .. #RECTS .. "）")
check(RECTS[3] and RECTS[3][3] == 98 and RECTS[3][2] == 0 and RECTS[3][4] >= 130,
    "本 MOD 的框貼在下游最底（y=99-1）、x=0、寬不小於 self.width（實際 y="
        .. tostring(RECTS[3] and RECTS[3][3]) .. " x=" .. tostring(RECTS[3] and RECTS[3][2]) .. "）")
check(rawget(TIP, "drawRect") == nil and rawget(TIP, "drawRectBorder") == nil,
    "recorder 用完即從實例移除（rawget own slot 為 nil）")
TEXT_COUNT = 0
for _, entry in ipairs(DRAW_LOG) do
    if entry[1] == "text" and entry[3] >= 98 then TEXT_COUNT = TEXT_COUNT + 1 end
end
check(TEXT_COUNT == 1, "一行章畫成一行字、落在本 MOD 的框內（實際 " .. TEXT_COUNT .. "）")

-- 實例原本就有 own drawRect（別的 MOD 放的）：用完要還原成那個，不是砍成 nil
DRAW_LOG = {}
TIP2 = MAKE_TIP()
FOREIGN_CALLS = 0
FOREIGN = function(self, ...) FOREIGN_CALLS = FOREIGN_CALLS + 1; return ISToolTipInv.drawRect(self, ...) end
rawset(TIP2, "drawRect", FOREIGN)
ISToolTipInv.render(TIP2)
check(rawget(TIP2, "drawRect") == FOREIGN and FOREIGN_CALLS >= 2,
    "實例原有的 own drawRect 在下游期間仍被轉呼叫、用完原樣還原（實際 calls=" .. FOREIGN_CALLS .. "）")

-- 下游拋錯：錯誤要傳出去（不吞），recorder 仍要還原
DRAW_LOG = {}
REINSTALL_HOOK(function(self) self:drawRect(0, 0, 120, 40, 1, 0, 0, 0); error("downstream boom") end)
TIP3 = MAKE_TIP()
OK_RENDER, ERR_RENDER = pcall(ISToolTipInv.render, TIP3)
check(not OK_RENDER and tostring(ERR_RENDER):find("downstream boom", 1, true) ~= nil
    and rawget(TIP3, "drawRect") == nil and rawget(TIP3, "drawRectBorder") == nil,
    "下游拋錯：錯誤原樣傳出、recorder 仍還原（ok=" .. tostring(OK_RENDER) .. "）")

-- tooltip 被 vanilla clamp 到 y=0（ISToolTipInv.lua:80 math.max(0,…)）仍要畫：
-- 「x>1 and y>1 才畫」那種第一 frame 守衛會在這裡整段跳過
REINSTALL_HOOK(DOWNSTREAM_RENDER)
DRAW_LOG = {}
ISToolTipInv.render(MAKE_TIP(0))
check(#OWN_RECTS() == 3, "tooltip 貼在螢幕頂（y=0）時本 MOD 的框照畫（實際 rects=" .. #OWN_RECTS() .. "）")

-- 螢幕底放不下 ⇒ 貼上方（y 為負）；上方也不夠 ⇒ 省略
REINSTALL_HOOK(DOWNSTREAM_RENDER)
DRAW_LOG = {}
SCREEN_H = 100 + 99 + 10 -- self.y=100，下游底 99，本 MOD 框高 26 放不下
ISToolTipInv.render(MAKE_TIP())
RECTS = OWN_RECTS()
check(#RECTS == 3 and RECTS[3][3] < 0,
    "螢幕底放不下時改貼上方（實際 y=" .. tostring(RECTS[3] and RECTS[3][3]) .. "）")
DRAW_LOG = {}
SCREEN_H = 10 + 99 + 10 -- self.y=10：下方 10+98+26 超出、上方 10-26 也不夠
ISToolTipInv.render(MAKE_TIP(10))
RECTS = OWN_RECTS()
check(#RECTS == 2, "上下都放不下時省略本 MOD 的框，不畫半截（實際 rects=" .. #RECTS .. "）")
SCREEN_H = 1080
end
print()
print("情境三十八：全域散養上限（跨玩家半徑的兜底維度）")
do
local C = MinidoracatCleaner.CONSTANTS
onlineRoster = { player }
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.AnimalScanIntervalSeconds = 0
sandbox.AnimalGlobalLimitOverrides = ""

-- fixture：5 隻在主 player 腳邊 (100,100)、30 隻在 (500,500)。後者離玩家 400 格，
-- 遠超 AnimalScanRadius 預設 64 ⇒ nearestPlayer 回 nil ⇒ **per-player 分桶完全看不到**。
local function seed38()
    seedAnimals({
        { atype = "sow", count = 5 },
        { atype = "sow", count = 30, x = 500, y = 500 },
    })
end

-- ① 對照組：全域上限關閉時，遠處那 30 隻不受任何約束。
--    per-player 上限 10 只看得到腳邊 5 隻（未超標），所以整輪零刪除。
--    這條同時證明「遠處動物確實在 per-player 維度之外」——② 的清理只可能來自全域桶
sandbox.MaxAnimalsPerGroup = 10
sandbox.MaxZoneAnimalsPerGroup = 0
sandbox.MaxGlobalAnimalsPerGroup = 0
seed38()
resetAnimalWarned()
runTicks(12)
check(liveAnimals() == 35, "前提：fixture 的 35 隻都在（實際 " .. liveAnimals() .. "）")
check(#ANIMAL_REMOVED == 0,
    "全域上限關閉 ⇒ 離玩家 400 格的 30 隻完全不受管（實際刪 " .. #ANIMAL_REMOVED .. "）")

-- ② 全域上限 20：全服 35 隻超標 15。刻意讓 35 不到 2×20，否則會走 emergency 直接跳過
--    第一輪警告，「第一輪只警告」那條前提就驗不到了
sandbox.MaxGlobalAnimalsPerGroup = 20
seed38()
resetAnimalWarned()
SENT38 = #sentCommands
runTicks(1)
check(#ANIMAL_REMOVED == 0, "前提：全域桶第一輪也只警告、不刪")
runTicks(12)
check(#ANIMAL_REMOVED == 15,
    "全域上限 20 ⇒ 35 隻刪到剩 20（實際刪 " .. #ANIMAL_REMOVED .. "）")
check(liveAnimals() == 20, "剩餘等於全域上限 20（實際 " .. liveAnimals() .. "）")
check(countLogEvent("animal_clean") > 0, "活性：確實寫了 animal_clean")
-- 全域桶的 playerObj 是 nil ⇒ notifyPlayer 直接 return（Core:749-751）。把 playerObj
-- 改成某個玩家的變異會在這裡轉紅
ZONE38 = 0
for index = SENT38 + 1, #sentCommands do
    local sent = sentCommands[index]
    if sent.args and (sent.args.kind == "animals") then
        ZONE38 = ZONE38 + 1
    end
end
check(ZONE38 == 0,
    "全域桶不對任何玩家發警告／清理通知（超額動物可能離所有人都很遠，實際 "
        .. ZONE38 .. " 則）")

-- ③ 全域上限只管散養：圈養上限刻意設 100（遠高於 30）——這樣 classifyAnimal 仍回 "zone"
--    但 per-player 圈養桶不超標。
--    全域上限取 20 而非 10 是必要的：下面用「有沒有寫超標警告」當可觀測輸出，而
--    `confirmed = emergency or warnBucket(...)` 是短路求值——count 超過 2×limit 時
--    emergency 為真，warnBucket 根本不會執行、一則警告都不會寫，斷言就變成永遠全綠。
--    30 < 2×20 保證走的是正常的「先警告」路徑
sandbox.MaxAnimalsPerGroup = 0
sandbox.MaxZoneAnimalsPerGroup = 100
sandbox.MaxGlobalAnimalsPerGroup = 20
seedAnimals({ { atype = "sow", count = 30, hutch = true, x = 500, y = 500 } })
resetAnimalWarned()
WARN38 = countAnimalWarn()
runTicks(12)
check(#ANIMAL_REMOVED == 0,
    "全域上限只管散養 ⇒ 30 隻圈養一隻不動（實際刪 " .. #ANIMAL_REMOVED .. "）")
-- **斷言要打在安全網之前。** inspectCandidate 最後一道 class 比對（plan.zone 為 false
-- 時只認 "stray"）是第二層防護，會把誤收的圈養候選全部剔成 gone——所以「沒刪」這條
-- 對「掃描階段有沒有誤收」完全不敏感：把分流變異成「全域桶也收 zone 候選」時，上面
-- 那條照樣全綠（實測）。第一手可觀測輸出是超標警告：誤把 30 隻圈養算進全域 count
-- 就會寫出一則假的 scope=global 警告，即使最終一隻都沒刪
check(countAnimalWarn() == WARN38,
    "全域桶不把圈養算進 count（否則會寫出假的超標警告，實際新增 "
        .. (countAnimalWarn() - WARN38) .. " 則）")
-- 活性對照組：**唯一變數是 hutch**。同座標、同數量、同設定，只是不再是圈養——
-- 全域上限就會清它們。這才證明 ③ 的零刪除來自「全域只管散養」，而不是 fixture
-- 根本沒進掃描。
-- 刻意不用「把圈養上限調小」當活性：遠處動物的 nearestPlayer 是 nil ⇒ per-player
-- 圈養桶根本不會建立，那條斷言永遠是 0，只會變成第二個假通過
seedAnimals({ { atype = "sow", count = 30, x = 500, y = 500 } })
resetAnimalWarned()
runTicks(12)
check(#ANIMAL_REMOVED > 0,
    "活性：同批遠處 fixture 若不是圈養，全域上限確實會清（實際刪 "
        .. #ANIMAL_REMOVED .. "）")

-- ④ 兩個維度同時超標時，同一隻動物不得被兩個 job 各刪一次。
--    20 隻全在腳邊 ⇒ per-player 桶與全域桶看到的是**同一批** candidate（刻意共用同一張
--    table 以免配置翻倍）。20 不到 2×12，所以不走 emergency。
sandbox.MaxAnimalsPerGroup = 12
sandbox.MaxZoneAnimalsPerGroup = 0
sandbox.MaxGlobalAnimalsPerGroup = 12
seedAnimals({ { atype = "sow", count = 20 } })
resetAnimalWarned()
runTicks(12)
check(#ANIMAL_REMOVED > 0,
    "活性：兩個維度同時超標時確實有刪除發生（實際 " .. #ANIMAL_REMOVED .. "）")
DUP38 = 0
SEEN38 = {}
for _, id in ipairs(ANIMAL_REMOVED) do
    if SEEN38[id] then
        DUP38 = DUP38 + 1
    end
    SEEN38[id] = true
end
-- 這條釘住 candidate.removed 旗標。**不能靠引擎狀態代替**：remove() 之後 getSquare()
-- 仍回原格、isDead() 仍是 false（見 makeTestAnimal 的忠於引擎說明），所以第二個 job
-- 的 inspectCandidate 會把已刪的判成 removable 並再刪一次。把那行旗標拿掉，這裡與
-- 下面的剩餘數都會轉紅
check(DUP38 == 0,
    "同一隻動物不被兩個 job 各刪一次（實際重複 " .. DUP38 .. " 次）")
check(liveAnimals() == 12,
    "刪到兩個維度的共同上限 12，不會被第二個 job 追刪到更低（實際 "
        .. liveAnimals() .. "）")

-- ⑤ 覆寫是獨立維度：共用預設 0，只靠 AnimalGlobalLimitOverrides 也必須生效。
--    hasAnyAnimalLimit 少查 globalOverrides 就會整套 early-return ⇒ 零刪除而轉紅
sandbox.MaxAnimalsPerGroup = 0
sandbox.MaxZoneAnimalsPerGroup = 0
sandbox.MaxGlobalAnimalsPerGroup = 0
sandbox.AnimalGlobalLimitOverrides = "pig=10"
seedAnimals({ { atype = "sow", count = 30, x = 500, y = 500 } })
resetAnimalWarned()
runTicks(12)
check(#ANIMAL_REMOVED == C.ANIMALS_PER_ROUND,
    "三個共用上限都是 0，只靠全域逐群組覆寫仍會清（實際刪 " .. #ANIMAL_REMOVED .. "）")

sandbox.AnimalCleanupEnabled = nil
sandbox.AnimalGroupList = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.MaxAnimalsPerGroup = nil
sandbox.MaxZoneAnimalsPerGroup = nil
sandbox.MaxGlobalAnimalsPerGroup = nil
sandbox.AnimalGlobalLimitOverrides = nil
end
print()
print("情境三十九：圈養抑制繁殖（取消未出生的，不動現有牲畜）")
do
onlineRoster = { player }
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.AnimalScanIntervalSeconds = 0
-- AnimalScanner 與抑制路徑刻意用不同的動物來源：前者走 getCell():getAnimals()
-- （＝ANIMAL_ROSTER），後者走 zone:getAnimalsConnected()。把 ROSTER 清空就能讓移除路徑
-- 完全不參與，斷言「一隻都沒被刪」才是在測抑制、不是在測移除剛好沒觸發
ANIMAL_ROSTER = {}

-- 建一隻 fixture 動物：pregnant/pregnancyTime 直接寫進 opts，斷言時讀 animal._opts
local function breeder(id, atype, pregnant, pregnancyTime, old)
    return makeTestAnimal({
        id = id,
        atype = atype,
        x = 100,
        y = 100,
        pregnant = pregnant,
        pregnancyTime = pregnancyTime,
        old = old,
    })
end

-- ① 懷孕被取消、成對清零，而且一隻動物都沒被刪。
--    5 隻 pig（maxBaby 10）其中 2 隻懷孕，上限 10 ⇒ live 5 ＋ unborn 20 = 25，超額 15。
--    取消第一隻剩 5、取消第二隻歸零 ⇒ 兩隻都取消
PIG_A = breeder(1, "sow", true, 3)
PIG_B = breeder(2, "sow", true, 90)
ANIMAL_ZONES = { makeTestZone({ id = 1, animals = {
    PIG_A, PIG_B, breeder(3, "sow"), breeder(4, "sow"), breeder(5, "sow"),
} }) }
sandbox.MaxRanchBreedingPerGroup = 10
ANIMAL_REMOVED = {}
-- 抑制由 EveryTenMinutes 武裝（遊戲分鐘事件；10 真實秒輪詢是 99.91% 白算，
-- 設計評審 codex lane 的成本模型），OnTick 只消化已武裝的掃描
fireTenMinutes()
runTicks(2)
check(PIG_A._opts.pregnant == false and PIG_B._opts.pregnant == false,
    "兩隻懷孕都被取消（超額 15 > 兩胎共 20）")
check(PIG_A._opts.pregnancyTime == 0 and PIG_B._opts.pregnancyTime == 0,
    "pregnancyTime 一起清零（只關旗標會在 tooltip 留下殘留進度）")
check(#ANIMAL_REMOVED == 0,
    "抑制不刪動物（實際刪 " .. #ANIMAL_REMOVED .. "）")
check(countLogEvent("animal_breed_suppress") > 0, "活性：寫了 animal_breed_suppress")

-- ② 懷孕必須按該物種一胎最大隻數預留額度。
--    5 隻 pig 其中 1 隻懷孕、上限 12：按 maxBaby 算是 5 + 10 = 15 > 12 ⇒ 要抑制；
--    若每隻懷孕只算 1，就是 5 + 1 = 6 <= 12 ⇒ 不抑制。把 litterSize 變異成回 1 會轉紅
PIG_C = breeder(11, "sow", true, 5)
ANIMAL_ZONES = { makeTestZone({ id = 2, animals = {
    PIG_C, breeder(12, "sow"), breeder(13, "sow"), breeder(14, "sow"), breeder(15, "sow"),
} }) }
sandbox.MaxRanchBreedingPerGroup = 12
fireTenMinutes()
runTicks(2)
check(PIG_C._opts.pregnant == false,
    "一胎按 maxBaby=10 預留 ⇒ 5 隻現存也會超過上限 12 而抑制")

-- ③ 蛋：取消受精、成對清零，地面蛋要發 ItemStats、巢箱蛋不必。
--    3 隻雞 ＋ 巢箱 2 顆 ＋ 地面 1 顆受精蛋，上限 4 ⇒ 6 - 4 = 2 顆要取消。
--    地面蛋的 fertilizedTime 設成最小值，保證它一定在被取消的那批裡
EGG_GROUND = makeTestEgg({ hatch = "hen", fertilized = true, fertilizedTime = 1 })
EGG_NEST_A = makeTestEgg({ hatch = "hen", fertilized = true, fertilizedTime = 50 })
EGG_NEST_B = makeTestEgg({ hatch = "hen", fertilized = true, fertilizedTime = 90 })
ANIMAL_ZONES = { makeTestZone({
    id = 3,
    animals = { breeder(21, "hen"), breeder(22, "hen"), breeder(23, "hen") },
    hutches = { makeTestHutch({ nests = { { EGG_NEST_A, EGG_NEST_B } } }) },
    ground = { EGG_GROUND },
}) }
sandbox.MaxRanchBreedingPerGroup = 4
ITEM_STATS_SENT = {}
fireTenMinutes()
runTicks(2)
check(EGG_GROUND._opts.fertilized == false and EGG_NEST_A._opts.fertilized == false,
    "受精時間最短的兩顆蛋被取消受精")
check(EGG_NEST_B._opts.fertilized == true,
    "最接近孵化的那顆保留（只取消到剛好回到上限）")
check(EGG_GROUND._opts.fertilizedTime == 0,
    "取消受精時 fertilizedTime 一起清零")
check(#ITEM_STATS_SENT == 1 and ITEM_STATS_SENT[1] == EGG_GROUND,
    "只有地面蛋發 ItemStats（巢箱蛋走 hutch 自己的同步，實際 "
        .. #ITEM_STATS_SENT .. " 件）")

-- ④ 共用預設 0 且無覆寫 ＝ 整套不處理（沒有布林總開關）。
--    釘的是 onEveryTenMinutes 的 arming 守衛與 ranchTick 的上限守衛
PIG_D = breeder(31, "sow", true, 5)
ANIMAL_ZONES = { makeTestZone({ id = 4, animals = { PIG_D } }) }
sandbox.MaxRanchBreedingPerGroup = 0
fireTenMinutes()
runTicks(2)
check(PIG_D._opts.pregnant == true, "繁殖上限 0 ⇒ 一個懷孕都不取消（連 arming 都不發生）")

-- ⑤ 動物分類總開關優先於繁殖上限：關掉就完全不動作（釘 onEveryTenMinutes 與 ranchTick
--    兩道 AnimalCleanupEnabled 守衛）
PIG_E = breeder(41, "sow", true, 5)
ANIMAL_ZONES = { makeTestZone({ id = 5, animals = { PIG_E } }) }
sandbox.MaxRanchBreedingPerGroup = 1
sandbox.AnimalCleanupEnabled = false
fireTenMinutes()
runTicks(2)
check(PIG_E._opts.pregnant == true, "總開關關閉 ⇒ 懷孕保留（繁殖上限已設也不動）")
sandbox.AnimalCleanupEnabled = true
fireTenMinutes()
runTicks(2)
check(PIG_E._opts.pregnant == false, "活性：總開關打開後同一個 fixture 立刻被抑制")

-- ⑥ 相連圈地是一個元件，整組每個 pass 只付一次 getAllDZones；多個群組共用同一趟走訪。
--    getAllDZones 的遞迴內部對每個邊界格線性掃全域圈地清單（DesignationZoneAnimal.java
--    :58-110,316-325），是農場治理最貴的原語——「呼叫幾次」本身就是效能契約，
--    純重構型性質只能用 mock 呼叫計數釘住
PIG_F = breeder(51, "sow", true, 5)
HEN_F = makeTestEgg({ hatch = "hen", fertilized = true, fertilizedTime = 2 })
ZONE_F1 = makeTestZone({ id = 61, animals = { PIG_F, breeder(52, "hen"), breeder(53, "hen") },
    ground = { HEN_F } })
ZONE_F2 = makeTestZone({ id = 62 })
ZONE_F1._opts.component = { ZONE_F1, ZONE_F2 }
ZONE_F2._opts.component = { ZONE_F1, ZONE_F2 }
ANIMAL_ZONES = { ZONE_F1, ZONE_F2 }
sandbox.MaxRanchBreedingPerGroup = 1
-- 只跑**一個** tick，且抑制只武裝一次：一個元件在單 tick 的 COMPONENTS_PER_TICK 額度內，
-- 一個 tick 就走得完
-- 先用高上限跑幾個 tick，讓「剛載入」的處理做完，量到的才只有抑制時鐘這一趟
sandbox.MaxRanchBreedingPerGroup = 1000
runTicks(4)
sandbox.MaxRanchBreedingPerGroup = 1
fireTenMinutes()
GETALLDZONES_CALLS = 0
runTicks(1)
check(PIG_F._opts.pregnant == false and HEN_F._opts.fertilized == false,
    "活性：同一個元件內 pig 與 chicken 兩個群組都被抑制")
check(GETALLDZONES_CALLS == 1,
    "相連圈地與多個群組合計只付一次 getAllDZones（實際 " .. GETALLDZONES_CALLS .. " 次）")

-- ⑦ 逐群組覆寫：共用預設 0 時覆寫獨自武裝並抑制（arming 不可只看共用預設值）
PIG_G = breeder(71, "sow", true, 5)
ANIMAL_ZONES = { makeTestZone({ id = 71, animals = {
    PIG_G, breeder(72, "sow"), breeder(73, "sow"), breeder(74, "sow"), breeder(75, "sow"),
} }) }
sandbox.MaxRanchBreedingPerGroup = 0
sandbox.RanchBreedingOverrides = "pig=12"
fireTenMinutes()
runTicks(2)
check(PIG_G._opts.pregnant == false,
    "共用預設 0 時逐群組覆寫仍武裝並抑制（pig=12：5 現存＋10 預留超過）")

-- ⑧ 覆寫 0＝該群組不抑制（與清除側「覆寫 0＝永不刪除」同一套 0 語意）
PIG_H = breeder(81, "sow", true, 5)
ANIMAL_ZONES = { makeTestZone({ id = 81, animals = {
    PIG_H, breeder(82, "sow"), breeder(83, "sow"), breeder(84, "sow"), breeder(85, "sow"),
} }) }
sandbox.MaxRanchBreedingPerGroup = 10
sandbox.RanchBreedingOverrides = "pig=0"
fireTenMinutes()
runTicks(2)
check(PIG_H._opts.pregnant == true,
    "覆寫 0 ⇒ 該群組不做繁殖抑制（共用預設 10 本來會抑制）")
sandbox.RanchBreedingOverrides = nil

-- ⑨ 老年不佔繁殖名額：老年母獸不能再懷孕、幾週到幾個月內老死（AnimalData.java:1297-1298、
--    :383-386），算進名額會讓停在上限的牧場斷代。5 隻 pig 其中 2 隻老年、1 隻懷孕，上限 13 ⇒
--    未老 3 ＋ 一胎預留 10 = 13 未超過 ⇒ 懷孕保留；老年也算的話 5 + 10 = 15 > 13 會被取消
PIG_I = breeder(91, "sow", true, 5)
OLD_I1 = breeder(92, "sow", nil, nil, true)
OLD_I2 = breeder(93, "sow", nil, nil, true)
ANIMAL_ZONES = { makeTestZone({ id = 91, animals = {
    PIG_I, OLD_I1, OLD_I2, breeder(94, "sow"), breeder(95, "sow"),
} }) }
sandbox.MaxRanchBreedingPerGroup = 13
fireTenMinutes()
runTicks(2)
check(PIG_I._opts.pregnant == true,
    "老年不佔名額：未老 3 ＋ 一胎預留 10 = 13 未超過上限 ⇒ 懷孕保留")
-- 活性：同一座農場那 2 隻不再是老年 ⇒ 5 + 10 = 15 > 13，證明 fixture 正好卡在邊界上
OLD_I1._opts.old = false
OLD_I2._opts.old = false
fireTenMinutes()
runTicks(2)
check(PIG_I._opts.pregnant == false,
    "活性：同一座農場沒有老年時 5 + 10 > 13 ⇒ 懷孕被取消")
ANIMAL_ZONES = {}
ANIMAL_ROSTER = nil
sandbox.AnimalCleanupEnabled = nil
sandbox.AnimalGroupList = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.MaxRanchBreedingPerGroup = nil
end
print()
print("情境四十：農場清除（每座農場計數、同 tick 重數、共用移除預算）")
do
onlineRoster = { player }
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.AnimalScanIntervalSeconds = 0
ANIMAL_ROSTER = {}

local function sow(id, extra)
    extra = extra or {}
    return makeTestAnimal({
        id = id,
        atype = "sow",
        x = extra.x or 100,
        y = extra.y or 100,
        z = extra.z,
        baby = extra.baby,
        old = extra.old,
        named = extra.named,
    })
end

local function aliveIn(zoneOpts)
    local total = 0
    for _, animal in ipairs(zoneOpts.animals or {}) do
        if not animal.isGone() then
            total = total + 1
        end
    end
    return total
end

-- ① 兩段式：首輪只警告（廣播 scope=zone），下一輪仍超標才清；每 tick 清除 ≤ 3
--    （共用預算），總量收到上限即停。15 隻、上限 10、15 < 2×10 ⇒ 不走 emergency
ZONE_R1 = makeTestZone({ id = 101, animals = {} })
for i = 1, 15 do
    ZONE_R1._opts.animals[i] = sow(7000 + i)
end
ANIMAL_ZONES = { ZONE_R1 }
sandbox.MaxZoneAnimalsPerGroup = 10
ANIMAL_REMOVED = {}
WARN40 = countAnimalWarn()
SENT40 = #sentCommands
runTicks(1)
check(#ANIMAL_REMOVED == 0 and countAnimalWarn() - WARN40 == 1,
    "首輪只警告不清（warn +1、removed 0，實際 " .. #ANIMAL_REMOVED .. "）")
ZONEWARN40 = 0
for index = SENT40 + 1, #sentCommands do
    local sent = sentCommands[index]
    if sent.args and sent.args.kind == "animals" and sent.args.scope == "zone" then
        ZONEWARN40 = ZONEWARN40 + 1
    end
end
check(ZONEWARN40 == 1,
    "農場警告廣播給錨點附近玩家（scope=zone，實際 " .. ZONEWARN40 .. " 則）")
PEAK40 = 0
for _ = 1, 6 do
    local before = #ANIMAL_REMOVED
    runTicks(1)
    local delta = #ANIMAL_REMOVED - before
    if delta > PEAK40 then
        PEAK40 = delta
    end
end
check(#ANIMAL_REMOVED == 5 and aliveIn(ZONE_R1._opts) == 10,
    "確認輪清到上限即停（刪 5 剩 10，實際刪 " .. #ANIMAL_REMOVED
        .. " 剩 " .. aliveIn(ZONE_R1._opts) .. "）")
check(PEAK40 <= MinidoracatCleaner.CONSTANTS.ANIMALS_PER_TICK,
    "單 tick 清除不超過共用預算 " .. MinidoracatCleaner.CONSTANTS.ANIMALS_PER_TICK
        .. "（實際峰值 " .. PEAK40 .. "）")

-- ② 散養與農場同 tick 各自超標：**共用同一份 3/tick 預算**，單 tick 合計 ≤ 3。
--    各自 3/tick（合計 6）會推翻活鎖事故的降壓——這條釘住跨模組共用預算。
--    農場放 25 隻（> 2×10 走 emergency、超額 15＝5 個 tick 的量）**刻意讓農場清除
--    還沒收完時散養佇列就開動**：兩來源必然撞同 tick，序列化的 fixture（各 15 隻）
--    會讓兩邊自然錯開、共用預算的斷言空轉（變異驗證實測 0 FAIL）
ZONE_R2 = makeTestZone({ id = 111, animals = {} })
for i = 1, 25 do
    ZONE_R2._opts.animals[i] = sow(7100 + i)
end
-- 散養上限必須顯式設 10：不設會吃 DEFAULTS 的 50，15 隻散養永不超標，
-- 「共用預算」就只剩農場一個來源在測（假通過）
sandbox.MaxAnimalsPerGroup = 10
-- **先 reset 再掛 fixture**：resetAnimalWarned 會跑一個 tick，若 ZONE_R2 已掛上，
-- emergency（25 > 2×10）會在那個 tick 就開始清、吃掉 3 隻，迴圈內的總量斷言就差 3
-- （實際踩到：期望 20 實際 17）
resetAnimalWarned()
ANIMAL_ZONES = { ZONE_R2 }
-- 散養群放 (130,100)：在玩家半徑 64 內、但在 ZONE_R2 矩形（100..110 ±buffer 2）外——
-- 站進圈地矩形會被 classifyAnimal 判成 zone 而讓 scanner 跳過（那正是 ① 的語意）
seedAnimals({ { atype = "sow", count = 15, x = 130 } })
ANIMAL_REMOVED = {}
PEAK40B = 0
for _ = 1, 16 do
    local before = #ANIMAL_REMOVED
    runTicks(1)
    local delta = #ANIMAL_REMOVED - before
    if delta > PEAK40B then
        PEAK40B = delta
    end
end
check(#ANIMAL_REMOVED == 20,
    "散養超 5 ＋ 農場超 15 都清完（實際 " .. #ANIMAL_REMOVED .. "）")
check(PEAK40B <= MinidoracatCleaner.CONSTANTS.ANIMALS_PER_TICK,
    "兩個來源同 tick 合計仍 ≤ 3（各自 3/tick 時會是 6 而轉紅，實際峰值 "
        .. PEAK40B .. "）")
-- 隔離：清掉散養 fixture 與上限，避免後續子情境的 ANIMAL_REMOVED 被殘餘散養清除污染
ANIMAL_ROSTER = {}
sandbox.MaxAnimalsPerGroup = nil
resetAnimalWarned()

-- ③ 保護個體計入現存數但絕不清除：12 隻全命名、上限 10 ⇒ 超標但一隻都刪不了，
--    animal_protected_over 只記一次（edge-triggered，第二輪不重寫）
ZONE_R3 = makeTestZone({ id = 121, animals = {} })
for i = 1, 12 do
    ZONE_R3._opts.animals[i] = sow(7200 + i, { named = "pet" .. i })
end
ANIMAL_ZONES = { ZONE_R3 }
ANIMAL_REMOVED = {}
PROT40 = countLogEvent("animal_protected_over")
runTicks(4)
check(#ANIMAL_REMOVED == 0, "全命名 ⇒ 一隻都不清（實際 " .. #ANIMAL_REMOVED .. "）")
check(countLogEvent("animal_protected_over") - PROT40 == 0,
    "cullCount 排除保護個體 ⇒ 未超標、無診斷（命名不計入可治理數）")

-- ③b 混合：10 命名 ＋ 4 未命名、上限 10 ⇒ cullCount 4 未超標，一隻不清。
--     把 isProtectedAnimal 從計數裡拿掉（live 全算進 cullCount）會變成 14 > 10 而誤刪
ZONE_R3B = makeTestZone({ id = 122, animals = {} })
for i = 1, 10 do
    ZONE_R3B._opts.animals[i] = sow(7250 + i, { named = "keep" .. i })
end
for i = 11, 14 do
    ZONE_R3B._opts.animals[i] = sow(7250 + i)
end
ANIMAL_ZONES = { ZONE_R3B }
ANIMAL_REMOVED = {}
runTicks(4)
check(#ANIMAL_REMOVED == 0,
    "命名不佔可治理額度：4 隻未命名 < 上限 10 ⇒ 不清（實際 " .. #ANIMAL_REMOVED .. "）")

-- ④ NaN 座標：計入現存數但不清除（活鎖事故教訓），刪正常個體收到上限，
--    animal_nan 記 skipped=2。12 隻超 2、其中 2 隻 NaN ⇒ 刪 2 隻正常的
ZONE_R4 = makeTestZone({ id = 131, animals = {} })
for i = 1, 12 do
    ZONE_R4._opts.animals[i] = sow(7300 + i)
end
ZONE_R4._opts.animals[1]._opts.x = 0 / 0
ZONE_R4._opts.animals[2]._opts.z = 0 / 0
ANIMAL_ZONES = { ZONE_R4 }
ANIMAL_REMOVED = {}
NAN40 = countLogEvent("animal_nan")
runTicks(4)
check(#ANIMAL_REMOVED == 2 and not ZONE_R4._opts.animals[1].isGone()
        and not ZONE_R4._opts.animals[2].isGone(),
    "NaN 個體不清、刪 2 隻正常的收到上限（實際刪 " .. #ANIMAL_REMOVED .. "）")
check(countLogEvent("animal_nan") - NAN40 >= 1,
    "NaN 有診斷 log（skipped 計數）")

-- ⑤ 雞舍內動物計入現存數但不進清除候選（已被 removeFromWorld，直接 remove 會留
--    hutch.animalInside 殘留參照）。外 8 ＋ 內 4、上限 10 ⇒ 超 2、只刪外面的
HUTCH_IN_40 = {}
for i = 1, 4 do
    HUTCH_IN_40[i] = sow(7400 + i)
end
ZONE_R5 = makeTestZone({ id = 141, animals = {},
    hutches = { makeTestHutch({ inside = HUTCH_IN_40 }) } })
for i = 1, 8 do
    ZONE_R5._opts.animals[i] = sow(7410 + i)
end
ANIMAL_ZONES = { ZONE_R5 }
ANIMAL_REMOVED = {}
runTicks(4)
HUTCH_ALIVE_40 = 0
for i = 1, 4 do
    if not HUTCH_IN_40[i].isGone() then
        HUTCH_ALIVE_40 = HUTCH_ALIVE_40 + 1
    end
end
check(#ANIMAL_REMOVED == 2 and HUTCH_ALIVE_40 == 4,
    "外 8 ＋ 雞舍內 4 超 2 ⇒ 只刪外面的 2 隻、雞舍內不動（實際刪 "
        .. #ANIMAL_REMOVED .. "、內存活 " .. HUTCH_ALIVE_40 .. "）")

-- ⑤b 純雞舍內超額：外圈 0、內 12、上限 10 ⇒ 超 2 但候選為空，一隻都不能刪
--    （animal_protected_over 記帳）。⑤ 只釘得住「內圈有計數」——外圈候選排序在前，
--    就算內圈被誤收進候選也輪不到刪，變異不會轉紅（實測 0 FAIL）。這裡外圈歸零，
--    誤收的內圈個體就是唯一候選，變異必轉紅
HUTCH_IN_40B = {}
for i = 1, 12 do
    HUTCH_IN_40B[i] = sow(7450 + i)
end
ZONE_R5B = makeTestZone({ id = 142, animals = {},
    hutches = { makeTestHutch({ inside = HUTCH_IN_40B }) } })
ANIMAL_ZONES = { ZONE_R5B }
ANIMAL_REMOVED = {}
runTicks(4)
HUTCH_ALIVE_40B = 0
for i = 1, 12 do
    if not HUTCH_IN_40B[i].isGone() then
        HUTCH_ALIVE_40B = HUTCH_ALIVE_40B + 1
    end
end
check(#ANIMAL_REMOVED == 0 and HUTCH_ALIVE_40B == 12,
    "純雞舍內 12 超 2 ⇒ 一隻都不刪（實際刪 " .. #ANIMAL_REMOVED
        .. "、內存活 " .. HUTCH_ALIVE_40B .. "）")

-- ⑥ 沒有老年時幼體優先（損失次小）：13 隻含 3 幼體、上限 10 ⇒ 刪的 3 隻全是幼體
ZONE_R6 = makeTestZone({ id = 151, animals = {} })
for i = 1, 10 do
    ZONE_R6._opts.animals[i] = sow(7500 + i)
end
for i = 11, 13 do
    ZONE_R6._opts.animals[i] = sow(7500 + i, { baby = true })
end
ANIMAL_ZONES = { ZONE_R6 }
ANIMAL_REMOVED = {}
runTicks(4)
BABY_GONE_40 = 0
for i = 11, 13 do
    if ZONE_R6._opts.animals[i].isGone() then
        BABY_GONE_40 = BABY_GONE_40 + 1
    end
end
check(#ANIMAL_REMOVED == 3 and BABY_GONE_40 == 3,
    "超 3 且有 3 幼體 ⇒ 刪的全是幼體（實際刪 " .. #ANIMAL_REMOVED
        .. "、幼體 " .. BABY_GONE_40 .. "）")

-- ⑥b 老年優先：老年不能再懷孕、幾週到幾個月內老死，刪牠損失最小，新生幼體才留得下來接班。
--     13 隻＝8 成年 ＋ 2 老年 ＋ 3 幼體、上限 10 ⇒ 超 3：先刪 2 老年、再刪 1 幼體，成年不動。
--     老年排在走訪序中段：只靠走訪序或幼體優先都刪不到牠們
ZONE_R6B = makeTestZone({ id = 152, animals = {} })
for i = 1, 8 do
    ZONE_R6B._opts.animals[i] = sow(7550 + i)
end
for i = 9, 10 do
    ZONE_R6B._opts.animals[i] = sow(7550 + i, { old = true })
end
for i = 11, 13 do
    ZONE_R6B._opts.animals[i] = sow(7550 + i, { baby = true })
end
ANIMAL_ZONES = { ZONE_R6B }
ANIMAL_REMOVED = {}
runTicks(4)
OLD_GONE_40 = 0
for i = 9, 10 do
    if ZONE_R6B._opts.animals[i].isGone() then
        OLD_GONE_40 = OLD_GONE_40 + 1
    end
end
BABY_GONE_40B = 0
for i = 11, 13 do
    if ZONE_R6B._opts.animals[i].isGone() then
        BABY_GONE_40B = BABY_GONE_40B + 1
    end
end
check(#ANIMAL_REMOVED == 3 and OLD_GONE_40 == 2 and BABY_GONE_40B == 1,
    "超 3、有 2 老年 3 幼體 ⇒ 先刪 2 老年再刪 1 幼體、成年不動（實際刪 " .. #ANIMAL_REMOVED
        .. "、老年 " .. OLD_GONE_40 .. "、幼體 " .. BABY_GONE_40B .. "）")

-- ⑦ 天然 recount：警告輪之後、清除輪之前玩家自己處理掉超額 ⇒ 確認輪重新計數、
--    一隻不清（每輪重新讀取成員清單，沒有跨 tick 候選快照可過期）
ZONE_R7 = makeTestZone({ id = 161, animals = {} })
for i = 1, 15 do
    ZONE_R7._opts.animals[i] = sow(7600 + i)
end
ANIMAL_ZONES = { ZONE_R7 }
ANIMAL_REMOVED = {}
runTicks(1)
check(#ANIMAL_REMOVED == 0, "前提：首輪只警告")
for i = 1, 5 do
    ZONE_R7._opts.animals[i].remove()
end
ANIMAL_REMOVED = {}
runTicks(4)
check(#ANIMAL_REMOVED == 0,
    "警告後玩家自己減到上限 ⇒ 確認輪重數後一隻不清（實際 " .. #ANIMAL_REMOVED .. "）")

-- ⑧ 警告記錄的生命週期：群組整組消失後 key 被回收，重新住滿要**重新走警告輪**，
--    不可沿用過期記錄直接清理
ZONE_R8 = makeTestZone({ id = 171, animals = {} })
for i = 1, 15 do
    ZONE_R8._opts.animals[i] = sow(7700 + i)
end
ANIMAL_ZONES = { ZONE_R8 }
runTicks(1)
for i = 1, 15 do
    ZONE_R8._opts.animals[i].remove()
end
runTicks(2)
for i = 16, 30 do
    ZONE_R8._opts.animals[i] = sow(7700 + i)
end
ANIMAL_REMOVED = {}
runTicks(1)
check(#ANIMAL_REMOVED == 0,
    "群組消失讓警告記錄回收 ⇒ 重新住滿的第一輪只警告、不沿用過期記錄清理（實際刪 "
        .. #ANIMAL_REMOVED .. "）")

ANIMAL_ZONES = {}
ANIMAL_ROSTER = nil
sandbox.AnimalCleanupEnabled = nil
sandbox.AnimalGroupList = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.MaxZoneAnimalsPerGroup = nil
end

-- ===== 情境五十：短暫載入的超標牧場 =====
print()
print("情境五十：短暫載入的超標牧場（一載入就處理、不靠兩個時鐘）")
;(function()
local PER_TICK = MinidoracatCleaner.CONSTANTS.ANIMALS_PER_TICK
onlineRoster = { player }
ANIMAL_ROSTER = {}
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalGroupList = "*"
sandbox.AnimalScanIntervalSeconds = 120

-- 每 tick 推進 ms 毫秒；回傳單一 tick 最多移除幾隻
local function pass(ticks, ms)
    local peak = 0
    for _ = 1, ticks do
        nowMs = nowMs + ms
        local before = #ANIMAL_REMOVED
        runTicks(1)
        peak = math.max(peak, #ANIMAL_REMOVED - before)
    end
    return peak
end

local nextId = 50000
local function herd(atype, count, extra)
    local list = {}
    for i = 1, count do
        nextId = nextId + 1
        local opts = { id = nextId, atype = atype, x = 100, y = 100 }
        for k, v in pairs(extra or {}) do opts[k] = v end
        list[i] = makeTestAnimal(opts)
    end
    return list
end

local function count(list, key)
    local total = 0
    for _, animal in ipairs(list) do
        if not animal.isGone() and (key == nil or animal._opts[key] == true) then
            total = total + 1
        end
    end
    return total
end

-- 20 塊空圈地跑完一輪正式清除，把清除時鐘的下一輪推到 120 秒後；之後才讓動物「載入」。
-- 目標圈地排第 18：偵測要分幾個 tick 才看得到它。回傳目標圈地
local zoneId = 5000
local function arrive(zoneLimit, breedingLimit, opts)
    ANIMAL_ZONES = {}
    runTicks(1)
    local target
    for i = 1, 20 do
        zoneId = zoneId + 1
        local zone = makeTestZone({ id = zoneId, animals = {} })
        if i == 18 then target = zone end
        ANIMAL_ZONES[i] = zone
    end
    sandbox.MaxZoneAnimalsPerGroup = zoneLimit
    sandbox.MaxRanchBreedingPerGroup = breedingLimit
    nowMs = nowMs + 120000
    runTicks(20)
    ANIMAL_REMOVED = {}
    ITEM_STATS_SENT = {}
    for k, v in pairs(opts) do target._opts[k] = v end
    return target
end

-- ① 14 秒路過（每 tick 250 毫秒、56 tick），整段都沒有清除時鐘也沒有 EveryTenMinutes
do
    local rats = herd("rattus", 500, { pregnant = true, pregnancyTime = 7 })
    arrive(40, 20, { animals = rats })
    local peak = pass(8, 250)
    local timers = 0
    for _, rat in ipairs(rats) do
        if not rat.isGone() and rat._opts.pregnancyTime ~= 0 then timers = timers + 1 end
    end
    check(count(rats, "pregnant") == 0,
        "載入 2 秒內 500 胎全取消（剩 " .. count(rats, "pregnant") .. "）")
    check(timers == 0, "還活著的每一隻孕期計時器都清零（沒清的 " .. timers .. " 隻）")
    peak = math.max(peak, pass(48, 250))
    check(#ANIMAL_REMOVED >= 100, "14 秒內就開始清（清了 " .. #ANIMAL_REMOVED .. " 隻）")
    check(peak <= PER_TICK, "單 tick 移除不超過 " .. PER_TICK .. "（峰值 " .. peak .. "）")
    pass(240, 250)
    check(count(rats) <= 80 and count(rats) > 80 - PER_TICK,
        "載入路徑只清到不再超過 2 倍（40×2=80），其餘留給警告（剩 " .. count(rats) .. "）")
end

-- ② 第一次處理之後才補算出來的懷孕（動物數不變）也要取消；觀察窗過後不再一直走訪
do
    local rats = herd("rattus", 60, { pregnant = true })
    arrive(0, 20, { animals = rats })
    pass(40, 250)
    for _, rat in ipairs(rats) do rat._opts.pregnant = true end
    pass(5, 250)
    check(count(rats, "pregnant") == 0, "載入後 10 秒才出現的懷孕 1.25 秒內取消")
    pass(100, 250)
    GETALLDZONES_CALLS = 0
    pass(40, 250)
    check(GETALLDZONES_CALLS == 0,
        "觀察窗過後、時鐘沒到就不再走訪（實際 " .. GETALLDZONES_CALLS .. " 次）")
    -- 相連的 15 塊圈地各自開了觀察窗：走一次就涵蓋全部，過期的要一起丟掉
    arrive(0, 20, {})
    local component = {}
    for i = 1, 15 do
        local zone = ANIMAL_ZONES[i]
        zone._opts.animals = herd("sow", 1)
        component[i] = zone
        zone._opts.component = component
    end
    pass(134, 250)
    GETALLDZONES_CALLS = 0
    pass(40, 250)
    check(GETALLDZONES_CALLS == 0,
        "相連圈地的觀察窗一起結束，不拖尾（實際 " .. GETALLDZONES_CALLS .. " 次）")
end

-- ③ 邊角先載入、過很久才完整載入：補算從完整載入才開始，要重新開一次觀察窗
do
    local rats = herd("rattus", 60)
    local zone = arrive(0, 20, { animals = rats, partial = true })
    pass(160, 250)
    zone._opts.partial = nil
    pass(4, 250)
    for _, rat in ipairs(rats) do rat._opts.pregnant = true end
    pass(5, 250)
    check(count(rats, "pregnant") == 0, "只載入一角之後變完整載入 ⇒ 再處理一次")
    -- 一直停在「只載入一角」，隔很久才一口氣多出一大批
    zone = arrive(0, 20, { animals = herd("rattus", 1), partial = true })
    pass(160, 250)
    rats = herd("rattus", 60, { pregnant = true })
    zone._opts.animals = rats
    pass(12, 250)
    check(count(rats, "pregnant") == 0, "圈地沒完整載入，但一口氣多出一大批 ⇒ 也處理")
    pass(160, 250)
    -- 小幅增加（相連圈地之間走動）不算載入
    for _, rat in ipairs(herd("rattus", 15, { pregnant = true })) do rats[#rats + 1] = rat end
    GETALLDZONES_CALLS = 0
    pass(16, 250)
    check(GETALLDZONES_CALLS == 0, "小幅增加不觸發（實際 " .. GETALLDZONES_CALLS .. " 次）")
end

-- ④ 一般超標（未滿 2 倍）載入時不警告、不清；正式輪照舊先警告、下一輪才清
do
    local pigs = herd("sow", 15)
    arrive(10, 0, { animals = pigs })
    local warns = countAnimalWarn()
    pass(56, 250)
    check(#ANIMAL_REMOVED == 0 and countAnimalWarn() == warns,
        "一般超標載入時不清也不警告（清 " .. #ANIMAL_REMOVED .. "）")
    nowMs = nowMs + 120000
    pass(5, 250)
    check(#ANIMAL_REMOVED == 0 and countAnimalWarn() == warns + 1, "正式輪先警告")
    nowMs = nowMs + 120000
    pass(10, 250)
    check(count(pigs) == 10, "下一輪清到上限（剩 " .. count(pigs) .. "）")
end

-- ⑤ 沒超標、上限 0、逐群組覆寫 0：載入時都不動
do
    local pigs = herd("sow", 2, { pregnant = true })
    arrive(40, 22, { animals = pigs })
    pass(56, 250)
    check(count(pigs, "pregnant") == 2, "2 隻＋兩胎預留 20 = 22 沒超過 ⇒ 懷孕保留")
    pigs = herd("sow", 60, { pregnant = true })
    arrive(20, 0, { animals = pigs })
    pass(8, 250)
    check(count(pigs, "pregnant") == count(pigs) and #ANIMAL_REMOVED > 0,
        "繁殖上限 0 ⇒ 載入時不取消懷孕（清除照舊）")
    pigs = herd("sow", 60, { pregnant = true })
    sandbox.RanchBreedingOverrides = "pig=0"
    sandbox.AnimalZoneLimitOverrides = "pig=0"
    arrive(20, 20, { animals = pigs }) -- 60 隻超過 20 的 2 倍：上一段已證明沒有覆寫時會清
    pass(56, 250)
    check(count(pigs, "pregnant") == 60 and #ANIMAL_REMOVED == 0,
        "逐群組覆寫 0 ⇒ 載入時不抑制也不清")
    sandbox.RanchBreedingOverrides = nil
    sandbox.AnimalZoneLimitOverrides = nil
end

-- ⑥ 地面蛋每 tick 最多發 12 個封包，額度用完下一個 tick 續做；懷孕與巢箱蛋不受額度限制，
--    輪不到的地面蛋名額照扣，不會改拿本來保得住的懷孕來抵
do
    local pigs = herd("sow", 10)
    pigs[1]._opts.pregnant = true
    pigs[1]._opts.pregnancyTime = 5
    -- 巢箱蛋排在地面蛋後面（受精較久），輪到它時地面蛋額度已經用完
    local eggs, nest = {}, {}
    for i = 1, 20 do eggs[i] = makeTestEgg({ hatch = "sow", fertilized = true, fertilizedTime = i }) end
    for i = 1, 30 do nest[i] = makeTestEgg({ hatch = "sow", fertilized = true, fertilizedTime = 100 + i }) end
    local rats = herd("rattus", 100, { pregnant = true })
    for _, animal in ipairs(rats) do pigs[#pigs + 1] = animal end
    arrive(0, 20, { animals = pigs, ground = eggs, hutches = { makeTestHutch({ nests = { nest } }) } })
    for _ = 1, 8 do
        if #ITEM_STATS_SENT == 0 then pass(1, 250) end
    end
    local left = count(rats, "pregnant")
    for _, egg in ipairs(nest) do left = left + (egg._opts.fertilized and 1 or 0) end
    check(#ITEM_STATS_SENT == 12, "地面蛋一個 tick 最多 12 顆（實際 " .. #ITEM_STATS_SENT .. "）")
    check(left == 0, "同一個 tick 100 胎與 30 顆巢箱蛋已全取消（剩 " .. left .. "）")
    pass(1, 250)
    check(#ITEM_STATS_SENT == 20, "下一個 tick 就接著做完 20 顆（實際 " .. #ITEM_STATS_SENT .. "）")
    check(pigs[1]._opts.pregnant == true,
        "10 隻＋一胎 10＋50 顆蛋、上限 20 ⇒ 只取消蛋，懷孕保留")
    -- 兩座農場同時有地面蛋：額度共用，不是各自一份
    arrive(0, 5, {})
    for i = 18, 19 do
        local more = {}
        for k = 1, 15 do more[k] = makeTestEgg({ hatch = "sow", fertilized = true, fertilizedTime = k }) end
        ANIMAL_ZONES[i]._opts.animals = herd("sow", 5)
        ANIMAL_ZONES[i]._opts.ground = more
    end
    local peak = 0
    for _ = 1, 16 do
        local before = #ITEM_STATS_SENT
        pass(1, 250)
        peak = math.max(peak, #ITEM_STATS_SENT - before)
    end
    check(peak == 12 and #ITEM_STATS_SENT == 30,
        "兩座合計每 tick 最多 12 顆、最後都做完（峰值 " .. peak .. "、共 " .. #ITEM_STATS_SENT .. "）")
end

-- ⑦ 刪除前重數：清到一半另一半農場卸載，剩下的已不超過 2 倍 ⇒ 立刻停手
do
    local near, far = herd("sow", 23), herd("sow", 27)
    local a = arrive(20, 0, { animals = near })
    local b = ANIMAL_ZONES[19]
    b._opts.animals = far
    a._opts.component = { a, b }
    b._opts.component = { a, b }
    for _ = 1, 8 do
        if #ANIMAL_REMOVED == 0 then pass(1, 250) end
    end
    check(#ANIMAL_REMOVED == PER_TICK, "前提：兩塊合計 50 隻、上限 20 ⇒ 載入就開始清")
    b._opts.animals = {}
    pass(20, 250)
    check(#ANIMAL_REMOVED == PER_TICK,
        "另一塊卸載後只剩 " .. count(near) .. " 隻 ⇒ 不再刪（共刪 " .. #ANIMAL_REMOVED .. "）")
end

-- ⑧ 同一座農場兩種動物：豬已確認、正在清；雞這一輪才超標，只能先警告。
--    目標排第一塊：只清得完一部分的農場在游標 0 時，下一 tick 也要接著清
do
    local pigs, hens = herd("sow", 19), herd("hen", 0)
    arrive(10, 0, {})
    ANIMAL_ZONES[1]._opts.animals = pigs
    nowMs = nowMs + 120000
    pass(5, 250)
    for _, hen in ipairs(herd("hen", 15)) do
        hens[#hens + 1] = hen
        pigs[#pigs + 1] = hen
    end
    nowMs = nowMs + 120000
    local warns = countAnimalWarn()
    pass(10, 250)
    check(countAnimalWarn() == warns + 1, "同一輪走訪好幾次，雞只警告一次")
    check(count(hens) == 15, "這一輪才警告的雞，同一輪不清（剩 " .. count(hens) .. "）")
    check(count(pigs) - count(hens) == 10,
        "已確認的豬在同一輪清到上限（剩 " .. count(pigs) - count(hens) .. "）")
    nowMs = nowMs + 120000
    pass(10, 250)
    check(count(hens) == 10, "下一輪雞才清到上限（剩 " .. count(hens) .. "）")
end

-- ⑨ 一座爆量農場清很久，別座的正式清除照樣走完；同時單 tick 合計不超過共用額度
do
    local many, few = herd("rattus", 700), herd("sow", 15)
    sandbox.AnimalScanIntervalSeconds = 10
    arrive(10, 0, { animals = few })
    ANIMAL_ZONES[2]._opts.animals = many
    -- 同一座還有第二種爆量動物：額度被第一種用完時，不能誤記成「一隻都刪不了」
    for _, hen in ipairs(herd("hen", 60)) do many[#many + 1] = hen end
    local protected = countLogEvent("animal_protected_over")
    local peak = pass(100, 250)
    check(countLogEvent("animal_protected_over") == protected, "額度用完不算「一隻都刪不了」")
    check(count(few) == 10, "爆量農場清到一半，後面那座已清到上限（剩 " .. count(few) .. "）")
    check(count(many) > 300 and count(many) < 600,
        "活性：爆量農場同時也在清、還沒清完（760 隻剩 " .. count(many) .. "）")
    check(peak == PER_TICK, "單 tick 合計 ≤ " .. PER_TICK .. "（峰值 " .. peak .. "）")
    -- 清到一半關掉：立刻停；圈地被刪掉也停
    sandbox.AnimalCleanupEnabled = false
    local stopped = #ANIMAL_REMOVED
    pass(5, 250)
    check(#ANIMAL_REMOVED == stopped, "清到一半關掉總開關 ⇒ 立刻停")
    sandbox.AnimalCleanupEnabled = true
    pass(20, 250)
    check(#ANIMAL_REMOVED > stopped, "活性：重新開啟後接著清")
    table.remove(ANIMAL_ZONES, 2)
    stopped = #ANIMAL_REMOVED
    pass(20, 250)
    check(#ANIMAL_REMOVED == stopped, "圈地被玩家刪掉 ⇒ 不再清那座的動物")
    sandbox.AnimalScanIntervalSeconds = 120
end

-- ⑩ 走訪一次要 40 毫秒的大農場：治理最多占兩成時間，但清除不停
do
    local rats = herd("rattus", 300)
    local zone = arrive(10, 0, { animals = rats })
    local ground = zone.getFoodOnGround
    zone.getFoodOnGround = function(self)
        nowMs = nowMs + 40
        return ground(self)
    end
    pass(5, 60)
    local started = nowMs
    GETALLDZONES_CALLS = 0
    pass(100, 60)
    local share = GETALLDZONES_CALLS * 40 / (nowMs - started)
    check(share <= 0.21, string.format("走訪占用不超過兩成（實際 %.0f%%）", share * 100))
    check(GETALLDZONES_CALLS >= 20 and #ANIMAL_REMOVED >= 60,
        "活性：照樣持續清（走訪 " .. GETALLDZONES_CALLS .. " 次、清 " .. #ANIMAL_REMOVED .. " 隻）")
    -- 再來一座一樣貴的：不擠在同一個 tick
    local second = ANIMAL_ZONES[3]
    second._opts.animals = herd("sow", 300)
    second.getFoodOnGround = zone.getFoodOnGround
    local walks = 0
    for _ = 1, 100 do
        GETALLDZONES_CALLS = 0
        pass(1, 60)
        walks = math.max(walks, GETALLDZONES_CALLS)
    end
    check(walks == 1, "兩座貴的農場不擠在同一個 tick（單 tick 最多走訪 " .. walks .. " 座）")
    check(count(second._opts.animals) < 300 and count(rats) < 300 - 102, "活性：兩座都在清")
end

-- ⑪ 正式輪正在清一座要清很久的一般超標農場（400 隻、上限 200）
do
    sandbox.AnimalZoneLimitOverrides = "pig=200"
    -- 這時載入一座超過 2 倍的：兩邊輪流用移除額度，不能等前一座清完
    local pigs, rats = herd("sow", 400), herd("rattus", 60)
    local target = arrive(10, 0, {})
    ANIMAL_ZONES[2]._opts.animals = pigs
    nowMs = nowMs + 120000
    pass(6, 250)
    nowMs = nowMs + 120000
    pass(4, 250)
    target._opts.animals = rats
    local ratsBefore, pigsBefore = count(rats), count(pigs)
    local peak = pass(24, 250)
    check(count(rats) <= ratsBefore - 15 and count(pigs) <= pigsBefore - 15 and count(pigs) > 200,
        "剛載入的與正在清的同時有進度（老鼠剩 " .. count(rats) .. "、豬剩 " .. count(pigs) .. "）")
    check(peak == PER_TICK, "兩邊合計單 tick 仍 ≤ " .. PER_TICK .. "（峰值 " .. peak .. "）")
    -- 同一座同時有爆量與一般超標：交給優先處理，正式輪照樣走到後面那座
    local hens = herd("hen", 15)
    local both = herd("sow", 400)
    for _, rat in ipairs(herd("rattus", 700)) do both[#both + 1] = rat end
    target = arrive(10, 0, { animals = hens })
    ANIMAL_ZONES[2]._opts.animals = both
    nowMs = nowMs + 120000
    pass(30, 250)
    nowMs = nowMs + 120000
    pass(30, 250)
    check(count(hens) == 10, "前面那座同時有兩種超標，後面那座照樣清到上限（剩 " .. count(hens) .. "）")
    sandbox.AnimalZoneLimitOverrides = nil
end

-- ⑫ 很多座同時載入：每座都要在一兩秒內再看一次，不能一個 tick 只看一座
do
    arrive(0, 20, {})
    local all = {}
    for i = 1, 16 do
        local rats = herd("rattus", 30)
        ANIMAL_ZONES[i]._opts.animals = rats
        for _, rat in ipairs(rats) do all[#all + 1] = rat end
    end
    pass(40, 250)
    for _, rat in ipairs(all) do rat._opts.pregnant = true end
    pass(8, 250)
    check(count(all, "pregnant") == 0,
        "16 座同時在觀察窗內，新的懷孕 2 秒內全取消（剩 " .. count(all, "pregnant") .. "）")
end

-- ⑬ 座標壞掉的動物不刪，但載入路徑也要留下診斷，而且不洗紀錄
do
    local rats = herd("rattus", 24)
    rats[25] = herd("rattus", 1, { x = 0 / 0 })[1]
    local before = countLogEvent("animal_nan")
    arrive(10, 0, { animals = rats })
    pass(56, 250)
    check(#ANIMAL_REMOVED > 0 and not rats[25].isGone(), "座標 NaN 的留著、其他照清")
    check(countLogEvent("animal_nan") == before + 1,
        "NaN 診斷同一輪只記一次（實際 " .. countLogEvent("animal_nan") - before .. "）")
end

-- ⑭ 剛清到上限、下一輪前又超標：重新警告，不沿用舊警告直接清；警告後服主改了上限也一樣
do
    local pigs = herd("sow", 15)
    arrive(10, 0, { animals = pigs })
    local function round()
        nowMs = nowMs + 120000
        pass(10, 250)
    end
    local warns = countAnimalWarn()
    round()
    round()
    check(count(pigs) == 10 and countAnimalWarn() == warns + 1, "前提：警告一次後清到上限")
    for _, pig in ipairs(herd("sow", 5)) do pigs[#pigs + 1] = pig end
    round()
    check(count(pigs) == 15 and countAnimalWarn() == warns + 2,
        "清到上限後又超標 ⇒ 重新警告、這一輪不清（剩 " .. count(pigs) .. "）")
    sandbox.MaxZoneAnimalsPerGroup = 8
    round()
    check(count(pigs) == 15 and countAnimalWarn() == warns + 3,
        "警告後調低上限 ⇒ 照新上限重新警告、這一輪不清（剩 " .. count(pigs) .. "）")
    round()
    check(count(pigs) == 8 and countAnimalWarn() == warns + 3,
        "下一輪才清到新上限（剩 " .. count(pigs) .. "）")
end

ANIMAL_ZONES = {}
runTicks(1)
ANIMAL_ROSTER = nil
sandbox.AnimalCleanupEnabled = nil
sandbox.AnimalGroupList = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.MaxZoneAnimalsPerGroup = nil
sandbox.MaxRanchBreedingPerGroup = nil
end)()

-- ===== 情境四十一：清單產生器直通沙盒 =====
-- SP 修改本機，MP 只改送出去的副本；玩家在伺服器廣播前可能再開一個視窗。
-- 不開 UI（createChildren 不跑），以 minimal instance 直測邏輯方法。
print()
print("情境四十一：清單產生器直通沙盒（token WYSIWYG、權限 gate、vanilla 封包鏈）")
do
check(MinidoracatCleaner.tokenKey("rat=5") == "rat", "tokenKey：覆寫 token 取 = 前段")
check(MinidoracatCleaner.tokenKey("rat =5") == "rat", "tokenKey：= 前空白剝除")
check(MinidoracatCleaner.tokenKey("Base.Log") == "Base.Log", "tokenKey：membership token 原樣")
check(MinidoracatCleaner.tokenKey("=5") == "", "tokenKey：畸形 token 取空 key 不炸")
check(MinidoracatCleaner.buildLimitToken("rat", "20") == "rat=20", "buildLimitToken：合法整數")
check(MinidoracatCleaner.buildLimitToken("rat", " 7 ") == "rat=7", "buildLimitToken：容忍前後空白")
check(MinidoracatCleaner.buildLimitToken("rat", "-1") == nil, "buildLimitToken：負數拒絕")
check(MinidoracatCleaner.buildLimitToken("rat", "abc") == nil, "buildLimitToken：非數字拒絕")
check(MinidoracatCleaner.buildLimitToken("rat", "2.5") == nil, "buildLimitToken：小數拒絕")
check(MinidoracatCleaner.buildLimitToken("rat", "9999999") == nil, "buildLimitToken：超出 1000000 拒絕")
check(MinidoracatCleaner.buildLimitToken("rat", "") == nil, "buildLimitToken：空字串拒絕")

-- 環境 stub：SP 起步；apply 鏈全部可觀測
local realIsClient41, realIsServer41 = isClient, isServer
local realGetSandboxOptions41 = getSandboxOptions
local realSandboxOptions41, realCapability41 = SandboxOptions, Capability
PICKER_SET_CALLS = {}
local packets = {}
PICKER_HALO = {}
PICKER_HAS_CAP = false
PICKER_VALUE_TEXT = ""
PICKER_KNOWN_OPTIONS = {
    ["MinidoracatCleanerFor42.AnimalLimitOverrides"] = true,
    ["MinidoracatCleanerFor42.ProtectList"] = true,
}
local live41 = { values = {} }
function live41:getOptionByName(name)
    if not PICKER_KNOWN_OPTIONS[name] then return nil end
    return { getTranslatedName = function() return "名稱:" .. name end, toTable = function(_, vars)
        vars.MinidoracatCleanerFor42[name:match("%.(.+)$")] = live41.values[name]
    end }
end
function live41:set(name, value)
    PICKER_SET_CALLS[#PICKER_SET_CALLS + 1] = { name = name, value = value }
    self.values[name] = value
end
function getSandboxOptions() return live41 end
local function receive41(key, value)
    local name = "MinidoracatCleanerFor42." .. key
    live41.values[name] = value
    live41:getOptionByName(name):toTable(SandboxVars)
end
SandboxOptions = {
    new = function()
        return {
            copyValuesFrom = function(self, live)
                for key, value in pairs(live.values) do self[key] = value end
            end,
            set = function(self, name, value) self[name] = value end,
            sendToServer = function(self) packets[#packets + 1] = self end,
        }
    end,
}
Capability = { SandboxOptions = "SandboxOptions" }
isClient = function() return false end
isServer = function() return false end

local pickerPlayer = {
    getRole = function()
        return { hasCapability = function(_, cap)
            return PICKER_HAS_CAP == true and cap == Capability.SandboxOptions
        end }
    end,
    setHaloNote = function(_, message) PICKER_HALO[#PICKER_HALO + 1] = tostring(message) end,
}

local function makePicker(mode)
    local p = setmetatable({
        playerObj = pickerPlayer,
        mode = mode,
        targetDef = nil,
        selectedValues = {},
        selectedSet = {},
        listCheckedSet = {},
        listCheckedCount = 0,
        resultCheckedSet = {},
        resultCheckedCount = 0,
        lastSearchText = "",
        width = 1240,
    }, { __index = MinidoracatCleanerPicker })
    p.searchEntry = { getText = function() return "" end, setText = function() end }
    p.valueEntry = { getText = function() return PICKER_VALUE_TEXT end, setVisible = function() end,
        setEditable = function() end }
    p.valueLabel = { setVisible = function() end }
    p.applyButton = { setEnable = function(self, enabled) self.enable = enabled end }
    p.setValueButton = { setTitle = function() end, setEnable = function() end, setVisible = function() end }
    p.removeButton = { setTitle = function() end, setEnable = function() end }
    p.addButton = { setTitle = function() end, setEnable = function() end }
    p.listTitleLabel = { setName = function() end }
    p.resultsList = { isVirtual = true, setItems = function() end }
    p.selectedList = { isVirtual = true, setItems = function() end }
    return p
end

-- ① 預載：現值切逗號成原始 token，原樣保留（不解析關鍵字、不 canonical 化——
--    ProtectList 的關鍵字 token 無法無損反解，整值寫回時必須原樣通過）
sandbox.AnimalLimitOverrides = "rat=5, 手寫token ,cow=2"
local picker = makePicker("animals")
check(picker:computeApplyAllowed(), "SP 直接允許套用（無連線守門）")
picker:applyTargetSelection({ key = "AnimalLimitOverrides", mode = "animals", withValue = true })
check(#picker.selectedValues == 3
    and picker.selectedValues[1] == "rat=5"
    and picker.selectedValues[2] == "手寫token"
    and picker.selectedValues[3] == "cow=2",
    "預載現值為原始 token（手寫 token 原樣保留）")

-- ② 上方勾選→批量加入：覆寫目標用上限值欄現值組 token，同 group 原位替換；
--    加入後勾選清空
PICKER_VALUE_TEXT = "9"
picker:onResultClick({ value = "rat" })
check(picker.resultCheckedCount == 1, "點結果列＝勾選")
picker:onResultClick({ value = "rat" })
check(picker.resultCheckedCount == 0, "再點一次＝取消勾選（結果清單）")
picker:onResultClick({ value = "rat" })
picker:onAddChecked()
check(#picker.selectedValues == 3 and picker.selectedValues[1] == "rat=9",
    "批量加入：同 group 原位替換保序（rat=5 → rat=9）")
check(picker.resultCheckedCount == 0 and picker.resultCheckedSet["rat"] == nil,
    "批量加入後勾選清空")

-- ③ 非法上限值：整批不加入＋錯誤提示＋勾選保留（改好數值再按一次；
--    多選原子性——一個非法全不加）
PICKER_VALUE_TEXT = "abc"
picker:onResultClick({ value = "pig" })
picker:onResultClick({ value = "chicken" })
check(picker.resultCheckedCount == 2, "結果清單多選累積")
local haloBase = #PICKER_HALO
picker:onAddChecked()
check(#picker.selectedValues == 3, "非法上限值整批不加入")
check(#PICKER_HALO == haloBase + 1
    and PICKER_HALO[#PICKER_HALO]:find("BadValue", 1, true) ~= nil,
    "非法上限值有錯誤提示")
check(picker.resultCheckedCount == 2, "非法值不清勾選（修正數值後不必重勾）")
PICKER_VALUE_TEXT = "4"
picker:onAddChecked()
check(#picker.selectedValues == 5
    and picker.selectedValues[4] == "chicken=4"
    and picker.selectedValues[5] == "pig=4",
    "修正數值後批量加入成功（字母序 deterministic）")

-- ④ 下方清單勾選＋批量設值：點列＝勾選/取消；「設定數值」把勾選項的 group
--    全部改成值欄數值（原子性：非法整批不動、勾選保留）
picker:onSelectedClick({ value = "rat=9" })
check(picker.listCheckedCount == 1, "點目前清單列＝勾選")
picker:onSelectedClick({ value = "rat=9" })
check(picker.listCheckedCount == 0, "再點一次＝取消勾選")
picker:onSelectedClick({ value = "rat=9" })
picker:onSelectedClick({ value = "手寫token" })
check(picker.listCheckedCount == 2, "多選勾選累積")
PICKER_VALUE_TEXT = "abc"
haloBase = #PICKER_HALO
picker:onSetValueChecked()
check(picker.selectedValues[1] == "rat=9" and #PICKER_HALO == haloBase + 1,
    "批量設值遇非法數值：整批不動＋錯誤提示")
check(picker.listCheckedCount == 2, "非法設值不清勾選（改好數值再按一次）")
PICKER_VALUE_TEXT = "7"
picker:onSetValueChecked()
check(picker.selectedValues[1] == "rat=7"
    and picker.selectedValues[2] == "手寫token=7"
    and picker.selectedValues[3] == "cow=2",
    "批量設值：勾選項全部改值且原位保序")
check(picker.listCheckedCount == 0, "設值後勾選清空")

-- ⑤ 批量移除勾選項（一次移掉三項）
picker:onSelectedClick({ value = "cow=2" })
picker:onSelectedClick({ value = "chicken=4" })
picker:onSelectedClick({ value = "pig=4" })
picker:onRemoveChecked()
check(#picker.selectedValues == 2 and picker.selectedSet["cow"] == nil,
    "批量移除勾選項（selectedSet 的 key 一起清）")

-- ⑥ SP 套用：本地 set 整值寫回，不送封包
picker:onApply()
check(#PICKER_SET_CALLS == 1
    and PICKER_SET_CALLS[1].name == "MinidoracatCleanerFor42.AnimalLimitOverrides"
    and PICKER_SET_CALLS[1].value == "rat=7,手寫token=7",
    "SP 套用：token join 整值寫回沙盒選項")
check(#packets == 0 and sandbox.AnimalLimitOverrides == "rat=7,手寫token=7",
    "SP 清理程式立即讀到新值，不送 server")

-- ⑦ 無權限、開窗後撤權：就算直接叫 handler，也不可先改本地或發送。
isClient = function() return true end
receive41("AnimalLimitOverrides", "rat=5")
receive41("ProtectList", "Base.Log, 關鍵字log")
local animalTarget = picker.targetDef
local animalKey = "MinidoracatCleanerFor42.AnimalLimitOverrides"
local protectKey = "MinidoracatCleanerFor42.ProtectList"
local denied = makePicker("animals")
denied:applyTargetSelection(animalTarget)
denied:onClear()
haloBase = #PICKER_HALO
denied:onApply()
check(not denied.applyButton.enable and #PICKER_SET_CALLS == 1 and #packets == 0
    and #PICKER_HALO == haloBase + 1 and sandbox.AnimalLimitOverrides == "rat=5" and live41.values[animalKey] == "rat=5",
    "一般玩家不能套用")
PICKER_HAS_CAP = true
denied:applyTargetSelection(animalTarget)
check(denied.applyButton.enable, "取得沙盒權限後可套用")
PICKER_HAS_CAP = false
denied:onClear()
haloBase = #PICKER_HALO
denied:onApply()
check(not denied.applyButton.enable and #PICKER_SET_CALLS == 1 and #packets == 0
    and #PICKER_HALO == haloBase + 1 and sandbox.AnimalLimitOverrides == "rat=5" and live41.values[animalKey] == "rat=5"
    and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerNoPermission",
    "開窗後撤權：按鈕停用、提示無權限、不寫入")

-- ⑧ MP 有權限：原版整包，不能先改 live 或將送出當成伺服器已套用。
denied:upsertToken("rat=7")
denied:upsertToken("手寫token=7")
PICKER_HAS_CAP = true
denied.getWidth = function() return 1240 end
denied.getHeight = function() return 640 end
denied.titleBarHeight = function() return 20 end
denied.drawRect = function() end
denied:prerender()
check(denied.applyButton.enable and not denied.applyButton.tooltip
    and table.concat(denied.selectedValues, ",") == "rat=7,手寫token=7",
    "同窗復權保留草稿並恢復按鈕")
denied:onApply()
check(#PICKER_SET_CALLS == 1 and #packets == 1 and packets[1][animalKey] == "rat=7,手寫token=7"
    and packets[1][protectKey] == sandbox.ProtectList, "MP 僅改副本，保留其餘選項")
check(PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerSubmitted", "MP 只提示送出")

-- ⑨ 未宣告的沙盒選項：getOptionByName 先擋（set 對未知名拋 IllegalArgumentException，
--    SandboxOptions.java:572-583——殘留 UI 撞上未載入本 MOD 宣告的存檔不可炸）
picker:applyTargetSelection({ key = "NotDeclared", mode = "animals" })
haloBase = #PICKER_HALO
picker:onApply()
check(#PICKER_SET_CALLS == 1 and #packets == 1, "未宣告選項：不寫不送")
check(#PICKER_HALO == haloBase + 1
    and PICKER_HALO[#PICKER_HALO]:find("ApplyFailed", 1, true) ~= nil,
    "未宣告選項有失敗提示")

-- ⑩ membership 目標：預載＋批量勾選加入＋去重＋整值寫回（手寫關鍵字 token 無損）
local picker2 = makePicker("items")
picker2:applyTargetSelection({ key = "ProtectList", mode = "items" })
check(#picker2.selectedValues == 2, "membership 目標預載現值")
picker2:onResultClick({ value = "Base.Axe" })
picker2:onResultClick({ value = "Base.Hammer" })
picker2:onAddChecked()
check(#picker2.selectedValues == 4, "membership 批量勾選加入")
picker2:onResultClick({ value = "Base.Axe" })
picker2:onAddChecked()
check(#picker2.selectedValues == 4, "membership 重複加入去重（upsert）")
picker2:onApply()
check(#packets == 1 and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerPending",
    "重開視窗仍擋下未同步時的跨清單送出")
local reopened = makePicker("animals")
reopened:applyTargetSelection(animalTarget)
check(table.concat(reopened.selectedValues, ",") == packets[1][animalKey], "同步前重開同一清單從已送出草稿繼續")
receive41("AnimalLimitOverrides", packets[1][animalKey])
picker2:onApply()
check(#packets == 2 and packets[2][protectKey] == "Base.Log,關鍵字log,Base.Axe,Base.Hammer"
    and packets[2][animalKey] == sandbox.AnimalLimitOverrides,
    "同步後再送：保留前一筆覆寫與手寫關鍵字順序")

-- ⑪ 全選/取消：結果清單只動「可見項」且翻轉語意（全勾→全取消、否則補滿）；
--    目前清單同一套
picker2.shownEntries = { { value = "Base.Saw" }, { value = "Base.Screwdriver" } }
picker2:onToggleAllResults()
check(picker2.resultCheckedCount == 2, "全選：可見結果全勾")
picker2:onResultClick({ value = "Base.Saw" })
picker2:onToggleAllResults()
check(picker2.resultCheckedCount == 2, "部分勾選時全選＝補到全滿")
picker2:onToggleAllResults()
check(picker2.resultCheckedCount == 0, "已全勾時再按＝全取消")
picker2:onToggleAllList()
check(picker2.listCheckedCount == #picker2.selectedValues and picker2.listCheckedCount > 0,
    "目前清單全選（" .. tostring(picker2.listCheckedCount) .. " 項）")
picker2:onToggleAllList()
check(picker2.listCheckedCount == 0, "目前清單再按＝全取消")

-- ⑩ 目標缺席（防禦分支）：Apply 不動作
picker2.targetDef = nil
local setBase = #PICKER_SET_CALLS
picker2:onApply()
check(#PICKER_SET_CALLS == setBase and #packets == 2, "無目標時不寫沙盒")

-- 同一目標切回、同值重按、已回播後又被另一筆設定取代。
reopened:applyTargetSelection({ key = "ProtectList", mode = "items" })
reopened:applyTargetSelection(animalTarget)
reopened:applyTargetSelection({ key = "ProtectList", mode = "items" })
reopened:upsertToken("Base.Nails")
reopened:onApply()
receive41("ProtectList", packets[2][protectKey])
reopened:onApply()
check(#packets == 3 and packets[3][protectKey] == "Base.Log,關鍵字log,Base.Axe,Base.Hammer,Base.Nails",
    "同步前切走再切回，重試保留兩次新增")
receive41("ProtectList", live41.values[protectKey] .. ",Base.Nails")
reopened:onApply()
check(#packets == 3 and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerUnchanged",
    "同值不重送也不宣稱已存檔")
reopened:upsertToken("Base.Pen")
local oldTicks = #tickHandlers
reopened:onApply()
receive41("ProtectList", live41.values[protectKey] .. ",Base.Pen")
if #tickHandlers > oldTicks then tickHandlers[#tickHandlers]() end
receive41("ProtectList", "Base.Pencil")
reopened:onApply()
check(#packets == 4 and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerStale",
    "舊草稿不可覆蓋後來的設定")
reopened:applyTargetSelection(animalTarget)
reopened:onClear()
reopened:onApply()
check(#packets == 5 and packets[5][protectKey] == "Base.Pencil",
    "觀察回播後再有變更不鎖住其他清單")
receive41("AnimalLimitOverrides", "")
if #tickHandlers > oldTicks then tickHandlers[#tickHandlers]() end

-- 別人先送出同一份草稿：提示同值後以現值為新基準，同窗續編可送；之後又被改走仍擋下
local same = makePicker("items")
same:applyTargetSelection({ key = "ProtectList", mode = "items" })
same:upsertToken("Base.Saw")
receive41("ProtectList", "Base.Pencil,Base.Saw")
same:onApply()
check(#packets == 5 and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerUnchanged",
    "別人先送出同一份草稿時不重送")
same:upsertToken("Base.Rope")
oldTicks = #tickHandlers
same:onApply()
check(#packets == 6 and packets[6][protectKey] == "Base.Pencil,Base.Saw,Base.Rope",
    "同值後以現值為新基準，同窗續編可送出")
receive41("ProtectList", "Base.Pencil,Base.Saw,Base.Rope")
if #tickHandlers > oldTicks then tickHandlers[#tickHandlers]() end
same:upsertToken("Base.Nails")
receive41("ProtectList", "Base.Pencil")
same:onApply()
check(#packets == 6 and PICKER_HALO[#PICKER_HALO] == "IGUI_MinidoracatCleaner_PickerStale",
    "續編送出後清單又被別人改回時擋下舊草稿")

-- ⑫ 清單太長（卡 #579）：引擎把一個字串存成 short 長度＋UTF-8，超過 32767 bytes 讀取端就錯位
--    （2026-12-24 實機：清單變空或只剩開頭、設定沒套用，單機可能整份變回預設）。送出前擋下，草稿與現值都不動
;(function()
    local realGetText, realByte, realGetPlayer = getText, string.byte, getPlayer
    getPlayer = function() return pickerPlayer end
    getText = function(key, ...) return table.concat({ key, ... }, "|") end
    local function lastHalo() return PICKER_HALO[#PICKER_HALO] end
    local function draft(fill)
        local w = makePicker("items")
        w:applyTargetSelection({ key = "ProtectList", mode = "items" })
        w:onClear()
        w:upsertToken("Base.Log")
        w:upsertToken(fill)
        return w
    end
    receive41("ProtectList", "Base.Log")
    local over, legal = string.rep("a", 32767 - 8), string.rep("a", 32767 - 9)

    local w = draft(over)
    w:onApply()
    check(#packets == 6 and live41.values[protectKey] == "Base.Log" and sandbox.ProtectList == "Base.Log",
        "MP 超過 1 byte：不送封包、設定沒動")
    check(lastHalo() == "IGUI_MinidoracatCleaner_TextTooLong|名稱:" .. protectKey .. "|32768|32767|1",
        "提示寫出哪一欄、目前、上限與超出的位元組數（" .. tostring(lastHalo()) .. "）")
    check(#w.selectedValues == 2 and w.selectedValues[2] == over and w.loadedValue == "Base.Log", "擋下後草稿保留")
    w:onClear()
    w:upsertToken("Base.Log")
    w:upsertToken(legal)
    w:onApply()
    check(#packets == 7 and #packets[7][protectKey] == 32767, "同一個視窗縮到剛好 32767 bytes 可以送出（沒有卡在等同步）")
    receive41("ProtectList", packets[7][protectKey] or "")
    if #tickHandlers > oldTicks then tickHandlers[#tickHandlers]() end
    receive41("ProtectList", "Base.Log")

    isClient = function() return false end
    local sets = #PICKER_SET_CALLS
    draft(over):onApply()
    check(#PICKER_SET_CALLS == sets and sandbox.ProtectList == "Base.Log", "單機超過 1 byte：不寫入")
    draft(legal):onApply()
    check(#PICKER_SET_CALLS == sets + 1 and #sandbox.ProtectList == 32767, "單機剛好 32767 bytes 照常套用")

    -- Kahlua 的字串是 UTF-16：# 與 string.byte 都以碼元計。標準 Lua 用等長佔位字串＋替換 string.byte 模擬
    local function bytesOf(...)
        local units = { ... }
        string.byte = function(_, i) return units[i] end
        local total = MinidoracatCleanerPicker.utf8Bytes(string.rep("x", #units))
        string.byte = realByte
        return total
    end
    check(bytesOf(0x41, 0x7F) == 2 and bytesOf(0x80, 0x7FF) == 4 and bytesOf(0x800, 0x5B50, 0xD7FF, 0xE000, 0xFFFF) == 15,
        "UTF-8 位元組數：1／2／3 byte 的邊界")
    check(bytesOf(0xD83D, 0xDE00) == 4 and bytesOf(0xD800) >= 1 and bytesOf(0xDFFF) >= 1,
        "代理對合計 4 bytes；孤立代理只會高估，不會漏擋")

    -- 原版管理員沙盒面板：包住套用鈕。過長就提示、面板不關、不呼叫原版（單機原版會逐項直接寫入）
    local applied = PANEL_APPLIED
    local function opt(name, kind)
        return { getName = function() return name end, getType = function() return kind end,
            getTranslatedName = function() return "名稱:" .. name end }
    end
    local opts = { opt("Zombies", "enum"), opt("WorldItemRemovalList", "string"), opt("Other.List", "text"), opt("NoControl", "string") }
    local function box(text) return { getText = function() return text end } end
    local function panel(first, second)
        return setmetatable({
            options = { getNumOptions = function() return #opts end, getOptionByIndex = function(_, i) return opts[i + 1] end },
            controls = { Zombies = {}, WorldItemRemovalList = box(first), ["Other.List"] = box(second) },
        }, { __index = ISServerSandboxOptionsUI })
    end
    local ok = string.rep("a", 32767)
    for _, mode in ipairs({ "單機", "多人" }) do
        isClient = function() return mode == "多人" end
        local base, halos = #applied, #PICKER_HALO
        panel(ok, ok):onButtonApply("btn")
        check(#applied == base + 1 and applied[#applied][2] == "btn" and #PICKER_HALO == halos,
            mode .. "原版面板：每欄都在 32767 以內照原版套用一次")
        local p = panel(ok .. "a", "x")
        p:onButtonApply("btn")
        check(#applied == base + 1 and lastHalo() == "IGUI_MinidoracatCleaner_TextTooLong|名稱:WorldItemRemovalList|32768|32767|1",
            mode .. "原版面板：文字欄過長就不套用，提示點名是哪一欄")
        p.controls.WorldItemRemovalList = box(ok)
        p:onButtonApply("btn")
        check(#applied == base + 2 and applied[#applied][1] == p, mode .. "原版面板：同一個面板縮短後可以再套用")
        panel("x", ok .. "abc"):onButtonApply("btn")
        check(#applied == base + 2 and lastHalo() == "IGUI_MinidoracatCleaner_TextTooLong|名稱:Other.List|32770|32767|3",
            mode .. "原版面板：其他 MOD 的欄位過長也會弄壞整包，一樣擋下")
        string.byte = function() return 0x5B50 end
        panel(string.rep("x", 10923), "x"):onButtonApply("btn")
        string.byte = realByte
        check(#applied == base + 2 and lastHalo() == "IGUI_MinidoracatCleaner_TextTooLong|名稱:WorldItemRemovalList|32769|32767|2",
            mode .. "中文以位元組算：10923 個字＝32769 bytes 要擋（遊戲裡 # 只有 10923）")
    end
    getText, getPlayer = realGetText, realGetPlayer
end)()

-- ⑬ 同名零件（卡 #579）：帶車型的名稱只給清單顯示，寫進設定的仍是物品 ID
;(function()
    local realAll, realName = getAllItems, getItemName
    local models = { ["Base.BigGasTank1"] = "Standard", ["Base.BigGasTank2"] = "Heavy-Duty", ["Base.BigGasTank3"] = "Sports Vehicle" }
    local scripts = {}
    for _, ft in ipairs({ "Base.BigGasTank1", "Base.BigGasTank2", "Base.BigGasTank3", "Base.NoName" }) do
        scripts[#scripts + 1] = { getFullName = function() return ft end, getDisplayName = function() return "Script " .. ft end }
    end
    getAllItems = function() return javaList(scripts) end
    getItemName = function(ft) return models[ft] and ("Gas Tank - Big (" .. models[ft] .. ")") or "" end
    local entries, seen, names = makePicker("items"):getItemEntries(), {}, 0
    for _, e in ipairs(entries) do
        if not seen[e.text] then names = names + 1 end
        seen[e.text] = e
    end
    local sports = seen["Gas Tank - Big (Sports Vehicle)"]
    check(#entries == 4 and names == 4, "同一零件三種車型在清單上名稱不同")
    check(sports and sports.value == "Base.BigGasTank3" and sports.search:find("sports vehicle", 1, true) ~= nil,
        "可以搜尋車型；加入的仍是物品 ID")
    check(seen["Script Base.NoName"] ~= nil, "沒有翻譯名時退回腳本名")
    getAllItems, getItemName = realAll, realName
end)()

isClient = realIsClient41
isServer = realIsServer41
getSandboxOptions = realGetSandboxOptions41
SandboxOptions = realSandboxOptions41
Capability = realCapability41
sandbox.AnimalLimitOverrides = nil
sandbox.ProtectList = nil
end

print("情境四十二：家具搬移與建造的稽核紀錄與放置者查詢")
do
local realGetCell42, realGetPlayer42, realGetText42 = getCell, getPlayer, getText
-- 世界格子：key → 目前在格上的 sprite 名清單（建造成功會加進去，client 過濾靠它）
local world42 = {}
local function cellKey42(x, y, z) return math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z) end
getCell = function()
    return { getGridSquare = function(_, x, y, z)
        local list = world42[cellKey42(x, y, z)] or {}
        return {
            getObjects = function() return {
                size = function() return #list end,
                get = function(_, i)
                    local name = list[i + 1]
                    return { getSprite = function() return { getName = function() return name end } end,
                             isFloor = function() return false end }
                end,
            } end,
        }
    end }
end
local globalModData42 = {}
ModData = { getOrCreate = function(tag)
    globalModData42[tag] = globalModData42[tag] or {}
    return globalModData42[tag]
end }
ISMoveablesAction = { complete = function() return true end }
ISBuildIsoEntity = { create = function(self, x, y, z, _, sprite)
    if self.succeeds then
        local key = cellKey42(x, y, z)
        world42[key] = world42[key] or {}
        world42[key][#world42[key] + 1] = sprite
    end
end }
require "MinidoracatCleaner_WorldAudit"
for _, fn in ipairs(SERVER_STARTED_HANDLERS) do fn() end

local actor42 = { getUsername = function() return "Qoo" end }
local other42 = { getUsername = function() return "Lengo" end }
local square42 = { getX = function() return 101 end, getY = function() return 100 end, getZ = function() return 0 end }
local function moveable42(actor, mode, sprite, extra)
    local action = { character = actor, square = square42, mode = mode, moveProps = { spriteName = sprite } }
    for k, v in pairs(extra or {}) do action[k] = v end
    return ISMoveablesAction.complete(action)
end
-- 回傳 server 回給查詢者的 entries；沒有回覆回 nil
local function query42(x, y)
    local before = #sentCommands
    for _, fn in ipairs(clientCommandHandlers) do
        fn("MinidoracatCleaner", "placedQuery", player, { x = x, y = y, z = 0 })
    end
    nowMs = nowMs + 1000
    local sent = sentCommands[#sentCommands]
    if #sentCommands == before or sent.command ~= "placedInfo" or sent.player ~= player then return nil end
    return sent.args.entries
end
local function count42(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local stamp42 = "Qoo," .. STAMP_HOUR

local base42 = #logLines
moveable42(actor42, "place", "construction_01_8",
    { item = { getFullType = function() return "Base.Mov_RoadBarrier" end } })
check(logLines[base42 + 1] == "[moveable][Qoo][101,100,0][mode=place sprite=construction_01_8 item=Base.Mov_RoadBarrier]",
    "放置：log 記模式、sprite 與物品")
local entries42 = query42(101, 100)
check(entries42 and entries42.construction_01_8 == stamp42, "放置：查詢回放置者與小時時間")

moveable42(other42, "pickup", "street_decoration_01_26")
check(logLines[base42 + 2] == "[moveable][Lengo][101,100,0][mode=pickup sprite=street_decoration_01_26]",
    "撿起：log 與放置分得出來")
check(query42(101, 100).construction_01_8 == stamp42, "撿走別的東西不影響同格其他家具的放置者")

moveable42(other42, "rotate", "construction_01_9", { origMoveProps = { spriteName = "construction_01_8" } })
entries42 = query42(101, 100)
check(entries42.construction_01_9 == stamp42 and entries42.construction_01_8 == nil,
    "轉向：紀錄搬到新 sprite，放置者仍是原放置者而非轉向者")

moveable42(other42, "pickup", "construction_01_9")
check(count42(query42(101, 100)) == 0, "撿起後該筆清除")

check(query42(101 + 9, 100) == nil, "超出查詢半徑不回覆")

local result42 = moveable42(actor42, "place", "x", { item = {} })
check(result42 == true and #logLines == base42 + 4, "紀錄欄位缺漏時原動作照常回傳、不寫半截紀錄")

ISBuildIsoEntity.create({ character = actor42, succeeds = true,
    craftRecipe = { getName = function() return "WoodenFence" end } }, 101, 101, 0, false, "carpentry_02_51")
check(logLines[base42 + 5] == "[build][Qoo][101,101,0][sprite=carpentry_02_51 recipe=WoodenFence]",
    "建造成功：log 記玩家、座標、sprite 與配方")
check(query42(101, 101).carpentry_02_51 == stamp42, "建造成功：可查到建造者")
ISBuildIsoEntity.create({ character = other42, succeeds = false }, 101, 102, 0, false, "carpentry_02_51")
check(#logLines == base42 + 5 and count42(query42(101, 102)) == 0, "建造失敗（沒蓋出東西）不記也不進放置表")

-- client 顯示：只列該格還在的 sprite（被打壞／燒掉的殘留項不顯示）
local halo42 = {}
getPlayer = function() return { setHaloNote = function(_, text) halo42[#halo42 + 1] = text end } end
getText = function(key, ...) return key .. ":" .. table.concat({ ... }, "|") end
require "MinidoracatCleaner_ContextMenu"
MinidoracatCleaner.showPlacedInfo({ x = 101, y = 101, z = 0,
    entries = { carpentry_02_51 = stamp42, construction_01_8 = "Ghost," .. STAMP_HOUR } })
check(halo42[1] and halo42[1]:find("IGUI_MinidoracatCleaner_PlacedBy:Qoo|", 1, true)
    and not halo42[1]:find("Ghost", 1, true), "client：顯示仍存在物件的放置者、略過已消失的")
MinidoracatCleaner.showPlacedInfo({ x = 101, y = 101, z = 0, entries = { construction_01_8 = "Ghost," .. STAMP_HOUR } })
check(halo42[2] and halo42[2]:find("IGUI_MinidoracatCleaner_PlacedNone", 1, true), "client：全部已消失時顯示沒有紀錄")

getCell, getPlayer, getText = realGetCell42, realGetPlayer42, realGetText42
end

print("情境四十三：物品放進工作站前清章（vanilla 製作中每秒全服廣播輸入物品）")
do
local item43 = makeItem("Base.GrassTuft", "Qoo")
local md43 = item43:getModData()
md43.MIC42_t = "Qoo," .. STAMP_HOUR
md43.MIC42_lastMovedBy = "Old"
md43.MIC42_lastMovedAt = 1
md43.MIC42_lastDroppedBy = "Old"
md43.vanillaKey = 7
local result43 = ISItemSlotAddAction.complete({ item = item43 })
local leftover43 = false
for k in pairs(SLOT_ADD_SEEN or {}) do
    if k:find("MIC42_", 1, true) then leftover43 = true end
end
check(SLOT_ADD_SEEN and not leftover43, "放進工作站當下新舊章都已清除")
check(SLOT_ADD_SEEN and SLOT_ADD_SEEN.vanillaKey == 7, "非本 MOD 的 modData 不受影響")
check(result43 == "original-result", "原動作的回傳值原樣傳回")
end

print("情境四十四：沙盒清單的全形逗號分隔（UI 設定值與 SandboxVars.lua 截斷值）")
do
-- "\239\188\140" 是 U+FF0C 的 UTF-8；"\f" 是同一個字經 Kahlua lexer 截斷後的樣子
local list44 = MinidoracatCleaner.parseList("Base.Axe\239\188\140Base.Log\fBase.Plank;Base.Nails")
check(#list44 == 4 and list44[1] == "Base.Axe" and list44[2] == "Base.Log"
    and list44[3] == "Base.Plank" and list44[4] == "Base.Nails",
    "全形逗號、截斷後的 \\f、分號都當分隔符")
end

print("情境四十五：短 token 整字比對＋字串沙盒選項的文字檢查（專用伺服器重開截壞非 ASCII）")
-- 包成函式：main chunk 已達 200 locals 上限（檔頭 STAMP_HOUR 同註），do 區塊的 local 仍算在 main 裡
;(function()
local C = MinidoracatCleaner
local realSM45, realName45, realCap45 = getScriptManager, getItemNameFromFullType, Capability
local items45 = { "Base.Phone", "Base.TV", "Base.TV_Antique", "Base.Nails", "Base.Bullets9mm", "Base.Axe" }
-- 伺服器語言（中文）的翻譯名
local names45 = { ["Base.Bullets9mm"] = "9mm 子彈" }
local scripts45 = {}
for i, ft in ipairs(items45) do scripts45[i] = { getFullName = function() return ft end } end
getItemNameFromFullType = function(ft) return names45[ft] or ft end
getScriptManager = function()
    return { FindItem = function() return nil end, getAllItems = function() return javaList(scripts45) end }
end
Capability = { SandboxOptions = "SandboxOptions" }
local saved45 = {}
for _, spec in ipairs(C.TEXT_OPTIONS) do saved45[spec.option] = sandbox[spec.option] end
local function setLists45(values)
    for _, spec in ipairs(C.TEXT_OPTIONS) do sandbox[spec.option] = values[spec.option] or "" end
end

-- E：短 token 只整字比對
setLists45({ ProtectList = "PH" })
check(not C.matchesType(C.getProtectMatcher(), "Base.Phone"), "2 字母碎片 PH（子彈截壞）不再當子字串比中 Base.Phone")
setLists45({ ProtectList = "tv" })
check(C.matchesType(C.getProtectMatcher(), "Base.TV"), "tv 整字比中 Base.TV 的 ASCII 單字")
check(C.matchesType(C.getProtectMatcher(), "Base.TV_Antique"), "tv 比中名字中段的 ASCII 單字（不只整個名字）")
setLists45({ ProtectList = "子彈" })
check(C.matchesType(C.getProtectMatcher(), "Base.Bullets9mm"), "中文 token 仍以子字串比中翻譯名「9mm 子彈」")
setLists45({ ProtectList = "nai" })
check(C.matchesType(C.getProtectMatcher(), "Base.Nails"), "3 byte 以上的 ASCII token 維持子字串比對")
setLists45({ AnimalGroupList = "at" })
check(C.getAnimalGroupSet().rat == nil, "動物 2 字母碎片 at 不再擴成 rat 群組")
setLists45({ AnimalLimitOverrides = "at=5,hen=3" })
local ovr45 = C.getAnimalLimitOverrides()
check(ovr45.rat == nil and ovr45.chicken == 3, "覆寫的群組部分同規則；種類 key hen 照舊解析成 chicken")

-- B：文字檢查
local function issues45()
    local out = {}
    for _, issue in ipairs(C.findSandboxTextIssues()) do
        out[#out + 1] = issue.option .. "|" .. issue.reason .. "|" .. C.escapeText(issue.token)
    end
    return out
end
local function has45(list, s)
    for _, v in ipairs(list) do if v == s then return true end end
    return false
end
local function query45(hasCap)
    local p = { getUsername = function() return hasCap and "admin45" or "user45" end,
        getRole = function()
            return { hasCapability = function(_, cap) return hasCap and cap == Capability.SandboxOptions end }
        end }
    local before = #sentCommands
    for _, fn in ipairs(clientCommandHandlers) do fn("MinidoracatCleaner", "sandboxTextQuery", p, {}) end
    nowMs = nowMs + 20000
    return #sentCommands > before and sentCommands[#sentCommands] or nil
end
local function bootLog45()
    local base = #logLines
    for _, fn in ipairs(SERVER_STARTED_HANDLERS) do fn() end
    local lines = {}
    for i = base + 1, #logLines do lines[#lines + 1] = logLines[i] end
    return lines
end

setLists45({ ProtectList = "Base.Nails,TV,phone", HighToleranceList = "bullets", AnimalGroupList = "rat,all",
    AnimalLimitOverrides = "rat=5,chicken=0", AnimalZoneLimitOverrides = "hen=3,*=2", RanchBreedingOverrides = "pig=4" })
check(#issues45() == 0, "乾淨的 ASCII 設定（ID、整字、英文名、種類 key、all／*）零回報")
check(query45(true) == nil, "沒有問題時管理員也不收到提醒")
check(#bootLog45() == 0, "沒有問題時開機不寫 log")

-- 引擎實際截出來的值：子彈→PH、老鼠→\x01＋空白；U+FFFD 是 UTF-8 解不回的位元組
setLists45({ ProtectList = "PH,Base.Nails", HighToleranceList = "Base.Axe\239\191\189",
    AnimalGroupList = "rat,\1 ", AnimalLimitOverrides = "rat=5,zz=3" })
local found45 = issues45()
check(has45(found45, "ProtectList|unresolved|PH"), "PH 比不中任何物品 → 報出")
check(has45(found45, "AnimalGroupList|nonascii|\\x01") and has45(found45, "AnimalGroupList|unresolved|\\x01"),
    "\\x01 → 報非 ASCII 與比不中群組，跳脫後看得見")
check(has45(found45, "HighToleranceList|nonascii|Base.Axe\\xEF\\xBF\\xBD"), "U+FFFD → 報非 ASCII")
check(has45(found45, "AnimalLimitOverrides|unresolved|zz=3"), "覆寫群組比不中任何群組 → 報出")
check(#found45 == 6, "Base.Nails／rat 不誤報（共 6 筆，實際 " .. #found45 .. "）")

local sent45 = query45(true)
local byOpt45 = {}
for _, n in ipairs(sent45 and sent45.args.notices or {}) do byOpt45[n.option] = n end
check(sent45 and sent45.command == "sandboxText", "有沙盒權限的管理員進服時收到提醒")
check(byOpt45.ProtectList and byOpt45.ProtectList.kind == "items" and #byOpt45.ProtectList.tokens == 1
    and byOpt45.ProtectList.tokens[1] == "PH", "提醒依選項分組、帶物品修法種類")
check(byOpt45.AnimalGroupList and byOpt45.AnimalGroupList.kind == "animals" and #byOpt45.AnimalGroupList.tokens == 1
    and byOpt45.AnimalGroupList.tokens[1] == "\\x01", "同一 token 的兩種問題合併成一筆、已跳脫")
check(query45(false) == nil, "沒有沙盒權限的玩家收不到任何回覆")
local boot45 = bootLog45()
check(#boot45 == 6 and boot45[1]:find("[sandbox_text][system]", 1, true) ~= nil,
    "開機每個問題一行 sandbox_text log（實際 " .. #boot45 .. " 行）")
local escaped45 = false
for _, line in ipairs(boot45) do
    if line:find("option=AnimalGroupList reason=nonascii token=\\x01", 1, true) then escaped45 = true end
end
check(escaped45, "log 的控制字元已跳脫")

-- client 發問時機：MP 的 OnGameStart 早於 sendPlayerConnect，當下送伺服器收不到（家族 pitfalls.md）。
-- OnGameStart 只排程，首個 OnTick 送一次後移除自己
local realIsClient45, realSCC45 = isClient, sendClientCommand
local asked45 = {}
isClient = function() return true end
sendClientCommand = function(_, module, command) asked45[#asked45 + 1] = module .. "." .. command end
local ticksBefore45 = #tickHandlers
for _, fn in ipairs(GAME_START_HANDLERS) do fn() end
check(#asked45 == 0, "OnGameStart 當下不送 sandboxTextQuery")
-- 跑本輪新掛的 tick（OnGameStart 同時讓 Client 的 touch 回報掛上 flushTouch，空緩衝時是 no-op）；
-- 每個 tick 重讀清單，移除自己之後就不該再被呼叫
local added45 = #tickHandlers - ticksBefore45
for _ = 1, 3 do
    for i = #tickHandlers, ticksBefore45 + 1, -1 do tickHandlers[i]() end
end
check(#asked45 == 1 and asked45[1] == "MinidoracatCleaner.sandboxTextQuery"
    and #tickHandlers == ticksBefore45 + added45 - 1, "首個 OnTick 送一次 sandboxTextQuery，之後移除自己")
isClient, sendClientCommand = realIsClient45, realSCC45

for _, spec in ipairs(C.TEXT_OPTIONS) do sandbox[spec.option] = saved45[spec.option] end
getScriptManager, getItemNameFromFullType, Capability = realSM45, realName45, realCap45
end)()

print()
print("情境四十六：動物清單選項的解析快取（農場治理每 tick 都讀圈養覆寫與群組清單）")
-- 包成函式：main chunk 已達 200 locals 上限（同情境四十五）
;(function()
local C = MinidoracatCleaner
onlineRoster = { player }
sandbox.AnimalCleanupEnabled = true
sandbox.AnimalScanIntervalSeconds = 0
-- 共用預設 0：只有覆寫能武裝農場清除，農場被清到覆寫的上限，就證明快取的結果真的被用到。
-- 值都用種類 key（sow→pig、doe→deer），走名稱索引那條路
sandbox.MaxZoneAnimalsPerGroup = 0
local options46 = {
    AnimalGroupList = "sow",
    AnimalZoneLimitOverrides = "sow=3",
    AnimalLimitOverrides = "doe=50",
    AnimalGlobalLimitOverrides = "doe=60",
    RanchBreedingOverrides = "sow=40",
}
for option, value in pairs(options46) do sandbox[option] = value end
ANIMAL_ROSTER = {}
resetAnimalWarned()
local farm46 = makeTestZone({ id = 191, animals = {} })
for i = 1, 5 do
    farm46._opts.animals[i] = makeTestAnimal({ id = 7900 + i, atype = "sow", x = 100, y = 100 })
end
ANIMAL_ZONES = { farm46 }
local function alive46()
    local n = 0
    for _, animal in ipairs(farm46._opts.animals) do
        if not animal.isGone() then n = n + 1 end
    end
    return n
end

-- 量尺：只數這五個選項目前值的解析（WorldScanner 的刪除佇列也會 parseList 物品清單，不能算進來），
-- 另外數五個讀取函式各被呼叫幾次（活性：沒被呼叫的話「不重解析」是空轉）
local getters46 = {
    AnimalGroupList = "getAnimalGroupSet",
    AnimalZoneLimitOverrides = "getAnimalZoneLimitOverrides",
    AnimalLimitOverrides = "getAnimalLimitOverrides",
    AnimalGlobalLimitOverrides = "getAnimalGlobalLimitOverrides",
    RanchBreedingOverrides = "getRanchBreedingOverrides",
}
local real46, asked46, parses46 = { parseList = C.parseList }, {}, 0
C.parseList = function(value, ...)
    for option in pairs(getters46) do
        if value == sandbox[option] then
            parses46 = parses46 + 1
            break
        end
    end
    return real46.parseList(value, ...)
end
for _, getter in pairs(getters46) do
    real46[getter] = C[getter]
    C[getter] = function()
        asked46[getter] = (asked46[getter] or 0) + 1
        return real46[getter]()
    end
end

-- 暖機：新設的值各解析一次（繁殖覆寫只在 EveryTenMinutes 與抑制輪才讀）
fireTenMinutes()
runTicks(1)
check(parses46 > 0, "前提：量尺攔得到解析（首個 tick 解析新設的值，實際 " .. parses46 .. " 次）")
parses46, asked46 = 0, {}
fireTenMinutes()
runTicks(10)
local askedAll46 = (asked46.getAnimalZoneLimitOverrides or 0) >= 10
for _, getter in pairs(getters46) do
    if not asked46[getter] then askedAll46 = false end
end
check(askedAll46, "前提：五個讀取函式這 10 個 tick 都有被呼叫（圈養覆寫每 tick 都讀）")
check(alive46() == 3, "覆寫 sow=3 照常生效：農場清到 3 隻（實際 " .. alive46() .. "）")
check(parses46 == 0, "沙盒值沒變，之後的 tick 一次都不重解析（實際 " .. parses46 .. " 次）")

sandbox.AnimalZoneLimitOverrides = "sow=2"
parses46 = 0
runTicks(5)
check(alive46() == 2, "執行期改成 sow=2，下一輪就照新上限清（實際剩 " .. alive46() .. "）")
check(parses46 == 1, "改值後只重解析改到的那個選項一次（實際 " .. parses46 .. " 次）")
for name, fn in pairs(real46) do C[name] = fn end

-- 名稱索引還沒建成（AnimalDefinitions 還沒載入）時算出的結果不快取。索引快取是 Core 模組內的
-- local，所以另載一份 Core，載入與第一次讀取時 AnimalDefinitions 是空的
local realCleaner46, realDefs46 = MinidoracatCleaner, AnimalDefinitions
MinidoracatCleaner, AnimalDefinitions = nil, { animals = {} }
loadfile(MEDIA .. "/shared/MinidoracatCleaner_Core.lua")()
local fresh46 = MinidoracatCleaner
MinidoracatCleaner = realCleaner46
sandbox.AnimalZoneLimitOverrides = "sow=4"
local early46 = fresh46.getAnimalZoneLimitOverrides()
AnimalDefinitions = realDefs46
local late46 = fresh46.getAnimalZoneLimitOverrides()
check(early46.sow == 4 and late46.pig == 4 and late46.sow == nil,
    "索引沒建成時的結果不快取：AnimalDefinitions 載入後，同一個值重新解析成 pig")

ANIMAL_ZONES = {}
ANIMAL_ROSTER = nil
for option in pairs(options46) do sandbox[option] = nil end
sandbox.AnimalCleanupEnabled = nil
sandbox.AnimalScanIntervalSeconds = nil
sandbox.MaxZoneAnimalsPerGroup = nil
end)()

print("情境四十七：手動刪除的確認（一般物品直接刪、主框逐項列出、膠囊另跳一框、框不擋操作、紀錄帶 contained=）")
;(function()
local C = MinidoracatCleaner
local Skin = MinidoracatCleanerSkin
check(#INVENTORY_MENU_HANDLERS == 1, "前提：ContextMenu 已註冊物品右鍵選單 handler")
local saved = {
    isClient = isClient, getText = getText, sendClientCommand = sendClientCommand,
    ISModalDialog = ISModalDialog, ISInventoryPane = ISInventoryPane, JoypadState = JoypadState,
    setJoypadFocus = setJoypadFocus, getPlayerScreenLeft = getPlayerScreenLeft,
    getPlayerScreenTop = getPlayerScreenTop, getPlayerScreenWidth = getPlayerScreenWidth,
    getPlayerScreenHeight = getPlayerScreenHeight, MinidoracatPackThrow = MinidoracatPackThrow,
    getMouseX = getMouseX, getMouseY = getMouseY, getTexture = getTexture, MainScreen = MainScreen,
    UIManager = UIManager,
}
local sent, dialogs, toasts = {}, {}, {}
isClient = function() return true end
getText = function(key, ...) return key .. ":" .. table.concat({ ... }, "|") end
sendClientCommand = function(_, module, command, args)
    sent[#sent + 1] = { module = module, command = command, ids = args.ids }
end
ISInventoryPane = { getActualItems = function(items) return items end }
JoypadState = { players = {} }
setJoypadFocus = function() end
-- 分割畫面：玩家 2（playerNum 1）占右下四分之一；玩家 1 是整個畫面
getPlayerScreenLeft = function(p) return p == 1 and 960 or 0 end
getPlayerScreenTop = function(p) return p == 1 and 540 or 0 end
getPlayerScreenWidth = function(p) return p == 1 and 960 or 1920 end
getPlayerScreenHeight = function(p) return p == 1 and 540 or 1080 end
local mouseX, mouseY = 300, 200
getMouseX = function() return mouseX end
getMouseY = function() return mouseY end
-- 原版 getTexture 找不到圖回 nil；這裡回帶名字的表，斷言看得到用了哪張
getTexture = function(name) return { name = name } end
-- 沒有框架 Toast：notify 會退到玩家頭上的字，harness 的 player 沒有 setHaloNote；直接記下訊息
Skin.notify = function(_, message) toasts[#toasts + 1] = message end
-- 沒有 MinidoracatUI：Skin.confirm 走原版 ISModalDialog 退回路徑（ISModalDialog.lua:58-64 的 onclick 形狀）。
-- new 收到的 x 或 y 是 0 時照原版自己放到游標上（滑鼠玩家那支，ISModalDialog.lua:192-207）；
-- 按鈕照原版先 destroy 再回呼（:58-63），原版 destroy 在遊戲中會把速度設回 1（:47-49），這裡記次數
local speedResets = 0
MainScreen = { instance = { inGame = true, getIsVisible = function() return false end } }
UIManager = { setShowPausedMessage = function() end }
ISModalDialog = {
    CalcSize = function(w) return w, 200 end,
    new = function(_, x, y, w, h, text, yesno, target, onclick, player)
        local function button(internal)
            local b = { internal = internal, width = 100, y = h - 35 } -- 原版按鈕列：高度 − UI_BORDER_SPACING − BUTTON_HGT − 1（ISModalDialog.lua:13）
            function b:getY() return self.y end
            function b:setTitle() end
            function b:setWidthToTitle(min) self.width = min end
            function b:setX() end
            function b:enableCancelColor() end
            function b:enableAcceptColor() end
            return b
        end
        if y == 0 then y = getMouseY() - h / 2 end
        if x == 0 then x = getMouseX() - w / 2 end
        local d = { x = x, y = y, text = text, target = target, onclick = onclick, player = player,
            yes = button("YES"), no = button("NO") }
        function d:initialise() end
        function d:destroy() self.visible = false; speedResets = speedResets + 1 end
        function d:setVisible(v) self.visible = v end
        function d:removeFromUIManager() end
        function d:onClick(b) self:destroy(); if self.onclick then self.onclick(self.target, b) end end
        function d:setX(v) self.x = v end
        function d:setY(v) self.y = v end
        function d:addToUIManager() self.visible = true; dialogs[#dialogs + 1] = self end
        return d
    end,
}
MinidoracatPackThrow = {} -- 模擬裝了 PackThrow（findLoadedCapsules 才往袋子裡走）

local function named(item, name)
    item.getDisplayName = function() return name end
    return item
end
local function bag(fullType, name, children)
    local item = named(makeItem(fullType), name)
    local inv = makeContainer(nil)
    for _, child in ipairs(children or {}) do inv:add(child) end
    item._isContainer = true
    item.getInventory = function() return inv end
    return item
end
local function open(items, playerNum)
    local menu = { options = {} }
    function menu:addOption(label, target, fn, p1, p2, p3)
        local option = { label = label, target = target, fn = fn, p1 = p1, p2 = p2, p3 = p3 }
        self.options[#self.options + 1] = option
        return option
    end
    INVENTORY_MENU_HANDLERS[1](playerNum or 0, menu, items)
    local option = menu.options[#menu.options]
    if option then option.fn(option.target, option.p1, option.p2, option.p3) end
    return option
end
local function answer(yes)
    local d = dialogs[#dialogs]
    d:onClick(yes and d.yes or d.no)
end
local function lastText() return dialogs[#dialogs].text end
local function has(text, needle) return text:find(needle, 1, true) ~= nil end

-- ① 主框：容器在前、同名合併、略過最愛、預告膠囊框
local favorite = named(makeItem("Base.Hammer"), "Hammer")
favorite._favorite = true
local nailA, nailB = named(makeItem("Base.Nails"), "Nails"), named(makeItem("Base.Nails"), "Nails")
local pack = bag("Base.Bag_Military", "Pack", { makeItem("Base.Saw"), makeItem("Base.Rope") })
local cap = named(makeItem("MinidoracatPackThrow.LoadedCapsuleMagic"), "MagicCap:P379")
local selection = { nailA, favorite, pack, nailB, cap }
local option = open(selection)
check(option and #option.target == 4, "選單只帶可刪的 4 件（最愛略過）")
local main = lastText()
check(has(main, "IGUI_MinidoracatCleaner_ConfirmTitle:4"), "主框標題寫出件數")
local rowPack = main:find("IGUI_MinidoracatCleaner_ConfirmRowContains:Pack|1|2", 1, true)
local rowNails = main:find("IGUI_MinidoracatCleaner_ConfirmRow:Nails|2", 1, true)
check(rowPack and rowNails and rowPack < rowNails, "有內容的容器排在最前並寫件數；同名的釘子合併成 x 2")
check(has(main, "IGUI_MinidoracatCleaner_ConfirmSkipped:1"), "主框寫出略過 1 件（最愛）")
check(has(main, "IGUI_MinidoracatCleaner_ConfirmCapsuleNext"), "有膠囊：主框預告下一步")

-- ② 主框按取消 → 不送、也不跳膠囊框；主框按刪除 → 膠囊框點名；膠囊框按取消 → 整批不送
local before = #dialogs
answer(false)
check(#dialogs == before and #sent == 0, "主框按取消：不送、也不跳膠囊框")
open(selection)
before = #dialogs
answer(true)
check(#dialogs == before + 1 and #sent == 0, "主框按刪除後先跳膠囊框，還沒送出")
check(has(lastText(), "IGUI_MinidoracatCleaner_CapsuleVehicle:MagicCap:P379"), "膠囊框點名整台車")
answer(false)
check(#sent == 0, "膠囊框按取消：這一批都不送")

-- ③ 兩個框都按刪除才送出，送的是整批
open(selection)
answer(true)
answer(true)
check(#sent == 1 and #sent[1].ids == 4, "兩個框都按刪除：送出整批 4 件")

-- ④ 袋子裡的帕魯球也點名，寫出在哪個袋子
local sphere = named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Cow")
local school = bag("Base.Bag_Schoolbag", "School", { makeItem("Base.Pen"), sphere })
open({ school })
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmRowContains:School|1|2"), "主框照樣列出書包與件數")
answer(true)
check(has(lastText(), "IGUI_MinidoracatCleaner_CapsuleAnimal:IGUI_MinidoracatCleaner_CapsuleInBag:PalSphere:Cow|School"),
    "膠囊框點名袋子裡的帕魯球與它在哪個袋子")
answer(true)
check(#sent == 2, "袋子：兩個框都按刪除才送出")

-- ⑤ 一般物品（沒有膠囊、沒有裝著東西的容器）：不跳框，直接送出整批；空容器也算一般物品
local many = {}
for i = 1, 10 do many[i] = named(makeItem("Base.Item" .. i), "Item" .. i) end
before = #dialogs
local sentBefore = #sent
option = open(many)
check(#dialogs == before and #sent == sentBefore + 1 and #sent[#sent].ids == 10, "一般物品：不跳框，直接送出整批 10 件")
check(#toasts == 0, "一般物品、沒有東西被略過：不跳提示")
check(option.iconTexture and option.iconTexture.name == "Item_Garbagebag", "選單的刪除選項帶原版垃圾袋圖示")
local emptyBag = bag("Base.Bag_Schoolbag", "EmptyBag", {})
before, sentBefore = #dialogs, #sent
open({ emptyBag, nailA })
check(#dialogs == before and #sent == sentBefore + 1, "空容器不算裝著東西：直接送出")
-- 只有膠囊（本身不是裝著東西的容器）也要跳框：閘門的膠囊那一半單獨釘住
before, sentBefore = #dialogs, #sent
open({ cap, nailA })
check(#dialogs == before + 1 and #sent == sentBefore and has(lastText(), "IGUI_MinidoracatCleaner_ConfirmCapsuleNext"),
    "只選膠囊與一般物品（沒有裝著東西的容器）：照樣跳主框、預告膠囊框，還沒送出")
answer(false)
-- 單機：一般物品一樣不跳框，直接在本機刪（deleteLocally）並寫一行 manual_delete
isClient = function() return false end
local spA = playerInv:add(named(makeItem("Base.Nails"), "Nails"))
local spB = playerInv:add(named(makeItem("Base.Nails"), "Nails"))
spA.getWorldItem = function() return nil end
spB.getWorldItem = function() return nil end
before, sentBefore = #dialogs, #sent
local logsBefore = #logLines
open({ spA, spB })
local spLeft = 0
for _, it in ipairs(playerInv._items) do
    if it == spA or it == spB then spLeft = spLeft + 1 end
end
check(#dialogs == before and #sent == sentBefore and spLeft == 0 and #logLines == logsBefore + 1
    and has(logLines[#logLines], "[manual_delete]"), "單機一般物品：不跳框，在本機刪掉並寫一行 manual_delete")
isClient = function() return true end

-- ⑤-1 沒有膠囊、有裝著東西的容器：跳主框；超過 8 種併成一列；主框按刪除就送，不跳第二個框
local withBag = { bag("Base.Bag_DuffelBag", "Duffel", { makeItem("Base.Pen") }) }
for i = 1, 9 do withBag[#withBag + 1] = named(makeItem("Base.Item" .. i), "Item" .. i) end
before = #dialogs
open(withBag)
check(#dialogs == before + 1, "裝著東西的容器：跳主框")
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmMore:2|2"), "超過 8 種：其餘 2 種併成一列")
check(not has(lastText(), "IGUI_MinidoracatCleaner_ConfirmCapsuleNext"), "沒有膠囊：主框不預告下一步")
before, sentBefore = #dialogs, #sent
answer(false)
check(#dialogs == before and #sent == sentBefore, "沒有膠囊：主框按取消就不送")
open(withBag)
before, sentBefore = #dialogs, #sent
answer(true)
check(#dialogs == before and #sent == sentBefore + 1, "沒有膠囊：主框按刪除就送出，不跳第二個框")

-- ⑤-1b 框不擋操作，開著時玩家照常能搬東西：按刪除時重算，和框上寫的不一樣就從頭重新確認
local roomy = bag("Base.Bag_DuffelBag", "Roomy", { makeItem("Base.Pen") })
open({ roomy })
before, sentBefore = #dialogs, #sent
roomy:getInventory():add(named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Hen"))
answer(true)
check(#sent == sentBefore and #dialogs == before + 1 and has(lastText(), "IGUI_MinidoracatCleaner_ConfirmCapsuleNext"),
    "主框開著時袋子裡多了膠囊：按刪除不送，重開主框並預告膠囊框")
answer(true)
check(#sent == sentBefore and has(lastText(), "IGUI_MinidoracatCleaner_CapsuleTitle") and has(lastText(), "PalSphere:Hen"),
    "重開的主框按刪除後跳膠囊框，點名後來放進去的帕魯球")
roomy:getInventory():add(named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Pig"))
before = #dialogs
answer(true)
check(#sent == sentBefore and #dialogs == before + 1 and has(lastText(), "IGUI_MinidoracatCleaner_ConfirmTitle"),
    "膠囊框開著時袋子裡又多一顆：按刪除不送，從主框重新確認")
answer(true)
answer(true)
check(#sent == sentBefore + 1, "內容沒再變：兩個框都按刪除才送出")
local pen = makeItem("Base.Pen")
local emptied = bag("Base.Bag_DuffelBag", "Emptied", { pen })
open({ emptied })
before, sentBefore = #dialogs, #sent
emptied:getInventory():DoRemoveItem(pen)
answer(true)
check(#dialogs == before and #sent == sentBefore + 1, "主框開著時袋子被清空：按刪除照一般物品直接送")
local hen, pen2 = named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Hen"), makeItem("Base.Pen")
local swapped = bag("Base.Bag_DuffelBag", "Swapped", { hen, pen2 })
open({ swapped })
before, sentBefore = #dialogs, #sent
answer(true)
swapped:getInventory():DoRemoveItem(pen2)
swapped:getInventory():add(named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Pig"))
answer(true)
check(#sent == sentBefore and #dialogs == before + 2 and has(lastText(), "IGUI_MinidoracatCleaner_ConfirmTitle"),
    "膠囊框開著時換進另一顆（件數不變，主框內文一樣）：按刪除不送，從主框重新確認")
answer(false)

-- ⑤-2 同名容器合併成一列、件數加總；第 9 種以後裡面還有東西時，溢出列也寫出容器裡的件數
local trashA = bag("Base.Bag_TrashBag", "Trash", { makeItem("Base.Pen") })
local trashB = bag("Base.Bag_TrashBag", "Trash", { makeItem("Base.Pen"), makeItem("Base.Pen") })
open({ trashA, trashB })
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmRowContains:Trash|2|3"), "同名容器合併：x 2、內有 3 件")
answer(false)
local bags = {}
for i = 1, 10 do bags[i] = bag("Base.Bag_" .. i, "Bag" .. i, { makeItem("Base.Pen") }) end
open(bags)
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmMoreContains:2|2|2"), "溢出列寫出容器裡另有的件數")
answer(false)

-- ⑤-3 可刪的滿上限後（後面還有可刪的）：多出來的與排在最後的最愛照樣數完。
-- 一般物品直接送，改用右上角提示寫「另外 N 件這次不會刪除」與「不會刪除 N 件」；有容器時照舊寫在主框
local full = {}
for i = 1, C.CONSTANTS.MANUAL_DELETE_LIMIT + 1 do full[i] = named(makeItem("Base.Nails"), "Nails") end
local lateFavorite = named(makeItem("Base.Hammer"), "Hammer")
lateFavorite._favorite = true
full[#full + 1] = lateFavorite
before, sentBefore = #dialogs, #sent
local toastsBefore = #toasts
option = open(full)
check(#option.target == C.CONSTANTS.MANUAL_DELETE_LIMIT and #dialogs == before and #sent == sentBefore + 1,
    "一般物品滿上限：不跳框，送出上限件數")
check(#toasts == toastsBefore + 2
    and has(toasts[toastsBefore + 1], "IGUI_MinidoracatCleaner_ConfirmOverLimit:" .. C.CONSTANTS.MANUAL_DELETE_LIMIT .. "|1")
    and has(toasts[toastsBefore + 2], "IGUI_MinidoracatCleaner_ConfirmSkipped:1"),
    "直接送出時，超過上限的 1 件與略過的最愛改用右上角提示")
local fullBag = { bag("Base.Bag_DuffelBag", "Duffel", { makeItem("Base.Pen") }) }
for i = 1, C.CONSTANTS.MANUAL_DELETE_LIMIT do fullBag[#fullBag + 1] = named(makeItem("Base.Nails"), "Nails") end
fullBag[#fullBag + 1] = lateFavorite
option = open(fullBag)
check(#option.target == C.CONSTANTS.MANUAL_DELETE_LIMIT and has(lastText(), "IGUI_MinidoracatCleaner_ConfirmSkipped:1"),
    "滿上限後的最愛也寫進主框「不會刪除 1 件」")
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmOverLimit:" .. C.CONSTANTS.MANUAL_DELETE_LIMIT .. "|1"),
    "超過一次上限的 1 件寫進主框「另外 1 件這次不會刪除」")
answer(false)
open(withBag)
check(not has(lastText(), "IGUI_MinidoracatCleaner_ConfirmOverLimit"), "沒超過上限：主框不寫這句")
answer(false)

-- ⑥ 走訪額度：剛好用完不算沒看完；多一件就在膠囊框寫「沒檢查完」
local function stuffed(n)
    local children = {}
    for i = 1, n do children[i] = makeItem("Base.Nails") end
    return bag("Base.Bag_ALICEpack", "Alice", children)
end
local limit = C.CONSTANTS.NESTED_VISIT_LIMIT
open({ stuffed(limit) })
before, sentBefore = #dialogs, #sent
answer(true)
check(#dialogs == before and #sent == sentBefore + 1, "袋子剛好裝滿額度：看完了，沒有膠囊就直接送")
open({ stuffed(limit + 1) })
check(has(lastText(), "IGUI_MinidoracatCleaner_ConfirmUncheckedNext")
    and not has(lastText(), "IGUI_MinidoracatCleaner_ConfirmCapsuleNext"), "額度用完、沒找到膠囊：主框寫袋子沒檢查完，不說有膠囊")
answer(true)
check(has(lastText(), "IGUI_MinidoracatCleaner_CapsuleUncheckedTitle") and has(lastText(), "IGUI_MinidoracatCleaner_CapsuleUnchecked:"),
    "額度用完：第二框換成「還是要刪除」標題並寫「沒檢查完」")
sentBefore = #sent
answer(false)
check(#sent == sentBefore, "額度用完的那批按取消：不送")

-- ⑥-2 已收膠囊本身是容器（車上貨物在裡面）：不往裡走，貨物再多也不吃額度，後面袋子裡的帕魯球照樣點名
local cargo = {}
for i = 1, limit + 1 do cargo[i] = makeItem("Base.Plank") end
local heavyCap = bag("MinidoracatPackThrow.LoadedCapsuleCartoon", "CartoonCap:Truck", cargo)
local sphereBag = bag("Base.Bag_Schoolbag", "School2",
    { named(makeItem("MinidoracatPackThrow.LoadedSphereBasic"), "PalSphere:Pig") })
local found, unchecked = C.findLoadedCapsules({ heavyCap, sphereBag })
check(#found == 2 and found[2].item:getDisplayName() == "PalSphere:Pig" and not unchecked,
    "膠囊貨物不吃額度：袋子裡的帕魯球照樣點名、不寫「沒檢查完」")

-- ⑧ 確認框不擋操作：退回框的中心對準游標、夾在畫面裡，手把玩家放在他那塊畫面的中央；
--    框架 rev 26（dialogModeless）時帶 modal = false 與 anchor = "mouse"，舊框架改走原版框
local trash = bag("Base.Bag_TrashBag", "Trash", { makeItem("Base.Pen") })
mouseX, mouseY = 300, 200
open({ trash })
local d = dialogs[#dialogs]
check(d.x == 300 - 180 and d.y == 200 - 100,
    "退回框：框的中心對準游標（實際 " .. tostring(d.x) .. "," .. tostring(d.y) .. "）")
answer(false)
mouseX, mouseY = 10, 10
open({ trash })
d = dialogs[#dialogs]
check(d.x == 0 and d.y == 0, "退回框：游標在畫面角落時夾回畫面內（實際 " .. tostring(d.x) .. "," .. tostring(d.y) .. "）")
answer(false)
mouseX, mouseY = 10, 1075
open({ trash })
d = dialogs[#dialogs]
check(d.x == 0 and d.y + 200 <= mouseY,
    "退回框：游標在左下角時框放到游標上方，游標不落在按鈕列（連著跳的框不會被雙擊一次按掉；實際 " .. tostring(d.x) .. "," .. tostring(d.y) .. "）")
answer(false)
JoypadState.players[1] = {}
open({ trash })
d = dialogs[#dialogs]
check(d.x == (1920 - 360) / 2 and d.y == (1080 - 200) / 2, "退回框：手把玩家放在他那塊畫面的中央")
answer(false)
JoypadState.players[1] = nil

local shown = {}
local function loadSkin(caps)
    MinidoracatUI = caps and { v1 = { API_MAJOR = 1, Skin = {}, CAPABILITIES = caps,
        Dialog = { show = function(opts) shown[#shown + 1] = opts end } } } or nil
    assert(loadfile(MEDIA .. "/client/MinidoracatCleaner_Skin.lua"))()
end
loadSkin({ dialog = true, dialogModeless = true })
before = #dialogs
open({ trash })
local opts = shown[#shown]
check(#dialogs == before and opts and opts.modal == false and opts.anchor == "mouse" and opts.danger == true
    and opts.opaque == true, "框架 rev 26：確認框帶 modal = false、anchor = \"mouse\"、danger、不透明")
sentBefore = #sent
opts.onResult(true)
check(#sent == sentBefore + 1, "框架 rev 26：主框按刪除就送出")
JoypadState.players[1] = {}
open({ trash })
check(shown[#shown].modal == false and shown[#shown].anchor == nil, "框架 rev 26、玩家 1 用手把：不鋪遮罩、不帶 anchor（照舊放畫面中央）")
JoypadState.players[1] = nil
JoypadState.players[2] = {}
before = #dialogs
local shownBefore = #shown
open({ trash }, 1)
d = dialogs[#dialogs]
check(#shown == shownBefore and #dialogs == before + 1 and d.x == 960 + (960 - 360) / 2 and d.y == 540 + (540 - 200) / 2,
    "框架 rev 26、分割畫面第 2 位手把玩家：走原版框，放在他那塊畫面的中央（實際 " .. tostring(d.x) .. "," .. tostring(d.y) .. "）")
answer(false)
JoypadState.players[2] = nil
shownBefore = #shown
loadSkin({ dialog = true })
before = #dialogs
open({ trash })
check(#shown == shownBefore and #dialogs == before + 1, "舊框架（沒有 dialogModeless）：不用框架的框，改走原版框")
answer(false)
loadSkin(nil) -- 還原：沒有框架，notify 也換回原本的
check(speedResets == 0, "退回框收框（按鈕、新框取代舊框）不改遊戲速度（原版 destroy 會設回 1，實際 " .. speedResets .. " 次）")

for name, value in pairs(saved) do _G[name] = value end
MinidoracatPackThrow = saved.MinidoracatPackThrow
getMouseX, getMouseY, getTexture = saved.getMouseX, saved.getMouseY, saved.getTexture
MainScreen, UIManager = saved.MainScreen, saved.UIManager

-- ⑦ 伺服器照舊刪膠囊；紀錄帶 contained=（容器原本裝的件數，刪之前數）
nowMs = nowMs + 1000
local packS = bag("Base.Bag_Military", "Pack", { makeItem("Base.Saw"), makeItem("Base.Rope") })
local capS = named(makeItem("MinidoracatPackThrow.LoadedCapsuleMagic"), "Cap")
playerInv:add(packS)
playerInv:add(capS)
for _, fn in ipairs(clientCommandHandlers) do
    fn("MinidoracatCleaner", "deleteItems", player, { ids = { packS:getID(), capS:getID() } })
end
check(not inContainer(playerInv, capS), "伺服器照舊刪已收膠囊（2026-11-02 裁定：不擋，客戶端另跳確認框）")
check(has(logLines[#logLines] or "",
    "removed=2 contained=2 types=Base.Bag_Military=1,MinidoracatPackThrow.LoadedCapsuleMagic=1"),
    "manual_delete 紀錄帶 contained=，types= 仍在最後（實際 " .. tostring(logLines[#logLines]) .. "）")
end)()

-- ===== 情境四十八：清理獎勵（GitHub #1）=====
;(function()
print("情境四十八：清理獎勵（只發手動刪除的合格地上物品、落地門檻、每日上限、帳戶各自獨立、換日、重啟不重領、Economy 拒絕／拋錯／缺席時照刪）")
local savedIsClient, savedIsServer, savedModData = isClient, isServer, ModData
local savedEconomy = MinidoracatEconomy
local savedRoster = onlineRoster
isClient = function() return false end
isServer = function() return true end
onlineRoster = { player }
local store = {}
ModData = { getOrCreate = function(tag) store[tag] = store[tag] or {}; return store[tag] end,
    get = function(tag) return store[tag] end }
local sv = SandboxVars.MinidoracatCleanerFor42
local savedSv = { RewardEnabled = sv.RewardEnabled, RewardPerItem = sv.RewardPerItem, RewardDailyCap = sv.RewardDailyCap,
    RewardFloorMinutes = sv.RewardFloorMinutes, ProtectList = sv.ProtectList }
sv.RewardEnabled, sv.RewardPerItem, sv.RewardDailyCap, sv.RewardFloorMinutes = true, 1, 5, 30

local credits = {}
local econ = { day = "20261213", enabled = true, mintCap = 1000, minted = 0, registered = 0 }
local function makeEconomy()
    return { v1 = {
        API_MAJOR = 1,
        registerSource = function(spec)
            econ.registered = econ.registered + 1
            econ.spec = spec
            return { credit = function(account, currency, amount, opts)
                credits[#credits + 1] = { account = account, currency = currency, amount = amount,
                    requestId = opts.requestId, reasonCode = opts.reasonCode }
                if econ.reply then return econ.reply() end
                econ.minted = econ.minted + amount
                return { ok = true, txId = #credits, duplicate = false }
            end }
        end,
        -- rawget：p2／p3 以 player 為 __index，不能繼承 tester 的帳戶
        principalOf = function(p) return rawget(p, "_account") end,
        rewardDay = function() return econ.day end,
        -- Economy 沒有設定列（來源沒登記過）時回 nil（ECIntegration.lua G.sourceStatus）
        sourceStatus = function()
            if econ.registered == 0 then return nil end
            return { enabled = econ.enabled, dailyMintCap = econ.mintCap, mintToday = econ.minted }
        end,
        currencies = function() return { { id = "gold" }, { id = "survivor", enabled = econ.currencyOn ~= false } } end,
    } }
end
MinidoracatEconomy = makeEconomy()

local sq = getOrMakeSquare(100, 100, 0)
local sq2 = getOrMakeSquare(101, 100, 0)
local savedTransmit = sq.transmitRemoveItemFromSquare
-- 引擎語意：回物件在 square.objects 的索引，不在就回 -1（IsoGridSquare.java:5933-5935）
local function realTransmit(self, worldObj)
    for i, o in ipairs(self._objs) do
        if o == worldObj then return i - 1 end
    end
    return -1
end
sq.transmitRemoveItemFromSquare = realTransmit
sq2.transmitRemoveItemFromSquare = realTransmit

local function worldObjOf(item)
    for _, s in ipairs({ sq, sq2 }) do
        for _, o in ipairs(s._objs) do
            if o._item == item then return o end
        end
    end
    return nil
end
local function onFloor(item) return worldObjOf(item) ~= nil end
local function floorItem(fullType, x)
    local item = makeItem(fullType or "Reward.Junk")
    putOnFloor(x or 100, 100, 0, item)
    item.getWorldItem = function() return worldObjOf(item) end
    return item
end
local FLOOR = { getType = function() return "floor" end }
-- 走真正的丟棄 hook（DropStamp 包過的 ISTransferAction.transferItem）
local function dropHook(item, square)
    ISTransferAction.transferItem({}, player, item, nil, FLOOR, square or sq)
end
local function dropped(fullType, x)
    local item = floorItem(fullType, x)
    dropHook(item, x == 101 and sq2 or sq)
    return item
end
local function ids(items)
    local out = {}
    for i, item in ipairs(items) do out[i] = item:getID() end
    return out
end
local function del(p, items)
    nowMs = nowMs + 1000
    for _, fn in ipairs(clientCommandHandlers) do
        fn("MinidoracatCleaner", "deleteItems", p, { ids = ids(items) })
    end
end
local function advanceMin(m) nowMs = nowMs + m * 60000 end
local function ledger() return store.MinidoracatCleanerRewards or {} end
local function used(account) return (ledger().used or {})[account] end
local function lastLog(prefix)
    for i = #logLines, 1, -1 do
        if logLines[i]:find(prefix, 1, true) then return logLines[i] end
    end
    return nil
end
local p2 = setmetatable({ _account = "other", getUsername = function() return "other" end,
    getOnlineID = function() return 48 end }, { __index = player })
player._account = "tester"

require "MinidoracatCleaner_Rewards"
SERVER_STARTED_HANDLERS[#SERVER_STARTED_HANDLERS]()
check(econ.registered == 1 and econ.spec.modId == "MinidoracatCleanerFor42" and econ.spec.reasonCodes[1] == "mic_cleanup"
    and econ.spec.currencies[1] == "survivor" and econ.spec.nameKey == "IGUI_MinidoracatCleaner_EconomySource",
    "伺服器開好時登記 Economy 來源（mic_cleanup、倖存幣、名稱走翻譯鍵），服主才看得到要設額度")

-- ① 沒有落地紀錄：照刪、不發（fail-closed）
local a = floorItem()
del(player, { a })
check(not onFloor(a) and #credits == 0, "沒有落地紀錄的物品照刪、不發")

-- ② 未滿門檻不發；滿了才發；一批跨過每日上限只發到上限，物品照刪
local t0 = nowMs
local b = {}
for i = 1, 7 do b[i] = dropped() end
nowMs = t0 + 29 * 60000
del(player, { b[1] })
check(not onFloor(b[1]) and #credits == 0, "落地 29 分鐘：照刪、不發")
nowMs = t0 + 30 * 60000
del(player, { b[2], b[3], b[4], b[5], b[6], b[7] })
local c1 = credits[1]
check(#credits == 1 and c1.account == "tester" and c1.amount == 5 and c1.currency == "survivor"
    and c1.reasonCode == "mic_cleanup" and c1.requestId == "clean:20261213:1",
    "落地 30 分鐘、一批 6 件、上限 5：只入帳一次 5 枚，requestId 帶獎勵日與序號（實際 "
        .. tostring(c1 and c1.amount) .. " " .. tostring(c1 and c1.requestId) .. "）")
check(not onFloor(b[7]) and used("tester") == 5, "跨過上限的那件照刪；帳本記 5")
check((lastLog("[reward]") or ""):find("account=tester items=6 amount=5 used=5/5 seq=1 result=ok", 1, true) ~= nil,
    "每批一行 reward 紀錄（實際 " .. tostring(lastLog("[reward]")) .. "）")
check(lastLog("[manual_delete]") ~= nil and lastLog("[manual_delete]"):find("removed=6", 1, true) ~= nil,
    "manual_delete 紀錄照舊")

-- ③ 達上限後照刪、不再呼叫 Economy
local c = dropped()
advanceMin(31)
del(player, { c })
check(not onFloor(c) and #credits == 1, "今日已達上限：照刪、不呼叫 Economy")

-- ④ 不同帳戶額度各自獨立
local d = dropped()
advanceMin(31)
del(p2, { d })
check(#credits == 2 and credits[2].account == "other" and credits[2].amount == 1 and used("other") == 1,
    "另一個帳戶不受 tester 達上限影響")

-- ⑤ 換到別格重新計時；放回同一格不重算
local e = dropped()
advanceMin(20)
for i, o in ipairs(sq._objs) do if o._item == e then table.remove(sq._objs, i) break end end
putOnFloor(101, 100, 0, e)
dropHook(e, sq2)
advanceMin(15)
del(p2, { e })
check(not onFloor(e) and #credits == 2, "換到別格後只躺 15 分鐘（總共 35）：照刪、不發")
local f = dropped()
advanceMin(10)
for i, o in ipairs(sq._objs) do if o._item == f then table.remove(sq._objs, i) break end end
putOnFloor(100, 100, 0, f)
dropHook(f, sq)
advanceMin(21)
del(p2, { f })
check(#credits == 3 and used("other") == 2, "撿起後放回同一格不重算：第一次落地滿 31 分鐘就發")

-- ⑥ 引擎沒從格子移除（transmit 回 -1）：清理照舊，但不計件
local g = dropped()
advanceMin(31)
sq.transmitRemoveItemFromSquare = function() return -1 end
del(p2, { g })
sq.transmitRemoveItemFromSquare = realTransmit
check(not onFloor(g) and #credits == 3, "transmit 回 -1：物件照樣移除（不留孤兒），不發獎")

-- ⑥b 觀測表輪替後：舊代裡同一格沿用落地時間，換了格重新計時
local RW = MinidoracatCleaner.Rewards
local RC = MinidoracatCleaner.CONSTANTS
local savedLimit = RC.REWARD_OBSERVE_LIMIT
RC.REWARD_OBSERVE_LIMIT = 1
local tRot = nowMs
RW.observe(-4801, 1, tRot)
RW.observe(-4802, 1, tRot)  -- 輪替：-4801、-4802 進舊代
RW.observe(-4801, 1, tRot + 60000)
RW.observe(-4802, 2, tRot + 60000)
RC.REWARD_OBSERVE_LIMIT = savedLimit
check(RW.matured(-4801, 1, tRot + 30 * 60000) == true, "輪替後同一格：沿用舊代的落地時間")
check(RW.matured(-4802, 2, tRot + 30 * 60000) == false, "輪替後換了格：重新計時")

-- ⑦ 保護清單裡的物品不計件（只算安全地板物品）
sv.ProtectList = "Reward.Kept"
local h = dropped("Reward.Kept")
advanceMin(31)
del(p2, { h })
sv.ProtectList = savedSv.ProtectList
check(not onFloor(h) and #credits == 3, "保護清單物品手動刪除照刪、不發")

-- ⑧ 換日重置；時鐘倒退不重置
econ.day = "20261214"
local j = dropped()
advanceMin(31)
del(player, { j })
check(#credits == 4 and credits[4].account == "tester" and used("tester") == 1 and credits[4].requestId:find("clean:20261214:", 1, true) == 1,
    "換日後 tester 的額度重算")
econ.day = "20261213"
local k = dropped()
advanceMin(31)
del(player, { k })
check(not onFloor(k) and #credits == 4 and ledger().day == "20261214" and used("tester") == 1,
    "獎勵日倒退：照刪、停發、帳本不動（不拿新一天的額度發舊的一天）")
econ.day = "20261214"

-- ⑨ 重啟：帳本在 Global ModData 留著、觀測表清空
local l = dropped()
local pre = {}
for i = 1, 5 do pre[i] = dropped() end
loaded["MinidoracatCleaner_Rewards"] = nil
require "MinidoracatCleaner_Rewards"
advanceMin(31)
local before9 = #credits
del(player, { l })
check(not onFloor(l) and #credits == before9, "重啟前落地的物品：重啟後沒有紀錄，照刪、不發")
local post = {}
for i = 1, 5 do post[i] = dropped() end
advanceMin(31)
del(player, post)
check(#credits == before9 + 1 and credits[#credits].amount == 4 and used("tester") == 5,
    "重啟後帳本還在：tester 已領 1，一批 5 件只再發 4（實際 " .. tostring(credits[#credits].amount) .. "）")
del(player, pre)
check(#credits == before9 + 1, "重啟後第一批 requestId 序號延續（沒有回到 1）且達上限不再發")
check(credits[#credits].requestId ~= credits[4].requestId, "重啟後 requestId 不和重啟前重複")

-- ⑩ Economy 明確拒絕：退額度、冷卻這個帳戶；冷卻過後恢復
econ.reply = function() return { ok = false, error = "account_frozen" } end
local m, n, o = dropped(), dropped(), dropped()
advanceMin(31)
local n0 = #credits
del(p2, { m })
check(#credits == n0 + 1 and used("other") == 0, "Economy 拒絕（帳戶凍結）：退回額度")
econ.reply = nil
del(p2, { n })
check(not onFloor(n) and #credits == n0 + 1, "帳戶冷卻中：照刪、不再呼叫 Economy")
advanceMin(10)
del(p2, { o })
check(#credits == n0 + 2 and used("other") == 1, "冷卻過後恢復入帳")

-- ⑪ 拋錯、回傳重複：錢可能已入帳，額度不退
econ.reply = function() error("boom") end
local q, q2 = dropped(), dropped()
advanceMin(31)
del(p2, { q })
check(used("other") == 2 and (lastLog("[reward]") or ""):find("result=error", 1, true) ~= nil
    and (lastLog("[reward_error]") or ""):find("where=credit error=", 1, true) ~= nil,
    "credit 拋錯：額度不退、紀錄 result=error、reward_error 帶錯誤內容，結算本身不拋錯")
econ.reply = nil
local nq = #credits
local p4 = setmetatable({ _account = "fourth", getUsername = function() return "fourth" end,
    getOnlineID = function() return 51 end }, { __index = player })
del(p4, { q2 })
check(#credits == nq, "credit 拋錯後全服冷卻：別的帳戶這一分鐘也不呼叫 Economy")
econ.reply = function() return { ok = true, duplicate = true } end
local r = dropped()
advanceMin(31)
del(p2, { r })
check(used("other") == 3 and (lastLog("[reward]") or ""):find("result=duplicate", 1, true) ~= nil,
    "回傳 duplicate（沒有新入帳）：額度不退、紀錄 result=duplicate")
econ.reply = nil

-- ⑫ 查不到帳戶、來源額度用完、每日上限 0：都照刪、不發
local p3 = setmetatable({ _account = nil, getOnlineID = function() return 49 end,
    getUsername = function() return "nobody" end }, { __index = player })
local s1 = dropped()
advanceMin(31)
local n12 = #credits
del(p3, { s1 })
check(not onFloor(s1) and #credits == n12, "Economy 查不到帳戶（分割畫面座位、幻影）：照刪、不發")
econ.day = "20261215"
econ.mintCap = econ.minted
local s2, s3 = dropped(), dropped()
advanceMin(31)
local skips = countLogEvent("reward_skip")
del(player, { s2 })
del(player, { s3 })
check(#credits == n12 and countLogEvent("reward_skip") == skips + 1,
    "來源今日額度用完：不呼叫 Economy，reward_skip 一天只寫一次")
econ.mintCap = 1000
sv.RewardDailyCap = 0
local s4 = dropped()
advanceMin(31)
del(player, { s4 })
check(not onFloor(s4) and #credits == n12, "每日上限 0＝不發")
sv.RewardDailyCap = 5

-- ⑬ 結算拋錯不吃掉刪除與稽核行；沒裝 Economy、關閉獎勵時照刪
MinidoracatEconomy.v1.principalOf = function() error("econ broke") end
local u = dropped()
advanceMin(31)
local manualBefore = countLogEvent("manual_delete")
local errorBefore = countLogEvent("reward_error")
del(player, { u })
check(not onFloor(u) and countLogEvent("manual_delete") == manualBefore + 1 and countLogEvent("reward_error") == errorBefore + 1,
    "結算拋錯：照刪、manual_delete 照寫、另寫 reward_error")
MinidoracatEconomy = nil
local w = dropped()
advanceMin(31)
del(player, { w })
check(not onFloor(w) and #credits == n12, "沒裝 Economy：照刪、不發、不報錯")
MinidoracatEconomy = makeEconomy()
sv.RewardEnabled = false
local x1 = dropped()
advanceMin(31)
del(player, { x1 })
check(not onFloor(x1) and #credits == n12, "關閉獎勵：照刪、不發")
sv.RewardEnabled = true

-- ⑭ 週期掃描看到的地上物品也會開始計時（從非主背包拖到地上的物品沒有丟棄 hook）
local y1 = floorItem("Reward.Dragged")
nowMs = nowMs + 61000
runTicks(600)
advanceMin(31)
del(player, { y1 })
check(#credits == n12 + 1 and credits[#credits].amount == 1, "週期掃描看到的物品滿門檻也發")

-- ⑮ 結算回報 rewardResult：只回刪除的人、一批一則，先講實領；沒領到要帶原因與未滿門檻件數
local function sentOf(command)
    local out = {}
    for _, s in ipairs(sentCommands) do
        if s.command == command then out[#out + 1] = s end
    end
    return out
end
local function lastSentOf(command)
    local list = sentOf(command)
    return list[#list]
end
local r0 = #sentOf("rewardResult")
local z1, z2 = dropped(), dropped()
advanceMin(31)
local z3 = dropped()
del(p2, { z1, z2, z3 })
local res = lastSentOf("rewardResult")
check(#sentOf("rewardResult") == r0 + 1 and res.player == p2, "一批只回一則 rewardResult，只送刪除的人")
check(res.args.removed == 3 and res.args.qualified == 2 and res.args.unmatured == 1 and res.args.granted == 2
    and res.args.used == 2 and res.args.cap == 5,
    "rewardResult 帶實領、合格、未滿門檻件數與今日額度（實際 removed=" .. tostring(res.args.removed)
        .. " qualified=" .. tostring(res.args.qualified) .. " unmatured=" .. tostring(res.args.unmatured)
        .. " granted=" .. tostring(res.args.granted) .. "）")
sv.ProtectList = "Reward.Kept"
local z4 = dropped("Reward.Kept")
advanceMin(31)
del(p2, { z4 })
sv.ProtectList = savedSv.ProtectList
res = lastSentOf("rewardResult")
check(res.args.qualified == 0 and res.args.unmatured == 0 and res.args.granted == 0 and res.args.reason == "none",
    "不合格（保護清單）：qualified 與 unmatured 都是 0，客戶端講「不計入」")
econ.reply = function() return { ok = false, error = "account_frozen" } end
local z5, z5a = dropped(), dropped()
advanceMin(31)
del(p2, { z5 })
econ.reply = nil
res = lastSentOf("rewardResult")
check(res.args.reason == "rejected" and res.args.error == "account_frozen", "Economy 拒絕帶帳戶層錯誤碼")
advanceMin(5)
local n5a = #credits
del(p2, { z5a })
res = lastSentOf("rewardResult")
check(#credits == n5a and res.args.reason == "rejected" and res.args.error == "account_frozen",
    "帳戶冷卻中沿用原本的錯誤碼（玩家看到同一句，不是全服暫停）")
econ.reply = function() return { ok = false, error = "invalid_args" } end
advanceMin(11)
local z5b = dropped()
advanceMin(31)
del(p2, { z5b })
econ.reply = nil
check(lastSentOf("rewardResult").args.error == nil, "非帳戶層錯誤（invalid_args）不回錯誤碼")
advanceMin(2)
r0 = #sentOf("rewardResult")
local z6 = dropped()
advanceMin(31)
sq.transmitRemoveItemFromSquare = function() return -1 end
del(p2, { z6 })
sq.transmitRemoveItemFromSquare = realTransmit
check(#sentOf("rewardResult") == r0, "沒有確實移除的地上物品：不回 rewardResult")
MinidoracatEconomy = nil
local z7 = dropped()
advanceMin(31)
del(p2, { z7 })
MinidoracatEconomy = makeEconomy()
check(#sentOf("rewardResult") == r0, "沒裝 Economy：不回 rewardResult（玩家無事可做）")

-- ⑯ 進服查詢 rewardStatusQuery：玩家拿自己的額度；有沙盒權限的人另拿設定問題碼
local savedCapability = Capability
Capability = { SandboxOptions = "SandboxOptions" }
local function query(p, command, args)
    nowMs = nowMs + 6000
    for _, fn in ipairs(clientCommandHandlers) do
        fn("MinidoracatCleaner", command, p, args or {})
    end
end
local notAdmin = function() return { hasCapability = function() return false end } end
local admin = setmetatable({ _account = "boss", getUsername = function() return "boss" end,
    getOnlineID = function() return 50 end,
    getRole = function() return { hasCapability = function(_, cap) return cap == Capability.SandboxOptions end } end },
    { __index = player })
p2.getRole, p3.getRole = notAdmin, notAdmin
MinidoracatEconomy.v1.rewardDay = function() return econ.day, nowMs + 3600000 end
query(p2, "rewardStatusQuery")
local st = lastSentOf("rewardStatus")
check(st and st.player == p2 and st.args.state == "ok" and st.args.used == used("other") and st.args.cap == 5
    and st.args.perItem == 1 and st.args.floorMinutes == 30 and st.args.resetInSec == 3600 and st.args.issues == nil,
    "一般玩家：回自己的今日額度與重設秒數，不帶設定問題")
ledger().used.other = 5
query(p2, "rewardStatusQuery")
check(lastSentOf("rewardStatus").args.state == "cap_reached", "達個人上限：state=cap_reached")
econ.mintCap = 0
query(admin, "rewardStatusQuery")
st = lastSentOf("rewardStatus")
check(st.player == admin and st.args.state == "paused" and st.args.issues and st.args.issues[1] == "source_zero",
    "來源額度 0：玩家看到 paused；服主另收 source_zero")
query(p3, "rewardStatusQuery")
check(lastSentOf("rewardStatus").args.state == "no_account", "查不到帳戶優先於來源暫停：講帳戶問題")
econ.enabled = false
query(admin, "rewardStatusQuery")
check(lastSentOf("rewardStatus").args.issues[1] == "source_disabled", "來源關閉：服主收 source_disabled")
econ.enabled, econ.mintCap = true, 1000
local nStatus = #sentOf("rewardStatus")
query(admin, "rewardStatusQuery")
check(#sentOf("rewardStatus") == nStatus + 1 and lastSentOf("rewardStatus").args.issues == nil,
    "設定正常：服主不收問題碼")
query(p3, "rewardStatusQuery")
check(lastSentOf("rewardStatus").args.state == "no_account" and lastSentOf("rewardStatus").args.used == 0,
    "查不到帳戶：state=no_account，不帶別人的額度")
nStatus = #sentOf("rewardStatus")
MinidoracatEconomy = nil
query(p2, "rewardStatusQuery")
check(#sentOf("rewardStatus") == nStatus, "沒裝 Economy：一般玩家不收任何狀態")
query(admin, "rewardStatusQuery")
check(#sentOf("rewardStatus") == nStatus + 1 and lastSentOf("rewardStatus").args.issues[1] == "no_economy"
    and lastSentOf("rewardStatus").args.state == nil, "沒裝 Economy：服主只收 no_economy")
MinidoracatEconomy = makeEconomy()
sv.RewardEnabled = false
nStatus = #sentOf("rewardStatus")
query(admin, "rewardStatusQuery")
sv.RewardEnabled = true
check(#sentOf("rewardStatus") == nStatus, "關閉獎勵：誰都不回")
nStatus = #sentOf("rewardStatus")
for _, fn in ipairs(clientCommandHandlers) do fn("MinidoracatCleaner", "rewardStatusQuery", p2, {}) end
for _, fn in ipairs(clientCommandHandlers) do fn("MinidoracatCleaner", "rewardStatusQuery", p2, {}) end
check(#sentOf("rewardStatus") == nStatus + 1, "狀態查詢有節流：同一人連送兩次只回一次")

-- ⑰ 右鍵預查 rewardPeek：只查觀測表；件數超過一次刪除上限整批拒
local pk1, pk2 = dropped(), dropped()
advanceMin(31)
local pk3 = dropped()
advanceMin(5)
local pk4 = dropped()
advanceMin(5)
local function posOf(item) return MinidoracatCleaner.packSquarePos(worldObjOf(item):getSquare()) end
query(p2, "rewardPeek", { token = 7, ids = { pk1:getID(), pk2:getID(), pk4:getID(), pk3:getID(), -77 },
    pos = { posOf(pk1), posOf(pk2) + 1, posOf(pk4), posOf(pk3), 5 } })
local pv = lastSentOf("rewardPeek")
check(pv and pv.player == p2 and pv.args.token == 7 and #pv.args.ok == 1 and pv.args.ok[1] == pk1:getID(),
    "預查：只有在原格子躺滿門檻的回合格（換了格、查無紀錄都不算）")
check(pv.args.waitMin == 20, "預查：沒合格的最快幾分鐘（實際 " .. tostring(pv.args.waitMin) .. "）")
local many, manyPos = {}, {}
for i = 1, MinidoracatCleaner.CONSTANTS.MANUAL_DELETE_LIMIT + 1 do many[i] = i; manyPos[i] = 1 end
local nPeek = #sentOf("rewardPeek")
query(p2, "rewardPeek", { token = 8, ids = many, pos = manyPos })
check(#sentOf("rewardPeek") == nPeek, "預查超過一次刪除上限：整批不回")
many[#many] = nil
query(p2, "rewardPeek", { token = 9, ids = many, pos = manyPos })
check(#sentOf("rewardPeek") == nPeek + 1, "預查剛好上限：照回")
do
    -- 離玩家超過 UI_REFRESH_RADIUS 的格子一律查無：不能拿一件物品 ID 配遠處格子找它在哪
    local far = MinidoracatCleaner.packSquarePos({ getX = function() return 100 + 9 end,
        getY = function() return 100 end, getZ = function() return 0 end })
    local nearPos = posOf(pk1)
    MinidoracatCleaner.Rewards.observe(pk1:getID(), far, nowMs - 40 * 60000)
    MinidoracatCleaner.Rewards.observe(pk2:getID(), nearPos, nowMs - 40 * 60000)
    query(p2, "rewardPeek", { token = 10, ids = { pk1:getID(), pk2:getID() }, pos = { far, nearPos } })
    local pf = lastSentOf("rewardPeek")
    check(pf.args.token == 10 and #pf.args.ok == 1, "預查：遠處的格子不算合格，玩家附近的照算（實際 "
        .. tostring(#pf.args.ok) .. "）")
end

-- ⑱ 審查補強：暫停條件、冷卻分類、門檻 0、每件多枚、未合格時講今天發不了的原因
do
    econ.day = "20261220"
    econ.reply = nil
    advanceMin(15)
    -- 手動刪除關閉、倖存幣停用：狀態講暫停；倖存幣停用時服主另收 currency_off，結算不呼叫 Economy
    local savedManual = sv.AllowManualDelete
    sv.AllowManualDelete = false
    query(p2, "rewardStatusQuery")
    sv.AllowManualDelete = savedManual
    check(lastSentOf("rewardStatus").args.state == "paused", "手動刪除關閉：狀態是 paused")
    econ.currencyOn = false
    query(admin, "rewardStatusQuery")
    local sc = lastSentOf("rewardStatus")
    check(sc.args.state == "paused" and sc.args.issues and sc.args.issues[1] == "currency_off",
        "倖存幣停用：狀態 paused，服主收 currency_off")
    local cf = dropped()
    advanceMin(31)
    local ncf = #credits
    del(p2, { cf })
    check(#credits == ncf and lastSentOf("rewardResult").args.reason == "source_off", "倖存幣停用：照刪、不呼叫 Economy")
    econ.currencyOn = nil

    -- 帳本的日子比 Economy 的獎勵日新：狀態講暫停
    econ.day = "20261219"
    query(p2, "rewardStatusQuery")
    check(lastSentOf("rewardStatus").args.state == "paused", "獎勵日倒退：狀態是 paused")
    query(admin, "rewardStatusQuery")
    local db = lastSentOf("rewardStatus").args.issues
    check(db and db[1] == "day_behind", "獎勵日倒退：服主收 day_behind（實際 " .. tostring(db and db[1]) .. "）")
    econ.day = "20261221"

    -- 來源層錯誤全服冷卻；帳戶層以外的其他錯誤只冷卻那個帳戶；rate_limited 不冷卻
    econ.reply = function() return { ok = false, error = "source_disabled" } end
    local s1, s2 = dropped(), dropped()
    advanceMin(31)
    local ns = #credits
    del(player, { s1 })
    econ.reply = nil
    del(p2, { s2 })
    check(#credits == ns + 1 and lastSentOf("rewardResult").args.reason == "cooldown",
        "來源層拒絕（source_disabled）：另一個帳戶也冷卻")
    advanceMin(2)
    econ.reply = function() return { ok = false, error = "invalid_args" } end
    local s3, s4 = dropped(), dropped()
    advanceMin(31)
    ns = #credits
    del(player, { s3 })
    econ.reply = nil
    del(p2, { s4 })
    check(#credits == ns + 2 and credits[#credits].account == "other",
        "其他拒絕（invalid_args）只冷卻那個帳戶，不連累別人")
    econ.reply = function() return { ok = false, error = "rate_limited" } end
    local s5, s6 = dropped(), dropped()
    advanceMin(31)
    ns = #credits
    del(p2, { s5 })
    econ.reply = nil
    del(p2, { s6 })
    check(#credits == ns + 2 and credits[#credits].account == "other", "rate_limited 不冷卻：下一批照常呼叫")

    -- credit 拋錯後的全服冷卻期間，狀態查詢也講暫停；冷卻過後恢復
    econ.reply = function() error("boom2") end
    local cz = dropped()
    advanceMin(31)
    del(p4, { cz })
    econ.reply = nil
    p4.getRole = notAdmin
    query(p4, "rewardStatusQuery")
    check(lastSentOf("rewardStatus").args.state == "paused", "credit 拋錯後的冷卻期間：別人的狀態也是 paused")
    advanceMin(2)
    query(p4, "rewardStatusQuery")
    check(lastSentOf("rewardStatus").args.state == "ok", "冷卻過後：狀態回到 ok")

    -- 每件多枚：乘上件數，超過上限截到上限
    sv.RewardPerItem = 2
    local m1, m2, m3 = dropped(), dropped(), dropped()
    advanceMin(31)
    local usedBefore = used("other")
    del(p2, { m1 })
    check(credits[#credits].amount == 2, "每件 2 枚：1 件入帳 2")
    del(p2, { m2, m3 })
    check(credits[#credits].amount == 5 - usedBefore - 2 and used("other") == 5,
        "每件 2 枚、2 件但只剩額度：截到上限（實際 " .. tostring(credits[#credits].amount) .. "）")
    sv.RewardPerItem = 1

    -- 一件都不合格、但今天已達上限：rewardResult 講上限，不講「還沒躺滿」
    local u1 = dropped()
    advanceMin(1)
    del(p2, { u1 })
    local ru = lastSentOf("rewardResult").args
    check(ru.qualified == 0 and ru.unmatured == 1 and ru.reason == "cap_reached" and ru.cap == 5,
        "未滿門檻但已達上限：原因是 cap_reached（實際 " .. tostring(ru.reason) .. "）")

    -- 門檻 0：不看落地時間（沒有落地紀錄也發）
    sv.RewardFloorMinutes = 0
    local f0 = floorItem()
    local nf = #credits
    del(player, { f0 })
    sv.RewardFloorMinutes = 30
    check(#credits == nf + 1 and credits[#credits].account == "tester", "門檻 0：沒有落地紀錄的安全地上物品也發")

    -- 執行中才打開獎勵（Economy 還沒有這個來源）：狀態查詢就會登記，服主馬上看得到來源列
    loaded["MinidoracatCleaner_Rewards"] = nil
    require "MinidoracatCleaner_Rewards"
    econ.registered = 0
    query(p4, "rewardStatusQuery")
    check(econ.registered == 1 and lastSentOf("rewardStatus").args.state == "ok",
        "狀態查詢登記來源：開機後才打開獎勵也不會一直卡在暫停")
    -- 狀態查詢是唯讀的：沒有帳本時不建帳本（ModData.get，不是 getOrCreate）
    local savedLedger = store.MinidoracatCleanerRewards
    store.MinidoracatCleanerRewards = nil
    query(p4, "rewardStatusQuery")
    check(store.MinidoracatCleanerRewards == nil and lastSentOf("rewardStatus").args.used == 0,
        "沒有帳本時狀態查詢不建帳本，額度回 0")
    store.MinidoracatCleanerRewards = savedLedger

    -- 觀測表一個門檻內就又滿：不再輪替（會把還沒躺滿的全部丟掉），新的這件不記，寫一行提醒
    local RW2 = MinidoracatCleaner.Rewards
    local savedLimit2 = RC.REWARD_OBSERVE_LIMIT
    RC.REWARD_OBSERVE_LIMIT = 1
    local t1 = nowMs
    RW2.observe(-4901, 1, t1)
    RW2.observe(-4902, 1, t1)          -- 第一次輪替
    RW2.observe(-4903, 1, t1 + 60000)  -- 一分鐘後又滿：不輪替
    RC.REWARD_OBSERVE_LIMIT = savedLimit2
    check(RW2.matured(-4902, 1, t1 + 31 * 60000) == true and RW2.matured(-4901, 1, t1 + 31 * 60000) == true,
        "觀測表太快又滿：已記的不被輪替丟掉")
    check(RW2.matured(-4903, 1, t1 + 31 * 60000) == false and lastLog("[reward_observe_full]") ~= nil,
        "觀測表太快又滿：新的不記，寫 reward_observe_full")
    RC.REWARD_OBSERVE_LIMIT = 1
    RW2.observe(-4901, 2, t1 + 2 * 60000)  -- 表滿時換格
    RW2.observe(-4901, 1, t1 + 3 * 60000)  -- 搬回原格
    RC.REWARD_OBSERVE_LIMIT = savedLimit2
    check(RW2.matured(-4901, 1, t1 + 31 * 60000) == false,
        "觀測表滿時換了格：舊紀錄作廢，搬回原格不沿用搬走前的落地時間")
end
Capability = savedCapability
p2.getRole = nil

for name, value in pairs(savedSv) do sv[name] = value end
sq.transmitRemoveItemFromSquare = savedTransmit
sq2.transmitRemoveItemFromSquare = savedTransmit
player._account = nil
MinidoracatEconomy = savedEconomy
ModData = savedModData
isClient, isServer = savedIsClient, savedIsServer
onlineRoster = savedRoster
end)()

-- ===== 情境四十九：清理獎勵的客戶端介面（2026-12-13 介面裁定）=====
;(function()
print("情境四十九：清理獎勵介面（進服介紹一次、刪除提示的規則／額度／預查、合格物品亮綠框、結算通知與同原因節流、服主捷徑）")
local U = MinidoracatCleaner.RewardUI
local Skin = MinidoracatCleanerSkin
local sv = SandboxVars.MinidoracatCleanerFor42
local saved = { isClient = isClient, getText = getText, sendClientCommand = sendClientCommand, ISToolTip = ISToolTip,
    getPlayer = getPlayer, getSpecificPlayer = getSpecificPlayer, MinidoracatEconomy = MinidoracatEconomy,
    notify = Skin.notify, RewardEnabled = sv.RewardEnabled, ProtectList = sv.ProtectList }
isClient = function() return true end
sv.RewardEnabled = true
getText = function(key, ...) return key .. ":" .. table.concat({ ... }, "|") end
local sent, toasts = {}, {}
sendClientCommand = function(p, _, command, args) sent[#sent + 1] = { player = p, command = command, args = args } end
Skin.notify = function(_, message, kind) toasts[#toasts + 1] = { text = message, kind = kind } end
local tipRenders = 0
ISToolTip = { new = function()
    return { initialise = function() end, setVisible = function() end, description = "" }
end, render = function() tipRenders = tipRenders + 1 end }
getPlayer = function() return player end
getSpecificPlayer = function() return player end
local function has(text, needle) return text ~= nil and text:find(needle, 1, true) ~= nil end
local function lastToast() return toasts[#toasts] end
local function countSent(command)
    local n = 0
    for _, s in ipairs(sent) do if s.command == command then n = n + 1 end end
    return n
end

local function square(x)
    return { getX = function() return x end, getY = function() return 7 end, getZ = function() return 0 end }
end
local function floorThing(fullType, x)
    local item = makeItem(fullType or "Base.Junk")
    local wo = { lit = false }
    local sqr = square(x)
    function wo:getSquare() return sqr end
    function wo:isIgnoreRemoveSandbox() return false end
    function wo:setHighlighted(_, on) self.lit = on end
    function wo:setHighlightColor(_, r, g, b) self.color = { r, g, b } end
    function wo:setOutlineHighlightCol() end
    item.getWorldItem = function() return wo end
    return item, wo
end
local function menuOption()
    return {}
end

-- ① 進服狀態：每次連線只跳一次介紹，用金框
U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 12, floorMinutes = 30, resetInSec = 3600 })
check(#toasts == 1 and has(toasts[1].text, "IGUI_MinidoracatCleaner_RewardIntro") and toasts[1].kind == "reward",
    "進服有額度：跳一次清理獎勵介紹（金框）")
U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 12, floorMinutes = 30, resetInSec = 3600 })
check(#toasts == 1, "同一次連線再收到狀態：不再跳介紹")

-- ② 刪除提示：規則、預查中、今日額度；只送安全地板物品的預查（保護清單、非地上不送）
sv.ProtectList = "Base.Kept"
local a, woA = floorThing("Base.Junk", 1)
local b, woB = floorThing("Base.Junk", 2)
local kept, woK = floorThing("Base.Kept", 3)
local inBag = makeItem("Base.Junk")
inBag.getWorldItem = function() return nil end
nowMs = nowMs + 1000
local opt = menuOption()
U.decorateDeleteOption(opt, 0, { a, b, kept, inBag })
local peek = sent[#sent]
check(peek and peek.command == "rewardPeek" and #peek.args.ids == 2 and peek.args.ids[1] == a:getID()
    and peek.args.pos[2] == MinidoracatCleaner.packSquarePos(woB:getSquare()),
    "預查只送安全地板物品的 ID 與目前格子")
local desc = opt.toolTip and opt.toolTip.description
check(has(desc, "IGUI_MinidoracatCleaner_RewardRule:1|30") and has(desc, "IGUI_MinidoracatCleaner_RewardRuleFloor:30")
    and has(desc, "IGUI_MinidoracatCleaner_RewardPeekPending") and has(desc, "IGUI_MinidoracatCleaner_RewardQuota:18|30"),
    "提示寫規則、門檻、預查中與剩餘額度（實際 " .. tostring(desc) .. "）")

-- ③ 預查回覆：對不上 token 不理；對上了寫件數與最快幾分鐘，滑到選項上合格的亮綠框
U.onPeek({ token = peek.args.token + 1, ok = { a:getID() } })
check(has(opt.toolTip.description, "RewardPeekPending"), "token 對不上的預查回覆不採用")
U.onPeek({ token = peek.args.token, ok = { a:getID(), kept:getID() }, waitMin = 5 })
desc = opt.toolTip.description
check(has(desc, "IGUI_MinidoracatCleaner_RewardPeek:3|1") and has(desc, "IGUI_MinidoracatCleaner_RewardPeekWait:5")
    and not has(desc, "RewardPeekPending"),
    "預查結果：地上 3 件中 1 件會計入（沒送查的物品不算），最快 5 分鐘（實際 " .. tostring(desc) .. "）")
opt.onHighlight(opt, {}, true, opt.onHighlightParams[1])
check(woA.lit == true and woA.color and woA.color[2] == 1 and woA.color[1] < 1 and not woB.lit and not woK.lit,
    "滑到刪除選項：只有合格的物品亮綠框")
opt.onHighlight(opt, {}, false, opt.onHighlightParams[1])
check(woA.lit == false, "離開選項或選單關閉：外框熄滅")

-- ④ 選項亮著時預查才回來：馬上亮；900ms 內再開選單不再送預查
nowMs = nowMs + 1000
local opt2 = menuOption()
local nSent = #sent
U.decorateDeleteOption(opt2, 0, { a, b })
opt2.onHighlight(opt2, {}, true, opt2.onHighlightParams[1])
U.onPeek({ token = sent[#sent].args.token, ok = { b:getID() } })
check(#sent == nSent + 1 and woB.lit == true, "預查晚到但選項亮著：合格的立刻亮框")
opt2.onHighlight(opt2, {}, false, opt2.onHighlightParams[1])
local opt3 = menuOption()
U.decorateDeleteOption(opt3, 0, { a })
check(#sent == nSent + 1 and not has(opt3.toolTip.description, "RewardPeek"),
    "900ms 內再開選單：不送預查、提示不寫預查行")

-- ⑤ 結算通知：先講實領；沒領到講原因，同一原因 30 秒內只講一次
local n0 = #toasts
U.onResult({ removed = 3, qualified = 2, unmatured = 1, granted = 2, used = 14, cap = 30 })
check(#toasts == n0 + 1 and has(lastToast().text, "IGUI_MinidoracatCleaner_RewardGotPartial:2|3|2|16")
    and lastToast().kind == "reward", "有入帳：講實領、合格件數與剩餘額度（金框）")
U.onResult({ removed = 3, qualified = 0, unmatured = 3, granted = 0, reason = "none" })
check(has(lastToast().text, "IGUI_MinidoracatCleaner_RewardNoneUnmatured:3|30"), "沒領到：講還沒滿 30 分鐘")
local n1 = #toasts
nowMs = nowMs + 10000
U.onResult({ removed = 1, qualified = 0, unmatured = 1, granted = 0, reason = "none" })
check(#toasts == n1, "同一原因 30 秒內不再提醒")
nowMs = nowMs + 21000
U.onResult({ removed = 1, qualified = 0, unmatured = 1, granted = 0, reason = "none" })
check(#toasts == n1 + 1, "超過 30 秒：再提醒一次")
U.onResult({ removed = 1, qualified = 1, granted = 0, reason = "rejected", error = "account_frozen", used = 14, cap = 30 })
check(has(lastToast().text, "IGUI_MinidoracatCleaner_RewardNoneFrozen"), "帳戶凍結：講凍結")
U.onResult({ removed = 1, qualified = 0, unmatured = 0, granted = 0, reason = "none" })
check(has(lastToast().text, "IGUI_MinidoracatCleaner_RewardNoneIneligible:1"), "不合格的物品：講不計入")

-- ⑥ 刪到上限：提示改講上限與重設時間，不再送預查
U.onResult({ removed = 16, qualified = 16, granted = 16, used = 30, cap = 30 })
nowMs = nowMs + 1000
nSent = countSent("rewardPeek")
local opt4 = menuOption()
U.decorateDeleteOption(opt4, 0, { a })
check(countSent("rewardPeek") == nSent and has(opt4.toolTip.description, "IGUI_MinidoracatCleaner_RewardQuotaFullReset:30|"),
    "達上限：不送預查，提示寫上限與約多久後重設")
nowMs = nowMs + 3600 * 1000
local nStatusQ = countSent("rewardStatusQuery")
local opt5 = menuOption()
U.decorateDeleteOption(opt5, 0, { a })
check(has(opt5.toolTip.description, "IGUI_MinidoracatCleaner_RewardQuota:30|30") and countSent("rewardPeek") == nSent + 1,
    "過了重設時間：額度回滿、恢復預查")
check(countSent("rewardStatusQuery") == nStatusQ + 1, "過了重設時間：向伺服器重查新一天的狀態")

-- ⑦ 服主：設定問題一則紅色提醒；來源額度 0 才有管理台捷徑，打不開要說
local opened = {}
MinidoracatEconomy = { v1 = { Client = { CAPABILITIES = { adminSources = true },
    openAdminSources = function(modId) opened[#opened + 1] = modId; return false, "forbidden" end } } }
local menu = { options = {} }
function menu:addOption(label, target, fn, p1) local o = { label = label, target = target, fn = fn, p1 = p1 }
    self.options[#self.options + 1] = o; return o end
U.addAdminShortcut(menu, 0)
check(#menu.options == 0, "沒有設定問題：不加管理台捷徑")
U.onStatus({ state = "paused", perItem = 1, cap = 30, used = 0, floorMinutes = 30, issues = { "source_zero", "bogus" } })
check(has(lastToast().text, "IGUI_MinidoracatCleaner_RewardSetupIssue:IGUI_MinidoracatCleaner_RewardIssue_source_zero:")
    and not has(lastToast().text, "bogus") and lastToast().kind == "error", "服主收到設定問題的紅色提醒（不認得的碼不顯示）")
U.addAdminShortcut(menu, 0)
check(#menu.options == 1 and menu.options[1].label:find("RewardOpenSources", 1, true), "來源額度 0：加管理台捷徑")
menu.options[1].fn(menu.options[1].target, menu.options[1].p1)
check(opened[1] == "MinidoracatCleanerFor42" and has(lastToast().text, "RewardOpenSourcesFailed"),
    "捷徑開 Cleaner 的來源頁；沒有權限時提示打不開")
MinidoracatEconomy.v1.Client.openAdminSources = function() return false, "unavailable" end
menu.options[1].fn(menu.options[1].target, menu.options[1].p1)
check(has(lastToast().text, "RewardOpenSourcesUnavailable"), "管理台還沒載好：講現在打不開，不說沒權限")
local nIssueToast = #toasts
U.onStatus({ state = "paused", perItem = 1, cap = 30, used = 0, floorMinutes = 30, issues = { "source_zero" } })
check(#toasts == nIssueToast, "重查帶回同一批設定問題：不再跳提醒")
local seatMenu = { options = {}, addOption = menu.addOption }
U.addAdminShortcut(seatMenu, 1)
check(#seatMenu.options == 0, "分割畫面副座位：不加管理台捷徑")

-- ⑦b 接線：右鍵選單的刪除選項真的掛上提示；客戶端的伺服器指令分派認得三則回覆
local savedPane, savedTexture = ISInventoryPane, getTexture
ISInventoryPane = { getActualItems = function(items) return items end }
getTexture = function() return nil end
local ctx = { options = {} }
function ctx:addOption(label, target, fn, p1) local o = { label = label, target = target, fn = fn, p1 = p1 }
    self.options[#self.options + 1] = o; return o end
nowMs = nowMs + 1000
a.getDisplayName = function() return "Junk" end
INVENTORY_MENU_HANDLERS[1](0, ctx, { a })
check(ctx.options[1] and ctx.options[1].toolTip ~= nil and #ctx.options == 2,
    "右鍵選單：刪除選項掛上獎勵提示；服主有設定問題時多一列捷徑")
ISInventoryPane, getTexture = savedPane, savedTexture
local nToast = #toasts
for _, fn in ipairs(SERVER_COMMAND_HANDLERS) do
    fn("MinidoracatCleaner", "rewardResult", { removed = 1, qualified = 1, granted = 1, used = 1, cap = 30 })
end
check(#toasts == nToast + 1 and has(lastToast().text, "IGUI_MinidoracatCleaner_RewardGot:1|29"),
    "客戶端收到 rewardResult 會顯示結算通知")

-- ⑦c 審查補強：狀態重查、每幀補回綠框、預查逾時、副座位、門檻 0、先講今天發不了的原因
do
    -- 狀態不是 ok：開選單就重查，10 秒內不重送
    nowMs = nowMs + 11000
    U.onStatus({ state = "paused", perItem = 1, cap = 30, used = 0, floorMinutes = 30 })
    local q0 = countSent("rewardStatusQuery")
    U.decorateDeleteOption(menuOption(), 0, { a })
    U.decorateDeleteOption(menuOption(), 0, { a })
    check(countSent("rewardStatusQuery") == q0 + 1, "狀態暫停時開選單：重查一次，10 秒內不重送")
    -- 結算和狀態對不上（暫停中卻入帳）：重查
    nowMs = nowMs + 11000
    U.onResult({ removed = 1, qualified = 1, granted = 1, used = 1, cap = 30 })
    check(countSent("rewardStatusQuery") == q0 + 2, "暫停中卻入帳：重查狀態")
    nowMs = nowMs + 11000
    U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 1, floorMinutes = 30 })
    local q1 = countSent("rewardStatusQuery")
    U.decorateDeleteOption(menuOption(), 0, { a })
    check(countSent("rewardStatusQuery") == q1, "狀態正常、沒有設定問題：開選單不重查")
    U.onResult({ removed = 1, qualified = 1, granted = 0, reason = "source_off", used = 1, cap = 30 })
    check(countSent("rewardStatusQuery") == q1 + 1, "照常卻被擋（來源暫停）：重查狀態")

    -- 選項亮著時原版物品欄每幀把框蓋回原版色：提示每幀畫的時候補回綠框
    nowMs = nowMs + 1000
    local o = menuOption()
    U.decorateDeleteOption(o, 0, { a })
    U.onPeek({ token = sent[#sent].args.token, ok = { a:getID() }, waitMin = 0 })
    o.onHighlight(o, {}, true, o.onHighlightParams[1])
    woA.color = { 1, 1, 1 }
    local r0 = tipRenders
    o.toolTip:render()
    check(tipRenders == r0 + 1 and woA.lit and woA.color[1] < 1 and woA.color[2] == 1,
        "原版下一幀蓋回原色：提示畫的時候補回綠框（也照畫原版提示）")
    o.onHighlight(o, {}, false, o.onHighlightParams[1])
    woA.color = { 1, 1, 1 }
    o.toolTip:render()
    check(woA.color[1] == 1, "選項熄滅後：不再補框")

    -- 預查等不到（伺服器節流丟掉）：3 秒後拿掉「查詢中」
    nowMs = nowMs + 1000
    local ot = menuOption()
    U.decorateDeleteOption(ot, 0, { a })
    nowMs = nowMs + 2000
    ot.toolTip:render()
    check(has(ot.toolTip.description, "RewardPeekPending"), "預查 2 秒還沒回：照寫查詢中")
    nowMs = nowMs + 1000
    ot.toolTip:render()
    check(not has(ot.toolTip.description, "RewardPeekPending"), "預查 3 秒還沒回：拿掉查詢中那一行")

    -- 分割畫面副座位：不借主座額度，不送預查，講帳戶問題
    nowMs = nowMs + 1000
    local nPeek = countSent("rewardPeek")
    local os2 = menuOption()
    U.decorateDeleteOption(os2, 1, { a })
    check(countSent("rewardPeek") == nPeek and has(os2.toolTip.description, "RewardNoAccount")
        and not has(os2.toolTip.description, "RewardQuota:"), "副座位：不送預查，提示講沒有帳戶")

    -- 門檻 0：不送預查，安全地板物品全部算合格
    local savedFloor = sv.RewardFloorMinutes
    sv.RewardFloorMinutes = 0
    U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 1, floorMinutes = 0 })
    nowMs = nowMs + 1000
    local o0 = menuOption()
    U.decorateDeleteOption(o0, 0, { a, b })
    check(countSent("rewardPeek") == nPeek and has(o0.toolTip.description, "IGUI_MinidoracatCleaner_RewardPeek:2|2")
        and not has(o0.toolTip.description, "RewardRuleFloor"), "門檻 0：不送預查，兩件都算合格")

    -- 服主把門檻從 0 改成 30（沙盒值同步到客戶端）：不再走免預查，並重查狀態
    sv.RewardFloorMinutes = 30
    nowMs = nowMs + 11000
    local qf, pf = countSent("rewardStatusQuery"), countSent("rewardPeek")
    U.decorateDeleteOption(menuOption(), 0, { a })
    check(countSent("rewardStatusQuery") == qf + 1 and countSent("rewardPeek") == pf + 1,
        "沙盒門檻和上次回報的不同：重查狀態、改送預查")
    -- 手上還是門檻 0 卻收到未滿門檻：重查；通知寫沙盒的分鐘數，不寫 0
    nowMs = nowMs + 31000
    U.onResult({ removed = 1, qualified = 0, unmatured = 1, granted = 0, reason = "none" })
    check(countSent("rewardStatusQuery") == qf + 2 and has(lastToast().text, "IGUI_MinidoracatCleaner_RewardNoneUnmatured:1|30"),
        "門檻 0 卻有未滿門檻的物品：重查，通知寫 30 分鐘")
    sv.RewardFloorMinutes = savedFloor
    U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 1, floorMinutes = 30 })

    -- 分割畫面：最後畫的是副座時，重查照樣用座位 0 送（狀態是主座的）
    local seat1 = { seat = 1 }
    getPlayer = function() return seat1 end
    nowMs = nowMs + 11000
    U.onResult({ removed = 1, qualified = 1, granted = 0, reason = "source_off", used = 1, cap = 30 })
    getPlayer = function() return player end
    local lastQ
    for _, sc in ipairs(sent) do if sc.command == "rewardStatusQuery" then lastQ = sc end end
    check(lastQ and lastQ.player == player, "副座是最後畫的那位時：重查照樣用座位 0 送")

    -- 重查被 10 秒節流擋下：記著，過了 10 秒開選單補送一次
    nowMs = nowMs + 3000
    local qs = countSent("rewardStatusQuery")
    U.onResult({ removed = 1, qualified = 1, granted = 0, reason = "source_off", used = 1, cap = 30 })
    check(countSent("rewardStatusQuery") == qs, "10 秒內的重查先不送")
    nowMs = nowMs + 8000
    U.decorateDeleteOption(menuOption(), 0, { a })
    nowMs = nowMs + 1000
    U.decorateDeleteOption(menuOption(), 0, { a })
    check(countSent("rewardStatusQuery") == qs + 1, "被節流擋下的重查：過了 10 秒開選單補送一次")

    -- 一件都不合格但今天已達上限：講上限，不講還沒躺滿
    nowMs = nowMs + 31000
    U.onResult({ removed = 2, qualified = 0, unmatured = 2, granted = 0, reason = "cap_reached", used = 30, cap = 30 })
    check(has(lastToast().text, "IGUI_MinidoracatCleaner_RewardNoneCap:30"), "未滿門檻但已達上限：講上限")
    U.onStatus({ state = "ok", perItem = 1, cap = 30, used = 1, floorMinutes = 30 })
end

-- ⑧ 關閉獎勵：提示與查詢都不做
sv.RewardEnabled = false
local opt6 = menuOption()
nSent = #sent
U.decorateDeleteOption(opt6, 0, { a })
U.requestStatus()
check(opt6.toolTip == nil and #sent == nSent, "關閉獎勵：刪除選項沒有獎勵提示、進服不查")

isClient, getText, sendClientCommand, ISToolTip = saved.isClient, saved.getText, saved.sendClientCommand, saved.ISToolTip
getPlayer, getSpecificPlayer, MinidoracatEconomy = saved.getPlayer, saved.getSpecificPlayer, saved.MinidoracatEconomy
Skin.notify = saved.notify
sv.RewardEnabled, sv.ProtectList = saved.RewardEnabled, saved.ProtectList
end)()

print()
print("情境五十一：說明文字與實際行為一致（高容忍單一項設 0、動物超過 2 倍不先警告、0 只停用共用預設值）")
;(function()
local sv = SandboxVars.MinidoracatCleanerFor42
local saved = { sv.HighToleranceMaxPerType, sv.HighToleranceMaxPerTypeArea }
-- 沒有丟棄者標記的地上物，跑完警告輪與清理輪後剩幾件。預設 25 件全在同一個區塊；給了 twoChunks 就兩個相鄰區塊各 13 件
local function remain(fullType, perChunk, perArea, twoChunks)
    for key in pairs(world) do world[key] = nil end
    sv.HighToleranceMaxPerType, sv.HighToleranceMaxPerTypeArea = perChunk, perArea
    for i = 1, twoChunks and 26 or 25 do
        putOnFloor(96 + (twoChunks and (i % 2) * 8 or i % 8), 96, 0, makeItem(fullType, nil))
    end
    for _ = 1, 2 do
        nowMs = nowMs + 61000
        runTicks(600)
    end
    return countFloor(fullType, false)
end
check(remain("Base.H51a", 0, 20) == 20, "高容忍：區塊上限 0、區域上限 20 → 照樣清到 20")
check(remain("Base.H51b", 20, 0) == 20, "高容忍：區塊上限 20、區域上限 0 → 照樣清到 20")
check(remain("Base.H51c", 0, 0) == 25, "高容忍：兩項都 0 → 完全不清")
check(remain("Base.H51d", 0, 20, true) == 20, "高容忍：兩區塊各 13 件、只開區域上限 20 → 合計清到 20")
check(remain("Base.H51e", 20, 0, true) == 26, "高容忍：兩區塊各 13 件、只開區塊上限 20 → 都沒超過，不清")
sv.HighToleranceMaxPerType, sv.HighToleranceMaxPerTypeArea = saved[1], saved[2]

-- 各語言「兩倍」的寫法；行為由情境三十二、四十的 emergency 斷言釘住
local TWICE = { CH = "2 倍", CN = "2 倍", JP = "2倍", KO = "2배", EN = "twice", DE = "Doppelten", FR = "double", PL = "dwukrotno",
    RU = "вдвое", TR = "iki kat", ES = "doble", AR = "doble", ES_CL = "doble", ES_MX = "doble", PTBR = "dobro", PT = "dobro" }
-- 各語言的「管理員」與「地上」
local NOBODY = { CH = { "管理員", "地上" }, CN = { "管理员", "地上" }, JP = { "管理者", "地面" }, KO = { "관리자", "바닥" },
    EN = { "admins", "ground" }, DE = { "Admins", "Boden" }, FR = { "admins", "sol" }, PL = { "admini", "ziemi" },
    RU = { "администраторы", "на земле" }, TR = { "yöneticiler", "yerdeki" }, ES = { "administradores", "suelo" },
    PTBR = { "admins", "chão" } }
NOBODY.AR, NOBODY.ES_CL, NOBODY.ES_MX, NOBODY.PT = NOBODY.ES, NOBODY.ES, NOBODY.ES, NOBODY.PTBR
for lang, twice in pairs(TWICE) do
    local fh = assert(io.open(MEDIA .. "/shared/Translate/" .. lang .. "/Sandbox.json", "rb"))
    local json = fh:read("*a")
    fh:close()
    local function text(key) return json:match('"Sandbox_MinidoracatCleanerFor42_' .. key .. '": "(.-)",?\r?\n') or "" end
    local missing = {}
    for _, key in ipairs({ "MaxAnimalsPerGroup", "MaxZoneAnimalsPerGroup" }) do
        if not text(key .. "_tooltip"):find(twice, 1, true) then missing[#missing + 1] = key .. " 沒寫超過 2 倍的例外" end
    end
    for _, pair in ipairs({
        { "HighToleranceMaxPerType", "HighToleranceMaxPerTypeArea" },
        { "HighToleranceMaxPerType", "TouchTraceEnabled" }, -- 沒有標記就算高容忍，只在記錄開啟時成立
        { "HighToleranceList", "TouchTraceEnabled" },
        { "TouchTraceEnabled", "HighToleranceList" }, -- 關閉記錄後，沒列進清單的原生物與舊物改用一般上限
        { "MaxGlobalAnimalsPerGroup", "AnimalGlobalLimitOverrides" },
        { "MaxZoneAnimalsPerGroup", "AnimalZoneLimitOverrides" },
        { "MaxRanchBreedingPerGroup", "RanchBreedingOverrides" },
    }) do
        local title = text(pair[2])
        if title == "" or not text(pair[1] .. "_tooltip"):find(title, 1, true) then
            missing[#missing + 1] = pair[1] .. " 沒提到「" .. title .. "」"
        end
    end
    -- 手動刪除關掉後，管理員與地上的物品也一樣不能刪（Commands.lua、ContextMenu.lua 不分身分與位置）
    for _, word in ipairs(NOBODY[lang]) do
        if not text("AllowManualDelete_tooltip"):find(word, 1, true) then
            missing[#missing + 1] = "AllowManualDelete 沒寫「" .. word .. "」"
        end
    end
    -- 通知會截字（舊版框架只有一行）：超出多少要排在欄位名稱前面，才一定看得到
    local ig = assert(io.open(MEDIA .. "/shared/Translate/" .. lang .. "/IG_UI.json", "rb"))
    local tooLong = ig:read("*a"):match('"IGUI_MinidoracatCleaner_TextTooLong": "(.-)",?\r?\n') or ""
    ig:close()
    if tooLong:match("%%(%d)") ~= "4" or not tooLong:find("%1", 1, true) then
        missing[#missing + 1] = "清單過長的提示沒把超出量放在最前面"
    end
    check(#missing == 0, lang .. "：說明寫出全部例外" .. (#missing > 0 and "——" .. table.concat(missing, "；") or ""))
end
end)()

print()
print("情境五十二：多人從背包／箱子／車廂丟到地上也記丟棄者（卡 #579）")
;(function()
local C = MinidoracatCleaner
local sv = SandboxVars.MinidoracatCleanerFor42
local saved = { cell = getCell, vehicle = getVehicleById, online = getPlayerByOnlineID, inst = instanceof,
    dirty = C.markDirty, cleanup = sv.ItemCleanupEnabled, trace = sv.TouchTraceEnabled, roster = onlineRoster,
    safe = safehouseAllows, client = isClient, send = sendClientCommand, debug = sv.DebugMenuEnabled }
sv.ItemCleanupEnabled = false
nowMs = nowMs + 1000000

-- Java 清單越界會丟例外；這裡直接炸，偽造的索引沒先驗範圍就會轉紅
local floorWalks, edgeWalks = 0, 0
local function strict(items, counted)
    return {
        size = function() return #items end,
        get = function(_, i)
            assert(type(i) == "number" and i >= 0 and i < #items, "Java 清單越界：" .. tostring(i))
            if counted then floorWalks = floorWalks + 1 end
            return items[i + 1]
        end,
    }
end
local squares = {}
local function square(x, y, z)
    local key = x .. "," .. y .. "," .. (z or 0)
    if not squares[key] then
        local sq = { objs = {}, bodies = {}, floor = {}, blocked = false }
        function sq:getX() return x end
        function sq:getY() return y end
        function sq:getZ() return z or 0 end
        function sq:getObjects() return strict(self.objs) end
        function sq:getStaticMovingObjects() return strict(self.bodies) end
        function sq:getWorldObjects() return strict(self.floor, true) end
        -- 找門窗要翻自己、對面，斜向再加夾在中間的兩格（IsoGridSquare.java:3528-3535、:3577-3589），成本記在 edgeWalks
        local function walkEdges(other)
            for _, ex in ipairs({ x, other:getX() }) do
                for _, ey in ipairs({ y, other:getY() }) do
                    local at = squares[ex .. "," .. ey .. "," .. (z or 0)]
                    if at then edgeWalks = edgeWalks + #at.objs end
                end
            end
        end
        function sq:isBlockedTo(other) walkEdges(other); return self.blocked end
        -- 有方向性：從站的那格問走不走得到目標格（IsoGridSquare.java:920-946）
        function sq:canReachTo(other)
            if self == other then return true end
            walkEdges(other)
            return other.unreachable ~= true
        end
        function sq:getVehicleContainer() return self.vehicle end
        squares[key] = sq
    end
    return squares[key]
end
getCell = function()
    return { getGridSquare = function(_, x, y, z) return squares[x .. "," .. y .. "," .. z] end,
        getAnimals = function() return nil end, getChunkForGridSquare = function() return nil end }
end
instanceof = function(obj, class) return type(obj) == "table" and obj.class == class end
-- 引擎的 getObjectIndex／getWorldObjectIndex 是 indexOf，從頭翻那一格的清單，也算成本
local function indexIn(list, obj)
    for i, o in ipairs(list) do
        floorWalks = floorWalks + 1
        if o == obj then return i - 1 end
    end
    return -1
end

local function box()
    local c = { items = {} }
    function c:getItems() return strict(self.items) end
    function c:getItemWithID(id)
        for _, it in ipairs(self.items) do if it.id == id then return it end end
    end
    function c:getItemWithIDRecursiv() error("遞迴找袋子沒有總件數上限（ItemContainer.java:3141）") end
    function c:isRemoveItemAllowed() return not self.running end
    function c:getContainingItem() return self.bag end
    function c:getParent() return self.parent end
    function c:getVehiclePart() return self.part end
    function c:getType() return self.kind or "crate" end
    function c:getOutermostContainer()
        local top = self
        while top.bag and top.bag.container do top = top.bag.container end
        return top
    end
    function c:getCharacter() return self:getOutermostContainer().owner end
    function c:put(it)
        if it.container then it.container:take(it) end
        self.items[#self.items + 1] = it
        it.container = self
        return it
    end
    function c:take(it)
        for i, o in ipairs(self.items) do if o == it then table.remove(self.items, i) break end end
        it.container = nil
    end
    return c
end
local nextThing = 520000
local function thing(dropper)
    nextThing = nextThing + 1
    local it = { id = nextThing, md = {} }
    if dropper then it.md.MIC42_d = dropper end
    function it:getID() return self.id end
    function it:getFullType() return "Base.Probe52" end
    function it:hasModData() return next(self.md) ~= nil end
    function it:getModData() return self.md end
    function it:getWorldItem() return self.world end
    function it:getContainer() return self.container end
    return it
end
local function bagItem()
    local it = thing()
    it.class, it.inside = "InventoryContainer", box()
    it.inside.bag = it
    function it:getInventory() return self.inside end
    return it
end
-- 引擎的純 Java 落地：同一個實例離開容器、變成那一格的世界物件，沒有任何 Lua 事件
local lastSpot = 0
local function land(it, sq, spot)
    if it.container then it.container:take(it) end
    local wo = { class = "IsoWorldInventoryObject" }
    function wo:getItem() return it end
    function wo:getSquare() return sq end
    function wo:getWorldObjectIndex() return indexIn(sq.floor, wo) end
    function wo:getObjectIndex() return indexIn(sq.objs, wo) end
    function wo:getStaticMovingObjectIndex() return -1 end
    -- 每丟一次落點都不同（IsoWorldInventoryObject.java:82-90）；測試要模擬兩端同一次落地時指定 spot
    lastSpot = lastSpot + 1
    wo.spot = spot or lastSpot
    function wo:getOffX() return self.spot / 1000 end
    function wo:getOffY() return self.spot / 7000 end
    sq.floor[#sq.floor + 1], sq.objs[#sq.objs + 1] = wo, wo
    it.world = wo
    return wo
end
-- 停著、沒人坐駕駛座的車；欄位改掉就變成開動、滑行或已移除
local function vehicle52(parts)
    local car = { speed = 0 }
    function car:getId() return 7 end
    function car:getPartByIndex(i) return { getItemContainer = function() return parts[i] end } end
    function car:canAccessContainer(i, p)
        assert(type(i) == "number", "canAccessContainer 的第一個參數是部件編號（BaseVehicle.java:8427）")
        return not self.shut and parts[i] ~= nil and not p:isDead()
    end
    function car:getVehicleTowedBy() return self.tow end
    function car:getDriver() return self.driver end
    function car:getCurrentSpeedKmHour() return self.speed end
    function car:isRemovedFromWorld() return self.removed == true end
    return car
end
local function furniture(sq, class)
    local o = { class = class or "IsoObject", boxes = {}, sq = sq }
    function o:getObjectIndex() return indexIn(sq.objs, o) end
    function o:getStaticMovingObjectIndex() return indexIn(sq.bodies, o) end
    function o:getSquare() return sq end
    function o:getContainerCount() return #self.boxes end
    function o:getContainerByIndex(i) return self.boxes[i + 1] end
    function o:getContainerIndex(c) return indexIn(self.boxes, c) end
    function o:getContainer() return self.boxes[1] end
    function o:isLockedToCharacter() return self.locked == true end
    function o:addBox() local c = box(); c.parent = o; self.boxes[#self.boxes + 1] = c; return c end
    return o
end
local function person(name, id, x, y)
    local p = { name = name, id = id, x = x, y = y, z = 0, inv = box() }
    p.inv.owner = p
    square(x, y)
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:getUsername() return self.name end
    function p:getOnlineID() return self.id end
    function p:getCurrentSquare() return square(self.x, self.y, self.z) end
    function p:getInventory() return self.inv end
    function p:isDead() return self.dead == true end
    function p:getVehicle() return self.riding end
    return p
end
local ann, bob
local online = {}
getPlayerByOnlineID = function(id) return online[id] end
local vehicles = {}
getVehicleById = function(id) return vehicles[id] end
local dirtied = {}
C.markDirty = function(sq) dirtied[#dirtied + 1] = sq end
local function reset()
    squares, dirtied, floorWalks = {}, {}, 0
    ann, bob = person("ann", 1, 10, 10), person("bob", 2, 14, 10)
    online = { [1] = ann, [2] = bob }
    onlineRoster = { ann, bob }
    safehouseAllows = true
    sv.TouchTraceEnabled = true
    nowMs = nowMs + 60000
end
local seqs = 0
local function command(p, name, args)
    for _, fn in ipairs(clientCommandHandlers) do fn("MinidoracatCleaner", name, p, args) end
end
-- 送一批登記；回傳這批的序號
local function intent(p, src, items, over)
    seqs = seqs + 1
    local ids = {}
    for i, it in ipairs(items) do ids[i] = it.id end
    local args = { seq = seqs, ids = ids, src = src, x = p.x, y = p.y }
    for k, v in pairs(over or {}) do args[k] = v end
    nowMs = nowMs + 200
    command(p, "dropIntent", args)
    return args.seq
end
local function by(it) return C.readDrop(it) end
-- 家具：放在 (11,10)，玩家 ann 在 (10,10)
local function crate(x, y, z)
    local sq = square(x or 11, y or 10, z)
    local o = furniture(sq)
    sq.objs[#sq.objs + 1] = o
    local c = o:addBox()
    return c, { x = sq:getX(), y = sq:getY(), o = o:getObjectIndex(), i = 0 }, o
end

-- ① 六種來源：登記 → 落地 → 下一個 tick 蓋丟棄者與操作者
do
    local function case(label, src, desc, more)
        local it = src:put(thing(more and more.old))
        intent(ann, desc, { it })
        runTicks(1)
        check(by(it) == (more and more.old), label .. "：還沒落地不蓋章")
        land(it, square(10, 10))
        local base = #sentCommands
        runTicks(1)
        local name, at = C.readTouch(it)
        check(by(it) == "ann" and name == "ann" and at == STAMP_HOUR, label .. "：落地後記下丟棄者與操作者（實際 "
            .. tostring(by(it)) .. " / " .. tostring(name) .. "）")
        check(dirtied[#dirtied] == square(10, 10), label .. "：落地那一格排進複查")
        local acks = {}
        for i = base + 1, #sentCommands do
            if sentCommands[i].command == "dropAck" then acks[#acks + 1] = sentCommands[i] end
        end
        local a = acks[1] and acks[1].args
        check(#acks == 2 and a.x == 10 and a.y == 10 and a.z == 0 and a.ids[1] == it.id and a.name == "ann"
            and a.at == STAMP_HOUR and #a.spots == #a.ids and a.spots[1] == C.landingSpot(it.world),
            label .. "：兩位玩家都收到補章通知（格子、物品、落點、名字、時間）")
    end
    reset()
    local pack = ann.inv:put(bagItem())
    case("身上背包", pack.inside, { bag = pack.id })
    case("別人的舊丟棄紀錄", pack.inside, { bag = pack.id }, { old = "carol" })
    local c, d, o = crate()
    case("箱子", c, d)
    case("箱子的第二個容器", o:addBox(), { x = 11, y = 10, o = d.o, i = 1 })
    local body = furniture(square(10, 11), "IsoDeadBody")
    square(10, 11).bodies[1] = body
    case("屍體", body:addBox(), { x = 10, y = 11, c = 0 })
    local ground = bagItem()
    land(thing(), square(9, 10))
    land(ground, square(9, 10))
    case("地上的袋子", ground.inside, { x = 9, y = 10, w = 1, g = ground.id })
    case("地上的袋子（兩端清單順序不同）", ground.inside, { x = 9, y = 10, w = 0, g = ground.id })
    case("地上的袋子（位置超出範圍）", ground.inside, { x = 9, y = 10, w = 99, g = ground.id })
    case("地上的袋子（位置是負數）", ground.inside, { x = 9, y = 10, w = -9, g = ground.id })
    local trunk = box()
    local car = vehicle52({ [2] = trunk })
    vehicles[7] = car
    square(11, 11).vehicle = car
    case("車廂", trunk, { v = 7, p = 2 })
    local sack = trunk:put(bagItem())
    case("車廂裡的袋子", sack.inside, { v = 7, p = 2, bag = sack.id })

    -- 箱子裡的袋子原版開不了：客戶端不會送，伺服器也不能收（運轉中的洗衣機擋不到袋子裡的東西）
    local boxed = c:put(bagItem())
    local kept = boxed.inside:put(thing())
    intent(ann, { x = 11, y = 10, o = d.o, i = 0, bag = boxed.id }, { kept })
    land(kept, square(10, 10))
    runTicks(1)
    check(by(kept) == nil, "箱子裡的袋子：伺服器也不登記")
    local pouch = ground.inside:put(bagItem())
    kept = pouch.inside:put(thing())
    intent(ann, { x = 9, y = 10, w = 1, g = ground.id, bag = pouch.id }, { kept })
    land(kept, square(10, 10))
    runTicks(1)
    check(by(kept) == nil, "地上袋子裡的小袋子：伺服器也不登記")

    -- 車廂的反面：門關著、不在身邊、部件編號亂填、沒有容器的部件
    local it = trunk:put(thing())
    local function refused(label, src, over, p)
        intent(p or ann, src, { it }, over)
        land(it, square(10, 10))
        runTicks(1)
        check(by(it) == nil, label .. "：不登記")
        it.world = nil
        trunk:put(it)
    end
    car.shut = true
    refused("車門關著", { v = 7, p = 2 })
    car.shut = nil
    refused("部件編號超出範圍", { v = 7, p = 99 })
    refused("沒有容器的部件", { v = 7, p = 1 })
    refused("沒有這台車", { v = 8, p = 2 })
    square(11, 11).blocked = true
    refused("車在牆後", { v = 7, p = 2 })
    square(11, 11).blocked = false
    square(11, 11).unreachable = true
    refused("車在走不到的那一格", { v = 7, p = 2 })
    square(11, 11).unreachable = nil
    square(11, 11).vehicle, square(13, 13).vehicle = nil, car
    refused("車不在身邊", { v = 7, p = 2 })
end

-- ② 不該登記的：每一條都配同一個箱子的正常登記，證明是那道檢查擋下來的
do
    local function pair(label, setup, over, where)
        for _, bad in ipairs({ false, true }) do
            reset()
            local c, d, o = crate()
            local items = { c:put(thing()) }
            local extra
            if bad then
                extra = setup(c, d, o, items)
                if where then square(where[1], where[2], where[3]) end
            end
            intent(ann, extra or d, items, bad and over or nil)
            local sq = bad and where and square(where[1], where[2], where[3]) or square(10, 10)
            for _, it in ipairs(items) do if not it.world then land(it, sq) end end
            runTicks(1)
            local stamped = 0
            for _, it in ipairs(items) do if by(it) then stamped = stamped + 1 end end
            if bad then check(stamped == 0, label .. "：不記") else
                if stamped ~= 1 then check(false, label .. "：對照組要記得到") end
            end
        end
    end
    pair("原本就在地上的東西", function(_, _, _, items) land(items[1], square(10, 10)) end)
    pair("混一件地上的東西進來", function(_, _, _, items) items[2] = thing(); land(items[2], square(10, 10)) end)
    pair("混一件不在箱子裡的", function(_, _, _, items) items[2] = thing() end)
    pair("同一件報兩次", function(_, _, _, items) items[2] = items[1] end)
    pair("一批超過 20 件", function(c, _, _, items) for i = 2, 21 do items[i] = c:put(thing()) end end)
    pair("箱子在兩格外", function(c, d, _, items) local far, fd = crate(12, 10); far:put(items[1]); return fd end)
    pair("箱子在樓上", function(c, d, _, items) local up, ud = crate(11, 10, 1); up:put(items[1]); return ud end)
    pair("別人的安全屋", function() safehouseAllows = false end)
    pair("箱子在牆後", function() square(11, 10).blocked = true end)
    pair("箱子在樓梯口走不到的那一邊", function() square(11, 10).unreachable = true end)
    pair("運轉中的洗衣機", function(c) c.running = true end)
    pair("序號是無限大", function() end, { seq = math.huge })
    pair("上鎖的箱子", function(_, _, o) o.class, o.locked = "IsoThumpable", true end)
    pair("物件編號超出範圍", function(_, d) return { x = 11, y = 10, o = 9, i = 0 } end)
    pair("物件編號不是整數", function(_, d) return { x = 11, y = 10, o = 0 / 0, i = 0 } end)
    pair("容器編號超出範圍", function() return { x = 11, y = 10, o = 0, i = 5 } end)
    pair("屍體編號超出範圍", function() return { x = 11, y = 10, c = 0 } end)
    pair("沒說是哪種來源", function() return { x = 11, y = 10 } end)
    pair("來源不是表", function() return "crate" end)
    pair("坐在車上", function() ann.riding = {} end)
    pair("已經死亡", function() ann.dead = true end)
    pair("宣稱丟在兩格外", function() end, { x = 12 }, { 12, 10 })
    pair("落在樓上", function() end, nil, { 10, 10, 1 })
    pair("物件編號是負數", function() return { x = 11, y = 10, o = -1, i = 0 } end)
    pair("序號不是正常數字", function() end, { seq = 0 / 0 })
    pair("沒有序號", function() end, { seq = "x" })
    pair("關閉記錄", function() sv.TouchTraceEnabled = false end)

    reset()
    local it = ann.inv:put(thing())
    intent(ann, {}, { it })
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == nil, "主背包頂層不收：那條路由原本的交易事件記")
    reset()
    local pouch = ann.inv:put(bagItem()).inside:put(bagItem())
    it = pouch.inside:put(thing())
    intent(ann, { bag = pouch.id }, { it })
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == nil, "背包裡的小包：原版開不了，不往裡面找")
    reset()
    local theirs = bob.inv:put(bagItem())
    it = theirs.inside:put(thing())
    intent(ann, { bag = theirs.id }, { it })
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == nil, "別人身上的背包：不登記")
    command(ann, "dropIntent", nil)
    command(ann, "dropIntent", { seq = seqs + 1000 })
    command(ann, "dropCancel", nil)
    runTicks(1)
    check(true, "空的或缺欄位的請求不出錯")
end

-- ③ 登記之後情況變了：不蓋
do
    local function changed(label, change, sq, old)
        reset()
        local c, d, o = crate()
        local it = c:put(thing(old))
        local seq = intent(ann, d, { it })
        runTicks(1)
        local where = change(it, c, o, seq) or sq or square(10, 10)
        if not it.world then land(it, where) end
        runTicks(1)
        check(by(it) == old, label .. "：不蓋、原本的紀錄不動")
    end
    changed("取消拖曳", function(_, _, _, seq) command(ann, "dropCancel", { seq = seq }) end)
    changed("取消拖曳（有別人的舊紀錄）", function(_, _, _, seq) command(ann, "dropCancel", { seq = seq }) end, nil, "carol")
    changed("超過 20 秒才落地", function() nowMs = nowMs + 20000 end)
    changed("登記的人死了", function() ann.dead = true end)
    changed("登記的人離線", function() online[1] = nil end)
    changed("重連成同一個編號", function() online[1] = person("ann", 1, 10, 10) end)
    changed("途中關閉記錄", function() sv.TouchTraceEnabled = false end)
    changed("箱子被拆、東西倒出來", function(it, _, o) land(it, square(10, 10)); table.remove(square(11, 10).objs, 1) end)
    changed("別人先拿走再丟", function(it) bob.inv:put(it); runTicks(1) end)
    changed("落在別格（別人站的地方）", function() return square(11, 11) end)
    changed("登記的人已經走遠", function() ann.x = 13 end)
    changed("別人也站在那一格", function() bob.x = 10 end)
    changed("別人踩過那一格又走開", function() bob.x = 10; runTicks(1); bob.x = 14 end)
    changed("別人也站在那一格（名單排在前面）", function() bob.x = 10; onlineRoster = { bob, ann } end)

    -- 撿起來的東西還掛著舊的地上物件：沒真的再落地就不能算
    reset()
    local c, d = crate()
    local used = thing()
    land(used, square(10, 10))
    c:put(used)
    intent(ann, d, { used })
    runTicks(1)
    check(by(used) == nil, "箱子裡的東西還掛著舊的地上物件：還沒落地，不蓋")
    land(used, square(10, 10))
    runTicks(1)
    check(by(used) == "ann", "真的再落地才蓋")

    reset()
    c, d = crate()
    bob.x = 10
    local it = c:put(thing("carol"))
    intent(ann, d, { it })
    bob.x = 14
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == "carol", "登記當下別人就站在同一格：不蓋")

    -- 開動的車會自己震落東西（Vehicles.lua:784-812、BaseVehicle.java:3302）
    reset()
    local trunk = box()
    local car = vehicle52({ [0] = trunk })
    vehicles[7] = car
    square(11, 11).vehicle = car
    local function shed(label, key, bad, idle)
        for _, step in ipairs({ { idle, idle, "ann", "照記" }, { bad, idle, nil, "不登記" }, { idle, bad, nil, "登記後才發生，不蓋" } }) do
            nowMs = nowMs + 1000
            car[key] = step[1]
            local cargo = trunk:put(thing())
            intent(ann, { v = 7, p = 0 }, { cargo })
            car[key] = step[2]
            land(cargo, square(10, 10))
            runTicks(1)
            check(by(cargo) == step[3], label .. "：" .. step[4])
            car[key] = idle
        end
    end
    shed("拖車（前面的車有人開）", "tow", { getDriver = function() return bob end }, { getDriver = function() return nil end })
    shed("車（有人坐在駕駛座）", "driver", bob, nil)
    shed("車（沒人開但還在滑行）", "speed", -21, 0.4)
    shed("車（已經從世界移除）", "removed", true, false)

    reset()
    local pack = ann.inv:put(bagItem())
    it = pack.inside:put(thing())
    intent(ann, { bag = pack.id }, { it })
    bob.x = 10
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == "ann", "自己背包的東西：別人站同一格也分得清，照記")
    reset()
    pack = ann.inv:put(bagItem())
    it = pack.inside:put(thing())
    intent(ann, { bag = pack.id }, { it })
    bob.inv:put(pack)
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == nil, "背包換人拿：不蓋")
    reset()
    local ground = bagItem()
    land(ground, square(9, 10))
    it = ground.inside:put(thing())
    intent(ann, { x = 9, y = 10, w = 0, g = ground.id }, { it })
    bob.inv:put(ground)
    land(it, square(10, 10))
    runTicks(1)
    check(by(it) == nil, "地上的袋子被別人撿走：不蓋")
end

-- ④ 兩人登記同一件：都不蓋、留舊紀錄；一人取消也不補認。同批其他件照記
do
    reset()
    bob.x = 11
    local c, d = crate()
    local both, mine = c:put(thing("carol")), c:put(thing())
    intent(ann, d, { both, mine })
    local seq = intent(bob, d, { both })
    command(bob, "dropCancel", { seq = seq })
    land(both, square(10, 10))
    land(mine, square(10, 10))
    runTicks(1)
    check(by(both) == "carol", "兩人搶同一件：分不清，留舊紀錄")
    check(by(mine) == "ann", "同一批沒人搶的那件照記")
end

-- ⑤ 封包順序：指令不保證依序到（ClientCommand 是不排序的可靠封包）
do
    reset()
    local c, d = crate()
    local a, b = c:put(thing()), c:put(thing())
    seqs = seqs + 1
    command(ann, "dropCancel", { seq = seqs + 1 })
    intent(ann, d, { a })
    land(a, square(10, 10))
    runTicks(1)
    check(by(a) == nil, "取消比登記先到：那一批不復活")
    local seq = intent(ann, d, { b })
    command(ann, "dropCancel", { seq = seq - 1 })
    land(b, square(10, 10))
    runTicks(1)
    check(by(b) == "ann", "上一批的取消晚到：不影響這一批")

    -- 上一批落地、下一批的登記比 tick 先到
    reset()
    c, d = crate()
    a, b = c:put(thing()), c:put(thing())
    intent(ann, d, { a })
    land(a, square(10, 10))
    intent(ann, d, { b })
    check(by(a) == "ann", "下一批先到：先把上一批記完再換")
    land(b, square(10, 10))
    runTicks(1)
    check(by(b) == "ann", "接著的那一批照記")
    seqs = seqs - 5
    local late = c:put(thing())
    intent(ann, d, { late })
    seqs = seqs + 5
    land(late, square(10, 10))
    runTicks(1)
    check(by(late) == nil, "舊序號的登記：不收")

    -- 換了一批（就算新的那批沒登記成功），舊的那批就不算數了
    reset()
    c, d = crate()
    a, b = c:put(thing()), thing()
    intent(ann, d, { a })
    intent(ann, d, { b })
    land(a, square(10, 10))
    runTicks(1)
    check(by(a) == nil, "換批之後舊的那批不再認")

    -- 一批裡只有一部分先落地
    reset()
    c, d = crate()
    a, b = c:put(thing()), c:put(thing())
    seq = intent(ann, d, { a, b })
    land(a, square(10, 10))
    runTicks(1)
    check(by(a) == "ann" and by(b) == nil, "一批只落地一件：只記那一件")
    command(ann, "dropCancel", { seq = seq })
    land(b, square(10, 10))
    runTicks(1)
    check(by(b) == nil, "剩下的取消後不記")
    a = c:put(thing())
    seq = intent(ann, d, { a })
    land(a, square(10, 10))
    command(ann, "dropCancel", { seq = seq })
    check(by(a) == "ann", "已經落地才收到取消：照記")

    -- 對帳出錯也要記住取消的序號，晚到的登記才不會復活
    reset()
    c, d = crate()
    a, b = c:put(thing()), c:put(thing())
    seq = intent(ann, d, { a })
    a.getWorldItem = function() error("壞掉的物品") end
    pcall(command, ann, "dropCancel", { seq = seq + 1 })
    intent(ann, d, { b })
    land(b, square(10, 10))
    runTicks(1)
    check(by(b) == nil, "取消時對帳出錯：序號照樣往前，那一批不復活")
end

-- ⑥ 頻率與成本
do
    reset()
    local c, d = crate()
    local got = 0
    for i = 1, 14 do
        local it = c:put(thing())
        seqs = seqs + 1
        command(ann, "dropIntent", { seq = seqs, ids = { it.id }, src = d, x = 10, y = 10 })
        land(it, square(10, 10))
        runTicks(1)
        if by(it) then got = got + 1 end
    end
    check(got == 10, "同一瞬間連送 14 批：收 10 批（實際 " .. got .. "）")
    nowMs = nowMs + 300
    got = 0
    for i = 1, 5 do
        local it = c:put(thing())
        seqs = seqs + 1
        command(ann, "dropIntent", { seq = seqs, ids = { it.id }, src = d, x = 10, y = 10 })
        land(it, square(10, 10))
        runTicks(1)
        if by(it) then got = got + 1 end
    end
    check(got == 3, "過 0.3 秒補回 3 批（實際 " .. got .. "）")
    nowMs = nowMs + 600000
    got = 0
    for i = 1, 14 do
        local it = c:put(thing())
        seqs = seqs + 1
        command(ann, "dropIntent", { seq = seqs, ids = { it.id }, src = d, x = 10, y = 10 })
        land(it, square(10, 10))
        runTicks(1)
        if by(it) then got = got + 1 end
    end
    check(got == 10, "閒置 10 分鐘也只存 10 批（實際 " .. got .. "）")

    -- 離線的玩家不留在記憶體裡
    reset()
    c, d = crate()
    intent(ann, d, { c:put(thing()) })
    local weak = setmetatable({ ann }, { __mode = "v" })
    ann, online, onlineRoster = nil, { [2] = bob }, { bob }
    runTicks(3)
    collectgarbage(); collectgarbage()
    check(weak[1] == nil, "離線後放掉那位玩家的登記")

    reset()
    c, d = crate()
    for _ = 1, 3000 do land(thing(), square(10, 10)) end
    local it = c:put(thing())
    intent(ann, d, { it })
    floorWalks = 0
    land(it, square(10, 10))
    runTicks(3)
    check(by(it) == "ann" and floorWalks <= 1, "腳邊 3000 件：只看登記的那件，不翻地板（實際翻 " .. floorWalks .. " 件）")
    local untouched = 0
    for _, wo in ipairs(square(10, 10).floor) do if by(wo:getItem()) then untouched = untouched + 1 end end
    check(untouched == 1, "腳邊原本的 3000 件沒有任何一件被標")
    local deep = bagItem()
    square(9, 10)
    land(deep, square(9, 10))
    for _ = 1, 3000 do land(thing(), square(9, 10)) end
    it = deep.inside:put(thing())
    floorWalks = 0
    intent(ann, { x = 9, y = 10, w = 3000, g = deep.id }, { it })
    check(floorWalks <= 500, "找地上的袋子有件數上限（實際翻 " .. floorWalks .. " 件）")
    c.getItems = function() return { size = function() return 200001 end } end
    c.getItemWithID = function() error("塞爆的箱子不該逐件找") end
    intent(ann, d, { it })
    local trunk = c
    vehicles[7] = vehicle52({ [0] = trunk })
    square(11, 11).vehicle = vehicles[7]
    intent(ann, { v = 7, p = 0, bag = deep.id }, { it })
    runTicks(1)
    check(true, "塞爆的箱子、塞爆的車廂裡的袋子：不找、不登記、不出錯")

    -- 問走不走得到會翻整格的物件：腳下、對面、斜向夾在中間的兩格，任一格堆到離譜就不問、不記
    for _, where in ipairs({ { 10, 10, "腳下" }, { 11, 11, "箱子那格" }, { 11, 10, "斜向中間的東格" }, { 10, 11, "斜向中間的南格" } }) do
        for _, count in ipairs({ 10000, 10001 }) do
            reset()
            c, d = crate(11, 11)
            it = c:put(thing())
            local objs = square(where[1], where[2]).objs
            for i = #objs + 1, count do objs[i] = objs[1] or c end
            edgeWalks = 0
            intent(ann, d, { it })
            local walked = edgeWalks
            land(it, square(10, 10))
            runTicks(1)
            if count > 10000 then
                check(by(it) == nil and walked == 0, where[3] .. "堆了 10001 件：不翻、不記（實際翻 " .. walked .. " 件）")
            else
                check(by(it) == "ann" and walked >= 10000, where[3] .. "堆了 10000 件：照記，翻得到那一格（實際翻 " .. walked .. " 件）")
            end
        end
    end

    -- 屍體不在一般物件清單裡，找它要先翻完整格：等待期間不能每個 tick 都翻
    reset()
    local here = square(10, 10)
    local body = furniture(here, "IsoDeadBody")
    here.bodies[1] = body
    local loot, batch = body:addBox(), {}
    for _ = 1, 3000 do land(thing(), here) end
    for i = 1, 20 do batch[i] = loot:put(thing()) end
    floorWalks = 0
    intent(ann, { x = 10, y = 10, c = 0 }, batch)
    runTicks(20)
    check(floorWalks == 0, "等落地的 20 個 tick：不翻腳邊的 3000 件（實際翻 " .. floorWalks .. " 件）")
    for _, one in ipairs(batch) do land(one, here) end
    runTicks(1)
    local done = 0
    for _, one in ipairs(batch) do if by(one) then done = done + 1 end end
    check(done == 20 and floorWalks <= 3021, "20 件一起落地：整批只確認一次屍體還在（實際翻 " .. floorWalks .. " 件）")

    -- 大家站在哪，每個 tick 只看一次
    reset()
    c, d = crate()
    bob.x = 11
    intent(ann, d, { c:put(thing()) })
    intent(bob, d, { c:put(thing()) })
    local realPlayers, looks = C.getActivePlayers, 0
    C.getActivePlayers = function() looks = looks + 1; return realPlayers() end
    runTicks(5)
    C.getActivePlayers = realPlayers
    -- 別的掃描可能剛好也看一次；兩筆登記各看各的會是 10 次以上
    check(looks >= 5 and looks <= 6, "兩人同時從箱子搬、5 個 tick：玩家名單每個 tick 看一次（實際 " .. looks .. "）")

    -- 關閉記錄：連來源都不找
    reset()
    c, d = crate()
    it = c:put(thing())
    sv.TouchTraceEnabled = false
    local searched = 0
    c.getItemWithID = function() searched = searched + 1; return it end
    intent(ann, d, { it })
    check(searched == 0, "關閉記錄：伺服器不翻容器")

    -- 一件出錯不會每個 tick 重來，也不影響別人那一批
    reset()
    c, d = crate()
    bob.x = 11
    local bad, good = c:put(thing()), c:put(thing())
    intent(ann, d, { bad })
    intent(bob, d, { good })
    local asked = 0
    bad.getWorldItem = function() asked = asked + 1; error("壞掉的物品") end
    land(good, square(11, 10))
    runTicks(3)
    check(asked == 1 and by(good) == "bob", "一件出錯：只試一次，別人的照記（實際試 " .. asked .. " 次）")
end

-- ⑦ 客戶端：先送登記再開始搬；取消與被拒送取消；帶對玩家
do
    reset()
    local log, reject = {}, false
    local txId = 0
    ISInventoryTransferAction = { perform = function() end }
    ISGrabItemAction = { perform = function() end }
    createItemTransaction = function(p, items, src, dest)
        log[#log + 1] = { what = "create", p = p }
        txId = txId + 1
        return reject and 0 or txId
    end
    removeItemTransaction = function(id, cancelled) log[#log + 1] = { what = "remove", id = id, cancelled = cancelled } end
    isClient = function() return true end
    sendClientCommand = function(p, _, name, args) log[#log + 1] = { what = name, p = p, args = args } end
    C._touchReportersInstalled = nil
    -- 進遊戲時記錄是關的，之後才打開
    sv.TouchTraceEnabled = false
    for _, fn in ipairs(CREATE_PLAYER_HANDLERS) do fn() end
    ann.getPlayerNum = function() return 0 end
    local function moved()
        log = {}
        ISInventoryTransferAction.perform({ character = ann, queueList = { { items = { thing() } } } })
        nowMs = nowMs + 60000
        runTicks(1)
        return #log == 1 and log[1].what == "touch"
    end
    check(not moved(), "關閉記錄：搬動容器裡的東西不回報")
    sv.TouchTraceEnabled = true
    check(moved(), "服主在遊戲中打開：不用重進就回報")
    -- 排進待送之後才關：不送，重新打開也不補送。關著的時間比送出間隔短也一樣
    check(moved(), "前一批剛送出")
    for _, off in ipairs({ 60000, 500 }) do
        log = {}
        ISInventoryTransferAction.perform({ character = ann, queueList = { { items = { thing() } } } })
        sv.TouchTraceEnabled = false
        nowMs = nowMs + 100
        runTicks(1)
        nowMs = nowMs + off
        sv.TouchTraceEnabled = true
        nowMs = nowMs + 60000
        runTicks(1)
        check(#log == 0, "搬完還沒送出就關閉記錄 " .. off .. " 毫秒：不送，重新打開也不補送")
        check(moved(), "重新打開後的搬動照常回報")
    end
    log = {}
    sv.TouchTraceEnabled = false
    ISInventoryTransferAction.perform({ character = ann, queueList = { { items = { thing() } } } })
    sv.TouchTraceEnabled = true
    nowMs = nowMs + 60000
    runTicks(1)
    check(#log == 0, "關著的時候搬的：打開後也不補送")
    local floor = box(); floor.kind = "floor"
    local function drag(p, src, items, dest)
        log = {}
        return createItemTransaction(p, items, src, dest or floor)
    end
    local pack = ann.inv:put(bagItem())
    local c, d, o = crate()
    local second = o:addBox()
    local body = furniture(square(10, 11), "IsoDeadBody")
    square(10, 11).bodies[1] = body
    local corpse = body:addBox()
    local ground = bagItem()
    land(ground, square(9, 10))
    -- 戰利品視窗一開，地上的袋子就被放進假的 floor 容器（ISInventoryPage.lua:1691）
    floor:put(ground)
    local inner = ground.inside:put(bagItem())
    local car = { getId = function() return 7 end }
    local trunk = box()
    trunk.parent = car
    trunk.part = { getVehicle = function() return car end, getIndex = function() return 2 end }
    local sack = trunk:put(bagItem())
    local function sent(label, src, want)
        local it = thing()
        local id = drag(ann, src, { it })
        local a = log[1] and log[1].args
        local same = a ~= nil and log[1].what == "dropIntent"
        if same then
            for k, v in pairs(want) do same = same and a.src[k] == v end
            for k in pairs(a.src) do same = same and want[k] ~= nil end
        end
        check(same and log[2].what == "create" and #log == 2 and id == txId and a.ids[1] == it.id and #a.ids == 1
            and a.x == 10 and a.y == 10, label .. "：先送登記再開始搬，來源與腳下格子正確，編號原樣回傳")
        return a
    end
    local first = sent("身上背包", pack.inside, { bag = pack.id })
    local next52 = sent("箱子", c, { x = 11, y = 10, o = 0, i = 0 })
    check(first and next52 and next52.seq > first.seq, "序號一批比一批大")
    sent("箱子的第二個容器", second, { x = 11, y = 10, o = 0, i = 1 })
    sent("屍體", corpse, { x = 10, y = 11, c = 0 })
    sent("地上的袋子", ground.inside, { x = 9, y = 10, w = 0, g = ground.id })
    sent("車廂", trunk, { v = 7, p = 2 })
    sent("車廂裡的袋子", sack.inside, { v = 7, p = 2, bag = sack.id })
    -- pcall 接得住，但遊戲仍會把錯誤寫進 console：正常操作不該靠它
    local realPcall, broke = pcall, false
    pcall = function(...)
        local out = { realPcall(...) }
        if not out[1] then broke = true end
        return unpack and unpack(out) or table.unpack(out)
    end
    local function silent(label, p, src, items, dest, mayBreak)
        broke = false
        drag(p, src, items, dest)
        check(#log == 1 and log[1].what == "create" and (mayBreak or not broke), label .. "：不送登記")
    end
    silent("主背包", ann, ann.inv, { thing() })
    silent("地上袋子裡的小袋子", ann, inner.inside, { thing() })
    silent("箱子裡的袋子", ann, c:put(bagItem()).inside, { thing() })
    sv.TouchTraceEnabled = false
    silent("服主關閉記錄", ann, c, { thing() })
    sv.TouchTraceEnabled = true
    drag(ann, c, { thing() })
    check(log[1].what == "dropIntent", "服主在遊戲中重新打開：不用重進就照送")
    silent("從地上搬", ann, floor, { thing() })
    silent("放進別的容器", ann, c, { thing() }, trunk)
    silent("撿地上的東西（沒有清單）", ann, c, nil)
    c.getOutermostContainer = function() error("別的 MOD 的假容器") end
    silent("來源容器出錯", ann, c, { thing() }, nil, true)
    pcall = realPcall
    c.getOutermostContainer = nil
    c = crate(9, 9)

    -- 分割畫面：取消要用原本那位玩家送
    local idA = drag(ann, c, { thing() })
    local seqA = log[1].args.seq
    bob.x, bob.y = 10, 9
    local idB = drag(bob, c, { thing() })
    log = {}
    removeItemTransaction(idA, true)
    check(#log == 2 and log[1].what == "dropCancel" and log[1].p == ann and log[1].args.seq == seqA
        and log[2].what == "remove" and log[2].id == idA and log[2].cancelled == true, "取消拖曳：用原本那位玩家送取消，照樣取消交易")
    log = {}
    removeItemTransaction(idA, true)
    check(#log == 1, "同一筆不重複送取消")
    log = {}
    removeItemTransaction(idB, false)
    removeItemTransaction(idB, true)
    check(#log == 2 and log[1].what == "remove" and log[2].what == "remove", "搬完的不送取消")
    reject = true
    local id = drag(ann, c, { thing() })
    check(id == 0 and #log == 3 and log[3].what == "dropCancel" and log[3].args.seq == log[1].args.seq,
        "一開始就被拒：馬上送取消")
    reject = false
    local idC = drag(ann, c, { thing() })
    local realSend = sendClientCommand
    sendClientCommand = function(_, _, name) if name == "dropCancel" then error("別的 MOD 的包裝壞了") end end
    log = {}
    local survived = pcall(removeItemTransaction, idC, true)
    check(survived and #log == 1 and log[1].what == "remove" and log[1].id == idC and log[1].cancelled == true,
        "送取消出錯：原版的取消交易照樣執行")
    reject = true
    local fine, back = pcall(drag, ann, c, { thing() })
    check(fine and back == 0, "被拒時送取消出錯：編號照樣回傳")
    sendClientCommand = realSend

    -- 伺服器通知落地：在那一格從後面往前找，寫回丟棄者與操作者
    local here = square(10, 10)
    local old = land(thing("carol"), here):getItem()
    for _ = 1, 600 do land(thing(), here) end
    local mine = land(thing("carol"), here):getItem()
    local function ack(args)
        for _, fn in ipairs(SERVER_COMMAND_HANDLERS) do fn("MinidoracatCleaner", "dropAck", args) end
    end
    local function spots(...)
        local list = {}
        for i, it in ipairs({ ... }) do list[i] = C.landingSpot(it.world) end
        return list
    end
    floorWalks = 0
    ack({ ids = { mine.id }, spots = spots(mine), x = 10, y = 10, z = 0, name = "bob", at = STAMP_HOUR })
    local name, at = C.readTouch(mine)
    check(by(mine) == "bob" and name == "bob" and at == STAMP_HOUR and floorWalks == 1,
        "補章通知：剛落地的在最後面，翻 1 件就找到（實際 " .. floorWalks .. "）")
    floorWalks = 0
    ack({ ids = { old.id }, spots = spots(old), x = 10, y = 10, z = 0, name = "bob", at = STAMP_HOUR })
    check(floorWalks <= 500, "補章通知：找不到時最多翻 500 件（實際 " .. floorWalks .. "）")
    ack({ ids = { mine.id }, spots = spots(mine), x = 10, y = 10, z = 0, at = STAMP_HOUR })
    ack({ ids = { mine.id }, spots = spots(mine), x = 90, y = 90, z = 0, name = "x", at = STAMP_HOUR })
    ack({ ids = { mine.id }, x = 10, y = 10, z = 0, name = "x", at = STAMP_HOUR })
    ack({})
    check(by(mine) == "bob", "缺名字、缺落點、格子沒載入、空的通知：不改也不出錯")
    local function wait(ms) nowMs = nowMs + ms; runTicks(1) end
    wait(20000)

    -- 通知比落地封包先到（或那一格還沒載入）：之後每 0.5 秒再找。spot 是伺服器那次落地的落點
    here = square(30, 10)
    local function early(name, spot, x, ...)
        local ids, list = {}, {}
        for i, it in ipairs({ ... }) do
            ids[i], list[i] = it.id, C.landingSpot({ getOffX = function() return spot / 1000 end,
                getOffY = function() return spot / 7000 end })
        end
        ack({ ids = ids, spots = list, x = x or 30, y = 10, z = 0, name = name, at = STAMP_HOUR })
    end
    -- 東西離開地面：那一格的清單少一件
    local function lift(it)
        table.remove(it.world:getSquare().floor, indexIn(it.world:getSquare().floor, it.world) + 1)
        it.world = nil
    end
    local late, there = thing("carol"), thing("carol")
    land(there, here, 9001)
    early("ann", 9001, nil, late, there)
    check(by(late) == "carol" and by(there) == "ann", "通知先到：找得到的先寫")
    C.stampDrop(there, "dave")
    wait(500)
    land(late, here, 9001)
    wait(500)
    name, at = C.readTouch(late)
    check(by(late) == "ann" and name == "ann" and at == STAMP_HOUR and by(there) == "dave",
        "落地封包晚到：0.5 秒內補上，寫過的不再寫")
    floorWalks = 0
    wait(500)
    check(floorWalks == 0, "全部補完就不再翻地板（實際翻 " .. floorWalks .. " 件）")

    -- 同一件被別人撿走、在同一格再丟：不管舊通知幾時到，都不能把後來的人蓋回去
    late = thing("carol")
    early("ann", 9002, nil, late)
    C.stampDrop(late, "erin")
    land(late, here)
    wait(500)
    check(by(late) == "erin", "舊通知先到、只看到後一次落地：不蓋掉後來的人")
    early("ann", 9002, nil, late)
    check(by(late) == "erin", "後一次落地之後舊通知才到：不蓋掉後來的人")
    -- 反過來：看得到的是前一次落地，通知講的是後一次
    late = thing("carol")
    land(late, here)
    early("ann", 9003, nil, late)
    check(by(late) == "carol", "看到的是前一次落地：先不寫")
    lift(late)
    land(late, here, 9003)
    wait(500)
    check(by(late) == "ann", "等到對的那次落地才寫")

    late = thing()
    early("ann", 9004, 90, late)
    wait(3000)
    land(late, square(90, 10), 9004)
    wait(500)
    check(by(late) == "ann", "通知到的時候那一格還沒載入：3 秒後載入，不用等任何事件就補上")

    late = thing("carol")
    early("ann", 9005, nil, late)
    wait(10001)
    land(late, here, 9005)
    wait(500)
    check(by(late) == "carol", "超過 10 秒才看到：不補")
    late = thing("carol")
    early("ann", 9006, nil, late)
    nowMs = nowMs + 10001 -- 畫面卡住，過期後的第一個 tick 才看得到東西
    land(late, here, 9006)
    runTicks(1)
    check(by(late) == "carol", "卡住 10 秒才恢復：過期的不找也不補")

    -- 補完的不佔名額：一則還在等，中間 60 則一到就補完、60 則晚一點補完，等的那則仍要補到
    local first, second = thing(), nil
    early("ann", 9100, nil, first)
    for i = 1, 60 do
        late = thing()
        land(late, here, 9100 + i)
        early("ann", 9100 + i, nil, late)
        lift(late)
    end
    land(first, here, 9100)
    wait(500)
    check(by(first) == "ann", "一到就補完的不佔名額：還在等的那則補得到")
    for i = 1, 60 do
        late = thing()
        early("ann", 9200 + i, nil, late)
        land(late, here, 9200 + i)
        wait(500)
        lift(late)
    end
    first, second = thing(), thing()
    early("ann", 9271, nil, first)
    early("ann", 9272, nil, second)
    land(first, here, 9271)
    land(second, here, 9272)
    wait(500)
    check(by(first) == "ann" and by(second) == "ann", "晚點補完的不佔名額：很久以後同時等的兩則都補到")

    -- 一直等不到的有則數上限，滿了先丟最舊的
    first = thing("carol")
    early("ann", 9301, nil, first)
    second = thing("carol")
    early("ann", 9302, nil, second)
    for _ = 1, 49 do early("ann", 9303, nil, thing()) end
    land(first, here, 9301)
    land(second, here, 9302)
    wait(500)
    check(by(first) == "carol" and by(second) == "ann", "一直等不到的最多留 50 則，滿了先丟最舊的")
end

getCell, getVehicleById, getPlayerByOnlineID, instanceof = saved.cell, saved.vehicle, saved.online, saved.inst
C.markDirty, sv.ItemCleanupEnabled, sv.TouchTraceEnabled = saved.dirty, saved.cleanup, saved.trace
onlineRoster, safehouseAllows, isClient, sendClientCommand = saved.roster, saved.safe, saved.client, saved.send
end)()

print()
print("情境五十三：清理警告與完成通知的車輛零件帶車型（卡 #579）")
;(function()
local saved = { getItemName, getSoundManager, getText, ISChat, getScriptManager }
local shown = {}
ISChat = nil
getSoundManager = function() return { playUISound = function() end } end
getText = function(key, ...) return table.concat({ key, ... }, " ") end
getScriptManager = function() return { FindItem = function() return { getDisplayName = function() return "Gas Tank - Big" end } end } end
getItemName = function(fullType) return fullType == "Base.BigGasTank2" and "Gas Tank - Big (Heavy-Duty)" or fullType end
local player = { setHaloNote = function(_, text) shown[#shown + 1] = text end }
MinidoracatCleaner.showWarning(player, { kind = "items", detail = "Base.BigGasTank2", count = 120, limit = 100 })
MinidoracatCleaner.showCleaned(player, { kind = "items", detail = "Base.BigGasTank2", count = 20 })
MinidoracatCleaner.showCleaned(player, { kind = "items", detail = "Gone.Item", count = 20 })
check(#shown == 3 and shown[1]:find("(Heavy-Duty)", 1, true) and shown[1]:find("120", 1, true) ~= nil,
    "清理警告寫出車型與件數：" .. tostring(shown[1]))
check(shown[2]:find("(Heavy-Duty)", 1, true) ~= nil, "完成通知寫出車型：" .. tostring(shown[2]))
check(shown[3]:find("Gone.Item", 1, true) ~= nil, "本機沒有的物品退回物品 ID：" .. tostring(shown[3]))
getItemName, getSoundManager, getText, ISChat, getScriptManager = saved[1], saved[2], saved[3], saved[4], saved[5]
end)()

if failures > 0 then
    print(failures .. " 項失敗")
    os.exit(1)
end
print("全部通過")
