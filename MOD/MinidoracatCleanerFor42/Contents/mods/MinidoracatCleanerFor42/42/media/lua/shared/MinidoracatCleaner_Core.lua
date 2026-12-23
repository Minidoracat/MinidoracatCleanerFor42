MinidoracatCleaner = MinidoracatCleaner or {}

local Cleaner = MinidoracatCleaner

Cleaner.MOD_ID = "MinidoracatCleanerFor42"
Cleaner.COMMAND_MODULE = "MinidoracatCleaner"
-- 章的 key 與值格式（合併格式；由 0.3.0 的三 key 精簡而來）
--
-- 章搭 vanilla 物品同步便車傳出（InventoryItem.save 寫整個 modData，:1693-1697）。
-- 本 MOD 自己的 touch / touchAck 只帶 ID。正式服實測（2026-08-23，77 人）章佔
-- 對外上傳 13.1%，其中 86% 在容器路徑——容器走 CompressIdenticalItems
-- （ItemContainer.java:2421、AddInventoryItemToContainerPacket.java:58），
-- 同 fullType 相鄰且逐 byte 相同才壓成每件 4 bytes（CompressIdenticalItems.java:166-179）。
-- 真正成本是「阻止壓縮」，故兩個 mover key 合併、時間改小時取整。
--
-- 值格式：`<sanitizedName>,<epochHour>`。分隔符選 `,` 而不是別的可見字元，是因為它有**兩層**
-- 保證不會出現在名字裡：① PZ 引擎層就拒絕含 `,` 的 username（ServerWorldDatabase.java:769，
-- 禁用集 `; @ $ , \ / . ' ? "`）；② sanitizeName 本來就清 `,`。若改用 PZ 未禁的字元
-- （`|` 試過、`=`、空白同理），則 `a|b` 與 `a b` 兩個合法且不同的帳號會消毒成同一個章值，
-- 而 Commands 的覆蓋偵測正是比對這個值——碰撞時連 touch_overwrite 稽核都不會產生。
Cleaner.KEY_TOUCH = "MIC42_t"
-- 丟棄者單獨一個 key：同時是高容忍分桶依據（isHighTolerance），熱路徑只問「有沒有」。
-- 值只有名字、不帶時間（與 0.3.0 的 KEY_DROPPED 語意相同）。
Cleaner.KEY_DROP = "MIC42_d"

-- 0.3.0 及更早的 key。**只讀不寫**：任一次蓋章都會一次刪掉這三個並改寫成上面兩個新 key。
-- 沒再被碰過的舊物品仍讀得到章。0.1.3 的 MIC42_lastTouchedBy 依舊不讀。
Cleaner.LEGACY_DROPPED = "MIC42_lastDroppedBy"
-- 「最後操作者＋時間」：0.1.3 曾移除「最後接觸者」（當時假設接觸者≈丟棄者），玩家實證
-- 背包對背包轉移完全不落地、不觸發任何丟棄章——而 B42 的一般容器轉移在 server 端純 Java
-- 執行、無 Lua 事件也無 item log（Transaction.java:231-343 無 triggerEvent / LoggerManager），
-- 本 MOD 不記就無跡可循，故以獨立 key 重建。
Cleaner.LEGACY_MOVED = "MIC42_lastMovedBy"
Cleaner.LEGACY_MOVED_AT = "MIC42_lastMovedAt"

Cleaner.DEFAULTS = {
    AllowManualDelete = true,
    -- 兩個分類各自的總開關（預設開）。有了它們，要停用整套清理不必把上限一個個改成 0
    ItemCleanupEnabled = true,
    AnimalCleanupEnabled = true,
    MaxFloorItemsPerType = 100,
    MaxFloorItemsPerTypeArea = 400,
    HighToleranceMaxPerType = 300,
    HighToleranceMaxPerTypeArea = 2000,
    HighToleranceList = "",
    ScanRadius = 80,
    ScanIntervalSeconds = 60,
    ProtectList = "",
    TouchTraceEnabled = true,
    DebugMenuEnabled = false,
    MaxAnimalsPerGroup = 50,
    -- 圈養動物的**清除**門檻，以「每座農場」（一組相連的動物圈地）為計數單位。0＝不清除。
    -- 為什麼不是 per-player：農場是實體，一座可能橫跨兩位玩家的掃描半徑、也可能根本沒人
    -- 在附近；用玩家分桶去數農場，數出來的不是「這座農場有幾隻」。而 vanilla 的受孕本來
    -- 就以連通圈地為範圍（findFemaleToInseminate 走 getConnectedDZone()，AnimalData.java:1340），
    -- 所以「農場」也是引擎自己的單位。
    -- 註：在**圈地外**的雞舍裡的動物不屬於任何農場（IsoHutch 建立時查 getZoneF，沒圈地就
    -- 不歸任何圈地，IsoHutch.java:98-101），因此不受這個上限約束＝完整保護。它們本來也
    -- 不會繁殖（受孕要求公獸的 connectedDZone 非空，而 checkZone 對圈地外的動物會清空它，
    -- IsoAnimal.java:616-619）。
    MaxZoneAnimalsPerGroup = 0,
    -- 圈養動物的**繁殖**上限，同樣以每座農場計數。0＝不限制。
    -- 與上面的清除門檻是**兩個獨立行為**，刻意分開兩個數字：
    --   清除＝把多出來的動物移除（不可逆，等於沒收玩家資產）
    --   繁殖上限＝只取消還沒出生的（懷孕、受精蛋），一隻現有牲畜都不動
    --   （已進入老年的不佔繁殖名額，理由見 AnimalBreeding 的 suppressGroup）
    -- 分開之後「只抑制、完全不刪」才表達得出來（清除門檻留 0、只設繁殖上限），而那大概
    -- 是多數伺服器真正想要的配置。兩個都設時繁殖上限應該 ≤ 清除門檻，否則清除會先動手、
    -- 抑制永遠輪不到。
    -- 抑制擋不住「玩家離線很久回來時的一次性追趕」（AnimalManagerMain.java:103 的 hoursAway
    -- 無上限，整段在同一個 Java call stack 內完成，Lua 插不進去），那種爆量仍要靠清除
    -- 門檻事後收拾——這是兩者互補而非取代的理由。
    MaxRanchBreedingPerGroup = 0,
    -- 全服已載入散養總量上限（0＝停用）。與 MaxAnimalsPerGroup 是**兩個獨立維度**，不是
    -- 覆蓋關係：後者是 per-player（每位玩家 AnimalScanRadius 內的局部熱點），前者不分玩家、
    -- 不做半徑過濾。
    -- 為什麼需要它：per-player 分桶的動物必須先通過 nearestPlayer 過濾，離所有玩家超過
    -- AnimalScanRadius 的動物根本不進桶——但它們仍是已載入動物，每 tick 全量更新
    -- （server 端 MovingObjectUpdateScheduler 停用、IsoPlayer.getMinimumSimulationLevel
    -- 硬編碼 FULL 且 IsoAnimal 未覆寫，IsoPlayer.java:3946-3949），照樣吃主執行緒。
    -- 「已載入」就是這個上限的天然邊界，也是唯一有意義的邊界：未載入區的動物是
    -- VirtualAnimal（沒有 pregnant/fertilized 欄位，VirtualAnimal.java:16-46），既不繁殖
    -- 也不在 IsoCell.objectList 裡，Lua 看不到、也不需要看到。
    MaxGlobalAnimalsPerGroup = 0,
    AnimalGroupList = "",
    AnimalLimitOverrides = "",
    AnimalZoneLimitOverrides = "",
    -- 全域散養上限的逐群組覆寫（0＝該群組不受全域上限約束）
    AnimalGlobalLimitOverrides = "",
    -- 繁殖上限的逐群組覆寫（0＝該群組不做繁殖抑制）
    RanchBreedingOverrides = "",
    AnimalScanRadius = 64,
    AnimalScanIntervalSeconds = 10,
    -- 清理獎勵（server/MinidoracatCleaner_Rewards.lua）。每日上限 0＝不發；落地門檻 0＝不檢查
    RewardEnabled = false,
    RewardPerItem = 1,
    RewardDailyCap = 30,
    RewardFloorMinutes = 30,
}

Cleaner.CONSTANTS = {
    SQUARES_PER_TICK = 48,
    ITEMS_PER_TICK = 16,
    -- 週期掃描建立區塊清單時，每個 tick 建幾個。每位玩家 ScanRadius 80 就是 21×21＝441 個
    -- 區塊、站在 z≠0 時兩層共 882 個（半徑拉到最大 128 時是 2178 個），而每個區塊都要配一張
    -- table——Kahlua 的每張表都是獨立的 KahluaTableImpl／LinkedHashMap。分批建構把這筆固定
    -- 數量的配置攤到多個 tick，封頂的是「單一 tick 的配置速率」。
    -- **這是理論風險的封頂，不是實測到的熱點**：GameProfiler 只能量到整個 WorldScanner
    -- callback（Event.java:34,55 的 span 名稱只有 "Lua - OnTick"，不含檔名或函式），
    -- 無法隔離建構本身的耗時；改前後的對照也沒量到可證明的差異（尖峰成因至今未定位）。
    -- 留著它的理由是配置量由沙盒半徑與在線人數決定（#玩家 ×(2×ScanRadius/8+1)²×樓層數，
    -- 與地圖大小無關），而單一 tick 要配多少應該由我們決定、不是由設定值決定
    CHUNKS_PER_TICK = 128,
    -- area victim 刪除前重數「來源區塊」時的區塊額度，同時是**排入時**來源集的截斷長度。
    -- 每塊要走 64 格，取 32 即 2048 格/tick 的上限（掃描器本身是 SQUARES_PER_TICK＝48
    -- 格/tick，但 recount 是突發而非持續，正式服 10 天只觸發過 7 次 area 清理）。
    -- 需要上限的理由：同型物品每塊放 1 件、鋪滿 401 塊就超過 MaxFloorItemsPerTypeArea 預設
    -- 400，而每塊都遠低於區塊上限 ⇒ 不封頂的話這一批的第一個 victim 一個 tick 就要走
    -- 401×64≈25,664 格。
    -- 排入時就把來源集依計數降冪截到這個長度（見 WorldScanner.finishJob），所以單件走訪量
    -- 天生有界，recount 不必另設單件上限；截斷後的下界若證明不了超標就整批不排入，避免每輪
    -- 都排入註定被取消的 victim。同一 tick 內已數過的來源不計費（liveCache 命中），所以同一
    -- 個熱點的多個 victim 能在一個 tick 內處理完。這是校準旋鈕
    AREA_RECOUNT_CHUNKS_PER_TICK = 32,
    -- 以下三個是**地板物件走訪**的單 tick 硬額度。格數／區塊數封頂不等於成本封頂：
    -- IsoGridSquare 的 worldObjects 是沒有應用層容量限制的 ArrayList（IsoGridSquare.java:319，
    -- 掉落時直接 append、getter 原樣回傳 :9947-9949），單一格子堆到數萬件做得到，於是「每格
    -- 完整走一遍」的迴圈成本由世界內容量決定而非我們決定——AGENTS.md 的通則是成本硬上限不可
    -- 綁世界內容量。三者各自獨立計數，不共用一份額度：共用的話 recount 恰好用完就會讓
    -- findQueuedWorldItem 永遠拿不到額度。
    -- 觸頂語意各自不同（都是「少做」而非「多做」）：
    --   掃描：把格內位置記在 job.itemOffset，下一個 tick 從那裡續走（不前進 squareIndex）。
    --         所以計數仍精確、只是攤到多個 tick——換成「略過該格剩下的」會讓那些物品永遠不被
    --         計數（每輪都在同一處觸頂），清理對單格大量堆積完全失效
    --   recount：回傳已數到的部分計數。判定用下界，少數到只會少刪
    --   find：當成找不到而放掉這件（fail-closed），下一輪重新排。**反向掃**（尾端往前）是必要
    --         的：候選依 item ID 由大到小挑而掉落物 append 在尾端，正向掃會永遠在前段觸頂
    SCAN_ITEM_VISITS_PER_TICK = 512,
    RECOUNT_ITEM_VISITS_PER_TICK = 4096,
    FIND_ITEM_VISITS_PER_TICK = 2048,
    -- items_area_unprovable 的 per-player 節流間隔。這條診斷只有在「超標但下界證明不了」時
    -- 才寫，誠實玩家很少碰到，能穩定量產的是刻意鋪成稀疏形狀的人——所以要有玩家層的間隔，
    -- 不能只靠「每筆記錄一次」（多型別與記錄回收循環都能繞過）
    UNPROVABLE_LOG_INTERVAL_MS = 600000,
    -- 每個 (chunk, fullType) 保留的候選上限（依 item ID 降冪的 top-N）。這是「一輪最多從單一
    -- 熱點刪多少」的天花板：更多的話下一輪繼續，所以仍會收斂，只是攤得慢
    CANDIDATES_PER_TYPE = 512,
    -- 單一掃描工作的候選配置兜底上限。per-type 額度已擋掉「單點爆炸」，但總量仍隨超標組合數
    -- （區塊數 × 物品種類）成長，這道是純粹的記憶體 DoS 防線，設寬鬆值即可
    CANDIDATES_PER_JOB = 20000,
    -- 待刪佇列的總量上限。掃描每 tick 最多產生 SCAN_ITEM_VISITS_PER_TICK 個候選，而刪除只
    -- 消化 ITEMS_PER_TICK 個——生產可以比消化快 32 倍，佇列必須自己有天花板
    MAX_PENDING_DELETES = 20000,
    DIRTY_DELAY_MS = 60000,
    -- 每輪掃描的移除總額度（語意不變），但移除本身跨 tick 攤平：見 ANIMALS_PER_TICK
    ANIMALS_PER_ROUND = 20,
    -- 單一 tick 最多 remove 幾隻動物。不是改每輪總量，只把 remove 副作用跨 tick 攤平，
    -- 避免同幀批次移除與動物聲音／碰撞路徑疊加；事故與 NaN 根因見 AGENTS.md 踩坑錄。
    ANIMALS_PER_TICK = 3,
    -- 單一 tick 最多重驗幾個候選。AGENTS.md 的硬規則要求「刪除前重數該範圍現存數，
    -- 達標即取消」；動物側沒有便宜的範圍查詢，重數就是完整走訪該 plan 的候選清單。
    -- remove 與 visit 因此各有預算：remove 封頂副作用，visit 封頂主執行緒成本。
    -- 單一 plan 超過此值時無法在同 tick 得到一致 recount；本輪 fail-closed 不刪並寫
    -- animal_recount_unprovable（不可跨 tick 攢 walkValid，前半段驗證會在 remove 前過期）。
    ANIMAL_VISITS_PER_TICK = 512,
    ANIMAL_EMERGENCY_MULTIPLIER = 2,
    ZONE_BUFFER = 2,
    MANUAL_DELETE_LIMIT = 100,
    WARNING_RADIUS = 30,
    -- 刷新物品欄面板的廣播半徑。容器互動需要貼身（刪除範圍本身只有 1 格，站在容器另一側
    -- 的人再隔 2 格），8 格已有充裕餘裕；取小是因為 dirtyUI 會刷新對方**所有**開啟中的面板，
    -- 不該去打擾遠處正在整理自己背包的玩家
    UI_REFRESH_RADIUS = 8,
    CHUNK_SIZE = 8,
    -- 警告記錄的閒置回收門檻（幾個掃描間隔沒再被掃到就丟棄）
    WARN_STALE_INTERVALS = 20,
    -- touch 回報單批上限。與 MANUAL_DELETE_LIMIT 不同採「截斷」不採「整批拒絕」：
    -- 蓋章漏尾端好過全批失效；成本由 buildAccessibleIndex 的 wantedIds 過濾封頂
    TOUCH_BATCH_LIMIT = 400,
    -- 單次可及性掃描的走訪件數硬上限（見 indexShouldStop）。取值原則：要遠高於任何
    -- 正常請求走得到的量（正常請求在找齊時就提早收工，根本走不到這裡），又要讓單次
    -- 最壞情況有個確定的天花板。**這是校準旋鈕不是實測值**：20000 尚未在 Kahlua＋
    -- dedicated server 上量過耗時，且節流只限制「每秒幾次請求」不限制「每次多重」，
    -- 故理論上仍有每秒約 10 萬件走訪的上界。真的量到會卡、或有基地大到正常操作被
    -- 截斷（單一容器逾兩萬件；ItemNumbersLimitPerContainer 預設 0＝無件數上限），
    -- 就往下／往上調這個值
    INDEX_VISIT_LIMIT = 20000,
    -- 確認框往袋子裡找已收膠囊時的走訪件數上限（同一次刪除共用，見 findLoadedCapsules）。
    -- 袋子內容量由玩家決定，成本要綁請求；用完只是膠囊框多寫一句「沒檢查完」，不擋刪除。
    -- 一次刪除選 100 件、袋子各裝幾十件時遠低於此
    NESTED_VISIT_LIMIT = 2000,
    -- 清理獎勵落地觀測表每一代的筆數上限（兩代輪替，最多約兩倍）。掃描的寫入量由地上物品數決定，
    -- 所以要硬上限。校準旋鈕不是實測值：正式服安全地板物品總數沒量過，DebugMenuEnabled 開著時
    -- 每次輪替寫一行 reward_observe_rotate，輪替太頻繁（物品還沒躺滿門檻就被擠掉）就往上調
    REWARD_OBSERVE_LIMIT = 25000,
    -- Economy 拒絕後的冷卻：帳戶凍結、餘額滿只停這個帳戶；來源關閉、額度用完等來源層錯誤全服停
    REWARD_ACCOUNT_COOLDOWN_MS = 600000,
    REWARD_SOURCE_COOLDOWN_MS = 60000,
}

local function trim(value)
    return tostring(value or ""):match("^%s*(.-)%s*$")
end

function Cleaner.getOption(name)
    local section = SandboxVars and SandboxVars[Cleaner.MOD_ID]
    local value = section and section[name]
    if value == nil then
        return Cleaner.DEFAULTS[name]
    end
    return value
end

-- 全形逗號「，」（U+FF0C）也當分隔符（沙盒 tooltip 有承諾）。原始碼不能直接寫這個字：Kahlua 的
-- lexer 把 >255 的字元截成 1 byte（LexState.java:194-199），執行期只剩 "\f"，比不中真正的全形逗號。
-- 寫成 UTF-8 位元組的十進位跳脫才對：save() 存的就是這三個 byte，newstring 再以 UTF-8 解回（:245-247）。
-- "\f" 仍要認：伺服器的 <名>_SandboxVars.lua 原樣寫出字串值（StringConfigOption.java:85-86）、
-- 再經同一個 lexer 載入（SandboxOptions.java:822），檔案裡的全形逗號讀進來就是 "\f"。
local FULLWIDTH_COMMA = "\239\188\140"

-- fallback 選用、用 ... 接：Kahlua 少傳的固定參數不保證是 nil（家族 pitfalls「選用參數用 ... 接」）。
function Cleaner.parseList(value, ...)
    local fallback = ...
    local result = {}
    local text = trim(value)
    if text == "" then
        if fallback then
            for _, entry in ipairs(fallback) do
                result[#result + 1] = entry
            end
        end
        return result
    end

    text = text:gsub(FULLWIDTH_COMMA, ","):gsub("[;\f]", ",")
    for token in text:gmatch("([^,]+)") do
        token = trim(token)
        if token ~= "" then
            result[#result + 1] = token
        end
    end
    return result
end

-- ============ 清單產生器直通沙盒的 token 工具（純函式，煙霧測試直測） ============

-- token 的識別 key：覆寫類 token（group=value）取 = 前段、其餘取整個 token。
-- Picker 的已選清單以 key 去重／upsert，讓「rat=5 改成 rat=9」是原位替換而非重複兩筆。
-- 預載的原始 token 不經關鍵字解析（ProtectList 的關鍵字 token 無法無損反解為物品），
-- 整值寫回時手寫 token 原樣保留——WYSIWYG 在 token 層級無損。
function Cleaner.tokenKey(token)
    token = tostring(token or "")
    local key = token:match("^(.-)%s*=")
    return key or token
end

-- 覆寫類 token 組裝：group=非負整數。格式錯誤（非數字、負數、小數、超過 1000000）
-- 一律回 nil，由呼叫端顯示錯誤提示。不做值域 clamp：語意上限由讀取端
-- parseGroupLimits 統一負責，這裡只擋「寫進沙盒字串會變垃圾」的格式錯誤。
function Cleaner.buildLimitToken(group, rawValue)
    local n = tonumber(trim(tostring(rawValue or "")))
    if not n or n < 0 or n > 1000000 or n ~= math.floor(n) then
        return nil
    end
    return group .. "=" .. string.format("%d", n)
end

-- 關鍵字清單：token 對「fullType／點號後段／英文 DisplayName／伺服器語言翻譯名」做
-- 不分大小寫比對（規則見 tokenMatchesName）。翻譯名依伺服器端語言（GameServer.java:595 有 loadFiles；
-- getItemNameFromFullType＝LuaManager.java:8579）
function Cleaner.getKeywordMatcher(optionName)
    local tokens = {}
    for _, token in ipairs(Cleaner.parseList(Cleaner.getOption(optionName))) do
        tokens[#tokens + 1] = string.lower(token)
    end
    return { tokens = tokens, cache = {} }
end

function Cleaner.getProtectMatcher()
    return Cleaner.getKeywordMatcher("ProtectList")
end

function Cleaner.getHighToleranceMatcher()
    return Cleaner.getKeywordMatcher("HighToleranceList")
end

-- token 的 UTF-8 位元組數是否 < 3。Kahlua 的 `#` 與 string.byte 以 UTF-16 字元計
-- （KahluaThread.java:435-436、StringLib.java:720-750：中文一字算 1），所以逐字元換算；
-- 標準 Lua（harness）逐 byte 算，非 ASCII byte 各算 2，中日韓字照樣 >= 3。
local function isShortToken(token)
    local bytes = 0
    for i = 1, #token do
        local c = string.byte(token, i)
        bytes = bytes + (c < 128 and 1 or c < 2048 and 2 or 3)
        if bytes >= 3 then
            return false
        end
    end
    return true
end

-- token 與名字都已轉小寫。>= 3 byte 的 token（含每個中日韓字）做子字串比對；更短的只比整個名字
-- 或名字裡的 ASCII 單字（Base.TV → base、tv）：專用伺服器重開會把中文值截成 2 字母碎片
-- （「子彈」→ "PH"），當子字串會比中 Base.Phone 這類不相干的東西
local function tokenMatchesName(token, name)
    if not isShortToken(token) then
        return string.find(name, token, 1, true) ~= nil
    end
    if name == token then
        return true
    end
    for word in string.gmatch(name, "[0-9a-z]+") do
        if word == token then
            return true
        end
    end
    return false
end

local function itemMatchNames(fullType)
    local names = { string.lower(fullType) }
    local typePart = string.match(fullType, "%.(.+)$")
    if typePart then
        names[#names + 1] = string.lower(typePart)
    end
    local script = getScriptManager():FindItem(fullType)
    if script then
        local displayName = script:getDisplayName()
        if displayName and displayName ~= "" then
            names[#names + 1] = string.lower(displayName)
        end
    end
    local translated = getItemNameFromFullType(fullType)
    if translated and translated ~= "" then
        names[#names + 1] = string.lower(translated)
    end
    return names
end

function Cleaner.matchesType(matcher, fullType)
    if not matcher or #matcher.tokens == 0 or not fullType then
        return false
    end
    local cached = matcher.cache[fullType]
    if cached ~= nil then
        return cached
    end
    local result = false
    local names = itemMatchNames(fullType)
    for _, token in ipairs(matcher.tokens) do
        for _, name in ipairs(names) do
            if tokenMatchesName(token, name) then
                result = true
                break
            end
        end
        if result then
            break
        end
    end
    matcher.cache[fullType] = result
    return result
end

-- 動物群組名稱索引：group key → { 各 type key、各 type 翻譯名（IGUI_AnimalType_<type>，依端語言） }
-- 供關鍵字解析：「老鼠」→ 公老鼠/小老鼠/母老鼠（CH IG_UI.json:2063-2065）→ rat 群組
--
-- 只建一次就快取：AnimalDefinitions 與端語言在執行期都不會變。舊版由三個 getter 各自建一份，
-- 每輪動物掃描等於重建三遍（走訪全部物種＋每個物種一次 getText），其中兩遍還是為了
-- 內容為空的覆寫選項而白做
local animalNameIndex = nil

local function buildAnimalNameIndex()
    if animalNameIndex then
        return animalNameIndex
    end
    local index = {}
    local defs = AnimalDefinitions and AnimalDefinitions.animals
    if type(defs) == "table" then
        for animalType, def in pairs(defs) do
            local group = def and def.group
            if group then
                group = string.lower(tostring(group))
                local names = index[group]
                if not names then
                    names = {}
                    index[group] = names
                end
                names[#names + 1] = string.lower(tostring(animalType))
                local key = "IGUI_AnimalType_" .. tostring(animalType)
                local translated = getText(key)
                if translated and translated ~= key then
                    names[#names + 1] = string.lower(translated)
                end
            end
        end
    end
    -- AnimalDefinitions 若還沒載入就會得到空索引，此時不要快取，下次再試。
    -- 不可用 next(index)：Kahlua 的 BaseLib 沒有註冊 next（只有 collectgarbage/error/
    -- getfenv/getmetatable/pcall/print/rawequal/rawget/rawset/select/setfenv/setmetatable/
    -- tonumber/tostring/type/unpack），呼叫會拋「Object tried to call nil」並中斷整輪掃描。
    local hasAny = false
    for _ in pairs(index) do
        hasAny = true
        break
    end
    if hasAny then
        animalNameIndex = index
    end
    return index
end

-- token 解析為 group key：先精確比對 group/type key（避免子字串誤擴），再對翻譯名比對（tokenMatchesName）。
-- 回傳是否解析到 AnimalDefinitions 的群組（開機檢查用）
local function resolveAnimalGroups(token, index, result)
    token = string.lower(trim(token))
    if token == "" then
        return true
    end
    if index[token] then
        result[token] = true
        return true
    end
    local matched = false
    for group, names in pairs(index) do
        for _, name in ipairs(names) do
            if tokenMatchesName(token, name) then
                result[group] = true
                matched = true
                break
            end
        end
    end
    if not matched then
        -- 未知 token（可能是其他 MOD 動物的 group key）：原樣保留，fail-closed 語意不變
        result[token] = true
    end
    return matched
end

-- 動物清單選項的解析結果，依「選項名＋原始字串」快取。農場治理每 tick 都讀圈養覆寫與群組清單
-- （AnimalBreeding 的 Cleaner.ranchTick），沙盒值沒變就不重解析；管理員執行期改值後字串不同，
-- 下次讀就重解析。回傳的 table 由所有呼叫端共用，只能讀不能改
local parsedAnimalOptions = {}

-- parse(raw) 回傳（結果, 有沒有查名稱索引）。查了索引、索引卻還沒建成（AnimalDefinitions 未載入）
-- 時不存：種類 key、翻譯名會被當成未知 token 原樣保留，存了就一直錯到管理員改值
local function parseAnimalOption(optionName, parse)
    local raw = Cleaner.getOption(optionName)
    local cached = parsedAnimalOptions[optionName]
    if cached and cached.raw == raw then
        return cached.result
    end
    local result, usedIndex = parse(raw)
    if not usedIndex or animalNameIndex then
        parsedAnimalOptions[optionName] = { raw = raw, result = result }
    end
    return result
end

local function parseGroupSet(raw)
    local result = {}
    local defaults = { "rat", "mouse", "rabbit", "chicken" }
    local tokens = Cleaner.parseList(raw, defaults)
    -- 特殊 token：* 或 all（不分大小寫）＝允許 AnimalDefinitions 裡每一個 group。
    -- 用 _allowAll sentinel，而不是把 index 的 key 抄進 set：
    --   ① 掃描端對未知／未來 MOD group 仍放行（group 字串來自 getDef，不必預先列舉）
    --   ② 建 set 的成本固定 O(tokens)，不隨物種數成長
    -- 與一般關鍵字並存時，all 優先（例如 "all,rat" 仍是全部）
    for _, token in ipairs(tokens) do
        local lower = string.lower(trim(token))
        if lower == "*" or lower == "all" then
            result._allowAll = true
            return result, false
        end
    end
    local index = buildAnimalNameIndex()
    for _, token in ipairs(tokens) do
        resolveAnimalGroups(token, index, result)
    end
    return result, true
end

function Cleaner.getAnimalGroupSet()
    return parseAnimalOption("AnimalGroupList", parseGroupSet)
end

-- 覆寫 token：group=非負整數
local LIMIT_ENTRY = "^%s*([^=]+)%s*=%s*(%d+)%s*$"

local function parseGroupLimits(raw)
    local result = {}
    local entries = Cleaner.parseList(raw)
    -- 覆寫選項留空是常態，此時完全不必碰名稱索引
    if #entries == 0 then
        return result, false
    end
    local index = buildAnimalNameIndex()
    for _, entry in ipairs(entries) do
        local group, value = entry:match(LIMIT_ENTRY)
        value = tonumber(value)
        if group and value and value >= 0 then
            local resolved = {}
            resolveAnimalGroups(group, index, resolved)
            for groupKey in pairs(resolved) do
                result[groupKey] = math.floor(value)
            end
        end
    end
    return result, true
end

-- 散養上限的逐群組覆寫
function Cleaner.getAnimalLimitOverrides()
    return parseAnimalOption("AnimalLimitOverrides", parseGroupLimits)
end

-- 圈養上限的逐群組覆寫（0＝該群組圈養永不清理）
function Cleaner.getAnimalZoneLimitOverrides()
    return parseAnimalOption("AnimalZoneLimitOverrides", parseGroupLimits)
end

-- 全域散養上限的逐群組覆寫（0＝該群組不受全域上限約束）
function Cleaner.getAnimalGlobalLimitOverrides()
    return parseAnimalOption("AnimalGlobalLimitOverrides", parseGroupLimits)
end

-- 繁殖上限的逐群組覆寫（0＝該群組不做繁殖抑制；同清除側的 0 語意）
function Cleaner.getRanchBreedingOverrides()
    return parseAnimalOption("RanchBreedingOverrides", parseGroupLimits)
end

-- ============ 字串沙盒選項的文字檢查（server 開機與管理員登入時跑，見 Commands.lua） ============
-- 專用伺服器開機以 Kahlua lexer 讀 <名>_SandboxVars.lua（SandboxOptions.java:822），>255 的字元截成
-- 1 byte（LexState.java:194-199）後立刻整份重寫（GameServer.java:1479-1487）：非 ASCII 值第一次重開
-- 就被截壞、原文永久遺失（「子彈」→ "PH"）。引擎行為改不了，只能提醒管理員改填 ASCII。
-- kind 決定給管理員的修法提示；limits＝group=數字 的覆寫格式
Cleaner.TEXT_OPTIONS = {
    { option = "ProtectList", kind = "items" },
    { option = "HighToleranceList", kind = "items" },
    { option = "AnimalGroupList", kind = "animals" },
    { option = "AnimalLimitOverrides", kind = "animals", limits = true },
    { option = "AnimalGlobalLimitOverrides", kind = "animals", limits = true },
    { option = "AnimalZoneLimitOverrides", kind = "animals", limits = true },
    { option = "RanchBreedingOverrides", kind = "animals", limits = true },
}

-- 可見 ASCII（0x20-0x7E）與 tab、\f 以外的字元都算（\f 是全形逗號截壞後的樣子，parseList 當分隔符）
local function isPrintableAscii(text)
    for i = 1, #text do
        local c = string.byte(text, i)
        if (c < 32 or c > 126) and c ~= 9 and c ~= 12 then
            return false
        end
    end
    return true
end

-- log 與通知用：可見 ASCII 原樣，其餘寫成 \xNN（Kahlua 的 >255 字元寫成 \xFFFD 這種四位）
function Cleaner.escapeText(text)
    local parts = {}
    for i = 1, #text do
        local c = string.byte(text, i)
        parts[#parts + 1] = (c >= 32 and c <= 126) and string.sub(text, i, i) or string.format("\\x%02X", c)
    end
    return table.concat(parts)
end

-- 回傳 { { option, kind, reason = "nonascii"|"unresolved", token } ... }。unresolved＝照 matchesType／
-- resolveAnimalGroups 的規則比不中任何物品 script／AnimalDefinitions 群組（* 與 all 除外）。
-- ponytail: 物品 token 要走訪全部 item script（數千個，各做一次 itemMatchNames），只在開機與管理員登入時跑
function Cleaner.findSandboxTextIssues()
    local issues, itemTokens = {}, {}
    local index = nil
    for _, spec in ipairs(Cleaner.TEXT_OPTIONS) do
        for _, token in ipairs(Cleaner.parseList(Cleaner.getOption(spec.option))) do
            if not isPrintableAscii(token) then
                issues[#issues + 1] = { option = spec.option, kind = spec.kind, reason = "nonascii", token = token }
            end
            if spec.kind == "items" then
                itemTokens[#itemTokens + 1] = { spec = spec, token = token, lower = string.lower(token) }
            else
                local group = token
                if spec.limits then
                    group = token:match(LIMIT_ENTRY)
                end
                group = group and string.lower(trim(group))
                if group and group ~= "*" and group ~= "all" then
                    index = index or buildAnimalNameIndex()
                    if not resolveAnimalGroups(group, index, {}) then
                        issues[#issues + 1] = { option = spec.option, kind = spec.kind, reason = "unresolved", token = token }
                    end
                end
            end
        end
    end
    local left = #itemTokens
    if left > 0 then
        local scripts = getScriptManager():getAllItems()
        for i = 0, scripts:size() - 1 do
            local names = itemMatchNames(scripts:get(i):getFullName())
            for _, entry in ipairs(itemTokens) do
                if not entry.hit then
                    for _, name in ipairs(names) do
                        if tokenMatchesName(entry.lower, name) then
                            entry.hit = true
                            left = left - 1
                            break
                        end
                    end
                end
            end
            if left == 0 then
                break
            end
        end
        for _, entry in ipairs(itemTokens) do
            if not entry.hit then
                issues[#issues + 1] = { option = entry.spec.option, kind = "items", reason = "unresolved", token = entry.token }
            end
        end
    end
    return issues
end

function Cleaner.sanitize(value)
    -- 清換行/tab 防整行注入；[ ] 換成 ( ) 防偽造 log 欄位邊界（username 允許 [ ]，見 ServerWorldDatabase.java:763-779）。
    -- 注意：不可在這裡清 , 與 =——log 的 detail 欄位以它們當合法分隔符（repaired=2、type=count,...），
    -- 一律清掉會破壞既有格式（煙霧測試情境四實際擋下過）。username 專用的加嚴版見 sanitizeName
    return tostring(value or "unknown"):gsub("[\r\n\t]", " "):gsub("%[", "("):gsub("%]", ")")
end

-- username 專用：在 sanitize 之上多清 `,` 與 `=`。兩者都是分隔符，各有用途：
--   `=`：log detail 欄位內的鍵值分隔符（type=count），名字一旦被未來程式寫進 detail，
--     就能偽造假的型別/數量對。
--   `,`：log detail 的項目分隔符，**同時**是 KEY_TOUCH 值的欄位分隔符
--     （`<name>,<epochHour>`）。PZ 引擎層已拒絕含 `,` 的 username
--     （ServerWorldDatabase.java:769），這裡是第二層——手改存檔或異版 client 送來的
--     名字不受引擎檢查保護。
-- 在「寫入點」（蓋章）用這個版本，之後所有讀取路徑自動繼承保護
function Cleaner.sanitizeName(value)
    return (Cleaner.sanitize(value):gsub("[,=]", " "))
end

function Cleaner.log(event, who, x, y, z, detail)
    local location = Cleaner.sanitize(x) .. "," .. Cleaner.sanitize(y) .. "," .. Cleaner.sanitize(z)
    local text = "[" .. Cleaner.sanitize(event) .. "]"
        .. "[" .. Cleaner.sanitize(who) .. "]"
        .. "[" .. location .. "]"
        .. "[" .. Cleaner.sanitize(detail) .. "]"
    -- LuaManager.java:9171-9177
    writeLog(Cleaner.MOD_ID, text)
end

-- 手動刪除的稽核紀錄（單機與多人共用，整批一行）。contained＝刪掉的容器裡原本裝的件數
-- （頂層，刪之前數）；放在 types= 前面，「types= 到行尾」的切法照舊可用
function Cleaner.logManualDelete(playerObj, removedByType, removed, contained)
    if removed == 0 then
        return
    end
    local details = {}
    for fullType, count in pairs(removedByType) do
        details[#details + 1] = Cleaner.sanitize(fullType) .. "=" .. count
    end
    Cleaner.sortSafe(details, function(a, b) return a < b end)
    local square = playerObj:getCurrentSquare()
    Cleaner.log(
        "manual_delete",
        playerObj:getUsername(),
        square and square:getX() or 0,
        square and square:getY() or 0,
        square and square:getZ() or 0,
        "removed=" .. removed .. " contained=" .. contained .. " types=" .. table.concat(details, ",")
    )
end

-- 容器是否裝著東西：自動清理不收它（isSafeFloorCandidate，避免連同內容物一起銷毀），手動刪除選到它要先確認
-- （ContextMenu 的 showDeleteDialog）；空容器兩邊都當一般物品。
-- getInventory() 只存在於 InventoryContainer（InventoryContainer.java:49），
-- 故先用 vanilla 慣用的 instanceof 判定（ISInventoryPane.lua:967 等）再取用。
-- 註：所有鑰匙環（含 Memento 類的裝飾款，如 KeyRing_PineTree）都是 capacity 1 的容器且
-- 帶 base:keyring tag，不能用 tag 一律排除——空的裝飾鑰匙環是垃圾，玩家本來就該能刪。
function Cleaner.hasContents(item)
    if not item or not instanceof(item, "InventoryContainer") then
        return false
    end
    local inventory = item:getInventory()
    -- ItemContainer.java:2275
    return inventory ~= nil and not inventory:isEmpty()
end

function Cleaner.isEquippedOrWorn(playerObj, item)
    -- IsoGameCharacter.java:10355-10367 (isEquipped = worn+hands; isAttachedItem = hotbar/belt)
    return playerObj ~= nil and item ~= nil
        and (playerObj:isEquipped(item) or playerObj:isAttachedItem(item))
end

-- 手動刪除只擋「最愛」與「裝備／穿戴／掛載中」——都是防手滑的硬保護。
-- 有內容的容器**不擋**：帶 NeverEmpty tag 的容器（所有鑰匙環）在戰利品生成時若內容為空會被直接
-- 移除（ItemPickerJava.java:1160），意即世上不存在空鑰匙環，擋掉等於整個系列永遠不能刪。
-- vanilla 垃圾桶同樣允許銷毀裝滿的容器；改由確認視窗逐項列出內容物件數，讓玩家自己決定。
-- PackThrow 的已收膠囊也不擋（2026-11-02 使用者裁定）：客戶端在主確認框之後另跳一個框點名
-- 整台車或動物（findLoadedCapsules），伺服器照舊刪。
function Cleaner.canManuallyDelete(playerObj, item)
    return item ~= nil
        and not item:isFavorite()
        and not Cleaner.isEquippedOrWorn(playerObj, item)
end

-- 容器頂層裝了幾件；不是容器或空的回 0。確認框與 manual_delete 紀錄共用
function Cleaner.containedCount(item)
    if not Cleaner.hasContents(item) then
        return 0
    end
    return item:getInventory():getItems():size()
end

-- 確認框的清單：依顯示名稱合併成一列（件數、容器裡的件數各自加總）；裝著東西的在前（裡面件數多的先），
-- 其餘數量多的先，同分照選取順序（sortSafe 是穩定排序）
function Cleaner.deleteSummary(items)
    local rows, byName = {}, {}
    for _, item in ipairs(items) do
        local name = item:getDisplayName()
        local row = byName[name]
        if not row then
            row = { name = name, count = 0, contained = 0 }
            byName[name] = row
            rows[#rows + 1] = row
        end
        row.count = row.count + 1
        row.contained = row.contained + Cleaner.containedCount(item)
    end
    Cleaner.sortSafe(rows, function(a, b)
        if a.contained ~= b.contained then
            return a.contained > b.contained
        end
        return a.count > b.count
    end)
    return rows
end

-- PackThrow 的已收膠囊（裝車）與已收帕魯球（裝動物），見 PackThrow 的 MinidoracatPackThrow_items.txt。
-- 只比 fullType 字首：類型名是存檔契約，比 PackThrow 的 Lua 函式名穩，也不必依賴它載入；
-- 沒裝 PackThrow 時這種物品不存在，比對永遠不成立。回傳 "vehicle"／"animal"／nil
local LOADED_KINDS = {
    { prefix = "MinidoracatPackThrow.LoadedCapsule", kind = "vehicle" },
    { prefix = "MinidoracatPackThrow.LoadedSphere", kind = "animal" },
}

function Cleaner.loadedCapsuleKind(item)
    local fullType = item:getFullType()
    for _, entry in ipairs(LOADED_KINDS) do
        if string.sub(fullType, 1, #entry.prefix) == entry.prefix then
            return entry.kind
        end
    end
    return nil
end

-- 選取裡的已收膠囊，含袋子裡（往下到底）的：{ item, kind, holder }，holder＝裝著它、被選取的
-- 最外層那件（直接選到的膠囊為 nil）。第二個回傳值 true＝走訪額度 NESTED_VISIT_LIMIT 用完，
-- 有袋子沒看完。只給確認框用：伺服器不擋膠囊（2026-11-02 使用者裁定照舊能刪、另跳確認框）。
-- 沒裝 PackThrow 時不往袋子裡走（MinidoracatPackThrow 是它 shared Core 定義的全域）。
-- 已收膠囊本身也是容器（車上貨物放在裡面），不往裡走：那一列已寫「整台車和車上的東西」，
-- 走進去只會把額度花在貨物上。用佇列逐層走：Kahlua 呼叫深度上限 1000（Coroutine.java:62-64），遞迴會被深層袋子撐爆
function Cleaner.findLoadedCapsules(items)
    local found, queue = {}, {}
    local function visit(item, holder)
        local kind = Cleaner.loadedCapsuleKind(item)
        if kind then
            found[#found + 1] = { item = item, kind = kind, holder = holder }
        elseif MinidoracatPackThrow and instanceof(item, "InventoryContainer") then
            queue[#queue + 1] = { item = item, holder = holder or item }
        end
    end
    for _, item in ipairs(items) do
        visit(item, nil)
    end
    local left = Cleaner.CONSTANTS.NESTED_VISIT_LIMIT
    local head = 1
    while head <= #queue do
        local entry = queue[head]
        head = head + 1
        local list = entry.item:getInventory():getItems()
        for i = 0, list:size() - 1 do
            -- 計數與檢查同層：nil entry 也扣額度，越不過上限
            left = left - 1
            if left < 0 then
                return found, true
            end
            local child = list:get(i)
            if child then
                visit(child, entry.holder)
            end
        end
    end
    return found, false
end

function Cleaner.isSafeFloorCandidate(item, worldObj, protectMatcher)
    if not item or not worldObj or item:isFavorite() or worldObj:isIgnoreRemoveSandbox() then
        return false
    end
    if Cleaner.matchesType(protectMatcher, item:getFullType()) then
        return false
    end
    if Cleaner.hasContents(item) then
        return false
    end
    return true
end

-- 格子座標壓成一個數字（清理獎勵的觀測表與右鍵預查共用，兩端算法必須一致）：不為每次觀測配字串。
-- x、y 小於 65536（B42 地圖座標遠低於此），z 在 -64..63；最大約 5.5e11，double 精確表示
function Cleaner.packSquarePos(square)
    return square:getX() + square:getY() * 65536 + (square:getZ() + 64) * 4294967296
end

-- 高容忍桶的歸屬。兩個管道共用同一組高閾值：
--   ① 身上沒有丟棄者標記 → 世界原生，或 MOD 安裝前就躺在地上的舊物
--   ② 命中高容忍清單 → 管理員明確指定要放寬的物品
-- 為什麼用「有沒有標記」而不是判斷物種：引擎其實有近乎完美的判別式
-- IsoWorldInventoryObject.dropTime（預設 -1.0，建立落地物件時賦值；42.22.2 的 :67,103），原版
-- 自己就是靠 dropTime > -1 決定要不要自動移除地上物品（IsoGridSquare.java:3284）。
-- 但它是沒有 getter 的 public instance field，Kahlua 不暴露 → Lua 讀出來是 nil 且不報錯。
-- 我們自己在伺服器端蓋的丟棄者章，就是同一語意在 Lua 端唯一能取得的近似。
function Cleaner.isHighTolerance(matcher, item, fullType, stampsEnabled)
    if Cleaner.matchesType(matcher, fullType) then
        return true
    end
    -- 標記追蹤關閉時沒有任何物品有章，照章判定會讓全部物品落進高容忍桶＝清理形同關閉，
    -- 故此時只認清單（fail-closed）
    if not stampsEnabled then
        return false
    end
    return Cleaner.readDrop(item) == nil
end

-- 章值的欄位分隔符。PZ 拒絕含它的 username，sanitizeName 又清一次，故一個值裡至多一個。
local TOUCH_SEP = ","

local function toTouchHour(value)
    local n = tonumber(value)
    return n and math.floor(n / 3600) * 3600 or nil
end

-- 取 modData。**讀寫要用不同的取法**：`hasModData()` 是
-- `table != null && !table.isEmpty()`（InventoryItem.java:429-431），對「從未有過 modData」
-- 的物品回 false；讀取時據此早退可省掉無謂的 table 配置，但寫入時必須走 `getModData()`
-- 讓它 lazy 建表（:433-439），否則新物品永遠蓋不上章。
-- 兩者都先問「方法存在嗎」：ISToolTipInv 等 vanilla 入口會塞非 InventoryItem 進來，
-- 對它呼叫 hasModData 就是 call nil 並中斷整個 tooltip 繪製（AGENTS.md 踩坑錄）。
local function modDataForRead(item)
    if not item or not item.hasModData or not item:hasModData() then
        return nil
    end
    return item:getModData()
end

local function modDataForWrite(item)
    if not item or not item.getModData then
        return nil
    end
    return item:getModData()
end

-- 解析 KEY_TOUCH 值 → name, epochSeconds。
-- plain find（第四參數 true）已註冊（StringLib.java:1495-1502），走 String.indexOf
-- （:900-911），不進 pattern 引擎。
local function decodeTouch(value)
    if type(value) ~= "string" or value == "" then
        return nil, nil
    end
    local sep = string.find(value, TOUCH_SEP, 1, true)
    if not sep then
        -- 沒有分隔符＝只有名字。不該發生，但別因為格式意外就讓整條章消失
        return value, nil
    end
    return string.sub(value, 1, sep - 1), tonumber(string.sub(value, sep + 1))
end

-- 讀丟棄者的原始值（新 key 優先；空值／錯型不能遮蔽仍有效的舊 key）
local function readDropFrom(modData)
    local value = rawget(modData, Cleaner.KEY_DROP)
    if type(value) ~= "string" or value == "" then
        value = rawget(modData, Cleaner.LEGACY_DROPPED)
    end
    if type(value) ~= "string" or value == "" then
        return nil
    end
    return value
end

-- 讀操作者章 → name, epochSeconds
local function readTouchFrom(modData)
    local name, at = decodeTouch(rawget(modData, Cleaner.KEY_TOUCH))
    if name ~= nil and name ~= "" then
        return name, at
    end
    -- 條件是「解不出名字」而**不是**「新 key 不存在」：後者會讓任何寫出空值/壞值的路徑
    -- 靜默遮蔽舊章，正是本次改動最想避免的失效模式
    local legacy = rawget(modData, Cleaner.LEGACY_MOVED)
    if legacy == nil or legacy == "" then
        return nil, nil
    end
    -- 舊章的 at 原樣回傳、不在讀取路徑取整：未遷移物品的顯示不該因為換格式而失真
    -- （取整只發生在寫入／遷移時，見 touchValueFrom 與 writeTouch）
    return tostring(legacy), tonumber(rawget(modData, Cleaner.LEGACY_MOVED_AT))
end

-- 把現有的操作者章（新格式，或由舊 key 升級而來）組成可直接寫入的字串。
-- **不能直接回傳非空 KEY_TOUCH 原值**：`",123"` 這種壞值（分隔符在最前面、名字為空）雖非
-- 空字串，但 readTouchFrom 會正確退回 legacy；直接回原值會在 rewriteStamps 清掉三個舊 key
-- 後永久毀掉仍有效的舊章。
local function touchValueFrom(modData)
    local name, at = readTouchFrom(modData)
    if name == nil or name == "" then
        return nil
    end
    -- 舊章的分鐘取整值在**遷移寫入時**升級成小時，之後才與新章同域、能參與壓縮
    local hour = toTouchHour(at)
    return Cleaner.sanitizeName(name) .. TOUCH_SEP .. (hour and tostring(hour) or "")
end

-- 本 MOD 的兩個 key 一律「先全刪、再按固定順序重插」（drop 先、touch 後）。
--
-- 順序是正確性的一部分：modData 序列化直接迭代 KahluaTableImpl 的 LinkedHashMap
-- （KahluaTableImpl.java:205-231），插入順序決定 byte 序列；CompressIdenticalItems
-- 逐 byte 比對。若不統一，「先搬再丟」是 touch,drop，「一開始就被丟」是 drop,touch，
-- 兩群永久分裂。先刪再插也一次清掉三個舊 key，任一次操作即完成整包遷移。
-- vanilla 其他 key 相對順序不變；本 MOD 的兩個 key 永遠落在尾端、順序固定。
local function rewriteStamps(modData, dropValue, touchValue)
    rawset(modData, Cleaner.KEY_DROP, nil)
    rawset(modData, Cleaner.KEY_TOUCH, nil)
    rawset(modData, Cleaner.LEGACY_DROPPED, nil)
    rawset(modData, Cleaner.LEGACY_MOVED, nil)
    rawset(modData, Cleaner.LEGACY_MOVED_AT, nil)
    if dropValue then
        rawset(modData, Cleaner.KEY_DROP, dropValue)
    end
    if touchValue then
        rawset(modData, Cleaner.KEY_TOUCH, touchValue)
    end
end

-- 讀「最後操作者」章 → name, epochSeconds（at 可能為 nil）。
-- 新 key 優先；解不出名字才退回舊 key，讓沒再被碰過的舊物品仍看得到章。
function Cleaner.readTouch(item)
    local modData = modDataForRead(item)
    if not modData then
        return nil, nil
    end
    return readTouchFrom(modData)
end

-- 讀「最後丟棄者」章 → name（新 key 優先，退回舊 key）
function Cleaner.readDrop(item)
    local modData = modDataForRead(item)
    if not modData then
        return nil
    end
    return readDropFrom(modData)
end

-- 寫入「最後操作者＋時間」章。server 蓋章與 client 收到 touchAck 後的本地寫入共用同一個
-- 函式，兩端的值格式才不會分岔（0.2.8 的兩端各自取時間就吃過顯示不一致）。
-- **at 一律在此重新取整**：不變量封在唯一的寫入點，呼叫者傳進未取整的值（異版 client、
-- 未來新呼叫者）不會靜默讓同批物品再度逐 byte 不同而壓縮失效。
-- **at 缺失時不鑄造時間**、直接回 nil：要當前時間的是 stampMove，它自己會給。先前用
-- 本端時鐘補值，等於把 0.2.8 那個「兩端各自取時間」的不一致從後門放回來。
function Cleaner.writeTouch(item, username, at)
    local stampAt = toTouchHour(at)
    if not stampAt or not username or username == "" then
        return nil
    end
    local modData = modDataForWrite(item)
    if not modData then
        return nil
    end
    rewriteStamps(modData, readDropFrom(modData),
        Cleaner.sanitizeName(username) .. TOUCH_SEP .. tostring(stampAt))
    return stampAt
end

-- 蓋「最後丟棄者」章。與 writeTouch 共用 rewriteStamps，故插入順序與整包遷移行為一致。
function Cleaner.stampDrop(item, username)
    if not username or username == "" then
        return
    end
    local modData = modDataForWrite(item)
    if not modData then
        return
    end
    rewriteStamps(modData, Cleaner.sanitizeName(username), touchValueFrom(modData))
end

-- 蓋「最後操作者＋時間」章。時間取自 getTimestamp()（LuaManager.java:9259-9264），
-- 由 writeTouch 取整到小時。回傳寫入的時間戳，供 touchAck 把同一個值回推 client。
function Cleaner.stampMove(item, username)
    return Cleaner.writeTouch(item, username, getTimestamp())
end

-- 認出「哪一次落地」：落在格子裡的哪一點，每丟一次都重新亂數（Transaction 用的 IsoWorldInventoryObject.java:82-90），
-- 落地封包和區塊存檔帶的是同一組浮點數（:475-476），所以兩端算出來一樣
function Cleaner.landingSpot(worldObj)
    return worldObj:getOffX() * 1000 + worldObj:getOffY()
end

-- 移除本 MOD 的所有章（新舊 key 一起）。用於物品放進工作站：vanilla 會在製作期間每秒把
-- 輸入物品整件廣播給全服（CraftLogic.onUpdate → GameEntityNetwork sendToAll），章在那裡
-- 只是被重送的負擔；而且章因人、因小時而異，會讓 CompressIdenticalItems 逐 byte 比對
-- 失敗、無法合併同型物品。沒有 modData 的物品不建表。
function Cleaner.clearStamps(item)
    local modData = modDataForRead(item)
    if modData then
        rewriteStamps(modData, nil, nil)
    end
end

-- Kahlua 的 table.sort 是遞迴 quicksort，跑在 coroutine 堆疊上（MAX_STACK_SIZE=3000，
-- Coroutine.java:16）。輸入已接近排序時退化成 O(n) 遞迴深度，數百筆即 stack overflow。
-- 以下為迭代式 bottom-up merge sort：無遞迴、穩定、O(n log n)。
function Cleaner.sortSafe(list, comp)
    local n = #list
    if n < 2 then
        return list
    end
    local buf = {}
    local width = 1
    while width < n do
        local i = 1
        while i <= n do
            local midEnd = i + width - 1
            if midEnd > n then midEnd = n end
            local hiEnd = i + width * 2 - 1
            if hiEnd > n then hiEnd = n end
            local a, b, k = i, midEnd + 1, i
            while a <= midEnd and b <= hiEnd do
                if comp(list[b], list[a]) then
                    buf[k] = list[b]; b = b + 1
                else
                    buf[k] = list[a]; a = a + 1
                end
                k = k + 1
            end
            while a <= midEnd do buf[k] = list[a]; a = a + 1; k = k + 1 end
            while b <= hiEnd do buf[k] = list[b]; b = b + 1; k = k + 1 end
            i = i + width * 2
        end
        for j = 1, n do
            list[j] = buf[j]
        end
        width = width * 2
    end
    return list
end

-- 動物 → 群組 key（AnimalDefinitions 的 group，小寫；無定義回 nil）。
-- 散養掃描與農場治理共用同一份，分桶依據才不會漂移
function Cleaner.getAnimalGroup(animal)
    local definition = AnimalDefinitions.getDef(animal:getAnimalType())
    local group = definition and definition:getGroup()
    if not group or group == "" then
        return nil
    end
    return string.lower(tostring(group))
end

-- 動物的絕對保護判定：命名／掛鉤／牽抱／持有／載具／死亡／無所在格。
-- AnimalScanner 的散養分類與 AnimalBreeding 的農場清除共用同一份，兩邊的「保護」
-- 才不會漂移（isWild() 不可當保護條件：動物站進圈地會自動 setWild(false)，
-- IsoAnimal.java:611-626，惡意繁殖個體也是馴化態）
function Cleaner.isProtectedAnimal(animal)
    if not animal or animal:isDead() or animal:getSquare() == nil then
        return true
    end
    local name = animal:getCustomName()
    if name ~= nil and tostring(name):match("^%s*(.-)%s*$") ~= "" then
        return true
    end
    if animal:isOnHook() then
        return true
    end
    local data = animal:getData()
    if data and data:getAttachedPlayer() ~= nil then
        return true
    end
    -- IsoAnimal.java:2884-2886; IsoGameCharacter.java:11139-11141
    if animal:isHeld() or animal:getVehicle() ~= nil then
        return true
    end
    return false
end

function Cleaner.chebyshevDistance(x1, y1, x2, y2)
    return math.max(math.abs(x1 - x2), math.abs(y1 - y2))
end

function Cleaner.getActivePlayers()
    local result = {}
    if isServer() then
        local players = getOnlinePlayers()
        if players then
            for index = 0, players:size() - 1 do
                local playerObj = players:get(index)
                if playerObj then
                    result[#result + 1] = playerObj
                end
            end
        end
    else
        local playerObj = getSpecificPlayer(0)
        if playerObj then
            result[1] = playerObj
        end
    end
    return result
end

local function notifyNearby(command, payload, clientHandler, radius)
    radius = radius or Cleaner.CONSTANTS.WARNING_RADIUS
    for _, playerObj in ipairs(Cleaner.getActivePlayers()) do
        if Cleaner.chebyshevDistance(playerObj:getX(), playerObj:getY(), payload.x, payload.y) <= radius then
            if isServer() then
                sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, command, payload)
            elseif clientHandler then
                -- SP：client 檔已載入，直接呼叫顯示函式
                clientHandler(playerObj, payload)
            end
        end
    end
end

-- scope（選填）："zone"＝圈養（圈地/雞舍）觸發，client 端據此換措辭
-- count/limit（選填）：實際偵測數與當前上限，client 端顯示於警告文字讓玩家知道差多少
function Cleaner.warnNearby(kind, x, y, z, detail, scope, count, limit)
    notifyNearby("warn", { kind = kind, x = x, y = y, z = z, detail = detail, scope = scope, count = count, limit = limit }, Cleaner.showWarning)
end

-- 只送給指定玩家。「某位玩家周邊超量」這類訊息本來就是對他個人講的：
-- 用 notifyNearby 廣播的話，相鄰的兩位玩家各自超標時會互相收到對方那則（重複洗版），
-- 更糟的是錨點若離該玩家超過 WARNING_RADIUS，當事人反而收不到自己的通知
local function notifyPlayer(playerObj, command, payload, clientHandler)
    if not playerObj then
        return
    end
    payload.x = playerObj:getX()
    payload.y = playerObj:getY()
    payload.z = playerObj:getZ()
    if isServer() then
        sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, command, payload)
    elseif clientHandler then
        clientHandler(playerObj, payload)
    end
end

-- scope 只有動物傳（物品沒有），選用、用 ... 接（同 parseList）。
function Cleaner.warnPlayerOnly(playerObj, kind, detail, count, limit, ...)
    local scope = ...
    notifyPlayer(playerObj, "warn",
        { kind = kind, detail = detail, count = count, limit = limit, scope = scope },
        Cleaner.showWarning)
end

-- 通知「可能正開著同一個容器」的玩家刷新物品欄面板。判準是「誰開著」而不是「誰按了刪除」——
-- 兩人同時開著同一個貨架時，只刷新操作者會讓另一人繼續盯著幽靈物品
function Cleaner.refreshNearbyUI(x, y, z)
    notifyNearby("refreshUI", { x = x, y = y, z = z }, Cleaner.refreshUI, Cleaner.CONSTANTS.UI_REFRESH_RADIUS)
end

function Cleaner.notifyCleanedPlayerOnly(playerObj, kind, detail, count, scope, remaining)
    notifyPlayer(playerObj, "cleaned",
        { kind = kind, detail = detail, count = count, scope = scope, remaining = remaining },
        Cleaner.showCleaned)
end

-- normal 與 high 是各自獨立的兩組上限，任一為正就仍需掃描；四個全為 0 才是「完全關閉」。
-- （只看 normal 兩項會讓「normal=0、high>0」的設定意外整個停擺）
--
-- ItemCleanupEnabled 是這個分類的總開關，優先於所有上限：關掉它就不必再把四個上限逐一改成 0。
-- 寫 `== false` 只是把「唯有明確關閉才停用」寫清楚，與本檔既有的 `~= false` 同一風格；
-- getOption 對沙盒缺值會回 DEFAULTS（見上方定義），所以這裡拿不到 nil，`not` 也會等價
function Cleaner.isFloorCleaningDisabled()
    if Cleaner.getOption("ItemCleanupEnabled") == false then
        return true
    end
    local names = {
        "MaxFloorItemsPerType",
        "MaxFloorItemsPerTypeArea",
        "HighToleranceMaxPerType",
        "HighToleranceMaxPerTypeArea",
    }
    for _, name in ipairs(names) do
        if (tonumber(Cleaner.getOption(name)) or 0) > 0 then
            return false
        end
    end
    return true
end

-- scope、remaining 只有動物傳，選用、用 ... 接（同 parseList）；remaining 讀到殘值會讓物品通知多出「剩餘 N」。
function Cleaner.notifyCleaned(kind, detail, count, x, y, z, ...)
    local scope, remaining = ...
    notifyNearby("cleaned", { kind = kind, detail = detail, count = count, x = x, y = y, z = z, scope = scope, remaining = remaining }, Cleaner.showCleaned)
end

-- 建索引時的共用狀態。ctx.wanted 非 nil 時，一旦要找的 id 全數到齊就可以提早收工——
-- 這保住了舊版「東西就在玩家背包裡就命中、完全不碰世界」的提早退出特性。
-- 少了它，右鍵刪背包裡的 1 件東西也會把周遭每個箱子的每一件都建成 entry，
-- 在囤積型基地是上萬筆小 table 的配置與 GC 壓力。
-- 只替被點名的 id 配置 record。少了這道過濾，光是一個不存在的 id 就會替範圍內每一件
-- 可及物品各配一個 record——而 Kahlua 的每個 table 都是獨立的 KahluaTableImpl（底層
-- LinkedHashMap，J2SEPlatform.java:35、KahluaTableImpl.java:18），不是標準 Lua 那種輕量 table。
-- 以 42.20.2 實測 10 萬筆三欄 record 約佔 35 MiB；配上 250ms 節流仍允許每秒約四次，
-- 且全發生在同步的 server callback 上。過濾後配置量由 MANUAL_DELETE_LIMIT 封頂。
local function indexWanted(ctx, id)
    return ctx.wanted == nil or ctx.wanted[id] == true
end

local function indexNote(ctx, id)
    local wanted = ctx.wanted
    if wanted and wanted[id] and not ctx.found[id] then
        ctx.found[id] = true
        ctx.remaining = ctx.remaining - 1
    end
end

-- 停止掃描的兩個理由：
-- ① 要找的 id 全數到齊（提早收工，正常請求的常態出口）
-- ② 走訪件數觸頂——**硬上限**。上面的 wantedIds 過濾只封頂「配置量」，不封頂「走訪量」：
--    偽造封包夾帶不存在的 id 時 remaining 永不歸零，於是 9 格內每個容器、每個巢狀袋、
--    每輛載具的每個 part 都會被翻完（ItemNumbersLimitPerContainer 預設 0＝單一容器件數
--    無上限，ServerOptions.java:164，故「翻完」沒有自然天花板），而 OnClientCommand 是
--    在 server 主執行緒同步跑的。這正是 AGENTS.md「上限要綁請求量、不綁世界內容量」
--    的殘留違反。
-- 觸頂＝提早收工回傳部分索引，不是錯誤：三個呼叫點（deleteItems／touchItems／
-- applyTouchAck）都是「索引裡找不到就不處理」，截斷只會少做事，不會誤刪或誤蓋章。
local function indexShouldStop(ctx)
    -- 先判「找齊了」再判觸頂：兩者在同一次呼叫同時成立時屬正常收工，
    -- 反過來寫會誤標 truncated 並印出誤導的診斷行
    if ctx.wanted ~= nil and ctx.remaining <= 0 then
        return true
    end
    if ctx.visited >= Cleaner.CONSTANTS.INDEX_VISIT_LIMIT then
        ctx.truncated = true
        return true
    end
    return false
end

-- 觸頂只可能由偽造封包穩定量產（正常請求早在提早收工時就結束），逐次寫 log 等於送
-- 攻擊者一支日誌洪水原語（ZLogger >10MB 原檔截斷會沖掉真證據）→ 綁 debug 開關。
-- 但也不能全靜默：正常玩家若真的大到被截斷，症狀是「有幾件就是刪不掉」，沒有這行
-- 完全無從診斷（此時管理員開 debug 就看得到，並可調高 INDEX_VISIT_LIMIT）
local function finishIndex(ctx)
    if ctx.truncated and Cleaner.getOption("DebugMenuEnabled") == true then
        print("[" .. Cleaner.MOD_ID .. "] accessible index truncated at "
            .. Cleaner.CONSTANTS.INDEX_VISIT_LIMIT .. " visited items")
    end
    return ctx.index
end

-- 把一個容器（含巢狀袋）裡的物品登錄進索引。先登錄者優先，因此呼叫順序決定優先權
local function indexContainer(ctx, container)
    if not container then
        return
    end
    local items = container:getItems()
    if not items then
        return
    end
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        -- 計在取件處而不是命中處：走訪成本本身就發生在這裡，被 wantedIds 濾掉的件數
        -- 才是偽造請求真正燒掉的 CPU。迴圈尾端既有的 shouldStop 檢查會接住觸頂
        ctx.visited = ctx.visited + 1
        if item then
            local id = item:getID()
            if indexWanted(ctx, id) and ctx.index[id] == nil then
                ctx.index[id] = { item = item, kind = "container", container = item:getContainer() or container }
                indexNote(ctx, id)
            end
            -- 先判完成再遞迴：要找的都到齊時連這件容器的內容都不必展開
            if indexShouldStop(ctx) then
                return
            end
            -- 巢狀袋。遞迴深度等同 vanilla 的 getItemWithIDRecursiv（ItemContainer.java:3065），
            -- 容器不可能自我包含，故無循環風險
            if instanceof(item, "InventoryContainer") then
                indexContainer(ctx, item:getInventory())
            end
        end
        -- 收尾檢查放在 `if item` **之外**：visited 是無條件遞增的，若只在 item 非 nil 時
        -- 才檢查，一串 nil entry 就能整段越過硬上限（外部審查以 probe 實證：limit=20、
        -- 前置 25 個 nil，仍會走完 26 件並找到上限之後的目標）。vanilla 幾乎產不出 nil
        -- entry，但「硬上限」不能靠資料剛好乾淨才成立。此處同時涵蓋遞迴返回後的複檢
        if indexShouldStop(ctx) then
            return
        end
    end
end

function Cleaner.squareAccessible(square, playerObj, playerSquare)
    if not isServer() then
        return true
    end
    -- 尊重保險屋 loot 權限，避免隔牆刪除他人保險屋容器物品（SafeHouse.java:262-264）
    if not SafeHouse.isSafehouseAllowLoot(square, playerObj) then
        return false
    end
    -- 阻隔檢查：只允許同格/相鄰格（range 已限 1，isBlockedTo 對相鄰邊界可靠；range 2 的中間牆不一定被檢查）。
    -- playerSquare 缺失一律 fail closed（IsoGridSquare.java:837，ISGrabItemAction.lua:16）
    if not playerSquare then
        return false
    end
    if square ~= playerSquare and square:isBlockedTo(playerSquare) then
        return false
    end
    return true
end

local function indexSquare(ctx, square, playerObj, seenVehicles)
    local worldObjects = square:getWorldObjects()
    for i = 0, worldObjects:size() - 1 do
        local worldObj = worldObjects:get(i)
        ctx.visited = ctx.visited + 1
        local item = worldObj and worldObj:getItem()
        if item then
            local id = item:getID()
            if indexWanted(ctx, id) and ctx.index[id] == nil then
                ctx.index[id] = { item = item, kind = "floor", worldObj = worldObj, square = square }
                indexNote(ctx, id)
            end
            -- 同上：先判完成再展開地板袋的內容
            if indexShouldStop(ctx) then
                return
            end
            if instanceof(item, "InventoryContainer") then
                indexContainer(ctx, item:getInventory())
            end
        end
        -- 同 indexContainer：檢查放在 `if item` 之外，nil entry 才不會越過硬上限
        -- （worldObj:getItem() 為 nil 是真實可能的，IsoWorldInventoryObject 有無 item 的建構子）
        if indexShouldStop(ctx) then
            return
        end
    end

    local staticObjects = square:getStaticMovingObjects()
    for i = 0, staticObjects:size() - 1 do
        local object = staticObjects:get(i)
        indexContainer(ctx, object:getContainer())
        if indexShouldStop(ctx) then
            return
        end
    end

    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        for containerIndex = 0, object:getContainerCount() - 1 do
            indexContainer(ctx, object:getContainerByIndex(containerIndex))
            if indexShouldStop(ctx) then
                return
            end
        end
    end

    local vehicle = square:getVehicleContainer()
    if vehicle and not seenVehicles[vehicle] then
        seenVehicles[vehicle] = true
        for partIndex = 0, vehicle:getPartCount() - 1 do
            local part = vehicle:getPartByIndex(partIndex)
            if part:getItemContainer() and vehicle:canAccessContainer(partIndex, playerObj) then
                indexContainer(ctx, part:getItemContainer())
                if indexShouldStop(ctx) then
                    return
                end
            end
        end
    end
end

-- 一次掃描建出「玩家此刻搆得到的所有物品」索引：id → { item, kind, container／worldObj+square }。
-- 舊版是逐一 id 呼叫 findAccessibleItem，每次都重掃 9 格與其中每個容器（且每個容器要走訪兩次，
-- 因為先呼叫 getItemWithID 再呼叫涵蓋它的 getItemWithIDRecursiv）——批量刪 90 件就等於把同一份
-- 掃描做 90 遍，全部擠在 OnClientCommand 的同一次同步回呼裡。改成建一次索引後成本是 O(掃描 + N)。
-- 安全檢查（保險屋／阻隔／載具可存取）改為每格做一次，語意不變。
-- wantedIds（選填）：只需要這些 id 時，全部到齊即可停止掃描，其餘容器連碰都不碰。
-- 走訪件數另有硬上限（INDEX_VISIT_LIMIT，見 indexShouldStop）：找不齊時也不會無限翻下去，
-- 觸頂即回傳當下的部分索引
function Cleaner.buildAccessibleIndex(playerObj, range, wantedIds)
    local ctx = { index = {}, found = {}, wanted = nil, remaining = 0, visited = 0 }
    if not playerObj then
        return ctx.index
    end
    if wantedIds then
        local wanted = {}
        local count = 0
        for _, id in ipairs(wantedIds) do
            if not wanted[id] then
                wanted[id] = true
                count = count + 1
            end
        end
        ctx.wanted = wanted
        ctx.remaining = count
    end

    -- 玩家自己的背包最先登錄：優先權與舊版「先查自己身上」一致，也讓「刪自己背包裡的東西」
    -- 這個最常見的情形在這裡就收工，完全不必碰世界
    indexContainer(ctx, playerObj:getInventory())
    if indexShouldStop(ctx) then
        return finishIndex(ctx)
    end

    range = range or 1
    local px = math.floor(playerObj:getX())
    local py = math.floor(playerObj:getY())
    local pz = math.floor(playerObj:getZ())
    local playerSquare = playerObj:getCurrentSquare()
    local seenVehicles = {}
    for y = py - range, py + range do
        for x = px - range, px + range do
            if Cleaner.chebyshevDistance(px, py, x, y) <= range then
                local square = getCell():getGridSquare(x, y, pz)
                if square and Cleaner.squareAccessible(square, playerObj, playerSquare) then
                    indexSquare(ctx, square, playerObj, seenVehicles)
                    if indexShouldStop(ctx) then
                        return finishIndex(ctx)
                    end
                end
            end
        end
    end
    return finishIndex(ctx)
end

function Cleaner.removeFloorItem(item, worldObj, square)
    if not item or not worldObj or not square then
        return false
    end
    -- 完整 lifecycle cleanup（ISTransferAction.lua:131-159）：清 animal zone 的 foodOnGround 引用
    -- （AnimalData.java:761 仍會用到，否則留 stale reference）
    DesignationZoneAnimal.removeItemFromGround(worldObj)
    -- Radio 在地板上另有獨立的 IsoRadio special object，需一併移除避免 orphan world object
    if instanceof(item, "Radio") then
        local objects = square:getObjects()
        for i = 0, objects:size() - 1 do
            local tObj = objects:get(i)
            if instanceof(tObj, "IsoRadio") and tObj:getModData().RadioItemID == item:getID() then
                square:transmitRemoveItemFromSquare(tObj)
                square:RecalcProperties()
                square:RecalcAllWithNeighbours(true)
                break
            end
        end
    end
    -- ISTransferAction.lua:156-159。第二個回傳值＝引擎確實從這格移除（清理獎勵只算這種）：
    -- -1 是物件不在 square.objects（IsoGridSquare.java:5933-5935）。方法本體拋的 Java 例外被 Kahlua 記進
    -- log、不推回傳值，這裡拿到 nil（MethodCaller.java:34-44）；參數轉換失敗才變成 Lua error 往上拋
    -- （LuaJavaInvoker.java:131-150）。
    -- 第一個回傳值照舊恆為 true：不在格子上的孤兒也要照常清掉，否則自動清理每輪重排同一件
    local index = square:transmitRemoveItemFromSquare(worldObj)
    square:removeWorldObject(worldObj)
    item:setWorldItem(nil)
    return true, type(index) == "number" and index >= 0
end

-- sendRemoveItemFromContainer 只同步三類容器（GameServer.java:2445-2461）：玩家背包（getCharacter
-- 遞迴涵蓋背包內袋）、家具容器（getParent）、地板袋（getWorldItem）。世界容器內的巢狀袋三者皆否，
-- server 刪了不發封包 → 所有 client 看到幽靈物品。故 MP 下對不可同步容器 fail-closed。
function Cleaner.isSyncableContainer(container)
    if not container then
        return false
    end
    return container:getCharacter() ~= nil
        or container:getParent() ~= nil
        or container:getWorldItem() ~= nil
end

function Cleaner.removeContainerItem(item, container)
    if not item or not container then
        return false
    end
    if isServer() and not Cleaner.isSyncableContainer(container) then
        return false
    end
    -- ItemContainer.java:2070-2093; ClientCommands.lua:184-186
    container:DoRemoveItem(item)
    if isServer() then
        sendRemoveItemFromContainer(container, item)
    end

    -- DoRemoveItem 只動 items 清單，原版每條「把東西拿出容器」的路徑都另外補這兩件事：

    -- ① hasBeenLooted：物資重生的條件是 explored **且** hasBeenLooted（LootRespawn.java:138），
    -- 而這面旗只由玩家搬運（ISInventoryTransferAction.lua:656）與客戶端刪除封包
    -- （RemoveInventoryItemFromContainerPacket.java:115）設起。少了它，被本 MOD 刪空的貨架
    -- 永遠等不到重生——玩家得放一件進去再拿出來，用一次真實搬運才解鎖。
    container:setHasBeenLooted(true)

    -- ② overlay sprite：貨架「滿的／空的」外觀是 IsoObject 的 overlay 貼圖，只有
    -- ItemPicker.updateOverlaySprite 會依容器件數重算（ContainerOverlays.java:139-178）。
    -- 不補這一刀會**永久固化**成「架上滿滿、打開全空」：chunk 重載時空容器被跳過不重算
    -- （LoadGridsquarePerformanceWorkaround.java:73-75），且 overlay 名稱會寫進存檔
    -- （IsoObject.java:1489-1496）。條件與原版一致（只在本來就有 overlay 時重算），
    -- server 端呼叫會自動廣播給附近客戶端（IsoObject.java:4916-4919），無須自建封包。
    local parent = container:getParent()
    if parent and parent:getOverlaySprite() then
        ItemPicker.updateOverlaySprite(parent)
    end
    return true
end
