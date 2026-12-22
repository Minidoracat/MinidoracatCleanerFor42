if isClient() then return end

require "MinidoracatCleaner_Core"

local Cleaner = MinidoracatCleaner
local C = Cleaner.CONSTANTS

-- 農場治理：以「一座農場」（一組相連的動物圈地，getAllDZones 的連通元件）為單位，
-- 管圈養動物的兩個獨立門檻。
--
--   清除門檻 MaxZoneAnimalsPerGroup（＋ AnimalZoneLimitOverrides 逐群組覆寫）：
--     現存超過就 remove 多出來的，每 AnimalScanIntervalSeconds 真實秒一輪。它治的現象在
--     真實時間軸上：已載入動物每 tick 全量更新（IsoPlayer.java:3946-3949
--     硬編碼 FULL；正式服 67 人峰值實測 IsoAnimal.updateLOS 佔主執行緒 41.7%，JavaPatch
--     W18 立案證據），反應延遲要是秒級。
--   繁殖上限 MaxRanchBreedingPerGroup（可逐群組覆寫 RanchBreedingOverrides；覆寫 0＝該群組不抑制）：
--     未進入老年的現存＋未出生超過就取消最新的懷孕／受精蛋，一隻現有牲畜都不動（老年不計入
--     的理由見 suppressGroup）。掛 EveryTenMinutes
--     遊戲事件（GameTime.java:636-650，每遊戲小時 6 次；預設 DayLength 下約 37.5 真實秒）
--     ——抑制的節拍由「生物時鐘」決定：pregnantTime/fertilizedTime 走遊戲時間，DayLength
--     調快時遊戲事件自動跟著收緊。
--   載入時立刻處理（probeZones／serveHot）：上面兩個時鐘都假設牧場一直載入著。短暫載入的
--     牧場一次可能只停十幾秒，一輪都等不到，而重新載入的補算會讓整群一次懷孕（見下）。
--     所以牧場一載入就優先抑制、超過 2 倍的先清，之後 WATCH_MS 內以每 RECHECK_MS 再看一次為目標。
--     一般超標（未滿 2 倍）仍只由清除時鐘走兩段式警告。
--
-- 為什麼清除以農場為單位、集中在這裡（設計評審 A2 裁決；A1「scanner 內建 union-find」
-- 每輪約 35 倍成本且要在 Lua 複製引擎連通語意——getZone 是「全域清單第一個命中者勝」
-- （DesignationZoneAnimal.java:316-325），相鄰關係甚至不對稱，union-find 強制對稱是
-- 引擎不保證的語意）：
--   ① 農場是實體：一座可能橫跨兩位玩家的掃描半徑、也可能沒人在附近。vanilla 的受孕
--      本來就以連通圈地為範圍（findFemaleToInseminate 走 getConnectedDZone()，
--      AnimalData.java:1340）。
--   ② **同 tick 走訪＝天然 recount**：每輪對元件重新讀取成員清單（新鮮）、當場計數、
--      當場移除（≤ 共用預算），超額未清完就再走一次同一元件。
--      完全沒有跨 tick 候選持有（跨 tick 只記「哪座農場要再看」）——大農場走訪貴，但持有候選
--      會在另一半農場卸載後刪到低於上限；成本改用 REST_RATIO 攤平。
--      scanner 那套 removalQueue／removed 旗標／unprovable
--      機制在這裡都不需要，也沒有「圈地被玩家瞬間建拆讓佇列過期」的問題。
--   ③ 圈養歸屬來自 zone.animals（引擎維護，addAnimal/removeAnimal），不讀座標——
--      不需要 NaN 座標的 scope 重驗；NaN 只在「能不能安全 remove」時查一次。
--
-- 範圍是「已載入的圈養動物」：zone.animals 只含已載入動物（IsoAnimal.removeFromWorld
-- 在 :1226-1227 呼叫 dZone.removeAnimal）。未載入期間不更新，重新載入時
-- updateStatsAway(hoursAway) 一次追趕（老化、受孕、孕期都往前推，IsoAnimal.java:1674-1705；
-- 原版不設上限，正式服 JavaPatch 截在 168 遊戲小時且分幀補），Lua 插不進去。生產不在補算裡，
-- 要等一般 update（AnimalData.checkPregnancy），所以每次載入把懷孕全取消，下次補算最多加
-- 離線那段孕期；離線比孕期長時補算完就到期，只有清除門檻救得了——兩個門檻並存的理由。
--
-- 圈地外的雞舍不屬於任何農場（IsoHutch 建立時查 getZoneF，沒圈地就不歸任何圈地，
-- IsoHutch.java:98-101）→ 不受這裡任何門檻約束＝完整保護。那裡也不會受孕（受孕要求
-- 公獸的 connectedDZone 非空，而 checkZone 對圈地外的動物會清空它，IsoAnimal.java:616-619）。
-- 已知殘留：母雞在圈地內受精後走到圈地外雞舍產的蛋，這裡看不到（HutchManager.hutchList
-- 是 private 無 getter，Lua 無法列舉圈地外雞舍）。

-- ===== 節流常數 =====

-- 兩個時鐘與優先處理各自每 tick 最多走訪幾個圈地元件。走訪成本主要是 1× getAllDZones 遞迴（內部對每個邊界格
-- 做一次 getZone，線性掃全域圈地清單，DesignationZoneAnimal.java:58-110, 316-325）＋
-- 元件內動物/雞舍/地面蛋的線性讀取。這是校準旋鈕
local COMPONENTS_PER_TICK = 4
-- 抑制側：單一 tick 最多改幾顆**地面**蛋（每顆發一個 ItemStats 封包）。懷孕與巢箱蛋只改伺服器
-- 欄位、不發封包，不限額：限額會讓超標牧場每次路過只取消這麼多、其餘照生（2026-12-22 正式服
-- 一座農場因此長到 8,461 隻）
local GROUND_EGGS_PER_TICK = 12
-- 走訪成本與農場動物數成正比（實測 8,000 隻約 37 毫秒）。治理花了 t 毫秒，之後就歇
-- t×REST_RATIO 毫秒＝最多占主執行緒 1/(1+REST_RATIO)；一般農場不到 1 毫秒，不會歇到
local REST_RATIO = 4
-- 這個 tick 已花掉這麼多毫秒，優先處理就不再接下一座（避免兩座大農場擠在同一 tick）
local TICK_WORK_MS = 10
-- 載入偵測：沒有 Lua 事件可掛，分幾個 tick 看完全部圈地一圈
local PROBE_ROUND_TICKS = 8
-- 一圈之間多出至少一倍再加這麼多隻，也當成剛載入（大圈地可能先只載入一角）
local PROBE_JUMP = 20
-- 載入後持續複查多久、隔多久一次。JavaPatch 等相連圈地都載入（最長 10 秒）才分幀補算，
-- 新的懷孕會在第一次處理之後才冒出來，動物數不變也要再看
local WATCH_MS = 30000
local RECHECK_MS = 1000
-- 清除側的每 tick remove 上限**不在這裡**：與 scanner 共用同一份 tick 預算
-- （C.ANIMALS_PER_TICK，由 scanner 的 OnTick 建立並在呼叫 Cleaner.ranchTick 時傳入）。
-- 三個來源（per-player 散養、全服兜底、農場清除）若各自 3/tick，實際就是 9/tick，
-- 直接推翻 2026-08-23 活鎖事故後的降壓——約束在「每 frame 的 remove 密度」。

-- ===== 狀態 =====

-- 本 tick 的上限與群組清單（ranchTick 開頭填；都是 Core 的快取表，只讀）
local limits = {}
-- 本 tick 還能改幾顆地面蛋
local groundEggBudget = 0
-- 這個時刻之前不走訪（見 REST_RATIO）
local restUntil = 0
-- 載入偵測的游標，以及上一圈／這一圈看到的隻數（圈地還沒完整載入時記成負數）
local probeCursor = 0
local probed = {}
local probedNext = {}
-- 要優先處理的農場：[圈地 id] = { zone, due, expires }。只記哪座、何時，不記動物
local hot = {}
-- 優先處理與兩個時鐘輪流先做，誰都不能長期吃光共用的移除額度
local hotFirst = false
-- 抑制：EveryTenMinutes 設 armed，OnTick 分批消化（跨 tick 游標）
local suppressArmed = false
local suppressCursor = 0
local suppressVisited = {}
-- 清除：每 AnimalScanIntervalSeconds 開一輪，分批消化
local cullActive = false
local cullRound = 0
local cullCursor = 0
local cullVisited = {}
local lastCullAt = 0
-- 清除的兩段式警告（首輪只警告、下一輪仍超標才動手；emergency 直接動手）。
-- 值＝{ round＝警告的那一輪, limit＝警告時的上限 }；清到上限就撤銷，之後又超標要重新警告。
-- key = "ranch:<元件最小圈地id>|<group>"——圈地 id 是引擎持久的，成員不變則 key 不變；
-- 玩家合併/拆分農場時 key 改變＝警告週期重來，語意正確
local ranchWarned = {}
-- 「超標但一隻都刪不了」的診斷只記一次（edge-triggered）；NaN 診斷也用它節流成每輪一次
local protectedOverLogged = {}
-- nestbox 走訪失敗只記一次（getNestBox 系列在原版 Lua 零用例，Kahlua 的 number→
-- HashMap<Integer> key 轉換沒有 vanilla 背書；真的不通就整條 hutch 蛋路徑失效）
local nestboxFailLogged = false

-- 一胎的最大隻數。**必須按上限預留而不是每隻懷孕算 1**：分娩直接建立
-- Rand.Next(minBaby, maxBaby + 1) 隻並逐隻 addBaby()（AnimalData.java:191-202），
-- 而 rat 是 2-10、pig 5-10、mouse 5-9、rabbit 3-7。算 1 的話「判定當下剛好等於上限」
-- 的農場生完就直接暴衝。代價是偏保守，這個方向是對的。
local function litterSize(animal)
    local definition = AnimalDefinitions.getDef(animal:getAnimalType())
    if not definition or not definition.getMaxBaby then
        return 1
    end
    local maxBaby = tonumber(definition:getMaxBaby()) or 1
    if maxBaby < 1 then
        return 1
    end
    return maxBaby
end

-- 蛋 → 群組。用 getAnimalHatch()（Food.java:2378-2380，存的是 animalType）反查 def 的
-- group，而不是 getAnimalHatchBreed()：breed 是品種名，跨 MOD 有撞名風險
local function eggGroup(egg)
    if not egg.getAnimalHatch then
        return nil
    end
    local animalType = egg:getAnimalHatch()
    if not animalType or animalType == "" then
        return nil
    end
    local definition = AnimalDefinitions.getDef(animalType)
    local group = definition and definition:getGroup()
    if not group or group == "" then
        return nil
    end
    return string.lower(tostring(group))
end

-- 把一顆受精蛋改回未受精。
-- **兩個欄位必須成對清零**：checkEggHatch 開頭就 `if (!isFertilized()) return false`
-- （Food.java:264-265）；留著非零的 fertilizedTime 會在 tooltip 顯示殘留孵化進度
-- （Food.java:1532）。地面蛋另外要發 ItemStats：兩個 setter 都只改欄位、不發封包，
-- vanilla 自己變更孵化進度後走 syncItemFieldForWorldItem（Food.java:279）——那是
-- private，Lua 呼不到，對等的公開入口是 sendItemStats（LuaManager.java:4340-4348）。
local function unfertilizeEgg(egg, isOnGround)
    egg:setFertilized(false)
    egg:setFertilizedTime(0)
    if isOnGround and sendItemStats then
        sendItemStats(egg)
    end
end

-- 取消一隻母獸的懷孕／受精。
-- **`fertilizedTime` 一定要一起清零**，這是 Ranch Hand（workshop 3696510155）踩死的
-- 地方：canBePregnant() 對蛋生動物要求 `fertilizedTime == 0 && !fertilized`
-- （AnimalData.java:1309,1313），而 checkFertilizedTime() 只在 fertilized 為真時遞增、
-- 要等 fertilizedTime > fertilizedTimeMax 才把兩者一起清零（:621-630）。只關 boolean
-- 的話計時器永遠停在某個 ≤ max 的值、自癒分支永不觸發，母禽**永久不孕**且跨存檔
-- （IsoAnimal.save/load 會存 fertilizedTime，:1347-1348,1460-1461）。
local function cancelPregnancy(data)
    data:setPregnant(false)
    data:setPregnancyTime(0)
    data:setFertilized(false)
    data:setFertilizedTime(0)
end

-- ===== 一次走訪：整個元件所有群組的計數與候選 =====
--
-- caller 已付過唯一一次 getAllDZones（元件成員清單）；這裡**逐成員讀 per-zone getter**：
-- zone:getAnimalsInZone()/getHutchs()/getFoodOnGround()（42.22.2 DesignationZoneAnimal.java:395/:431/:474）。
-- 刻意不用 getAnimalsConnected()/getHutchsConnected()/getFoodOnGroundConnected()——那三個
-- 各自內部再跑一次 getAllDZones 遞迴（:437/:465/:480），一個元件就付 4 次；contains 去重
-- 還是 O(A²)（:443）。改逐成員讀＋Lua seen-set 去重＝1 次遞迴、O(A)。
--
-- **getHutchs/getFoodOnGround 回的是引擎內部清單的直接參照，只能讀、絕不能改**（getAnimalsConnected
-- 之所以安全 addAll 是因為它回新 ArrayList；這裡沒有那層複製）。
--
-- 圈地動物：42.22 把 getAnimals()（回內部 ArrayList）改名 getAnimalsInZone()，回 HashSet 複本、
-- 沒有 get(i)（:395-396；42.21.0 同行是 ArrayList getAnimals()）。兩版都只當 addAll 的引數，
-- 收進 ArrayList 再用索引走——versionMin 仍是 42.20.2，所以留舊名當退路。
--
-- 雞舍內動物的橋接：getAnimalInside() 回 HashMap（public class，方法可呼叫），但
-- values() 回傳 package-private 的 HashMap$Values——**只能當引數、不能當 receiver**
-- （Kahlua 按 runtime class 暴露方法）。所以先建 ArrayList.new()（vanilla Lua 大量用例，
-- 如 ISItemSlot.lua:414）再 addAll(values())，receiver 都是 public 的 ArrayList。
--
-- 每個群組的 bucket：
--   live       全部現存（含 hutch 內、含保護個體）——農場人口；減掉 old 就是繁殖上限的基數
--   old        live 裡已進入老年的隻數（IsoAnimal.isGeriatric）——不佔繁殖名額，見 suppressGroup
--   cullCount  可治理現存（排除保護個體；含 hutch 內的未保護個體）——清除門檻的基數，
--              與散養側「protected 不計入 count」同語意
--   removable  清除候選，依優先序分三份 { 老年, 幼體, 其他 }，各依走訪序、只留一個 tick
--              用得到的隻數（C.ANIMALS_PER_TICK）；總數在 removableCount。老年優先：不能再
--              懷孕、幾週到幾個月內老死，刪牠損失最小，也讓新生幼體留下來接班（幼體優先時，
--              停在上限的牧場每胎都被刪光、整群年紀相近就斷代，2026-10-11 使用者裁定）。
--              只有站在世界上的未保護個體：hutch **內**的已被 removeFromWorld
--              （IsoAnimal.java:1226-1227），直接 remove 會留下 hutch.animalInside 的殘留參照
--   nanSkipped 座標 NaN：不可安全移除（活鎖事故教訓），但仍計入現存數
--   pregnancies/eggs/unborn  抑制側候選與計數（排序鍵：越小＝越晚受孕，優先取消）
local function collectComponent(component)
    local groups = {}
    local function bucketFor(group)
        local bucket = groups[group]
        if not bucket then
            bucket = {
                live = 0,
                old = 0,
                cullCount = 0,
                unborn = 0,
                nanSkipped = 0,
                removable = { {}, {}, {} },
                removableCount = 0,
                pregnancies = {},
                eggs = {},
            }
            groups[group] = bucket
        end
        return bucket
    end

    -- 邊界上的圈地可能把同一個 hutch／地面物件登記進兩個成員的清單（zone.check 掃自己
    -- 範圍內的格子，DesignationZoneAnimal.java:222）；動物的 dZone 唯一（setDZone 會先從
    -- 舊圈地移除，IsoAnimal.java:2842-2850）但防禦性一起去重
    local seen = {}

    local function tallyAnimal(animal, insideHutch)
        if not animal or seen[animal] then
            return
        end
        seen[animal] = true
        -- 掛鉤（屠宰架）上的不算農場人口：與 getAnimalsConnected 的過濾一致（:443）
        if animal:isOnHook() then
            return
        end
        local group = Cleaner.getAnimalGroup(animal)
        if not group then
            return
        end
        local bucket = bucketFor(group)
        bucket.live = bucket.live + 1
        -- 老年：遊戲動物資訊顯示「老年」用的同一個判定（IsoAnimal.java:1977-1984、2025-2027）
        local old = animal:isGeriatric() == true
        if old then
            bucket.old = bucket.old + 1
        end
        if not Cleaner.isProtectedAnimal(animal) then
            bucket.cullCount = bucket.cullCount + 1
            if not insideHutch then
                local ax = animal:getX()
                local ay = animal:getY()
                local az = animal:getZ()
                -- 三軸都要查：只擋 x/y 會漏掉「只有 z 壞掉」的個體
                if ax ~= ax or ay ~= ay or az ~= az then
                    bucket.nanSkipped = bucket.nanSkipped + 1
                else
                    bucket.removableCount = bucket.removableCount + 1
                    local list = bucket.removable[old and 1 or animal:isBaby() and 2 or 3]
                    if #list < C.ANIMALS_PER_TICK then
                        list[#list + 1] = animal
                    end
                end
            end
        end
        local data = animal:getData()
        if data and data:isPregnant() then
            local size = litterSize(animal)
            bucket.unborn = bucket.unborn + size
            bucket.pregnancies[#bucket.pregnancies + 1] = {
                data = data,
                size = size,
                -- 懷孕越久＝越接近分娩，保留它、先取消剛懷上的
                order = tonumber(data:getPregnancyTime()) or 0,
            }
        end
    end

    local function tallyEgg(egg, isOnGround)
        if not egg or seen[egg] then
            return
        end
        seen[egg] = true
        -- 先問「方法存在嗎」：Kahlua 對 Java 物件缺 key 回 nil 不拋例外
        if not egg.isFertilized or not egg:isFertilized() then
            return
        end
        local group = eggGroup(egg)
        if not group then
            return
        end
        local bucket = bucketFor(group)
        bucket.unborn = bucket.unborn + 1
        bucket.eggs[#bucket.eggs + 1] = {
            egg = egg,
            ground = isOnGround,
            order = tonumber(egg:getFertilizedTime()) or 0,
        }
    end

    for m = 0, component:size() - 1 do
        local member = component:get(m)
        if member then
            local getAnimals = member.getAnimalsInZone or member.getAnimals
            local animals = ArrayList.new()
            animals:addAll(getAnimals(member))
            for i = 0, animals:size() - 1 do
                tallyAnimal(animals:get(i), false)
            end

            local hutches = member:getHutchs()
            if hutches then
                for i = 0, hutches:size() - 1 do
                    local hutch = hutches:get(i)
                    if hutch and not seen[hutch] then
                        seen[hutch] = true
                        -- 雞舍內動物：live/cullCount 計入（是農場人口），不進 removable
                        local inside = hutch:getAnimalInside()
                        if inside and inside:size() > 0 then
                            local bridge = ArrayList.new()
                            bridge:addAll(inside:values())
                            for j = 0, bridge:size() - 1 do
                                tallyAnimal(bridge:get(j), true)
                            end
                        end
                        -- 巢箱蛋。原版 Lua 對 getNestBox/getEggsNb/getEgg 零用例
                        -- （Ranch Hand 首創），整段 pcall：不通就只少涵蓋 hutch 蛋。
                        -- 索引跑 0..getMaxNestBox() **含**上界（vanilla 初始化
                        -- maxNestBox+1 個，IsoHutch.java:117-119）
                        local ok = pcall(function()
                            local maxNest = hutch:getMaxNestBox()
                            for j = 0, maxNest do
                                local nest = hutch:getNestBox(j)
                                if nest then
                                    local eggCount = nest:getEggsNb()
                                    for k = 0, eggCount - 1 do
                                        tallyEgg(nest:getEgg(k), false)
                                    end
                                end
                            end
                        end)
                        if not ok and not nestboxFailLogged then
                            nestboxFailLogged = true
                            Cleaner.log("animal_nestbox_unreadable", "system",
                                member:getX(), member:getY(), member:getZ(),
                                "hutch_eggs_skipped")
                        end
                    end
                end
            end

            -- 圈地地面上的受精蛋。背包／容器／動物拖車裡的蛋照樣會孵化
            -- （Food.checkEggHatch，Food.java:282-300）但不屬於任何圈地——刻意不涵蓋
            local ground = member:getFoodOnGround()
            if ground then
                for i = 0, ground:size() - 1 do
                    local worldObj = ground:get(i)
                    if worldObj and not seen[worldObj] then
                        seen[worldObj] = true
                        tallyEgg(worldObj:getItem(), true)
                    end
                end
            end
        end
    end

    return groups
end

-- 元件的穩定識別：成員圈地的最小 id（引擎持久；游標序跨輪不穩定，不能當 warned key）
local function componentKey(component, fallbackZone)
    local minId = nil
    if component then
        for i = 0, component:size() - 1 do
            local member = component:get(i)
            local id = member and member:getId()
            if id ~= nil and (minId == nil or id < minId) then
                minId = id
            end
        end
    end
    if minId == nil and fallbackZone then
        minId = fallbackZone:getId()
    end
    return tostring(minId or "?")
end

-- ===== 抑制（繁殖上限）=====

-- 回傳還有沒有該取消、但這個 tick 封包額度不夠的地面蛋
local function suppressGroup(instance, group, bucket, limit)
    -- 老年不佔繁殖名額：老年母獸不能再懷孕（AnimalData.canBePregnant，AnimalData.java:1297-1298），
    -- 老年個體每小時扣血、不再回血（:383-386），幾週到幾個月內老死。算進名額的話，牧場停在
    -- 上限時新的懷孕全被取消，要等老年老死、騰出一整胎的名額才准懷孕；整群年紀相近時母獸
    -- 那時也都老了，牧場就斷代（2026-10-11 使用者裁定）。
    -- 代價：牧場會暫時多出 old 隻；要硬上限就同時設清除門檻（它先刪老年）
    local breeding = bucket.live - bucket.old
    local overage = breeding + bucket.unborn - limit
    if overage <= 0 then
        return false
    end

    -- 現存已達上限時全部都要取消，順序無關（幾千胎的排序不便宜）。
    -- 一律 sortSafe（Kahlua 的 table.sort 是遞迴 quicksort，接近排序的輸入會 stack overflow）
    if breeding < limit then
        Cleaner.sortSafe(bucket.eggs, function(a, b) return a.order < b.order end)
        Cleaner.sortSafe(bucket.pregnancies, function(a, b) return a.order < b.order end)
    end

    local eggsPending = false
    local cancelledEggs = 0
    local cancelledPregnancies = 0

    -- 先取消蛋：一顆蛋只抵 1 隻，粒度比懷孕細（懷孕要整胎取消），能更精準地收到上限
    for _, entry in ipairs(bucket.eggs) do
        if overage <= 0 then
            break
        end
        -- 輪不到的地面蛋名額照扣：下一次就輪到它，不能改拿本來保得住的懷孕來抵
        overage = overage - 1
        if entry.ground and groundEggBudget <= 0 then
            eggsPending = true
        else
            if entry.ground then
                groundEggBudget = groundEggBudget - 1
            end
            unfertilizeEgg(entry.egg, entry.ground)
            cancelledEggs = cancelledEggs + 1
        end
    end

    for _, entry in ipairs(bucket.pregnancies) do
        if overage <= 0 then
            break
        end
        cancelPregnancy(entry.data)
        overage = overage - entry.size
        cancelledPregnancies = cancelledPregnancies + 1
    end

    if cancelledEggs + cancelledPregnancies > 0 then
        Cleaner.log(
            "animal_breed_suppress",
            "system",
            instance:getX(),
            instance:getY(),
            instance:getZ(),
            "group=" .. Cleaner.sanitize(group)
                .. " live=" .. bucket.live
                .. " old=" .. bucket.old
                .. " unborn=" .. bucket.unborn
                .. " limit=" .. limit
                .. " eggs=" .. cancelledEggs
                .. " pregnancies=" .. cancelledPregnancies
        )
    end
    return eggsPending
end

local function finishSuppressRound()
    suppressCursor = 0
    suppressVisited = {}
end

-- ===== 清除（農場清除門檻）=====

-- 本輪實際評估過的 key。一輪走完時，不在集合裡的警告/診斷記錄一律回收——群組整組消失
-- 或上限被改成 0 時，殘留記錄會讓農場之後重新住滿時**跳過警告直接清理**
-- （「恢復同 key 不可沿用過期記錄」，scanner 的 warned 生命週期同一條規則）
local cullSeenKeys = {}

local function finishCullRound()
    cullActive = false
    cullCursor = 0
    cullVisited = {}
    local stale = {}
    for key in pairs(ranchWarned) do
        if not cullSeenKeys[key] then
            stale[#stale + 1] = key
        end
    end
    for _, key in ipairs(stale) do
        ranchWarned[key] = nil
    end
    stale = {}
    for key in pairs(protectedOverLogged) do
        if not cullSeenKeys[key] then
            stale[#stale + 1] = key
        end
    end
    for _, key in ipairs(stale) do
        protectedOverLogged[key] = nil
    end
    cullSeenKeys = {}
end

-- 兩段式警告：首輪只廣播給農場錨點附近的玩家（農場可能離所有人很遠，沒人在附近就只留
-- log），下一輪仍超標才動手；emergency（超過 2 倍）直接動手。比對輪次而不是「有沒有警告過」：
-- 同一座農場的別種動物還沒清完時，同一輪會走訪好幾次，不能剛警告完下一 tick 就動手。
-- 舊上限的警告不算新上限的預告（散養側 warnBucket 同一條規則）
local function warnRanch(key, instance, group, count, limit)
    local first = ranchWarned[key]
    if first and first.limit == limit then
        return first.round ~= cullRound
    end
    ranchWarned[key] = { round = cullRound, limit = limit }
    Cleaner.warnNearby("animals", instance:getX(), instance:getY(), instance:getZ(),
        group, "zone", count, limit)
    Cleaner.log(
        "warn",
        "system",
        instance:getX(),
        instance:getY(),
        instance:getZ(),
        "kind=animals group=" .. Cleaner.sanitize(group) .. " scope=zone"
            .. " count=" .. tostring(count) .. " limit=" .. tostring(limit)
    )
    return false
end

-- 清除一個群組。clockRound＝清除時鐘的正式輪；否則是載入／續查，只碰 emergency，不發警告。
-- 回傳 (本 tick 用掉的 remove 次數, 是否還有超額且還有候選, 是否 emergency)
local function cullGroup(instance, key, group, bucket, limit, budget, clockRound)
    local excess = bucket.cullCount - limit
    local emergency = bucket.cullCount > C.ANIMAL_EMERGENCY_MULTIPLIER * limit
    if not emergency then
        if not clockRound then
            return 0, false, false
        end
        if excess <= 0 then
            ranchWarned[key] = nil
            protectedOverLogged[key] = nil
            return 0, false, false
        end
        if not warnRanch(key, instance, group, bucket.cullCount, limit) then
            return 0, false, false
        end
    end

    local removed = 0
    for _, list in ipairs(bucket.removable) do
        for _, animal in ipairs(list) do
            if excess <= 0 or removed >= budget then
                break
            end
            -- IsoAnimal.java:3383-3405；server 端 remove 自動 MP 同步
            animal:remove()
            removed = removed + 1
            excess = excess - 1
        end
    end
    if excess <= 0 then
        ranchWarned[key] = nil
    end

    -- 這個 key 不進 cullSeenKeys，所以每個清除輪結束就會忘掉、下一輪再記一次
    if bucket.nanSkipped > 0 and not protectedOverLogged[key .. "|nan"] then
        protectedOverLogged[key .. "|nan"] = true
        Cleaner.log("animal_nan", "system",
            instance:getX(), instance:getY(), instance:getZ(),
            "group=" .. Cleaner.sanitize(group) .. " skipped=" .. bucket.nanSkipped)
    end

    if removed > 0 then
        Cleaner.log(
            "animal_clean",
            "system",
            instance:getX(),
            instance:getY(),
            instance:getZ(),
            "group=" .. Cleaner.sanitize(group)
                .. " removed=" .. removed
                .. " wild=0"
                .. " zoned=" .. removed
                .. " scope=zone"
        )
        Cleaner.notifyCleaned("animals", group, removed,
            instance:getX(), instance:getY(), instance:getZ(), "zone", bucket.live - removed)
    elseif bucket.removableCount == 0 then
        -- 超標但一隻都刪不了（全是保護個體／NaN／hutch 內）。edge-triggered 記一次
        if not protectedOverLogged[key] then
            protectedOverLogged[key] = true
            Cleaner.log(
                "animal_protected_over",
                "system",
                instance:getX(),
                instance:getY(),
                instance:getZ(),
                "group=" .. Cleaner.sanitize(group)
                    .. " count=0 zoneCount=" .. bucket.cullCount
                    .. " protected=" .. (bucket.live - bucket.cullCount)
            )
        end
    end

    return removed, excess > 0 and removed < bucket.removableCount, emergency
end

-- ===== 處理一座農場 =====

-- 走訪一次、當場做完：先抑制（下一次生產前要攔到），再清除。cull："clock"＝正式清除輪、
-- "hot"＝載入／續查、nil＝不清。budget 是**跨模組共用**的 tick 移除預算（scanner 建立、先扣
-- 自己的，剩餘傳進來；見檔頭節流常數說明）。
-- 回傳 (下一 tick 要優先再走一次, 清除輪要停在這座)
local function governComponent(zone, component, budget, suppress, cull)
    local compKey = cull and componentKey(component, zone)
    local again, stay = false, false
    -- 群組來源是元件內實際存在的動物與蛋（`*` 模式下 allowed 只有 sentinel、沒有群組 key）；
    -- 白名單用在過濾側。逐群組覆寫優先於共用預設；覆寫 0＝該群組不處理
    for group, bucket in pairs(collectComponent(component)) do
        if limits.allowed._allowAll or limits.allowed[group] == true then
            local breedingLimit = limits.breedingOverrides[group] or limits.breeding
            if suppress and breedingLimit > 0
                and suppressGroup(zone, group, bucket, breedingLimit) then
                again = true
            end
            local zoneLimit = limits.zoneOverrides[group] or limits.zone
            if cull and zoneLimit > 0 then
                local key = "ranch:" .. compKey .. "|" .. group
                if cull == "clock" then
                    cullSeenKeys[key] = true
                end
                local removed, unfinished, emergency =
                    cullGroup(zone, key, group, bucket, zoneLimit, budget.removals, cull == "clock")
                budget.removals = budget.removals - removed
                if unfinished then
                    if emergency then again = true else stay = true end
                end
            end
        end
    end
    return again, stay
end

-- ===== 載入時立刻處理 =====

local function heat(zone, now, expires)
    local id = zone:getId()
    local entry = hot[id]
    if not entry then
        hot[id] = { zone = zone, due = now, expires = expires }
        return
    end
    if now < entry.due then entry.due = now end
    if expires > entry.expires then entry.expires = expires end
end

-- 看一部分圈地：從沒動物變有動物、有動物且變成完整載入（補算在那之後才開始）、或一口氣多出
-- 一大批，就優先處理。不看小幅增加：相連圈地之間走動會一直觸發
local function probeZones(zones, now)
    local total = zones:size()
    for _ = 1, math.ceil(total / PROBE_ROUND_TICKS) do
        if probeCursor >= total then
            probeCursor = 0
            probed, probedNext = probedNext, {} -- 刪掉的圈地跟著舊表一起丟
        end
        local zone = zones:get(probeCursor)
        probeCursor = probeCursor + 1
        if zone then
            local id = zone:getId()
            local count = zone:getAnimalsInZone():size()
            local full = count > 0 and zone:isFullyStreamed()
            local last = probed[id] or 0
            if count > 0 and (last == 0 or (full and last < 0)
                or count >= math.abs(last) * 2 + PROBE_JUMP) then
                heat(zone, now, now + WATCH_MS)
            end
            probedNext[id] = full and count or -count
        end
    end
end

-- 到期的農場，等最久的排前面
local function dueFarms(now)
    local due = {}
    for _, entry in pairs(hot) do
        if entry.due <= now then
            due[#due + 1] = entry
        end
    end
    Cleaner.sortSafe(due, function(a, b) return a.due < b.due end)
    return due
end

local function serveHot(entry, zones, now, budget, suppress, cull)
    local id = entry.zone:getId()
    hot[id] = nil
    if not zones:contains(entry.zone) then
        return -- 圈地被玩家刪了
    end
    local component = DesignationZoneAnimal.getAllDZones(nil, entry.zone, nil)
    if not component then
        return
    end
    local again = governComponent(entry.zone, component, budget, suppress, cull and "hot" or nil)
    -- 相連圈地是同一座，剛走過就一起往後排；觀察窗過了的一起丟掉
    for i = 0, component:size() - 1 do
        local otherId = component:get(i):getId()
        local other = hot[otherId]
        if other and other.expires <= now then
            hot[otherId] = nil
        elseif other then
            other.due = now + RECHECK_MS
        end
    end
    if again or now < entry.expires then
        entry.due = again and now or now + RECHECK_MS
        hot[id] = entry
    end
end

local function serveDue(due, zones, now, budget, suppress, cull)
    local served = 0
    for _, entry in ipairs(due) do
        if served >= COMPONENTS_PER_TICK or getTimestampMs() - now >= TICK_WORK_MS then
            break
        end
        -- 同一座的別塊圈地剛走過時，這筆已經被往後排或丟掉
        if entry.due <= now and hot[entry.zone:getId()] == entry then
            serveHot(entry, zones, now, budget, suppress, cull)
            served = served + 1
        end
    end
end

-- ===== 時鐘輪 =====

-- 抑制掃一步（一個 tick 的份）
local function stepSuppression(zones, now, budget)
    local total = zones:size()
    local components = 0

    while suppressCursor < total and components < COMPONENTS_PER_TICK do
        local zone = zones:get(suppressCursor)
        suppressCursor = suppressCursor + 1
        local id = zone and zone:getId()
        if id and not suppressVisited[id] then
            local component = DesignationZoneAnimal.getAllDZones(nil, zone, nil)
            if component then
                for i = 0, component:size() - 1 do
                    local member = component:get(i)
                    if member then
                        suppressVisited[member:getId()] = true
                    end
                end

                components = components + 1
                if governComponent(zone, component, budget, true, nil) then
                    heat(zone, now, now)
                end
            end
        end
    end

    if suppressCursor >= total then
        finishSuppressRound()
    end
end

-- 清除掃一步
local function stepCull(zones, now, budget)
    local total = zones:size()
    local components = 0

    while cullCursor < total and components < COMPONENTS_PER_TICK do
        local zone = zones:get(cullCursor)
        local id = zone and zone:getId()
        if id == nil or cullVisited[id] then
            cullCursor = cullCursor + 1
        else
            local component = DesignationZoneAnimal.getAllDZones(nil, zone, nil)
            if not component or component:size() == 0 then
                cullVisited[id] = true
                cullCursor = cullCursor + 1
            else
                components = components + 1
                local again, stay = governComponent(zone, component, budget, false, "clock")
                if again then
                    -- 超過 2 倍的交給優先處理續清，這一輪繼續看別座，不被一座爆量農場卡住
                    -- （同一座還有一般超標的群組時也一樣，那個群組下一輪再清）
                    heat(zone, now, now)
                elseif stay then
                    -- 一般超標還沒清完（預算用盡）：**不推進游標、不標 visited**，下一 tick
                    -- 從同一個元件重新讀取＋計數（天然 recount，不持有任何跨 tick 候選）
                    return
                end
                for i = 0, component:size() - 1 do
                    local member = component:get(i)
                    if member then
                        cullVisited[member:getId()] = true
                    end
                end
                cullCursor = cullCursor + 1
            end
        end
        if budget.removals <= 0 and cullCursor < total then
            -- 本 tick 的移除預算用完，走訪也先停（下一 tick 續走）；計數型走訪本身
            -- 不受移除預算限制，但沒有預算時繼續走只會累積「確認超標卻動不了手」
            return
        end
    end

    if cullCursor >= total then
        finishCullRound()
    end
end

-- ===== 驅動 =====

local function hasLimit(sharedLimit, overrides)
    if sharedLimit > 0 then
        return true
    end
    for _, value in pairs(overrides) do
        if value > 0 then return true end
    end
    return false
end

local function onEveryTenMinutes()
    if Cleaner.getOption("AnimalCleanupEnabled") == false then
        return
    end
    -- 共用預設或任一逐群組覆寫 > 0 都要武裝
    local breedingLimit = tonumber(Cleaner.getOption("MaxRanchBreedingPerGroup")) or 0
    if hasLimit(breedingLimit, Cleaner.getRanchBreedingOverrides()) then
        suppressArmed = true
    end
end

local function resetSuppress()
    suppressArmed = false
    finishSuppressRound()
end

local function resetCull()
    finishCullRound()
    ranchWarned = {}
    protectedOverLogged = {}
end

-- 全部停用或沒有圈地：進行中的工作與警告都丟掉，重新開啟時從頭來過
local function resetAll()
    resetSuppress()
    resetCull()
    hot = {}
    probeCursor = 0
    probed = {}
    probedNext = {}
end

-- 農場治理的 tick 入口。**由 AnimalScanner 的 OnTick 呼叫**（動物子系統單一進入點），
-- budget.removals 是兩個模組共用的本 tick 移除預算。不自註 OnTick：兩個 Events.OnTick.Add
-- 的執行順序取決於檔案載入順序（字母序），共用預算不能建立在這種隱性依賴上
function Cleaner.ranchTick(budget)
    if Cleaner.getOption("AnimalCleanupEnabled") == false then
        resetAll()
        return
    end

    local zones = DesignationZoneAnimal.getAllZones()
    if not zones or zones:size() == 0 then
        resetAll()
        return
    end

    limits.zone = tonumber(Cleaner.getOption("MaxZoneAnimalsPerGroup")) or 0
    limits.zoneOverrides = Cleaner.getAnimalZoneLimitOverrides()
    limits.breeding = tonumber(Cleaner.getOption("MaxRanchBreedingPerGroup")) or 0
    limits.breedingOverrides = Cleaner.getRanchBreedingOverrides()
    local cull = hasLimit(limits.zone, limits.zoneOverrides)
    local suppress = hasLimit(limits.breeding, limits.breedingOverrides)
    if not cull and not suppress then
        resetAll()
        return
    end

    local now = getTimestampMs()
    probeZones(zones, now)
    if now < restUntil then
        return
    end
    limits.allowed = Cleaner.getAnimalGroupSet()
    groundEggBudget = GROUND_EGGS_PER_TICK
    -- 先選好再跑時鐘：時鐘這個 tick 才交過來的農場剛走過，下一 tick 再續
    local due = dueFarms(now)
    hotFirst = not hotFirst
    if hotFirst then
        serveDue(due, zones, now, budget, suppress, cull)
    end

    -- 清除時鐘：每 AnimalScanIntervalSeconds 真實秒開一輪，沒走完則每 tick 續走
    if cull then
        local interval = (tonumber(Cleaner.getOption("AnimalScanIntervalSeconds"))
            or Cleaner.DEFAULTS.AnimalScanIntervalSeconds) * 1000
        if not cullActive and now - lastCullAt >= interval then
            cullActive = true
            cullRound = cullRound + 1
            lastCullAt = now
        end
        if cullActive then
            stepCull(zones, now, budget)
        end
    else
        resetCull()
    end

    -- 抑制時鐘：EveryTenMinutes 設 armed，這裡分批消化
    if not suppress then
        resetSuppress()
    elseif suppressArmed or suppressCursor ~= 0 then
        if suppressCursor == 0 then
            -- 開始消化：armed 落地成游標走訪
            suppressArmed = false
        end
        stepSuppression(zones, now, budget)
    end

    if not hotFirst then
        serveDue(due, zones, now, budget, suppress, cull)
    end

    local done = getTimestampMs()
    restUntil = done + (done - now) * REST_RATIO
end

Events.EveryTenMinutes.Add(onEveryTenMinutes)
