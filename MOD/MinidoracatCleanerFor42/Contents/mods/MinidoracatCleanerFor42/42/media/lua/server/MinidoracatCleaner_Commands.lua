if isClient() then return end

require "MinidoracatCleaner_Core"

local Cleaner = MinidoracatCleaner

local lastCommandAt = {}

-- limit 預設沿用刪除上限；truncate=true 時超量截斷而非整批拒絕——
-- 刪除類指令要防濫用（超量＝惡意，整批拒），touch 類寧漏尾端也不讓正常大批搬運全數失效
local function normalizeIDs(args, limit, truncate)
    if not args or type(args.ids) ~= "table" then
        return nil
    end
    limit = limit or Cleaner.CONSTANTS.MANUAL_DELETE_LIMIT
    local result = {}
    local seen = {}
    local count = 0
    for _, rawID in pairs(args.ids) do
        count = count + 1
        if count > limit then
            if truncate then
                break
            end
            return nil
        end
        local id = tonumber(rawID)
        if id and id >= 0 and id == math.floor(id) and not seen[id] then
            seen[id] = true
            result[#result + 1] = id
        end
    end
    return result
end

local function deleteItems(playerObj, args)
    if Cleaner.getOption("AllowManualDelete") == false then
        return
    end
    local ids = normalizeIDs(args)
    if not ids or #ids == 0 then
        return
    end

    -- 整批共用一份索引：舊版每個 id 都要重掃一次周遭（9 格 × 其中每個容器全走訪），
    -- 刪 90 件就是同一份掃描跑 90 遍，而且全在伺服器主執行緒同步做完
    local index = Cleaner.buildAccessibleIndex(playerObj, 1, ids)

    -- 清理獎勵（Rewards.lua，只在伺服器載入）：只算地上的安全物品、在那一格躺滿門檻、引擎確實移除的
    local Rewards = Cleaner.Rewards
    local rewarding = Rewards ~= nil and Rewards.enabled()
    local protect = rewarding and Cleaner.getProtectMatcher() or nil
    local now = getTimestampMs()
    local qualified = 0
    local floorRemoved = 0 -- 這批確實從地上移除的件數：有才回報結算
    local unmatured = 0 -- 安全地板物品但還沒躺滿門檻：通知要講原因

    local removedByType = {}
    local removed = 0
    local contained = 0
    for _, id in ipairs(ids) do
        local found = index[id]
        local item = found and found.item
        if item and Cleaner.canManuallyDelete(playerObj, item) then
            -- 刪之前數：紀錄要寫容器裡原本裝了幾件
            local inside = Cleaner.containedCount(item)
            local deleted = false
            if found.kind == "floor" then
                if found.worldObj:getItem() == item and found.worldObj:getSquare() == found.square then
                    -- 資格要在刪之前判定：刪掉後落地物件與格子就拿不到了
                    local safe = rewarding and Cleaner.isSafeFloorCandidate(item, found.worldObj, protect)
                    local eligible = safe and Rewards.matured(id, Rewards.packPos(found.square), now)
                    local gone
                    deleted, gone = Cleaner.removeFloorItem(item, found.worldObj, found.square)
                    if Rewards then
                        Rewards.forget(id)
                    end
                    if gone then
                        floorRemoved = floorRemoved + 1
                        if eligible then
                            qualified = qualified + 1
                        elseif safe then
                            unmatured = unmatured + 1
                        end
                    end
                end
            elseif found.kind == "container" and item:getContainer() == found.container then
                deleted = Cleaner.removeContainerItem(item, found.container)
            end
            if deleted then
                removed = removed + 1
                contained = contained + inside
                local fullType = item:getFullType()
                removedByType[fullType] = (removedByType[fullType] or 0) + 1
            end
        end
    end
    Cleaner.logManualDelete(playerObj, removedByType, removed, contained)

    -- 刪除封包（GameServer.sendRemoveItemFromContainer:2445-2461）只更新客戶端的容器**資料**，
    -- 不會叫物品欄面板重繪；ISInventoryPane 有自己的顯示快取，要等事件才重建。結果是玩家看著
    -- 已刪除的「幽靈物品」還留在貨架上，得丟一件東西進去再拿出來，用一次真實互動逼面板重建。
    -- 廣播給附近玩家而非只給操作者：兩人同時開著同一個貨架時，只刷新操作者會讓另一人
    -- 繼續盯著幽靈物品。以操作者位置為錨點即可涵蓋所有可能開著該容器的人（刪除範圍只有 1 格）。
    -- 走本 MOD 自己的通道而不是原版的 ui/DirtyUI：ServerCommands.OnServerCommand（:201-209）
    -- 對每一則認得的指令都 print 一行到 console.txt，而那正是我們查 MOD 錯誤的地方。
    if removed > 0 then
        Cleaner.refreshNearbyUI(playerObj:getX(), playerObj:getY(), playerObj:getZ())
    end

    -- 結算排在稽核行與 UI 刷新之後、整段 pcall：跨 MOD 呼叫拋錯不能吃掉前兩者
    if not rewarding or floorRemoved == 0 then
        return
    end
    local result = { granted = 0, reason = qualified > 0 and "unknown" or "none" }
    if qualified > 0 then
        local ok, res = pcall(Rewards.settle, playerObj, qualified, now)
        if ok then
            result = res
        else
            Cleaner.log("reward_error", playerObj:getUsername(), playerObj:getX(), playerObj:getY(), playerObj:getZ(),
                "items=" .. qualified .. " error=" .. Cleaner.sanitize(res))
        end
    else
        -- 一件都不合格時，今天本來就發不了（暫停、達上限、沒帳戶）要講那個原因，不講「還沒躺滿」
        local ok, st = pcall(Rewards.status, playerObj, now)
        if not ok then
            Rewards.noteError("status", st)
        elseif type(st) == "table" and st.state ~= "ok" then
            result = { granted = 0, reason = st.state, used = st.used, cap = st.cap }
        end
    end
    -- 只回操作者本人（不走 refreshNearbyUI 的廣播）。沒有 Economy 時玩家無事可做，不回；服主另有進服提醒
    if result.reason == "no_economy" or not Rewards.economy() then
        return
    end
    sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, "rewardResult", {
        removed = floorRemoved, qualified = qualified, unmatured = unmatured,
        granted = result.granted or 0, used = result.used, cap = result.cap,
        reason = result.reason, error = result.error,
    })
end

-- MP 唯一的「最後操作者」蓋章路徑：client 於轉移動作完成後回報物品 ID（見 Client.lua），
-- username 一律取自連線身分（OnClientCommand 第三參數，GameServer.java:2243-2294），
-- 不採 client 聲稱值——無法栽贓他人。但偽造封包能做到「物品一件不動就把可及範圍內
-- 他人的章覆蓋成自己的名字」（洗章）：modData 章可被覆蓋，故下方在覆蓋他人章時
-- 另寫一行聚合 log 當第二份證據——log 檔 client 動不了，洗章洪水會留下連續大量
-- overwritten 記錄、藏不住。範圍受 buildAccessibleIndex 的 1 格＋safehouse／阻隔檢查約束
local function touchItems(playerObj, args)
    if Cleaner.getOption("TouchTraceEnabled") == false then
        return
    end
    local ids = normalizeIDs(args, Cleaner.CONSTANTS.TOUCH_BATCH_LIMIT, true)
    if not ids or #ids == 0 then
        return
    end
    local username = playerObj:getUsername()
    -- 與 stampMove 寫入值同一套消毒（sanitizeName），覆蓋比對與 ack 回推才不會不一致
    local sanitizedName = Cleaner.sanitizeName(username)
    local index = Cleaner.buildAccessibleIndex(playerObj, 1, ids)
    local acknowledged = {}
    local stampedAt = nil
    local overwritten = 0
    for _, id in ipairs(ids) do
        local found = index[id]
        -- 只蓋容器內物品：地板物品的章由丟棄路徑負責（DropStamp），且撿進背包後即屬 container
        if found and found.kind == "container" and found.item then
            local previous = Cleaner.readTouch(found.item)
            if previous and previous ~= sanitizedName then
                overwritten = overwritten + 1
            end
            stampedAt = Cleaner.stampMove(found.item, username) or stampedAt
            acknowledged[#acknowledged + 1] = id
        end
    end
    local square = playerObj:getCurrentSquare()
    local x = square and square:getX() or 0
    local y = square and square:getY() or 0
    local z = square and square:getZ() or 0
    if #acknowledged > 0 then
        local payload = {
            ids = acknowledged,
            name = sanitizedName,
            at = stampedAt,
        }
        -- 除操作者外也推給附近玩家回寫本地副本：交易完成當下的整件重傳早於蓋章，
        -- 正開著同一容器的旁觀者若不推送會停在舊值，直到下次整包重送。半徑同幽靈物品
        -- 刷新的理由（UI_REFRESH_RADIUS）；旁觀者端的回寫索引只有 1 格，天然只影響
        -- 真的貼著容器看的人
        for _, nearbyPlayer in ipairs(Cleaner.getActivePlayers()) do
            if Cleaner.chebyshevDistance(nearbyPlayer:getX(), nearbyPlayer:getY(), x, y)
                <= Cleaner.CONSTANTS.UI_REFRESH_RADIUS then
                sendServerCommand(nearbyPlayer, Cleaner.COMMAND_MODULE, "touchAck", payload)
            end
        end
        if overwritten > 0 then
            -- 一批一行（聚合寫入，ZLogger 10MB 截斷限制）。正常共用基地互相拿取也會出現，
            -- 但洗章洪水會爆出連續的 overwritten=數百，模式差異一目了然
            Cleaner.log("touch_overwrite", username, x, y, z,
                "overwritten=" .. overwritten .. " batch=" .. #acknowledged)
        end
    elseif Cleaner.getOption("DebugMenuEnabled") == true then
        -- 全 miss 是診斷訊號（瞬移離場、物品已銷毀、原版改動讓 client 批次假設失效），
        -- 但誠實 client 幾乎不會走到——能大量產生這行的只有偽造封包，逐包寫入等於
        -- 送攻擊者一支日誌洪水原語（ZLogger >10MB 原檔截斷，可沖掉 touch_overwrite
        -- 證據），故只在 debug 開關下產出
        Cleaner.log("touch_miss", username, x, y, z, "ids=" .. #ids)
    end
end

-- 家具放置者查詢（放置表見 WorldAudit.lua）。只回給查詢者本人；限 UI_REFRESH_RADIUS 內的格子，
-- 不讓人站在原地逐格掃全圖、蒐集誰在哪裡放了什麼
local function placedQuery(playerObj, args)
    if type(args) ~= "table" or not Cleaner.readPlaced then
        return
    end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not x or not y or not z
        or Cleaner.chebyshevDistance(playerObj:getX(), playerObj:getY(), x, y) > Cleaner.CONSTANTS.UI_REFRESH_RADIUS then
        return
    end
    x, y, z = math.floor(x), math.floor(y), math.floor(z)
    sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, "placedInfo",
        { x = x, y = y, z = z, entries = Cleaner.readPlaced(x, y, z) or {} })
end

-- 字串沙盒選項的文字問題（Core.findSandboxTextIssues）。開機寫 log；client 進服時問一次，
-- 只回給能改沙盒的人（Capability.SandboxOptions，與 Picker 的套用 gate、ISAdminPanelUI.lua:226 同一判準）。
-- 每次問都重算：管理員在面板改好後重登就不再收到，面板存的中文值也在下次重開前先提醒。
-- 回覆依選項分組、token 去重並跳脫（控制字元看得見）；沒有問題不回覆
local function sandboxTextQuery(playerObj)
    local role = playerObj:getRole()
    if not role or not role:hasCapability(Capability.SandboxOptions) then
        return
    end
    local notices, byOption, seen = {}, {}, {}
    for _, issue in ipairs(Cleaner.findSandboxTextIssues()) do
        local notice = byOption[issue.option]
        if not notice then
            notice = { option = issue.option, kind = issue.kind, tokens = {} }
            byOption[issue.option] = notice
            notices[#notices + 1] = notice
        end
        local token = Cleaner.escapeText(issue.token)
        local key = issue.option .. "|" .. token
        if not seen[key] then
            seen[key] = true
            notice.tokens[#notice.tokens + 1] = token
        end
    end
    if #notices > 0 then
        sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, "sandboxText", { notices = notices })
    end
end

-- 清理獎勵的今日狀態（進服問一次）：玩家拿自己的額度；能改沙盒的人另拿設定問題。
-- 全是唯讀的表查找，不掃世界；跨 MOD 呼叫包 pcall，拋錯就當沒有
local function rewardStatusQuery(playerObj)
    local Rewards = Cleaner.Rewards
    if not Rewards or not Rewards.enabled() then
        return
    end
    local ok, payload = pcall(Rewards.status, playerObj, getTimestampMs())
    if not ok then
        Rewards.noteError("status", payload)
    end
    payload = ok and payload or {}
    local role = playerObj:getRole()
    if role and role:hasCapability(Capability.SandboxOptions) then
        local okIssues, issues = pcall(Rewards.setupIssues)
        if not okIssues then
            Rewards.noteError("setupIssues", issues)
        elseif #issues > 0 then
            payload.issues = issues
        end
    end
    if payload.state or payload.issues then
        sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, "rewardStatus", payload)
    end
end

-- 右鍵預查（rewards.md 2026-12-13 裁定）：ids[i] 在 pos[i] 那一格合不合格。
-- 件數上限同一次手動刪除（超量整批拒，同 normalizeIDs）；token 原樣帶回，客戶端對得上才更新。
-- 格子要在玩家 UI_REFRESH_RADIUS 內（同 placedQuery）：不然改過的客戶端能拿一個物品 ID 配許多格子，
-- 遠端找出那件物品躺在哪
local function rewardPeek(playerObj, args)
    local Rewards = Cleaner.Rewards
    if not Rewards or not Rewards.enabled() or type(args) ~= "table"
        or type(args.ids) ~= "table" or type(args.pos) ~= "table" then
        return
    end
    local limit = Cleaner.CONSTANTS.MANUAL_DELETE_LIMIT
    local radius = Cleaner.CONSTANTS.UI_REFRESH_RADIUS
    local px, py = playerObj:getX(), playerObj:getY()
    local ids, positions = {}, {}
    for i = 1, limit + 1 do
        local id, pos = tonumber(args.ids[i]), tonumber(args.pos[i])
        if id == nil or pos == nil then
            break
        end
        if i > limit then
            return
        end
        -- packSquarePos 的反解（Core.lua）；太遠的當成查無（-1 對不到任何紀錄）
        if Cleaner.chebyshevDistance(px, py, pos % 65536, math.floor(pos / 65536) % 65536) > radius then
            pos = -1
        end
        ids[i], positions[i] = id, pos
    end
    local okIds, waitMin = Rewards.peek(ids, positions, getTimestampMs())
    sendServerCommand(playerObj, Cleaner.COMMAND_MODULE, "rewardPeek",
        { token = tonumber(args.token) or 0, ok = okIds, waitMin = waitMin })
end

local function logSandboxTextIssues()
    for _, issue in ipairs(Cleaner.findSandboxTextIssues()) do
        Cleaner.log("sandbox_text", "system", 0, 0, 0, "option=" .. issue.option .. " reason=" .. issue.reason
            .. " token=" .. Cleaner.escapeText(issue.token))
    end
end

-- 認得的 command 才進節流表：節流 key 含 command 字串，若未知 command 也先寫入，
-- 任意偽造字串可讓 lastCommandAt 無界成長（記憶體 DoS）；table lookup 對非字串
-- command 也安全（字串串接則會拋例外）
local HANDLERS = { deleteItems = deleteItems, touch = touchItems, placedQuery = placedQuery,
    sandboxTextQuery = sandboxTextQuery, rewardStatusQuery = rewardStatusQuery, rewardPeek = rewardPeek,
    -- 執行時才查：DropWatch 依檔名順序載在本檔之後
    dropIntent = function(playerObj, args) Cleaner.DropWatch.claim(playerObj, args) end,
    dropCancel = function(playerObj, args) Cleaner.DropWatch.cancel(playerObj, args) end }
-- 各 command 的最小間隔（ms）。touch 放寬到 1000：client 端以 ≥1.1 秒間隔聚合送出
-- （Client.lua flushTouch），正常玩家不會撞到；偽造洪水觸發周遭掃描的速率則被砍到 1/s。
-- sandboxTextQuery 每次登入只送一次，對管理員要走訪全部 item script。
-- rewardPeek 每開一次右鍵選單送一次，客戶端自己也隔 900ms 才送（RewardUI.lua PEEK_GAP_MS）。
-- dropIntent／dropCancel 的頻率由 DropWatch 自己管：固定間隔會把網路擠在一起到的誠實批次丟掉
local MIN_INTERVAL = { deleteItems = 250, touch = 1000, placedQuery = 500, sandboxTextQuery = 10000,
    rewardStatusQuery = 5000, rewardPeek = 400, dropIntent = 0, dropCancel = 0 }

local function onClientCommand(module, command, playerObj, args)
    if module ~= Cleaner.COMMAND_MODULE or not playerObj then
        return
    end
    local handler = HANDLERS[command]
    if not handler then
        return
    end
    -- per-player-per-command 節流：偽造封包每次都會觸發一輪周遭掃描（server 主執行緒），
    -- 未達最小間隔直接丟棄。分 command 計數，搬運回報的節流不會誤傷緊接著的刪除操作
    local key = command .. ":" .. playerObj:getUsername()
    local now = getTimestampMs()
    local last = lastCommandAt[key]
    if last and now - last < MIN_INTERVAL[command] then
        return
    end
    lastCommandAt[key] = now
    handler(playerObj, args)
end

-- GameServer.java:2243-2294
Events.OnClientCommand.Add(onClientCommand)
Events.OnServerStarted.Add(logSandboxTextIssues)
