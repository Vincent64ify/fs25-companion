-- Vehicles.lua
-- Every vehicle on the map, twice per second (vehicleSystem.vehicles,
-- Phase 0): pose, name, owner, AI state (and the worker's job), whether it
-- has an engine and whether it hangs on another vehicle. The vehicle the
-- player controls also gets the dashboard detail (motor, fuel and its use,
-- DEF, cruise control, lights, fill levels, PTO, implements with their
-- hitch position, and its brand and shop category for the Vehicle screen's
-- card; for the Implement screen each implement's working speed limit,
-- working width and a combine's crop; for the Vehicle screen the pallets
-- and bigbags on its forks and hooks, the vehicle nearby that takes the
-- load).
--
-- The spec field names come from the old telemetry mod (which read them
-- through the pipe) and from the FS22 script docs (T6: fuel use, DEF,
-- cruise, fill units, PTO, hitch, AI job); all are guarded, and the T6
-- ones are not verified in FS25 yet.
--
-- Split by part (specs/0009): collectors/vehicles/ Fill, Motor, Tools and
-- Loader, loaded before this file, share their pieces through
-- Companion.VehicleParts.

Companion = Companion or {}
Companion.Collectors = Companion.Collectors or {}

local Api = Companion.Api
local Geo = Companion.Geo
local VehicleState = Companion.VehicleState
local Parts = Companion.VehicleParts or {}
Companion.VehicleParts = Parts

-- vehicle id -> full name; names don't change, and there may be many
-- vehicles. Cleared per map by reset().
local names = {}

local function vehicleName(vehicle)
    local name = names[vehicle.id]
    if name == nil then
        name = Api.tryCall(vehicle, "getFullName") or false
        names[vehicle.id] = name
    end
    return name or nil
end

-- vehicle id -> brand and shop category, from the store item its config
-- file belongs to (unverified, guarded). Cleared per map by reset().
local storeInfos = {}

local function storeInfo(vehicle)
    local key = vehicle.id or vehicle
    local info = storeInfos[key]
    if info ~= nil then
        return info
    end
    info = {}
    local store = g_storeManager
    local item = type(vehicle.configFileName) == "string"
        and Api.tryCall(store, "getItemByXMLFilename", vehicle.configFileName) or nil
    if type(item) == "table" then
        local brand = item.brandIndex ~= nil and Api.tryCall(g_brandManager, "getBrandByIndex", item.brandIndex) or nil
        if type(brand) == "table" and type(brand.title) == "string" and brand.name ~= "NONE" then
            info.brand = brand.title
        end
        if type(item.categoryName) == "string" then
            info.category = item.categoryName
            local category = Api.tryCall(store, "getCategoryByName", item.categoryName)
            if type(category) == "table" and type(category.title) == "string" then
                info.categoryTitle = category.title
            end
        end
    end
    storeInfos[key] = info
    return info
end

Parts.vehicleName = vehicleName
Parts.storeInfo = storeInfo

-- The experimental theme's Harvester page (specs/0023) -----------------------
-- A combine's trailers in reach and its pipe. The fill units' calls are
-- verified (getFillUnitAllowsFillType, getFillUnitFreeCapacity); the pipe's
-- target goes through Api.pipeTarget (unverified).

-- a trailer is in reach this close to the combine, metres; at most this many
local REACH_M = 300
local MAX_TRAILERS = 3
-- without the pipe's target from the game: under the pipe this close, pipe out
local UNDER_PIPE_M = 4
-- Dischargeable.DISCHARGE_STATE_OFF
local DISCHARGE_OFF = 0

-- the fill type index the grain tank takes: what's in it, else the crop the
-- combine threshed last (FruitTypeManager's fill type for it); nil unknown
local function tankFillType(vehicle)
    local unknown = type(FillType) == "table" and FillType.UNKNOWN or 0
    local units = vehicle.spec_fillUnit ~= nil and vehicle.spec_fillUnit.fillUnits or nil
    local first = type(units) == "table" and units[1] or nil
    local fillType = Api.tryCall(vehicle, "getFillUnitFillType", 1)
    if type(fillType) ~= "number" and type(first) == "table" then
        fillType = first.fillType
    end
    local level = Api.tryCall(vehicle, "getFillUnitFillLevel", 1)
    if type(level) ~= "number" and type(first) == "table" then
        level = first.fillLevel
    end
    if type(fillType) == "number" and fillType ~= unknown and (level or 0) > 0 then
        return fillType
    end
    local fruit = vehicle.spec_combine.lastValidInputFruitType
    local desc = type(fruit) == "number" and Api.tryCall(g_fruitTypeManager, "getFillTypeByFruitTypeIndex", fruit) or nil
    return type(desc) == "table" and type(desc.index) == "number" and desc.index or nil
end

-- the fill units of a trailer that take the fill type, as its own fills
local function takingFills(object, fillType)
    local out = {}
    for _, f in ipairs(Parts.fillLevels(object) or {}) do
        if Api.tryCall(object, "getFillUnitAllowsFillType", f.unit, fillType) == true then
            out[#out + 1] = f
        end
    end
    return out
end

-- harvest {trailers, pipe} for a combine (spec_combine), else nil: up to
-- three of the farm's vehicles within 300 m whose fill units take the
-- tank's crop, not in the combine's own rig, nearest first; underPipe on
-- the one the pipe pours into (the pipe out)
local function harvestOf(vehicle, all)
    if type(vehicle.spec_combine) ~= "table" then
        return nil
    end
    local pipe = vehicle.spec_pipe
    local pipeOut = type(pipe) == "table" and type(pipe.targetState) == "number" and pipe.targetState > 1
    local state = Api.tryCall(vehicle, "getDischargeState")
    if type(state) ~= "number" and type(vehicle.spec_dischargeable) == "table" then
        state = vehicle.spec_dischargeable.currentDischargeState
    end
    local out = { trailers = {}, pipe = { over = false, discharging = type(state) == "number" and state ~= DISCHARGE_OFF } }
    local fillType = tankFillType(vehicle)
    if fillType == nil then
        return out
    end
    local root = VehicleState.rootOf(vehicle)
    local farmId = Api.tryCall(vehicle, "getOwnerFarmId")
    local found = {}
    for _, object in ipairs(all) do
        if object.isDeleted ~= true and object ~= vehicle and VehicleState.rootOf(object) ~= root
            and not Parts.isPalletOrBag(object) and Api.tryCall(object, "getOwnerFarmId") == farmId then
            local d = Parts.distanceBetween(vehicle, object)
            if d ~= nil and d <= REACH_M and Parts.acceptingUnit(object, fillType) ~= nil then
                found[#found + 1] = { object = object, d = d }
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    local known, target, via = false, nil, nil
    if pipeOut then
        known, target, via = Api.pipeTarget(vehicle)
    end
    -- which of Api.pipeTarget's names found it, once each, for GAME-API.md
    local logged = Companion.Collectors.Vehicles.pipeVia
    if via ~= nil and logged ~= nil and not logged[via] then
        logged[via] = true
        print("[FS25_Companion] pipe target via " .. via)
    end
    for i = 1, math.min(#found, MAX_TRAILERS) do
        local f = found[i]
        local under = pipeOut and (known and f.object == target or not known and f.d <= UNDER_PIPE_M)
        out.trailers[i] = {
            id = f.object.id,
            distance = Geo.round(f.d, 1),
            fills = takingFills(f.object, fillType),
            underPipe = under,
        }
        out.pipe.over = out.pipe.over or under
    end
    return out
end

local function vehicleEntry(vehicle, detailed, all)
    local entry = Geo.nodePose(vehicle.rootNode)
    if entry == nil then
        return nil
    end
    entry.id = vehicle.id
    entry.typeName = vehicle.typeName
    entry.name = vehicleName(vehicle)
    entry.farmId = Api.tryCall(vehicle, "getOwnerFarmId")
    entry.isAI = Api.tryCall(vehicle, "getIsAIActive") == true
    if entry.isAI then
        entry.ai = Parts.aiOf(vehicle)
    end
    entry.propertyState = vehicle.propertyState
    local motorized = vehicle.spec_motorized
    entry.motorized = motorized ~= nil
    if motorized ~= nil then
        entry.speed = Parts.speedKmh(vehicle, motorized)
    end
    -- an implement or trailer hitched to something: the PDA draws only
    -- the vehicle pulling it
    entry.attached = Api.tryCall(vehicle, "getAttacherVehicle") ~= nil
    if detailed then
        Parts.motorDetail(vehicle, entry)
        entry.cruise = VehicleState.cruise(vehicle)
        entry.lights = VehicleState.lights(vehicle)
        entry.wear = Parts.wearOf(vehicle)
        entry.operatingHours = Parts.operatingHours(vehicle)
        entry.mass = Geo.round(Api.tryCall(vehicle, "getTotalMass", false), 2)
        local info = storeInfo(vehicle)
        entry.brand = info.brand
        entry.category = info.category
        entry.categoryTitle = info.categoryTitle
        local implements = {}
        Parts.collectImplements(vehicle, 1, implements)
        entry.implements = implements
        entry.pto = Parts.anyPto(implements)
        entry.fills = Parts.fillLevels(vehicle)
        -- the Implement screen: a combine's crop, and the rig's speed
        -- limit while something works
        entry.crop = Parts.cropOf(vehicle)
        entry.speedLimit = Parts.speedLimitOf(vehicle, true)
        -- the trail and Area (specs/0013): a self-propelled sprayer's boom
        -- is the vehicle's own, read as a tool's (nil on a tractor)
        entry.workWidth = Parts.workWidthOf(vehicle)
        entry.workSpans = Parts.workSpansOf(vehicle, vehicle)
        entry.spraySpans = Parts.spraySpansOf(vehicle, vehicle)
        -- the Harvester screen: worked area and Precision Farming's yield
        entry.hectares = Parts.hectaresOf(vehicle)
        entry.yield = Parts.yieldOf(vehicle)
        -- the Vehicle screen: what's on the loader, where it goes
        Parts.loaderDetail(vehicle, entry, all or {})
        -- the experimental theme's Harvester page (specs/0023)
        entry.harvest = harvestOf(vehicle, all or {})
    end
    return entry
end

local function idLess(a, b)
    local ta, tb = type(a.id), type(b.id)
    if ta ~= tb then
        return ta < tb
    end
    return a.id < b.id
end

Companion.Collectors.Vehicles = {
    topic = "vehicles",
    interval = 500,
    -- the names Api.pipeTarget found a target by, logged once a session
    pipeVia = {},
    reset = function()
        names = {}
        storeInfos = {}
        Parts.resetFill()
        Parts.resetLoader()
    end,
    collect = function(ctx)
        local data = { vehicles = {} }
        local controlled = Api.controlledVehicle()
        local system = g_currentMission.vehicleSystem
        local all = Api.listOf(system ~= nil and system.vehicles or nil)
        local listed = false
        for _, vehicle in ipairs(all) do
            if vehicle.isDeleted ~= true and vehicle.id ~= nil then
                local entry = vehicleEntry(vehicle, vehicle == controlled, all)
                if entry ~= nil then
                    data.vehicles[#data.vehicles + 1] = entry
                    if vehicle == controlled then
                        data.controlledId = entry.id
                        listed = true
                    end
                end
            end
        end
        if controlled ~= nil and not listed then
            local entry = vehicleEntry(controlled, true, all)
            if entry ~= nil then
                data.vehicles[#data.vehicles + 1] = entry
                data.controlledId = entry.id
            end
        end
        table.sort(data.vehicles, idLess)
        return data
    end,
}
