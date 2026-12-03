local M = {}
local spellIds = {5001,5004,5006,5008,5014,5016,5017,5018,5019,5024}
local allowed = {}
for _,id in ipairs(spellIds) do allowed[id] = true end
local helperPath = "/Script/b1-Managed.Default__AutoTestHelperLib"
local unitsPath = "/Script/b1-Managed.Default__BGUFunctionLibraryCS"
local managedPath = "/Script/b1-Managed.Default__BGUFunctionLibraryManaged"
local cacheTime, cachedPawn, ownedList, equipped = -1, nil, "", 0
local session

local function library(path)
    local object = StaticFindObject(path)
    if object and object:IsValid() then return object end
end
local function readSpells(helper,pawn)
    local owned = {}
    equipped = 0
    for _,id in ipairs(spellIds) do
        if helper:HasSpell(pawn,id) then
            owned[#owned+1] = tostring(id)
            if helper:IsEquippingSpell(pawn,id) then equipped = id end
        end
    end
    ownedList = table.concat(owned," ")
end
local function formIdentity(pawn,units)
    -- Some builds return zero for a playable Wukong. The pawn class still
    -- identifies the active form when the resource ID isn't exposed.
    local resource = tonumber(units:BGUGetResID(pawn)) or 0
    return pawn:GetClass():GetFullName() .. "|" .. resource, resource
end
function M.snapshot(pawn,controller)
    local helper,units = library(helperPath),library(unitsPath)
    if not helper or not units then return nil,"Transformation spell functions are unavailable." end
    local identity,res = formIdentity(pawn,units)
    local name = pawn:GetFullName()
    local now = os.time()
    if name~=cachedPawn or now>=cacheTime+3 then
        readSpells(helper,pawn)
        cacheTime,cachedPawn = now,name
    end
    local phase = "idle"
    if session then
        if controller:GetWorld():GetFullName()~=session.world then
            session=nil
        elseif identity~=session.original then
            session.changed=true
            phase="active"
        elseif session.changed or now-session.requested>=6 then
            session=nil
        else
            phase="casting"
        end
    end
    return string.format("%s %d %d %s",phase,equipped,res,ownedList)
end
function M.execute(command,pawn,controller)
    local helper,units = library(helperPath),library(unitsPath)
    if not helper or not units then return false,"Game spell functions unavailable." end
    local identity = formIdentity(pawn,units)
    if command=="restore" then
        if not session or identity==session.original or controller:GetWorld():GetFullName()~=session.world then
            return false,"No active transformation from this menu."
        end
        helper:CastSpell(pawn,4)
        return true,"Return to Wukong requested."
    end
    local id=tonumber(command:match("^cast (%d+)$"))
    if session or not id or not allowed[id] or not helper:HasSpell(pawn,id) then
        return false,"Select an owned transformation while in your normal form."
    end
    if not helper:IsEquippingSpell(pawn,id) then
        local managed=library(managedPath)
        if not managed then return false,"Spell equip command unavailable." end
        managed:RunScriptGM("SetSpell "..id,pawn)
        cacheTime=-1
        if not helper:IsEquippingSpell(pawn,id) then
            return false,"Equip this spell at a Keeper's Shrine and try again."
        end
    end
    local world=controller:GetWorld():GetFullName()
    helper:CastSpell(pawn,4) -- SpellType.BianShen
    session={original=identity,world=world,requested=os.time()}
    return true,"Cast requested. Transformation uses the game's normal cooldown."
end
return M
