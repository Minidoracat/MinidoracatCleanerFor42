-- 清理獎勵（GitHub #1）：多人伺服器手動刪除地上垃圾時，透過 MinidoracatEconomy 發倖存幣。
-- 規則是使用者 2026-12-13 的裁定（知識庫 references/rewards.md）：只算手動刪除、只算安全地板物品、
-- 落地時間由伺服器自己觀測（現實分鐘）、每日跟 Economy 的獎勵日、額度綁 Economy 驗證過的帳戶。
-- 單機與 MP 客戶端都不載入：獎勵資格、身分、帳本只在伺服器判定。
if not isServer() then return end

require "MinidoracatCleaner_Core"

local Cleaner = MinidoracatCleaner
local C = Cleaner.CONSTANTS

local R = {}
Cleaner.Rewards = R

R.LEDGER_KEY = "MinidoracatCleanerRewards"
R.REASON = "mic_cleanup"
R.CURRENCY = "survivor"

-- ============ 落地觀測表（只放記憶體，重啟後重新計時＝只會少發） ============
-- itemID -> 第一次在這一格被看到的時間（ms）與格子。寫入點：DropStamp 的丟棄 hook、
-- WorldScanner 掃到的安全地板物品。換格才重新計時（拖回同一格不重算，使用者裁定）。
-- 兩代輪替：cur 滿了就整代退到 old、cur 重開。不淘汰「最舊一筆」：Kahlua 沒有 next，
-- 找最舊要複製整張表的 key（KahluaTableImpl.java:154-155）；而且最舊的正是最接近達標的。
-- 筆數上限由我們決定、不隨地上物品數長大（掃描的寫入量由世界內容量決定）
local cur = { at = {}, pos = {} }
local old = { at = {}, pos = {} }
local curCount = 0
-- 輪替的時間下限：上次輪替不到一個門檻就又滿了，再輪替會把所有紀錄在躺滿前丟光（全服發不出去），
-- 所以改成這件不記（少發），並寫一行不受 debug 管的 log 讓服主知道上限不夠（2026-12-13 oracle 審核）
local lastRotateAt = nil
local fullNoted = false

local function intOption(name)
    local n = tonumber(Cleaner.getOption(name)) or Cleaner.DEFAULTS[name]
    n = math.floor(n)
    return n > 0 and n or 0
end

function R.enabled()
    return Cleaner.getOption("RewardEnabled") == true
end

-- 門檻 0＝不檢查落地時間，也就不必觀測
function R.observing()
    return R.enabled() and intOption("RewardFloorMinutes") > 0
end

R.packPos = Cleaner.packSquarePos

function R.observe(id, pos, now)
    local at = cur.at[id]
    if at then
        if cur.pos[id] ~= pos then
            cur.at[id] = now
            cur.pos[id] = pos
        end
        return
    end
    at = old.at[id]
    if at == nil or old.pos[id] ~= pos then
        at = now
    end
    if curCount >= C.REWARD_OBSERVE_LIMIT then
        if lastRotateAt and now - lastRotateAt < intOption("RewardFloorMinutes") * 60000 then
            -- 換了格的舊紀錄要作廢：不然搬回原格時會沿用搬走前的落地時間（2026-12-13 第 2 輪審查）
            if old.at[id] ~= nil and old.pos[id] ~= pos then
                old.at[id] = nil
                old.pos[id] = nil
            end
            if not fullNoted then
                fullNoted = true
                Cleaner.log("reward_observe_full", "system", 0, 0, 0, "limit=" .. C.REWARD_OBSERVE_LIMIT)
            end
            return
        end
        old = cur
        cur = { at = {}, pos = {} }
        curCount = 0
        lastRotateAt = now
        if Cleaner.getOption("DebugMenuEnabled") == true then
            Cleaner.log("reward_observe_rotate", "system", 0, 0, 0, "limit=" .. C.REWARD_OBSERVE_LIMIT)
        end
    end
    cur.at[id] = at
    cur.pos[id] = pos
    curCount = curCount + 1
end

-- 丟棄 hook 用：物品剛落地。沒有落地物件（丟失敗、被別的 MOD 收走）就不記
function R.noteDrop(item)
    if not item or not R.observing() then
        return
    end
    local worldObj = item:getWorldItem()
    local square = worldObj and worldObj:getSquare()
    if square then
        R.observe(item:getID(), R.packPos(square), getTimestampMs())
    end
end

function R.forget(id)
    if cur.at[id] ~= nil then
        cur.at[id] = nil
        cur.pos[id] = nil
        curCount = curCount - 1
    end
    old.at[id] = nil
    old.pos[id] = nil
end

-- 這件在這一格還要躺多久（ms）：0＝已滿門檻；nil＝查不到紀錄或換了格（使用者裁定：不發、照刪）
function R.remainingMs(id, pos, now)
    local minutes = intOption("RewardFloorMinutes")
    if minutes == 0 then
        return 0
    end
    local at = cur.at[id]
    local atPos = cur.pos[id]
    if at == nil then
        at = old.at[id]
        atPos = old.pos[id]
    end
    if at == nil or atPos ~= pos then
        return nil
    end
    local left = minutes * 60000 - (now - at)
    return left > 0 and left or 0
end

function R.matured(id, pos, now)
    return R.remainingMs(id, pos, now) == 0
end

-- 右鍵預查：這批（客戶端給的 ID 與目前格子，呼叫端已限件數）哪幾件現在合格、沒合格的最快幾分鐘後合格。
-- 只查觀測表，不找物品；格子是客戶端說的，真正刪除時伺服器重判。呼叫端只收玩家附近的格子
-- （Commands.lua rewardPeek），不然能拿一個物品 ID 配許多格子遠端找它在哪
function R.peek(ids, positions, now)
    local okIds = {}
    local waitMs = nil
    for i = 1, #ids do
        local left = R.remainingMs(ids[i], positions[i], now)
        if left == 0 then
            okIds[#okIds + 1] = ids[i]
        elseif left and (waitMs == nil or left < waitMs) then
            waitMs = left
        end
    end
    return okIds, waitMs and math.ceil(waitMs / 60000) or nil
end

-- ============ Economy 串接 ============

local src = nil
-- 冷卻：被 Economy 明確拒絕後先停一陣子，免得每批都打一次、每次都記一筆拒絕統計
-- （ECIntegration.lua reject()）。只有確定是來源層的錯誤全服一起停（ECIntegration.lua:319-372、
-- ECLedger.lua:357）；其餘（含收款人不合法的 invalid_args）只停那個帳戶，不連累別人
local accountCooldown = {} -- account -> { untilMs, err }
local sourceCooldownUntil = 0
local ACCOUNT_ERRORS = { account_frozen = true, balance_cap = true }
local SOURCE_ERRORS = { source_disabled = true, cap_exceeded = true, unknown_source = true,
    currency_not_allowed = true, currency_disabled = true }
local NO_COOLDOWN = { rate_limited = true, not_ready = true }
-- 來源關閉／額度 0 的提示一天只寫一次（key 是 day..reason，換日清空）
local notedOnce = {}
local notedDay = nil
-- 跨 MOD 呼叫拋錯：每個地方每次開機只寫一行（Economy 壞掉時每批都拋，不能每批一行）
local erroredOnce = {}

function R.noteError(where, err)
    if erroredOnce[where] then
        return
    end
    erroredOnce[where] = true
    Cleaner.log("reward_error", "system", 0, 0, 0, "where=" .. where .. " error=" .. Cleaner.sanitize(tostring(err)))
end

function R.economy()
    local E = MinidoracatEconomy and MinidoracatEconomy.v1
    if type(E) ~= "table" or E.API_MAJOR ~= 1 or type(E.registerSource) ~= "function"
        or type(E.principalOf) ~= "function" or type(E.rewardDay) ~= "function"
        or type(E.sourceStatus) ~= "function" then
        return nil
    end
    return E
end

local function ensureSource(E)
    if src then
        return src
    end
    local ok, handle, why = pcall(E.registerSource, {
        modId = Cleaner.MOD_ID,
        nameKey = "IGUI_MinidoracatCleaner_EconomySource",
        displayName = { EN = "Minidoracat Cleaner" },
        currencies = { R.CURRENCY },
        reasonCodes = { R.REASON },
    })
    if ok and type(handle) == "table" and type(handle.credit) == "function" then
        src = handle
    else
        -- 被拒時 Economy 回 nil, 原因碼（ECIntegration.lua G.registerSource）
        R.noteError("registerSource", ok and (why or "no_handle") or handle)
    end
    return src
end

-- Economy 那邊倖存幣有沒有關掉（關了 credit 一律 currency_disabled，ECLedger.lua:357）。
-- 舊版 Economy 沒有 currencies() 就當開著，由 credit 的拒絕處理
local function currencyOn(E)
    if type(E.currencies) ~= "function" then
        return true
    end
    for _, c in ipairs(E.currencies()) do
        if type(c) == "table" and c.id == R.CURRENCY then
            return c.enabled ~= false
        end
    end
    return true
end

-- 來源今天還能發嗎（Economy 的開關與每日發放額度）。沒有設定列也算不能發
local function sourceRoom(E)
    local status = E.sourceStatus(Cleaner.MOD_ID)
    if type(status) ~= "table" or not status.enabled then
        return nil, status
    end
    return (tonumber(status.dailyMintCap) or 0) - (tonumber(status.mintToday) or 0), status
end

-- 每件金額或每日上限是 0＝服主讓今天不發
local function paused()
    return intOption("RewardPerItem") == 0 or intOption("RewardDailyCap") == 0
end

-- 獎勵日比帳本舊（服主改了換日時間或時區、時鐘回撥）：帳本記的是較新那天的額度，
-- 拿它發較舊的那天會超過每日上限，所以停發到獎勵日追上（2026-12-13 審查）
local function dayBehind(ledger, day)
    return type(ledger) == "table" and type(ledger.day) == "string" and day < ledger.day
end

-- 帳本裡這個帳戶今天用了多少（不寫入、不建帳本）。換日前的帳本不算
local function usedToday(day, account)
    local ledger = ModData.get(R.LEDGER_KEY)
    if type(ledger) ~= "table" or type(ledger.used) ~= "table" or type(ledger.day) ~= "string" or day > ledger.day then
        return 0
    end
    return tonumber(ledger.used[account]) or 0
end

-- 給玩家看的今日狀態（進服與客戶端重查）。不寫帳本、不呼叫 credit；會登記來源（registerSource
-- 不動錢、可重複呼叫）：服主在遊戲中途才打開獎勵時，管理台才看得到 Cleaner 這一列。
-- 獎勵關著或沒有 Economy 回 nil（玩家這邊什麼都不顯示，服主另看 setupIssues）
function R.status(playerObj, now)
    local E = R.enabled() and R.economy() or nil
    if not E then
        return nil
    end
    ensureSource(E)
    local day, resetMs = E.rewardDay()
    if type(day) ~= "string" then
        return nil
    end
    local cap = intOption("RewardDailyCap")
    local out = { perItem = intOption("RewardPerItem"), cap = cap, floorMinutes = intOption("RewardFloorMinutes"),
        used = 0, state = "ok" }
    if type(resetMs) == "number" and resetMs > now then
        out.resetInSec = math.floor((resetMs - now) / 1000)
    end
    local account = E.principalOf(playerObj)
    if type(account) ~= "string" or account == "" then
        out.state = "no_account"
        return out
    end
    out.used = usedToday(day, account)
    local room = sourceRoom(E)
    if paused() or now < sourceCooldownUntil or Cleaner.getOption("AllowManualDelete") == false or not currencyOn(E)
        or dayBehind(ModData.get(R.LEDGER_KEY), day) then
        out.state = "paused"
    elseif out.used >= cap then
        out.state = "cap_reached"
    elseif room == nil or room <= 0 then
        out.state = "paused"
    end
    return out
end

-- 服主開了獎勵卻一枚都發不出去的原因（只給有沙盒權限的人看）。固定代碼，客戶端翻譯
function R.setupIssues()
    local issues = {}
    if not R.enabled() then
        return issues
    end
    if Cleaner.getOption("AllowManualDelete") == false then
        issues[#issues + 1] = "manual_off"
    end
    if paused() then
        issues[#issues + 1] = "zero_amount"
    end
    local E = R.economy()
    if not E then
        issues[#issues + 1] = "no_economy"
        return issues
    end
    ensureSource(E)
    if not currencyOn(E) then
        issues[#issues + 1] = "currency_off"
    end
    -- 帳本的日子比獎勵日新（時鐘跳到未來後結算過、改了換日時間）：全服停發到那天，服主要知道原因
    local day = E.rewardDay()
    if type(day) == "string" and dayBehind(ModData.get(R.LEDGER_KEY), day) then
        issues[#issues + 1] = "day_behind"
    end
    local room, status = sourceRoom(E)
    if type(status) == "table" and not status.enabled then
        issues[#issues + 1] = "source_disabled"
    elseif room == nil or (tonumber(status.dailyMintCap) or 0) <= 0 then
        issues[#issues + 1] = "source_zero"
    end
    return issues
end

-- 伺服器開好時就登記來源：服主才能在 Economy 管理台看到並設定 Cleaner 的每日額度
-- （新來源預設 0＝禁發）。獎勵關著就不登記，不在管理台多一個用不到的來源
function R.onServerStarted()
    local E = R.economy()
    if E and R.enabled() then
        ensureSource(E)
    end
end

local function noteOnce(day, reason)
    if notedDay ~= day then
        notedDay = day
        notedOnce = {}
    end
    if notedOnce[reason] then
        return
    end
    notedOnce[reason] = true
    Cleaner.log("reward_skip", "system", 0, 0, 0, "reason=" .. reason .. " day=" .. Cleaner.sanitize(day))
end

local function coolDown(account, err, now)
    if NO_COOLDOWN[err] then
        return
    end
    if SOURCE_ERRORS[err] then
        sourceCooldownUntil = now + C.REWARD_SOURCE_COOLDOWN_MS
    else
        accountCooldown[account] = { untilMs = now + C.REWARD_ACCOUNT_COOLDOWN_MS, err = err }
    end
end

-- 一批手動刪除結算一次。qualified＝這批確實刪掉、且合格的地上物品件數（Commands.deleteItems 算）。
-- 回傳 { granted, used, cap, reason, error }，給呼叫端回報玩家；error 只在帳戶自己的錯（凍結、餘額上限）。
-- 不拋錯由呼叫端 pcall 保證。
-- 順序：先記帳再入帳；Economy 明確拒絕（ok == false）才退額度。拋錯或回傳不明時錢可能已經入帳
-- （L.post 先改錢包才寫收據，ECLedger.lua:438-469），額度不退，log 標記 unknown
function R.settle(playerObj, qualified, now)
    local cap = intOption("RewardDailyCap")
    local result = { granted = 0, used = 0, cap = cap, reason = nil }
    if qualified <= 0 or not R.enabled() then
        result.reason = "none"
        return result
    end
    local E = R.economy()
    if not E then
        result.reason = "no_economy"
        return result
    end
    local handle = ensureSource(E)
    local day = E.rewardDay()
    local account = E.principalOf(playerObj)
    if not handle or type(day) ~= "string" then
        result.reason = "no_economy"
        return result
    end
    if type(account) ~= "string" or account == "" then
        result.reason = "no_account"
        return result
    end

    -- 每次結算當下取：世界載入前拿到的表可能被存檔內容取代
    local ledger = ModData.getOrCreate(R.LEDGER_KEY)
    if dayBehind(ledger, day) then
        noteOnce(day, "day_behind")
        result.reason = "day_behind"
        result.used = nil -- 不讓客戶端把額度顯示成 0
        return result
    end
    if type(ledger.used) ~= "table" or type(ledger.day) ~= "string" or day > ledger.day then
        ledger.day = day
        ledger.used = {}
        accountCooldown = {}
    end
    local used = tonumber(ledger.used[account]) or 0
    result.used = used

    local amount = math.min(qualified * intOption("RewardPerItem"), cap - used)
    if amount <= 0 then
        result.reason = paused() and "cap_zero" or "cap_reached"
        return result
    end
    if now < sourceCooldownUntil then
        result.reason = "cooldown"
        return result
    end
    local cooling = accountCooldown[account]
    if cooling and cooling.untilMs > now then
        -- 冷卻中沿用當初的拒絕原因：玩家看到同一句（同一個節流鍵），不會誤以為全服停發
        result.reason = "rejected"
        result.error = ACCOUNT_ERRORS[cooling.err] and cooling.err or nil
        return result
    end
    if not currencyOn(E) then
        noteOnce(day, "currency_off")
        result.reason = "source_off"
        return result
    end
    local room = sourceRoom(E)
    if room == nil then
        noteOnce(day, "source_disabled")
        result.reason = "source_off"
        return result
    end
    if room <= 0 then
        noteOnce(day, "source_cap")
        result.reason = "source_off"
        return result
    end
    if amount > room then
        amount = room
    end

    local seq = (tonumber(ledger.seq) or 0) + 1
    ledger.seq = seq
    ledger.used[account] = used + amount
    local ok, res = pcall(handle.credit, account, R.CURRENCY, amount,
        { requestId = "clean:" .. day .. ":" .. seq, reasonCode = R.REASON })
    local outcome
    if ok and type(res) == "table" and res.ok == true and res.duplicate ~= true then
        outcome = "ok"
        result.granted = amount
        result.used = used + amount
    elseif ok and type(res) == "table" and res.ok == false then
        ledger.used[account] = used
        local err = type(res.error) == "string" and res.error or "unknown"
        coolDown(account, err, now)
        outcome = "rejected:" .. err
        result.reason = "rejected"
        result.error = ACCOUNT_ERRORS[err] and err or nil
    else
        -- 拋錯、回傳不明、或撞到舊的冪等紀錄（duplicate＝沒有新入帳）：保留額度，寧可少發。
        -- 拋錯另全服冷卻：Economy 壞掉時每批都拋，不冷卻會一批批吃掉玩家的額度
        if ok then
            outcome = (type(res) == "table" and res.duplicate == true) and "duplicate" or "unknown"
        else
            outcome = "error"
            sourceCooldownUntil = now + C.REWARD_SOURCE_COOLDOWN_MS
            R.noteError("credit", res)
        end
        result.used = used + amount
        result.reason = "unknown"
    end
    local square = playerObj:getCurrentSquare()
    Cleaner.log("reward", playerObj:getUsername(),
        square and square:getX() or 0, square and square:getY() or 0, square and square:getZ() or 0,
        "account=" .. Cleaner.sanitizeName(account) .. " items=" .. qualified .. " amount=" .. amount
            .. " used=" .. (ledger.used[account] or 0) .. "/" .. cap .. " seq=" .. seq .. " result=" .. outcome)
    return result
end

Events.OnServerStarted.Add(R.onServerStarted)
