local M = {}
local rows, targets = "", {}
local function position(actor)
    local v = actor:K2_GetActorLocation()
    return v.X, v.Y, v.Z
end
local function coordinate(s)
    local n = tonumber(s)
    return n and math.abs(n) < 1e8 and n
end
function M.snapshot(pawn)
    local x,y,z = position(pawn)
    return string.format("%.9f %.9f %.9f%s", x,y,z,rows)
end
local function move(pawn,x,y,z)
    if not (x and y and z) then return false, "Invalid coordinates." end
    local api = StaticFindObject("/Script/UnrealExtent.Default__GSE_ActorFuncLib")
    if not api or not api:IsValid() then return false, "Movement function unavailable." end
    api:SetActorLocationSimple(pawn, {X=x,Y=y,Z=z}, false, 1)
    local a,b,c = position(pawn)
    local moved = math.abs(a-x)<2 and math.abs(b-y)<2 and math.abs(c-z)<2
    return moved, moved and "Position verified." or "The game did not move to these coordinates."
end
local function nearby(pawn)
    local currentWorld = pawn:GetWorld():GetFullName()
    local objects, records = {}, {}
    local actors = FindAllOf("Actor") or {}
    for _, actor in ipairs(actors) do
        if actor:IsValid() then
            local name = actor:GetFName():ToString()
            local lower = name:lower()
            local match = false
            for _,needle in ipairs({"interact","treasure","chest","rebirth","collect","herb","pick","npc","drop"}) do
                if lower:find(needle,1,true) then match=true; break end
            end
            if match and actor:GetWorld():IsValid() and actor:GetWorld():GetFullName()==currentWorld then
                local x,y,z = position(actor)
                objects[#objects+1]=actor
                records[#records+1]=string.format("|%d %.3f %.3f %.3f %s",#objects,x,y,z,name:gsub("[|%c]"," "):sub(1,100))
                if #objects>=150 then break end
            end
        end
    end
    rows,targets = table.concat(records),objects
    return true, string.format("%d scene objects found.",#objects)
end
function M.onLost() rows,targets="",{} end
function M.execute(command,pawn,controller)
    if command=="position" then return true,"Current position read." end
    if command=="objects" then return nearby(pawn) end
    local id=command:match("^object (%d+)$")
    if id then
        local actor=targets[tonumber(id)]
        if not actor or not actor:IsValid() or actor:GetWorld():GetFullName()~=pawn:GetWorld():GetFullName() then
            return false,"Object is no longer present."
        end
        return move(pawn,position(actor))
    end
    local a,b,c=command:match("^move (%S+) (%S+) (%S+)$")
    if a then return move(pawn,coordinate(a),coordinate(b),coordinate(c)) end
    local scene=command:match("^scene (%d+)$")
    if not scene then scene,a,b,c=command:match("^landmark (%d+) (%S+) (%S+) (%S+)$") end
    if not scene or #scene>5 then return false,"Unknown travel destination." end
    local cmd="b.teleportToLevelPosition "..tonumber(scene)
    if a then
        a,b,c=coordinate(a),coordinate(b),coordinate(c)
        if not (a and b and c) then return false,"Invalid landmark." end
        cmd=cmd..string.format(" %.9f %.9f %.9f 0 0 0",a,b,c)
    end
    local api=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not api or not api:IsValid() then return false,"Scene travel function unavailable." end
    api:ExecuteConsoleCommand(pawn,cmd,controller)
    return true,"Scene travel requested."
end
return M
