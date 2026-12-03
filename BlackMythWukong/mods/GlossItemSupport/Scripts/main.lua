local helpers = require("UEHelpers")
local source = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/")
local modDirectory = assert(source:match("^(.*)/[Ss]cripts/[^/]+$"),
    "GlossItemSupport must be loaded from its Scripts directory")
local statePath = modDirectory .. "/state.txt"
local requestPath = modDirectory .. "/request.txt"
local libraryPath = "/Script/b1-Managed.Default__BGUFunctionLibraryManaged"
local grantPath = "/Script/b1-Managed.BGUFunctionLibraryManaged:RunScriptGM"
local session = string.format("%d-%08x", os.time(), math.random(0, 0x7fffffff))
local loadChannel = dofile(modDirectory .. "/Scripts/gameplay_channel.lua")
local travelChannel = loadChannel(modDirectory, "travel", session)
local formsChannel = loadChannel(modDirectory, "forms", session)
local sequence, token, status = 0, nil, "waiting"
local previousKey, previousPawn, lastState = nil, nil, nil

local function rotate()
    sequence = sequence + 1
    token = session .. "-" .. sequence
end

local function publish()
    local line = string.format("%s %d %s\n", token, os.time(), status)
    if line == lastState then return end
    local file = io.open(statePath, "wb")
    if file then
        local wrote = file:write(line)
        if file:close() and wrote then lastState = line end
    end
end

local function activePlayer()
    local controller = helpers.GetPlayerController()
    if not controller or not controller:IsValid() or not controller:IsLocalPlayerController() then return end
    local pawn = controller.Pawn
    if not pawn or not pawn:IsValid() then return end
    return pawn, controller, pawn:GetFullName()
end

local function activeContext(pawn, key)
    if not pawn then return end
    local managed = StaticFindObject(libraryPath)
    if not managed or not managed:IsValid() then return nil, nil, "unavailable" end
    local grant = StaticFindObject(grantPath)
    if not grant or not grant:IsValid() then return nil, nil, "unavailable" end
    return pawn, managed, key
end

local function readRequest()
    local file = io.open(requestPath, "rb")
    if not file then return end
    local line = file:read(257)
    file:close()
    if not line or #line > 256 then return end
    return line:match("^([%w_-]+) (%d+) (%a+) (%d+) (%d+)\n$")
end

local function tick()
    local found, active, controller, identity = pcall(activePlayer)
    if not found then active, controller, identity = nil, nil, nil end
    travelChannel(active, controller, identity)
    formsChannel(active, controller, identity)
    local ok, pawn, managed, key = pcall(activeContext, active, identity)
    if not ok or not pawn then
        local reason = ok and (key or "waiting") or "unavailable"
        if status ~= reason or not token then rotate() end
        status, previousPawn, previousKey = reason, nil, nil
        publish()
        return
    end
    if key ~= previousKey or not previousPawn or not previousPawn:IsValid() then
        previousKey, previousPawn, status = key, pawn, "ready"
        rotate()
    end
    local requestedToken, timestamp, operation, id, count = readRequest()
    if requestedToken == token then
        -- Retire the token before dispatch. A stale file or failed reply cannot replay it.
        rotate()
        os.remove(requestPath)
        status = "failed"
        local age = os.time() - tonumber(timestamp)
        id, count = tonumber(id), tonumber(count)
        if age >= 0 and age <= 4 and id >= 1 and id <= 2147483647 and count >= 1 and count <= 999999 then
            local command
            if operation == "item" then command = string.format("AddItem %d %d", id, count) end
            if operation == "spell" then command = string.format("AddSpell %d", id) end
            if command then
                local sent = pcall(function() managed:RunScriptGM(command, pawn) end)
                status = sent and "dispatched" or "failed"
            end
        end
    end
    publish()
end

rotate()
publish()
LoopInGameThreadWithDelay(500, tick)
