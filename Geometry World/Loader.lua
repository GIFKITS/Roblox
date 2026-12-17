setthreadidentity(2)
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local Shared = ReplicatedFirst:WaitForChild("Shared")
local Client = ReplicatedFirst:WaitForChild("Client")

local LevelFormat = require(Shared.LevelFormat)
local Codec = require(Shared.LevelFormat.Codec)
local ColorGroups = require(Shared.Sim.ColorGroups)
local TriggerTemplates = require(Shared.TriggerTemplates)
local Easing = require(Shared.Sim.Triggers.Easing)
local Kit = require(Client.Menu.Kit)
local Editor = require(Client.Editor)

local Unit = 30
local Speeds = { [0] = 2, 1, 3, 4, 5 }
local StopModes = { [0] = "Stop", "Pause", "Resume" }
local TouchModes = { [0] = "Flip", "On", "Off" }

local Channels = {
    [1000] = "Background", [1001] = "Floor1", [1002] = "FloorLine", [1003] = "3D Line", [1004] = "Object",
    [1005] = "Player 1", [1006] = "Player 2", [1007] = "Light Background", [1009] = "Floor2", [1010] = "Black",
    [1011] = "White", [1012] = "Lighter", [1013] = "Middleground1", [1014] = "Middleground2",
}

local Objects = {
    [1] = "Block", [2] = "Grid Block Edge", [3] = "Grid Block Corner", [4] = "Grid Block Inner Corner",
    [5] = "Grid Block Fill", [6] = "Grid Block Cap", [7] = "Grid Block Sides", [8] = "Spike", [9] = "Ground Spikes",
    [10] = "Normal Gravity Portal", [11] = "Inverted Gravity Portal", [12] = "Cube Portal", [13] = "Ship Portal",
    [15] = "Tall Rod", [16] = "Rod", [17] = "Short Rod", [18] = "Spike Decoration 1", [19] = "Spike Decoration 2",
    [20] = "Spike Decoration 3", [21] = "Spike Decoration 4", [31] = "Start Position", [35] = "Yellow Pad",
    [36] = "Yellow Orb", [39] = "Small Spike", [40] = "Slab", [41] = "Chain", [45] = "Mirror Portal",
    [46] = "Unmirror Portal", [47] = "Ball Portal", [67] = "Blue Pad", [84] = "Blue Orb", [88] = "Spiky Saw",
    [89] = "Spiky Saw Large", [98] = "Spiky Saw Small", [99] = "Unmini Portal", [101] = "Mini Portal",
    [103] = "Mini Spike", [111] = "UFO Portal", [140] = "Pink Pad", [141] = "Pink Orb", [142] = "Coin",
    [200] = "Speed 1", [201] = "Speed 2", [202] = "Speed 3", [203] = "Speed 4", [286] = "Dual Portal",
    [287] = "Dual End Portal", [289] = "Slope", [291] = "Long Slope", [392] = "Tiny Spike", [660] = "Wave Portal",
    [745] = "Robot Portal", [747] = "Teleport Portal", [914] = "Text", [1022] = "Green Orb", [1329] = "Coin",
    [1330] = "Black Orb", [1331] = "Spider Portal", [1332] = "Red Pad", [1333] = "Red Orb", [1334] = "Speed 5",
    [1594] = "Toggle Orb", [1704] = "Dash Orb", [1751] = "Inverting Dash Orb", [1755] = "D Block",
    [1813] = "J Block", [1816] = "Collision Block", [1829] = "S Block", [1859] = "H Block", [1933] = "Swing Portal",
    [2063] = "Checkpoint", [2064] = "Teleport Exit Portal", [2866] = "F Block", [2902] = "Target Teleport Portal",
    [2926] = "Gravity Flip Portal", [3004] = "Spider Orb", [3027] = "Teleport Orb",
}

local ColorTriggers = { [29] = 1000, [30] = 1001, [105] = 1004, [744] = 1003, [899] = false, [900] = 1009, [915] = 1002 }

local Kinds = nil

local function Number(properties, key, default) return tonumber(properties[key]) or default or 0 end
local function Flag(value) return value == true or tonumber(value) == 1 end

local function Group(properties, key)
    local id = Number(properties, key)
    return id > 0 and tostring(id) or ""
end

local function Hex(r, g, b)
    return string.format("%02X%02X%02X", math.clamp(r or 255, 0, 255), math.clamp(g or 255, 0, 255), math.clamp(b or 255, 0, 255))
end

local function Color(properties) return { c = Hex(Number(properties, 7, 255), Number(properties, 8, 255), Number(properties, 9, 255)) } end

local function Channel(context, id)
    local name = Channels[id] or "Color " .. id

    if not context.Colors[name] then
        context.Colors[name] = id == 1010 and "000000" or "FFFFFF"
        if not ColorGroups.Defaults[name] then table.insert(context.Order, name) end
    end

    return name
end

local function Timed(p, attributes)
    attributes.Duration = Number(p, 10)
    attributes.Easing = Easing.Names[Number(p, 30) + 1]
    attributes.EasingRate = Number(p, 85, 2)
    return attributes
end

local function ColorTrigger(p, context, fixed)
    local source = Flag(p[15]) and 1005 or Flag(p[16]) and 1006 or Number(p, 50)
    local goal = source > 0 and { c = context.Colors[Channel(context, source)] } or Color(p)

    return "Color Trigger", { TargetGroup = Channel(context, fixed or Number(p, 23, 1)), GoalColor = goal, FadeTime = Number(p, 10) }
end

local function Response(p) return Flag(p[56]) and "Turn on and spawn" or "Toggle off" end

local Triggers = {
    [32] = function() return "Enable Ghost Trail", {} end,
    [33] = function() return "Disable Ghost Trail", {} end,
    [901] = function(p)
        local toTarget = Flag(p[100])

        return "Move Trigger", Timed(p, {
            Target = Group(p, 51), Mode = toTarget and "To target" or "Offset", MoveTo = toTarget and Group(p, 71) or "",
            MoveX = Number(p, 28) / Unit, MoveY = Number(p, 29) / Unit, ModX = Number(p, 143, 1), ModY = Number(p, 144, 1),
            LockPlayerX = Flag(p[58]), LockPlayerY = Flag(p[59]),
        })
    end,
    [1006] = function(p, context)
        local objects = Number(p, 52) == 1

        return "Pulse Trigger", {
            PulseMode = objects and "Objects" or "Color group", Target = objects and Group(p, 51) or "",
            TargetGroup = objects and "" or Channel(context, Number(p, 51, 1)), PulseColor = Color(p),
            PulseParts = Flag(p[65]) and "Base only" or Flag(p[66]) and "Detail only" or "Both",
            FadeIn = Number(p, 45), Hold = Number(p, 46), FadeOut = Number(p, 47), Exclusive = Flag(p[86]),
        }
    end,
    [1007] = function(p) return "Alpha Trigger", { Target = Group(p, 51), Opacity = Number(p, 35, 1), Duration = Number(p, 10) } end,
    [1049] = function(p) return "Toggle Trigger", { Target = Group(p, 51), On = Flag(p[56]) } end,
    [1268] = function(p)
        return "Spawn Trigger", { Target = Group(p, 51), Delay = Number(p, 63), DelayVariance = Number(p, 556), Ordered = Flag(p[441]) }
    end,
    [1346] = function(p)
        return "Rotate Trigger", Timed(p, {
            Target = Group(p, 51), Center = Group(p, 71), Degrees = -(Number(p, 68) + 360 * Number(p, 69)), LockRotation = Flag(p[70]),
        })
    end,
    [1347] = function(p)
        return "Follow Trigger", { Target = Group(p, 51), Follow = Group(p, 71), ModX = Number(p, 72, 1), ModY = Number(p, 73, 1), Duration = Number(p, 10) }
    end,
    [1520] = function(p) return "Shake Trigger", { Strength = Number(p, 75), Interval = Number(p, 84), Duration = Number(p, 10) } end,
    [1585] = function(p) return "Animate Trigger", { Target = Group(p, 51), Animation = Number(p, 76) } end,
    [1595] = function(p)
        return "Touch Trigger", { Target = Group(p, 51), Mode = TouchModes[Number(p, 82)], Hold = Flag(p[81]), Dual = Flag(p[89]) }
    end,
    [1611] = function(p)
        return "Count Trigger", { Item = tostring(Number(p, 80)), Value = Number(p, 77), Target = Group(p, 51), Response = Response(p) }
    end,
    [1612] = function() return "Hide Player", {} end,
    [1613] = function() return "Show Player", {} end,
    [1616] = function(p) return "Stop Trigger", { Target = Group(p, 51), Mode = StopModes[Number(p, 580)] } end,
    [1812] = function(p) return "On Death", { Target = Group(p, 51), On = Flag(p[56]) } end,
    [1814] = function(p)
        return "Follow Player Y Trigger", {
            Target = Group(p, 51), Speed = Number(p, 90, 1), Delay = Number(p, 91), Offset = Number(p, 92) / Unit,
            MaxSpeed = Number(p, 105), Duration = Number(p, 10),
        }
    end,
    [1815] = function(p)
        return "Collision Trigger", {
            A = Flag(p[138]) and "Player" or "block" .. Number(p, 80), B = "block" .. Number(p, 95),
            OnExit = Flag(p[93]), Target = Group(p, 51), Response = Response(p),
        }
    end,
    [1817] = function(p) return "Pickup Trigger", { Item = tostring(Number(p, 80)), Mode = "Add", Amount = Number(p, 77) } end,
    [1912] = function(p)
        return "Random Trigger", { Mode = "Chance", Chance = Number(p, 10), First = Group(p, 51), Second = Group(p, 71) }
    end,
    [1913] = function(p) return "Zoom Trigger", Timed(p, { Zoom = Number(p, 371, 1) }) end,
    [1914] = function(p) return "Static Camera Trigger", Timed(p, { Target = Group(p, 71), Exit = Flag(p[110]) }) end,
    [1916] = function(p) return "Offset Camera Trigger", Timed(p, { X = Number(p, 28) / Unit, Y = Number(p, 29) / Unit }) end,
    [1917] = function() return "Reverse Trigger", {} end,
    [1935] = function(p) return "Time Warp", { TimeMod = Number(p, 120, 1) } end,
    [2015] = function(p) return "Rotate Camera Trigger", Timed(p, { Degrees = -Number(p, 68), Add = Flag(p[70]) }) end,
    [2066] = function(p) return "Gravity Trigger", { Gravity = Number(p, 148, 1) } end,
    [2067] = function(p)
        return "Scale Trigger", Timed(p, {
            Target = Group(p, 51), Center = Group(p, 71), ScaleX = Number(p, 150, 1), ScaleY = Number(p, 151, 1),
            DivideX = Flag(p[153]), DivideY = Flag(p[154]),
        })
    end,
    [3022] = function(p) return "Teleport Trigger", { Target = Group(p, 51) } end,
    [3600] = function(p) return "End Trigger", { Target = Group(p, 71) } end,
}

for id, fixed in pairs(ColorTriggers) do
    Triggers[id] = function(p, context) return ColorTrigger(p, context, fixed or nil) end
end

local function ObjectData(id, p, context)
    if Triggers[id] then
        local key, attributes = Triggers[id](p, context)

        attributes.TouchTriggered = Flag(p[11]) or nil
        attributes.SpawnTriggered = Flag(p[62]) or nil
        attributes.MultiTrigger = Flag(p[87]) or nil

        return key, attributes
    end

    local key, attributes = Objects[id], {}

    if id == 747 then
        attributes.Linked = true
        attributes.ExitOffset = Number(p, 54, 100) / Unit
    elseif id == 2902 or id == 3027 or id == 1594 then
        attributes.Target = Group(p, 51)
        if id == 1594 then attributes.On = Flag(p[56]) end
    elseif id == 1816 then
        attributes.Dynamic = Flag(p[94])
    elseif id == 914 then
        local encoded = tostring(p[31] or ""):gsub("-", "+"):gsub("_", "/")
        local success, decoded = pcall(function()
            return buffer.tostring(game:GetService("EncodingService"):Base64Decode(buffer.fromstring(encoded)))
        end)

        attributes.Text = success and decoded or nil
    end

    return key, attributes
end

local function Appearance(id, p, context, attributes)
    local tags = {}
    for group in tostring(p[57] or ""):gmatch("%d+") do table.insert(tags, group) end
    if id == 1816 then table.insert(tags, "block" .. Number(p, 80)) end
    if #tags > 0 then attributes.Tags = table.concat(tags, ",") end

    if not Triggers[id] then
        if Number(p, 21) > 0 then attributes.ColorGroup = Channel(context, Number(p, 21)) end
        if Number(p, 22) > 0 then attributes.DetailColorGroup = Channel(context, Number(p, 22)) end
        attributes.NoTouch = Flag(p[121]) or nil
    end

    local layer = math.clamp(Number(p, 24) * 100 + Number(p, 25), -9999, 9999)
    if layer ~= 0 then attributes.EditorLayer = layer end

    attributes.DontFade = Flag(p[64]) or nil
    attributes.DontEnter = Flag(p[67]) or nil
end

local function Transform(object, p)
    local flipX, flipY = Flag(p[4]), Flag(p[5])
    local rotation = -Number(p, 6) + (flipY and 180 or 0)
    local scale = Number(p, 32, 1)

    return (tonumber(object.x) or Number(p, 2)) / Unit,
        (tonumber(object.y) or Number(p, 3)) / Unit,
        180 - (180 - rotation) % 360,
        math.abs(Number(p, 128, scale)),
        math.abs(Number(p, 129, scale)),
        flipX ~= flipY
end

local function Settings(info, context)
    local settings, header = info.settings or {}, info.raw_header or {}
    local links = {}

    for _, color in ipairs(info.colors or {}) do
        local properties = color.properties or {}
        local name = Channel(context, color.id)
        local player = tonumber(color.copy_player_color)
        local source = (player == 1 and 1005) or (player == 2 and 1006) or Number(properties, 9)

        context.Colors[name] = Hex(color.r, color.g, color.b)

        if source > 0 and source ~= color.id then
            local hsv = string.split(tostring(properties[10] or ""), "a")

            links[name] = {
                from = Channel(context, source),
                hue = tonumber(hsv[1]),
                saturation = not Flag(hsv[4]) and tonumber(hsv[2]) or nil,
                brightness = not Flag(hsv[5]) and tonumber(hsv[3]) or nil,
            }
        end
    end

    return {
        gamemode = tonumber(settings.gamemode) or 0,
        speed = Speeds[tonumber(settings.speed) or 0] or 2,
        mini = Flag(settings.mini),
        dual = Flag(settings.dual),
        twoPlayer = Flag(settings.two_player),
        platformer = Flag(settings.platformer),
        flipGravity = Flag(header.kA11),
        background = math.max(tonumber(settings.background_id) or 1, 1),
        ground = math.max(tonumber(settings.ground_id) or 1, 1),
        font = tonumber(settings.font) or 0,
        songId = 0,
        songAsset = 0,
        songOffset = tonumber(header.kA13) or 0,
        colors = context.Colors,
        colorOrder = context.Order,
        colorLinks = next(links) and links or nil,
    }
end

local function Convert(source)
    Kinds = Kinds or TriggerTemplates.Kinds(ReplicatedFirst.Assets.Objects)

    local context = { Colors = {}, Order = {} }
    local level = { version = LevelFormat.VERSION, settings = Settings(source.Info, context), kinds = {}, groups = {}, objects = {} }
    local indexes, skipped = {}, {}

    for _, object in ipairs(source.Gameplay) do
        local id, p = tonumber(object.id), object.properties or {}
        local key, attributes = ObjectData(id, p, context)

        if not key or not Kinds.byKey[key] then
            skipped[id or 0] = (skipped[id or 0] or 0) + 1
            continue
        end

        if not indexes[key] then
            table.insert(level.kinds, key)
            indexes[key] = #level.kinds
        end

        local x, y, rotation, scaleX, scaleY, mirrored = Transform(object, p)

        Appearance(id, p, context, attributes)
        if mirrored then attributes.Mirrored = true end

        table.insert(level.objects, {
            indexes[key], x, y, rotation, scaleX, scaleY, 0, 0,
            next(attributes) and { attrs = attributes } or nil,
        })

        if #level.objects % 2000 == 0 then task.wait() end
    end

    return level, skipped
end

local function Load(source)
    if Editor.IsOpen() then return false, "Close the editor before loading a level" end

    local level, skipped = Convert(source)

    local valid, message = LevelFormat.Validate(level)
    if not valid then return false, message end

    local count, report = 0, {}

    for id, amount in pairs(skipped) do
        count += amount
        table.insert(report, id .. " x" .. amount)
    end

    if count > 0 then warn("[Loader] Unsupported ids: " .. table.concat(report, ", ")) end

    local name = tostring(source.Info.name or "Level")
    Kit.OpenLevelInEditor(name, Codec.Encode(level))

    return true, { name = name, loaded = #level.objects, skipped = count, level = level }
end

return { Load = Load, Convert = Convert }
