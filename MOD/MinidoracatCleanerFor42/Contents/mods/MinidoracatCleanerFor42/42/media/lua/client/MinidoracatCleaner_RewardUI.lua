-- 清理獎勵的玩家介面（知識庫 references/rewards.md 2026-12-13 的介面裁定）：進服介紹、「刪除」選項的
-- 滑鼠提示（規則、今日額度、右鍵預查）、預查合格物品的綠色外框、刪除後的結算通知、服主的設定提醒與
-- Economy 管理台捷徑。資格、帳戶與金額全由伺服器判定（server/MinidoracatCleaner_Rewards.lua），這裡只顯示。
-- 只在 MP 客戶端作用：單機不發獎。右鍵不加列（使用者擔心右鍵選項太多）。
require "MinidoracatCleaner_Core"
require "MinidoracatCleaner_Skin"
require "ISUI/ISToolTip"

local Cleaner = MinidoracatCleaner
local Skin = MinidoracatCleanerSkin

local U = {}
Cleaner.RewardUI = U

-- 伺服器另有 400ms 節流（Commands.lua MIN_INTERVAL.rewardPeek），被節流丟掉的不回覆。客戶端留一倍多的
-- 餘裕（伺服器卡頓時兩包會在同一個 tick 處理），還是等不到就在 PEEK_TIMEOUT_MS 後拿掉「查詢中」那一行
local PEEK_GAP_MS = 900
local PEEK_TIMEOUT_MS = 3000
-- 重查今日狀態的間隔（伺服器節流 5 秒，Commands.lua MIN_INTERVAL.rewardStatusQuery）
local STATUS_GAP_MS = 10000
-- 沒領到錢的通知：同一個原因 30 秒內只提醒一次（使用者裁定）
local SAME_REASON_GAP_MS = 30000
local TOOLTIP_WIDTH = 360
local GLOW = { r = 0.35, g = 1, b = 0.35 }
-- 只有這幾個問題碼有譯文；伺服器送來別的值就不顯示
local ISSUE_KEYS = {
    manual_off = "IGUI_MinidoracatCleaner_RewardIssue_manual_off",
    zero_amount = "IGUI_MinidoracatCleaner_RewardIssue_zero_amount",
    no_economy = "IGUI_MinidoracatCleaner_RewardIssue_no_economy",
    source_disabled = "IGUI_MinidoracatCleaner_RewardIssue_source_disabled",
    source_zero = "IGUI_MinidoracatCleaner_RewardIssue_source_zero",
    currency_off = "IGUI_MinidoracatCleaner_RewardIssue_currency_off",
    day_behind = "IGUI_MinidoracatCleaner_RewardIssue_day_behind",
}
local STATES = { ok = true, cap_reached = true, paused = true, no_account = true }

U.state = nil -- 最近一次伺服器回報的今日狀態；resetAt 換算成本機時鐘
U.issues = {} -- 服主的設定問題碼（只有能改沙盒的人收得到）
local issuesShown = "" -- 上次提醒過的問題碼：沒變就不再跳（重查狀態會一直帶回同一批）
local hasIssues = false
local introShown = false
local lastStatusAt = nil
local statusStale = false -- 有重查被節流擋下：下次開選單補送，不能就這樣丟掉
local lastReasonAt = {}
local peekToken = 0
local lastPeekAt = nil
local pending = nil -- 目前右鍵選單的預查

function U.active()
    return isClient() and Cleaner.getOption("RewardEnabled") == true
end

-- 今日狀態會在連線中途變（服主設好來源額度、帳戶剛綁好、換日、來源發完），所以除了進服，
-- 右鍵看到的狀態不是 ok、結算結果和狀態對不上、過了重設時間時都重查；客戶端自己隔 STATUS_GAP_MS。
-- U.state 是主座的（副座位沒有經濟帳戶）：一律用座位 0 問。getPlayer() 是最後畫的那位，分割畫面可能是副座
function U.requestStatus()
    local playerObj = getSpecificPlayer(0)
    if not U.active() or not playerObj then
        return
    end
    local now = getTimestampMs()
    if lastStatusAt and now - lastStatusAt < STATUS_GAP_MS then
        statusStale = true
        return
    end
    lastStatusAt = now
    statusStale = false
    sendClientCommand(playerObj, Cleaner.COMMAND_MODULE, "rewardStatusQuery", {})
end

-- 過了伺服器說的重設時間：個人額度先視為歸零，再向伺服器拿新的一天
local function currentState()
    local s = U.state
    if s and s.resetAt and getTimestampMs() >= s.resetAt then
        s.used = 0
        s.resetAt = nil
        if s.state == "cap_reached" then
            s.state = "ok"
        end
        U.requestStatus()
    end
    return s
end

local function duration(ms)
    local minutes = math.max(1, math.ceil(ms / 60000))
    if minutes < 60 then
        return getText("IGUI_MinidoracatCleaner_RewardDurationMinutes", tostring(minutes))
    end
    return getText("IGUI_MinidoracatCleaner_RewardDuration", tostring(math.floor(minutes / 60)), tostring(minutes % 60))
end

local function quotaLine(s)
    if s.state == "no_account" then
        return getText("IGUI_MinidoracatCleaner_RewardNoAccount")
    elseif s.state == "paused" then
        return getText("IGUI_MinidoracatCleaner_RewardQuotaPaused")
    elseif s.state == "cap_reached" then
        if s.resetAt then
            return getText("IGUI_MinidoracatCleaner_RewardQuotaFullReset", tostring(s.cap),
                duration(s.resetAt - getTimestampMs()))
        end
        return getText("IGUI_MinidoracatCleaner_RewardQuotaFull", tostring(s.cap))
    end
    return getText("IGUI_MinidoracatCleaner_RewardQuota", tostring(math.max(0, s.cap - s.used)), tostring(s.cap))
end

-- 提示內文（ISRichTextPanel 標記：<LINE> 換行、<RGB:> 換色）
local function describe(p)
    local s = p.seatState or currentState()
    local lines = { getText("IGUI_MinidoracatCleaner_RewardRule", tostring(s.perItem), tostring(s.cap)) }
    if s.floorMinutes > 0 then
        lines[#lines + 1] = getText("IGUI_MinidoracatCleaner_RewardRuleFloor", tostring(s.floorMinutes))
    end
    lines[#lines + 1] = getText("IGUI_MinidoracatCleaner_RewardRuleExcluded")
    lines[#lines + 1] = " <RGB:1,0.45,0.4> " .. getText("IGUI_MinidoracatCleaner_RewardRuleWarn") .. " <RGB:1,1,1> "
    if p.waiting then
        lines[#lines + 1] = getText("IGUI_MinidoracatCleaner_RewardPeekPending")
    elseif p.okCount then
        lines[#lines + 1] = getText("IGUI_MinidoracatCleaner_RewardPeek", tostring(p.floorCount), tostring(p.okCount))
        if p.waitMin then
            lines[#lines + 1] = getText("IGUI_MinidoracatCleaner_RewardPeekWait", tostring(p.waitMin))
        end
    end
    lines[#lines + 1] = quotaLine(s)
    return table.concat(lines, " <LINE> ")
end

-- 預查合格的物品亮綠色外框；選項不亮時關掉。原版落地物件的 setHighlighted 會把顏色蓋回物品高亮色
-- （IsoWorldInventoryObject.java:835-840），所以顏色要在它之後設
local function setGlow(p, on)
    p.glowing = on
    for id in pairs(p.okSet) do
        local worldObj = p.objs[id]
        if worldObj and worldObj:getSquare() then
            worldObj:setHighlighted(p.playerNum, on, false)
            if on then
                worldObj:setHighlightColor(p.playerNum, GLOW.r, GLOW.g, GLOW.b, 1)
                worldObj:setOutlineHighlightCol(p.playerNum, GLOW.r, GLOW.g, GLOW.b, 1)
            end
        end
    end
end

-- ISContextMenu:callOptionHighlightFunction（ISContextMenu.lua:236-240）：選項亮起、熄滅、選單關閉時呼叫
local function onOptionHighlight(_, _, isHighlighted, p)
    setGlow(p, isHighlighted == true)
end

-- 提示只在選項亮著時掛在畫面上（ISContextMenu.lua:206-221），每幀畫一次。原版物品欄每幀先清掉再重亮
-- 選取的落地物件（ISInventoryPane:updateWorldObjectHighlight，ISInventoryPane.lua:2754-2772），顏色被
-- 蓋回原版色；提示比物品欄晚加進 UIManager、畫在它後面，所以在這裡把綠框補回去，世界下一幀就是綠的
local function renderTip(self)
    ISToolTip.render(self)
    local p = self.rewardPeek
    if p.waiting and getTimestampMs() - p.sentAt >= PEEK_TIMEOUT_MS then
        p.waiting = false
        self.description = describe(p)
    end
    if p.glowing then
        setGlow(p, true)
    end
end

-- 右鍵「刪除」選項掛上獎勵提示；選取裡有地上物品才掛。安全地板物品（客戶端能判斷的那一半）才送預查，
-- 落地時間只有伺服器知道（2026-12-13 裁定：預查加外框）
function U.decorateDeleteOption(option, playerNum, items)
    local playerObj = getSpecificPlayer(playerNum)
    if not U.active() or not option or not playerObj then
        return
    end
    local s = currentState()
    -- 沙盒值會同步到客戶端：門檻和上次回報的不一樣，表示服主剛改過，狀態也跟著過期
    local floorNow = Cleaner.getOption("RewardFloorMinutes")
    if not s or s.state ~= "ok" or hasIssues or statusStale or s.floorMinutes ~= floorNow then
        U.requestStatus()
    end
    if not s then
        return
    end
    -- 分割畫面的副座位沒有經濟帳戶（ECIntegration.lua principalOf：split-screen seat 回 nil）：
    -- 不借主座的額度與預查，直接講領不到
    local seatState = nil
    if playerNum ~= 0 then
        seatState = { state = "no_account", perItem = s.perItem, cap = s.cap, used = 0, floorMinutes = s.floorMinutes }
        s = seatState
    end
    local protect = Cleaner.getProtectMatcher()
    local ids, positions, objs = {}, {}, {}
    local floorCount = 0
    for _, item in ipairs(items) do
        local worldObj = item:getWorldItem()
        local square = worldObj and worldObj:getSquare()
        if square then
            floorCount = floorCount + 1
            if Cleaner.isSafeFloorCandidate(item, worldObj, protect) then
                ids[#ids + 1] = item:getID()
                positions[#positions + 1] = Cleaner.packSquarePos(square)
                objs[item:getID()] = worldObj
            end
        end
    end
    if floorCount == 0 then
        return
    end
    local p = { playerNum = playerNum, floorCount = floorCount, objs = objs, okSet = {}, seatState = seatState }
    local now = getTimestampMs()
    if s.state == "ok" then
        if #ids == 0 then
            p.okCount = 0
        elseif s.floorMinutes == 0 and floorNow == 0 then
            -- 門檻 0＝不看落地時間，安全地板物品全部合格，不必問伺服器
            for _, id in ipairs(ids) do
                p.okSet[id] = true
            end
            p.okCount = #ids
        elseif lastPeekAt == nil or now - lastPeekAt >= PEEK_GAP_MS then
            peekToken = peekToken + 1
            lastPeekAt = now
            p.token = peekToken
            p.waiting = true
            p.sentAt = now
            sendClientCommand(playerObj, Cleaner.COMMAND_MODULE, "rewardPeek",
                { token = peekToken, ids = ids, pos = positions })
        end
    end
    -- 自己建提示，不借原版的提示池（ISInventoryPaneContextMenu.addToolTip）：預查回覆可能在選單關掉、
    -- 池裡的提示被別的選項拿去用之後才到
    local tooltip = ISToolTip:new()
    tooltip:initialise()
    tooltip:setVisible(false)
    tooltip.maxLineWidth = TOOLTIP_WIDTH
    tooltip.description = describe(p)
    tooltip.rewardPeek = p
    tooltip.render = renderTip
    p.tooltip = tooltip
    pending = p
    option.toolTip = tooltip
    option.onHighlight = onOptionHighlight
    option.onHighlightParams = { p }
end

function U.onPeek(args)
    local p = pending
    if type(args) ~= "table" or not p or not p.token or tonumber(args.token) ~= p.token then
        return
    end
    local count = 0
    if type(args.ok) == "table" then
        for _, rawID in pairs(args.ok) do
            local id = tonumber(rawID)
            if id and p.objs[id] and not p.okSet[id] then
                p.okSet[id] = true
                count = count + 1
            end
        end
    end
    p.waiting = false
    p.okCount = count
    p.waitMin = tonumber(args.waitMin)
    p.tooltip.description = describe(p)
    if p.glowing then
        setGlow(p, true)
    end
end

function U.onStatus(args)
    if type(args) ~= "table" then
        return
    end
    local playerObj = getPlayer()
    if STATES[args.state] then
        local reset = tonumber(args.resetInSec)
        U.state = {
            state = args.state,
            perItem = tonumber(args.perItem) or 0,
            cap = tonumber(args.cap) or 0,
            used = tonumber(args.used) or 0,
            floorMinutes = tonumber(args.floorMinutes) or 0,
            resetAt = reset and getTimestampMs() + reset * 1000 or nil,
        }
        -- 每次連線一次，只在本服有發、今天還有額度時（使用者裁定）
        if not introShown and args.state == "ok" and U.state.used < U.state.cap then
            introShown = true
            Skin.notify(playerObj, getText("IGUI_MinidoracatCleaner_RewardIntro"), "reward")
        end
    end
    -- 每次回報都整批取代：服主設好之後捷徑與提醒就消失（使用者裁定「只在沒設好時出現」）
    U.issues = {}
    hasIssues = false
    local codes, texts = {}, {}
    if type(args.issues) == "table" then
        for _, code in pairs(args.issues) do
            if ISSUE_KEYS[code] and not U.issues[code] then
                U.issues[code] = true
                hasIssues = true
                codes[#codes + 1] = code
                texts[#texts + 1] = getText(ISSUE_KEYS[code])
            end
        end
    end
    local shownKey = table.concat(codes, ",")
    if shownKey ~= issuesShown then
        issuesShown = shownKey
        if #texts > 0 then
            Skin.notify(playerObj, getText("IGUI_MinidoracatCleaner_RewardSetupIssue", table.concat(texts, " ")), "error")
        end
    end
    -- 右鍵選單還開著時重查才回來：提示跟著換
    if pending then
        pending.tooltip.description = describe(pending)
    end
end

-- 一批刪除的結算（伺服器只回給刪除的人）。先講實領，沒領到再講原因
function U.onResult(args)
    if type(args) ~= "table" then
        return
    end
    local removed = tonumber(args.removed) or 0
    local qualified = tonumber(args.qualified) or 0
    local granted = tonumber(args.granted) or 0
    local used, cap = tonumber(args.used), tonumber(args.cap)
    local reason = args.reason
    local unmatured = tonumber(args.unmatured) or 0
    local s = U.state
    local playerObj = getPlayer()
    if s and used and cap and reason ~= "no_account" then
        s.used, s.cap = used, cap
        if cap > 0 and used >= cap then
            s.state = "cap_reached"
        end
    end
    -- 結算和手上的狀態對不上（暫停中卻入帳、照常卻被擋、門檻 0 卻有未滿門檻的）：狀態過期了，重查
    if not s or (granted > 0 and s.state ~= "ok" and s.state ~= "cap_reached")
        or (granted == 0 and reason ~= "none" and reason ~= "cap_reached" and s.state == "ok")
        or (unmatured > 0 and s.floorMinutes == 0) then
        U.requestStatus()
    end
    if granted > 0 then
        local left = tostring(math.max(0, (cap or 0) - (used or 0)))
        local text
        if qualified < removed then
            text = getText("IGUI_MinidoracatCleaner_RewardGotPartial", tostring(granted), tostring(removed),
                tostring(qualified), left)
        else
            text = getText("IGUI_MinidoracatCleaner_RewardGot", tostring(granted), left)
        end
        Skin.notify(playerObj, text, "reward")
        return
    end
    -- 先講今天為什麼發不了（伺服器在一件都不合格時也會帶），再講這批物品為什麼不算
    local key, a, b
    if reason == "cap_reached" then
        key, a = "IGUI_MinidoracatCleaner_RewardNoneCap", tostring(cap or (s and s.cap) or 0)
    elseif reason == "none" or reason == nil then
        if unmatured > 0 then
            key, a, b = "IGUI_MinidoracatCleaner_RewardNoneUnmatured", tostring(removed),
                tostring((s and s.floorMinutes > 0) and s.floorMinutes or Cleaner.getOption("RewardFloorMinutes"))
        else
            key, a = "IGUI_MinidoracatCleaner_RewardNoneIneligible", tostring(removed)
        end
    elseif reason == "no_account" then
        key = "IGUI_MinidoracatCleaner_RewardNoAccount"
    elseif reason == "rejected" and args.error == "account_frozen" then
        key = "IGUI_MinidoracatCleaner_RewardNoneFrozen"
    elseif reason == "rejected" and args.error == "balance_cap" then
        key = "IGUI_MinidoracatCleaner_RewardNoneBalanceCap"
    elseif reason == "unknown" then
        key = "IGUI_MinidoracatCleaner_RewardNoneUnknown"
    else
        key = "IGUI_MinidoracatCleaner_RewardNonePaused"
    end
    local now = getTimestampMs()
    if lastReasonAt[key] and now - lastReasonAt[key] < SAME_REASON_GAP_MS then
        return
    end
    lastReasonAt[key] = now
    -- 沒有參數就不傳：nil 參數會走 Java 的多參數多載，譯文裡沒有 %1 也不必冒險
    local text
    if b then
        text = getText(key, a, b)
    elseif a then
        text = getText(key, a)
    else
        text = getText(key)
    end
    Skin.notify(playerObj, text)
end

-- 服主捷徑：只在 Economy 來源關著或額度 0、而且 Economy 客戶端有 openAdminSources（rev 7）時才加，
-- 一般玩家與設定正常的服主都看不到（2026-12-13 裁定）
local function openSources(modId, playerNum)
    local EC = MinidoracatEconomy.v1.Client
    local ok, opened, err = pcall(EC.openAdminSources, modId)
    if ok and opened == true then
        return
    end
    -- 只有 forbidden 是權限問題；unavailable（管理台還沒載好）、拋錯等講「現在打不開」（ECClient.lua:1455-1459）
    local key = (ok and err == "forbidden") and "IGUI_MinidoracatCleaner_RewardOpenSourcesFailed"
        or "IGUI_MinidoracatCleaner_RewardOpenSourcesUnavailable"
    Skin.notify(getSpecificPlayer(playerNum), getText(key), "error")
end

function U.addAdminShortcut(context, playerNum)
    if playerNum ~= 0 or not U.active() or not (U.issues.source_zero or U.issues.source_disabled) then
        return
    end
    local EC = MinidoracatEconomy and MinidoracatEconomy.v1 and MinidoracatEconomy.v1.Client
    if type(EC) ~= "table" or type(EC.CAPABILITIES) ~= "table" or EC.CAPABILITIES.adminSources ~= true
        or type(EC.openAdminSources) ~= "function" then
        return
    end
    context:addOption(getText("IGUI_MinidoracatCleaner_RewardOpenSources"), Cleaner.MOD_ID, openSources, playerNum)
end
