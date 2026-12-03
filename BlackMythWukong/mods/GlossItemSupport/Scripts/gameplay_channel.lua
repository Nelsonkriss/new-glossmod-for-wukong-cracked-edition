-- The overlay sends one request for a specific player session and operation.
-- All Unreal operations in the registered modules run on the game thread.
local function channel(directory, name, session)
    local statePath = directory .. "/" .. name .. "-state.txt"
    local requestPath = directory .. "/" .. name .. "-request.txt"
    local loaded, module = pcall(dofile, directory .. "/Scripts/" .. name .. ".lua")
    if not loaded then print("[GlossTrainer] " .. name .. ": " .. tostring(module) .. "\n") end
    local serial = 0
    local token, lastRecord, lastPawn, lastKey
    local acknowledged, result = "-", ""
    local function rotate()
        serial = serial + 1
        token = session .. "-" .. serial
    end
    rotate()

    local function publish(ready, message, data)
        local detail = tostring(message or ""):gsub("[\r\n]", " "):sub(1, 1024)
        local record = string.format("%s %d %s %s\n%s\n%s\n%s\n", token, os.time(),
            ready and "ready" or "waiting", acknowledged, detail, data or "", token)
        if record == lastRecord then return end
        local file = io.open(statePath, "wb")
        if file then
            local ok = file:write(record)
            if file:close() and ok then lastRecord = record end
        end
    end

    return function(pawn, controller, key)
        if not loaded then publish(false, "Could not load the " .. name .. " module.") return end
        if lastKey ~= key or (lastPawn and not lastPawn:IsValid()) then
            if lastPawn and module.onLost then pcall(module.onLost) end
            lastKey, lastPawn, result = key, pawn, ""
            rotate()
        end
        if not pawn then publish(false, "Load a playable character.") return end
        local ok, data, detail = pcall(module.snapshot, pawn, controller)
        local ready = ok and type(data) == "string" and #data <= 32768 and not data:find("[\r\n]")
        if not ready then
            publish(false, ok and (detail or "Game function unavailable.") or tostring(data))
            return
        end
        local input = io.open(requestPath, "rb")
        if input then
            local line = input:read(2305)
            input:close()
            local id, stamp, command
            if line and #line <= 2304 then
                id, stamp, command = line:match("^([%w_-]+) (%d+) ([^\r\n]+)\n$")
            end
            if id == token then
                acknowledged = token
                rotate()
                os.remove(requestPath)
                local age = os.time() - tonumber(stamp)
                if age >= 0 and age <= 4 and #command <= 2048 then
                    local ran, success, info = pcall(module.execute, command, pawn, controller)
                    if not ran then
                        result = "Request failed: " .. tostring(success)
                    else
                        result = info or (success and "Request processed." or "The game rejected the request.")
                    end
                else
                    result = "Request expired."
                end
            end
        end
        publish(true, result ~= "" and result or detail or "Connected.", data)
    end
end
return channel
