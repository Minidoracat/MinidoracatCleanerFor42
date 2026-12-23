-- 多人補記丟棄者：從身上背包、箱子、屍體、地上的袋子、車廂拖到地上。
--
-- 為什麼需要：引擎只有「主背包 → 地板」會觸發 OnProcessTransaction（Transaction.java:189-202），
-- 其他來源整段在 Java 裡搬完，沒有任何 Lua 事件，DropStamp 記不到是誰丟的。
--
-- 做法：客戶端開始搬之前先送 dropIntent（哪幾件、從哪個容器）；伺服器親眼看到那幾件就在他拿得到的
-- 容器裡才登記；落地後追同一個物品實例，落在他登記時站的那一格才蓋。落地格就是送出請求的人當下站的
-- 格子（Transaction.java:90-91、:290-292），所以別人從同一個箱子丟、箱子被拆開倒出來都對不上。
-- 任何一步對不上就不記，和沒有這支檔案時一樣。
--
-- 只在伺服器載入；單機的每一種來源都走得到 DropStamp 的 Lua hook。
if not isServer() then return end

require "MinidoracatCleaner_Core"

local Cleaner = MinidoracatCleaner

Cleaner.DropWatch = Cleaner.DropWatch or {}
local DropWatch = Cleaner.DropWatch

-- 原版一筆交易最長約 14.4 秒
local TTL_MS = 20000
-- 原版一批最多 20 件（ISInventoryTransferAction 的 createItemTransaction）
local BATCH_LIMIT = 20
-- 每人每 100 毫秒補一批、最多存 10 批：原版一批至少隔一個伺服器 tick，誠實玩家碰不到
local BURST = 10
local REFILL_MS = 100
-- getItemWithID 每件都從頭找：件數 × 容器大小要有上限，否則塞爆的箱子能拖住主執行緒。
-- 遞迴版（getItemWithIDRecursiv）沒有總件數上限，不能用
local SOURCE_LIMIT = 10000
local BAG_SCAN_LIMIT = 500
local ACK_RADIUS = 60

-- 玩家編號 → { player, seq, tokens, at, claim }
local states = {}

-- 指令參數沒驗證過：NaN、無限大與小數回 nil
local function int(value)
    value = tonumber(value)
    if value and math.abs(value) < 1e15 and value == math.floor(value) then return value end
    return nil
end

-- Java 清單越界會拋例外並寫進 log，先驗範圍才不會被拿來洗 log
local function pick(list, index)
    index = int(index)
    if index and index >= 0 and index < list:size() then return list:get(index) end
    return nil
end

-- 開動的車會自己把東西震落在車下（車廂門壞掉 Vehicles.lua:784-812、拖車 BaseVehicle.java:3302-3350），
-- 那不是玩家丟的：有人坐在駕駛座、車還在滑行、車已經不在世界上，都不收
local function mayShed(vehicle)
    local tow = vehicle:getVehicleTowedBy()
    return vehicle:isRemovedFromWorld() or vehicle:getDriver() ~= nil or (tow ~= nil and tow:getDriver() ~= nil)
        or math.abs(vehicle:getCurrentSpeedKmHour()) > 1
end

-- 查有沒有牆、門、窗擋著時，引擎會翻完整格的物件（IsoGridSquare.java:4525、:429）；斜向還會翻夾在中間的
-- 那兩格（:3528-3535）。要翻的每一格都先看件數，有一格太多就不查
local function crowded(here, square)
    for _, x in ipairs({ here:getX(), square:getX() }) do
        for _, y in ipairs({ here:getY(), square:getY() }) do
            local between = getCell():getGridSquare(x, y, here:getZ())
            if between and between:getObjects():size() > SOURCE_LIMIT then return true end
        end
    end
    return false
end

-- 他現在走得到、也有權翻那一格嗎。canReachTo 是原版戰利品視窗的判斷，樓梯有方向性，要從他那格問起
local function reachable(square, playerObj, here)
    return not crowded(here, square) and Cleaner.squareAccessible(square, playerObj, here) and here:canReachTo(square)
end

local function besideVehicle(vehicle, playerObj, here)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local square = getCell():getGridSquare(here:getX() + dx, here:getY() + dy, here:getZ())
            if square and square:getVehicleContainer() == vehicle and reachable(square, playerObj, here) then
                return true
            end
        end
    end
    return false
end

-- 兩端的地板清單順序不保證一樣：客戶端給的位置只當起點，認的是袋子的物品編號
local function findGroundBag(square, hint, bagId)
    local list = square:getWorldObjects()
    local size = list:size()
    if not bagId or size == 0 then return nil end
    hint = int(hint) or 0
    if hint < 0 or hint >= size then hint = size - 1 end
    for step = 0, math.min(size, BAG_SCAN_LIMIT) - 1 do
        -- 不用 %：Kahlua 的取餘數對負數不是標準 Lua 的結果
        local index = hint - step
        if index < 0 then index = index + size end
        local worldObj = list:get(index)
        local item = worldObj:getItem()
        if item and item:getID() == bagId then
            if instanceof(item, "InventoryContainer") then return item:getInventory(), worldObj end
            return nil
        end
    end
    return nil
end

-- 最外層容器、它依附的世界物件（家具、屍體、地上的袋子）、車輛；他拿不到就回 nil
local function findRoot(playerObj, here, src)
    if src.v ~= nil then
        -- 部件與容器的編號超出範圍時引擎自己回 null（VehicleParts.java:105、IsoObject.java:5062）
        local vehicle, index = getVehicleById(int(src.v) or -1), int(src.p) or -1
        if not vehicle or mayShed(vehicle) or not besideVehicle(vehicle, playerObj, here)
            or not vehicle:canAccessContainer(index, playerObj) then
            return nil
        end
        return vehicle:getPartByIndex(index):getItemContainer(), nil, vehicle
    end
    if src.x == nil then return playerObj:getInventory() end

    local x, y = int(src.x), int(src.y)
    if not x or not y or Cleaner.chebyshevDistance(x, y, here:getX(), here:getY()) > 1 then
        return nil
    end
    local square = getCell():getGridSquare(x, y, here:getZ())
    if not square or not reachable(square, playerObj, here) then return nil end
    if src.g ~= nil then return findGroundBag(square, src.w, int(src.g)) end
    if src.c ~= nil then
        local body = pick(square:getStaticMovingObjects(), src.c)
        if not body then return nil end
        return body:getContainer(), body
    end
    local object = pick(square:getObjects(), src.o)
    if not object or (instanceof(object, "IsoThumpable") and object:isLockedToCharacter(playerObj)) then
        return nil
    end
    return object:getContainerByIndex(int(src.i) or -1), object
end

-- 方格 → 站在上面的玩家；兩人以上是 false
local function whoStandsWhere()
    local where = {}
    for _, playerObj in ipairs(Cleaner.getActivePlayers()) do
        local square = playerObj:getCurrentSquare()
        if square then where[square] = where[square] == nil and playerObj or false end
    end
    return where
end

-- 公用來源只能靠「站在哪一格」分辨是誰搬的：有別人站在同一格就分不清
local function sharesSquare(claim, where)
    local standing = where[claim.square]
    return standing ~= nil and standing ~= claim.player
end

-- 登記一批。回 claim，或 nil 與原因（原因只給除錯 log 用）
local function register(playerObj, args)
    local here = playerObj:getCurrentSquare()
    if playerObj:getVehicle() or not here then return nil, "player" end
    local x, y = int(args.x), int(args.y)
    -- 客戶端站的格子可能比伺服器看到的早或晚一步
    if not x or not y or Cleaner.chebyshevDistance(x, y, here:getX(), here:getY()) > 1 then
        return nil, "square"
    end
    local square = getCell():getGridSquare(x, y, here:getZ())
    if not square or type(args.src) ~= "table" or type(args.ids) ~= "table" then return nil, "args" end

    local root, holder, vehicle = findRoot(playerObj, here, args.src)
    if not root then return nil, "source" end
    if root:getItems():size() > SOURCE_LIMIT then return nil, "size" end
    local source = root
    if args.src.bag ~= nil then
        -- 原版只開得了直接放在身上或車廂裡的袋子（ISInventoryPage.lua:1580-1630、:1768-1786）：
        -- 箱子裡的袋子不收（運轉中的洗衣機只擋袋子本身，擋不到袋子裡的東西），也不往更裡面找
        local bagId = (vehicle or root == playerObj:getInventory()) and int(args.src.bag)
        local bag = bagId and root:getItemWithID(bagId)
        if not bag or not instanceof(bag, "InventoryContainer") then return nil, "source" end
        source = bag:getInventory()
        if source:getItems():size() > SOURCE_LIMIT then return nil, "size" end
    end
    -- 主背包頂層由 DropStamp 的交易 hook 記，這裡不收
    if source == playerObj:getInventory() then return nil, "source" end

    local claim = {
        player = playerObj, square = square, source = source, root = root,
        holder = holder, vehicle = vehicle, own = root == playerObj:getInventory(),
        entries = {}, byId = {},
    }
    for i = 1, BATCH_LIMIT + 1 do
        local id = args.ids[i]
        if id == nil then break end
        id = int(id)
        if i > BATCH_LIMIT or not id or claim.byId[id] then return nil, "ids" end
        -- 只認此刻真的在容器裡、也拿得出來的（運轉中的洗衣機不給拿）：原本就在地上的東西不會被標成他丟的
        local item = source:getItemWithID(id)
        if not item or not source:isRemoveItemAllowed(item) then return nil, "item" end
        -- 撿起來的東西可能還留著舊的地上物件；落地看的是「換成另一個」
        local entry = { id = id, item = item, world = item:getWorldItem() }
        claim.entries[i], claim.byId[id] = entry, entry
    end
    if #claim.entries == 0 then return nil, "ids" end
    return claim
end

-- 箱子、屍體、地上的袋子還在那一格嗎：被砸、被拆時裡面的東西會倒在地上，那不是玩家丟的。
-- 這兩個索引要翻那一格的清單，只在有東西落地時問一次
local function holderInPlace(claim)
    local holder = claim.holder
    return not holder or holder:getObjectIndex() >= 0 or holder:getStaticMovingObjectIndex() >= 0
end

local function sendAck(claim, ids, spots, name, at)
    local x, y, z = claim.square:getX(), claim.square:getY(), claim.square:getZ()
    -- 原版的落地封包在蓋章之前就送出，帶不到章；附近的客戶端靠這一則補上
    local payload = { ids = ids, spots = spots, x = x, y = y, z = z, name = Cleaner.sanitizeName(name), at = at }
    for _, other in ipairs(Cleaner.getActivePlayers()) do
        if Cleaner.chebyshevDistance(other:getX(), other:getY(), x, y) <= ACK_RADIUS then
            sendServerCommand(other, Cleaner.COMMAND_MODULE, "dropAck", payload)
        end
    end
end

-- 對帳：落地的蓋章，搬去別處的結案，還在原處的留著等
local function settle(id, state, where)
    local claim = state.claim
    -- 先拿掉再算：中途出錯也不會每個 tick 重來
    state.claim = nil
    local playerObj = claim.player
    if Cleaner.getOption("TouchTraceEnabled") == false or getTimestampMs() >= claim.expires
        or playerObj:isDead() or getPlayerByOnlineID(id) ~= playerObj
        -- 袋子被別人拿走時換了持有人
        or claim.source:getOutermostContainer() ~= claim.root or (claim.vehicle and mayShed(claim.vehicle)) then
        return
    end
    if not claim.own and not claim.shared then claim.shared = sharesSquare(claim, where or whoStandsWhere()) end

    local ids, spots, at, waiting, inPlace = {}, {}, nil, false, nil
    local name = playerObj:getUsername()
    for _, entry in ipairs(claim.entries) do
        local item = entry.item
        local worldObj = not entry.done and item:getWorldItem()
        if worldObj and worldObj ~= entry.world then
            entry.done = true
            if inPlace == nil then inPlace = holderInPlace(claim) end
            if inPlace and not entry.contested and not claim.shared and worldObj:getSquare() == claim.square
                and Cleaner.chebyshevDistance(playerObj:getX(), playerObj:getY(),
                    claim.square:getX(), claim.square:getY()) <= 2 then
                Cleaner.stampDrop(item, name)
                at = Cleaner.stampMove(item, name) or at
                ids[#ids + 1], spots[#spots + 1] = entry.id, Cleaner.landingSpot(worldObj)
            end
        elseif not entry.done then
            if item:getContainer() == claim.source then waiting = true else entry.done = true end
        end
    end
    if #ids > 0 then
        Cleaner.markDirty(claim.square)
        sendAck(claim, ids, spots, name, at)
    end
    if waiting then state.claim = claim end
end

local function stateFor(playerObj)
    local id = playerObj:getOnlineID()
    local state = states[id]
    -- 重連會拿到同一個編號、不同的玩家物件
    if not state or state.player ~= playerObj then
        state = { player = playerObj, seq = -1, tokens = BURST, at = getTimestampMs() }
        states[id] = state
    end
    return state, id
end

-- 兩個 ClientCommand 之間不保證順序（RELIABLE 不排序，PacketTypes.java:518），一律比序號
function DropWatch.claim(playerObj, args)
    local seq = type(args) == "table" and int(args.seq)
    if not seq or Cleaner.getOption("TouchTraceEnabled") == false then return end
    local state, id = stateFor(playerObj)
    local now = getTimestampMs()
    state.tokens = math.min(BURST, state.tokens + math.max(0, now - state.at) / REFILL_MS)
    state.at = now
    if state.tokens < 1 then return end
    state.tokens = state.tokens - 1
    if seq <= state.seq then return end
    state.seq = seq
    -- 上一批可能剛落地、還沒等到 tick：先對完帳，再一律換成這一批
    if state.claim then settle(id, state, nil) end
    state.claim = nil

    local claim, reason = register(playerObj, args)
    if not claim then
        if Cleaner.getOption("DebugMenuEnabled") == true then
            Cleaner.log("drop_intent_miss", playerObj:getUsername(), playerObj:getX(), playerObj:getY(),
                playerObj:getZ(), reason)
        end
        return
    end
    claim.seq, claim.expires = seq, now + TTL_MS
    claim.shared = not claim.own and sharesSquare(claim, whoStandsWhere())
    -- 兩人登記同一件：分不清是誰搬成的，兩邊都不記；其中一邊取消也不補認
    for _, other in pairs(states) do
        if other ~= state and other.claim then
            for itemId, entry in pairs(claim.byId) do
                local rival = other.claim.byId[itemId]
                if rival then rival.contested, entry.contested = true, true end
            end
        end
    end
    state.claim = claim
end

function DropWatch.cancel(playerObj, args)
    local seq = type(args) == "table" and int(args.seq)
    if not seq then return end
    local state, id = stateFor(playerObj)
    -- 取消比登記先到：記下序號，那一批晚到就不收
    if seq > state.seq then state.seq = seq end
    if state.claim and state.claim.seq <= seq then
        -- 收到取消時可能已經落地：先對完帳再清
        settle(id, state, nil)
        state.claim = nil
    end
end

local function onTick()
    local gone, where
    for id, state in pairs(states) do
        if state.claim then
            -- 每個 tick 只看一次大家站在哪，全部登記共用
            if not state.claim.own then where = where or whoStandsWhere() end
            local ok, err = pcall(settle, id, state, where)
            if not ok then Cleaner.log("drop_watch_error", state.player:getUsername(), 0, 0, 0, err) end
        elseif getPlayerByOnlineID(id) ~= state.player then
            gone = id
        end
    end
    if gone then states[gone] = nil end
end

Events.OnTick.Add(onTick)
