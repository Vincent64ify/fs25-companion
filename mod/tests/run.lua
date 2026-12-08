-- run.lua
-- Offline tests for the mod's pure parts: the JSON encoder, the heading
-- maths, the transport (writes and rotation), the scheduler (isolation of
-- failing collectors, resend after rotation), the collectors and the
-- command reader against a stubbed game API.
--
-- Runs under plain Lua 5.1+ from the repository root (set TMP_DIR to keep
-- scratch files out of the system temp folder):
--     lua mod/tests/run.lua
-- or through pytest (mod/tests/test_lua.py, needs `pip install lupa`).

local MOD_ROOT = MOD_ROOT or "mod/"

local function load(rel)
    dofile(MOD_ROOT .. rel)
end

-- the vehicles collector and its parts (specs/0009), in modDesc.xml's order
local function loadVehicles()
    for _, part in ipairs({ "Fill", "Motor", "Tools", "Loader" }) do
        load("src/collectors/vehicles/" .. part .. ".lua")
    end
    load("src/collectors/Vehicles.lua")
end

Companion = nil
load("src/Json.lua")
load("src/Geo.lua")
load("src/Api.lua")
load("src/Transport.lua")
load("src/Scheduler.lua")
load("src/state/Lights.lua")
load("src/state/Motor.lua")
load("src/state/Tools.lua")
load("src/state/Rig.lua")
load("src/state/Steering.lua")
load("src/Commands.lua")
load("src/SteeringCommands.lua")

local Json, Geo, Transport, Scheduler =
    Companion.Json, Companion.Geo, Companion.Transport, Companion.Scheduler

local tests, failures = {}, {}

local function test(name, fn)
    tests[#tests + 1] = { name = name, fn = fn }
end

local function eq(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s",
            label or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function near(actual, expected, label)
    if actual == nil or math.abs(actual - expected) > 1e-6 then
        error(string.format("%s: expected %s, got %s",
            label or "value", tostring(expected), tostring(actual)), 2)
    end
end

local tmpCount = 0
local function tmpPath()
    if TMP_DIR == nil then
        return os.tmpname()
    end
    tmpCount = tmpCount + 1
    return TMP_DIR .. "/stream_" .. tmpCount .. ".ndjson"
end

local function readFile(path)
    local f = assert(io.open(path, "r"))
    local text = f:read("*a")
    f:close()
    return text
end

local function lines(text)
    local out = {}
    for line in text:gmatch("[^\n]+") do
        out[#out + 1] = line
    end
    return out
end

-- Json ---------------------------------------------------------------------

test("json scalars", function()
    eq(Json.encode(nil), "null")
    eq(Json.encode(true), "true")
    eq(Json.encode(false), "false")
    eq(Json.encode(42), "42")
    eq(Json.encode(-3), "-3")
    eq(Json.encode(1.5), "1.5")
    eq(Json.encode(0 / 0), "null", "NaN")
    eq(Json.encode(math.huge), "null", "inf")
    eq(Json.encode(-math.huge), "null", "-inf")
end)

test("json string escaping", function()
    eq(Json.encode('a"b\\c'), '"a\\"b\\\\c"')
    eq(Json.encode("line\nnext\ttab"), '"line\\nnext\\ttab"')
    eq(Json.encode("\1"), '"\\u0001"')
    eq(Json.encode("Solek é"), '"Solek é"', "utf-8 passes through")
end)

-- %c follows the C locale: under a UTF-8 one (macOS) it caught 0x96, the
-- second byte of Ö, and split the character (code review F5)
test("json escaping keeps every byte above 0x1f, in any locale", function()
    local high = {}
    for b = 0x20, 0xff do
        if b ~= 0x22 and b ~= 0x5c then high[#high + 1] = string.char(b) end
    end
    high = table.concat(high)
    local old = os.setlocale and os.setlocale(nil, "ctype")
    for _, locale in ipairs({ "C", "en_US.UTF-8", "C.UTF-8", ".UTF8" }) do
        if os.setlocale == nil or os.setlocale(locale, "ctype") ~= nil then
            eq(Json.encode("PÖTTINGER"), '"PÖTTINGER"', locale)
            eq(Json.encode("日本 🚜"), '"日本 🚜"', locale)
            eq(Json.encode(high), '"' .. high .. '"', locale)
            eq(Json.encode("\0\31\b\f\n\r\t"), '"\\u0000\\u001f\\b\\f\\n\\r\\t"', locale)
        end
    end
    if old ~= nil then os.setlocale(old, "ctype") end
end)

test("json arrays and objects", function()
    eq(Json.encode({}), "[]")
    eq(Json.encode({ 1, 2, 3 }), "[1,2,3]")
    eq(Json.encode({ b = 1, a = { x = true } }), '{"a":{"x":true},"b":1}')
    eq(Json.encode({ [1] = "a", [3] = "c" }), '{"1":"a","3":"c"}', "sparse")
    eq(Json.encode({ ["2"] = 5 }), '{"2":5}', "string number keys")
    eq(Json.encode({ f = function() end }), '{"f":null}')
end)

-- Geo ----------------------------------------------------------------------

test("heading convention: 0 = north (-Z), clockwise", function()
    near(Geo.headingFromDirection(0, -1), 0, "north")
    near(Geo.headingFromDirection(1, 0), 90, "east")
    near(Geo.headingFromDirection(0, 1), 180, "south")
    near(Geo.headingFromDirection(-1, 0), 270, "west")
    near(Geo.headingFromDirection(1, -1), 45, "north-east")
    eq(Geo.headingFromDirection(0, 0), nil, "no direction")
    eq(Geo.roundHeading(359.96), 0, "rounding wraps to 0")
    eq(Geo.roundHeading(359.94), 359.9)
end)

test("node pose uses the forward vector", function()
    getWorldTranslation = function() return 10.123, 50, -20.456 end
    localDirectionToWorld = function() return 0.84871709346771, 0, -0.52825945615768 end
    local pose = Geo.nodePose(1234)
    eq(pose.x, 10.12)
    eq(pose.z, -20.46)
    -- value recorded in Phase 0 (fixture seq 37): hdg 58.1
    eq(pose.heading, 58.1)
    eq(Geo.nodePose(0), nil, "no node")
    eq(Geo.nodePose(nil), nil, "nil node")
end)

-- Transport ----------------------------------------------------------------

test("transport writes one envelope per line with a contiguous seq", function()
    local path = tmpPath()
    local t = Transport.new(path)
    assert(t:open())
    t:send("player", 1000, { x = 1 })
    t:send("env", 1001, { day = 3 })
    eq(t:flush(), false, "no rotation")
    t:close()
    local ls = lines(readFile(path))
    eq(#ls, 2)
    eq(ls[1], '{"data":{"x":1},"seq":1,"t":1000,"topic":"player","v":1}')
    eq(ls[2], '{"data":{"day":3},"seq":2,"t":1001,"topic":"env","v":1}')
    os.remove(path)
end)

test("transport rotates by truncating and keeps counting seq", function()
    local path = tmpPath()
    local t = Transport.new(path, 100)
    assert(t:open())
    t:send("player", 1, { pad = string.rep("x", 80) })
    eq(t:flush(), true, "rotated")
    eq(t.rotations, 1)
    eq(readFile(path), "", "file truncated")
    t:send("hello", 2, { sessionId = "s" })
    eq(t:flush(), false)
    t:close()
    local ls = lines(readFile(path))
    eq(#ls, 1)
    assert(ls[1]:find('"seq":2', 1, true), "seq continues after rotation")
    os.remove(path)
end)

test("transport rotates at 8 MB by default", function()
    eq(Transport.new("x").maxBytes, 8 * 1024 * 1024)
end)

test("transport open fails cleanly", function()
    local t = Transport.new("/nonexistent-dir/x/stream.ndjson")
    local ok = t:open()
    eq(ok, false)
    eq(t:isOpen(), false)
    t:send("player", 1, {})
    eq(t:flush(), false, "flush without a file is a no-op")
end)

-- Scheduler ----------------------------------------------------------------

local function fakeTransport()
    return {
        sent = {},
        send = function(self, topic, t, data)
            self.sent[#self.sent + 1] = { topic = topic, t = t, data = data }
        end,
    }
end

test("scheduler runs each collector at its interval", function()
    local tr = fakeTransport()
    local s = Scheduler.new(tr, function() end)
    local n = 0
    s:add({ topic = "fast", interval = 100, collect = function() n = n + 1; return { n = n } end })
    s:add({ topic = "slow", interval = 1000, collect = function() return {} end })
    local ctx = { time = 0 }
    for _ = 1, 20 do
        s:update(50, ctx) -- 1 s total
    end
    local counts = {}
    for _, m in ipairs(tr.sent) do
        counts[m.topic] = (counts[m.topic] or 0) + 1
    end
    eq(counts.fast, 11, "fast topic at 10 Hz, plus the first update")
    eq(counts.slow, 2, "slow topic on the first update and at 1 s")
end)

test("scheduler isolates a failing collector and logs once", function()
    local tr = fakeTransport()
    local logs = {}
    local s = Scheduler.new(tr, function(msg) logs[#logs + 1] = msg end)
    local broken = true
    s:add({ topic = "bad", interval = 100, collect = function()
        if broken then
            error("attempt to index nil")
        end
        return { ok = true }
    end })
    s:add({ topic = "good", interval = 100, collect = function() return { ok = true } end })
    local ctx = { time = 0 }
    for _ = 1, 5 do
        s:update(100, ctx)
    end
    eq(#tr.sent, 5, "good topic kept going")
    eq(#logs, 1, "failure logged once")
    assert(logs[1]:find("topic bad failed", 1, true), logs[1])
    broken = false
    s:update(100, ctx)
    eq(#logs, 2)
    assert(logs[2]:find("recovered", 1, true), logs[2])
end)

test("scheduler skips nil data and emits on demand", function()
    local tr = fakeTransport()
    local s = Scheduler.new(tr, function() end)
    s:add({ topic = "hello", interval = nil, collect = function() return { hi = 1 } end })
    s:add({ topic = "notyet", interval = 100, collect = function() return nil end })
    local ctx = { time = 7 }
    s:update(500, ctx)
    eq(#tr.sent, 0, "hello is never scheduled; nil data is not sent")
    s:emit("hello", ctx)
    eq(#tr.sent, 1)
    eq(tr.sent[1].topic, "hello")
    eq(tr.sent[1].t, 7)
end)

test("scheduler runs a collector at once when it says it changed", function()
    local tr = fakeTransport()
    local logs = {}
    local s = Scheduler.new(tr, function(msg) logs[#logs + 1] = msg end)
    local change, calls = false, 0
    s:add({ topic = "list", interval = 1000,
        changed = function()
            calls = calls + 1
            if change == "throw" then
                error("no list")
            end
            return change
        end,
        collect = function() return {} end })
    local ctx = { time = 0 }
    s:update(16, ctx)
    eq(#tr.sent, 1, "the first update, as always")
    eq(calls, 0, "changed isn't asked on a frame that runs anyway")
    for _ = 1, 10 do
        s:update(16, ctx)
    end
    eq(#tr.sent, 1, "no change: nothing")
    eq(calls, 10, "asked every frame")
    change = true
    s:update(16, ctx)
    eq(#tr.sent, 2, "a change: sent that frame")
    change = false
    for _ = 1, 62 do
        s:update(16, ctx)
    end
    eq(#tr.sent, 2, "the interval starts again from the change: 992 ms")
    s:update(16, ctx)
    eq(#tr.sent, 3, "and runs 1 s after it")
    change = "throw"
    s:update(16, ctx)
    s:update(16, ctx)
    eq(#tr.sent, 3, "a failing changed is no change")
    eq(#logs, 1, "logged once")
    assert(logs[1]:find("topic list changed failed", 1, true), logs[1])
end)

test("scheduler sends an onChange topic only when its data changed", function()
    local tr = fakeTransport()
    local s = Scheduler.new(tr, function() end)
    local value = 1
    s:add({ topic = "hello", interval = nil, collect = function() return { hi = 1 } end })
    s:add({ topic = "slow", interval = 100, onChange = true,
        collect = function() return { items = { { id = "a", n = value } } } end })
    local ctx = { time = 0 }
    for _ = 1, 10 do
        s:update(100, ctx)
    end
    eq(#tr.sent, 1, "the same data is sent once")
    value = 2
    s:update(100, ctx)
    eq(#tr.sent, 2, "a change is sent at the next run")
    eq(tr.sent[2].data.items[1].n, 2)
    s:update(100, ctx)
    eq(#tr.sent, 2, "and not again")
    s:resend(ctx)
    eq(#tr.sent, 4, "after a rotation: hello, then the last data")
    eq(tr.sent[4].topic, "slow")
    eq(tr.sent[4].data.items[1].n, 2)
    s:update(100, ctx)
    eq(#tr.sent, 4, "still unchanged after the resend")
end)

test("scheduler resets collectors and resends the last data after a rotation", function()
    local tr = fakeTransport()
    local s = Scheduler.new(tr, function() end)
    local resets = 0
    local sentOnce = false
    s:add({ topic = "hello", interval = nil, collect = function() return { hi = 1 } end })
    s:add({ topic = "once", interval = 0, resend = true,
        reset = function() resets = resets + 1 end,
        collect = function()
            if sentOnce then
                return nil
            end
            sentOnce = true
            return { big = true }
        end })
    s:add({ topic = "often", interval = 0, collect = function() return { n = 1 } end })
    eq(resets, 1, "reset when added")
    local ctx = { time = 1 }
    s:update(16, ctx)
    s:update(16, ctx)
    eq(#tr.sent, 3, "once + 2x often")
    tr.sent = {}
    s:resend(ctx)
    eq(#tr.sent, 2, "hello and the resend topic only")
    eq(tr.sent[1].topic, "hello")
    eq(tr.sent[2].topic, "once")
    eq(tr.sent[2].data.big, true)
end)

-- Collectors against a stubbed game ---------------------------------------

test("farmland grid samples cell centres in slices and run-length encodes", function()
    load("src/collectors/FarmlandGrid.lua")
    local grid = Companion.Collectors.FarmlandGrid
    local calls = 0
    g_currentMission = { terrainSize = 2048 }
    g_farmlandManager = {
        -- west half farmland 3, east half none (255); one lookup raises
        getFarmlandIdAtWorldPosition = function(_, x, z)
            calls = calls + 1
            if calls == 5000 then
                error("transient")
            end
            if x < 0 then
                return 3
            end
            return 255
        end,
    }
    grid.reset()
    local frames, data = 0, nil
    while data == nil and frames < 200 do
        frames = frames + 1
        local ok, result = pcall(grid.collect, {})
        if ok then
            data = result
        end
    end
    assert(data ~= nil, "grid finished")
    eq(data.cell, 4)
    eq(data.cols, 512)
    eq(data.rows, 512)
    eq(data.originX, -1024)
    eq(data.originZ, -1024)
    eq(frames, 65, "64 slices of 4096 cells plus the frame that raised")
    eq(calls, 512 * 512 + 1, "every cell once, the raising one twice")
    -- every row: 256 cells of farmland 3, then 256 of none
    eq(#data.runs, 512 * 2 * 2)
    eq(data.runs[1], 3)
    eq(data.runs[2], 256)
    eq(data.runs[3], 0, "255 becomes 0")
    eq(data.runs[4], 256)
    local cells = 0
    for i = 2, #data.runs, 2 do
        cells = cells + data.runs[i]
    end
    eq(cells, 512 * 512)
    eq(grid.collect({}), nil, "sent once")
    grid.reset()
    g_currentMission = { terrainSize = 8192 }
    local big = nil
    for _ = 1, 100 do
        big = grid.collect({}) or big
    end
    assert(big ~= nil, "large map grid finished")
    eq(big.cell, 16, "at most 512 cells a side")
end)

test("hotspots: PDA points only, named, sorted", function()
    load("src/collectors/Hotspots.lua")
    local function hotspot(category, name, x, z, extra)
        local h = extra or {}
        h.worldX, h.worldZ, h.ownerFarmId = x, z, h.ownerFarmId or 0
        h.getCategory = function() return category end
        if name ~= nil then
            h.getName = function() return name end
        end
        return h
    end
    g_currentMission = { hud = { ingameMap = { hotspots = {
        hotspot(9, "Mill", 173.0, 971.49),
        hotspot(1, nil, 0, 0, { name = "12" }),               -- field: skipped
        hotspot(5, nil, 1, 1),                                -- vehicle: skipped
        hotspot(12, "Vehicle Shop", -64, 277),
        hotspot(11, "Biogas", 586.5, 1011, { ownerFarmId = 15,
            getIsVisible = function() return false end }),
        hotspot(13, nil, 5, 5, { name = "Farm house" }),       -- name field fallback
        hotspot(9, "Bakery", -12, 3),
        { getCategory = function() error("broken") end },     -- dropped, not fatal
    } } } }
    local list = Companion.Collectors.Hotspots.collect({}).hotspots
    eq(#list, 5)
    eq(list[1].name, "Bakery", "sorted by category, then x")
    eq(list[2].name, "Mill")
    eq(list[2].z, 971.5)
    eq(list[3].category, 11)
    eq(list[3].visible, false)
    eq(list[3].farmId, 15)
    eq(list[4].name, "Vehicle Shop")
    eq(list[4].visible, true)
    eq(list[5].name, "Farm house")
end)

test("vehicles: T6 values from spec fields, missing ones left out", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0, DIESEL = 1, DEF = 2 }
    g_fillTypeManager = nil
    g_storeManager, g_brandManager = nil, nil
    local trailer = {
        id = 2, typeName = "trailer",
        -- an empty unit, a hidden one and one without capacity
        spec_fillUnit = { fillUnits = {
            { capacity = 500, fillLevel = 0, fillType = 0 },
            { capacity = 100, fillLevel = 50, fillType = 9, showOnHud = false },
            { capacity = 0, fillLevel = 0 },
        } },
        -- turned on, but no PTO
        spec_powerConsumer = { ptoRpm = 0 },
        getIsTurnedOn = function() return true end,
    }
    local tractor = {
        id = 1, rootNode = 1, typeName = "tractor",
        spec_motorized = { lastFuelUsage = -0.01 },
        spec_drivable = { cruiseControl = { state = 2, speed = 22.25, maxSpeed = 50 } },
        -- a drawbar: upper and lower alpha alike
        spec_attacherJoints = { attacherJoints = { { moveAlpha = 0, upperAlpha = 0, lowerAlpha = 0 } } },
        getAttachedImplements = function() return { { object = trailer, jointDescIndex = 1 } } end,
        getIsAIActive = function() return true end,
        spec_aiJobVehicle = { job = { getTitle = function() return "" end } },
    }
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor } } }
    local v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.fuelUsage, 0, "usage from lastFuelUsage, never negative")
    eq(v.def, nil, "no DEF unit")
    eq(v.cruise.state, "full", "cruise from the spec")
    eq(v.cruise.speed, 22.3)
    eq(v.fills, nil, "no fill units")
    eq(v.pto, nil, "no implement with a PTO")
    eq(v.ai, nil, "a job without a title or helper")
    local impl = v.implements[1]
    eq(impl.hitch, nil, "a drawbar has no hitch position")
    eq(impl.pto, nil, "no PTO")
    eq(#impl.fills, 1, "only the empty unit")
    eq(impl.fills[1].capacity, 500)
    eq(impl.fills[1].level, 0)
    eq(impl.fills[1].fillType, nil, "empty: no fill type")
end)

test("farmlands: owner, price and area per farmland", function()
    load("src/collectors/Farmlands.lua")
    g_farmlandManager = { farmlands = {
        [7] = { id = 7, farmId = 1, price = 98137.2, areaInHa = 1.5098, xWorldPos = -876.02,
            zWorldPos = -941.5, name = "7", showOnFarmlandsScreen = true },
        [2] = { id = 2, farmId = 0, price = 259148.5, areaInHa = 3.9869, xWorldPos = 1, zWorldPos = 2 },
        [3] = { id = 3, price = 1, showOnFarmlandsScreen = false },
    } }
    local list = Companion.Collectors.Farmlands.collect({}).farmlands
    eq(#list, 3)
    eq(list[1].id, 2, "sorted by id")
    eq(list[1].farmId, 0)
    eq(list[1].price, 259149)
    eq(list[1].listed, true)
    eq(list[2].farmId, 0, "missing farmId = unowned")
    eq(list[2].listed, false)
    eq(list[3].farmId, 1)
    eq(list[3].areaHa, 1.51)
    eq(list[3].x, -876)
end)

local function stubField(id, extra)
    local f = extra or {}
    f.getId = function() return id end
    f.posX, f.posZ, f.areaHa = f.posX or id * 10, f.posZ or -id * 10, f.areaHa or 3.53614
    return f
end

test("field outlines: nodes first, polygon fallback, sent once", function()
    load("src/collectors/FieldOutlines.lua")
    local outlines = Companion.Collectors.FieldOutlines
    local nodes = { [101] = { 10.04, 50, 20 }, [102] = { 30, 50, 20 }, [103] = { 30, 50, 40.06 } }
    getWorldTranslation = function(node)
        local p = nodes[node]
        if p == nil then
            error("no node " .. tostring(node))
        end
        return p[1], p[2], p[3]
    end
    g_fieldManager = nil
    outlines.reset()
    eq(outlines.collect({}), nil, "no field manager yet")
    g_fieldManager = { fields = {} }
    eq(outlines.collect({}), nil, "no fields yet")
    g_fieldManager = { fields = {
        stubField(2, { polygonPoints = { 101, 102, 103 } }),
        -- a node that raises: falls back to the density map polygon
        stubField(1, { polygonPoints = { 101, 999, 103 },
            densityMapPolygon = { pointsX = { 0, 5, 5 }, pointsZ = { 0, 0, 5 } } }),
        stubField(3, { densityMapPolygon = { pointsX = { 0, 1 }, pointsZ = { 0, 1 } } }), -- too few
        { posX = 1 }, -- no id
    } }
    local list = outlines.collect({}).fields
    eq(#list, 2)
    eq(list[1].id, 1, "sorted by id")
    eq(Json.encode(list[1].points), "[0,0,5,0,5,5]")
    eq(list[2].id, 2)
    eq(Json.encode(list[2].points), "[10,20,30,20,30,40.1]")
    eq(outlines.collect({}), nil, "sent once")
    outlines.reset()
    assert(outlines.collect({}) ~= nil, "sent again after reset (new map)")
end)

test("fields: state per field, invalid state left out", function()
    load("src/collectors/Fields.lua")
    g_fieldManager = { fields = {
        stubField(5, { farmland = { id = 7 }, fieldState = {
            isValid = true, fruitTypeIndex = 1, growthState = 4, groundType = 7,
            sprayLevel = 1, sprayType = 1, limeLevel = 0, plowLevel = 1, rollerLevel = 0,
            stubbleShredLevel = 0, weedState = 2, stoneLevel = 1, ownerFarmId = 15,
        } }),
        stubField(2, { fieldState = { isValid = false, fruitTypeIndex = 3 } }),
    } }
    local list = Companion.Collectors.Fields.collect({}).fields
    eq(#list, 2)
    eq(list[1].id, 2)
    eq(list[1].fruitTypeIndex, nil, "invalid state not sent")
    eq(list[1].areaHa, 3.54)
    local f = list[2]
    eq(f.farmlandId, 7)
    eq(f.x, 50)
    eq(f.z, -50)
    eq(f.fruitTypeIndex, 1)
    eq(f.growthState, 4)
    eq(f.limeLevel, 0)
    eq(f.weedState, 2)
    eq(f.ownerFarmId, nil, "owner comes from the farmlands topic")
end)

test("crop types: PDA colours, growth stages, ground types, levels", function()
    load("src/collectors/CropTypes.lua")
    local crops = Companion.Collectors.CropTypes
    FieldGroundType = { NONE = 0, PLOWED = 4, CULTIVATED = 2, getName = function() end, lower = 1 }
    g_fieldManager = { limeLevelMaxValue = 3, plowLevelMaxValue = 1, sprayLevelMaxValue = 2 }
    g_fruitTypeManager = { fruitTypes = {
        [2] = { index = 2, name = "BARLEY", defaultMapColor = { r = 0.5, g = 0.4, b = 0.1, a = 1 },
            numGrowthStates = 7, minHarvestingGrowthState = 7, maxHarvestingGrowthState = 7,
            witheredState = 8, cutState = 9, regrows = false },
        [1] = { index = 1, name = "WHEAT", fillType = { title = "Wheat" },
            defaultMapColor = { 0.47931, 0.3613, 0.0103, 1 }, colorBlindMapColor = { 1, 1, 0, 1 },
            numGrowthStates = 8, minHarvestingGrowthState = 8, maxHarvestingGrowthState = 8,
            witheredState = 9, cutState = 10, minPreparingGrowthState = -1,
            growthStateToName = { [1] = "invisible", [8] = "harvestReady" }, shownOnMap = true },
        [3] = { name = "BROKEN" }, -- no index: left out
    } }
    crops.reset()
    local data = crops.collect({})
    eq(#data.fruits, 2)
    local wheat = data.fruits[1]
    eq(wheat.index, 1)
    eq(wheat.title, "Wheat")
    eq(Json.encode(wheat.color), "[0.4793,0.3613,0.0103]")
    eq(Json.encode(wheat.colorBlindColor), "[1,1,0]")
    eq(wheat.minHarvest, 8)
    eq(wheat.withered, 9)
    eq(wheat.cut, 10)
    eq(wheat.minPrepare, -1)
    eq(wheat.stateNames["8"], "harvestReady")
    eq(wheat.shownOnMap, true)
    eq(Json.encode(data.fruits[2].color), "[0.5,0.4,0.1]", "r/g/b keys")
    eq(data.fruits[2].stateNames, nil)
    eq(data.groundTypes.PLOWED, 4)
    eq(data.groundTypes.getName, nil, "functions skipped")
    eq(data.groundTypes.lower, nil, "constants only")
    eq(data.levels.lime, 3)
    eq(data.levels.spray, 2)
    eq(crops.collect({}), nil, "sent once")
    FieldGroundType = nil
    crops.reset()
    eq(crops.collect({}).groundTypes, nil, "no FieldGroundType")
end)

-- Vehicle state, cab and commands ------------------------------------------

test("vehicle state: lights from the mask and turn state, old names as a fallback", function()
    local VehicleState = Companion.VehicleState
    Lights = nil
    local l = VehicleState.lights({ spec_lights = { lightsTypesMask = 1 + 8, beaconLightsActive = true, turnLightState = 3 } })
    eq(l.on, true, "on")
    eq(l.high, true, "high beam bit")
    eq(l.beacon, true, "beacon")
    eq(l.hazard, true, "hazard")
    eq(l.left, false, "left")
    l = VehicleState.lights({ spec_lights = { lightsTypesMask = 0, turnLightState = 1 } })
    eq(l.on, false, "off")
    eq(l.high, false)
    eq(l.left, true, "left turn")
    eq(l.beacon, false)
    Lights = { TURNLIGHT_LEFT = 5 }
    eq(VehicleState.lights({ spec_lights = { turnLightState = 5 } }).left, true, "the game's constants win")
    Lights = nil
    l = VehicleState.lights({ spec_lights = { isLightOn = true, beaconOn = true, hazardOn = true } })
    eq(l.on, true, "old names")
    eq(l.beacon, true)
    eq(l.hazard, true)
    eq(VehicleState.lights({}), nil, "no lights")
    eq(l.stage, nil, "no light states: no stage")
    -- light stages: the step when the game keeps it, else matched by mask
    local states = { { 0 }, { 0, 1 }, { lightTypes = { 0, 1, 2 } } }
    l = VehicleState.lights({ spec_lights = { lightStates = states, currentLightState = 2, lightsTypesMask = 3 } })
    eq(l.stage, 2, "stage from currentLightState")
    eq(l.stages, 3)
    l = VehicleState.lights({ spec_lights = { lightStates = states, lightsTypesMask = 1 + 2 + 4 + 8 } })
    eq(l.stage, 3, "stage from the mask, the high beam left out")
    eq(VehicleState.lights({ spec_lights = { lightStates = states, lightsTypesMask = 8 } }).stage, 0,
        "only the high beam: stage 0")
    l = VehicleState.lights({ spec_lights = { lightStates = states, lightsTypesMask = 1 + 16 } })
    eq(l.stage, 1, "a light outside the stages (reverse) is left out of the match")
    eq(l.on, true)
    -- reversing with the lights off (live, C1): the reverse light is in
    -- the mask, but no stage is on
    l = VehicleState.lights({ spec_lights = { lightStates = states, currentLightState = 0, lightsTypesMask = 32 } })
    eq(l.on, false, "reverse light only, by the step: off")
    eq(l.stage, 0)
    l = VehicleState.lights({ spec_lights = { lightStates = states, lightsTypesMask = 32 } })
    eq(l.on, false, "reverse light only, by the mask: off")
    eq(l.stage, 0)
    l = VehicleState.lights({ spec_lights = { lightStates = { { 0 }, { 0, 2 } }, lightsTypesMask = 4 } })
    eq(l.stage, nil, "a mix no stage has: unknown")
    eq(l.on, true, "but a stage's light is on")
    eq(VehicleState.lights({ spec_lights = { lightsTypesMask = 32 } }).on, true,
        "no stages known: any light counts, as before")
    eq(VehicleState.engineOn({}), nil, "no engine")
    eq(VehicleState.engineOn({ spec_motorized = {}, getIsMotorStarted = function() return true end }), true)
end)

local function cabVehicle()
    local implement = {
        lowered = true,
        getIsLowered = function(self) return self.lowered end,
        getIsTurnedOn = function() return false end,
    }
    local vehicle = {
        id = 7,
        spec_lights = { lightsTypesMask = 0 },
        spec_motorized = {},
        getIsMotorStarted = function() return true end,
        getCruiseControlState = function() return 0 end,
        getCruiseControlSpeed = function() return 12 end,
        getAttachedImplements = function() return { { object = implement } } end,
    }
    return vehicle, implement
end

test("cab: the controlled vehicle's switches, sent only on change", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local vehicle, implement = cabVehicle()
    local player = { vehicle = nil }
    player.getCurrentVehicle = function(self) return self.vehicle end
    g_localPlayer = player
    local cab = Cab.collect({})
    eq(cab.inVehicle, false, "on foot")
    eq(Cab.collect({}), nil, "unchanged: nothing sent")
    player.vehicle = vehicle
    cab = Cab.collect({})
    eq(cab.inVehicle, true)
    eq(cab.vehicleId, 7)
    eq(cab.engineOn, true)
    eq(cab.lights.on, false)
    eq(cab.cruise.state, "off")
    eq(cab.cruise.speed, 12)
    eq(cab.implements[1].lowered, true)
    eq(Cab.collect({}), nil, "unchanged")
    vehicle.spec_lights.lightsTypesMask = 1
    eq(Cab.collect({}).lights.on, true, "lights on: sent")
    implement.lowered = false
    eq(Cab.collect({}).implements[1].lowered, false, "implement raised: sent")
    eq(Cab.collect({}), nil)
end)

-- the game's file functions over plain Lua io, and a writer for command
-- files as the client writes them (into <dir><n>.xml)
local function commandStubs(dir)
    fileExists = function(path)
        local f = io.open(path, "r")
        if f ~= nil then
            f:close()
            return true
        end
        return false
    end
    deleteFile = function(path) os.remove(path) end
    createFolder = function() end
    XMLFile = {
        loads = 0,
        load = function(_, path)
            XMLFile.loads = XMLFile.loads + 1
            local f = io.open(path, "r")
            if f == nil then
                return nil
            end
            local text = f:read("*a")
            f:close()
            return {
                getString = function(_, key)
                    local attr = key:match("#(.+)$")
                    return text:match(attr .. '="([^"]*)"')
                end,
                delete = function() end,
            }
        end,
    }
    return function(id, session, action, ref, value, tool, side, key, contract, settings)
        local f = assert(io.open(string.format("%s%d.xml", dir, id), "w"))
        f:write(string.format('<command session="%s" id="%d" action="%s" ref="%s"%s%s%s%s%s%s/>',
            session, id, action, ref or ("r" .. id),
            value ~= nil and string.format(' value="%.3f"', value) or "",
            tool ~= nil and string.format(' tool="%d"', tool) or "",
            side ~= nil and string.format(' side="%s"', side) or "",
            key ~= nil and string.format(' key="%s"', key) or "",
            contract ~= nil and string.format(' contract="%s"', contract) or "",
            settings ~= nil and string.format(' settings="%s"', settings) or ""))
        f:close()
    end
end

test("commands: next file in order, session and allow-list checked, input event first", function()
    if TMP_DIR == nil then
        print("skip commands test (no TMP_DIR)")
        return
    end
    -- a file name prefix stands in for the cmd/ folder
    local dir = TMP_DIR .. "/cmdunit_"
    local write = commandStubs(dir)
    local logged = {}
    local commands = Companion.Commands.new(dir, "S1", function(m) logged[#logged + 1] = m end)
    eq(commands:info().next, 1)
    eq(commands:poll(), nil, "no file: nothing")
    eq(XMLFile.loads, 0, "nothing read without a file")

    local vehicle = { spec_lights = { lightsTypesMask = 0 } }
    vehicle.setLightsTypesMask = function(self, mask) self.spec_lights.lightsTypesMask = mask end
    local player = { vehicle = nil }
    player.getCurrentVehicle = function(self) return self.vehicle end
    g_localPlayer = player
    g_inputBinding = nil

    -- a file left from an earlier session is removed, and 1 stays next
    write(1, "OLD", "highBeam.set", nil, 1)
    eq(commands:poll(), nil, "stale session: no ack")
    eq(fileExists(dir .. "1.xml"), false, "stale file deleted")
    eq(commands:info().next, 1, "still waiting for this session's 1")

    write(1, "S1", "highBeam.set", "abc", 1)
    local ack = commands:poll()
    eq(ack.id, 1)
    eq(ack.ref, "abc")
    eq(ack.ok, false, "on foot")
    eq(ack.reason, "not in a vehicle")
    eq(commands:info().next, 2)
    eq(commands:poll(), nil, "1 is done: waits for 2")

    write(2, "S1", "engine.explode")
    ack = commands:poll()
    eq(ack.ok, false)
    eq(ack.reason, "action not allowed")

    -- in a vehicle with no active input event: refused, as the key would
    -- do nothing (specs/0009: no setter)
    player.vehicle = vehicle
    write(3, "S1", "highBeam.set", nil, 1)
    ack = commands:poll()
    eq(ack.ok, false, "no key, no setter")
    eq(ack.reason, "not available now")
    eq(ack.via, nil)
    eq(vehicle.spec_lights.lightsTypesMask, 0, "nothing changed")
    vehicle.spec_lights.lightsTypesMask = 8

    -- the input event's callback, as a key press calls it
    local calls = {}
    local action = { name = "TOGGLE_HIGH_BEAM_LIGHT" }
    g_inputBinding = {
        nameActions = { TOGGLE_HIGH_BEAM_LIGHT = action },
        actionEvents = { [action] = {
            { isActive = false, callback = function() calls[#calls + 1] = "inactive" end },
            { isActive = true, targetObject = vehicle, callbackState = 4,
              callback = function(target, name, value, state, analog)
                  calls[#calls + 1] = { target = target, name = name, value = value, state = state, analog = analog }
              end },
        } },
    }
    write(4, "S1", "highBeam.set", nil, 0)
    ack = commands:poll()
    eq(ack.ok, true)
    eq(#calls, 1, "only the active event")
    eq(calls[1].target, vehicle)
    eq(calls[1].name, "TOGGLE_HIGH_BEAM_LIGHT")
    eq(calls[1].value, 1)
    eq(calls[1].state, 4)
    eq(calls[1].analog, false)
    eq(vehicle.spec_lights.lightsTypesMask, 8, "only the key ran")

    -- the action fails in the game: reported, and the queue goes on
    g_inputBinding.nameActions = setmetatable({}, { __index = function() error("boom") end })
    write(5, "S1", "highBeam.set", nil, 0)
    ack = commands:poll()
    eq(ack.ok, false)
    eq(ack.reason, "failed in game")
    eq(#logged, 2, "the input path logged once, then the failure")
    eq(logged[2]:find("failed", 1, true) ~= nil, true)
    eq(commands:info().next, 6)
    g_inputBinding = nil
end)

-- Controls C2: every action, the selected implement, the cab's new state ----

-- an input binding where the given input actions have one active event
-- each; calls[name] collects the values they were called with
local function bindInputs(names, target)
    local calls, nameActions, actionEvents = {}, {}, {}
    for _, name in ipairs(names) do
        local action = { name = name }
        nameActions[name] = action
        actionEvents[action] = { {
            isActive = true, targetObject = target,
            callback = function(_, actionName, value)
                calls[actionName] = calls[actionName] or {}
                table.insert(calls[actionName], value)
            end,
        } }
    end
    g_inputBinding = { nameActions = nameActions, actionEvents = actionEvents }
    return calls
end

local function c2Tractor()
    local implement = {
        typeName = "cultivator",
        lowered = false, on = false, unfolded = false, foldDirection = 1,
        getFullName = function() return "Rubin 12" end,
        getIsLowered = function(self) return self.lowered end,
        getIsTurnedOn = function(self) return self.on end,
        getIsUnfolded = function(self) return self.unfolded end,
        getToggledFoldDirection = function(self) return self.foldDirection end,
        setFoldState = function(self, direction) self.foldedTo = direction end,
        setIsTurnedOn = function(self, on) self.on = on end,
        spec_foldable = { foldingParts = { { animationName = "fold" } } },
        spec_turnOnVehicle = {},
        playing = false,
        getIsAnimationPlaying = function(self, name) return name == "fold" and self.playing end,
    }
    local vehicle = {
        id = 3,
        spec_lights = { lightsTypesMask = 1, beaconLightsActive = false, turnLightState = 0 },
        spec_motorized = {},
        spec_drivable = { cruiseControl = { state = 0, speed = 12, maxSpeed = 40, speedReverse = 9 } },
        started = true,
        getIsMotorStarted = function(self) return self.started end,
        stopMotor = function(self) self.started = false end,
        startMotor = function(self) self.started = true end,
        getCruiseControlState = function(self) return self.spec_drivable.cruiseControl.state end,
        setCruiseControlState = function(self, s) self.spec_drivable.cruiseControl.state = s end,
        setCruiseControlMaxSpeed = function(self, speed, reverse)
            self.spec_drivable.cruiseControl.speed = speed
            self.reverseSet = reverse
        end,
        setLightsTypesMask = function(self, m) self.spec_lights.lightsTypesMask = m end,
        setBeaconLightsVisibility = function(self, on) self.spec_lights.beaconLightsActive = on end,
        setTurnLightState = function(self, s) self.spec_lights.turnLightState = s end,
        getIsAIActive = function() return false end,
        attached = { { object = implement } },
        getAttachedImplements = function(self) return self.attached end,
        getSelectedVehicle = function(self) return self.attached[1] and self.attached[1].object or self end,
        handleLowerImplementEvent = function(_, object) object.lowered = not object.lowered end,
        detachImplementByObject = function(self, object)
            if self.attached[1] and self.attached[1].object == object then
                self.attached = {}
            end
        end,
    }
    implement.getAttacherVehicle = function() return vehicle end
    local player = { vehicle = vehicle }
    player.getCurrentVehicle = function(self) return self.vehicle end
    g_localPlayer = player
    Lights = nil
    return vehicle, implement, player
end

local function c2Commands()
    local dir = TMP_DIR .. "/c2cmd_"
    local write = commandStubs(dir)
    local logged = {}
    local commands = Companion.Commands.new(dir, "S2", function(m) logged[#logged + 1] = m end)
    local n = 0
    -- the ack and how many frames it took (lights.set runs over frames)
    local function run(action, value, tool)
        n = n + 1
        write(n, "S2", action, nil, value, tool)
        for i = 1, 300 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack, i
            end
        end
        error(action .. ": no ack")
    end
    return run, logged
end

test("commands: a file the game can't open now is read again next frame, then given up", function()
    if TMP_DIR == nil then
        return
    end
    local dir = TMP_DIR .. "/cmdshare_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S8", function() end)
    c2Tractor()
    g_inputBinding = nil
    -- live (mod 0.9.0): "Sharing violation on file .../cmd/37.xml", then
    -- XMLFile.load returns nil; something else had it open that moment
    local load = XMLFile.load
    local busy = 2
    XMLFile.load = function(name, path)
        if busy > 0 then
            busy = busy - 1
            return nil
        end
        return load(name, path)
    end
    -- cruise.set: a direct setter, it runs with no key bound
    write(1, "S8", "cruise.set", "r1", 20)
    eq(commands:poll(), nil, "busy: no ack yet")
    eq(commands:poll(), nil, "still busy")
    local ack = commands:poll()
    eq(ack.ok, true, "read on the third frame and run")
    eq(ack.ref, "r1", "with its ref")
    eq(commands:info().next, 2)
    -- never readable: given up after READ_TRIES frames, the queue goes on
    busy = 1000
    write(2, "S8", "cruise.set", "r2", 20)
    for _ = 1, Companion.Commands.READ_TRIES - 1 do
        eq(commands:poll(), nil, "retrying")
    end
    ack = commands:poll()
    eq(ack.id, 2)
    eq(ack.ok, false)
    eq(ack.reason, "unreadable command file")
    eq(commands:info().next, 3)
    XMLFile.load = load
    g_localPlayer = nil
end)

test("commands: keyed by the dashboard's name, each checks its value (specs/0007, 0008)", function()
    if TMP_DIR == nil then
        return
    end
    local dir = TMP_DIR .. "/cmdvalue_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S9", function() end)
    eq(commands:info().actions, 6, "hello says the files name the set actions (specs/0008), take contracts (specs/0019), steering.set (specs/0020) and the Steering Assist settings (specs/0022)")
    local vehicle = c2Tractor()
    g_inputBinding = nil
    local n = 0
    local function send(action, value, tool, key)
        n = n + 1
        write(n, "S9", action, nil, value, tool, nil, key)
        return commands:poll()
    end
    -- the old game names and the old toggles are not actions any more
    eq(send("TOGGLE_LIGHTS").reason, "action not allowed")
    for _, old in ipairs({ "lights.toggle", "highBeam.toggle", "beacon.toggle", "hazard.toggle", "turnLeft.toggle",
        "turnRight.toggle", "engine.toggle", "cruise.toggle", "ai.toggle", "implement.lower", "implement.fold",
        "implement.turnOn", "implement.pipe", "implement.unload", "implement.straw" }) do
        eq(Companion.Commands.ACTIONS[old], nil, old .. " is gone")
    end
    bindInputs({ "TOGGLE_BEACON_LIGHTS" }, vehicle)
    eq(send("beacon.set", 1).ok, true)
    eq(send("beacon.set", 1).action, "beacon.set", "the ack names the dashboard's action")
    -- a value where none is taken, a missing one, one out of range
    eq(send("beacon.set").reason, "value not allowed")
    eq(send("beacon.set", 2).reason, "value not allowed")
    eq(send("beacon.set", 0.5).reason, "value not allowed", "a state is 0 or 1")
    eq(send("beacon.set", 1, 3).reason, "value not allowed", "no tool on a vehicle's switch")
    eq(send("lights.set", 2).reason, "value not allowed", "no stages: 0 or 1")
    eq(send("tool.lower", 1).reason, "value not allowed", "a tool's action needs its tool")
    eq(send("tool.lower", 2, 4).reason, "value not allowed")
    eq(send("tool.lower", 1, -1).reason, "value not allowed")
    eq(send("implement.lowerAll").reason, "value not allowed", "the All row says the state")
    eq(send("cruise.set").reason, "value not allowed")
    eq(send("cruise.set", 0.5).reason, "value not allowed")
    eq(send("cruise.set", 251).reason, "value not allowed")
    eq(send("cruise.set", 30).ok, true)
    eq(vehicle.spec_drivable.cruiseControl.speed, 30)
    -- specs/0012: no other keys. implement.key, implement.rotate and
    -- implement.baleReset are gone, and no command carries a key
    for _, old in ipairs({ "implement.key", "implement.rotate", "implement.baleReset" }) do
        eq(Companion.Commands.ACTIONS[old], nil, old .. " is gone")
    end
    eq(send("implement.key", nil, nil, "UNLOAD").reason, "action not allowed")
    eq(send("beacon.set", 1, nil, "UNLOAD").reason, "value not allowed", "a key field is refused")
    eq(send("tool.lower", 1, 4, "LOWER_IMPLEMENT").reason, "value not allowed")
    -- the new tool actions' values: a one-shot carries none, a step -1 or 1
    eq(send("tool.unload", 1, 4).reason, "value not allowed", "a one-shot: no value")
    eq(send("tool.unload").reason, "value not allowed", "its tool is needed")
    eq(send("tool.resetBales", 0, 4).reason, "value not allowed")
    eq(send("tool.sprayRate", 0, 4).reason, "value not allowed", "a step: -1 or 1")
    eq(send("tool.sprayRate", 2, 4).reason, "value not allowed")
    for _, set in ipairs({ "tool.rotate", "tool.createFields", "tool.autoDrop", "tool.doubledRate", "tool.sprayRateAuto" }) do
        eq(send(set, 2, 4).reason, "value not allowed", set .. ": a state")
        eq(send(set, 1).reason, "value not allowed", set .. ": its tool")
    end
    eq(send("implement.tipAll", 2).reason, "value not allowed")
    eq(send("implement.select", -1).reason, "value not allowed")
    eq(send("implement.detach").reason, "value not allowed", "detach needs its tool")
    -- every action has a value rule
    for name, spec in pairs(Companion.Commands.ACTIONS) do
        assert(name:match("^[a-zA-Z.]+$"), "a dashboard name: " .. name)
        assert(spec.values == nil or (type(spec.values[1]) == "number" and type(spec.values[2]) == "number"),
            name .. ": values is {min, max}")
    end
    g_inputBinding = nil
    g_localPlayer = nil
end)

-- specs/0008: a set action presses the key only when the state differs
local SETS = {
    -- action, the value that differs from c2Tractor's state, its key
    { "highBeam.set", 1, "TOGGLE_HIGH_BEAM_LIGHT" },
    { "beacon.set", 1, "TOGGLE_BEACON_LIGHTS" },
    { "hazard.set", 1, "TOGGLE_TURNLIGHT_HAZARD" },
    { "turnLeft.set", 1, "TOGGLE_TURNLIGHT_LEFT" },
    { "turnRight.set", 1, "TOGGLE_TURNLIGHT_RIGHT" },
    { "engine.set", 0, "TOGGLE_MOTOR_STATE" },
    { "cruiseOn.set", 1, "TOGGLE_CRUISE_CONTROL" },
    { "ai.set", 1, "TOGGLE_AI" },
}

test("commands C2: each set action runs its input event once when the state differs, as the key does", function()
    if TMP_DIR == nil then
        print("skip commands C2 test (no TMP_DIR)")
        return
    end
    local vehicle = c2Tractor()
    local run = c2Commands()
    -- Attach: something in reach (specs/0003)
    vehicle.spec_attacherJoints = { attachableInfo = { attachable = {} } }
    local names = { "ATTACH", "DETACH" }
    for _, s in ipairs(SETS) do
        names[#names + 1] = s[3]
    end
    local calls = bindInputs(names, vehicle)
    for _, s in ipairs(SETS) do
        local ack = run(s[1], s[2])
        eq(ack.ok, true, s[1])
        eq(ack.already, nil, s[1] .. " not already")
        eq(ack.via, s[3], s[1] .. " via")
        eq(calls[s[3]] ~= nil and #calls[s[3]], 1, s[1] .. " pressed once")
        eq(calls[s[3]][1], 1, s[1] .. " input value")
    end
    -- already there: ok, nothing pressed, no via
    for _, s in ipairs(SETS) do
        local ack = run(s[1], 1 - s[2])
        eq(ack.ok, true, s[1] .. " already")
        eq(ack.already, true, s[1] .. " already")
        eq(ack.via, nil, s[1] .. ": nothing ran")
        eq(#calls[s[3]], 1, s[1] .. " not pressed again")
    end
    eq(run("hitch.toggle").via, "ATTACH", "Attach stays a one-shot")
    eq(calls.DETACH, nil, "Hitch is the attach key (Q), never DETACH")
    -- an engine that is starting counts as on: on its way there
    MotorState = { OFF = 1, STARTING = 2, ON = 3, IGNITION = 4 }
    vehicle.started = false
    vehicle.getMotorState = function() return 2 end
    eq(run("engine.set", 1).already, true, "starting: already on its way")
    local ack = run("engine.set", 0)
    eq(ack.via, "TOGGLE_MOTOR_STATE", "starting, asked off: pressed")
    MotorState, vehicle.getMotorState = nil, nil
    g_inputBinding = nil
end)

-- specs/0009: one way to run each action. A key with no live event answers
-- "not available now" and nothing changes; setters run only where the game
-- has no key (direct)
test("commands: no live key, no setter; direct setters only where the game has no key", function()
    if TMP_DIR == nil then
        return
    end
    local vehicle, implement, player = c2Tractor()
    local run, logged = c2Commands()
    g_inputBinding = nil
    for _, s in ipairs(SETS) do
        local ack = run(s[1], s[2])
        eq(ack.ok, false, s[1] .. " refused")
        eq(ack.reason, "not available now", s[1])
        eq(ack.via, nil, s[1] .. ": nothing ran")
    end
    eq(run("straw.set", 1).reason, "not available now", "straw: its key only")
    eq(vehicle.spec_lights.lightsTypesMask, 1, "lights untouched")
    eq(vehicle.spec_lights.beaconLightsActive, false)
    eq(vehicle.spec_lights.turnLightState, 0)
    eq(vehicle.started, true, "engine untouched")
    eq(vehicle.spec_drivable.cruiseControl.state, 0, "cruise untouched")
    eq(run("implement.next").reason, "not available now", "G: its key only")
    eq(run("implement.previous").reason, "not available now")
    -- the old single cruise steps are gone (the web sends cruise.set)
    eq(Companion.Commands.ACTIONS["cruise.up"], nil)
    eq(Companion.Commands.ACTIONS["cruise.down"], nil)
    eq(run("cruise.up").reason, "action not allowed")
    -- no action keeps a fallback; direct only where the game has no key
    local direct = {}
    for name, spec in pairs(Companion.Commands.ACTIONS) do
        eq(spec.fallback, nil, name .. " has no fallback")
        eq(spec.aim ~= nil and spec.aim.fallback or nil, nil, name .. "'s aim has no fallback")
        if spec.direct ~= nil then
            direct[#direct + 1] = name
        end
    end
    table.sort(direct)
    eq(table.concat(direct, " "), "cruise.set implement.detach implement.select")
    local ack = run("cruise.set", 25)
    eq(ack.via, "setter", "the cruise set speed: direct")
    eq(vehicle.spec_drivable.cruiseControl.speed, 25)
    -- Attach only attaches, and only while the game has something in reach
    -- (specs/0003): no key, no detach
    ack = run("hitch.toggle")
    eq(ack.ok, false, "nothing to attach in reach")
    eq(ack.reason, "nothing in reach")
    eq(#vehicle.attached, 1, "Attach never detaches")
    eq(implement.foldedTo, nil, "no tool setter ran")
    -- each path is logged once
    local seen = {}
    for _, line in ipairs(logged) do
        assert(not seen[line], "logged twice: " .. line)
        seen[line] = true
    end
    assert(seen["command cruise.set via setter"], "the path is logged")
    player.vehicle = nil
    eq(run("engine.set", 1).reason, "not in a vehicle")
end)

-- specs/0008: the light key steps through the stages, then off (C1); the
-- mod presses once a frame and reads the stage after each press
test("commands: lights.set steps to the asked stage, one press a frame", function()
    if TMP_DIR == nil then
        return
    end
    local vehicle = c2Tractor()
    local run = c2Commands()
    -- three stages: the front lights, then the work lights, then both rears
    vehicle.spec_lights.lightStates = { { 0 }, { 0, 1 }, { 0, 1, 2 } }
    vehicle.spec_lights.currentLightState = 0
    vehicle.spec_lights.lightsTypesMask = 0
    local calls = bindInputs({ "TOGGLE_LIGHTS" }, vehicle)
    local works = true
    g_inputBinding.actionEvents[g_inputBinding.nameActions.TOGGLE_LIGHTS][1].callback = function()
        calls.n = (calls.n or 0) + 1
        if works then
            local spec = vehicle.spec_lights
            spec.currentLightState = (spec.currentLightState + 1) % 4
        end
    end
    local ack, frames = run("lights.set", 2)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.via, "TOGGLE_LIGHTS")
    eq(calls.n, 2, "two presses: 0 to 1 to 2")
    eq(frames, 3, "a press a frame, then read")
    eq(vehicle.spec_lights.currentLightState, 2)
    ack, frames = run("lights.set", 2)
    eq(ack.already, true, "there already")
    eq(frames, 1, "answered at once")
    eq(calls.n, 2, "nothing pressed")
    calls.n = 0
    run("lights.set", 0)
    eq(calls.n, 2, "2 to 3, then round to off")
    eq(vehicle.spec_lights.currentLightState, 0)
    eq(run("lights.set", 4).reason, "value not allowed", "three stages: 0 to 3")
    -- a key that does nothing: stages + 1 presses, then it says so
    works = false
    calls.n = 0
    ack = run("lights.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "lights didn't reach stage 1")
    eq(calls.n, 4, "stages + 1 presses")
    -- without stages: 0 or 1, one press
    works = true
    vehicle.spec_lights.lightStates = nil
    vehicle.spec_lights.currentLightState = nil
    g_inputBinding.actionEvents[g_inputBinding.nameActions.TOGGLE_LIGHTS][1].callback = function()
        local spec = vehicle.spec_lights
        spec.lightsTypesMask = spec.lightsTypesMask == 0 and 1 or 0
    end
    ack = run("lights.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(vehicle.spec_lights.lightsTypesMask, 1)
    eq(run("lights.set", 1).already, true)
    -- no key: refused, the mask untouched (specs/0009: no setter)
    g_inputBinding = nil
    ack = run("lights.set", 0)
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(ack.via, nil)
    eq(vehicle.spec_lights.lightsTypesMask, 1, "untouched")
end)

-- specs/0017: the game speed ------------------------------------------------

-- the game's steps (Utils, a plain table of functions, 1-based here) and
-- the speed set; returns a function that sets the speed
local function timeScaleGame(steps, speed)
    Utils = {
        getNumTimeScales = function() return #steps end,
        getTimeScaleFromIndex = function(i) return steps[i] end,
    }
    g_currentMission = { missionInfo = { timeScale = speed } }
    return function(v) g_currentMission.missionInfo.timeScale = v end
end

test("env: the game speed and its steps from the game's calls, each left out on failure (specs/0017)", function()
    load("src/collectors/Env.lua")
    local collect = Companion.Collectors.Env.collect
    local saved = { g_farmManager, g_gameSettings, g_i18n, g_localPlayer }
    g_farmManager, g_gameSettings, g_i18n, g_localPlayer = nil, nil, nil, nil
    timeScaleGame({ 0.5, 1, 5, 60 }, 5)
    local data = collect({})
    eq(data.timeScale, 5, "the speed set")
    eq(table.concat(data.timeScaleSteps, ","), "0.5,1,5,60", "the steps, slowest first")
    -- the game's list out of order: sorted, each once
    timeScaleGame({ 60, 1, 5, 1, 0.5 }, 1)
    data = collect({})
    eq(table.concat(data.timeScaleSteps, ","), "0.5,1,5,60", "sorted, no step twice")
    eq(data.timeScale, 1, "x1 too")
    -- 0-based in the game: read from 0
    Utils.getTimeScaleFromIndex = function(i) return ({ [0] = 1, 2, 3 })[i] end
    Utils.getNumTimeScales = function() return 3 end
    eq(table.concat(collect({}).timeScaleSteps, ","), "1,2,3", "0-based steps")
    -- the speed set missing: the effective speed instead
    g_currentMission.missionInfo.timeScale = nil
    g_currentMission.getEffectiveTimeScale = function() return 15 end
    eq(collect({}).timeScale, 15, "effective speed when the set one is missing")
    -- neither readable: left out
    g_currentMission.getEffectiveTimeScale = function() error("no") end
    eq(collect({}).timeScale, nil, "no speed")
    -- the steps' calls missing or failing: left out, the rest still sent
    g_currentMission.missionInfo.timeScale = 5
    Utils.getTimeScaleFromIndex = function() error("boom") end
    data = collect({})
    eq(data.timeScaleSteps, nil, "a failing step call")
    eq(data.timeScale, 5, "the speed still sent")
    Utils = nil
    eq(collect({}).timeScaleSteps, nil, "no Utils")
    Utils = { getNumTimeScales = function() return 0 end, getTimeScaleFromIndex = function() return 1 end }
    eq(collect({}).timeScaleSteps, nil, "no steps")
    g_currentMission.missionInfo = nil
    eq(collect({}).timeScale, nil, "no missionInfo")
    Utils, g_currentMission = nil, nil
    g_farmManager, g_gameSettings, g_i18n, g_localPlayer = saved[1], saved[2], saved[3], saved[4]
end)

test("commands: timeScale.set presses the game's 7 or 8 a frame until the speed is there, on foot too (specs/0017)", function()
    if TMP_DIR == nil then
        return
    end
    local steps = { 0.5, 1, 2, 5, 15, 60, 120, 360 }
    local setSpeed = timeScaleGame(steps, 5)
    -- on foot: no controlled vehicle
    g_localPlayer = { getCurrentVehicle = function() return nil end }
    local run = c2Commands()
    local calls = bindInputs({ "INCREASE_TIMESCALE", "DECREASE_TIMESCALE" }, nil)
    local moves = true
    local presses = {}
    local function step(by)
        return function()
            presses[#presses + 1] = by
            if not moves then
                return
            end
            local now = g_currentMission.missionInfo.timeScale
            for i, v in ipairs(steps) do
                if v == now and steps[i + by] ~= nil then
                    setSpeed(steps[i + by])
                    return
                end
            end
        end
    end
    local events = g_inputBinding.actionEvents
    events[g_inputBinding.nameActions.INCREASE_TIMESCALE][1].callback = step(1)
    events[g_inputBinding.nameActions.DECREASE_TIMESCALE][1].callback = step(-1)

    local ack, frames = run("timeScale.set", 60)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.checked, true, "checked by the reading")
    eq(ack.via, "INCREASE_TIMESCALE")
    eq(table.concat(presses, ","), "1,1", "x5 to x15 to x60")
    eq(frames, 3, "a press a frame, then read")
    eq(g_currentMission.missionInfo.timeScale, 60)

    presses = {}
    ack = run("timeScale.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.via, "DECREASE_TIMESCALE")
    eq(table.concat(presses, ","), "-1,-1,-1,-1", "x60 down to x1")

    presses = {}
    ack = run("timeScale.set", 0.5)
    eq(ack.ok, true, "x0.5 through the file's 0.500")
    eq(g_currentMission.missionInfo.timeScale, 0.5)

    presses = {}
    ack, frames = run("timeScale.set", 0.5)
    eq(ack.ok, true)
    eq(ack.already, true, "there already")
    eq(frames, 1, "answered at once")
    eq(#presses, 0, "nothing pressed")

    eq(run("timeScale.set", 7).reason, "value not allowed", "not one of the steps")
    eq(#presses, 0, "nothing pressed for a value not allowed")

    -- a press that doesn't move the speed: failed
    moves = false
    ack = run("timeScale.set", 2)
    eq(ack.ok, false)
    eq(ack.reason, "didn't move")
    eq(#presses, 1, "one press, then it gave up")
    moves = true

    -- no live key: failed at once, nothing pressed
    presses = {}
    events[g_inputBinding.nameActions.INCREASE_TIMESCALE][1].isActive = false
    ack, frames = run("timeScale.set", 2)
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(frames, 1, "at once")
    eq(#presses, 0, "nothing pressed")
    eq(calls.INCREASE_TIMESCALE, nil)

    -- in a vehicle the same
    events[g_inputBinding.nameActions.INCREASE_TIMESCALE][1].isActive = true
    local vehicle = c2Tractor()
    g_localPlayer.getCurrentVehicle = function() return vehicle end
    ack = run("timeScale.set", 5)
    eq(ack.ok, true, tostring(ack.reason))
    eq(g_currentMission.missionInfo.timeScale, 5)

    -- no steps from the game: nothing is allowed
    Utils = nil
    eq(run("timeScale.set", 5).reason, "value not allowed", "no steps")
    g_inputBinding, g_currentMission, g_localPlayer = nil, nil, nil
end)

test("vehicle state C2: motor state, driving direction, both cruise speeds", function()
    local VS = Companion.VehicleState
    MotorState = { OFF = 1, STARTING = 2, ON = 3, IGNITION = 4 }
    local v = { spec_motorized = {}, motorState = 2 }
    v.getMotorState = function(self) return self.motorState end
    eq(VS.engineState(v), "starting")
    v.motorState = 3
    eq(VS.engineState(v), "on")
    v.motorState = 4
    eq(VS.engineState(v), "off", "ignition only: off")
    MotorState = nil
    eq(VS.engineState({ spec_motorized = {}, getIsMotorStarted = function() return true end }), "on",
        "no motor states: on / off")
    eq(VS.engineState({}), nil, "no engine")
    eq(VS.reversing({ getMotor = function() return { currentDirection = -1 } end }), true, "the motor's direction")
    eq(VS.reversing({ getGearInfoToDisplay = function() return "R" end }), true, "a reverse gear")
    eq(VS.reversing({ getGearInfoToDisplay = function() return "-2" end }), true)
    eq(VS.reversing({ getGearInfoToDisplay = function() return "3" end, movingDirection = 1 }), false)
    local c = VS.cruise({ spec_drivable = { cruiseControl = { state = 1, speed = 15, speedReverse = 8, maxSpeed = 40 } },
        movingDirection = -1 })
    eq(c.speed, 15, "the one set speed")
    eq(c.maxSpeed, 40)
    eq(c.speedReverse, nil, "no reverse speed on the dashboard")
    eq(c.reverse, nil)
    -- the reverse cruise check goes to the log once per vehicle, first time in reverse
    VS.resetDiagnostics()
    local logged = {}
    local log = function(m) logged[#logged + 1] = m end
    local v = { id = 4, typeName = "tractor", movingDirection = 1,
        spec_drivable = { cruiseControl = { speed = 3, speedReverse = 33, maxSpeedReverse = 33 } },
        getMotor = function() return { maxBackwardSpeed = 9.2, getMaximumBackwardSpeed = function() return 9.2 end } end }
    eq(VS.dumpReverseCruise(v, log), false, "forward: nothing")
    v.movingDirection = -1
    eq(VS.dumpReverseCruise(v, log), true, "the first time in reverse")
    eq(VS.dumpReverseCruise(v, log), false, "once per vehicle")
    eq(#logged, 1)
    assert(logged[1]:find("speedReverse=33", 1, true), logged[1])
    assert(logged[1]:find("motor:getMaximumBackwardSpeed=9.2", 1, true), logged[1])
    assert(logged[1]:find("maxBackwardSpeed=9.2", 1, true), logged[1])
end)

test("commands C2: an absolute cruise speed, clamped, for the current direction", function()
    if TMP_DIR == nil then
        return
    end
    local vehicle = c2Tractor()
    g_inputBinding = nil
    local dir = TMP_DIR .. "/c2set_"
    commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S3", function() end)
    local n = 0
    local function set(value)
        n = n + 1
        local f = assert(io.open(string.format("%s%d.xml", dir, n), "w"))
        f:write(string.format('<command session="S3" id="%d" action="cruise.set" ref="r%d"%s/>',
            n, n, value and (' value="' .. value .. '"') or ""))
        f:close()
        return commands:poll()
    end
    local cc = vehicle.spec_drivable.cruiseControl
    local ack = set("23.500")
    eq(ack.ok, true)
    eq(ack.via, "setter")
    eq(cc.speed, 23.5, "the forward speed set")
    eq(vehicle.reverseSet, 9, "the reverse one kept")
    set("99")
    eq(cc.speed, 40, "clamped to the top speed")
    -- below 1 km/h isn't a set speed (specs/0007: the range is 1 to 250)
    eq(set("0.2").reason, "value not allowed")
    eq(cc.speed, 40, "unchanged")
    vehicle.movingDirection = -1
    set("12")
    eq(cc.speed, 12, "in reverse: still the main set speed")
    eq(vehicle.reverseSet, 9, "the reverse value passed through")
    ack = set(nil)
    eq(ack.ok, false, "no value")
    eq(ack.reason, "value not allowed")
end)

-- Controls C3: the rig, the implement keys' tools, selecting and detaching -

-- the selection spike's rig: a tractor with a front loader, a bucket on
-- the loader and a cultivator at the rear, in the game's order
local function c3Rig()
    local vehicle, cultivator = c2Tractor()
    cultivator.id = 9
    local bucket = { id = 6, typeName = "shovelLeveler", getFullName = function() return "Albutt Bucket" end }
    local loader = {
        id = 5, typeName = "attachableFrontloader", rootNode = "loaderNode",
        getFullName = function() return "Quicke Q6M" end,
        attached = { { object = bucket, jointDescIndex = 1 } },
        getAttachedImplements = function(self) return self.attached end,
        spec_attacherJoints = { attacherJoints = { { jointTransform = "bucketJoint" } } },
        detachImplementByObject = function(self, object)
            if self.attached[1] and self.attached[1].object == object then
                self.attached = {}
            end
        end,
    }
    bucket.getAttacherVehicle = function() return loader end
    loader.getAttacherVehicle = function() return vehicle end
    vehicle.rootNode = "tractorNode"
    vehicle.getFullName = function() return "JCB Fastrac" end
    vehicle.spec_attacherJoints = { attacherJoints = {
        [5] = { jointTransform = "rearJoint" }, [6] = { jointTransform = "frontJoint" } } }
    vehicle.attached = { { object = loader, jointDescIndex = 6 }, { object = cultivator, jointDescIndex = 5 } }
    local z = { frontJoint = 0.69, bucketJoint = 2.90, rearJoint = -2.95 }
    localToLocal = function(node) return 0, 0, z[node] end
    vehicle.selectableObjects = { { vehicle = vehicle }, { vehicle = loader }, { vehicle = bucket },
        { vehicle = cultivator } }
    vehicle.selection = 4
    vehicle.getSelectedVehicle = function(self) return self.selectableObjects[self.selection].vehicle end
    vehicle.setSelectedObject = function(self, object)
        for i, o in ipairs(self.selectableObjects) do
            if o == object then
                self.selection = i
            end
        end
    end
    return vehicle, loader, bucket, cultivator
end

test("cab C3: the rig in order, front or rear, selected, and the keys' tools", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local vehicle, loader = c3Rig()
    bindInputs({ "LOWER_IMPLEMENT" }, loader)
    local actions = g_inputBinding.actionEvents
    -- fold stays with the cultivator whatever is selected, as in the spike
    local fold = { name = "IMPLEMENT_EXTRA2" }
    g_inputBinding.nameActions.IMPLEMENT_EXTRA2 = fold
    actions[fold] = { { isActive = true, targetObject = vehicle.attached[2].object, callback = function() end } }
    local cab = Cab.collect({})
    local rig = cab.rig
    eq(#rig, 4, "tractor, loader, bucket, cultivator")
    eq(rig[1].name, "JCB Fastrac")
    eq(rig[1].depth, 0)
    eq(rig[1].id, 3)
    eq(rig[2].name, "Quicke Q6M")
    eq(rig[2].side, "front", "loader: z 0.69")
    eq(rig[2].parent, 3)
    eq(rig[3].name, "Albutt Bucket")
    eq(rig[3].side, "front", "the bucket takes the loader's side")
    eq(rig[3].parent, 5)
    eq(rig[3].depth, 2)
    eq(rig[4].side, "rear", "cultivator: z -2.95")
    eq(rig[4].selected, true)
    eq(rig[4].selectable, true)
    eq(rig[4].foldable, true, "tools carry their implement state")
    eq(rig[2].selected, false)
    eq(cab.keys.lower, 5, "lower acts on the loader")
    eq(cab.keys.fold, 9, "fold stays with the cultivator")
    eq(cab.keys.turnOn, nil, "no turn-on event")
    -- an inactive event acts on nothing
    actions[g_inputBinding.nameActions.LOWER_IMPLEMENT][1].isActive = false
    eq(Cab.collect({}).keys.lower, nil, "inactive: no tool")
    g_inputBinding = nil
    localToLocal = nil
end)

test("commands C3: select a tool by id, next and previous, detach a chosen one", function()
    if TMP_DIR == nil then
        return
    end
    local vehicle, loader, bucket = c3Rig()
    local dir = TMP_DIR .. "/c3cmd_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S3", function() end)
    local n = 0
    local function run(action, value)
        n = n + 1
        write(n, "S3", action, nil, value)
        return commands:poll()
    end
    local ack = run("implement.select", 5)
    eq(ack.ok, true, "select the loader")
    eq(ack.via, "setter")
    eq(vehicle.selection, 2)
    eq(run("implement.select", 6).ok, true, "the bucket on its own")
    eq(vehicle.selection, 3)
    ack = run("implement.select", 42)
    eq(ack.ok, false)
    eq(ack.reason, "not selectable")
    -- G's events missing: refused, the selection stays (specs/0009)
    eq(run("implement.next").reason, "not available now")
    eq(vehicle.selection, 3)
    -- with G's event: the key runs
    local calls = bindInputs({ "SWITCH_IMPLEMENT", "SWITCH_IMPLEMENT_BACK" }, vehicle)
    eq(run("implement.next").via, "SWITCH_IMPLEMENT")
    eq(run("implement.previous").via, "SWITCH_IMPLEMENT_BACK")
    eq(#calls.SWITCH_IMPLEMENT, 1)
    g_inputBinding = nil
    -- detach the bucket from the loader, whatever is selected
    bucket.isDetachAllowed = function() return false, "lower it first" end
    ack = run("implement.detach", 6)
    eq(ack.ok, false)
    eq(ack.reason, "lower it first", "the game's reason (specs/0003)")
    bucket.isDetachAllowed = function() return true end
    eq(run("implement.detach", 6).ok, true, "detached")
    eq(#loader.attached, 0)
    eq(run("implement.detach", 6).reason, "not attached")
end)

-- Implement screen: pipe, discharge, cover, speed limit, width, crop --------

-- a combine with a cutter on the front and a trailer behind
local function harvestRig()
    local cutter = {
        id = 21, typeName = "cutter",
        getFullName = function() return "Cutter 9" end,
        getSpeedLimit = function() return 10 end,
        getAIWorkAreaWidth = function() return 9.04 end,
    }
    local trailer = {
        id = 22, typeName = "trailer",
        getFullName = function() return "Tipper" end,
        getSpeedLimit = function() return math.huge end,
        spec_workArea = { workAreas = {} },
        spec_dischargeable = { currentDischargeState = 0 },
        getDischargeState = function(self) return self.spec_dischargeable.currentDischargeState end,
        spec_trailer = { tipState = 0 },
        spec_cover = { hasCovers = true, state = 0, covers = { {}, {} } },
        setCoverState = function(self, s) self.spec_cover.state = s end,
        getIsNextCoverStateAllowed = function() return true end,
    }
    local combine = {
        id = 20, typeName = "combineDrivable", rootNode = 1,
        spec_motorized = {},
        spec_turnOnVehicle = {},
        on = true,
        getIsTurnedOn = function(self) return self.on end,
        getFullName = function() return "Big Combine" end,
        spec_pipe = { hasMovablePipe = true, currentState = 1, targetState = 1, numStates = 2 },
        getIsPipeStateChangeAllowed = function() return true end,
        setPipeState = function(self, s)
            self.spec_pipe.targetState = s
            self.spec_pipe.currentState = 0
        end,
        spec_dischargeable = { currentDischargeState = 0 },
        spec_combine = { lastValidInputFruitType = 3 },
        getSpeedLimit = function(_, onlyIfWorking) return onlyIfWorking and 10 or math.huge end,
        attached = { { object = cutter }, { object = trailer } },
        getAttachedImplements = function(self) return self.attached end,
        getIsAIActive = function() return false end,
        combo = 0,
        startAttacherJointCombo = function(self) self.combo = self.combo + 1 end,
    }
    cutter.getAttacherVehicle = function() return combine end
    trailer.getAttacherVehicle = function() return combine end
    g_localPlayer = { getCurrentVehicle = function() return combine end }
    return combine, cutter, trailer
end

test("implement screen: pipe, discharge, trailer, cover and the new keys in the cab", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local combine, cutter, trailer = harvestRig()
    bindInputs({ "TOGGLE_PIPE", "TOGGLE_TIPSTATE_GROUND", "LOWER_ALL_IMPLEMENTS" }, combine)
    local cover = { name = "TOGGLE_COVER" }
    g_inputBinding.nameActions.TOGGLE_COVER = cover
    g_inputBinding.actionEvents[cover] = { { isActive = true, targetObject = trailer, callback = function() end } }
    local cab = Cab.collect({})
    local head = cab.rig[1]
    eq(head.name, "Big Combine")
    eq(head.turnedOn, true, "a combine threshes: its turn on")
    eq(head.canTurnOn, true)
    eq(head.pipe.out, false, "pipe in")
    eq(head.pipe.moving, false)
    eq(head.discharging, false)
    eq(head.trailer, nil)
    eq(head.foldable, nil, "doesn't fold")
    combine.spec_foldable = { foldingParts = { {} } }
    combine.getIsUnfolded = function() return false end
    local folds = Cab.collect({}).rig[1]
    eq(folds.foldable, true, "a combine folds itself")
    eq(folds.unfolded, false)
    eq(cab.rig[2].pipe, nil, "the cutter has no pipe")
    local t = cab.rig[3]
    eq(t.trailer, true)
    eq(t.discharging, false)
    eq(t.cover.open, false)
    eq(cab.keys.pipe, 20)
    eq(cab.keys.unload, 20, "no TOGGLE_TIPSTATE: the ground key's tool")
    eq(cab.keys.cover, 22)
    eq(cab.keys.lowerAll, 20)
    combine:setPipeState(2)
    trailer.spec_dischargeable.currentDischargeState = 2
    trailer.spec_cover.state = 1
    cab = Cab.collect({})
    eq(cab.rig[1].pipe.out, true, "going out")
    eq(cab.rig[1].pipe.moving, true)
    eq(cab.rig[3].discharging, true, "tipping to the ground")
    eq(cab.rig[3].cover.open, true)
    g_inputBinding = nil
end)

test("implement screen: speed limit, working width and crop in the vehicles topic", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fillTypeManager = nil, nil, nil
    g_fruitTypeManager = { getFillTypeByFruitTypeIndex = function(_, i)
        return i == 3 and { name = "WHEAT", title = "Wheat" } or nil
    end }
    local combine = harvestRig()
    g_currentMission = { vehicleSystem = { vehicles = { combine } } }
    local v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.crop.name, "wheat")
    eq(v.crop.title, "Wheat")
    eq(v.speedLimit, 10, "the rig's limit while working")
    local cutter, trailer = v.implements[1], v.implements[2]
    eq(cutter.speedLimit, 10)
    eq(cutter.workWidth, 9, "the AI work area's width, rounded")
    eq(trailer.speedLimit, nil, "no limit")
    eq(trailer.workWidth, nil, "no work areas")
    combine.spec_combine.lastValidInputFruitType = 0
    eq(Companion.Collectors.Vehicles.collect({}).vehicles[1].crop, nil, "nothing harvested yet")
    g_fruitTypeManager = nil
end)

test("vehicles topic: each work area's span across the rig (specs/0013 revision 3)", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fillTypeManager, g_fruitTypeManager = nil, nil, nil, nil
    -- each node's x in the tractor's frame; GIANTS' local +x is left, so
    -- the left wing has positive x and comes out as negative metres
    local xOf = { [101] = 4.61, [102] = 1.5, [103] = 4.6, [111] = -1.5, [112] = -4.6, [113] = -1.5,
        [121] = 16.5, [122] = -16.5, [123] = 16.5 }
    localToLocal = function(node, to)
        assert(to == 1, "into the tractor's root node")
        return xOf[node], 0, 0
    end
    g_workAreaTypeManager = { getWorkAreaTypeIsAIArea = function(_, t) return t ~= 9 end }
    local mower = { id = 31, typeName = "mower", getFullName = function() return "Butterfly" end,
        spec_workArea = { workAreas = {
            { type = 1, start = 101, width = 102, height = 103 },
            { type = 1, start = 111, width = 112, height = 113 },
            -- not an AI area (a roller, a rut): left out, as getAIWorkAreaWidth does
            { type = 9, start = 121, width = 122, height = 123 },
        } } }
    local sprayer = { id = 32, typeName = "sprayer", getFullName = function() return "Boom" end,
        spec_workArea = { workAreas = { { type = 1, start = 121, width = 122, height = 123 } } } }
    local trailer = { id = 33, typeName = "trailer", getFullName = function() return "Tipper" end,
        spec_workArea = { workAreas = {} } }
    local tractor = { id = 30, typeName = "tractor", rootNode = 1, spec_motorized = {},
        getFullName = function() return "T7" end,
        attached = { { object = mower }, { object = sprayer }, { object = trailer } },
        getAttachedImplements = function(self) return self.attached end }
    for _, o in ipairs({ mower, sprayer, trailer }) do
        o.getAttacherVehicle = function() return tractor end
    end
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor } } }
    local impl = Companion.Collectors.Vehicles.collect({}).vehicles[1].implements
    eq(Json.encode(impl[1].workSpans), "[[-4.6,-1.5],[1.5,4.6]]", "two wings, left first, metres right of the centre")
    eq(Json.encode(impl[2].workSpans), "[[-16.5,16.5]]", "one boom")
    eq(impl[3].workSpans, nil, "no work areas")
    localToLocal = nil
    eq(Companion.Collectors.Vehicles.collect({}).vehicles[1].implements[1].workSpans, nil, "no engine call: nil")
    g_workAreaTypeManager, g_localPlayer, g_currentMission = nil, nil, nil
end)

test("vehicles topic: what Precision Farming's nozzles spray (specs/0013 revision 4)", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fillTypeManager, g_fruitTypeManager, g_workAreaTypeManager = nil, nil, nil, nil, nil
    -- nine nozzles 3 m apart across a 27 m boom: node 200 + i at x = 12 - 3 (i - 1)
    -- (GIANTS' +x left), the middle three on
    localToLocal = function(node, to)
        assert(to == 1, "into the tractor's root node")
        return 12 - 3 * (node - 201), 0, 0
    end
    local effects = {}
    for i = 1, 9 do
        effects[i] = { effectNode = 200 + i, isActive = i >= 4 and i <= 6 }
    end
    local boom = { id = 41, typeName = "sprayer", getFullName = function() return "Boom" end, spec_sprayer = {},
        ["spec_FS25_precisionFarming.extendedSprayerEffects"] = { sprayerEffects = effects } }
    local spreader = { id = 42, typeName = "sprayer", getFullName = function() return "Spreader" end, spec_sprayer = {} }
    local tractor = { id = 40, typeName = "tractor", rootNode = 1, spec_motorized = {},
        getFullName = function() return "T7" end,
        attached = { { object = boom }, { object = spreader } },
        getAttachedImplements = function(self) return self.attached end }
    for _, o in ipairs({ boom, spreader }) do
        o.getAttacherVehicle = function() return tractor end
    end
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor } } }
    local collect = function() return Companion.Collectors.Vehicles.collect({}).vehicles[1].implements end
    local impl = collect()
    eq(Json.encode(impl[1].spraySpans), "[[-4.5,4.5]]", "the middle three nozzles: 9 m in the middle")
    eq(impl[2].spraySpans, nil, "no Precision Farming nozzles")
    effects[1].isActive, effects[9].isActive = true, true
    eq(Json.encode(collect()[1].spraySpans), "[[-13.5,-10.5],[-4.5,4.5],[10.5,13.5]]", "the ends: the gap to the one beside")
    for _, e in ipairs(effects) do
        e.isActive = false
    end
    eq(Json.encode(collect()[1].spraySpans), "[]", "none on")
    localToLocal, g_localPlayer, g_currentMission = nil, nil, nil
end)

test("vehicles topic: a self-propelled sprayer's own boom: width, spans and nozzles on the vehicle (specs/0013 trail)", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fillTypeManager, g_fruitTypeManager = nil, nil, nil, nil
    g_workAreaTypeManager = { getWorkAreaTypeIsAIArea = function() return true end }
    -- a 36 m boom across the vehicle's own frame (GIANTS' +x left), its
    -- middle nozzles on
    local xOf = { [121] = 18, [122] = -18, [123] = 18, [201] = 3, [202] = 0, [203] = -3 }
    localToLocal = function(node, to)
        assert(to == 1, "into its own root node")
        return xOf[node], 0, 0
    end
    local rogator = { id = 50, typeName = "selfPropelledSprayer", rootNode = 1, spec_motorized = {}, spec_sprayer = {},
        getFullName = function() return "RoGator 600" end,
        getAIWorkAreaWidth = function() return 36.04 end,
        spec_workArea = { workAreas = { { type = 1, start = 121, width = 122, height = 123, workWidth = 36 } } },
        ["spec_FS25_precisionFarming.extendedSprayerEffects"] = { sprayerEffects = {
            { effectNode = 201, isActive = false }, { effectNode = 202, isActive = true },
            { effectNode = 203, isActive = false } } },
        getAttachedImplements = function() return {} end }
    g_localPlayer = { getCurrentVehicle = function() return rogator end }
    g_currentMission = { vehicleSystem = { vehicles = { rogator } } }
    local v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.workWidth, 36, "the AI work area's width, as a tool's")
    eq(Json.encode(v.workSpans), "[[-18,18]]", "its boom across its own centre line")
    eq(Json.encode(v.spraySpans), "[[-1.5,1.5]]", "the nozzle on")
    -- a tractor has no work areas and no sprayer: none of the three
    local tractor = { id = 51, typeName = "tractor", rootNode = 1, spec_motorized = {},
        getFullName = function() return "T7" end, getAttachedImplements = function() return {} end }
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor } } }
    local t = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(t.workWidth, nil)
    eq(t.workSpans, nil)
    eq(t.spraySpans, nil)
    localToLocal, g_workAreaTypeManager, g_localPlayer, g_currentMission = nil, nil, nil, nil
end)

test("harvester screen: straw, its key, worked area and Precision Farming's yield", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local combine = harvestRig()
    combine.spec_combine.swath = { isAvailable = true }
    combine.spec_combine.chopper = { isAvailable = true }
    combine.spec_combine.isSwathActive = false
    combine.setIsSwathActive = function(self, on) self.spec_combine.isSwathActive = on end
    bindInputs({ "TOGGLE_CHOPPER" }, combine)
    local cab = Cab.collect({})
    eq(cab.rig[1].straw.swath, false, "chopping")
    eq(cab.rig[2].straw, nil, "the cutter has no straw")
    eq(cab.keys.straw, 20)
    g_inputBinding = nil
    combine.spec_combine.chopper.isAvailable = false
    eq(Cab.collect({}).rig[1].straw, nil, "no choice: no straw")
    combine.spec_combine.chopper.isAvailable = true

    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fillTypeManager, g_fruitTypeManager = nil, nil, nil, nil
    combine.spec_combine.workedHectars = 12.345
    combine.spec_combine.workedHectarsInitial = 10
    g_currentMission = { vehicleSystem = { vehicles = { combine } } }
    local v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.hectares.run, 2.35, "this run")
    eq(v.hectares.total, 12.35)
    eq(v.yield, nil, "no Precision Farming")
    combine["spec_FS25_precisionFarming.extendedCombine"] =
        { lastYieldWeight = 7.94, lastYieldPercentage = 79, lastYieldPotential = 100 }
    v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.yield.tPerHa, 7.9)
    eq(v.yield.pct, 79)
    eq(v.yield.potential, 100)
    eq(v.implements[1].hectares, nil, "only the controlled vehicle")
end)

test("trailer fill limit: maxReached and the litres a unit stops at", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager = nil, nil
    g_fillTypeManager = { getFillTypeByIndex = function(_, i)
        return ({ [5] = { name = "SEEDS", title = "Seeds", massPerLiter = 0.0005 },
                  [7] = { name = "FERTILIZER", title = "Solid Fertilizer", massPerLiter = 0.001 } })[i]
    end }
    local seeder = {
        id = 1, rootNode = 1, maxComponentMass = 9, reached = false, available = 0.2,
        getMaxComponentMassReached = function(self) return self.reached end,
        getAvailableComponentMass = function(self) return self.available end,
        spec_fillUnit = { fillUnits = {
            { capacity = 1400, fillLevel = 1000, fillType = 5 },
            { capacity = 1400, fillLevel = 1063, fillType = 7 },
            { capacity = 1400, fillLevel = 100, fillType = 7, ignoreFillLimit = true },
            { capacity = 1400, fillLevel = 0, fillType = 0 },
        } },
    }
    g_currentMission = { vehicleSystem = { vehicles = { seeder } }, missionInfo = { trailerFillLimit = true } }
    g_localPlayer = { getCurrentVehicle = function() return seeder end }
    local fills = function() return Companion.Collectors.Vehicles.collect({}).vehicles[1].fills end
    local f = fills()
    eq(f[1].limit, nil, "1000 L + 0.2 t of seeds reaches the capacity: no limit")
    eq(f[2].limit, 1263, "1063 L + 0.2 t of fertilizer")
    eq(f[2].maxReached, nil)
    eq(f[3].limit, nil, "ignores the fill limit")
    eq(f[4].limit, nil, "empty: no fill type to weigh")
    seeder.available = 0.1
    eq(fills()[1].limit, 1200, "1000 L + 0.1 t of seeds")
    seeder.reached, seeder.available = true, 0
    f = fills()
    eq(f[2].maxReached, true)
    eq(f[2].limit, 1063, "stops where it is")
    eq(f[3].maxReached, nil, "ignores the fill limit")
    g_currentMission.missionInfo.trailerFillLimit = false
    f = fills()
    eq(f[2].maxReached, nil, "setting off")
    eq(f[2].limit, nil, "setting off")
    seeder.maxComponentMass = math.huge
    g_currentMission.missionInfo.trailerFillLimit = true
    eq(fills()[2].maxReached, nil, "no maximum mass")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvester screen: fills carry massPerLiter when the fill type has one", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager = nil, nil
    g_fillTypeManager = { getFillTypeByIndex = function(_, i)
        return ({ [6] = { name = "WHEAT", title = "Wheat", massPerLiter = 0.00078 },
                  [8] = { name = "WATER", title = "Water" } })[i]
    end }
    local combine = { id = 1, rootNode = 1, spec_fillUnit = { fillUnits = {
        { capacity = 9300, fillLevel = 6700, fillType = 6 },
        { capacity = 500, fillLevel = 100, fillType = 8 },
        { capacity = 500, fillLevel = 0, fillType = 0 },
    } } }
    g_currentMission = { vehicleSystem = { vehicles = { combine } }, missionInfo = {} }
    g_localPlayer = { getCurrentVehicle = function() return combine end }
    local f = Companion.Collectors.Vehicles.collect({}).vehicles[1].fills
    eq(f[1].massPerLiter, 0.00078, "wheat")
    eq(f[2].massPerLiter, nil, "a fill type without one")
    eq(f[3].massPerLiter, nil, "empty: no fill type")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

-- Vehicle screen (specs/0002): couplings, what's on the loader, the target --

test("vehicle screen: rig entries carry the joint's type name, none for the vehicle", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local vehicle, loader = c3Rig()
    AttacherJoints = { jointTypeNameToInt = { implement = 1, trailer = 2, attachableFrontloader = 9, frontloader = 10 } }
    vehicle.spec_attacherJoints.attacherJoints[6].jointType = 9
    vehicle.spec_attacherJoints.attacherJoints[5].jointType = 1
    loader.spec_attacherJoints.attacherJoints[1].jointType = 10
    local rig = Cab.collect({}).rig
    eq(rig[1].joint, nil, "the vehicle")
    eq(rig[2].joint, "attachableFrontloader", "the loader on the tractor")
    eq(rig[3].joint, "frontloader", "the bucket on the loader")
    eq(rig[4].joint, "implement", "the cultivator")
    -- a type no name was registered for, and no registry at all
    vehicle.spec_attacherJoints.attacherJoints[5].jointType = 77
    eq(Cab.collect({}).rig[4].joint, nil, "unknown type")
    AttacherJoints = nil
    vehicle.spec_attacherJoints.attacherJoints[5].jointType = 1
    eq(Cab.collect({}).rig[2].joint, nil, "no registry")
    localToLocal = nil
end)

-- a tractor at the origin with a front loader and pallet forks on it, and
-- the vehicles around it; positions by node (x, z)
local function loaderYard()
    loadVehicles()
    Companion.Collectors.Vehicles.reset()
    local at = {}
    getWorldTranslation = function(node) local p = at[node] or { 0, 0 }; return p[1], 0, p[2] end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager = nil, nil
    g_fillTypeManager = { getFillTypeByIndex = function(_, i)
        return ({ [3] = { name = "POTATO", title = "Potatoes", massPerLiter = 0.00067 },
                  [4] = { name = "SEEDS", title = "Seeds", massPerLiter = 0.0005 } })[i]
    end }
    local function fillUnits(list)
        return { fillUnits = list }
    end
    -- a vehicle with fill units that accept the listed fill types
    local function tank(id, x, z, farm, accepts, units, extra)
        local v = { id = id, rootNode = 100 + id, typeName = "trailer",
            spec_fillUnit = fillUnits(units),
            getOwnerFarmId = function() return farm end,
            getFillUnitAllowsFillType = function(_, unit, ft) return accepts[unit] ~= nil and accepts[unit][ft] == true end,
            getFullName = function() return "Tank " .. id end }
        for k, val in pairs(extra or {}) do
            v[k] = val
        end
        at[v.rootNode] = { x, z }
        return v
    end
    local pallet = tank(30, 0, 3, 1, { { [4] = true } }, { { capacity = 1000, fillLevel = 800, fillType = 4 } },
        { isPallet = true, typeName = "pallet", getFullName = function() return "Seed pallet" end })
    local forks = { id = 6, rootNode = 106, typeName = "dynamicMountAttacherImplement",
        getFullName = function() return "Pallet Fork" end,
        spec_dynamicMountAttacher = { dynamicMountedObjects = {} } }
    at[106] = { 0, 3 }
    local loader = { id = 5, rootNode = 105, typeName = "attachableFrontloader",
        getFullName = function() return "Quicke Q6M" end,
        getAttachedImplements = function() return { { object = forks, jointDescIndex = 1 } } end }
    at[105] = { 0, 2 }
    local tractor = { id = 1, rootNode = 101, typeName = "tractor",
        getOwnerFarmId = function() return 1 end,
        getAttachedImplements = function() return { { object = loader, jointDescIndex = 1 } } end }
    forks.getRootVehicle = function() return tractor end
    loader.getRootVehicle = function() return tractor end
    tractor.getRootVehicle = function() return tractor end
    local trailer = tank(10, 0, 9, 1, { { [3] = true, [4] = true } },
        { { capacity = 22000, fillLevel = 14200, fillType = 3 } })
    trailer.getFillUnitFreeCapacity = function(self, unit) return 22000 - self.spec_fillUnit.fillUnits[unit].fillLevel end
    local others = tank(11, 0, 5, 2, { { [4] = true } }, { { capacity = 5000, fillLevel = 0, fillType = 0 } })
    local refuser = tank(12, 0, 6, 1, { { [9] = true } }, { { capacity = 5000, fillLevel = 0, fillType = 0 } })
    local far = tank(13, 0, 30, 1, { { [4] = true } }, { { capacity = 5000, fillLevel = 0, fillType = 0 } })
    local seeder = tank(14, 0, 12, 1, { { [9] = true }, { [4] = true } },
        { { capacity = 3000, fillLevel = 0, fillType = 0 }, { capacity = 5000, fillLevel = 2900, fillType = 4 } },
        { typeName = "sowingMachine" })
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor, loader, forks, pallet, trailer, others, refuser,
        far, seeder } }, missionInfo = {} }
    return { tractor = tractor, forks = forks, pallet = pallet, trailer = trailer, seeder = seeder, at = at }
end

local function controlledEntry()
    local data = Companion.Collectors.Vehicles.collect({})
    for _, v in ipairs(data.vehicles) do
        if v.id == data.controlledId then
            return v
        end
    end
end

test("vehicle screen: carried lists mounted pallets and bigbags with fills, absent with nothing mounted", function()
    local yard = loaderYard()
    eq(controlledEntry().carried, nil, "nothing on the forks")
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects[yard.pallet] = yard.pallet
    local carried = controlledEntry().carried
    eq(#carried, 1)
    eq(carried[1].id, 30)
    eq(carried[1].name, "Seed pallet")
    eq(carried[1].pallet, true)
    eq(carried[1].bigBag, false)
    eq(carried[1].fills[1].fillType, "seeds")
    eq(carried[1].fills[1].level, 800)
    eq(carried[1].fills[1].massPerLiter, 0.0005)
    -- a bigbag hangs on the forks too: listed after, by id
    local bag = { id = 31, typeName = "bigBag", spec_bigBag = {}, rootNode = 131,
        getFullName = function() return "Seed bigbag" end,
        spec_fillUnit = { fillUnits = { { capacity = 1000, fillLevel = 1000, fillType = 4 } } } }
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects[bag] = bag
    carried = controlledEntry().carried
    eq(#carried, 2)
    eq(carried[2].id, 31)
    eq(carried[2].bigBag, true)
    eq(carried[2].pallet, false)
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: target is the nearest farm vehicle within 15 m that takes the fill type", function()
    local yard = loaderYard()
    eq(controlledEntry().target, nil, "nothing carried, nothing picked before")
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects[yard.pallet] = yard.pallet
    local t = controlledEntry().target
    -- the pallet (on the forks) and 11 (another farm's, 4 m nearer) and 12
    -- (refuses seeds) are left out; 10 at 9 m from the tractor (the
    -- vehicle, not the forks: spec 0002) wins over 14
    eq(t.id, 10, "the trailer")
    eq(t.name, "Tank 10")
    eq(t.distance, 9)
    eq(t.fillType, "seeds")
    eq(#t.fills, 1, "the accepting unit only")
    eq(t.fills[1].level, 14200)
    eq(t.fills[1].capacity, 22000)
    eq(t.fills[1].free, 7800, "the game's free capacity")
    eq(t.stale, nil)
    -- the trailer drives off: the seeder at 12 m, its second unit
    yard.at[110] = { 0, 60 }
    t = controlledEntry().target
    eq(t.id, 14)
    eq(t.fills[1].unit, 2, "the unit that takes seeds")
    eq(t.fills[1].level, 2900)
    -- out of range: the last target stays, stale, with its distance
    yard.at[114] = { 0, 88 }
    t = controlledEntry().target
    eq(t.id, 14)
    eq(t.stale, true)
    eq(t.distance, 88)
    -- the forks are empty: the last fill type still picks the target
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects = {}
    yard.at[114] = { 0, 12 }
    t = controlledEntry().target
    eq(t.id, 14, "the seeder again, for the last carried seeds")
    eq(t.stale, nil)
    eq(t.fillType, "seeds")
    -- in the own rig: never a target
    yard.tractor.getAttachedImplements = function()
        return { { object = yard.seeder, jointDescIndex = 2 } }
    end
    yard.seeder.getRootVehicle = function() return yard.tractor end
    eq(controlledEntry().target, nil, "no loader in the rig: no target")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: a bigbag on a lifter is carried and picks the target, no bucket or forks", function()
    local yard = loaderYard()
    -- the spike's Quicke BIG BAG LIFTER: no shovel, no dynamic mount; the
    -- bag hangs on it by its own joint, as an attached implement
    local bag = { id = 31, typeName = "bigBag", spec_bigBag = {}, isPallet = true, rootNode = 131,
        getFullName = function() return "Lizard Seeds" end,
        spec_fillUnit = { fillUnits = { { capacity = 1000, fillLevel = 1000, fillType = 4 } } } }
    local lifter = { id = 16, typeName = "implement", rootNode = 116,
        getFullName = function() return "Quicke BIG BAG LIFTER" end,
        getAttachedImplements = function() return { { object = bag, jointDescIndex = 1 } } end }
    local loader = yard.tractor.getAttachedImplements()[1].object
    loader.getAttachedImplements = function() return { { object = lifter, jointDescIndex = 1 } } end
    for _, o in ipairs({ bag, lifter }) do
        o.getRootVehicle = function() return yard.tractor end
    end
    local v = controlledEntry()
    eq(#v.carried, 1)
    eq(v.carried[1].id, 31)
    eq(v.carried[1].bigBag, true)
    eq(v.target.id, 10, "the trailer takes seeds, 9 m from the tractor")
    eq(v.target.distance, 9)
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: a bucket's load picks the target, under the weight limit", function()
    local yard = loaderYard()
    -- a bucket on the loader in place of the forks
    local bucket = { id = 7, rootNode = 107, typeName = "shovel", spec_shovel = {},
        getFullName = function() return "Albutt Bucket" end,
        spec_fillUnit = { fillUnits = { { capacity = 2000, fillLevel = 1640, fillType = 3 } } } }
    yard.at[107] = { 0, 3 }
    local loader = yard.tractor.getAttachedImplements()[1].object
    loader.getAttachedImplements = function() return { { object = bucket, jointDescIndex = 1 } } end
    bucket.getRootVehicle = function() return yard.tractor end
    g_currentMission.missionInfo.trailerFillLimit = true
    yard.trailer.maxComponentMass = 15
    yard.trailer.getMaxComponentMassReached = function() return false end
    yard.trailer.getAvailableComponentMass = function() return 5.2 end
    local v = controlledEntry()
    eq(v.carried, nil, "a bucket carries no objects")
    local t = v.target
    eq(t.id, 10, "the trailer takes potatoes")
    eq(t.fillType, "potato")
    eq(t.massLimit.max, 15)
    near(t.massLimit.mass, 9.8, "max - available")
    eq(t.massLimit.reached, false)
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: target.tanks lists the HUD's units, accepts on the one that takes the load, absent with one (specs/0002 revision 3)", function()
    local yard = loaderYard()
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects[yard.pallet] = yard.pallet
    local t = controlledEntry().target
    eq(t.id, 10, "the trailer")
    eq(t.tanks, nil, "one unit: no tanks")
    -- the trailer drives off: the seeder, its fertilizer and seed tanks
    yard.at[110] = { 0, 60 }
    t = controlledEntry().target
    eq(t.id, 14)
    eq(#t.tanks, 2)
    eq(t.tanks[1].unit, 1)
    eq(t.tanks[1].capacity, 3000)
    eq(t.tanks[1].accepts, nil, "takes something else")
    eq(t.tanks[2].unit, 2)
    eq(t.tanks[2].level, 2900)
    eq(t.tanks[2].fillType, "seeds")
    eq(t.tanks[2].accepts, true, "the unit that takes seeds")
    eq(t.fills[1].unit, 2, "fills keeps the accepting unit alone")
    -- a unit the HUD hides isn't a tank
    yard.seeder.spec_fillUnit.fillUnits[1].showOnHud = false
    eq(controlledEntry().target.tanks, nil, "one unit on the HUD")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: target.surface: 16 heights front to back from the fill plane, every 2 s; absent without one or when it fails (specs/0002 revision 3)", function()
    local yard = loaderYard()
    yard.forks.spec_dynamicMountAttacher.dynamicMountedObjects[yard.pallet] = yard.pallet
    g_time = 1000
    eq(controlledEntry().target.surface, nil, "no fill volume")
    -- the engine's fill plane (unverified): higher toward the front (+z)
    local calls = {}
    getFillPlaneHeightAtLocalPos = function(node, x, z)
        calls[#calls + 1] = { node, x, z }
        return 0.2 + math.max(0, z) * 0.08
    end
    yard.trailer.size = { length = 8 }
    yard.trailer.spec_fillVolume = { volumes = { { volume = 501, baseNode = 500, heightOffset = 0.2 } } }
    g_time = 3100
    local s = controlledEntry().target.surface
    eq(#s.heights, 16)
    eq(s.length, 8)
    near(s.heights[1], 0.3, "the front: z 3.75 m, above the floor")
    eq(s.heights[16], 0, "the back")
    eq(#calls, 16)
    eq(calls[1][1], 501, "the fill plane")
    eq(calls[1][2], 0, "along its middle")
    near(calls[1][3], 3.75)
    near(calls[16][3], -3.75)
    -- within 2 s: kept, no engine calls
    g_time = 4600
    eq(#controlledEntry().target.surface.heights, 16)
    eq(#calls, 16, "kept")
    g_time = 5200
    controlledEntry()
    eq(#calls, 32, "again after 2 s")
    -- the call fails: no surface
    getFillPlaneHeightAtLocalPos = function() error("no plane") end
    g_time = 8000
    eq(controlledEntry().target.surface, nil, "the call failed")
    -- the volume names no plane
    getFillPlaneHeightAtLocalPos = function() return 0.5 end
    yard.trailer.spec_fillVolume = { volumes = { {} } }
    g_time = 11000
    eq(controlledEntry().target.surface, nil, "no plane")
    getFillPlaneHeightAtLocalPos, g_time = nil, nil
    g_fillTypeManager, g_localPlayer = nil, nil
end)

-- Experimental theme's Harvester page (specs/0023): the trailers in reach, the pipe --

-- a combine with wheat in its tank and trailers around it, each at x, z
local function trailerYard()
    loadVehicles()
    Companion.Collectors.Vehicles.reset()
    local at = {}
    getWorldTranslation = function(node) local p = at[node] or { 0, 0 }; return p[1], 0, p[2] end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    g_storeManager, g_brandManager, g_fruitTypeManager = nil, nil, nil
    g_fillTypeManager = { getFillTypeByIndex = function(_, i)
        return ({ [3] = { name = "WHEAT", title = "Wheat", massPerLiter = 0.00079 },
                  [9] = { name = "SLURRY", title = "Slurry" } })[i]
    end }
    local combine, cutter, tipper = harvestRig()
    combine.getOwnerFarmId = function() return 1 end
    combine.spec_fillUnit = { fillUnits = { { capacity = 9000, fillLevel = 6000, fillType = 3 } } }
    combine.getDischargeState = function(self) return self.spec_dischargeable.currentDischargeState end
    combine.getRootVehicle = function() return combine end
    cutter.getRootVehicle = function() return combine end
    tipper.getRootVehicle = function() return combine end
    -- the tipper hangs on the combine: in its own rig, never a trailer in reach
    tipper.spec_fillUnit = { fillUnits = { { capacity = 4000, fillLevel = 0, fillType = 0 } } }
    tipper.getFillUnitAllowsFillType = function() return true end
    tipper.getOwnerFarmId = function() return 1 end
    at[1] = { 0, 0 }
    local function trailer(id, x, z, takes, level, farm)
        local t = { id = id, rootNode = 100 + id, typeName = "trailer",
            spec_fillUnit = { fillUnits = { { capacity = 20000, fillLevel = level, fillType = level > 0 and takes or 0 } } },
            getOwnerFarmId = function() return farm or 1 end,
            getFillUnitAllowsFillType = function(_, unit, ft) return unit == 1 and ft == takes end,
            getFullName = function() return "Trailer " .. id end }
        t.getRootVehicle = function() return t end
        at[t.rootNode] = { x, z }
        return t
    end
    local near = trailer(40, 9, 0, 3, 7000)
    local list = { combine, cutter, tipper, near,
        trailer(41, 0, 210, 3, 0), trailer(42, 0, 250, 3, 0), trailer(43, 0, 280, 3, 0),
        trailer(44, 0, 5, 9, 0), trailer(45, 0, 320, 3, 0), trailer(46, 0, 20, 3, 0, 2) }
    g_currentMission = { vehicleSystem = { vehicles = list }, missionInfo = {} }
    return { combine = combine, near = near, at = at, list = list }
end

local function harvestEntry()
    local data = Companion.Collectors.Vehicles.collect({})
    for _, v in ipairs(data.vehicles) do
        if v.id == data.controlledId then
            return v
        end
    end
end

test("harvest: the three nearest trailers within 300 m that take the crop, nearest first (specs/0023)", function()
    trailerYard()
    local h = harvestEntry().harvest
    eq(#h.trailers, 3, "three at most")
    eq(h.trailers[1].id, 40, "the nearest that takes wheat")
    eq(h.trailers[1].distance, 9)
    eq(h.trailers[1].fills[1].level, 7000)
    eq(h.trailers[1].fills[1].capacity, 20000)
    eq(h.trailers[1].fills[1].fillType, "wheat")
    eq(h.trailers[1].underPipe, false, "the pipe is in")
    eq(h.trailers[2].id, 41, "then 210 m (44 takes slurry only, 46 is another farm's, the tipper is in the rig)")
    eq(h.trailers[3].id, 42, "then 250 m; 280 m is the fourth, 320 m is out of reach")
    eq(h.pipe.over, false)
    eq(h.pipe.discharging, false)
    for _, v in ipairs(Companion.Collectors.Vehicles.collect({}).vehicles) do
        if v.id ~= 20 then eq(v.harvest, nil, "only the controlled combine") end
    end
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvest: the crop from the last fruit with the tank empty; none known, no trailers (specs/0023)", function()
    local yard = trailerYard()
    yard.combine.spec_fillUnit.fillUnits[1] = { capacity = 9000, fillLevel = 0, fillType = 0 }
    g_fruitTypeManager = { getFillTypeByFruitTypeIndex = function(_, i)
        return i == 3 and { index = 3, name = "WHEAT", title = "Wheat" } or nil
    end }
    eq(harvestEntry().harvest.trailers[1].id, 40, "the last crop threshed")
    g_fruitTypeManager = nil
    local h = harvestEntry().harvest
    eq(#h.trailers, 0, "no crop known: none takes it")
    eq(h.pipe.over, false)
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvest: underPipe and pipe.over from the pipe's target, discharging while crop flows (specs/0023)", function()
    local yard = trailerYard()
    local pipe = yard.combine.spec_pipe
    pipe.targetState, pipe.currentState = 2, 2
    -- Pipe.lua: the nearest object in the pipe's triggers, by its network id
    pipe.nearestObjectInTriggers = { objectId = 940, fillUnitIndex = 1 }
    NetworkUtil = { getObject = function(id) return id == 940 and yard.near or nil end }
    yard.combine.spec_dischargeable.currentDischargeState = 1
    local h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, true, "the pipe's target")
    eq(h.trailers[2].underPipe, false)
    eq(h.pipe.over, true)
    eq(h.pipe.discharging, true)
    -- the triggers empty: Dischargeable's target object at the current node
    pipe.nearestObjectInTriggers = { objectId = nil, fillUnitIndex = 0 }
    yard.combine.spec_dischargeable.currentDischargeNode = { node = 5 }
    yard.combine.getDischargeTargetObject = function(_, node) return node.node == 5 and yard.near or nil end
    h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, true, "the discharge node's target")
    yard.combine.getDischargeTargetObject = function() return nil end
    h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, false, "the game names no target")
    eq(h.pipe.over, false)
    -- the pipe in: never over, whatever the game's last target
    yard.combine.getDischargeTargetObject = function() return yard.near end
    pipe.targetState = 1
    yard.combine.spec_dischargeable.currentDischargeState = 0
    h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, false, "pipe in")
    eq(h.pipe.over, false)
    eq(h.pipe.discharging, false)
    NetworkUtil = nil
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvest: the name that found the pipe's target is logged once each (specs/0023)", function()
    local yard = trailerYard()
    local pipe = yard.combine.spec_pipe
    pipe.targetState, pipe.currentState = 2, 2
    pipe.nearestObjectInTriggers = { objectId = 940, fillUnitIndex = 1 }
    NetworkUtil = { getObject = function(id) return id == 940 and yard.near or nil end }
    Companion.Collectors.Vehicles.pipeVia = {}
    local printed, oldPrint = {}, print
    print = function(s) printed[#printed + 1] = s end
    harvestEntry()
    harvestEntry()
    pipe.nearestObjectInTriggers = { objectId = nil, fillUnitIndex = 0 }
    yard.combine.spec_dischargeable.currentDischargeNode = { node = 5 }
    yard.combine.getDischargeTargetObject = function() return yard.near end
    harvestEntry()
    yard.combine.getDischargeTargetObject = function() return nil end
    harvestEntry()
    print = oldPrint
    eq(#printed, 2, "once per name, only when it found one")
    eq(printed[1], "[FS25_Companion] pipe target via nearestObjectInTriggers")
    eq(printed[2], "[FS25_Companion] pipe target via getDischargeTargetObject")
    NetworkUtil = nil
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvest: without the target's names, under the pipe is within 4 m with the pipe out (specs/0023)", function()
    local yard = trailerYard()
    yard.at[yard.near.rootNode] = { 3.5, 0 }
    local h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, false, "pipe in")
    yard.combine.spec_pipe.targetState = 2
    h = harvestEntry().harvest
    eq(h.trailers[1].underPipe, true, "3.5 m, the pipe out")
    eq(h.pipe.over, true)
    yard.at[yard.near.rootNode] = { 6, 0 }
    eq(harvestEntry().harvest.trailers[1].underPipe, false, "6 m")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("harvest: none on a tractor or a trailer (specs/0023)", function()
    local yard = trailerYard()
    g_localPlayer = { getCurrentVehicle = function() return yard.near end }
    local v = harvestEntry()
    eq(v.id, 40)
    eq(v.harvest, nil, "not a combine")
    g_fillTypeManager, g_localPlayer = nil, nil
end)

test("vehicle screen: the engine's temperature only, the game has no warning level", function()
    loadVehicles()
    getWorldTranslation = function() return 0, 0, 0 end
    localDirectionToWorld = function() return 0, 0, -1 end
    FillType = { UNKNOWN = 0 }
    -- the spike's table (Merlo and L90H alike), and a field that isn't there
    local tractor = { id = 1, rootNode = 1, spec_motorized = { motorTemperature = { value = 104, valueMin = 20,
        valueMax = 120, warningTemperature = 95 } } }
    g_localPlayer = { getCurrentVehicle = function() return tractor end }
    g_currentMission = { vehicleSystem = { vehicles = { tractor } }, missionInfo = {} }
    local v = Companion.Collectors.Vehicles.collect({}).vehicles[1]
    eq(v.motorTemp, 104)
    eq(v.temperatureWarning, nil, "never sent")
    g_localPlayer = nil
end)

test("commands, implement screen: lower all, pipe, unload, cover as their keys, else not available", function()
    if TMP_DIR == nil then
        return
    end
    local combine, cutter, trailer = harvestRig()
    -- Lower all is checked (spec 0003 revision 2): the combo lowers the
    -- header, as Ctrl+V; a trailer doesn't lower (specs/0012: its joint
    -- says, the header's lowers)
    cutter.lowered = false
    cutter.getIsLowered = function(self) return self.lowered end
    cutter.getActiveInputAttacherJoint = function() return { allowsLowering = true } end
    combine.startAttacherJointCombo = function(self)
        self.combo = self.combo + 1
        cutter.lowered = not cutter.lowered
    end
    trailer.getAllowsLowering = function() return false end
    local dir = TMP_DIR .. "/impcmd_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S4", function() end)
    local n = 0
    local function run(action, value, tool)
        n = n + 1
        write(n, "S4", action, nil, value, tool)
        for _ = 1, 300 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack
            end
        end
        error(action .. ": no ack")
    end
    -- no key events: each refused, nothing moved (specs/0009: no setters)
    g_inputBinding = nil
    local pipeBefore, coverBefore = combine.spec_pipe.targetState, trailer.spec_cover.state
    local ack = run("implement.lowerAll", 1)
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(combine.combo, 0, "no attacher joint combo")
    eq(run("tool.pipe", 1, 20).reason, "not available now")
    eq(combine.spec_pipe.targetState, pipeBefore, "pipe untouched")
    eq(run("implement.cover").reason, "not available now")
    eq(trailer.spec_cover.state, coverBefore, "cover untouched")
    trailer.spec_trailer.tipSideCount = 1
    ack = run("tool.tip", 1, 22)
    eq(ack.ok, false, "unloading needs the key")
    -- the pipe by its tool's id (specs/0008)
    local calls = bindInputs({ "TOGGLE_PIPE" }, combine)
    eq(run("tool.pipe", 1, 20).via, "TOGGLE_PIPE")
    combine.spec_pipe.targetState = 2
    eq(run("tool.pipe", 1, 20).already, true, "on its way out: already")
    eq(#calls.TOGGLE_PIPE, 1)
    -- with the keys: I first, Ctrl+I when only that one is live
    calls = bindInputs({ "TOGGLE_TIPSTATE_GROUND", "TOGGLE_COVER", "LOWER_ALL_IMPLEMENTS" }, trailer)
    Companion.Commands.CHECK_MAX_FRAMES = 5
    eq(run("tool.tip", 1, 22).via, "TOGGLE_TIPSTATE_GROUND")
    eq(run("implement.cover").via, "TOGGLE_COVER")
    -- revision 2: the game's Lower all key again, once (here it moves
    -- nothing, so the answer says so)
    cutter.lowered = false
    ack = run("implement.lowerAll", 1)
    Companion.Commands.CHECK_MAX_FRAMES = 240
    eq(ack.via, "LOWER_ALL_IMPLEMENTS")
    eq(#(calls.LOWER_ALL_IMPLEMENTS or {}), 1, "the game's Lower all key, once")
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(#calls.TOGGLE_TIPSTATE_GROUND, 1)
    g_inputBinding = nil
end)

test("commands: straw.set, swath or chopper as the game's key", function()
    if TMP_DIR == nil then
        return
    end
    local combine = harvestRig()
    combine.spec_combine.swath = { isAvailable = true }
    combine.spec_combine.chopper = { isAvailable = true }
    combine.spec_combine.isSwathActive = false
    combine.setIsSwathActive = function(self, on) self.spec_combine.isSwathActive = on end
    local run = c2Commands()
    g_inputBinding = nil
    local ack = run("straw.set", 1)
    eq(ack.ok, false, "no key, no setter (specs/0009)")
    eq(ack.reason, "not available now")
    eq(combine.spec_combine.isSwathActive, false, "untouched")
    eq(run("straw.set", 0).already, true, "chopping already")
    local calls = bindInputs({ "TOGGLE_CHOPPER" }, combine)
    eq(run("straw.set", 1).via, "TOGGLE_CHOPPER")
    eq(#calls.TOGGLE_CHOPPER, 1)
    g_inputBinding = nil
end)

test("cab C2: the selected implement, its fold, AI and hitch", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    local vehicle, implement = c2Tractor()
    local cab = Cab.collect({})
    eq(cab.aiActive, false)
    eq(cab.hitched, true)
    eq(cab.implement.name, "Rubin 12", "the selected implement")
    eq(cab.implement.foldable, true)
    eq(cab.implement.unfolded, false)
    eq(cab.implement.foldMoving, false)
    eq(cab.implement.canTurnOn, true)
    eq(cab.implement.canLower, true)
    implement.playing = true
    eq(Cab.collect({}).implement.foldMoving, true, "fold running: sent")
    implement.playing = false
    implement.unfolded = true
    cab = Cab.collect({})
    eq(cab.implement.foldMoving, false, "fold done")
    eq(cab.implement.unfolded, true)
    -- no animation API: the fold's time between the ends
    implement.getIsAnimationPlaying = nil
    implement.spec_foldable.foldAnimTime = 0.5
    eq(Cab.collect({}).implement.foldMoving, true, "moving by the fold's time")
    -- which way: foldMoveDirection 1 folds a mower (spikes 0.0.5, 0.0.6);
    -- a tool whose fold runs the other way (turnOnFoldDirection 1: the
    -- CH7.70 and the FD250, live 0.25.0) folds at -1
    implement.spec_foldable.foldMoveDirection = 1
    eq(Cab.collect({}).implement.foldDirection, "folding")
    implement.spec_foldable.turnOnFoldDirection = 1
    eq(Cab.collect({}).implement.foldDirection, "unfolding", "the other way: 1 unfolds")
    implement.spec_foldable.foldMoveDirection = -1
    eq(Cab.collect({}).implement.foldDirection, "folding", "the other way: -1 folds")
    implement.spec_foldable.foldMoveDirection = 0
    implement.spec_foldable.turnOnFoldDirection = nil
    Cab.collect({})
    -- the tractor itself selected: the implement controls show the first
    -- attached implement; only the rig's selection changes
    vehicle.getSelectedVehicle = function(self) return self end
    cab = Cab.collect({})
    eq(cab.implement.name, "Rubin 12", "the first attached implement")
    eq(cab.rig[1].selected, true, "the tractor selected in the rig")
    eq(cab.rig[2].selected, false)
    eq(Cab.collect({}), nil, "nothing changed")
    vehicle.attached = {}
    cab = Cab.collect({})
    eq(cab.hitched, false)
    eq(cab.implement, nil, "nothing attached")
    eq(Companion.VehicleState.implement({ spec_foldable = { foldingParts = {} } }).foldable, false,
        "a foldable spec without parts doesn't fold")
end)

-- Whole mod against a stubbed game -----------------------------------------
-- Loads every file in modDesc order and runs a few frames. Needs TMP_DIR
-- with an existing FS25_Companion/ folder (createFolder is a game function).

local function stubGame()
    local implement = {
        id = 10, typeName = "plow", configFileName = "data/plow.xml",
        getFullName = function() return "Plow 3000" end,
        getIsLowered = function() return true end,
        getIsTurnedOn = function() return false end,
        getDamageAmount = function() return 0.25 end,
        spec_powerConsumer = { ptoRpm = 540 },
        getDoConsumePtoPower = function() return true end,
        getFillUnits = function() return { { capacity = 1000, fillLevel = 250, fillType = 5 } } end,
    }
    local vehicle = {
        id = 7, rootNode = 55, typeName = "tractor", configFileName = "data/t7.xml",
        getFullName = function() return "Big Tractor" end,
        getOwnerFarmId = function() return 1 end,
        getIsAIActive = function() return false end,
        getLastSpeed = function() return 5 end,
        getOperatingTime = function() return 7200000 end,
        getDamageAmount = function() return 0.1 end,
        getConsumerFillUnitIndex = function(_, fillType) return ({ [1] = 2, [2] = 3 })[fillType] end,
        getFillUnitFillLevel = function(_, unit) return ({ 4000.44, 150.55, 40 })[unit] end,
        getFillUnitCapacity = function(_, unit) return ({ 8000, 300, 50 })[unit] end,
        getFillUnitFillType = function(_, unit) return ({ 6, 1, 2 })[unit] end,
        -- the cargo unit, then diesel and DEF (consumers: not fill levels)
        getFillUnits = function() return { {}, {}, {} } end,
        getCruiseControlState = function() return 1 end,
        getCruiseControlSpeed = function() return 15 end,
        getCruiseControlMaxSpeed = function() return 40 end,
        getAttacherJointByJointDescIndex = function(_, i)
            return i == 2 and { moveAlpha = 0.65, upperAlpha = 0.2, lowerAlpha = 0.8 } or nil
        end,
        getTotalMass = function() return 9.5 end,
        getIsMotorStarted = function() return true end,
        getGearInfoToDisplay = function() return "3", "B", true, false end,
        getMotor = function()
            return {
                getLastRealMotorRpm = function() return 1500.4 end,
                getMinRpm = function() return 800 end,
                getMaxRpm = function() return 2200 end,
                getGear = function() return 4 end,
            }
        end,
        getAttachedImplements = function() return { { object = implement, jointDescIndex = 2 } } end,
        spec_motorized = {
            engineStarted = false, isMotorStarted = false, motorTemperature = { value = 80 }, lastFuelUsageDisplay = 12.34,
        },
        spec_lights = { isLightOn = true },
        spec_wearable = {},
    }
    local parked = {
        id = 9, rootNode = 66, typeName = "trailer", propertyState = 2,
        getFullName = function() return "Farmtech EDK 650" end,
        getOwnerFarmId = function() return 1 end,
        getIsAIActive = function() return false end,
        getAttacherVehicle = function() return nil end,
    }
    local hitched = {
        id = 8, rootNode = 77, typeName = "shovel",
        getFullName = function() return "Bucket" end,
        getOwnerFarmId = function() return 1 end,
        getAttacherVehicle = function() return vehicle end,
    }
    local worker = {
        id = 11, rootNode = 88, typeName = "combine",
        getFullName = function() return "Combine" end,
        getOwnerFarmId = function() return 1 end,
        getIsAIActive = function() return true end,
        getJob = function()
            return {
                getTitle = function() return "Field work" end,
                getDescription = function() return "Field 1" end,
            }
        end,
        getCurrentHelper = function() return { name = "HELPER01", title = "Anna" } end,
    }
    local player = {
        farmId = 1, nickname = "Farmer",
        currentVehicle = nil,
        getPosition = function() return 100, 40, -200 end,
        getCurrentFacingDirection = function() return 1, 0 end,
    }
    player.getCurrentVehicle = function(self) return self.currentVehicle end

    g_modSettingsDirectory = TMP_DIR .. "/"
    getUserProfileAppPath = function() return TMP_DIR .. "/" end
    createFolder = function() end
    getWorldTranslation = function() return 10, 50, -20 end
    localDirectionToWorld = function() return 0, 0, -1 end
    g_time = 5000
    getAppBasePath = function() return "C:/Games/FS25/" end
    FillType = { UNKNOWN = 0, DIESEL = 1, DEF = 2, ELECTRICCHARGE = 3, METHANE = 4 }
    g_fillTypeManager = {
        getFillTypeByIndex = function(_, i)
            return ({ [5] = { name = "SEEDS", title = "Seeds" }, [6] = { name = "WHEAT", title = "Wheat" } })[i]
        end,
    }
    g_gameSettings = {
        values = { useMiles = true, useFahrenheit = false, moneyUnit = 3 },
        getValue = function(self, id) return self.values[id] end,
    }
    g_localPlayer = player
    g_storeManager = {
        items = {
            ["data/t7.xml"] = { brandIndex = 3, categoryName = "TRACTORSM" },
            ["data/plow.xml"] = { brandIndex = 1, categoryName = "PLOWS" },
        },
        getItemByXMLFilename = function(self, file) return self.items[file] end,
        getCategoryByName = function(_, name) return name == "TRACTORSM" and { title = "Tractors M" } or nil end,
    }
    g_brandManager = {
        getBrandByIndex = function(_, i) return ({ { name = "NONE", title = "None" }, nil, { name = "NEWHOLLAND", title = "New Holland" } })[i] end,
    }
    g_farmlandManager = {
        farmlands = { { id = 1, farmId = 1, price = 1000, areaInHa = 2 } },
        getFarmlandIdAtWorldPosition = function(_, x) return x < 0 and 1 or 255 end,
    }
    g_fieldManager = {
        sprayLevelMaxValue = 2,
        fields = { {
            getId = function() return 1 end, posX = -50, posZ = 20, areaHa = 2.5,
            farmland = { id = 1 }, polygonPoints = { 501, 502, 503 },
            fieldState = { isValid = true, fruitTypeIndex = 1, growthState = 3, groundType = 6 },
        } },
    }
    g_fruitTypeManager = { fruitTypes = { { index = 1, name = "WHEAT",
        defaultMapColor = { 0.5, 0.4, 0.1, 1 }, numGrowthStates = 8 } } }
    g_farmManager = { getFarms = function() return { { farmId = 1, money = 123456.7 } } end }
    g_currentMission = {
        terrainSize = 2048,
        missionInfo = { map = {
            id = "FS25_Test.TestMap", title = "Test Map", baseDirectory = "C:/mods/FS25_Test/",
            mapXMLFilename = "map/map.xml", isModMap = true,
        } },
        hud = { ingameMap = {
            worldSizeX = 2048, mapExtensionScaleFactor = 0.5, mapExtensionOffsetX = 0.25,
            hotspots = { {
                worldX = 829.35, worldZ = -407.95, ownerFarmId = 0,
                getCategory = function() return 9 end,
                getName = function() return "Carrefour" end,
            } },
        } },
        vehicleSystem = { vehicles = { parked, vehicle, hitched, worker } },
        environment = {
            currentDay = 3, dayTime = (13 * 60 + 30) * 60000, currentSeason = 1, currentPeriod = 6,
            getDayAndDayTime = function(_, time, day) return day, time end,
            weather = {
                getCurrentMinMaxTemperatures = function() return 12, 21.04 end,
                getCurrentTemperatureTrend = function() return 1 end,
                getWeatherTypeAtTime = function() error("unknown in FS25") end,
            },
        },
    }
    local listener
    addModEventListener = function(l) listener = l end
    return player, vehicle, function() return listener end
end

-- Vehicle page's cards (specs/0003): capabilities, aimed and All commands -----

load("tests/spike_rigs.lua")
local SPIKE = MOD_ROOT .. "tests/fixtures/spike0003/"
local function spikeDump(name)
    return SpikeRigs.decode(SpikeRigs.readFile(SPIKE .. name .. ".json"))
end
local function joined(list)
    local out = {}
    for _, x in ipairs(list or {}) do
        out[#out + 1] = type(x) == "table" and x.text or x
    end
    return table.concat(out, ",")
end
local function shortSpec(name)
    return name:match("([^%.]+)$") or name
end
-- the sides the dumps don't record: the front mower and the front weight
local SIDES = { [994] = "front", [1044] = "front" }

test("capabilities: every census type, from its parts and what they hold; an unknown part adds nothing", function()
    g_inputBinding = nil
    local VS = Companion.VehicleState
    local census = spikeDump("census")
    local names = {}
    for name in pairs(census.types) do
        names[#names + 1] = name
    end
    table.sort(names)
    eq(#names, census.count, "every type")
    local full, empty, present = {}, {}, {}
    local function add(counts, can)
        for _, c in ipairs(can) do
            counts[c] = (counts[c] or 0) + 1
        end
    end
    for _, name in ipairs(names) do
        local specs = census.types[name]
        local depth, seen = 0, {}
        for _, s in ipairs(specs) do
            if not seen[shortSpec(s)] then
                seen[shortSpec(s)] = true
                present[shortSpec(s)] = (present[shortSpec(s)] or 0) + 1
            end
            if shortSpec(s) == "attachable" then
                depth = 1
            end
        end
        local function caps(list, isFull)
            local o = SpikeRigs.censusObject(list, isFull)
            return VS.capabilities(o, VS.extras(o, {}), depth)
        end
        local f = caps(specs, true)
        add(full, f.can)
        add(empty, caps(specs, false).can)
        local more = { "FS25_madeUp.laserLeveller", "hoseReel" }
        for _, s in ipairs(specs) do
            more[#more + 1] = s
        end
        eq(joined(caps(more, true).can), joined(f.can), name .. ": an unknown part adds nothing")
        -- each capability comes with its state
        for _, c in ipairs(f.can) do
            local state = ({ lower = f.lowered, turnOn = f.turnedOn, tipSide = f.tipSide, cover = f.cover,
                pipe = f.pipe, rotate = f.plow, bales = f.bales, fold = f.foldMoving, tip = true, detach = true,
                createFields = f.createFields })[c]
            assert(state ~= nil, name .. ": " .. c .. " without its state")
        end
    end
    -- with each part holding something: one capability per part, as the
    -- spike counted them; a sprayer's Dischargeable isn't tipping
    for cap, spec in pairs({ fold = "foldable", turnOn = "turnOnVehicle", cover = "cover", pipe = "pipe",
        rotate = "plow", detach = "attachable", lower = "attachable", tip = "trailer", tipSide = "trailer",
        bales = "baleCounter", createFields = "plow" }) do
        eq(full[cap], present[spec], cap .. " with full parts")
    end
    eq(full.fold, census.perCapability.fold, "fold, as the spike's census")
    eq(full.tip, 24, "tip: trailers only, not every Dischargeable (75)")
    -- what the census can't say: no unloading places, toggleable drop,
    -- slurry tanker or Precision Farming rate in it (specs/0012)
    for _, cap in ipairs({ "unload", "autoDrop", "doubledRate", "sprayRate", "width" }) do
        eq(full[cap], nil, cap .. ": not from the part alone")
    end
    -- with every part empty: only Detach, the bale counter and a plow's
    -- create fields (they hold no part: every plow has the key)
    for cap in pairs(full) do
        eq(empty[cap], (cap == "detach" or cap == "bales" or cap == "createFields") and full[cap] or nil,
            cap .. " with empty parts")
    end
end)

test("capabilities: spike 0.0.4's rigs give each member its buttons and can't-now reasons, no other keys", function()
    local VS = Companion.VehicleState
    -- specs/0012: from the parts. The sprayer's Unload from its unloading
    -- places (the key the game registers only then), no width with
    -- Precision Farming's sprayer part; the plow's create fields; the
    -- baler's pickup lowers itself and its drop toggles
    local expect = {
        mowers = { [992] = "", [994] = "lower,fold,turnOn,detach", [996] = "lower,fold,turnOn,detach" },
        trailers = { [998] = "", [1003] = "tip,tipSide,detach", [1004] = "tip,tipSide,detach" },
        sprayer = { [1033] = "", [1031] = "fold,turnOn,unload,detach" },
        plow = { [1035] = "", [1037] = "lower,fold,rotate,createFields,detach" },
        baler = { [1035] = "", [1041] = "lower,turnOn,autoDrop,bales,detach" },
        weight = { [1035] = "", [1044] = "lower,detach" },
        truck = { [1053] = "fold", [1051] = "lower,tip,tipSide,detach" },
        attach = { [514] = "" },
    }
    local rigs = {}
    for name, members in pairs(expect) do
        local root = SpikeRigs.rig(spikeDump(name), SIDES)
        local byId = {}
        for _, e in ipairs(VS.rig(root)) do
            byId[e.id] = e
        end
        rigs[name] = byId
        for id, can in pairs(members) do
            eq(joined(byId[id].can), can, name .. " " .. id)
        end
    end
    local mowers = rigs.mowers
    eq(mowers[994].canNow.fold, false, "the front mower can't fold while lowered")
    eq(mowers[994].whyNot.fold, "Folding is not allowed while the tool is lowered.")
    eq(mowers[996].canNow.detach, false)
    eq(mowers[996].whyNot.detach, "You first need to fold up the tool (mower)!")
    eq(mowers[996].canNow.fold, nil, "the rear one may fold")
    eq(mowers[994].side, "front")
    eq(mowers[996].canLower, true, "it lowers through its fold (live, 0.8.7)")
    eq(mowers[996].canNow.lower, nil, "lowered: raising is allowed")
    eq(rigs.truck[1051].canNow.detach, false, "the container: no reason given")
    eq(rigs.truck[1051].whyNot, nil)
    local t = rigs.trailers[1004].tipSide
    eq(t.index .. "/" .. t.count .. " " .. tostring(t.name), "3/4 Left", "the selected trailer's side, from its key's label")
    t = rigs.trailers[1003].tipSide
    eq(t.index .. "/" .. t.count .. " " .. tostring(t.name), "2/4 nil", "not selected: no label")
    eq(rigs.truck[1051].tipSide.name, "Back")
    eq(rigs.plow[1037].plow.rotated, false)
    eq(rigs.plow[1037].createFields, false, "limited to fields: no fields made")
    eq(rigs.baler[1041].bales.count, 0)
    eq(rigs.baler[1041].autoDrop, false, "the wrapper's: its key said Turn on automatic drop")
    eq(rigs.baler[1041].lowered, false, "the pickup raised")
    eq(rigs.trailers[1004].discharging, false)
    eq(rigs.mowers[996].lowered, true)
    -- a sprayer's dump isn't tipping; its sections stay read-only with
    -- Precision Farming (the probe, 2026-11-02)
    eq(rigs.sprayer[1031].width.left, 4, "the strip")
    -- specs/0012: no list of the keys the game registered, on any entry
    for name, byId in pairs(rigs) do
        for id, e in pairs(byId) do
            eq(e.extraKeys, nil, name .. " " .. id .. ": no other keys")
        end
    end
    -- live (0.8.7): folded, getCanBeTurnedOn is false and Turn on went.
    -- Folded, Turn on stays, unavailable, with the game's words
    local root, byId = SpikeRigs.rig(spikeDump("mowers"), SIDES)
    byId[996]:setFoldState(1)
    byId[996].getTurnedOnNotAllowedWarning = function() return "First unfold the tool" end
    local rear
    for _, e in ipairs(VS.rig(root)) do
        if e.id == 996 then
            rear = e
        end
    end
    eq(rear.unfolded, false)
    eq(joined(rear.can), "lower,fold,turnOn,detach", "folded: Turn on stays")
    eq(rear.canNow.turnOn, false)
    eq(rear.whyNot.turnOn, "First unfold the tool", "the game's warning")
    -- the engine off: Turn on stays, faded with the engine's words
    -- (specs/0011 fix 5)
    byId[996]:setFoldState(-1)
    byId[996].getTurnedOnNotAllowedWarning = nil
    VS.rig(root)
    root.engineOff = true
    byId[996].engineOff = true
    for _, e in ipairs(VS.rig(root)) do
        if e.id == 996 then
            rear = e
        end
    end
    eq(joined(rear.can), "lower,fold,turnOn,detach", "engine off")
    eq(rear.canNow.turnOn, false)
    eq(rear.whyNot.turnOn, SpikeRigs.START_ENGINE)
    root.engineOff = nil
    -- live (0.8.8): the engine off, the fold keys only got the game's
    -- warning, while getIsFoldAllowed said yes
    byId[996].engineOff = nil
    root.engineOff = true
    for _, e in ipairs(VS.rig(root)) do
        if e.id == 996 then
            rear = e
        end
    end
    eq(rear.canNow.fold, false, "no power: no folding")
    eq(rear.whyNot.fold, "Please start the engine first")
    -- live (0.8.9): nor lowering, nor raising (Vincent)
    eq(rear.lowered, true, "the XT 390 is lowered (the dump)")
    eq(rear.canNow.lower, false, "no power: no raising")
    eq(rear.whyNot.lower, "Please start the engine first")
    g_inputBinding = nil
    localToLocal = nil
end)

-- Card buttons (specs/0012) --------------------------------------------------
-- A card's buttons come from what the tool is: its parts and the settings
-- they were loaded with. Spike 0.0.9's probe (mod/tests/fixtures/spike0012/):
-- the ARION 410 with the W 600 and the Berthoud (Precision Farming), the
-- engine off and on; the DINO II and the Rogator 937H, self-propelled.

local PROBE = MOD_ROOT .. "tests/fixtures/spike0012/"
local function probeDump(name)
    return SpikeRigs.decode(SpikeRigs.readFile(PROBE .. name .. ".json"))
end
local function rigById(root)
    local out = {}
    for _, e in ipairs(Companion.VehicleState.rig(root)) do
        out[e.id] = e
    end
    return out
end

test("capabilities: the same can engine off and on, folded or not, selected or not, unloading or not (specs/0012)", function()
    local VS = Companion.VehicleState
    local off = rigById((SpikeRigs.rig(probeDump("arion-off"))))
    local on = rigById((SpikeRigs.rig(probeDump("arion-on"))))
    -- the ARION never a card's (no part of its own), the W 600 Lower and
    -- Detach only (no turn on part at all: the probe)
    local expect = { [531] = "", [530] = "fold,turnOn,unload,sprayRate,detach", [504] = "lower,detach" }
    for id, can in pairs(expect) do
        eq(joined(off[id].can), can, "the engine off: " .. id)
        eq(joined(on[id].can), can, "the engine on: " .. id)
    end
    -- only canNow and whyNot change, with the game's words
    local b = off[530]
    eq(b.canNow.turnOn, false)
    eq(b.whyNot.turnOn, "Attach tool to vehicle with a turned-on motor!", "TurnOnVehicle's warning")
    eq(b.canNow.fold, false)
    eq(b.whyNot.fold, "Please start the engine first!")
    eq(b.canNow.sprayRate, false, "the rate needs power")
    eq(b.canNow.unload, nil, "unloading needs none")
    eq(off[504].canNow.lower, false)
    -- the probe's Berthoud held herbicide: Precision Farming has no rate
    -- for it (live, 2026-11-04)
    eq(joined(on[530].canNow and (function()
        local k = {}
        for cap in pairs(on[530].canNow) do k[#k + 1] = cap end
        table.sort(k)
        return k
    end)() or {}), "sprayRate", "the engine on: only the rate faded")
    eq(on[530].whyNot.sprayRate, "No application rate for herbicide")
    eq(on[504].canNow, nil)
    eq(on[531].canNow, nil)
    -- the state the labels read
    local rate = on[530].sprayRate
    eq(tostring(rate.auto) .. " " .. rate.step .. " " .. rate.min .. " " .. rate.max, "true 1 1 45")
    eq(on[530].width.left, 4, "the strip, read-only with Precision Farming")
    eq(on[530].doubledRate, nil, "a fertilizer sprayer: no doubled rate (Sprayer)")
    eq(on[530].extraKeys, nil)
    -- the self-propelled ones: their own card, no Detach
    for _, name in ipairs({ "dino", "rogator" }) do
        local root = SpikeRigs.rig(probeDump(name))
        eq(joined(VS.rig(root)[1].can), "fold,turnOn,unload,sprayRate", name)
    end
    -- the DINO II held herbicide, the Rogator liquid fertilizer
    local dino = SpikeRigs.rig(probeDump("dino"))
    eq(VS.rig(dino)[1].whyNot.sprayRate, "Please start the engine first!", "dumped engine off: power first")
    dino.engineOff = nil
    eq(VS.rig(dino)[1].whyNot.sprayRate, "No application rate for herbicide")
    local rogator = VS.rig((SpikeRigs.rig(probeDump("rogator"))))[1]
    eq(rogator.canNow == nil or rogator.canNow.sprayRate == nil, true, "liquid fertilizer: the rate live")
    -- whatever the game does now, every entry keeps its can
    local root, byId = SpikeRigs.rig(probeDump("arion-on"))
    local base = {}
    for id, e in pairs(rigById(root)) do
        base[id] = joined(e.can)
    end
    local function same(what)
        for id, e in pairs(rigById(root)) do
            eq(joined(e.can), base[id], what .. ": " .. id)
        end
    end
    local berthoud = byId[530]
    berthoud:setFoldState(1)
    local folded = rigById(root)[530]
    eq(folded.unfolded, false)
    eq(folded.canNow.turnOn, false, "folded: faded")
    eq(folded.whyNot.turnOn, "You first need to unfold the tool (sprayer)!", "Foldable's words")
    same("folded")
    berthoud:setFoldState(-1)
    root:setSelectedObject(root.selectableObjects[1])
    SpikeRigs.registerKeys(root)
    eq(root:getSelectedVehicle().id, 531)
    same("the tractor selected")
    root:setSelectedObject(root.selectableObjects[2])
    SpikeRigs.registerKeys(root)
    same("the Berthoud selected, its keys live")
    berthoud.spec_fillUnit.unloadingFillUnitsRunning = true
    local unloading = rigById(root)[530]
    eq(unloading.canNow.unload, false, "while it unloads: faded")
    eq(unloading.canNow.turnOn, nil, "Turn on stays as it was")
    same("unloading")
    berthoud.spec_fillUnit.unloadingFillUnitsRunning = false
    berthoud.spec_fillUnit.fillUnits[1].fillLevel = 0
    local empty = rigById(root)[530]
    eq(empty.canNow.unload, false)
    eq(empty.whyNot.unload, "Nothing to unload")
    same("empty")
    root.engineOff = true
    same("the engine off")
    g_inputBinding = nil
    localToLocal = nil
end)

test("turn on: only where its settings let it be toggled, whatever it can do now (specs/0012)", function()
    local VS = Companion.VehicleState
    local function tool(settings, joint)
        local o = { id = 600, typeName = "implement", spec_turnOnVehicle = settings }
        o.getCanBeTurnedOn = function() return false end
        o.getIsTurnedOn = function() return false end
        o.getActiveInputAttacherJoint = function() return joint end
        return o
    end
    -- TurnOnVehicle: no key on a tool its tractor turns on, nor on one
    -- that's always on; nor when its joint never turns it on
    eq(joined(VS.capabilities(tool({ isAlwaysTurnedOn = false, turnedOnByAttacherVehicle = true }), {}, 1).can),
        "detach", "turned on by its tractor")
    eq(joined(VS.capabilities(tool({ isAlwaysTurnedOn = true, turnedOnByAttacherVehicle = false }), {}, 0).can),
        "", "always on")
    eq(joined(VS.capabilities(tool({ isAlwaysTurnedOn = false, turnedOnByAttacherVehicle = false },
        { canBeTurnedOn = false }), {}, 1).can), "detach", "its joint never turns it on")
    -- the settings decide, not getCanToggleTurnedOn now (a sprayer's asks
    -- its tank too: Sprayer); the game's "not now" only fades it
    local s = tool({ isAlwaysTurnedOn = false, turnedOnByAttacherVehicle = false }, { canBeTurnedOn = true })
    s.getCanToggleTurnedOn = function() return false end
    local e = VS.capabilities(s, {}, 1)
    eq(joined(e.can), "turnOn,detach")
    eq(e.canNow.turnOn, false, "getCanBeTurnedOn false: faded")
    -- no settings to read: getCanToggleTurnedOn
    local other = tool({})
    other.getCanToggleTurnedOn = function() return false end
    eq(joined(VS.capabilities(other, {}, 1).can), "detach")
    other.getCanToggleTurnedOn = function() return true end
    eq(joined(VS.capabilities(other, {}, 1).can), "turnOn,detach")
    g_inputBinding = nil
end)

test("capabilities: each new button from its part, faded as the game says (specs/0012)", function()
    local VS = Companion.VehicleState
    local function caps(o, depth)
        return VS.capabilities(o, VS.extras(o, {}), depth or 1)
    end
    local function unpowered(o)
        o.getIsPowered = function() return false, "Please start the engine first!" end
    end
    -- Unload: from the unloading places (FillUnit registers UNLOAD only then)
    local tank = { id = 70, typeName = "seeder", spec_fillUnit = { fillUnits = { { fillLevel = 500 } } } }
    eq(joined(caps(tank).can), "detach", "no unloading places")
    tank.spec_fillUnit.unloading = { {} }
    local e = caps(tank)
    eq(joined(e.can), "unload,detach")
    eq(e.canNow, nil)
    tank.spec_fillUnit.unloadingFillUnitsRunning = true
    eq(caps(tank).canNow.unload, false, "while it unloads")
    tank.spec_fillUnit.unloadingFillUnitsRunning = false
    tank.spec_fillUnit.fillUnits[1].canBeUnloaded = false
    e = caps(tank)
    eq(e.canNow.unload, false)
    eq(e.whyNot.unload, "Nothing to unload", "a unit that can't be unloaded")
    tank.spec_fillUnit.fillUnits[1].canBeUnloaded = nil
    tank.spec_fillUnit.fillUnits[1].fillLevel = 0
    e = caps(tank)
    eq(e.whyNot.unload, "Nothing to unload", "empty")
    eq(joined(e.can), "unload,detach", "still there")
    -- Create fields: every plow, unless forced to its fields; the player's
    -- permission fades it
    local plow = { id = 71, typeName = "plow", spec_plow = { limitToField = true, rotationPart = {} } }
    e = caps(plow)
    eq(joined(e.can), "createFields,detach")
    eq(e.createFields, false, "limited to fields")
    plow.spec_plow.limitToField = false
    eq(caps(plow).createFields, true)
    plow.getPlowForceLimitToField = function() return true end
    eq(joined(caps(plow).can), "detach", "forced, or the platform can't")
    plow.getPlowForceLimitToField = function() return false end
    g_currentMission = { getHasPlayerPermission = function(_, name) return name ~= "createFields" end }
    e = caps(plow)
    eq(joined(e.can), "createFields,detach")
    eq(e.canNow.createFields, false, "without the permission")
    g_currentMission = nil
    -- Rotate: faded while the game won't turn it (Plow getCanTogglePlowRotation)
    plow.spec_plow.rotationPart = { turnAnimation = "turn" }
    plow.spec_plow.rotationMax = true
    plow.getCanTogglePlowRotation = function() return false end
    e = caps(plow)
    eq(joined(e.can), "rotate,createFields,detach")
    eq(e.plow.rotated, true)
    eq(e.canNow.rotate, false)
    -- Automatic drop: only where it toggles; the platform's own setting
    local baler = { id = 72, typeName = "baler", spec_baler = { automaticDrop = true, toggleableAutomaticDrop = false } }
    eq(joined(caps(baler).can), "detach")
    baler.spec_baler.toggleableAutomaticDrop = true
    e = caps(baler)
    eq(joined(e.can), "autoDrop,detach")
    eq(e.autoDrop, true)
    baler.spec_baler.hasPlatform, baler.spec_baler.platformAutomaticDrop = true, false
    eq(caps(baler).autoDrop, false, "a platform")
    unpowered(baler)
    eq(caps(baler).canNow.autoDrop, false, "no power: its key is a powered one")
    -- a baler-wrapper: the wrapper's setting, the one the shared key flips
    -- (the probe, 2026-11-07, the G-1 F125 Kombi: one event for both
    -- parts, the baler's automaticDrop stayed true, the wrapper's key text
    -- turned "Turn off automatic drop")
    local kombi = { id = 77, typeName = "baleWrapper",
        spec_baler = { automaticDrop = true, toggleableAutomaticDrop = true },
        spec_baleWrapper = { automaticDrop = false, toggleableAutomaticDrop = true } }
    e = caps(kombi)
    eq(joined(e.can), "autoDrop,detach")
    eq(e.autoDrop, false, "the wrapper's")
    kombi.spec_baleWrapper.automaticDrop = true
    eq(caps(kombi).autoDrop, true)
    -- Reset bale count: the bale counter
    baler.spec_baleCounter = { sessionCounter = 7, lifetimeCounter = 90 }
    e = caps(baler)
    eq(joined(e.can), "autoDrop,bales,detach")
    eq(e.bales.count, 7)
    eq(e.canNow.bales, false, "no power")
    -- Doubled rate: a slurry tanker or a manure spreader, never a fertilizer
    -- sprayer (Sprayer getSprayerDoubledAmountActive; Vincent, 2026-11-03)
    local function sprayer(fertilizer, allowed)
        local o = { id = 73, typeName = "sprayer", spec_sprayer = { isFertilizerSprayer = fertilizer,
            doubledAmountIsActive = false, workAreaParameters = { sprayType = 3 } } }
        o.getSprayerDoubledAmountActive = function(self, sprayType)
            return self.spec_sprayer.doubledAmountIsActive, allowed and sprayType == 3
        end
        return o
    end
    eq(joined(caps(sprayer(true, false)).can), "detach", "a fertilizer sprayer")
    e = caps(sprayer(false, true))
    eq(joined(e.can), "doubledRate,detach")
    eq(e.doubledRate, false)
    eq(e.canNow, nil)
    eq(caps(sprayer(false, false)).canNow.doubledRate, false, "not for this spray type")
    -- Precision Farming's sprayer part takes it away: no key in game (live,
    -- 2026-11-07, the Fliegl PFW 18000 with slurry; Vincent)
    local pfTanker = sprayer(false, true)
    pfTanker["spec_FS25_precisionFarming.extendedSprayer"] = { sprayAmountAutoModeChangeAllowed = false }
    e = caps(pfTanker)
    eq(joined(e.can), "detach", "a slurry tanker with Precision Farming: no doubled rate")
    eq(e.doubledRate, nil)
    -- Application rate: Precision Farming's sprayer part, where its mode may change
    local pfPart = { sprayAmountAutoMode = false, sprayAmountAutoModeChangeAllowed = true, sprayAmountManual = 12,
        sprayAmountManualMin = 1, sprayAmountManualMax = 45 }
    local pf = { id = 74, typeName = "sprayer", ["spec_FS25_precisionFarming.extendedSprayer"] = pfPart }
    e = caps(pf)
    eq(joined(e.can), "sprayRate,detach")
    eq(tostring(e.sprayRate.auto) .. " " .. e.sprayRate.step .. " " .. e.sprayRate.min .. " " .. e.sprayRate.max,
        "false 12 1 45")
    unpowered(pf)
    eq(caps(pf).canNow.sprayRate, false, "no power")
    pfPart.sprayAmountAutoModeChangeAllowed = false
    eq(joined(caps(pf).can), "detach", "its mode can't change")
    pfPart.sprayAmountAutoModeChangeAllowed = true
    -- Precision Farming rates only what its PrecisionFarming.xml lists
    -- (fertilizers, manures, digestate, lime): what's in the tank fades
    -- the row, never removes it (live, 2026-11-04: herbicide refused)
    g_fillTypeManager = { getFillTypeByIndex = function(_, i)
        return ({ [3] = { name = "HERBICIDE", title = "Herbicide" },
                  [4] = { name = "LIQUIDFERTILIZER", title = "Liquid Fertilizer" },
                  [6] = { name = "LIME", title = "Lime" } })[i]
    end }
    local supply = { spec_fillUnit = { fillUnits = { { fillLevel = 0, fillType = 4 } } } }
    pf = { id = 76, typeName = "sprayer", ["spec_FS25_precisionFarming.extendedSprayer"] = pfPart,
        spec_sprayer = { fillUnitIndex = 1, supportedSprayTypes = { 4 },
            fillTypeSources = { [4] = { { vehicle = supply, fillUnitIndex = 1 } } } },
        spec_fillUnit = { fillUnits = { { fillLevel = 900, fillType = 4 } } } }
    eq(caps(pf).canNow, nil, "liquid fertilizer")
    pf.spec_fillUnit.fillUnits[1].fillType = 6
    eq(caps(pf).canNow, nil, "lime")
    pf.spec_fillUnit.fillUnits[1].fillType = 3
    e = caps(pf)
    eq(joined(e.can), "sprayRate,detach", "herbicide: the row stays")
    eq(e.canNow.sprayRate, false)
    eq(e.whyNot.sprayRate, "No application rate for herbicide")
    pf.spec_fillUnit.fillUnits[1].fillLevel = 0
    e = caps(pf)
    eq(e.canNow.sprayRate, false, "empty")
    eq(e.whyNot.sprayRate, "The tank is empty")
    supply.spec_fillUnit.fillUnits[1].fillLevel = 300
    eq(caps(pf).canNow, nil, "its own tank empty, a source's in use (Sprayer)")
    supply.spec_fillUnit.fillUnits[1].fillType = 3
    eq(caps(pf).whyNot.sprayRate, "The tank is empty", "a source only for the spray type it holds")
    pf.getIsSprayerExternallyFilled = function() return true end
    eq(caps(pf).canNow, nil, "filled from outside: the game buys it, can't tell")
    pf.getIsSprayerExternallyFilled = nil
    pf.spec_fillUnit.fillUnits[1] = { fillLevel = 900, fillType = 3 }
    unpowered(pf)
    eq(caps(pf).whyNot.sprayRate, "Please start the engine first!", "no power first")
    pf.getIsPowered = nil
    g_fillTypeManager = nil
    eq(caps(pf).canNow, nil, "a fill type it can't name: not faded")
    -- the width: its four buttons with sections and no Precision Farming
    -- sprayer part; with one, the strip alone (the probe)
    local boom = { id = 75, typeName = "sprayer", spec_variableWorkWidth = { hasSections = true, isActive = true,
        leftSide = 4, leftSideMax = 4, rightSide = 4, rightSideMax = 4, hasCenter = true } }
    eq(joined(caps(boom).can), "width,detach")
    boom.spec_variableWorkWidth.isActive = false
    e = caps(boom)
    eq(e.canNow.width, false, "partial width off for its spray type")
    eq(e.whyNot.width, "This spray type has no partial width")
    boom["spec_FS25_precisionFarming.extendedSprayer"] = { sprayAmountAutoModeChangeAllowed = false }
    e = caps(boom)
    eq(joined(e.can), "detach", "Precision Farming takes the sections over")
    eq(e.width.left, 4, "the strip stays")
end)

test("cab: attachable follows the game's attach prompt", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    Cab.reset()
    SpikeRigs.rig(spikeDump("attach"))
    eq(Cab.collect({}).attachable, true, "something in reach")
    Cab.reset()
    SpikeRigs.rig(spikeDump("mowers"), SIDES)
    eq(Cab.collect({}).attachable, nil, "nothing in reach: absent")
    -- no attachableInfo: the attach key's label
    local root = SpikeRigs.rig(spikeDump("attach"))
    root.spec_attacherJoints.attachableInfo = nil
    eq(Companion.VehicleState.attachable(root), true, "the ATTACH key says Attach")
    root = SpikeRigs.rig(spikeDump("mowers"), SIDES)
    root.spec_attacherJoints.attachableInfo = nil
    eq(Companion.VehicleState.attachable(root), false, "its label is empty")
    g_inputBinding = nil
    localToLocal = nil
end)

-- a command queue on a spike rig (spike 0.0.4's by name, else `dump`):
-- each poll is a game frame
local function spikeCommands(name, dump)
    local root, byId = SpikeRigs.rig(dump or spikeDump(name), SIDES)
    local dir = TMP_DIR .. "/c0003" .. name .. "_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S7", function() end)
    local n = 0
    local function frame()
        SpikeRigs.frame(root)
        return commands:poll()
    end
    -- the ack and how many frames it took
    local function run(action, value, tool, side, key)
        n = n + 1
        write(n, "S7", action, nil, value, tool, side, key)
        -- room for the check's wait (spec 0003 revision 2)
        for i = 1, 300 do
            local ack = frame()
            if ack ~= nil then
                return ack, i
            end
        end
        error(action .. ": no ack")
    end
    local function pressed()
        local out = {}
        for _, p in ipairs(g_inputBinding.pressed) do
            out[#out + 1] = p.id .. ":" .. p.action
        end
        g_inputBinding.pressed = {}
        return table.concat(out, ",")
    end
    return run, root, byId, pressed
end

test("commands, aimed: a tool's id selects it, presses its key, puts the selection back; the game's reason", function()
    if TMP_DIR == nil then
        return
    end
    local run, root, byId, pressed = spikeCommands("mowers")
    eq(root:getSelectedVehicle().id, 996, "the rear mower is selected")
    local ack, frames = run("tool.turnOn", 1, 994)
    eq(ack.ok, true, "turn on the front mower")
    eq(ack.via, "IMPLEMENT_EXTRA")
    eq(pressed(), "994:IMPLEMENT_EXTRA", "its key, on it alone")
    eq(frames, 2, "selected, then its key a frame later")
    eq(root:getSelectedVehicle().id, 996, "the selection put back")
    -- the selected one's key is live: pressed at once
    ack, frames = run("tool.fold", 1, 996)
    eq(ack.ok, true)
    eq(frames, 1, "no selecting")
    eq(pressed(), "996:IMPLEMENT_EXTRA2")
    -- the game refuses: its words, nothing pressed, nothing selected
    ack = run("tool.fold", 1, 994)
    eq(ack.ok, false)
    eq(ack.reason, "Folding is not allowed while the tool is lowered.")
    eq(pressed(), "")
    ack = run("implement.detach", 996)
    eq(ack.reason, "You first need to fold up the tool (mower)!")
    -- what it can't do at all, and an id not in the rig
    eq(run("tool.rotate", 1, 994).reason, "can't rotate")
    eq(run("tool.lower", 1, 4242).reason, "not attached")
    -- lower: the tractor's key acts on the selected mower (attacher joints)
    table.insert(root.dump.keys.attacherJoints, { action = "LOWER_IMPLEMENT", active = true, text = "Lower mower" })
    SpikeRigs.registerKeys(root)
    ack, frames = run("tool.lower", 0, 994)
    eq(ack.via, "LOWER_IMPLEMENT", "the tractor's key, not the setter")
    eq(frames, 2)
    eq(pressed(), "992:LOWER_IMPLEMENT")
    eq(root:getSelectedVehicle().id, 996, "put back")
    table.remove(root.dump.keys.attacherJoints)
    SpikeRigs.registerKeys(root)
    -- the key never comes: not available now, nothing changed, the
    -- selection still put back (specs/0009: no setter)
    Companion.Commands.KEY_WAIT_FRAMES = 3
    root.keysDue = false
    local frame = SpikeRigs.frame
    SpikeRigs.frame = function() end
    -- the first Turn on's key turned it on (the mocks' keys act)
    byId[994].on = false
    ack, frames = run("tool.turnOn", 1, 994)
    SpikeRigs.frame = frame
    Companion.Commands.KEY_WAIT_FRAMES = 30
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(ack.via, nil)
    eq(ack.unmoved ~= nil and #ack.unmoved or 0, 0, "nothing pressed: no unmoved")
    eq(frames, 4, "selected, waited three frames")
    eq(byId[994].on, false, "untouched")
    eq(pressed(), "")
    eq(root:getSelectedVehicle().id, 996, "put back")
    -- already there (specs/0008): answered at once, nothing selected or pressed
    byId[994].on = true
    ack, frames = run("tool.turnOn", 1, 994)
    eq(ack.ok, true)
    eq(ack.already, true)
    eq(frames, 1)
    eq(pressed(), "")
    run, root, byId, pressed = spikeCommands("trailers")
    ack = run("implement.tipSide", 1003)
    eq(ack.via, "TOGGLE_TIPSIDE")
    eq(pressed(), "1003:TOGGLE_TIPSIDE")
    eq(root:getSelectedVehicle().id, 1004)
    g_inputBinding = nil
    localToLocal = nil
end)

-- specs/0012: each new button presses its own tool's key (aimed, specs/0009),
-- a switch answers ok once its state reads back, a one-shot once what it
-- starts does; already there, nothing runs
test("commands, card buttons: each presses its key on its own tool and answers by its state (specs/0012)", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    -- the plow (selected): Rotate and Create fields, at once
    local run, root, byId, pressed = spikeCommands("plow")
    local plow = byId[1037]
    local ack, frames = run("tool.rotate", 1, 1037)
    eq(ack.ok, true, "rotate: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "IMPLEMENT_EXTRA")
    eq(pressed(), "1037:IMPLEMENT_EXTRA", "the plow's key, on it alone")
    eq(plow.spec_plow.rotationMax, true)
    eq(frames, 1)
    eq(run("tool.rotate", 1, 1037).already, true, "rotated already")
    eq(pressed(), "")
    ack = run("tool.createFields", 1, 1037)
    eq(ack.ok, true, "create fields: " .. tostring(ack.reason))
    eq(ack.via, "IMPLEMENT_EXTRA3")
    eq(plow.spec_plow.limitToField, false, "it makes fields")
    eq(run("tool.createFields", 1, 1037).already, true)
    -- the tractor selected in game: the plow's key all the same, the
    -- selection put back
    root:setSelectedObject(root.selectableObjects[1])
    SpikeRigs.registerKeys(root)
    pressed()
    ack, frames = run("tool.rotate", 0, 1037)
    eq(ack.ok, true, "rotate back, aimed: " .. tostring(ack.reason))
    eq(pressed(), "1037:IMPLEMENT_EXTRA")
    eq(frames, 2, "selected, then its key")
    eq(plow.spec_plow.rotationMax, false)
    eq(root:getSelectedVehicle().id, 1035, "the selection put back")
    -- a key that does nothing: Nothing moved
    plow.stuck = true
    ack = run("tool.createFields", 0, 1037)
    plow.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(run("implement.rotate", 1037).reason, "action not allowed", "tool.rotate replaces it")
    -- the baler: Automatic drop (one key for the baler and the wrapper:
    -- the wrapper's flips, the probe 2026-11-07), Reset bale count, the
    -- pickup's own Lower
    run, root, byId, pressed = spikeCommands("baler")
    local baler = byId[1041]
    eq(run("tool.autoDrop", 0, 1041).already, true, "the wrapper's is off")
    pressed()
    ack = run("tool.autoDrop", 1, 1041)
    eq(ack.ok, true, "automatic drop on: " .. tostring(ack.reason))
    eq(ack.via, "IMPLEMENT_EXTRA4")
    eq(baler.spec_baleWrapper.automaticDrop, true, "the wrapper's flipped")
    eq(baler.spec_baler.automaticDrop, true, "the baler's as it was")
    eq(run("tool.autoDrop", 1, 1041).already, true)
    ack = run("tool.autoDrop", 0, 1041)
    eq(ack.ok, true, "automatic drop off: " .. tostring(ack.reason))
    eq(baler.spec_baleWrapper.automaticDrop, false)
    baler.spec_baleCounter.sessionCounter = 5
    ack = run("tool.resetBales", nil, 1041)
    eq(ack.ok, true, "reset: " .. tostring(ack.reason))
    eq(ack.via, "BALE_COUNTER_RESET")
    eq(ack.checked, true)
    eq(baler.spec_baleCounter.sessionCounter, 0)
    pressed()
    ack = run("tool.lower", 1, 1041)
    eq(ack.ok, true, "lower the pickup: " .. tostring(ack.reason))
    eq(pressed(), "1041:LOWER_IMPLEMENT", "its own key")
    eq(baler.lowered, true)
    -- the Berthoud (the W 600 selected): Unload, the rate, Doubled rate
    run, root, byId, pressed = spikeCommands("arion-on", probeDump("arion-on"))
    local berthoud = byId[530]
    local pf = berthoud.spec_extendedSprayer
    eq(root:getSelectedVehicle().id, 504, "the W 600 selected")
    ack, frames = run("tool.unload", nil, 530)
    eq(ack.ok, true, "unload: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "UNLOAD")
    eq(pressed(), "530:UNLOAD")
    eq(frames, 2, "selected, then its key")
    eq(berthoud.spec_fillUnit.unloadingFillUnitsRunning, true, "it started")
    eq(root:getSelectedVehicle().id, 504, "put back")
    eq(run("tool.unload", nil, 530).ok, false, "while it unloads: refused")
    eq(pressed(), "")
    berthoud.spec_fillUnit.unloadingFillUnitsRunning = false
    berthoud.stuck = true
    eq(run("tool.unload", nil, 530).reason, "Nothing moved")
    berthoud.stuck = nil
    -- the tank's level dropping counts too (unverified which the game shows)
    berthoud.onKey = function(name)
        if name == "UNLOAD" then
            berthoud.spec_fillUnit.fillUnits[1].fillLevel = 3000
        end
    end
    eq(run("tool.unload", nil, 530).ok, true, "the level dropped")
    berthoud.onKey = nil
    -- the rate: herbicide in the tank (the probe), refused at once with
    -- our words, nothing pressed (live, 2026-11-04: the game's key was
    -- inactive)
    pressed()
    ack, frames = run("tool.sprayRateAuto", 0, 530)
    eq(ack.ok, false)
    eq(ack.reason, "No application rate for herbicide")
    eq(frames, 1)
    eq(pressed(), "")
    eq(run("tool.sprayRate", 1, 530).reason, "No application rate for herbicide")
    -- liquid fertilizer in it: refused at once while automatic
    berthoud.spec_fillUnit.fillUnits[1].fillType = SpikeRigs.fillType("LIQUIDFERTILIZER")
    SpikeRigs.liven(root)
    ack, frames = run("tool.sprayRate", 1, 530)
    eq(ack.ok, false)
    eq(ack.reason, "Automatic rate is on")
    eq(frames, 1)
    eq(pressed(), "")
    -- Auto off: the mode key (the probe), checked
    ack = run("tool.sprayRateAuto", 0, 530)
    eq(ack.ok, true, "automatic off: " .. tostring(ack.reason))
    eq(ack.via, "PRECISIONFARMING_SPRAY_AMOUNT_MODE")
    eq(pf.sprayAmountAutoMode, false)
    eq(run("tool.sprayRateAuto", 0, 530).already, true)
    -- a step up, the value the key's input (the probe: 1 -> 2), and back
    pressed()
    ack = run("tool.sprayRate", 1, 530)
    eq(ack.ok, true, "rate +: " .. tostring(ack.reason))
    eq(ack.via, "PRECISIONFARMING_SPRAY_AMOUNT")
    eq(pressed(), "530:PRECISIONFARMING_SPRAY_AMOUNT")
    eq(pf.sprayAmountManual, 2)
    eq(run("tool.sprayRate", -1, 530).ok, true)
    eq(pf.sprayAmountManual, 1)
    -- at an end: refused at once
    eq(run("tool.sprayRate", -1, 530).reason, "at its limit")
    pf.sprayAmountManual = 45
    eq(run("tool.sprayRate", 1, 530).reason, "at its limit")
    pf.sprayAmountManual = 1
    berthoud.stuck = true
    eq(run("tool.sprayRate", 1, 530).reason, "Nothing moved")
    berthoud.stuck = nil
    -- the engine off: the game's words
    root.engineOff = true
    eq(run("tool.sprayRateAuto", 1, 530).reason, SpikeRigs.START_ENGINE)
    eq(run("tool.sprayRate", 1, 530).reason, SpikeRigs.START_ENGINE)
    root.engineOff = nil
    -- Doubled rate: none on a fertilizer sprayer
    eq(run("tool.doubledRate", 1, 530).reason, "can't doubledRate")
    -- made a slurry tanker: none while Precision Farming's part is on it
    -- (live, 2026-11-07); without it, its key, checked
    berthoud.spec_sprayer.isFertilizerSprayer = false
    eq(run("tool.doubledRate", 1, 530).reason, "can't doubledRate", "Precision Farming's part")
    berthoud.spec_extendedSprayer = nil
    berthoud.dump.keys["FS25_precisionFarming.extendedSprayer"] = nil
    for _, k in ipairs(berthoud.dump.keys.sprayer) do
        if k.action == "DOUBLED_SPRAY_AMOUNT" then
            k.active = true
        end
    end
    pressed()
    ack = run("tool.doubledRate", 1, 530)
    eq(ack.ok, true, "doubled rate: " .. tostring(ack.reason))
    eq(ack.via, "DOUBLED_SPRAY_AMOUNT")
    eq(pressed(), "530:DOUBLED_SPRAY_AMOUNT")
    eq(berthoud.spec_sprayer.doubledAmountIsActive, true)
    eq(run("tool.doubledRate", 1, 530).already, true)
    eq(root:getSelectedVehicle().id, 504, "the W 600 still selected")
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

test("commands, all: fold all raises what's lowered first, then the game's key; else setters; tip all in driving order", function()
    if TMP_DIR == nil then
        return
    end
    local run, root, byId, pressed = spikeCommands("mowers")
    local function unfolded()
        return tostring(byId[994]:getIsUnfolded()) .. tostring(byId[996]:getIsUnfolded())
    end
    -- the game's keys as seen live (0.8.7): the tractor's Lower acts on the
    -- selected tool, a few frames later; fold all folds every tool the game
    -- lets fold, unfolds every one while one is folded
    table.insert(root.dump.keys.attacherJoints, { action = "LOWER_IMPLEMENT", active = true, text = "Lower mower" })
    SpikeRigs.registerKeys(root)
    local moving = {}
    root.onKey = function(name)
        if name == "LOWER_IMPLEMENT" then
            moving[#moving + 1] = { tool = root:getSelectedVehicle(), due = 3 }
        end
    end
    local frame = SpikeRigs.frame
    SpikeRigs.frame = function(r)
        for i = #moving, 1, -1 do
            local m = moving[i]
            m.due = m.due - 1
            if m.due == 0 then
                m.tool.lowered = not m.tool.lowered
                table.remove(moving, i)
            end
        end
        frame(r)
    end
    -- live (0.8.7): the front mower lowered, the game's key once folded the
    -- rear one alone ("Folding is not allowed while the tool is lowered.").
    -- Now the front one is raised first, by its Lower, and the key waits
    -- until the game lets it fold
    eq(byId[994].lowered, true, "the front mower is lowered (the dump)")
    local ack = run("implement.foldAll", 1)
    eq(ack.ok, true)
    eq(ack.via, "FOLD_ALL_IMPLEMENTS", "the game's key")
    eq(pressed(), "992:LOWER_IMPLEMENT,994:FOLD_ALL_IMPLEMENTS", "raised, then fold all")
    eq(byId[994].lowered, false)
    eq(unfolded(), "falsefalse", "both folded")
    eq(root:getSelectedVehicle().id, 996, "the selection put back")
    eq(run("implement.foldAll", 1).already, true, "all folded already (specs/0008)")
    -- both folded: nothing to raise, the key at once
    ack = run("implement.foldAll", 0)
    eq(pressed(), "996:FOLD_ALL_IMPLEMENTS")
    eq(unfolded(), "truetrue", "both unfolded")
    -- revision 2: Lower all is the game's key again (spikes 0.0.5 and
    -- 0.0.6: the mod's press acts as Ctrl+V); lower every one while one is
    -- raised, else raise them all
    local onKey = root.onKey
    root.onKey = nil
    byId[994].lowered, byId[996].lowered = false, false
    ack = run("implement.lowerAll", 1)
    eq(ack.ok, true)
    eq(ack.via, "LOWER_ALL_IMPLEMENTS", "the game's key")
    eq(pressed(), "992:LOWER_ALL_IMPLEMENTS")
    eq(tostring(byId[994].lowered) .. tostring(byId[996].lowered), "truetrue", "both lowered")
    eq(root:getSelectedVehicle().id, 996, "the selection unchanged")
    byId[994].lowered = false
    run("implement.lowerAll", 1)
    eq(pressed(), "992:LOWER_ALL_IMPLEMENTS", "one raised: the key once")
    eq(tostring(byId[994].lowered) .. tostring(byId[996].lowered), "truetrue")
    eq(run("implement.lowerAll", 1).already, true, "all lowered already")
    run("implement.lowerAll", 0)
    eq(tostring(byId[994].lowered) .. tostring(byId[996].lowered), "falsefalse", "all lowered: the key raises all")
    -- mixed, asked raised: the key would lower them, so each tool's own Lower
    byId[994].lowered = true
    pressed()
    ack = run("implement.lowerAll", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(pressed(), "992:LOWER_IMPLEMENT", "the lowered one's Lower, not the key")
    eq(tostring(byId[994].lowered) .. tostring(byId[996].lowered), "falsefalse")
    root.onKey = onKey
    pressed()
    -- the raise never takes: fold all is still pressed, after a while
    Companion.Commands.SETTLE_FRAMES = 5
    Companion.Commands.CHECK_MAX_FRAMES = 5
    byId[994].lowered = true
    -- the tractor's Lower key does nothing now
    root.onKey = function() end
    ack = run("implement.foldAll", 1)
    Companion.Commands.SETTLE_FRAMES = 120
    Companion.Commands.CHECK_MAX_FRAMES = 240
    root.onKey = nil
    eq(pressed(), "992:LOWER_IMPLEMENT,994:FOLD_ALL_IMPLEMENTS")
    eq(unfolded(), "truefalse", "the rear one folded; the front one the game wouldn't")
    -- checked (revision 2): not ok, with the game's words for the front one
    eq(ack.ok, false)
    eq(ack.reason, "Samasz KDF 341 S: Folding is not allowed while the tool is lowered.")
    byId[994].lowered = false
    SpikeRigs.frame = frame
    table.remove(root.dump.keys.attacherJoints)
    SpikeRigs.registerKeys(root)
    -- no live key on the tool it's pressed on (the front one, not folded
    -- yet), and it never comes: not available now, nothing folded
    -- (specs/0009: no setters)
    SpikeRigs.unregister(byId[994])
    Companion.Commands.KEY_WAIT_FRAMES = 3
    SpikeRigs.frame = function() end
    ack = run("implement.foldAll", 1)
    SpikeRigs.frame = frame
    Companion.Commands.KEY_WAIT_FRAMES = 30
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(ack.via, nil)
    eq(unfolded(), "truefalse", "nothing folded")
    pressed()
    -- no Turn on all key on either: not available now, nothing turned on
    root.keysDue = false
    SpikeRigs.unregister(byId[994])
    SpikeRigs.unregister(byId[996])
    ack = run("implement.turnOnAll", 1)
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(tostring(byId[994].on) .. tostring(byId[996].on), "falsefalse")
    eq(run("implement.coverAll", 1).ok, true, "nothing has a cover: nothing to do")
    eq(pressed(), "")
    -- the engine off: the game's warning, nothing pressed (live, 0.8.8)
    root.engineOff = true
    ack = run("implement.foldAll", 1)
    eq(ack.ok, false)
    eq(ack.reason, "Please start the engine first")
    eq(run("tool.fold", 1, 994).reason, "Please start the engine first")
    eq(run("tool.lower", 1, 994).reason, "Please start the engine first", "live (0.8.9): lowering too")
    eq(run("implement.lowerAll", 1).reason, "Please start the engine first")
    eq(pressed(), "")
    root.engineOff = nil

    run, root, byId, pressed = spikeCommands("trailers")
    ack = run("implement.tipAll", 1)
    eq(ack.ok, true)
    eq(pressed(), "1004:TOGGLE_TIPSTATE,1003:TOGGLE_TIPSTATE", "the last trailer first, as they're driven")
    eq(root:getSelectedVehicle().id, 1004, "the selection put back")
    byId[1003].spec_dischargeable.currentDischargeState = 0
    run("implement.tipAll", 1)
    eq(pressed(), "1003:TOGGLE_TIPSTATE", "the one already tipping is skipped")
    byId[1003].spec_dischargeable.currentDischargeState = 0
    run("implement.tipAll", 0)
    eq(pressed(), "1004:TOGGLE_TIPSTATE", "stop: only the one tipping")
    g_inputBinding = nil
    localToLocal = nil
end)

-- spec 0003 revision 2: fold, lower and turn on answer ok only once the
-- tools started moving the way the button asked; else what didn't move
test("commands, checked: ok once the tools moved, else which didn't and why", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local run, root, byId, pressed = spikeCommands("mowers")
    local front, rear = byId[994], byId[996]
    -- the rear XT 390 is selected; its turn on key acts: ok, checked, at once
    local ack, frames = run("tool.turnOn", 1, 996)
    eq(ack.ok, true)
    eq(ack.checked, true)
    eq(#ack.unmoved, 0)
    eq(frames, 1, "it turned on in the frame of the press")
    eq(rear.on, true)
    -- a key that does nothing: "Nothing moved", after the check's wait
    rear.stuck = true
    ack, frames = run("tool.turnOn", 0, 996)
    rear.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 996)
    eq(ack.unmoved[1].name, "Samasz XT 390")
    eq(frames > C.CHECK_MAX_FRAMES, true, "waited for it: " .. frames)
    eq(rear.on, true, "still on")
    run("tool.turnOn", 0, 996)
    -- fold and unfold: ok once getIsUnfolded follows
    eq(run("tool.fold", 1, 996).ok, true)
    eq(rear:getIsUnfolded(), false)
    eq(run("tool.fold", 1, 996).already, true, "folded already")
    eq(run("tool.fold", 0, 996).ok, true)
    -- raising a tool that lowers through its fold: getIsLowered stays true
    -- while it rises (spike 0.0.6), its fold moving up counts
    table.insert(root.dump.keys.attacherJoints, { action = "LOWER_IMPLEMENT", active = true, text = "Lower mower" })
    SpikeRigs.registerKeys(root)
    root.onKey = function(name)
        if name == "LOWER_IMPLEMENT" then
            rear.spec_foldable.foldMoveDirection = 1
        end
    end
    eq(rear.lowered, true)
    ack = run("tool.lower", 0, 996)
    eq(ack.ok, true, "rising: " .. tostring(ack.reason))
    eq(rear.lowered, true, "still reads lowered")
    -- rising through its fold counts as raised (specs/0008)
    pressed()
    eq(run("tool.lower", 0, 996).already, true, "on its way up")
    -- a fold moving counts by its direction: folding is on its way to folded
    eq(rear:getIsUnfolded(), true)
    eq(run("tool.fold", 1, 996).already, true, "folding: on its way")
    eq(pressed(), "")
    rear.spec_foldable.foldMoveDirection = 0
    root.onKey = nil
    pressed()
    -- a fold that runs the other way (turnOnFoldDirection 1; live 0.25.0:
    -- the CH7.70 unfolded at foldMoveDirection 1, getIsUnfolded true only
    -- at the end, 5 s later, and the ack said Nothing moved)
    eq(run("tool.fold", 1, 996).ok, true)
    rear.spec_foldable.turnOnFoldDirection = 1
    rear.onKey = function(name)
        if name == "IMPLEMENT_EXTRA2" then
            rear.spec_foldable.foldMoveDirection = 1
        end
    end
    eq(rear:getIsUnfolded(), false)
    ack = run("tool.fold", 0, 996)
    eq(ack.ok, true, "unfolding the other way: " .. tostring(ack.reason))
    eq(rear:getIsUnfolded(), false, "still reads folded")
    pressed()
    eq(run("tool.fold", 0, 996).already, true, "unfolding the other way: on its way")
    eq(pressed(), "")
    rear.spec_foldable.foldMoveDirection = -1
    eq(run("tool.fold", 1, 996).already, true, "folding the other way: on its way")
    eq(pressed(), "")
    -- by the fold's time: it falls while folding the other way
    rear.spec_foldable.foldMoveDirection = 0
    rear.spec_foldable.foldAnimTime = 0.2
    rear.onKey = function(name)
        if name == "IMPLEMENT_EXTRA2" then
            rear.spec_foldable.foldAnimTime = 0.5
        end
    end
    eq(run("tool.fold", 0, 996).ok, true, "unfolding the other way: its time grows")
    rear.spec_foldable.foldAnimTime = nil
    rear.spec_foldable.turnOnFoldDirection = nil
    rear.onKey = nil
    run("tool.fold", 0, 996)
    pressed()
    -- Fold all: the front one is lowered on its joint, raised first, then
    -- the game's key folds both
    eq(front.lowered, true)
    ack = run("implement.foldAll", 1)
    eq(ack.ok, true, "fold all: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(pressed(), "992:LOWER_IMPLEMENT,994:FOLD_ALL_IMPLEMENTS")
    eq(front:getIsUnfolded() or rear:getIsUnfolded(), false, "both folded")
    eq(run("implement.foldAll", 0).ok, true, "all folded: unfold all")
    eq(front:getIsUnfolded() and rear:getIsUnfolded(), true)
    -- one that doesn't move: not ok, named
    front.stuck = true
    ack = run("implement.foldAll", 1)
    front.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Samasz KDF 341 S: Nothing moved")
    eq(#ack.unmoved, 1)
    eq(ack.unmoved[1].id, 994)
    eq(rear:getIsUnfolded(), false, "the rear one folded")
    -- mixed (the front unfolded, the rear folded and selected): the game's
    -- key goes the way of the tool it's pressed on (Foldable.actionEventFoldAll;
    -- live 0.11.1: pressed on the folded one, it unfolded), so it's
    -- pressed on the front one, which isn't folded yet (specs/0009)
    eq(root:getSelectedVehicle().id, 996, "the folded rear one selected")
    pressed()
    ack = run("implement.foldAll", 1)
    eq(ack.ok, true, "mixed fold all: " .. tostring(ack.reason))
    eq(pressed(), "994:FOLD_ALL_IMPLEMENTS", "on the unfolded front one")
    eq(front:getIsUnfolded() or rear:getIsUnfolded(), false, "both folded")
    eq(root:getSelectedVehicle().id, 996, "the selection put back")
    -- mixed the other way, asked unfolded: pressed on a folded one
    front:setFoldState(front:getToggledFoldDirection())
    eq(front:getIsUnfolded(), true)
    pressed()
    ack = run("implement.foldAll", 0)
    eq(ack.ok, true, "mixed unfold all: " .. tostring(ack.reason))
    eq(pressed(), "996:FOLD_ALL_IMPLEMENTS", "on the folded rear one")
    eq(front:getIsUnfolded() and rear:getIsUnfolded(), true, "both unfolded")
    -- live (0.16.0, 2026-11-08): the game's Lower all lowers the front one
    -- folded (Ctrl+V the same) and the rear one through its fold. Fold all
    -- then: the key goes on the rear one, the only one to fold; it used to
    -- go on the front one, which unfolded it (its next fold) and left the
    -- rear one. The folded front one is raised by its Lower, never the key
    -- (Vincent: Fold all ends everything folded and up, 0.16.2)
    front:setFoldState(front:getToggledFoldDirection())
    front.lowered, rear.lowered = true, true
    eq(front:getIsUnfolded(), false)
    eq(rear:getIsUnfolded(), true)
    eq(root:getSelectedVehicle().id, 996, "the rear one selected, as live")
    pressed()
    ack = run("implement.foldAll", 1)
    eq(ack.ok, true, "fold all, the front one lowered folded: " .. tostring(ack.reason))
    eq(pressed(), "992:LOWER_IMPLEMENT,996:FOLD_ALL_IMPLEMENTS", "the front one raised, the key on the rear one")
    eq(front:getIsUnfolded() or rear:getIsUnfolded(), false, "both folded")
    eq(front.lowered, false, "the folded front one raised")
    eq(root:getSelectedVehicle().id, 996, "the selection put back")
    eq(run("implement.foldAll", 1).already, true, "folded and up: already")
    -- all folded, one still lowered: only its Lower, checked
    front.lowered = true
    pressed()
    ack = run("implement.foldAll", 1)
    eq(ack.ok, true, "raise the folded one: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "LOWER_IMPLEMENT")
    eq(pressed(), "992:LOWER_IMPLEMENT", "no fold key")
    eq(front.lowered, false)
    -- it doesn't rise: named
    front.lowered, front.stuck = true, true
    ack = run("implement.foldAll", 1)
    front.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 994)
    front.lowered, rear.lowered = false, false
    run("implement.foldAll", 0)
    eq(front:getIsUnfolded() and rear:getIsUnfolded(), true)
    -- Turn on all: the game's key, checked; one that doesn't move is named
    pressed()
    ack = run("implement.turnOnAll", 1)
    eq(ack.ok, true, "turn on all: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(pressed(), "996:TURN_ON_ALL_IMPLEMENTS")
    eq(tostring(front.on) .. tostring(rear.on), "truetrue")
    front.stuck = true
    ack = run("implement.turnOnAll", 0)
    front.stuck = nil
    eq(ack.reason, "Samasz KDF 341 S: Nothing moved")
    eq(tostring(front.on) .. tostring(rear.on), "truefalse")
    -- mixed, asked off: the key would turn them all on, so the one on's own
    pressed()
    ack = run("implement.turnOnAll", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(pressed(), "994:IMPLEMENT_EXTRA", "the front one's turn on key, not the all key")
    eq(tostring(front.on) .. tostring(rear.on), "falsefalse")
    -- mixed, asked on: the game's key flips every tool
    -- (TurnOnVehicle.actionEventTurnOnAll), so it would turn the front one
    -- off; the rear one's own turn on instead (specs/0009)
    front.on = true
    pressed()
    ack = run("implement.turnOnAll", 1)
    eq(ack.ok, true, "mixed turn on all: " .. tostring(ack.reason))
    eq(pressed(), "996:IMPLEMENT_EXTRA", "the rear one's turn on key, not the all key")
    eq(tostring(front.on) .. tostring(rear.on), "truetrue")
    run("implement.turnOnAll", 0)
    eq(tostring(front.on) .. tostring(rear.on), "falsefalse", "all on: the key turns all off")
    -- Lower all: the game's key once, not each tool's Lower
    front.lowered, rear.lowered = false, true
    pressed()
    ack = run("implement.lowerAll", 1)
    eq(ack.ok, true, "lower all: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "LOWER_ALL_IMPLEMENTS")
    eq(pressed(), "992:LOWER_ALL_IMPLEMENTS", "once, the tractor's")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "truetrue")
    eq(run("implement.lowerAll", 0).ok, true, "all lowered: raise all")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "falsefalse")
    -- it moves nothing: it fails and says so; no second press, no fallback
    front.stuck, rear.stuck = true, true
    pressed()
    ack = run("implement.lowerAll", 1)
    front.stuck, rear.stuck = nil, nil
    eq(ack.ok, false)
    eq(ack.reason, "Samasz XT 390: Nothing moved; Samasz KDF 341 S: Nothing moved", "in driving order")
    eq(pressed(), "992:LOWER_ALL_IMPLEMENTS", "pressed once")
    -- no live Lower all key: each tool's Lower, still checked
    for i = #root.dump.keys.attacherJoints, 1, -1 do
        if root.dump.keys.attacherJoints[i].action == "LOWER_ALL_IMPLEMENTS" then
            table.remove(root.dump.keys.attacherJoints, i)
        end
    end
    SpikeRigs.registerKeys(root)
    ack = run("implement.lowerAll", 1)
    eq(ack.ok, true, "each tool's Lower: " .. tostring(ack.reason))
    eq(ack.via, "LOWER_IMPLEMENT")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "truetrue")
    -- the game's Lower all runs the tractor's attacher joint combo: the
    -- front at once, the rear when it ends, 2 s later on the T7.300 and the
    -- Valtra S 286 (spike 0.0.7). The check waits while it runs, then 1 s
    table.insert(root.dump.keys.attacherJoints, { action = "LOWER_ALL_IMPLEMENTS", active = true, text = "Lower all" })
    SpikeRigs.registerKeys(root)
    g_time = 100000
    -- its last press raised (-1), so the next lowers
    local combos = { isRunning = false, duration = 2000, currentTime = 0, direction = -1 }
    root.spec_attacherJoints.attacherJointCombos = combos
    local comboFrames = 0
    root.onKey = function(name)
        if name == "LOWER_ALL_IMPLEMENTS" then
            combos.direction = -combos.direction
            combos.isRunning, comboFrames = true, 0
            front.lowered = combos.direction == 1
        end
    end
    local frame = SpikeRigs.frame
    SpikeRigs.frame = function(r)
        g_time = g_time + 16
        if combos.isRunning then
            comboFrames = comboFrames + 1
            if comboFrames * 16 >= combos.duration then
                combos.isRunning = false
                if not rear.stuck then
                    rear.lowered = front.lowered
                end
            end
        end
        frame(r)
    end
    front.lowered, rear.lowered = false, false
    ack, frames = run("implement.lowerAll", 1)
    eq(ack.ok, true, "the rear one 2 s later: " .. tostring(ack.reason))
    eq(frames > 2000 / 16, true, "waited for the combo: " .. frames)
    eq(tostring(front.lowered) .. tostring(rear.lowered), "truetrue")
    -- the rear one never moves: not ok, once the combo ended and 1 s more
    rear.stuck = true
    local t0 = g_time
    ack = run("implement.lowerAll", 0)
    rear.stuck = nil
    eq(ack.reason, "Samasz XT 390: Nothing moved")
    eq(g_time - t0 >= 3000, true, "the combo's 2 s, then 1 s: " .. (g_time - t0))
    SpikeRigs.frame = frame
    root.onKey = nil
    -- live (0.11.0): Lower all, each card's Raise, Lower all again: the
    -- game's key would raise (its last press lowered), so each tool's own
    -- Lower instead, and both go down
    combos.isRunning, combos.direction = false, -1
    front.lowered, rear.lowered = false, false
    pressed()
    ack = run("implement.lowerAll", 1)
    eq(ack.via, "LOWER_ALL_IMPLEMENTS", "its next press lowers: the key")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "truetrue")
    eq(combos.direction, 1, "the game's combo now lowering")
    front.lowered, rear.lowered = false, false
    pressed()
    ack = run("implement.lowerAll", 1)
    eq(ack.ok, true, "each tool's Lower: " .. tostring(ack.reason))
    eq(pressed(), "992:LOWER_IMPLEMENT,992:LOWER_IMPLEMENT", "each tool's Lower, not the key")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "truetrue")
    eq(combos.direction, 1, "the key wasn't pressed")
    -- asked raised now: the key's next press raises, so the key
    pressed()
    ack = run("implement.lowerAll", 0)
    eq(ack.via, "LOWER_ALL_IMPLEMENTS")
    eq(tostring(front.lowered) .. tostring(rear.lowered), "falsefalse")
    root.spec_attacherJoints.attacherJointCombos = nil
    g_time = nil
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

-- specs/0014: Tip side ok once the side stepped, else Nothing moved
test("commands, checked: Tip side once the side stepped (specs/0014)", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local run, _, byId = spikeCommands("trailers")
    local spec = byId[1003].spec_trailer
    local count = spec.tipSideCount
    eq(count >= 2, true, "a trailer that tips more than one way")
    spec.preferedTipSideIndex = 1
    for i = 1, count do
        local ack = run("implement.tipSide", 1003)
        eq(ack.ok, true, "side " .. i .. ": " .. tostring(ack.reason))
        eq(ack.checked, true)
        eq(#ack.unmoved, 0)
    end
    eq(spec.preferedTipSideIndex, 1, "back to the first after the last")
    byId[1003].stuck = true
    local ack = run("implement.tipSide", 1003)
    byId[1003].stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 1003)
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

-- specs/0014: Pipe, Cover and Cover all ok once they moved; keys that act
-- as the game's (each tool's own event), unless the tool is stuck
local function actingInputs(map)
    local nameActions, actionEvents = {}, {}
    for name, targets in pairs(map) do
        local action = { name = name }
        nameActions[name] = action
        actionEvents[action] = {}
        for _, t in ipairs(targets) do
            table.insert(actionEvents[action], { isActive = true, targetObject = t.object,
                callback = function()
                    if not t.object.stuck then
                        t.act(t.object)
                    end
                end })
        end
    end
    g_inputBinding = { nameActions = nameActions, actionEvents = actionEvents }
end

test("commands, checked: Pipe, Cover and Cover all once they moved (specs/0014)", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local combine, cutter, trailer = harvestRig()
    -- a second cover, on the header, for Cover all
    cutter.spec_cover = { hasCovers = true, state = 0, covers = { {} } }
    local function flipCover(o) o.spec_cover.state = o.spec_cover.state == 0 and 1 or 0 end
    actingInputs({
        TOGGLE_PIPE = { { object = combine, act = function(o)
            o:setPipeState(o.spec_pipe.targetState == 1 and 2 or 1)
        end } },
        TOGGLE_COVER = { { object = trailer, act = flipCover }, { object = cutter, act = flipCover } },
    })
    local dir = TMP_DIR .. "/c0014_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S14", function() end)
    local n = 0
    local function run(action, value, tool)
        n = n + 1
        write(n, "S14", action, nil, value, tool)
        for _ = 1, 300 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack
            end
        end
        error(action .. ": no ack")
    end
    -- Pipe: ok once its target state is out, then in
    local ack = run("tool.pipe", 1, 20)
    eq(ack.ok, true, "pipe out: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(combine.spec_pipe.targetState, 2)
    eq(run("tool.pipe", 1, 20).already, true, "out already")
    ack = run("tool.pipe", 0, 20)
    eq(ack.ok, true, "pipe in: " .. tostring(ack.reason))
    eq(ack.checked, true)
    combine.stuck = true
    ack = run("tool.pipe", 1, 20)
    combine.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 20)
    -- Cover: the trailer's, by its id, open then closed
    ack = run("implement.cover", 22)
    eq(ack.ok, true, "uncover: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(trailer.spec_cover.state, 1)
    ack = run("implement.cover", 22)
    eq(ack.ok, true, "cover: " .. tostring(ack.reason))
    eq(trailer.spec_cover.state, 0)
    trailer.stuck = true
    ack = run("implement.cover", 22)
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    -- Cover all: the stuck one named, the other opened
    ack = run("implement.coverAll", 1)
    trailer.stuck = nil
    eq(ack.ok, false)
    eq(ack.checked, true)
    eq(#ack.unmoved, 1)
    eq(ack.unmoved[1].id, 22)
    eq(ack.reason, "Tipper: Nothing moved")
    eq(cutter.spec_cover.state, 1, "the header's opened")
    ack = run("implement.coverAll", 1)
    eq(ack.ok, true, "the rest: " .. tostring(ack.reason))
    eq(trailer.spec_cover.state, 1)
    ack = run("implement.coverAll", 0)
    eq(ack.ok, true, "cover all: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(trailer.spec_cover.state .. cutter.spec_cover.state, "00")
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    g_localPlayer = nil
end)

-- spec 0003 revision 3: a trailer has two tip keys, both active; the game
-- shows one at a time (spike 0.0.8: displayIsVisible), I over something
-- that takes the load, else Ctrl+I. Tip presses the shown one, checked.
local function showTip(o, key)
    for _, k in ipairs(o.dump.keys.dischargeable) do
        k.visible = k.action == key
    end
    o.dischargeTo = key == "TOGGLE_TIPSTATE" and "object" or "ground"
end

test("commands, tip: the key the game shows, ok once it tips, else which didn't", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local run, root, byId, pressed = spikeCommands("trailers")
    local front, rear = byId[1003], byId[1004]
    -- on our land: Ctrl+I, "Unload here"
    showTip(rear, "TOGGLE_TIPSTATE_GROUND")
    SpikeRigs.registerKeys(root)
    pressed()
    local ack = run("tool.tip", 1, 1004)
    eq(ack.ok, true, "unload here: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "TOGGLE_TIPSTATE_GROUND")
    eq(pressed(), "1004:TOGGLE_TIPSTATE_GROUND", "not the hidden I")
    eq(rear:getDischargeState() ~= 0, true, "tipping")
    eq(run("tool.tip", 1, 1004).already, true, "tipping already")
    eq(run("tool.tip", 0, 1004).ok, true, "stop")
    eq(rear:getDischargeState(), 0)
    -- over a sale point that takes the load: I
    showTip(rear, "TOGGLE_TIPSTATE")
    SpikeRigs.registerKeys(root)
    pressed()
    ack = run("tool.tip", 1, 1004)
    eq(ack.ok, true)
    eq(pressed(), "1004:TOGGLE_TIPSTATE")
    run("tool.tip", 0, 1004)
    -- the game refuses (land not ours, live 2026-10-31): nothing tips
    showTip(rear, "TOGGLE_TIPSTATE_GROUND")
    SpikeRigs.registerKeys(root)
    rear.stuck = true
    ack = run("tool.tip", 1, 1004)
    rear.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 1004)
    -- neither shown nor hidden (spike 0.0.4's keys): the first active, as before
    for _, k in ipairs(rear.dump.keys.dischargeable) do
        k.visible = nil
    end
    rear.dischargeTo = nil
    SpikeRigs.registerKeys(root)
    pressed()
    eq(run("tool.tip", 1, 1004).via, "TOGGLE_TIPSTATE")
    run("tool.tip", 0, 1004)
    -- Tip all: each trailer by its shown key, checked; one that doesn't tip is named
    showTip(front, "TOGGLE_TIPSTATE_GROUND")
    showTip(rear, "TOGGLE_TIPSTATE_GROUND")
    SpikeRigs.registerKeys(root)
    pressed()
    ack = run("implement.tipAll", 1)
    eq(ack.ok, true, "tip all: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(pressed(), "1004:TOGGLE_TIPSTATE_GROUND,1003:TOGGLE_TIPSTATE_GROUND")
    eq(front:getDischargeState() ~= 0 and rear:getDischargeState() ~= 0, true, "both tipping")
    eq(run("implement.tipAll", 0).ok, true, "stop all")
    front.stuck = true
    ack = run("implement.tipAll", 1)
    front.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Farmtech EDK 650: Nothing moved")
    eq(#ack.unmoved, 1)
    eq(ack.unmoved[1].id, 1003)
    run("implement.tipAll", 0)
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

test("capabilities: tipTo follows the tip key the game shows, else getCanDischargeToObject", function()
    local VS = Companion.VehicleState
    local root, byId = SpikeRigs.rig(spikeDump("trailers"), SIDES)
    local front, rear = byId[1003], byId[1004]
    local function tipTo(id)
        for _, e in ipairs(VS.rig(root)) do
            if e.id == id then
                return e.tipTo
            end
        end
    end
    eq(tipTo(1004), nil, "spike 0.0.4's keys: neither shown nor hidden")
    showTip(rear, "TOGGLE_TIPSTATE_GROUND")
    SpikeRigs.registerKeys(root)
    eq(tipTo(1004), "ground")
    showTip(rear, "TOGGLE_TIPSTATE")
    SpikeRigs.registerKeys(root)
    eq(tipTo(1004), "object")
    -- not selected: its keys aren't registered; its discharge node answers
    eq(tipTo(1003), nil)
    local node = {}
    front.spec_dischargeable.currentDischargeNode = node
    front.getCanDischargeToObject = function(_, n) return n == node and front.overSalePoint == true end
    eq(tipTo(1003), "ground")
    front.overSalePoint = true
    eq(tipTo(1003), "object")
    g_inputBinding = nil
    localToLocal = nil
end)

-- specs/0015: Tip fades with the engine off (Dischargeable's powered keys,
-- live 0.17.0), never while tipping. Nothing else fades it: a side's
-- canTip / canTipIfEmpty aren't read (0.17.1: no trailer here has them)
test("capabilities, trailer: Tip fades with the engine off, not while tipping, nothing else (specs/0015)", function()
    local VS = Companion.VehicleState
    local root, byId = SpikeRigs.rig(spikeDump("trailers"), SIDES)
    local rear = byId[1004]
    local function why(id)
        for _, e in ipairs(VS.rig(root)) do
            if e.id == id then
                return e.canNow ~= nil and e.canNow.tip == false and e.whyNot.tip or nil
            end
        end
    end
    eq(why(1004), nil, "the engine on: live")
    -- the engine off: the game's words, as Fold's
    root.engineOff = true
    eq(why(1004), SpikeRigs.START_ENGINE)
    eq(why(1003), SpikeRigs.START_ENGINE)
    -- tipping: Stop is never faded (the game stops it with the engine)
    rear.spec_dischargeable.currentDischargeState = 2
    eq(why(1004), nil, "Stop stays live")
    rear.spec_dischargeable.currentDischargeState = 0
    root.engineOff = nil
    -- a side the XML says can't tip, or can't tip empty: not read, live
    rear.spec_trailer.tipSideCount = 4
    rear.spec_trailer.tipSides = { { canTip = true }, { canTip = false, canTipIfEmpty = false }, {}, {} }
    rear.spec_trailer.preferedTipSideIndex = 2
    rear.spec_fillUnit.fillUnits[1].fillLevel = 0
    eq(why(1004), nil, "no fade by side (0.17.1)")
    g_inputBinding = nil
    localToLocal = nil
end)

test("commands, trailer: a faded Tip is refused at once, Stop still runs (specs/0015)", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local run, root, byId, pressed = spikeCommands("trailers")
    local front, rear = byId[1003], byId[1004]
    showTip(front, "TOGGLE_TIPSTATE_GROUND")
    showTip(rear, "TOGGLE_TIPSTATE_GROUND")
    SpikeRigs.registerKeys(root)
    -- the engine off: refused at once with the game's words, nothing pressed
    root.engineOff = true
    pressed()
    local ack, frames = run("tool.tip", 1, 1004)
    eq(ack.ok, false)
    eq(ack.reason, SpikeRigs.START_ENGINE)
    eq(frames, 1, "at once, no wait")
    ack = run("implement.tipAll", 1)
    eq(ack.ok, false)
    eq(pressed(), "", "nothing pressed")
    root.engineOff = nil
    -- tipping, then the engine off (the game would stop it; here it
    -- keeps going): Stop still runs
    eq(run("tool.tip", 1, 1004).ok, true)
    root.engineOff = true
    -- the mock's keys do nothing with the engine off: this one stops
    rear.onKey = function()
        rear.spec_dischargeable.currentDischargeState = 0
    end
    ack = run("tool.tip", 0, 1004)
    eq(ack.ok, true, "stop with the engine off: " .. tostring(ack.reason))
    rear.onKey = nil
    root.engineOff = nil
    eq(run("tool.tip", 1, 1003).ok, true)
    root.engineOff = true
    eq(run("tool.tip", 1, 1004).reason, SpikeRigs.START_ENGINE, "start refused")
    root.engineOff = nil
    run("tool.tip", 0, 1003)
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

-- Sprayer (specs/0011) -------------------------------------------------------

-- the width keys as the probe may find them live (spike 0.0.4 didn't);
-- their labels are made up
local WIDTH_KEYS = {
    { action = "VARIABLE_WORK_WIDTH_LEFT", active = true, text = "Partial width left" },
    { action = "VARIABLE_WORK_WIDTH_RIGHT", active = true, text = "Partial width right" },
}

-- a sprayer with sections (spike 0.0.4's Berthoud: 4 + 4 and a centre), the
-- left side at `left`, its width keys registered when `keys`
local function sectionSprayer(left, keys)
    SpikeRigs.binding()
    local o = { id = 31, typeName = "sprayer", unfolded = true, spec_turnOnVehicle = {},
        spec_variableWorkWidth = { hasSections = true, leftSide = left, leftSideMax = 4, rightSide = 4,
            rightSideMax = 4, hasCenter = true },
        spec_foldable = { foldingParts = { {} }, unfoldWarning = "First unfold the sprayer" } }
    o.getFullName = function() return "Berthoud Vantage 4300" end
    o.getIsUnfolded = function(self) return self.unfolded end
    o.getAllowsLowering = function() return false end
    o.getIsTurnedOn = function() return false end
    o.getCanBeTurnedOn = function(self) return self.unfolded end
    for _, key in ipairs(keys and WIDTH_KEYS or {}) do
        SpikeRigs.register(o, "variableWorkWidth", key)
    end
    return o
end

test("sprayer: the width from the boom's sections; absent without or when a read fails; can has width with sections and no Precision Farming sprayer part", function()
    local VS = Companion.VehicleState
    local o = sectionSprayer(2, true)
    local e = VS.capabilities(o, {}, 1)
    eq(e.width.left, 2)
    eq(e.width.leftMax, 4)
    eq(e.width.right, 4)
    eq(e.width.rightMax, 4)
    eq(e.width.center, true)
    eq(e.width.sections, nil, "no section widths: none sent")
    eq(joined(e.can), "fold,turnOn,width,detach")
    -- the game's sections[i].width isn't metres (live, 0.12.0: the
    -- Berthoud's read 1, 0.84, 0.65, 0.29, 0 ... 1): never sent
    local sections = {}
    for i, x in ipairs({ 1, 0.84, 0.65, 0.29, 0, 0.29, 0.65, 0.84, 1 }) do
        sections[i] = { width = x }
    end
    o.spec_variableWorkWidth.sections = sections
    eq(VS.capabilities(o, {}, 1).width.sections, nil, "not metres: none sent")
    -- no sections: no width, no capability, its keys or not
    o.spec_variableWorkWidth.hasSections = false
    e = VS.capabilities(o, {}, 1)
    eq(e.width, nil, "no sections")
    eq(joined(e.can), "fold,turnOn,detach")
    -- a read that throws: no width
    o.spec_variableWorkWidth = setmetatable({ hasSections = true, leftSideMax = 4, rightSide = 4, rightSideMax = 4 },
        { __index = function(_, k) if k == "leftSide" then error("boom") end end })
    eq(VS.capabilities(o, {}, 1).width, nil, "a read failed")
    -- specs/0012: from what it is, its keys live or not (the game registers
    -- them only while it's selected)
    local notSelected = sectionSprayer(4, false)
    e = VS.capabilities(notSelected, {}, 1)
    eq(e.width.left, 4)
    eq(joined(e.can), "fold,turnOn,width,detach", "its keys not live: the same")
    -- Precision Farming's sprayer part takes the sections over and the
    -- game registers no width key (the probe, 2026-11-02): the strip alone
    notSelected["spec_FS25_precisionFarming.extendedSprayer"] = {}
    e = VS.capabilities(notSelected, {}, 1)
    eq(e.width.left, 4, "the strip stays")
    eq(joined(e.can), "fold,turnOn,detach")
    -- folded: not now, with the game's words
    local folded = sectionSprayer(4, true)
    folded.unfolded = false
    e = VS.capabilities(folded, {}, 1)
    eq(e.canNow.width, false)
    eq(e.whyNot.width, "First unfold the sprayer")
    g_inputBinding = nil
end)

test("commands, sprayer: tool.width presses its side's key once, ok once that side moved by one; else Nothing moved; folded, the game's words", function()
    if TMP_DIR == nil then
        return
    end
    local C = Companion.Commands
    C.CHECK_MAX_FRAMES = 5
    local run, root, byId, pressed = spikeCommands("sprayer")
    local sprayer = byId[1031]
    -- without Precision Farming (with it, no width key: the probe); the
    -- width keys as they may be live then (unverified)
    sprayer.spec_extendedSprayer = nil
    sprayer.dump.keys["FS25_precisionFarming.extendedSprayer"] = nil
    sprayer.dump.keys.variableWorkWidth = WIDTH_KEYS
    SpikeRigs.registerKeys(root)
    local spec = sprayer.spec_variableWorkWidth
    eq(spec.leftSide, 4, "spike 0.0.4: all on")
    local ack, frames = run("tool.width", -1, 1031, "left")
    eq(ack.ok, true, "left in: " .. tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "VARIABLE_WORK_WIDTH_LEFT")
    eq(pressed(), "1031:VARIABLE_WORK_WIDTH_LEFT", "once, on the sprayer")
    eq(spec.leftSide, 3)
    eq(frames, 1)
    -- at its limit: refused, nothing pressed
    ack = run("tool.width", 1, 1031, "right")
    eq(ack.ok, false)
    eq(ack.reason, "at its limit")
    eq(pressed(), "")
    eq(run("tool.width", -1, 1031, "right").ok, true)
    eq(spec.rightSide, 3)
    eq(pressed(), "1031:VARIABLE_WORK_WIDTH_RIGHT")
    -- a key that does nothing: "Nothing moved", after the check's wait
    sprayer.stuck = true
    ack, frames = run("tool.width", -1, 1031, "left")
    sprayer.stuck = nil
    eq(ack.ok, false)
    eq(ack.reason, "Nothing moved")
    eq(ack.unmoved[1].id, 1031)
    eq(frames > C.CHECK_MAX_FRAMES, true, "waited for it: " .. frames)
    eq(spec.leftSide, 3)
    eq(pressed(), "1031:VARIABLE_WORK_WIDTH_LEFT")
    -- folded: refused at once with the game's words
    sprayer.foldDirection = -1
    sprayer.spec_foldable.unfoldWarning = "First unfold the sprayer"
    ack, frames = run("tool.width", 1, 1031, "left")
    eq(ack.ok, false)
    eq(ack.reason, "First unfold the sprayer")
    eq(frames, 1)
    eq(pressed(), "")
    sprayer.foldDirection = 1
    -- the side and the value checked; a side only on tool.width
    eq(run("tool.width", 1, 1031, "middle").reason, "value not allowed")
    eq(run("tool.width", 1, 1031).reason, "value not allowed")
    eq(run("tool.width", 0, 1031, "left").reason, "value not allowed")
    eq(run("tool.width", 2, 1031, "left").reason, "value not allowed")
    eq(run("tool.fold", 1, 1031, "left").reason, "value not allowed")
    eq(pressed(), "")
    C.CHECK_MAX_FRAMES = 240
    g_inputBinding = nil
    localToLocal = nil
end)

-- live (0.12.1): getIsUnfolded turns false as the fold starts, so a moving
-- fold always read "Unfolding…"; the direction it moves (spikes 0.0.5,
-- 0.0.6: foldMoveDirection 1 folding, -1 unfolding, 0 still) says which
test("sprayer: a moving fold sends its direction; still, none (specs/0011 fix 4)", function()
    local VS = Companion.VehicleState
    local o = sectionSprayer(4, false)
    o.spec_foldable.foldAnimTime = 0.5
    o.spec_foldable.foldMoveDirection = 1
    o.unfolded = false
    local e = VS.capabilities(o, {}, 1)
    eq(e.foldMoving, true)
    eq(e.foldDirection, "folding")
    o.spec_foldable.foldMoveDirection = -1
    eq(VS.capabilities(o, {}, 1).foldDirection, "unfolding")
    -- still, or no direction to read: none
    o.spec_foldable.foldMoveDirection = 0
    eq(VS.capabilities(o, {}, 1).foldDirection, nil, "no direction")
    o.spec_foldable.foldAnimTime = 1
    o.spec_foldable.foldMoveDirection = 1
    eq(VS.capabilities(o, {}, 1).foldMoving, false)
    eq(VS.capabilities(o, {}, 1).foldDirection, nil, "not moving")
    o.spec_foldable.foldAnimTime = 0.5
    o.spec_foldable.foldMoveDirection = "up"
    eq(VS.capabilities(o, {}, 1).foldDirection, nil, "not a number")
    g_inputBinding = nil
end)

-- live (0.12.1): the boom unfolded and the engine off, getCanBeTurnedOn is
-- false and Turn on went from the card; it stays, faded, as when folded
test("sprayer: unfolded with the engine off, Turn on stays, faded with the game's words (specs/0011 fix 5)", function()
    local VS = Companion.VehicleState
    local o = sectionSprayer(4, false)
    eq(joined(VS.capabilities(o, {}, 1).can), "fold,turnOn,width,detach")
    o.getIsPowered = function() return false, "Please start the engine first!" end
    o.getCanBeTurnedOn = function() return false end
    local e = VS.capabilities(o, {}, 1)
    eq(joined(e.can), "fold,turnOn,width,detach")
    eq(e.canNow.turnOn, false)
    eq(e.whyNot.turnOn, "Please start the engine first!", "the engine's words")
    eq(e.turnedOn, false)
    -- the turn on part's own warning first, where it has one
    o.getTurnedOnNotAllowedWarning = function() return "Start the engine to turn on the sprayer" end
    eq(VS.capabilities(o, {}, 1).whyNot.turnOn, "Start the engine to turn on the sprayer")
    -- powered and still not now: specs/0012, it stays, faded (0.12.3 had
    -- none until the game had let it turn on once)
    o.getIsPowered = function() return true end
    e = VS.capabilities(o, {}, 1)
    eq(joined(e.can), "fold,turnOn,width,detach")
    eq(e.canNow.turnOn, false)
    g_inputBinding = nil
end)

-- Contracts (specs/0018-contracts.md): read-only ------------------------------

-- a mission that fails the test when anything is written to it; `calls`
-- counts the reads that would change the game's state
local function fakeMission(fields, calls)
    local m = {}
    for k, v in pairs(fields) do
        m[k] = v
    end
    m.getCompletion = function()
        calls.getCompletion = (calls.getCompletion or 0) + 1
        error("getCompletion drives the field's completion modifier")
    end
    m.tryToResolveSellingStation = function()
        calls.tryToResolveSellingStation = (calls.tryToResolveSellingStation or 0) + 1
        error("tryToResolveSellingStation sets the sell point")
    end
    -- live, 2026-11-17: on a harvest offer these (and getTotalReward or
    -- getReimbursement, below) set isFieldCompletionInitialized with no
    -- completion modifier yet; once the contract starts, the game's update
    -- fails every frame (ipairs on nil, AbstractFieldMission.lua:493) and
    -- the game stops
    m.getFieldCompletion = function()
        calls.getFieldCompletion = (calls.getFieldCompletion or 0) + 1
        error("getFieldCompletion starts the field's completion: the game freezes once the contract starts")
    end
    return setmetatable(m, { __newindex = function(_, k) error("wrote mission." .. tostring(k)) end })
end

local function shallow(t)
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = v
    end
    return copy
end

local function contractsGame()
    local calls = {}
    local specLoads = {}
    MissionStatus = { CREATED = 11, PREPARING = 12, RUNNING = 13, FINISHED = 14, DISMISSED = 15 }
    MissionFinishState = { NONE = 20, SUCCESS = 21, FAILED = 22, TIMED_OUT = 23, CANCELED = 24 }
    VehiclePropertyState = { OWNED = 2, LEASED = 3, MISSION = 4 }
    MissionManager = { MAX_MISSIONS_PER_FARM = 3 }
    AbstractMission = { SUCCESS_FACTOR = 0.95 }
    HarvestMission = { SUCCESS_FACTOR = 0.93 }
    BaleMission = { FILL_SUCCESS_FACTOR = 0.9 }
    g_localPlayer = { farmId = 1 }
    g_fillTypeManager = {
        getFillTypeByIndex = function(_, i) return i == 6 and { name = "WHEAT", title = "Wheat" } or nil end,
    }
    g_brandManager = {
        getBrandByIndex = function(_, i) return ({ { name = "NONE", title = "None" }, { name = "LEMKEN", title = "Lemken" } })[i] end,
    }
    local items = {
        ["data/t7.xml"] = { name = "T7.315", brandIndex = 2, categoryName = "TRACTORSL", specs = {} },
        -- a baler has no working width in the shop
        ["data/baler.xml"] = { name = "G-1 F125 Kombi", brandIndex = 1, categoryName = "BALERSROUND", specs = { speedLimit = 17 } },
        -- the shop hasn't read this one's specs yet
        ["data/juwel.xml"] = { name = "Juwel 8", brandIndex = 2, categoryName = "PLOWS", xmlFilename = "data/juwel.xml" },
        ["data/karat.xml"] = { name = "Karat 9", brandIndex = 2, categoryName = "CULTIVATORS",
            specs = { workingWidth = { width = 6, minWidth = 6 }, speedLimit = 12 } },
        ["data/leased.xml"] = { name = "PW 100", brandIndex = 1, categoryName = "PLOWS",
            specs = { workingWidth = { width = 3.3, minWidth = 3.3 }, speedLimit = 11 } },
    }
    g_storeManager = {
        getItemByXMLFilename = function(_, file) return items[file] end,
        getCategoryByName = function(_, name) return name == "PLOWS" and { title = "Ploughs" } or nil end,
    }
    StoreItemUtil = {
        loadSpecsFromXML = function(item)
            specLoads[#specLoads + 1] = item.name
            item.specs = { workingWidth = { width = 2.4, minWidth = 2.4 }, speedLimit = 12 }
        end,
    }
    local function field(id, ha, x, z)
        return {
            getId = function() return id end,
            getAreaHa = function() return ha end,
            getIndicatorPosition = function() return x, z end,
            getName = function() return tostring(id) end,
            fieldState = { fruitTypeIndex = 1 },
            farmland = { getNPC = function() return { title = "Hofgut Solek" } end },
        }
    end
    local function fieldMission(m)
        local f = m.field
        m.getWorldPosition = function() return f:getIndicatorPosition() end
        m.getLocation = function() return "Field " .. f:getName() end
        m.getNPC = function() return f.farmland:getNPC() end
        return m
    end
    local offer = fakeMission(fieldMission({
        type = { name = "plowMission" }, status = MissionStatus.CREATED, finishState = MissionFinishState.NONE,
        completion = 0, field = field(12, 12.4, 100.04, -200.06),
        vehiclesToLoad = { { filename = "data/t7.xml" }, { filename = "data/juwel.xml" } },
        getUniqueId = function() return "m-offer" end,
        getTitle = function() return "Plough" end,
        getReward = function() return 18450.4 end,
        getVehicleCosts = function() return 2100 end,
        getMinutesLeft = function() return 3120.4 end,
    }), calls)
    local running = fakeMission(fieldMission({
        type = { name = "cultivateMission" }, status = MissionStatus.RUNNING, finishState = MissionFinishState.NONE,
        farmId = 1, completion = 0.87123, spawnedVehicles = false, field = field(7, 2.5, 10, 20),
        vehiclesToLoad = {},
        getUniqueId = function() return "m-run" end,
        getTitle = function() return "Cultivate" end,
        getReward = function() return 5000 end,
        -- the game answers 0 without lease vehicles
        getVehicleCosts = function() return 0 end,
        getMinutesLeft = function() return 600 end,
    }), calls)
    local station = {
        rootNode = 91,
        getName = function() return "Grain mill" end,
        getEffectiveFillTypePrice = function(_, fillType) return fillType == 6 and 0.2164 or 0 end,
    }
    local harvest = fakeMission(fieldMission({
        type = { name = "harvestMission" }, status = MissionStatus.RUNNING, finishState = MissionFinishState.NONE,
        farmId = 1, completion = 0.5, spawnedVehicles = true, field = field(3, 9.8, 30, 40),
        vehiclesToLoad = { { filename = "data/leased.xml" } },
        fillTypeIndex = 6, expectedLiters = 44000.4, depositedLiters = 20460.2, sellingStation = station,
        getUniqueId = function() return "m-harvest" end,
        getTitle = function() return "Harvest" end,
        getReward = function() return 21400 end,
        getVehicleCosts = function() return 700 end,
        getMinutesLeft = function() return 1440 end,
    }), calls)
    local finished = fakeMission(fieldMission({
        type = { name = "sowMission" }, status = MissionStatus.FINISHED, finishState = MissionFinishState.TIMED_OUT,
        farmId = 1, completion = 0.4, spawnedVehicles = true, stealingCost = 120.6, field = field(5, 1, 50, 60),
        vehiclesToLoad = { { filename = "data/t7.xml" } },
        getUniqueId = function() return "m-done" end,
        getTitle = function() return "Sow" end,
        getReward = function() return 3000 end,
        getVehicleCosts = function() return 350 end,
        getReimbursement = function() return 80.2 end,
        -- specs/0019: what Hand in books
        getTotalReward = function() return -469.6 end,
        getMinutesLeft = function() return 0 end,
    }), calls)
    -- another farm's running contract, one already dismissed, and one whose
    -- calls throw
    local theirs = fakeMission(fieldMission({
        type = { name = "plowMission" }, status = MissionStatus.RUNNING, farmId = 2, completion = 0.2,
        field = field(8, 1, 0, 0), getUniqueId = function() return "m-theirs" end,
        getTitle = function() return "Plough" end, getReward = function() return 1 end,
    }), calls)
    local dismissed = fakeMission(fieldMission({
        type = { name = "plowMission" }, status = MissionStatus.DISMISSED, farmId = 1, completion = 1,
        field = field(9, 1, 0, 0), getUniqueId = function() return "m-gone" end,
        getTitle = function() return "Plough" end, getReward = function() return 1 end,
    }), calls)
    local broken = fakeMission({
        type = { name = "plowMission" }, status = MissionStatus.CREATED,
        getUniqueId = function() error("no id today") end,
    }, calls)
    -- a mission with no field (a mod's): the base class's 0, 0 isn't a place
    local placeless = fakeMission({
        type = { name = "deadwoodMission" }, status = MissionStatus.CREATED, completion = 0,
        getUniqueId = function() return "m-wood" end,
        getTitle = function() return "Deadwood" end,
        getWorldPosition = function() return 0, 0 end,
        getLocation = function() return "" end,
        -- the base class's answer
        getReward = function() return 0 end,
        getVehicleCosts = function() return 0 end,
    }, calls)
    local missions = { offer, broken, running, harvest, theirs, finished, dismissed, placeless }
    g_missionManager = { getMissions = function() return missions end }
    getWorldTranslation = function(node)
        if node == 91 then return 173.04, 5, 971.46 end
        return nil
    end
    local function owned(id, file, state, farm, motor)
        return { id = id, configFileName = file, propertyState = state, spec_motorized = motor,
            getOwnerFarmId = function() return farm end }
    end
    g_currentMission = { storeSpawnPlaces = { { startX = -64.32, startZ = 277.09 }, { startX = -70, startZ = 277 } },
        vehicleSystem = { vehicles = {
        owned(41, "data/karat.xml", VehiclePropertyState.OWNED, 1),
        owned(40, "data/juwel.xml", VehiclePropertyState.OWNED, 1),
        -- a tractor has a motor and no working width: not a tool
        owned(42, "data/t7.xml", VehiclePropertyState.OWNED, 1, {}),
        -- a baler has no working width either, and is one
        owned(45, "data/baler.xml", VehiclePropertyState.OWNED, 1),
        -- a leased plough of the contract carries your farm id
        owned(43, "data/leased.xml", VehiclePropertyState.MISSION, 1),
        owned(44, "data/karat.xml", VehiclePropertyState.OWNED, 2),
    } } }
    return missions, calls, specLoads
end

test("contracts: missions as the dashboard's shape, read only (specs/0018)", function()
    local missions, calls, specLoads = contractsGame()
    load("src/collectors/Contracts.lua")
    local collector = Companion.Collectors.Contracts
    eq(collector.topic, "contracts")
    eq(collector.interval, 2000)
    collector.reset()
    local before = {}
    for i, m in ipairs(missions) do
        before[i] = shallow(m)
    end
    collector.collect({})
    eq(#specLoads, 0, "collect loads no shop file: changed() does, a few a frame")
    eq(collector.changed(), true, "the one queued shop file is in: send")
    local data = collector.collect({})
    eq(data.limit, 3, "the game's per-farm limit")
    eq(Json.encode(data.shop), '{"x":-64.3,"z":277.1}', "the shop's first spawn place: where leased machines appear")
    g_currentMission.storeSpawnPlaces = nil
    eq(collector.collect({}).shop, nil, "no spawn places: no shop")
    -- BaleMission.FILL_SUCCESS_FACTOR is FS25_BetterContracts' own (it sets
    -- it at load): the base game has no baling factor and a baling
    -- contract no litres (spike, 2026-11-17), so it isn't read
    eq(Json.encode(data.factors), '{"field":0.95,"harvest":0.93}', "the success factors, read; no bale")

    local byId = {}
    for _, item in ipairs(data.items) do
        byId[item.id] = item
    end
    eq(#data.items, 5, "the offer, two running, the finished one, the placeless one")
    eq(byId["m-theirs"], nil, "another farm's contract is left out")
    eq(byId["m-gone"], nil, "a dismissed one is left out")
    eq(data.items[1].id, "m-done", "sorted by id")

    eq(Json.encode(byId["m-offer"]), '{"areaHa":12.4,"fieldId":12,"fruitTypeIndex":1,"id":"m-offer",'
        .. '"location":"Field 12","minutesLeft":3120,"npc":"Hofgut Solek","reward":18450,"status":"offer",'
        .. '"title":"Plough","type":"plowMission","vehicleCosts":2100,"vehicles":['
        .. '{"brand":"Lemken","category":"TRACTORSL","name":"T7.315"},'
        .. '{"brand":"Lemken","category":"PLOWS","categoryTitle":"Ploughs","name":"Juwel 8","speedLimit":12,"workingWidth":2.4}],'
        .. '"x":100,"z":-200.1}', "an offer: no mine, no completion")

    local run = byId["m-run"]
    eq(run.status, "running")
    eq(run.mine, true)
    eq(run.leased, false, "your own machines")
    eq(run.completion, 0.8712, "the completion the game keeps")
    eq(run.vehicleCosts, nil, "no lease vehicles: no cost, not 0")
    eq(run.vehicles, nil)

    local harvest = byId["m-harvest"]
    eq(harvest.leased, true)
    eq(harvest.fillType, "WHEAT")
    eq(harvest.fillTitle, "Wheat")
    eq(harvest.expectedLiters, 44000)
    eq(harvest.depositedLiters, 20460)
    eq(Json.encode(harvest.sellPoint), '{"name":"Grain mill","price":0.2164,"x":173,"z":971.5}')
    eq(Json.encode(harvest.vehicles), '[{"category":"PLOWS","categoryTitle":"Ploughs","name":"PW 100","speedLimit":11,"workingWidth":3.3}]',
        "no brand for NONE")

    local done = byId["m-done"]
    eq(done.status, "finished")
    eq(done.finishState, "timedOut")
    eq(done.reimbursement, 80)
    eq(done.stealingCost, 121)
    eq(done.completion, 0.4)
    eq(done.total, -470, "specs/0019: the game's total, what Hand in books")
    eq(byId["m-offer"].total, nil, "only a finished one has a total")
    eq(byId["m-run"].total, nil)

    local wood = byId["m-wood"]
    eq(wood.x, nil, "0, 0 is the base class's answer, not a place")
    eq(wood.fieldId, nil)
    eq(wood.minutesLeft, nil, "no deadline: left out")
    eq(wood.reward, nil, "a reward of 0 is no reward known")
    eq(wood.vehicleCosts, nil)

    eq(Json.encode(data.tools), '[{"brand":"Lemken","category":"PLOWS","categoryTitle":"Ploughs","id":40,"name":"Juwel 8","speedLimit":12,"workingWidth":2.4},'
        .. '{"brand":"Lemken","category":"CULTIVATORS","id":41,"name":"Karat 9","speedLimit":12,"workingWidth":6},'
        .. '{"category":"BALERSROUND","id":45,"name":"G-1 F125 Kombi","speedLimit":17}]',
        "your farm's tools, a baler without a working width too: no tractor, no leased one, no other farm's")

    eq(calls.getCompletion, nil, "getCompletion is never called")
    eq(calls.tryToResolveSellingStation, nil, "tryToResolveSellingStation is never called")
    eq(calls.getFieldCompletion, nil, "getFieldCompletion is never called")
    for i, m in ipairs(missions) do
        for k, v in pairs(before[i]) do
            assert(rawequal(m[k], v), "mission " .. i .. " changed at " .. tostring(k))
        end
        for k in pairs(m) do
            assert(before[i][k] ~= nil, "mission " .. i .. " gained " .. tostring(k))
        end
    end
    eq(table.concat(specLoads, ","), "Juwel 8", "a shop item's specs are read once")
    collector.collect({})
    eq(#specLoads, 1, "and kept")
end)

test("contracts: shop specs load a few a frame, then one send (specs/0018)", function()
    local _, _, specLoads = contractsGame()
    load("src/collectors/Contracts.lua")
    local collector = Companion.Collectors.Contracts
    collector.reset()
    -- six lease vehicles the shop hasn't read yet
    local vehicles = {}
    local store = g_storeManager
    local items = {}
    for i = 1, 6 do
        items["data/v" .. i .. ".xml"] = { name = "V" .. i, categoryName = "PLOWS" }
        vehicles[i] = { filename = "data/v" .. i .. ".xml" }
    end
    store.getItemByXMLFilename = function(_, file) return items[file] end
    g_currentMission = { vehicleSystem = { vehicles = {} } }
    g_missionManager = { missions = { {
        type = { name = "plowMission" }, status = MissionStatus.CREATED, vehiclesToLoad = vehicles,
        getUniqueId = function() return "m1" end, getTitle = function() return "Plough" end,
        getVehicleCosts = function() return 600 end,
    } } }
    local first = collector.collect({})
    eq(#specLoads, 0, "collect loads none")
    eq(#first.items[1].vehicles, 6, "every vehicle is listed at once")
    eq(first.items[1].vehicles[6].workingWidth, nil, "its width comes later")
    eq(collector.changed(), false, "frame 1")
    eq(#specLoads, 2, "two shop files a frame at most")
    eq(collector.changed(), false, "frame 2")
    eq(collector.changed(), true, "frame 3: the last is in, send once")
    eq(#specLoads, 6)
    eq(collector.changed(), false, "nothing left, nothing changed")
    local full = collector.collect({})
    eq(full.items[1].vehicles[6].workingWidth, 2.4)
    eq(full.items[1].vehicles[1].speedLimit, 12)
    eq(collector.changed(), false)
    eq(#specLoads, 6, "each once")

    -- a file the shop can't load is tried once and sent without a width
    items["data/v7.xml"] = { name = "V7", categoryName = "PLOWS" }
    vehicles[7] = { filename = "data/v7.xml" }
    StoreItemUtil = { loadSpecsFromXML = function() error("no xml") end }
    collector.collect({})
    eq(collector.changed(), true, "tried: send")
    eq(collector.collect({}).items[1].vehicles[7].workingWidth, nil)
    eq(collector.changed(), false, "not queued again")
end)

test("contracts: shop specs and list checks need the game's parts (specs/0018)", function()
    contractsGame()
    load("src/collectors/Contracts.lua")
    local collector = Companion.Collectors.Contracts
    collector.reset()
    g_currentMission = { vehicleSystem = { vehicles = {} } }
    g_missionManager = { missions = { {
        type = { name = "plowMission" }, status = MissionStatus.CREATED,
        getUniqueId = function() return "m1" end, getTitle = function() return "Plough" end,
    } } }
    collector.collect({})

    -- the status names are the game's: without them nothing can be told apart
    MissionStatus = nil
    eq(#collector.collect({}).items, 0, "no status: no contract, no error")
    MissionManager, AbstractMission, HarvestMission, BaleMission = nil, nil, nil, nil
    local bare = collector.collect({})
    eq(bare.limit, nil)
    eq(bare.factors, nil)
    g_missionManager = nil
    eq(collector.collect({}), nil, "no mission manager: no topic")
    eq(collector.changed(), false, "and no change to send")
end)

test("contracts: a harvest's expected litres of 0 come from getMaxCutLiters, else none (specs/0018)", function()
    contractsGame()
    load("src/collectors/Contracts.lua")
    local collector = Companion.Collectors.Contracts
    collector.reset()
    g_currentMission = { vehicleSystem = { vehicles = {} } }
    local calls = {}
    local function harvest(id, status, expected, maxCut)
        return fakeMission({
            type = { name = "harvestMission" }, status = status, fillTypeIndex = 6, farmId = 1,
            expectedLiters = expected, getUniqueId = function() return id end,
            -- spike 0.0.14, 2026-11-17: on an offer it leaves the completion
            -- state as it was (11,452 l for Farmland 79)
            getMaxCutLiters = maxCut,
            -- the sums only on a finished one: on an offer they freeze the game
            getTotalReward = function() error("getTotalReward on a contract not finished") end,
            getReimbursement = function() error("getReimbursement on a contract not finished") end,
        }, calls)
    end
    local function cut(litres)
        return function()
            calls.getMaxCutLiters = (calls.getMaxCutLiters or 0) + 1
            return litres
        end
    end
    g_missionManager = { missions = {
        -- every harvest offer says 0: the game sets it at the start
        harvest("m-offer", MissionStatus.CREATED, 0, cut(11451.96)),
        harvest("m-run", MissionStatus.RUNNING, 44000, function() error("not asked when the game has a number") end),
        harvest("m-none", MissionStatus.CREATED, 0, nil),
        harvest("m-zero", MissionStatus.CREATED, 0, cut(0)),
        harvest("m-throws", MissionStatus.CREATED, 0, function() error("no field") end),
        harvest("m-nil", MissionStatus.CREATED, nil, function() error("not asked without expectedLiters") end),
    } }
    local byId = {}
    for _, item in ipairs(collector.collect({}).items) do
        byId[item.id] = item
    end
    eq(byId["m-offer"].expectedLiters, 11452, "0 from the game: the litres worked out")
    eq(byId["m-run"].expectedLiters, 44000, "the game's own number first")
    eq(byId["m-none"].expectedLiters, nil, "no getMaxCutLiters: none, never 0")
    eq(byId["m-zero"].expectedLiters, nil, "0 both ways: none")
    eq(byId["m-throws"].expectedLiters, nil, "a call that throws: none, the contract still sent")
    eq(byId["m-nil"].expectedLiters, nil, "no expectedLiters (not a harvest): nothing asked")
    eq(calls.getMaxCutLiters, 2, "asked only where the game says 0")
    eq(calls.getFieldCompletion, nil, "never getFieldCompletion")
end)

test("contracts: a change to the game's list sends at once, completion waits (specs/0018)", function()
    local missions = contractsGame()
    load("src/collectors/Contracts.lua")
    local collector = Companion.Collectors.Contracts
    collector.reset()
    eq(collector.changed(), true, "before the first send: send")
    collector.collect({})
    -- the plough offer's shop file
    eq(collector.changed(), true)
    collector.collect({})
    eq(collector.changed(), false, "the same list: nothing to send")

    -- the missions throw on any write (fakeMission): the checks only read.
    -- completion moves every few seconds in the game: the 2 s send has it
    local running = missions[3]
    rawset(running, "completion", 0.9)
    eq(collector.changed(), false, "completion isn't a change")

    rawset(running, "status", MissionStatus.FINISHED)
    eq(collector.changed(), true, "a contract finished")
    collector.collect({})
    eq(collector.changed(), false, "sent")

    local offer = missions[1]
    rawset(offer, "farmId", 1)
    eq(collector.changed(), true, "an offer taken by a farm")
    rawset(offer, "status", MissionStatus.RUNNING)
    collector.collect({})
    eq(collector.changed(), false)

    missions[#missions + 1] = fakeMission({ type = { name = "plowMission" }, status = MissionStatus.CREATED,
        getUniqueId = function() return "m-new" end }, {})
    eq(collector.changed(), true, "a new offer")
    collector.collect({})
    eq(collector.changed(), false)

    table.remove(missions, 2)
    eq(collector.changed(), true, "one gone")
    collector.collect({})
    eq(collector.changed(), false)

    -- the same contracts in another order count as a change: one send too many, never one too few
    missions[1], missions[2] = missions[2], missions[1]
    eq(collector.changed(), true, "reordered")
    collector.collect({})
    eq(collector.changed(), false)

    -- missions kept as keys (Api.listOf's other shape)
    local keyed = {}
    for _, m in ipairs(missions) do
        keyed[m] = true
    end
    g_missionManager = { missions = keyed }
    collector.collect({})
    eq(collector.changed(), false, "keys work too")
    rawset(missions[1], "status", MissionStatus.DISMISSED)
    eq(collector.changed(), true, "handed in")
end)

-- specs/0019: accept, cancel, hand in -------------------------------------

-- a mission manager as MissionManager.lua has it (gameSource.zip), the
-- enums with the spike's values; each function records its calls and does
-- what the game did in the spike (2026-11-16). game.* steer it.
local function contractCommandsGame()
    MissionStatus = { CREATED = 11, PREPARING = 12, RUNNING = 13, FINISHED = 14, DISMISSED = 15 }
    MissionFinishState = { NONE = 1, SUCCESS = 21, FAILED = 22, TIMED_OUT = 23, CANCELED = 24 }
    MissionStartState = { OK = 1, LIMIT_REACHED = 2, ALREADY_STARTED = 3, NOT_AVAILABLE_ANYMORE = 4, NO_ACCESS = 5,
        CANNOT_BE_STARTED_NOW = 6, PENDING_MISSION = 7, NO_PERMISSION = 8 }
    local game = { server = true, calls = {}, startState = nil, changes = true, delay = 0, space = true }
    g_localPlayer = { farmId = 1, getCurrentVehicle = function() return nil end }
    g_currentMission = { getIsServer = function() return game.server end }
    local list = {}
    function game.mission(id, status, farmId, lease)
        local m = { status = MissionStatus[status], farmId = farmId, finishState = MissionFinishState.NONE }
        m.getUniqueId = function() return id end
        m.hasLeasableVehicles = function() return lease == true end
        m.isSpawnSpaceAvailable = function()
            game.calls[#game.calls + 1] = "isSpawnSpaceAvailable " .. id
            return game.space
        end
        m.getTotalReward = function() return 0 end
        list[#list + 1] = m
        return m
    end
    -- a change the game makes now, or game.delay frames later (game.later)
    local pending = {}
    local function change(fn)
        if not game.changes then
            return
        end
        if game.delay > 0 then
            pending[#pending + 1] = { frames = game.delay, fn = fn }
        else
            fn()
        end
    end
    function game.later()
        for i = #pending, 1, -1 do
            local p = pending[i]
            p.frames = p.frames - 1
            if p.frames <= 0 then
                table.remove(pending, i)
                p.fn()
            end
        end
    end
    local function record(text)
        game.calls[#game.calls + 1] = text
    end
    g_missionManager = {
        getMissions = function() return list end,
        getMissionByUniqueId = function(_, id)
            for _, m in ipairs(list) do
                if m.getUniqueId() == id then
                    return m
                end
            end
            return nil
        end,
        startMission = function(_, m, farmId, spawnVehicles)
            record(string.format("startMission %s %s %s", m.getUniqueId(), tostring(farmId), tostring(spawnVehicles)))
            if game.startState ~= nil then
                return MissionStartState[game.startState]
            end
            change(function()
                m.farmId = farmId
                m.status = spawnVehicles and MissionStatus.PREPARING or MissionStatus.RUNNING
            end)
            return MissionStartState.OK
        end,
        cancelMission = function(_, m)
            record("cancelMission " .. m.getUniqueId())
            if game.cancelAnswer ~= nil then
                return game.cancelAnswer
            end
            change(function()
                m.status, m.finishState = MissionStatus.FINISHED, MissionFinishState.CANCELED
            end)
            return true
        end,
        dismissMission = function(_, m)
            record("dismissMission " .. m.getUniqueId())
            change(function()
                m.status = MissionStatus.DISMISSED
                for i, other in ipairs(list) do
                    if other == m then
                        table.remove(list, i)
                    end
                end
            end)
            return true
        end,
    }
    -- the ack of one contract command and how many frames it took; the
    -- game's later changes happen between frames
    local dir = TMP_DIR .. "/ctcmd_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S19", function() end)
    local n = 0
    function game.run(action, contract, value)
        n = n + 1
        write(n, "S19", action, nil, value, nil, nil, nil, contract)
        for i = 1, 60 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack, i
            end
            game.later()
        end
        error(action .. ": no ack")
    end
    return game, list
end

local function contractGlobalsOff()
    MissionStatus, MissionFinishState, MissionStartState = nil, nil, nil
    g_missionManager, g_currentMission, g_localPlayer = nil, nil, nil
end

test("commands: contract.accept starts the contract for your farm, with lease or not, checked (specs/0019)", function()
    if TMP_DIR == nil then
        return
    end
    local game = contractCommandsGame()
    local leased = game.mission("mission00340f3982b386de3c3c23fb16536e09", "CREATED", nil, true)
    local own = game.mission("c-own", "CREATED", nil, true)

    local ack, frames = game.run("contract.accept", "mission00340f3982b386de3c3c23fb16536e09", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.checked, true, "checked by the game's list")
    eq(ack.via, "missionManager")
    eq(ack.action, "contract.accept")
    eq(frames, 1, "the same frame")
    eq(table.concat(game.calls, " | "), "isSpawnSpaceAvailable mission00340f3982b386de3c3c23fb16536e09 | "
        .. "startMission mission00340f3982b386de3c3c23fb16536e09 1 true", "room looked for, then the game's own start, with lease")
    eq(leased.status, MissionStatus.PREPARING)

    game.calls = {}
    ack = game.run("contract.accept", "c-own", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(table.concat(game.calls, " | "), "startMission c-own 1 false", "own machines: no room looked for, false")
    eq(own.status, MissionStatus.RUNNING)

    -- the game takes a few frames: ok the frame it reads as yours
    game.mission("c-slow", "CREATED", nil, false)
    game.delay = 3
    ack, frames = game.run("contract.accept", "c-slow", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(frames, 4)

    -- OK from the game, but the contract never reads as yours: failed
    game.mission("c-stuck", "CREATED", nil, false)
    game.delay, game.changes = 0, false
    ack, frames = game.run("contract.accept", "c-stuck", 0)
    eq(ack.ok, false)
    eq(ack.reason, "didn't change")
    eq(ack.checked, true)
    eq(frames, Companion.Commands.CONTRACT_WAIT_FRAMES + 1, "the same frame and 10 more")
    contractGlobalsOff()
end)

test("commands: contract.accept answers already, the game's refusals and what it checks first (specs/0019)", function()
    if TMP_DIR == nil then
        return
    end
    local game = contractCommandsGame()
    game.mission("c-mine", "RUNNING", 1, false)
    game.mission("c-prep", "PREPARING", 1, true)
    game.mission("c-offer", "CREATED", nil, true)
    game.mission("c-nolease", "CREATED", nil, false)

    local ack = game.run("contract.accept", "c-mine", 1)
    eq(ack.ok, true)
    eq(ack.already, true, "yours already: nothing runs")
    eq(game.run("contract.accept", "c-prep", 0).already, true, "preparing is yours too")
    eq(#game.calls, 0)

    -- each of the game's refusals, by its name
    for state, reason in pairs({ LIMIT_REACHED = "limit reached", PENDING_MISSION = "another one is preparing",
        NOT_AVAILABLE_ANYMORE = "not available any more", CANNOT_BE_STARTED_NOW = "can't be started now",
        ALREADY_STARTED = "already started", NO_ACCESS = "no access", NO_PERMISSION = "no permission" }) do
        game.startState = state
        ack = game.run("contract.accept", "c-offer", 0)
        eq(ack.ok, false, state)
        eq(ack.reason, reason, state)
    end
    game.startState = nil
    -- an answer the game's table doesn't name, or none, is no OK
    local start = g_missionManager.startMission
    g_missionManager.startMission = function() return 99 end
    eq(game.run("contract.accept", "c-offer", 0).reason, "refused", "an unknown state")
    g_missionManager.startMission = function() return nil end
    eq(game.run("contract.accept", "c-offer", 0).ok, false, "no state at all")
    g_missionManager.startMission = start

    -- no room at the shop for the leased machines: nothing started
    game.calls, game.space = {}, false
    ack = game.run("contract.accept", "c-offer", 1)
    eq(ack.ok, false)
    eq(ack.reason, "no room at the shop")
    eq(table.concat(game.calls, " | "), "isSpawnSpaceAvailable c-offer", "startMission isn't called")
    game.space = true
    -- with lease on a contract with no lease vehicles: refused, nothing started
    game.calls = {}
    eq(game.run("contract.accept", "c-nolease", 1).reason, "no lease vehicles")
    eq(#game.calls, 0)

    -- an id the game doesn't know, or one dismissed: not there
    eq(game.run("contract.accept", "c-gone", 0).reason, "not there any more")
    -- only an offer is started: another farm's, or yours finished, isn't
    game.mission("c-theirs", "RUNNING", 2, false)
    game.mission("c-done", "FINISHED", 1, false)
    game.calls = {}
    eq(game.run("contract.accept", "c-theirs", 0).reason, "not available any more", "another farm's")
    eq(game.run("contract.accept", "c-done", 0).reason, "not available any more", "yours, finished")
    eq(#game.calls, 0, "startMission isn't called for them")
    -- getMissionByUniqueId missing or wrong: the list is read instead
    g_missionManager.getMissionByUniqueId = nil
    eq(game.run("contract.accept", "c-mine", 1).already, true, "found in the list")
    g_missionManager.getMissionByUniqueId = function() return { getUniqueId = function() return "other" end } end
    eq(game.run("contract.accept", "c-mine", 1).already, true, "a wrong answer isn't taken")

    -- not the server: host only, nothing called
    game.server, game.calls = false, {}
    ack = game.run("contract.accept", "c-offer", 0)
    eq(ack.reason, "host only")
    eq(#game.calls, 0)
    g_currentMission.getIsServer = nil
    eq(game.run("contract.accept", "c-offer", 0).reason, "host only", "no getIsServer: not the server")
    g_currentMission.getIsServer = function() return game.server end
    game.server = true

    -- the values: 1 or 0, a contract's id of letters, digits, - and _
    eq(game.run("contract.accept", "c-offer", 2).reason, "value not allowed")
    eq(game.run("contract.accept", "c-offer").reason, "value not allowed", "no value")
    eq(game.run("contract.accept", nil, 1).reason, "value not allowed", "no contract")
    eq(game.run("contract.accept", "c offer", 1).reason, "value not allowed", "a space")
    eq(game.run("contract.accept", string.rep("a", 65), 1).reason, "value not allowed", "too long")
    eq(game.run("beacon.set", "c-offer", 1).reason, "value not allowed", "a contract on another action")
    eq(#game.calls, 0, "nothing called for any of these")
    contractGlobalsOff()
end)

test("commands: contract.cancel ends your contract as cancelled, checked (specs/0019)", function()
    if TMP_DIR == nil then
        return
    end
    local game = contractCommandsGame()
    local mine = game.mission("c-run", "RUNNING", 1, true)
    game.mission("c-done", "FINISHED", 1, false)
    game.mission("c-offer", "CREATED", nil, true)
    game.mission("c-theirs", "RUNNING", 2, false)

    local ack, frames = game.run("contract.cancel", "c-run")
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.checked, true)
    eq(ack.via, "missionManager")
    eq(frames, 1)
    eq(table.concat(game.calls, " | "), "cancelMission c-run", "called once")
    eq(mine.status, MissionStatus.FINISHED)

    game.calls = {}
    ack = game.run("contract.cancel", "c-done")
    eq(ack.already, true, "finished already")
    eq(game.run("contract.cancel", "c-offer").reason, "not yours", "an offer")
    eq(game.run("contract.cancel", "c-theirs").reason, "not yours", "another farm's")
    eq(game.run("contract.cancel", "c-gone").reason, "not there any more")
    eq(#game.calls, 0)

    game.mission("c-run2", "RUNNING", 1, false)
    game.cancelAnswer = false
    ack = game.run("contract.cancel", "c-run2")
    eq(ack.ok, false)
    eq(ack.reason, "refused", "the game said no")
    game.cancelAnswer = nil
    game.changes = false
    eq(game.run("contract.cancel", "c-run2").reason, "didn't change", "true, but never finished")
    game.changes = true

    game.server = false
    eq(game.run("contract.cancel", "c-run2").reason, "host only")
    game.server = true
    eq(game.run("contract.cancel", "c-run2", 1).reason, "value not allowed", "no value taken")
    contractGlobalsOff()
end)

test("commands: contract.handIn books a finished contract and removes it, checked (specs/0019)", function()
    if TMP_DIR == nil then
        return
    end
    local game, list = contractCommandsGame()
    game.mission("c-done", "FINISHED", 1, true)
    game.mission("c-run", "RUNNING", 1, false)
    game.mission("c-theirs", "FINISHED", 2, false)

    local ack, frames = game.run("contract.handIn", "c-done")
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.checked, true)
    eq(frames, 1)
    eq(table.concat(game.calls, " | "), "dismissMission c-done", "called once")
    eq(#list, 2, "gone from the game's list")

    game.calls = {}
    eq(game.run("contract.handIn", "c-done").already, true, "gone already")
    -- the list unreadable: not "already", nothing called
    local getMissions, byId = g_missionManager.getMissions, g_missionManager.getMissionByUniqueId
    g_missionManager.getMissions, g_missionManager.getMissionByUniqueId = nil, nil
    eq(game.run("contract.handIn", "c-done").reason, "not in this game", "no list: can't tell it's gone")
    g_missionManager.getMissions, g_missionManager.getMissionByUniqueId = getMissions, byId
    eq(game.run("contract.handIn", "c-run").reason, "not finished")
    eq(game.run("contract.handIn", "c-theirs").reason, "not yours")
    eq(#game.calls, 0)

    game.mission("c-done2", "FINISHED", 1, false)
    game.server = false
    eq(game.run("contract.handIn", "c-done2").reason, "host only")
    game.server = true
    game.delay = 2
    ack, frames = game.run("contract.handIn", "c-done2")
    eq(ack.ok, true, "ok once the id is gone")
    eq(frames, 3)
    game.delay = 0
    -- true, but still in the game's list: failed
    game.mission("c-done3", "FINISHED", 1, false)
    game.changes = false
    eq(game.run("contract.handIn", "c-done3").reason, "didn't change")
    contractGlobalsOff()
end)

test("commands: contract commands run on foot and in a vehicle; a missing game function fails, nothing breaks (specs/0019)", function()
    if TMP_DIR == nil then
        return
    end
    local game = contractCommandsGame()
    game.mission("c-a", "CREATED", nil, false)
    game.mission("c-b", "CREATED", nil, false)
    eq(game.run("contract.accept", "c-a", 0).ok, true, "on foot")
    local vehicle = {}
    g_localPlayer.getCurrentVehicle = function() return vehicle end
    eq(game.run("contract.accept", "c-b", 0).ok, true, "in a vehicle")

    game.mission("c-c", "CREATED", nil, false)
    local start = g_missionManager.startMission
    g_missionManager.startMission = nil
    eq(game.run("contract.accept", "c-c", 0).reason, "not in this game")
    g_missionManager.startMission = function() error("boom") end
    local ack = game.run("contract.accept", "c-c", 0)
    eq(ack.ok, false)
    eq(ack.reason, "failed in game", "an error in the game's function")
    g_missionManager.startMission = start
    g_missionManager.cancelMission = nil
    eq(game.run("contract.cancel", "c-a").reason, "not in this game")
    g_missionManager.dismissMission = nil
    game.mission("c-d", "FINISHED", 1, false)
    eq(game.run("contract.handIn", "c-d").reason, "not in this game")
    MissionStartState = nil
    eq(game.run("contract.accept", "c-c", 0).reason, "not in this game", "no MissionStartState: no way to read the answer")
    g_missionManager = nil
    eq(game.run("contract.accept", "c-c", 0).reason, "not in this game", "no mission manager")
    -- the queue goes on
    MissionStatus = nil
    eq(game.run("contract.handIn", "c-d").reason, "not in this game", "no statuses")
    contractGlobalsOff()
end)

test("whole mod streams every topic", function()
    if TMP_DIR == nil then
        print("skip whole-mod test (no TMP_DIR)")
        return
    end
    local player, vehicle, getListener = stubGame()
    load("src/collectors/Hello.lua")
    load("src/collectors/Env.lua")
    load("src/collectors/Player.lua")
    loadVehicles()
    load("src/collectors/Hotspots.lua")
    load("src/collectors/Farmlands.lua")
    load("src/collectors/FarmlandGrid.lua")
    load("src/collectors/CropTypes.lua")
    load("src/collectors/FieldOutlines.lua")
    load("src/collectors/Fields.lua")
    load("src/collectors/Cab.lua")
    load("src/collectors/Contracts.lua")
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    load("src/Companion.lua")
    local mod = getListener()
    assert(mod ~= nil, "registered as a mod event listener")

    local writeCommand = commandStubs(TMP_DIR .. "/FS25_Companion/cmd/")
    vehicle.spec_lights = { lightsTypesMask = 0, beaconLightsActive = false }
    -- the beacon's key, live (specs/0009: the key, no setter)
    bindInputs({ "TOGGLE_BEACON_LIGHTS" }, vehicle)
    g_inputBinding.actionEvents[g_inputBinding.nameActions.TOGGLE_BEACON_LIGHTS][1].callback = function()
        vehicle.spec_lights.beaconLightsActive = not vehicle.spec_lights.beaconLightsActive
    end

    mod:loadMap("map")
    mod:update(16)
    player.currentVehicle = vehicle
    -- long enough for the farmland grid (64 slices)
    for _ = 1, 80 do
        mod:update(16)
    end
    -- a dashboard command: its ack, then the new cab, in the same frame
    local session = readFile(TMP_DIR .. "/FS25_Companion/stream.ndjson"):match('"sessionId":"([^"]+)"')
    local before = #lines(readFile(TMP_DIR .. "/FS25_Companion/stream.ndjson"))
    writeCommand(1, session, "beacon.set", "b7", 1)
    mod:update(16)
    local frame = lines(readFile(TMP_DIR .. "/FS25_Companion/stream.ndjson"))
    assert(frame[before + 1]:find('"topic":"command_ack"', 1, true), "ack first: " .. tostring(frame[before + 1]))
    assert(frame[before + 1]:find('"data":{"action":"beacon.set","id":1,"ok":true,"ref":"b7","via":"TOGGLE_BEACON_LIGHTS"}', 1, true),
        frame[before + 1])
    assert(frame[before + 2]:find('"topic":"cab"', 1, true), "then the cab: " .. tostring(frame[before + 2]))
    assert(frame[before + 2]:find('"beacon":true', 1, true), "the beacon on in the cab")
    mod:update(16)
    local after = lines(readFile(TMP_DIR .. "/FS25_Companion/stream.ndjson"))
    for i = #frame + 1, #after do
        assert(not after[i]:find('"topic":"cab"', 1, true), "an unchanged cab isn't sent again")
    end
    mod:deleteMap()

    local ls = lines(readFile(TMP_DIR .. "/FS25_Companion/stream.ndjson"))
    assert(#ls > 5, "expected several lines, got " .. #ls)
    assert(ls[1]:find('"topic":"hello"', 1, true), "hello first: " .. ls[1])
    assert(ls[1]:find('"mapId":"FS25_Test.TestMap"', 1, true), ls[1])
    assert(ls[1]:find('"mapExtensionScaleFactor":0.5', 1, true), ls[1])
    assert(ls[1]:find('"gameDir":"C:/Games/FS25/"', 1, true), ls[1])
    -- actions 6: the command file names the dashboard's set actions (specs/0008),
    -- takes contract commands (specs/0019), steering.set (specs/0020) and the
    -- Steering Assist settings (specs/0022)
    assert(ls[1]:find('"commands":{"actions":6,"dir":"'  .. TMP_DIR .. '/FS25_Companion/cmd/","next":1}', 1, true),
        ls[1])
    local text = table.concat(ls, "\n")
    -- on foot: heading from the facing direction (east)
    assert(text:find('"heading":90,"inVehicle":false', 1, true), "on-foot player pose")
    -- in the vehicle: the vehicle's pose and forward vector (north)
    assert(text:find('"heading":0,"inVehicle":true,"vehicleId":7', 1, true), "in-vehicle player pose")
    assert(text:find('"controlledId":7', 1, true), "controlled vehicle")
    assert(text:find('"name":"Plow 3000"', 1, true), "implements")
    assert(text:find('"brand":"New Holland","category":"TRACTORSM","categoryTitle":"Tractors M"', 1, true),
        "brand and shop category")
    assert(text:find('"category":"PLOWS","depth":1', 1, true), "implement's category, no title")
    assert(not text:find('"brand":"None"', 1, true), "no brand for NONE")
    assert(text:find('"typeName":"plow"', 1, true), "implement's type")
    assert(text:find('"operatingHours":2', 1, true), "hours")
    assert(text:find('"gear":"3","gearAutomatic":false,"gearGroup":"B"', 1, true), "gear as the speedometer shows it")
    assert(text:find('"fuel":150.6,"fuelCapacity":300,"fuelType":"diesel"', 1, true), "fuel from the fill unit")
    assert(text:find('"wear":0.1', 1, true), "wear from getDamageAmount")
    assert(text:find('"engineOn":true', 1, true), "engine from getIsMotorStarted, not the spec's fields")
    assert(text:find('"month":8', 1, true), "period 6 is August")
    -- T6
    assert(text:find('"def":40,"defCapacity":50', 1, true), "DEF from its consumer unit")
    assert(text:find('"fuelUsage":12.3', 1, true), "fuel usage")
    assert(text:find('"cruise":{"maxSpeed":40,"speed":15,"state":"on"}', 1, true), "cruise control")
    assert(text:find('"fills":[{"capacity":8000,"fillTitle":"Wheat","fillType":"wheat","level":4000.4,"unit":1}]',
        1, true), "the vehicle's own fill unit, no fuel or DEF")
    assert(text:find('"fills":[{"capacity":1000,"fillTitle":"Seeds","fillType":"seeds","level":250,"unit":1}]',
        1, true), "the implement's fill unit")
    assert(text:find('"hitch":0.75', 1, true), "hitch position")
    assert(text:find('"pto":true', 1, true), "PTO")
    assert(text:find('"ai":{"description":"Field 1","helper":"Anna","job":"Field work"}', 1, true), "AI job")
    assert(text:find('"units":{"currency":"£","fahrenheit":false,"miles":true}', 1, true), "unit settings")
    -- a broken weather call drops only that value
    assert(text:find('"tempMax":21', 1, true), "env survives a failing weather call")
    assert(text:find('"money":{"1":123457}', 1, true), "money per farm")
    -- every vehicle, detail only for the controlled one
    assert(text:find('"id":9,"isAI":false,"motorized":false,"name":"Farmtech EDK 650"', 1, true),
        "parked trailer")
    assert(text:find('"attached":true,"farmId":1,"heading":0,"id":8', 1, true), "hitched bucket")
    assert(text:find('"name":"Carrefour"', 1, true), "hotspots")
    assert(text:find('"topic":"farmlands"', 1, true), "farmlands")
    local gridLines = 0
    for _, line in ipairs(ls) do
        if line:find('"topic":"farmland_grid"', 1, true) then
            gridLines = gridLines + 1
            assert(line:find('"runs":[1,256,0,256,1,256', 1, true), "grid runs: " .. line:sub(1, 120))
        end
    end
    eq(gridLines, 1, "grid sent once")
    assert(text:find('"topic":"crop_types"', 1, true), "crop types")
    assert(text:find('"fields":[{"id":1,"points":[10,-20,10,-20,10,-20]}]', 1, true), "field outlines")
    assert(text:find('"fields":[{"areaHa":2.5,"farmlandId":1,"fruitTypeIndex":1,"groundType":6,'
        .. '"growthState":3,"id":1,"x":-50,"z":20}]', 1, true), "field state")
    local once = { crop_types = 0, field_outlines = 0 }
    for _, line in ipairs(ls) do
        for topic in pairs(once) do
            if line:find('"topic":"' .. topic .. '"', 1, true) then
                once[topic] = once[topic] + 1
            end
        end
    end
    eq(once.crop_types, 1, "crop types sent once")
    eq(once.field_outlines, 1, "field outlines sent once")
    for i, line in ipairs(ls) do
        assert(line:find('"seq":' .. i .. ',', 1, true), "contiguous seq at line " .. i)
    end
end)

test("whole mod: a contract command's answer comes with the contracts topic, the same frame (specs/0019); a change in the game too (specs/0018)", function()
    if TMP_DIR == nil then
        return
    end
    local player, _, getListener = stubGame()
    load("src/collectors/Hello.lua")
    load("src/collectors/Cab.lua")
    load("src/collectors/Contracts.lua")
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    load("src/Companion.lua")
    local mod = getListener()
    local stream = TMP_DIR .. "/FS25_Companion/stream.ndjson"
    local writeCommand = commandStubs(TMP_DIR .. "/FS25_Companion/cmd/")
    MissionStatus = { CREATED = 11, PREPARING = 12, RUNNING = 13, FINISHED = 14, DISMISSED = 15 }
    MissionFinishState = { NONE = 1, SUCCESS = 21, FAILED = 22, TIMED_OUT = 23, CANCELED = 24 }
    MissionStartState = { OK = 1 }
    local offer = { status = MissionStatus.CREATED, finishState = MissionFinishState.NONE,
        getUniqueId = function() return "c-1" end, hasLeasableVehicles = function() return false end }
    g_missionManager = {
        getMissions = function() return { offer } end,
        startMission = function(_, m, farmId)
            m.status, m.farmId = MissionStatus.RUNNING, farmId
            return MissionStartState.OK
        end,
    }
    g_currentMission.getIsServer = function() return true end
    mod:loadMap("map")
    for _ = 1, 3 do
        mod:update(16)
    end
    local session = readFile(stream):match('"sessionId":"([^"]+)"')
    local before = #lines(readFile(stream))
    writeCommand(1, session, "contract.accept", "k1", 0, nil, nil, nil, "c-1")
    mod:update(16)
    local frame = lines(readFile(stream))
    assert(frame[before + 1]:find('"topic":"command_ack"', 1, true), "ack first: " .. tostring(frame[before + 1]))
    assert(frame[before + 1]:find('"ok":true', 1, true), frame[before + 1])
    local contracts = nil
    for i = before + 2, #frame do
        if frame[i]:find('"topic":"contracts"', 1, true) then
            contracts = frame[i]
        end
    end
    assert(contracts ~= nil, "the contracts topic in the ack's frame")
    assert(contracts:find('"id":"c-1","leased":false,"mine":true,"status":"running"', 1, true), contracts)
    -- a command that isn't a contract's sends no contracts topic with it
    before = #frame
    writeCommand(2, session, "beacon.set", "b2", 1)
    mod:update(16)
    frame = lines(readFile(stream))
    assert(frame[before + 1]:find('"topic":"command_ack"', 1, true), "the beacon's ack")
    for i = before + 1, #frame do
        assert(not frame[i]:find('"topic":"contracts"', 1, true), "no contracts with a beacon's ack")
    end
    -- specs/0018, mod 0.20.1: a change in the game itself goes out that
    -- frame, and quiet frames send nothing until the 2 s beat
    local function contractsIn(from)
        local all, n = lines(readFile(stream)), 0
        for i = from + 1, #all do
            if all[i]:find('"topic":"contracts"', 1, true) then
                n = n + 1
            end
        end
        return n, #all
    end
    local sent
    sent, before = contractsIn(#lines(readFile(stream)))
    offer.status = MissionStatus.FINISHED
    mod:update(16)
    sent, before = contractsIn(before)
    eq(sent, 1, "finished in the game: sent that frame")
    for _ = 1, 30 do
        mod:update(16)
    end
    eq(contractsIn(before), 0, "no change: no send for half a second")
    mod:deleteMap()
    MissionStatus, MissionFinishState, MissionStartState, g_missionManager = nil, nil, nil, nil
    player.currentVehicle = nil
end)

-- specs/0004: an ack written in the frame that rotates is sent again in the
-- new file, after hello and the resend topics (code review F1)
test("acks survive a rotation", function()
    if TMP_DIR == nil then
        print("skip rotation test (no TMP_DIR)")
        return
    end
    local player, vehicle, getListener = stubGame()
    load("src/collectors/Hello.lua")
    load("src/collectors/Cab.lua")
    load("src/collectors/Contracts.lua")
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    load("src/Companion.lua")
    local mod = getListener()
    local stream = TMP_DIR .. "/FS25_Companion/stream.ndjson"
    local writeCommand = commandStubs(TMP_DIR .. "/FS25_Companion/cmd/")
    vehicle.spec_lights = { lightsTypesMask = 0, beaconLightsActive = false }
    -- the beacon's key, live (specs/0009: the key, no setter)
    bindInputs({ "TOGGLE_BEACON_LIGHTS" }, vehicle)
    g_inputBinding.actionEvents[g_inputBinding.nameActions.TOGGLE_BEACON_LIGHTS][1].callback = function()
        vehicle.spec_lights.beaconLightsActive = not vehicle.spec_lights.beaconLightsActive
    end
    local realNew, transport = Companion.Transport.new, nil
    Companion.Transport.new = function(...)
        transport = realNew(...)
        return transport
    end
    mod:loadMap("map")
    Companion.Transport.new = realNew
    player.currentVehicle = vehicle
    for _ = 1, 5 do
        mod:update(16)
    end
    local session = readFile(stream):match('"sessionId":"([^"]+)"')
    local function rotateNextFrame()
        transport.maxBytes = transport.bytes + 1
    end
    local function acksIn(ls)
        local ids = {}
        for _, line in ipairs(ls) do
            if line:find('"topic":"command_ack"', 1, true) then
                ids[#ids + 1] = line:match('"id":(%d+)')
            end
        end
        return table.concat(ids, ",")
    end

    -- the command runs in the frame that crosses maxBytes
    writeCommand(1, session, "beacon.set", "b7", 1)
    rotateNextFrame()
    mod:update(16)
    transport.maxBytes = Companion.Transport.DEFAULT_MAX_BYTES
    eq(transport.rotations, 1, "rotated")
    local ls = lines(readFile(stream))
    assert(ls[1]:find('"topic":"hello"', 1, true), "hello first: " .. tostring(ls[1]))
    assert(ls[1]:find('"next":2', 1, true), "the mod read 1: " .. ls[1])
    -- then the resend topics (the cab among them), then the ack again
    assert(ls[#ls]:find('"data":{"action":"beacon.set","id":1,"ok":true,"ref":"b7","via":"TOGGLE_BEACON_LIGHTS"}', 1, true),
        "the ack last: " .. tostring(ls[#ls]))
    eq(acksIn(ls), "1")
    assert(table.concat(ls, "\n"):find('"topic":"cab"', 1, true), "the cab resent")
    eq(vehicle.spec_lights.beaconLightsActive, true, "the beacon went on")
    mod:update(16)
    eq(vehicle.spec_lights.beaconLightsActive, true, "once: not toggled back")

    -- at most 16, the newest
    for id = 2, 18 do
        writeCommand(id, session, "beacon.set", "r" .. id, id % 2)
        mod:update(16)
    end
    rotateNextFrame()
    mod:update(16)
    eq(acksIn(lines(readFile(stream))), "3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18", "the last 16, oldest first")

    -- older than 5 s of game time: not again
    g_time = g_time + 5001
    writeCommand(19, session, "beacon.set", "r19", 1)
    rotateNextFrame()
    mod:update(16)
    eq(transport.rotations, 3)
    eq(acksIn(lines(readFile(stream))), "19", "only this frame's: the old ones aren't replayed")
    mod:deleteMap()
end)

-- Steering Assist (specs/0020) ------------------------------------------------
-- The mode, the steering and whether the game would take the steering key,
-- from spike 0.0.15's dumps (mod/tests/fixtures/spike0020/: the Mach 4R in
-- AI worker mode, Steering Assist off the field, ready and steering; the
-- Arocs truck). The vehicle's own TOGGLE_AI_STEERING is registered with
-- SpikeRigs.register, so the cab's read and the press reach the same event.

local STEER = MOD_ROOT .. "tests/fixtures/spike0020/"

-- the controlled vehicle as the dump read it, its keys registered; a press
-- of the steering key toggles steeringEnabled unless `stuck`
local function steeringVehicle(name)
    local dump = SpikeRigs.decode(SpikeRigs.readFile(STEER .. name .. ".json"))
    local s = dump.parts.rig[1].steering
    AIModeSelection = { MODE = { WORKER = s.modes.WORKER, STEERING_ASSIST = s.modes.STEERING_ASSIST } }
    local b = SpikeRigs.binding()
    local vehicle = {
        id = 3,
        spec_aiModeSelection = { currentMode = s.currentMode },
        spec_aiAutomaticSteering = { steeringEnabled = s.steeringEnabled,
            steeringFieldCourse = s.hasCourse and { currentSegmentIndex = 17 } or nil },
        getIsAIActive = function() return false end,
        getAttachedImplements = function() return {} end,
    }
    vehicle.onKey = function(action)
        if action == "TOGGLE_AI_STEERING" and not vehicle.stuck then
            local spec = vehicle.spec_aiAutomaticSteering
            spec.steeringEnabled = not spec.steeringEnabled
        end
    end
    SpikeRigs.register(vehicle, "spec_aiAutomaticSteering", { action = "TOGGLE_AI_STEERING", active = s.steeringKey.active })
    SpikeRigs.register(vehicle, "spec_aiModeSelection", { action = "TOGGLE_AI", active = true })
    local player = { vehicle = vehicle }
    player.getCurrentVehicle = function(self) return self.vehicle end
    g_localPlayer = player
    return vehicle, b
end

local function steeringOff()
    AIModeSelection, g_inputBinding, g_localPlayer = nil, nil, nil
end

test("cab: steering from the spike's rigs: the mode, off, ready, steering, canSteer (specs/0020)", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    local want = {
        worker = { "worker", "off", false },
        off = { "steeringAssist", "off", false },
        ready = { "steeringAssist", "ready", true },
        steering = { "steeringAssist", "steering", true },
        -- a truck carries both parts, in AI worker mode (spike 0.0.15)
        noassist = { "worker", "off", false },
    }
    for _, name in ipairs({ "worker", "off", "ready", "steering", "noassist" }) do
        Cab.reset()
        steeringVehicle(name)
        local cab = Cab.collect({})
        local w = want[name]
        eq(cab.steering ~= nil, true, name .. ": steering sent")
        eq(cab.steering.mode, w[1], name .. " mode")
        eq(cab.steering.state, w[2], name .. " state")
        eq(cab.steering.canSteer, w[3], name .. " canSteer")
    end
    steeringOff()
end)

test("cab: steering canSteer false with no event, absent without a part or a known mode, a raising read drops only it (specs/0020)", function()
    load("src/collectors/Cab.lua")
    local Cab = Companion.Collectors.Cab
    local VS = Companion.VehicleState
    -- no steering key registered: canSteer false, steering still sent
    local vehicle = steeringVehicle("ready")
    SpikeRigs.unregister(vehicle)
    local s = VS.steering(vehicle)
    eq(s.canSteer, false, "no event: false")
    eq(s.state, "ready", "still sent")
    -- the key inactive
    vehicle = steeringVehicle("ready")
    for _, e in pairs(g_inputBinding.events) do e.isActive = false end
    eq(VS.steering(vehicle).canSteer, false, "inactive event: false")
    -- either part missing: absent
    vehicle = steeringVehicle("ready")
    vehicle.spec_aiAutomaticSteering = nil
    eq(VS.steering(vehicle), nil, "no spec_aiAutomaticSteering")
    vehicle = steeringVehicle("ready")
    vehicle.spec_aiModeSelection = nil
    eq(VS.steering(vehicle), nil, "no spec_aiModeSelection")
    -- a mode that matches neither name
    vehicle = steeringVehicle("ready")
    vehicle.spec_aiModeSelection.currentMode = 7
    eq(VS.steering(vehicle), nil, "an unknown mode")
    AIModeSelection = nil
    eq(VS.steering(vehicle), nil, "no AIModeSelection")
    -- a read that raises: the cab goes out without steering
    Cab.reset()
    vehicle = steeringVehicle("ready")
    vehicle.spec_aiModeSelection = setmetatable({}, { __index = function(_, k)
        if k == "currentMode" then
            error("boom")
        end
    end })
    local cab = Cab.collect({})
    eq(cab.inVehicle, true, "the cab still goes out")
    eq(cab.steering, nil, "only steering dropped")
    steeringOff()
end)

-- the commands over a vehicle from the dumps: the ack and the frames it took
local function steeringCommands(name)
    local dir = TMP_DIR .. "/steercmd_" .. name .. "_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S20", function() end)
    local vehicle, b = steeringVehicle(name)
    local n = 0
    local function run(action, value)
        n = n + 1
        write(n, "S20", action, nil, value)
        for i = 1, 300 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack, i
            end
        end
        error(action .. ": no ack")
    end
    local function pressed(action)
        local count = 0
        for _, p in ipairs(b.pressed) do
            if p.action == action then
                count = count + 1
            end
        end
        return count
    end
    return run, vehicle, pressed, commands
end

test("commands: steering.set presses the vehicle's steering key once and waits for the change (specs/0020)", function()
    if TMP_DIR == nil then
        return
    end
    local run, vehicle, pressed = steeringCommands("ready")
    local ack, frames = run("steering.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.via, "TOGGLE_AI_STEERING")
    eq(ack.checked, true)
    eq(frames, 1, "the press's frame: the mock steers at once")
    eq(pressed("TOGGLE_AI_STEERING"), 1, "pressed once")
    eq(vehicle.spec_aiAutomaticSteering.steeringEnabled, true)
    -- already steering: nothing pressed
    ack = run("steering.set", 1)
    eq(ack.ok, true)
    eq(ack.already, true)
    eq(pressed("TOGGLE_AI_STEERING"), 1, "not pressed again")
    -- off again
    ack = run("steering.set", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(pressed("TOGGLE_AI_STEERING"), 2)
    eq(vehicle.spec_aiAutomaticSteering.steeringEnabled, false)
    -- the game takes a few frames: steering reads true on the fourth read
    -- after the press
    local game = vehicle.onKey
    local poll = vehicle.spec_aiAutomaticSteering
    local late
    poll.steeringEnabled = nil
    setmetatable(poll, { __index = function(_, k)
        if k ~= "steeringEnabled" then
            return nil
        end
        if late == nil then
            return false
        end
        if late > 0 then
            late = late - 1
            return false
        end
        return true
    end })
    vehicle.onKey = function() late = 3 end
    ack, frames = run("steering.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(frames, 4, "ok the frame it reads steering")
    -- the key pressed, steering never changes: didn't change after the wait
    setmetatable(poll, nil)
    poll.steeringEnabled = false
    vehicle.onKey = function() end
    ack, frames = run("steering.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "didn't change")
    eq(ack.checked, true)
    eq(ack.via, "TOGGLE_AI_STEERING")
    eq(frames, Companion.Commands.STEERING_WAIT_FRAMES + 1, "the press's frame and 10 more")
    vehicle.onKey = game
    steeringOff()
end)

test("commands: steering.set refused in AI worker mode and without Steering Assist; no live key: not available now (specs/0020)", function()
    if TMP_DIR == nil then
        return
    end
    -- no course under you: the key's event is inactive
    local run, vehicle, pressed = steeringCommands("off")
    local ack = run("steering.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "not available now")
    eq(pressed("TOGGLE_AI_STEERING"), 0, "nothing pressed")
    eq(vehicle.spec_aiAutomaticSteering.steeringEnabled, false)
    -- AI worker mode: refused before the reading, nothing pressed
    run, vehicle, pressed = steeringCommands("worker")
    ack = run("steering.set", 0)
    eq(ack.ok, false)
    eq(ack.reason, "not in Steering Assist mode", "refused before the reading (it would be already)")
    eq(pressed("TOGGLE_AI_STEERING"), 0)
    -- no Steering Assist at all
    run, vehicle, pressed = steeringCommands("ready")
    vehicle.spec_aiAutomaticSteering = nil
    ack = run("steering.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "no Steering Assist")
    eq(pressed("TOGGLE_AI_STEERING"), 0)
    -- canSteer true: the press finds the event the cab read
    run, vehicle, pressed = steeringCommands("ready")
    eq(Companion.VehicleState.steering(vehicle).canSteer, true)
    eq(run("steering.set", 1).ok, true)
    eq(pressed("TOGGLE_AI_STEERING"), 1)
    steeringOff()
end)

test("commands: ai.set refused in Steering Assist mode, as today in AI worker mode (specs/0020)", function()
    if TMP_DIR == nil then
        return
    end
    local run, _, pressed = steeringCommands("steering")
    local ack = run("ai.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "in Steering Assist mode")
    eq(pressed("TOGGLE_AI"), 0, "nothing pressed")
    run, _, pressed = steeringCommands("worker")
    ack = run("ai.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.via, "TOGGLE_AI")
    eq(pressed("TOGGLE_AI"), 1, "AI worker mode: TOGGLE_AI as today")
    steeringOff()
end)

-- specs/0021: the GPS screen's course ----------------------------------------
-- from spike 0.0.16 and 0.0.17's dumps (mod/tests/fixtures/spike0021/: Solek
-- field 7, one headland; fresh, nothing done; reload, the round and lanes 10
-- and 9 done; skip1, lane 8 skipped by hand and lane 7 done). The dump holds
-- the segment you're on's points once, under currentSegment.positions.

local COURSE = MOD_ROOT .. "tests/fixtures/spike0021/"

-- {x, z} pairs as the game keeps them
local function xzList(items)
    local out = {}
    for k, xz in ipairs(items) do
        out[k] = { xz[1], xz[2] }
    end
    return out
end

-- the course table as the game holds it, rebuilt from a csCourse dump
local function courseFromDump(name)
    local dump = SpikeRigs.decode(SpikeRigs.readFile(COURSE .. name .. ".json")).course
    local c = dump.courses.steeringFieldCourse
    local current = c.lists["currentSegment.positions"].items
    local segments = {}
    for i, it in ipairs(c.lists["fieldCourse.segments"].items) do
        local pos = type(it.positions) == "table" and it.positions or current
        segments[i] = { segmentId = it.segmentId, index = it.index, isHeadlandSegment = it.isHeadlandSegment,
            isIslandSegment = it.isIslandSegment, headlandIndex = it.headlandIndex,
            offsetLineIndex = it.offsetLineIndex, lineGroupIndex = it.lineGroupIndex, length = it.length,
            positions = xzList(pos) }
    end
    -- 0.0.16 showed six of the flags: the rest were false on a fresh course
    local states, sample = {}, c.shape.fields.segmentStates.sample
    for i = 1, #segments do
        states[i] = sample[i] == true
    end
    local boundary = xzList(c.lists["fieldCourse.courseField.fieldRootBoundary.boundaryLine"].items)
    local settings = { implementWidth = 6, numHeadlands = 1 }
    local course = {
        currentSegmentIndex = c.plain.currentSegmentIndex, currentSegmentIsLeft = c.plain.currentSegmentIsLeft,
        segmentStates = states, segmentStatesDirty = false, segments = segments, fieldCourseSettings = settings,
        rootBoundaryLine = boundary,
        fieldCourse = { segments = segments, fieldCourseSettings = settings, numHeadlands = 1,
            courseField = { boundaryPositions = boundary, fieldCourseSettings = settings } },
    }
    course.currentSegment = segments[course.currentSegmentIndex]
    return course
end

-- the steering rig of spec 0020's dumps with this course on the field
local function courseVehicle(name)
    local vehicle = steeringVehicle("steering")
    vehicle.spec_aiAutomaticSteering.steeringFieldCourse = courseFromDump(name)
    vehicle.spec_aiAutomaticSteering.lastIsOnField = true
    return vehicle
end

local function list(t)
    return table.concat(t or {}, " ")
end

test("steering course: the dump's course as the topic, sent once per course and on a change (specs/0021)", function()
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    load("src/collectors/Cab.lua")
    local SC = Companion.Collectors.SteeringCourse
    eq(SC.topic, "steering_course")
    eq(SC.resend, true, "resent after a rotation")
    SC.reset()
    local vehicle = courseVehicle("skip1")
    local data = SC.collect({})
    eq(data ~= nil, true, "sent")
    eq(data.width, 6, "the course's implementWidth")
    eq(#data.boundary, 18, "nine points, flat")
    eq(data.boundary[1], -564.2, "0.1 m")
    eq(#data.segments, 14, "every segment")
    local lane1, round = data.segments[1], data.segments[11]
    eq(lane1.i, 1)
    eq(lane1.lane, 1, "a lane's number")
    eq(lane1.round, nil)
    eq(#lane1.pts, 6, "three points, flat")
    eq(lane1.pts[1], -793.0)
    eq(lane1.pts[6], -606.0)
    eq(round.i, 11)
    eq(round.round, 1, "a headland piece's round")
    eq(round.lane, nil)
    eq(#data.segments[7].pts, 6, "the segment you're on keeps its points")
    eq(list(data.done), "7 9 10 11 12 13 14", "the flags set, ascending")
    eq(data.current.i, 7)
    eq(data.current.left, true)
    eq(type(data.key), "number")
    -- the cab names the same key, and the game's onField
    Companion.Collectors.Cab.reset()
    local cab = Companion.Collectors.Cab.collect({})
    eq(cab.steering.courseKey, data.key, "cab.steering.courseKey")
    eq(cab.steering.onField, true, "cab.steering.onField")
    -- nothing changed: nothing sent
    eq(SC.collect({}), nil, "unchanged")
    -- a lane goes done: sent again, same key
    local course = vehicle.spec_aiAutomaticSteering.steeringFieldCourse
    course.segmentStates[8] = true
    local again = SC.collect({})
    eq(list(again.done), "7 8 9 10 11 12 13 14", "a flag set")
    eq(again.key, data.key, "the same course")
    -- the lane under you changes: sent again
    course.currentSegmentIndex, course.currentSegmentIsLeft, course.currentSegment = 6, false, course.segments[6]
    local moved = SC.collect({})
    eq(moved.current.i, 6)
    eq(moved.current.left, false)
    -- no lane under you: current left out
    course.currentSegment = nil
    local none = SC.collect({})
    eq(none ~= nil and none.current, nil, "no currentSegment: no current")
    -- a new course table: a new key
    vehicle.spec_aiAutomaticSteering.steeringFieldCourse = courseFromDump("fresh")
    local fresh = SC.collect({})
    eq(fresh.key ~= data.key, true, "a new key")
    eq(list(fresh.done), "", "nothing done on the fresh course")
    eq(fresh.current.i, 11, "on the round")
    steeringOff()
end)

test("steering course: nothing without a course, on foot, or for a course the mod can't read whole (specs/0021)", function()
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    local SC = Companion.Collectors.SteeringCourse
    SC.reset()
    local vehicle = courseVehicle("reload")
    local first = SC.collect({})
    eq(list(first.done), "9 10 11 12 13 14", "the reload's done lanes")
    -- the course goes: nothing; it comes back: sent again, its key kept
    local course = vehicle.spec_aiAutomaticSteering.steeringFieldCourse
    vehicle.spec_aiAutomaticSteering.steeringFieldCourse = nil
    eq(SC.collect({}), nil, "no course")
    vehicle.spec_aiAutomaticSteering.steeringFieldCourse = course
    local back = SC.collect({})
    eq(back ~= nil, true, "sent again")
    eq(back.key, first.key, "the same table, the same key")
    -- a segment without its points: nothing, not half a course
    SC.reset()
    course.segments[3].positions = nil
    eq(SC.collect({}), nil, "a segment without points")
    course.segments[3].positions = {}
    eq(SC.collect({}), nil, "a segment with no points")
    -- whole again (the game finished it): read again and sent
    course.segments[3].positions = { { -794.4, -642.7 }, { -581.5, -595.6 } }
    eq(SC.collect({}) ~= nil, true, "read again once whole")
    -- no Steering Assist part, then on foot
    vehicle.spec_aiAutomaticSteering = nil
    eq(SC.collect({}), nil, "no part")
    g_localPlayer = { getCurrentVehicle = function() return nil end }
    eq(SC.collect({}), nil, "on foot")
    steeringOff()
end)

test("steering course: 100 lanes of three points stay under 12 KB (specs/0021)", function()
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    local SC = Companion.Collectors.SteeringCourse
    SC.reset()
    local vehicle = courseVehicle("fresh")
    local course = vehicle.spec_aiAutomaticSteering.steeringFieldCourse
    local segments, states = {}, {}
    for i = 1, 100 do
        local z = -1654.55 + i * 6
        segments[i] = { segmentId = i, isHeadlandSegment = false, offsetLineIndex = i, lineGroupIndex = 1,
            positions = { { -1793.04, z }, { -1785.11, z + 1.2 }, { -1573.06, z + 47.4 } } }
        states[i] = i % 2 == 0
    end
    course.segments, course.fieldCourse.segments, course.segmentStates = segments, segments, states
    course.currentSegmentIndex, course.currentSegment = 51, segments[51]
    local data = SC.collect({})
    local size = #Companion.Json.encode(data)
    eq(#data.segments, 100)
    eq(size < 12000, true, "size " .. size)
    steeringOff()
end)

-- Steering Assist settings (specs/0022) ----------------------------------------
-- The dialog's settings as spikes 0.0.18 to 0.0.21 read them
-- (mod/tests/fixtures/spike0022/): userSettings' entries per mode, the
-- course settings, the game settings for Show lines and Cruise. The fake
-- game below does what the spikes saw the game do: userSettings:apply
-- writes a mode's entries onto a clone (tenths to metres, degrees to
-- radians, Automatic -57.2958 to -1), aiModeSettingsChanged stores the clone
-- and sets the mode and drops the course, holding H's two calls make the
-- settings on Auto, the builder answers later.

local S22 = MOD_ROOT .. "tests/fixtures/spike0022/"

local function spike22(name)
    return SpikeRigs.decode(SpikeRigs.readFile(S22 .. name .. ".json"))
end

local function copyTable(t)
    if type(t) ~= "table" then
        return t
    end
    local out = {}
    for k, v in pairs(t) do
        out[k] = copyTable(v)
    end
    return out
end

-- a course settings object as the game's: plain fields and clone()
local Settings22 = {}
Settings22.__index = Settings22
function Settings22:clone()
    local c = setmetatable({}, Settings22)
    for k, v in pairs(self) do
        c[k] = v
    end
    game22.calls[#game22.calls + 1] = "clone"
    return c
end

-- the dialog's settings: its two lists of entries, and apply as the game's
local UserSettings22 = {}
UserSettings22.__index = UserSettings22
function UserSettings22:apply(s, mode)
    game22.calls[#game22.calls + 1] = "apply " .. tostring(mode)
    if game22.applyFails then
        error("apply failed")
    end
    for _, e in ipairs(self.settings[mode]) do
        local id, v = e.setting.identifier, e.value
        if id == "implementWidth" then
            s.implementWidth = v / 10
        elseif id == "workDirection" then
            s.workDirection = v < 0 and -1 or math.rad(v)
        elseif id == "numHeadlands" or id == "sideOffset" then
            s[id] = v
        end
    end
end

-- the controlled tractor in Steering Assist mode on a field, the dialog's
-- settings from a dump (`entries`: a settings-*.json), its course built
function steering22(entries, more)
    more = more or {}
    game22 = { calls = {}, built = {} }
    AIModeSelection = { MODE = { WORKER = 1, STEERING_ASSIST = 2 } }
    GameSettings = { SETTING = { STEERING_ASSIST_LINES = "steeringAssistLines",
        STEERING_ASSIST_CRUISE_CONTROL = "steeringAssistCruiseControl" } }
    g_gameSettings = { steeringAssistLines = true, steeringAssistCruiseControl = true }
    function g_gameSettings:setValue(id, v, save)
        game22.calls[#game22.calls + 1] = "setValue " .. id .. " " .. tostring(v) .. " " .. tostring(save)
        self[id] = v
    end
    local dump = spike22(entries or "settings-load").settings
    local lists = copyTable(dump.userSettings.settings)
    local settings = setmetatable(copyTable(dump.modeSelection.fieldCourseSettings), Settings22)
    local course = { currentSegmentIndex = 2, fieldCourseSettings = { implementWidth = 5, numHeadlands = 2,
        workDirection = -1, sideOffset = 0 } }
    local vehicle = {
        id = 3, rootNode = 7, size = { length = 4.9, lengthOffset = 0.16 },
        spec_aiModeSelection = { currentMode = more.mode or 2, fieldCourseSettings = settings,
            userSettings = setmetatable({ settings = lists }, UserSettings22) },
        spec_aiAutomaticSteering = { steeringEnabled = more.steering == true, lastIsOnField = more.offField ~= true,
            fieldCourseDetectionInProgress = false, steeringFieldCourse = course },
        getIsAIActive = function() return more.aiActive == true end,
        getAttachedImplements = function() return {} end,
    }
    function vehicle:getIsAutomaticSteeringAllowed()
        game22.calls[#game22.calls + 1] = "allowed"
        return more.canAssist ~= false
    end
    function vehicle:aiModeSettingsChanged(mode, s)
        game22.calls[#game22.calls + 1] = "aiModeSettingsChanged " .. tostring(mode)
        if game22.commitFails then
            error("commit failed")
        end
        self.spec_aiModeSelection.fieldCourseSettings = s
        self.spec_aiModeSelection.currentMode = mode
        self.spec_aiAutomaticSteering.steeringFieldCourse = nil
    end
    function vehicle:getRootVehicle() return self end
    -- holding H's two calls (AIModeSelection.lua:231-243)
    FieldCourseSettings = { generate = function(root)
        game22.calls[#game22.calls + 1] = "generate"
        return setmetatable({ implementWidth = 5, numHeadlands = 2, workDirection = -1, sideOffset = 0 }, Settings22), {}
    end }
    AIUserSettings = { new = function(s)
        game22.calls[#game22.calls + 1] = "AIUserSettings.new"
        -- on Auto, as spike 0.0.21's csInit made them
        return setmetatable({ settings = copyTable(spike22("settings-init").settings.userSettings.settings) },
            UserSettings22)
    end }
    -- the builder: answers when the test says so
    g_currentMission = { terrainDetailId = 11 }
    localToWorld = function(node, x, y, z) return -135.75 + z, 0, 366.25 end
    getDensityAtWorldPos = function() return 1 end
    g_fieldCourseManager = {}
    function g_fieldCourseManager:roundToTerrainDetailPixel(x, z) return x, z end
    function g_fieldCourseManager:generateFieldCourseAtWorldPos(x, z, s, callback)
        game22.calls[#game22.calls + 1] = string.format("build %.2f %.2f", x, z)
        game22.built[#game22.built + 1] = { x = x, z = z, settings = s, callback = callback }
    end
    local player = { vehicle = vehicle }
    player.getCurrentVehicle = function(self) return self.vehicle end
    g_localPlayer = player
    g_server = {}
    SpikeRigs.binding()
    return vehicle
end

local function steering22Off()
    AIModeSelection, GameSettings, g_gameSettings, FieldCourseSettings, AIUserSettings = nil, nil, nil, nil, nil
    g_currentMission, localToWorld, getDensityAtWorldPos, g_fieldCourseManager = nil, nil, nil, nil
    g_localPlayer, g_server, g_inputBinding, game22 = nil, nil, nil, nil
end

local function called(name)
    local n = 0
    for _, c in ipairs(game22.calls) do
        if c == name or c:sub(1, #name + 1) == name .. " " then
            n = n + 1
        end
    end
    return n
end

-- a raw course as the builder gives it (spike 0.0.18): segments,
-- courseField.boundaryPositions, fieldCourseSettings
local function builtCourse(width)
    local segs = {}
    for i = 1, 4 do
        segs[i] = { segmentId = i, isHeadlandSegment = i == 4, headlandIndex = i == 4 and 1 or nil,
            offsetLineIndex = i < 4 and i or nil, positions = { { -130 + i * 5, 340 }, { -130 + i * 5, 400 } } }
    end
    return { segments = segs, fieldCourseSettings = { implementWidth = width or 5 },
        courseField = { boundaryPositions = { { -140, 330 }, { -100, 330 }, { -100, 410 }, { -140, 410 } } } }
end

-- the commands over the fake game: run(action, value, settings) -> ack, frames
local function steering22Commands(tag)
    local dir = TMP_DIR .. "/steer22_" .. tag .. "_"
    local write = commandStubs(dir)
    local commands = Companion.Commands.new(dir, "S22", function() end)
    local n = 0
    local function start(action, value, settings)
        n = n + 1
        write(n, "S22", action, nil, value, nil, nil, nil, nil, settings)
    end
    local function run(action, value, settings, between)
        start(action, value, settings)
        for i = 1, 300 do
            local ack = commands:poll()
            if ack ~= nil then
                return ack, i
            end
            if between ~= nil then
                between(i)
            end
        end
        error(action .. ": no ack")
    end
    return run, commands, start
end

test("cab: steering settings from the dialog's entries: Auto as the default, set values, ranges (specs/0022)", function()
    local VS = Companion.VehicleState
    -- on Auto after a reload (spike 0.0.19: the direction -57)
    local s = VS.steeringSettings(steering22("settings-load"))
    eq(s.width.m, 5, "width")
    eq(s.width.auto, true, "width auto")
    eq(s.width.min, 0.5, "width min")
    eq(s.width.max, 60, "width max")
    eq(s.headlands.count, 2, "headlands")
    eq(s.headlands.auto, true)
    eq(s.headlands.min, 1, "Steering Assist's headlands from 1")
    eq(s.headlands.max, 4)
    eq(s.direction.auto, true, "-57 is Auto")
    eq(s.direction.deg, nil, "no angle on Auto")
    eq(s.offset.m, 0)
    eq(s.offset.auto, true)
    eq(s.offset.min, -5)
    eq(s.showLines, true)
    eq(s.cruiseOff, true)
    -- set: 45° and Auto from the dialog's Reset (-57.2958) in spike 0.0.20's
    s = VS.steeringSettings(steering22("settings-d45"))
    eq(s.direction.deg, 45, "a set angle")
    eq(s.direction.auto, false)
    local v = steering22("settings-load")
    local list = v.spec_aiModeSelection.userSettings.settings[2]
    list[1].value = 66
    list[3].value = -57.295779513082
    list[4].value = -0.4
    s = VS.steeringSettings(v)
    eq(s.width.m, 6.6, "66 tenths")
    eq(s.width.auto, false, "not the default")
    eq(s.direction.auto, true, "the Reset's -57.2958")
    eq(s.offset.m, -0.4)
    eq(s.offset.auto, false)
    -- the game settings are game-wide: read from g_gameSettings
    g_gameSettings.steeringAssistLines = false
    g_gameSettings.steeringAssistCruiseControl = false
    s = VS.steeringSettings(v)
    eq(s.showLines, false)
    eq(s.cruiseOff, false)
    -- Steering Assist's entries even in AI worker mode (the rows fade then)
    v.spec_aiModeSelection.currentMode = 1
    eq(VS.steeringSettings(v).width.m, 6.6, "Steering Assist's, not the worker's")
    steering22Off()
end)

test("cab: steering settings after a hitch from the course's settings, all Auto; absent with neither; canAssist (specs/0022)", function()
    load("src/collectors/Cab.lua")
    local VS = Companion.VehicleState
    local v = steering22()
    v.spec_aiModeSelection.userSettings = nil
    v.spec_aiModeSelection.fieldCourseSettings = nil
    local s = VS.steeringSettings(v)
    eq(s.width.m, 5, "the course's width")
    eq(s.width.auto, true)
    eq(s.headlands.count, 2)
    eq(s.direction.auto, true)
    eq(s.offset.auto, true)
    eq(s.made, false, "not made yet")
    eq(called("generate"), 0, "nothing made by a read")
    v.spec_aiAutomaticSteering.steeringFieldCourse = nil
    eq(VS.steeringSettings(v), nil, "no settings, no course")
    -- in the cab
    v = steering22()
    Companion.Collectors.Cab.reset()
    local cab = Companion.Collectors.Cab.collect({})
    eq(cab.steering.settings.width.m, 5)
    eq(cab.steering.canAssist, true)
    v = steering22(nil, { canAssist = false })
    eq(VS.steering(v).canAssist, false)
    steering22Off()
end)

test("cab: the lanes' settings kept per course; the game's dialog left with Back is `dialog`; a new course takes the entries (specs/0022 revision 2)", function()
    local VS = Companion.VehicleState
    local v = steering22("settings-load")
    local list = v.spec_aiModeSelection.userSettings.settings[2]
    local st = VS.steering(v)
    eq(st.settings.width.m, 5)
    eq(st.dialog, nil, "nothing changed in the dialog")
    -- the game's dialog: width to 6.0 and headlands to 3, then Back
    list[1].value = 60
    list[2].value = 3
    st = VS.steering(v)
    eq(st.settings.width.m, 5, "the lanes' width")
    eq(st.settings.width.auto, true)
    eq(st.settings.headlands.count, 2, "the lanes' headlands")
    eq(st.settings.width.max, 60, "the dialog's range kept")
    eq(st.dialog.width.m, 6, "the dialog's width")
    eq(st.dialog.width.auto, false)
    eq(st.dialog.headlands.count, 3)
    eq(st.dialog.direction, nil, "only the rows that differ")
    eq(st.dialog.offset, nil)
    -- the dialog's OK: the game builds a new course with them
    v.spec_aiAutomaticSteering.steeringFieldCourse = { fieldCourseSettings = { implementWidth = 6 } }
    st = VS.steering(v)
    eq(st.settings.width.m, 6, "the new course's")
    eq(st.settings.headlands.count, 3)
    eq(st.dialog, nil)
    -- Show lines and Cruise at the top, also without settings
    eq(st.showLines, true)
    eq(st.cruiseOff, true)
    v.spec_aiModeSelection.userSettings = nil
    v.spec_aiAutomaticSteering.steeringFieldCourse = nil
    g_gameSettings.steeringAssistLines = false
    st = VS.steering(v)
    eq(st.settings, nil, "no settings")
    eq(st.showLines, false, "the game's, every vehicle's")
    eq(st.cruiseOff, true)
    steering22Off()
end)

test("commands: Apply puts the dialog's leftovers back before the draft's rows; the mod's own commit is no leftover (specs/0022 revision 2)", function()
    if TMP_DIR == nil then
        return
    end
    local VS = Companion.VehicleState
    local v = steering22()
    local run = steering22Commands("leftover")
    local sel = v.spec_aiModeSelection
    local list = sel.userSettings.settings[2]
    local old = v.spec_aiAutomaticSteering.steeringFieldCourse
    VS.steering(v) -- the mod sees the course: the lanes' settings kept
    list[2].value = 3 -- headlands left in the game's dialog with Back
    local ack = run("steering.settings.apply", nil, "width=7.0")
    eq(ack.ok, true, tostring(ack.reason))
    eq(list[1].value, 70, "the draft's width")
    eq(list[2].value, 2, "the dialog's leftover put back")
    eq(sel.fieldCourseSettings.numHeadlands, 2, "committed with the lanes' headlands")
    -- the game drops the course on the commit (live: courseKey "-"), then
    -- builds the new one: the entries until then, then the new course's
    local st = VS.steering(v)
    eq(st.settings.width.m, 7, "the mod's own Apply")
    eq(st.dialog, nil, "not a dialog leftover")
    local new = { fieldCourseSettings = { implementWidth = 7 } }
    v.spec_aiAutomaticSteering.steeringFieldCourse = new
    st = VS.steering(v)
    eq(st.settings.width.m, 7, "the new course's")
    eq(st.dialog, nil)
    -- the game takes back a course it kept: that course's own settings
    v.spec_aiAutomaticSteering.steeringFieldCourse = old
    st = VS.steering(v)
    eq(st.settings.width.m, 5, "the kept course's")
    eq(st.dialog.width.m, 7, "the entries differ from those lanes")
    v.spec_aiAutomaticSteering.steeringFieldCourse = new
    -- refused: the leftover is back as it was too
    VS.steering(v)
    list[2].value = 3
    game22.commitFails = true
    ack = run("steering.settings.apply", nil, "width=6.0")
    eq(ack.ok, false)
    eq(list[1].value, 70, "the width back")
    eq(list[2].value, 3, "the leftover as the dialog left it")
    steering22Off()
end)

test("commands: steering.settings.apply sets the entries, applies them onto a clone and commits (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local v = steering22()
    local run = steering22Commands("apply")
    local ack = run("steering.settings.apply", nil, "direction=45")
    eq(ack.ok, true, tostring(ack.reason))
    eq(ack.checked, true)
    local sel = v.spec_aiModeSelection
    eq(sel.userSettings.settings[2][3].value, 45, "the entry")
    near(sel.fieldCourseSettings.workDirection, math.rad(45), "the game's settings")
    eq(called("clone"), 1)
    eq(called("apply"), 1)
    eq(game22.calls[2], "apply 2", "Steering Assist's entries")
    eq(called("aiModeSettingsChanged"), 1)
    -- metres to tenths, Auto to the default, several at once
    ack = run("steering.settings.apply", nil, "width=6.6;headlands=3;offset=-0.4")
    eq(ack.ok, true, tostring(ack.reason))
    eq(sel.userSettings.settings[2][1].value, 66)
    eq(sel.userSettings.settings[2][2].value, 3)
    eq(sel.userSettings.settings[2][4].value, -0.4)
    near(sel.fieldCourseSettings.implementWidth, 6.6, "width")
    -- Reset: the four rows to Auto; the direction the first of its choices
    ack = run("steering.settings.apply", nil, "width=auto;headlands=auto;direction=auto;offset=auto")
    eq(ack.ok, true, tostring(ack.reason))
    eq(sel.userSettings.settings[2][1].value, 50)
    eq(sel.userSettings.settings[2][2].value, 2)
    near(sel.userSettings.settings[2][3].value, -57.295779513082, "Automatic")
    eq(sel.fieldCourseSettings.workDirection, -1)
    eq(sel.userSettings.settings[2][4].value, 0)
    -- Show lines and Cruise untouched by Reset
    eq(sel.userSettings.settings[2][5].value, true)
    steering22Off()
end)

test("commands: steering.settings.apply refused where the game wouldn't, nothing changed (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local cases = {
        { { mode = 1 }, "direction=45", "not in Steering Assist mode" },
        { { offField = true }, "direction=45", "not on a field you may work" },
        { { steering = true }, "direction=45", "steering is on" },
        { {}, "direction=47", "value not allowed" },
        { {}, "direction=180", "value not allowed" },
        { {}, "headlands=5", "value not allowed" },
        { {}, "width=0.4", "value not allowed" },
        { {}, "sideways=1", "value not allowed" },
        { {}, "", "value not allowed" },
    }
    for i, c in ipairs(cases) do
        local v = steering22(nil, c[1])
        local run = steering22Commands("refuse" .. i)
        local ack = run("steering.settings.apply", nil, c[2] ~= "" and c[2] or nil)
        eq(ack.ok, false, c[2])
        eq(ack.reason, c[3], c[2])
        eq(called("aiModeSettingsChanged"), 0, c[2] .. ": nothing committed")
        eq(v.spec_aiModeSelection.userSettings.settings[2][3].value, -57, c[2] .. ": the entry kept")
    end
    -- a settings attribute on another action, or none on apply
    steering22()
    local run = steering22Commands("refuseattr")
    eq(run("steering.set", 1, "direction=45").reason, "value not allowed")
    steering22Off()
end)

test("commands: steering.settings.apply fails without read-back and puts the entries back when apply throws (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local v = steering22()
    game22.applyFails = true
    local run = steering22Commands("applyfail")
    local ack = run("steering.settings.apply", nil, "direction=45")
    eq(ack.ok, false)
    eq(v.spec_aiModeSelection.userSettings.settings[2][3].value, -57, "the entry back")
    eq(called("aiModeSettingsChanged"), 0)
    -- committed, but the game reads another value
    v = steering22()
    function v:aiModeSettingsChanged() end
    run = steering22Commands("noreadback")
    ack = run("steering.settings.apply", nil, "direction=45")
    eq(ack.ok, false)
    eq(ack.reason, "didn't change")
    steering22Off()
end)

test("commands: steering.mode.set applies the new mode's own choices; refused without a tool, while the worker drives (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local v = steering22("settings-worker90")
    local run = steering22Commands("mode")
    local ack = run("steering.mode.set", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(v.spec_aiModeSelection.currentMode, 1, "AI worker")
    near(v.spec_aiModeSelection.fieldCourseSettings.workDirection, math.rad(90), "the worker's 90°")
    eq(game22.calls[2], "apply 1")
    ack = run("steering.mode.set", 0)
    eq(ack.already, true, "already")
    ack = run("steering.mode.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(v.spec_aiModeSelection.currentMode, 2)
    eq(v.spec_aiModeSelection.fieldCourseSettings.workDirection, -1, "Steering Assist's Auto")
    eq(called("allowed") >= 1, true, "the game's guard asked")
    -- no tool allows steering
    v = steering22(nil, { mode = 1, canAssist = false })
    run = steering22Commands("modenotool")
    ack = run("steering.mode.set", 1)
    eq(ack.ok, false)
    eq(ack.reason, "no tool allows steering")
    eq(called("aiModeSettingsChanged"), 0)
    -- the AI worker drives
    steering22(nil, { mode = 1, aiActive = true })
    run = steering22Commands("modeworker")
    ack = run("steering.mode.set", 1)
    eq(ack.reason, "the AI worker is driving")
    steering22Off()
end)

test("commands: steering.lines.set and cruiseOff.set write the entry and the game setting; already only when both hold it (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local v = steering22()
    local run = steering22Commands("lines")
    local list = v.spec_aiModeSelection.userSettings.settings[2]
    local ack = run("steering.lines.set", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(list[5].value, false, "the entry")
    eq(g_gameSettings.steeringAssistLines, false, "the game setting")
    eq(called("setValue"), 1)
    eq(game22.calls[1], "setValue steeringAssistLines false true")
    ack = run("steering.lines.set", 0)
    eq(ack.already, true)
    -- the game's own key flipped only the setting: not already
    g_gameSettings.steeringAssistLines = true
    ack = run("steering.lines.set", 0)
    eq(ack.already, nil, "the setting differs")
    eq(g_gameSettings.steeringAssistLines, false)
    ack = run("steering.cruiseOff.set", 0)
    eq(ack.ok, true, tostring(ack.reason))
    eq(list[6].value, false)
    eq(g_gameSettings.steeringAssistCruiseControl, false)
    steering22Off()
end)

test("commands: after a hitch each command first makes the settings as holding H does (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    local v = steering22(nil, { mode = 1 })
    v.spec_aiModeSelection.userSettings = nil
    v.spec_aiModeSelection.fieldCourseSettings = nil
    local run = steering22Commands("hitch")
    local ack = run("steering.mode.set", 1)
    eq(ack.ok, true, tostring(ack.reason))
    eq(game22.calls[2], "generate", "the course settings first")
    eq(game22.calls[3], "AIUserSettings.new")
    eq(v.spec_aiModeSelection.currentMode, 2)
    eq(v.spec_aiModeSelection.userSettings ~= nil, true)
    -- made once: the next command finds them
    ack = run("steering.settings.apply", nil, "direction=45")
    eq(ack.ok, true, tostring(ack.reason))
    eq(called("generate"), 1)
    steering22Off()
end)

test("commands: steering.settings.preview builds with a clone at the front, never sets the course; the topic (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    local P = Companion.Collectors.SteeringPreview
    P.reset()
    local v = steering22()
    local course = v.spec_aiAutomaticSteering.steeringFieldCourse
    local settings = v.spec_aiModeSelection.fieldCourseSettings
    local run = steering22Commands("preview")
    local sent = {}
    local ack = run("steering.settings.preview", nil, "width=6.6;headlands=auto;direction=45;offset=0", function(i)
        if i == 1 then
            local data = P.changed() and P.collect({}) or nil
            sent[#sent + 1] = data
        end
        if i == 3 then
            game22.built[1].callback(nil, builtCourse(6.6))
        end
    end)
    eq(ack.ok, true, tostring(ack.reason))
    eq(#game22.built, 1, "one build")
    local b = game22.built[1]
    near(b.x, -135.75 + 4.9 * 0.5 + 0.16, "the vehicle's front")
    near(b.settings.implementWidth, 6.6, "the clone's width")
    near(b.settings.workDirection, math.rad(45), "the clone's direction")
    eq(b.settings.numHeadlands, 2, "headlands Auto: the entry's default")
    eq(b.settings ~= settings, true, "a clone")
    eq(settings.workDirection, -0.99483767363677, "the game's settings untouched")
    eq(v.spec_aiAutomaticSteering.steeringFieldCourse, course, "the vehicle's course untouched")
    eq(called("aiModeSettingsChanged"), 0)
    eq(v.spec_aiModeSelection.userSettings.settings[2][3].value, -57, "no entry touched")
    eq(sent[1].state, "building")
    eq(sent[1]["for"], "width=6.6;headlands=auto;direction=45;offset=0", "the settings as sent")
    eq(P.changed(), true, "the answer to send")
    local data = P.collect({})
    eq(data.state, "ready")
    eq(data.key, sent[1].key, "the same preview")
    eq(#data.segments, 4)
    eq(data.segments[1].lane, 1)
    eq(data.segments[4].round, 1)
    near(data.width, 6.6, "its width")
    eq(#data.boundary, 8, "the field's outline")
    eq(P.changed(), false, "sent once")
    -- no lanes
    ack = run("steering.settings.preview", nil, "width=40;headlands=4;direction=0;offset=0", function(i)
        if i == 2 then
            game22.built[2].callback(nil, nil)
        end
    end)
    eq(ack.ok, true)
    data = P.collect({})
    eq(data.state, "none")
    eq(data.key, sent[1].key + 1, "a new preview")
    steering22Off()
end)

test("commands: a preview the game never answers fails; one answered after the vehicle changed is dropped (specs/0022)", function()
    if TMP_DIR == nil then
        return
    end
    load("src/collectors/SteeringCourse.lua")
    load("src/collectors/SteeringPreview.lua")
    local P = Companion.Collectors.SteeringPreview
    P.reset()
    steering22()
    local run, commands, start = steering22Commands("previewlate")
    local wait = Companion.SteeringCommands.PREVIEW_WAIT_FRAMES
    Companion.SteeringCommands.PREVIEW_WAIT_FRAMES = 20
    local ack = run("steering.settings.preview", nil, "width=5;headlands=2;direction=45;offset=0")
    eq(ack.ok, false)
    eq(ack.reason, "no answer from the game")
    P.collect({})
    -- answered after the player got into another vehicle: stored nowhere
    local v = steering22()
    run = steering22Commands("previewother")
    ack = run("steering.settings.preview", nil, "width=5;headlands=2;direction=45;offset=0", function(i)
        if i == 2 then
            g_localPlayer.vehicle = { id = 9 }
        end
    end)
    eq(ack.ok, false)
    eq(ack.reason, "not in that vehicle any more")
    eq(P.collect({}).state, "failed", "said once")
    -- the builder answers after all: stored nowhere, nothing sent
    game22.built[1].callback(nil, builtCourse())
    eq(P.changed(), false, "a late answer sends nothing")
    eq(Companion.SteeringCommands.previewState().data.state, "failed", "and changes nothing")
    Companion.SteeringCommands.PREVIEW_WAIT_FRAMES = wait
    -- refused where the course rows are
    steering22(nil, { steering = true })
    run = steering22Commands("previewsteer")
    eq(run("steering.settings.preview", nil, "direction=45").reason, "steering is on")
    eq(#game22.built, 0, "no build")
    steering22Off()
end)

test("modDesc lists every source file, in an order that loads (specs/0022)", function()
    local f = assert(io.open(MOD_ROOT .. "modDesc.xml", "r"))
    local desc = f:read("*a")
    f:close()
    local listed = {}
    for name in desc:gmatch('<sourceFile filename="([^"]+)"') do
        listed[#listed + 1] = name
        listed[name] = #listed
    end
    for _, name in ipairs({ "src/SteeringCommands.lua", "src/collectors/SteeringPreview.lua" }) do
        eq(listed[name] ~= nil, true, name .. " listed")
    end
    eq(listed["src/SteeringCommands.lua"] > listed["src/Commands.lua"], true, "after Commands.lua")
    eq(listed["src/Companion.lua"], #listed, "Companion.lua last")
end)

-- runner -------------------------------------------------------------------

for _, t in ipairs(tests) do
    local ok, err = pcall(t.fn)
    if ok then
        print("ok   " .. t.name)
    else
        print("FAIL " .. t.name .. ": " .. tostring(err))
        failures[#failures + 1] = t.name .. ": " .. tostring(err)
    end
end
print(string.format("%d tests, %d failed", #tests, #failures))
if #failures > 0 then
    error(#failures .. " Lua test(s) failed:\n" .. table.concat(failures, "\n"), 0)
end
