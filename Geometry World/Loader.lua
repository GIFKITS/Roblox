local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Block = require(Shared.Classes.Level.Block)
local ZOrderFinder = require(Shared.Classes.Level.ZOrderFinder)
local Toolbox = require(Shared.Toolbox)
local Utility = require(Shared.Utility)
local Nodekit = require(ReplicatedStorage.Packages.Nodekit)
local Director = Nodekit.Director

local Loader = {}

Loader.Config = {
    -- В игре 1 блок = 1 единица, в GD 1 блок = 30 единиц.
    PositionScale = 1 / 30,
    -- Смещение в единицах игры (после деления на 30). Подбирается по DumpObjects().
    PositionOffsetX = -0.5,
    PositionOffsetY = -0.5,
    Debug = true,

    -- Свои соответствия: [GD id] = Toolbox id (число) или имя объекта из Toolbox (строка).
    -- Пример: IdMap = { [39] = "RegularSpike02", [103] = 52 }
    IdMap = {},
}

-- GD id -> имя объекта в Toolbox игры (только те, в которых я уверен).
local GD_TO_TOOLBOX_NAME = {
    [1] = "RegularBlock01",
    [8] = "RegularSpike01",
    [31] = "StartPos",
    [35] = "PadYellow",
    [140] = "PadPink",
    [67] = "PadGravity",
    [1332] = "PadRed",
    [36] = "OrbYellow",
    [141] = "OrbPink",
    [84] = "OrbGravity",
    [1333] = "OrbRed",
    [1022] = "OrbGravityGreen",
    [1330] = "OrbBlack",
    [10] = "PortalNormalGravity",
    [11] = "PortalReverseGravity",
    [12] = "PortalGamemodeCube",
    [13] = "PortalGamemodeShip",
    [47] = "PortalGamemodeBall",
    [111] = "PortalGamemodeBird",
    [660] = "PortalGamemodeDart",
    [745] = "PortalGamemodeRobot",
    [1331] = "PortalGamemodeSpider",
    [1933] = "PortalGamemodeSwing",
    [99] = "PortalNormal",
    [101] = "PortalMini",
    [286] = "PortalDualA",
    [287] = "PortalDualB",
    [200] = "PortalBoostSlow",
    [201] = "PortalBoostNormal",
    [202] = "PortalBoostFast",
    [203] = "PortalBoostFaster",
    [1334] = "PortalBoostFastest",
    [899] = "ColorTrigger",
    [1006] = "PulseTrigger",
    [901] = "MoveTrigger",
    [1049] = "ToggleTrigger",
    [1268] = "SpawnTrigger",
    [1346] = "RotateTrigger",
    [1347] = "FollowTrigger",
    [1007] = "AlphaTrigger",
    [1616] = "StopTrigger",
    [1595] = "TouchTrigger",
    [1329] = "SecretCoin",
}

-- GD специальные цветовые каналы -> имена каналов игры (как в Level.create).
local SPECIAL_CHANNELS = {
    [1000] = "BG",
    [1001] = "G",
    [1002] = "L",
    [1003] = "3DL",
    [1004] = "OBJ",
    [1005] = "P1",
    [1006] = "P2",
    [1007] = "LBG",
    [1009] = "G2",
    [1010] = "BLACK",
    [1011] = "WHITE",
    [1012] = "LIGHTER",
    [1013] = "MG",
    [1014] = "MG2",
}

local GAME_MODE_MAP = {
    [0] = 1, [1] = 2, [2] = 3, [3] = 4, [4] = 5, [5] = 6, [6] = 7, [7] = 8,
}

local Z_LAYER_MAP = {
    [0] = "B4", [1] = "B3", [2] = "B2", [3] = "B1",
    [4] = "T1", [5] = "T2", [6] = "T3", [7] = "T4",
}

local function log(...)
    if Loader.Config.Debug then
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end
        warn("[LevelLoader] " .. table.concat(parts, " "))
    end
end

local function getEditorInstance()
    local success, scene = pcall(function()
        return Director:getInstance():getRunningScene()
    end)

    if not success or not scene then
        return nil
    end

    local visited = {}

    while scene and not visited[scene] do
        visited[scene] = true

        local editor = scene._editorInstance
        if editor and editor.level then
            return editor
        end

        scene = scene._scene
    end

    return nil
end

local function number(value, fallback)
    local result = tonumber(value)
    if result == nil then
        return fallback
    end
    return result
end

local function enabled(value)
    return value == true or value == 1 or value == "1"
end

local function getProperty(properties, id)
    if type(properties) ~= "table" then
        return nil
    end

    local value = properties[id]
    if value == nil then
        value = properties[tostring(id)]
    end

    return value
end

local function getHeader(info, key)
    local header = info.raw_header
    if type(header) == "table" then
        return header[key]
    end
    return nil
end

local function readSetting(info, headerKey, settingKey)
    local value = getHeader(info, headerKey)
    if value ~= nil then
        return value
    end

    local settings = info.settings
    if type(settings) == "table" then
        return settings[settingKey]
    end

    return nil
end

local function countObjects(level)
    local n = 0
    if type(level.GameObjects) == "table" then
        for _ in pairs(level.GameObjects) do
            n += 1
        end
    end
    return n
end

-- GD id канала -> ключ канала в игре.
local function channelKey(gdId)
    gdId = tonumber(gdId)
    if gdId == nil then
        return nil
    end
    return SPECIAL_CHANNELS[gdId] or gdId
end

-- GD id объекта -> Toolbox id игры.
local function resolveToolboxId(gdId)
    local custom = Loader.Config.IdMap[gdId]
    if custom ~= nil then
        if type(custom) == "string" then
            return Toolbox.nameIndexed[custom]
        end
        return custom
    end

    local name = GD_TO_TOOLBOX_NAME[gdId]
    if name then
        return Toolbox.nameIndexed[name]
    end

    return nil
end

local function parseHSV(value)
    if type(value) ~= "string" then
        return nil
    end

    local result = {}
    for part in string.gmatch(value, "[^a]+") do
        result[#result + 1] = tonumber(part)
    end

    if #result < 3 then
        return nil
    end

    return result
end

local function applyLevelSettings(level, info)
    local settings = level.levelSettings
    if type(settings) ~= "table" then
        return
    end

    local gameMode = number(readSetting(info, "kA2", "gamemode"), nil)
    if gameMode ~= nil then
        settings.gamemode = GAME_MODE_MAP[gameMode] or settings.gamemode
    end

    local speed = number(readSetting(info, "kA4", "speed"), nil)
    if speed ~= nil then
        local speedMap = { [0] = 2, [1] = 1, [2] = 3, [3] = 4, [4] = 5 }
        settings.gameplaySpeed = speedMap[speed] or settings.gameplaySpeed
    end

    local backgroundId = number(readSetting(info, "kA6", "background_id"), nil)
    if backgroundId ~= nil then
        settings.bgId = math.max(1, backgroundId + 1)
    end

    local groundId = number(readSetting(info, "kA7", "ground_id"), nil)
    if groundId ~= nil then
        settings.gId = math.max(1, groundId + 1)
    end

    local groundLine = number(readSetting(info, "kA17", "ground_line_type"), nil)
    if groundLine ~= nil then
        settings.lId = math.max(1, groundLine + 1)
    end

    local fontId = number(readSetting(info, "kA18", "font"), nil)
    if fontId ~= nil then
        settings.fontId = math.max(1, fontId + 1)
    end

    local mini = readSetting(info, "kA3", "mini")
    if mini ~= nil then
        settings.startMini = enabled(mini)
    end

    local dual = readSetting(info, "kA8", "dual")
    if dual ~= nil then
        settings.dualMode = enabled(dual)
    end

    local twoPlayer = readSetting(info, "kA10", "two_player")
    if twoPlayer ~= nil then
        settings.twoPlayer = enabled(twoPlayer)
    end

    local flipGravity = getHeader(info, "kA11")
    if flipGravity ~= nil then
        settings.flipGravity = enabled(flipGravity)
    end

    local platformer = getHeader(info, "kA22")
    if platformer == nil and type(info.settings) == "table" then
        platformer = info.settings.platformer
    end
    if platformer ~= nil then
        settings.playMode = enabled(platformer) and 1 or 0
    end

    local songOffset = getHeader(info, "kA13")
    if songOffset ~= nil then
        settings.songOffset = number(songOffset, settings.songOffset)
    end

    local fadeIn = getHeader(info, "kA15")
    if fadeIn ~= nil then
        settings.songFadeIn = enabled(fadeIn)
    end

    local fadeOut = getHeader(info, "kA16")
    if fadeOut ~= nil then
        settings.songFadeOut = enabled(fadeOut)
    end
end

local function dumpChannels(level, title)
    if not Loader.Config.Debug then
        return
    end
    local channels = level.levelSettings and level.levelSettings.colorChannels
    if type(channels) ~= "table" then
        log(title, "colorChannels missing")
        return
    end
    for key, channel in pairs(channels) do
        local color = type(channel) == "table" and channel.color
        log(title, "channel", tostring(key), "color =", tostring(color),
            "opacity =", tostring(type(channel) == "table" and channel.opacity))
    end
end

-- Каналы пишутся по именам игры (BG, G, OBJ...), а не по номерам GD.
local function applyColors(level, info)
    local levelSettings = level.levelSettings
    if type(levelSettings) ~= "table" then
        return
    end

    if type(levelSettings.colorChannels) ~= "table" then
        levelSettings.colorChannels = {}
    end

    local applied = 0

    for _, colorEntry in ipairs(info.colors or {}) do
        local properties = colorEntry.properties or {}
        local gdId = number(colorEntry.id or getProperty(properties, 6), nil)
        local key = channelKey(gdId)

        if key ~= nil then
            local playerColor = number(getProperty(properties, 4), -1)
            local copiedColorId = number(getProperty(properties, 9), 0)
            local hsv = parseHSV(getProperty(properties, 10))

            local red = math.clamp(number(getProperty(properties, 1), 255), 0, 255)
            local green = math.clamp(number(getProperty(properties, 2), 255), 0, 255)
            local blue = math.clamp(number(getProperty(properties, 3), 255), 0, 255)

            local channelData = {
                color = Color3.fromRGB(red, green, blue),
                opacity = math.clamp(number(getProperty(properties, 7), 1), 0, 1),
                blending = enabled(getProperty(properties, 5)),
                pCol1 = playerColor == 1,
                pCol2 = playerColor == 2,
            }

            if copiedColorId > 0 then
                channelData.copyColor = true
                channelData.copiedChannelId = channelKey(copiedColorId)
                channelData.copyOpacity = enabled(getProperty(properties, 17))
            end

            if hsv then
                channelData.hue = hsv[1]
                channelData.saturation = hsv[2]
                channelData.brightness = hsv[3]
                channelData.useAdditiveSaturation = enabled(hsv[4])
                channelData.useAdditiveBrightness = enabled(hsv[5])
            end

            -- Базовые каналы, которые в игре не должны быть привязаны к игроку.
            for property, value in pairs(channelData) do
                local ok, err = pcall(level.setColorChannelData, level, key, property, value)
                if not ok then
                    warn("[LevelLoader] setColorChannelData(" .. tostring(key) .. ", "
                        .. tostring(property) .. "): " .. tostring(err))
                end
            end

            applied += 1
        end
    end

    log("Colors applied:", applied)
end

local function applyGroups(objectData, properties)
    local groups = getProperty(properties, 57)
    local singleGroup = number(getProperty(properties, 33), nil)

    if type(groups) == "string" then
        local parsed = {}
        for value in string.gmatch(groups, "[^%.]+") do
            local groupId = tonumber(value)
            if groupId then
                parsed[#parsed + 1] = groupId
            end
        end
        groups = parsed
    end

    if type(groups) == "table" then
        for _, groupId in ipairs(groups) do
            groupId = tonumber(groupId)
            if groupId then
                objectData:AddGroup(groupId)
            end
        end
    end

    if singleGroup and singleGroup > 0 then
        objectData:AddGroup(singleGroup)
    end

    if enabled(getProperty(properties, 34)) then
        if type(groups) == "table" then
            for _, groupId in ipairs(groups) do
                groupId = tonumber(groupId)
                if groupId then
                    objectData:SetGroupParent(groupId)
                end
            end
        elseif singleGroup then
            objectData:SetGroupParent(singleGroup)
        end
    end
end

local function setExistingValue(target, names, value)
    if type(target) ~= "table" or value == nil then
        return
    end

    for _, name in ipairs(names) do
        local current = target[name]
        if current ~= nil then
            if typeof(current) == "boolean" then
                target[name] = enabled(value)
            elseif type(current) == "number" then
                target[name] = number(value, current)
            else
                target[name] = value
            end
            return
        end
    end
end

local function applyTriggerProperties(objectData, properties)
    local triggerData = objectData.triggerData
    if type(triggerData) ~= "table" then
        return
    end

    local mappings = {
        [10] = { "duration" },
        [11] = { "touch" },
        [14] = { "tintGround" },
        [15] = { "pCol1", "playerColor1" },
        [16] = { "pCol2", "playerColor2" },
        [17] = { "blending" },
        [28] = { "offsetX", "xOffset" },
        [29] = { "offsetY", "yOffset" },
        [30] = { "easing" },
        [45] = { "fadeIn" },
        [46] = { "hold" },
        [47] = { "fadeOut" },
        [48] = { "pulseMode" },
        [51] = { "groupId", "targetGroupId" },
        [56] = { "activateGroup" },
        [62] = { "spawn" },
        [63] = { "delay" },
        [87] = { "multi" },
    }

    for propertyId, fieldNames in pairs(mappings) do
        setExistingValue(triggerData, fieldNames, getProperty(properties, propertyId))
    end

    -- Целевой цветовой канал триггера: переводим GD id в ключ канала игры.
    local targetColor = number(getProperty(properties, 23), nil)
    if targetColor then
        setExistingValue(triggerData, { "targetColorId", "colorId" }, channelKey(targetColor))
    end

    local copiedColor = number(getProperty(properties, 50), nil)
    if copiedColor then
        setExistingValue(triggerData, { "copiedChannelId" }, channelKey(copiedColor))
    end

    local red = getProperty(properties, 7)
    local green = getProperty(properties, 8)
    local blue = getProperty(properties, 9)
    if red ~= nil or green ~= nil or blue ~= nil then
        local triggerColor = Color3.fromRGB(
            math.clamp(number(red, 255), 0, 255),
            math.clamp(number(green, 255), 0, 255),
            math.clamp(number(blue, 255), 0, 255)
        )
        setExistingValue(triggerData, { "color" }, triggerColor)
    end
end

local function makeBlock(sourceObject)
    local properties = sourceObject.properties or {}
    local gdId = number(sourceObject.id, nil)

    if not gdId then
        return nil, "object has no numeric id"
    end

    local toolboxId = resolveToolboxId(gdId)
    if not toolboxId then
        return nil, "no Toolbox mapping for GD id " .. tostring(gdId)
            .. " (add it to Loader.Config.IdMap)"
    end

    local prefab = Block:GetPhysicalBlockFromToolboxId(toolboxId)
    if not prefab then
        return nil, "unknown toolbox id " .. tostring(toolboxId) .. " for GD id " .. tostring(gdId)
    end

    local objectData = Block.new(toolboxId)
    if not objectData then
        return nil, "Block.new failed for toolbox id " .. tostring(toolboxId)
    end

    local cfg = Loader.Config
    objectData.position = Vector3.new(
        number(sourceObject.x, 0) * cfg.PositionScale + cfg.PositionOffsetX,
        number(sourceObject.y, 0) * cfg.PositionScale + cfg.PositionOffsetY,
        0
    )

    -- GD вращает по часовой стрелке, Roblox/CFrame.Angles - против.
    objectData.rotation = -number(sourceObject.rotation or getProperty(properties, 6), 0)

    local flipX = sourceObject.flipped_x
    if flipX == nil then
        flipX = enabled(getProperty(properties, 4))
    end

    local flipY = sourceObject.flipped_y
    if flipY == nil then
        flipY = enabled(getProperty(properties, 5))
    end

    objectData.flipX = flipX and -1 or 1
    objectData.flipY = flipY and -1 or 1

    local scale = number(getProperty(properties, 32), 1)
    objectData.scaleX = scale
    objectData.scaleY = scale
    objectData.opacity = math.clamp(number(getProperty(properties, 35), 1), 0, 1)

    -- Цвета объекта: оставляем дефолт из префаба, если в файле цвет не указан.
    local mainColor = number(getProperty(properties, 21) or getProperty(properties, 19), nil)
    local detailColor = number(getProperty(properties, 22), nil)
    if mainColor then
        objectData.basecolor_id = channelKey(mainColor)
    end
    if detailColor then
        objectData.detailcolor_id = channelKey(detailColor)
    end

    objectData.editor_layer = number(getProperty(properties, 20), 0)
    objectData.editor_layer2 = number(getProperty(properties, 61), 0)
    objectData.linkGroup = number(getProperty(properties, 108), 0)

    local defaultLayer = prefab:GetAttribute("DefaultZLayer") or "T1"
    local defaultOrder = prefab:GetAttribute("DefaultZOrder") or 2
    local gdLayer = number(getProperty(properties, 24), nil)
    local gdOrder = number(getProperty(properties, 25), nil)
    local layerName = Z_LAYER_MAP[gdLayer] or defaultLayer
    local order = gdOrder or defaultOrder

    local zOk, zorder = pcall(function()
        return ZOrderFinder:findZOrder(layerName, order)
    end)
    if zOk and zorder ~= nil then
        objectData.zorder = zorder
    end

    local gOk, gErr = pcall(applyGroups, objectData, properties)
    if not gOk then
        log("applyGroups failed for GD id", gdId, gErr)
    end

    local tOk, tErr = pcall(applyTriggerProperties, objectData, properties)
    if not tOk then
        log("applyTriggerProperties failed for GD id", gdId, tErr)
    end

    if type(objectData.__extraData) == "table" then
        if getProperty(properties, 96) ~= nil then
            objectData.__extraData.NoGlow = enabled(getProperty(properties, 96))
        end
        if getProperty(properties, 103) ~= nil then
            objectData.__extraData.HighDetail = enabled(getProperty(properties, 103))
        end
    end

    return objectData
end

local function clearEditorLevel(editor)
    local level = editor.level

    if editor.selectedGameObjects then
        table.clear(editor.selectedGameObjects)
    end
    if editor._selectedGameObjectSet then
        table.clear(editor._selectedGameObjectSet)
    end
    if editor.SelectionChanged then
        editor.SelectionChanged:Fire()
    end

    local oldObjects = {}
    for physicalObject in pairs(level.GameObjects) do
        oldObjects[#oldObjects + 1] = physicalObject
    end

    for _, physicalObject in ipairs(oldObjects) do
        level:removeObject(physicalObject)
    end

    level:reloadLinker()
end

-- Резервная копия, чтобы откатить уровень, если импорт упадёт.
local function makeBackup(level)
    local backup = { blocks = {} }

    local okSettings, settingsCopy = pcall(function()
        return Utility:deepCopy(level.levelSettings)
    end)
    if okSettings then
        backup.settings = settingsCopy
    end

    for _, data in pairs(level.GameObjects) do
        local ok, copy = pcall(function()
            return data:compactCopy()
        end)
        if ok and copy then
            backup.blocks[#backup.blocks + 1] = copy
        end
    end

    return backup
end

local function restoreBackup(editor, backup)
    local level = editor.level
    local ok, err = pcall(function()
        clearEditorLevel(editor)
        if backup.settings then
            for key, value in pairs(backup.settings) do
                level.levelSettings[key] = value
            end
        end
        if #backup.blocks > 0 then
            level:buildFromObjectData(backup.blocks)
        end
        level:reloadLinker()
        level:applyLevelSettings()
    end)

    if ok then
        warn("[LevelLoader] Original level restored after a failed import")
    else
        warn("[LevelLoader] Could not restore the original level: " .. tostring(err))
    end
end

function Loader.GetEditor()
    return getEditorInstance()
end

-- Выводит toolbox_id и позицию всех объектов в редакторе.
-- Поставь вручную блок возле старта и вызови, чтобы подобрать PositionOffset.
function Loader.DumpObjects()
    local editor = getEditorInstance()
    if not editor then
        warn("[LevelLoader] Editor not found")
        return
    end
    for _, data in pairs(editor.level.GameObjects) do
        warn("[LevelLoader] object", data.toolbox_id, Toolbox.idIndexed[data.toolbox_id],
            "pos =", tostring(data.position))
    end
end

function Loader.Load(source)
    if type(source) ~= "table" then
        return false, "Source must be the table returned by the level Lua file"
    end
    if type(source.Info) ~= "table" then
        return false, "Source.Info is missing"
    end
    if type(source.Gameplay) ~= "table" then
        return false, "Source.Gameplay is missing"
    end

    local editor = getEditorInstance()
    if not editor then
        return false, "Editor not found. Open a level in Creator first."
    end

    local level = editor.level
    if not level or not level.__is_editor or not level.__is_editing then
        return false, "The active scene is not an editable level"
    end
    if type(level.buildFromObjectData) ~= "function" then
        return false, "buildFromObjectData is unavailable on this level"
    end

    -- 1) Конвертируем все объекты, ничего не трогая в уровне.
    local blocks = {}
    local skipped = 0
    local unmapped = {}

    for index, sourceObject in ipairs(source.Gameplay) do
        local success, objectData, reason = pcall(makeBlock, sourceObject)
        if success and objectData then
            blocks[#blocks + 1] = objectData
        else
            skipped += 1
            local message = tostring(success and reason or objectData)
            warn("[LevelLoader] Skipped object #" .. tostring(index) .. ": " .. message)
            if sourceObject.id then
                unmapped[sourceObject.id] = true
            end
        end
    end

    log("Converted", #blocks, "of", #source.Gameplay, "objects")

    if next(unmapped) ~= nil then
        local ids = {}
        for id in pairs(unmapped) do
            ids[#ids + 1] = tostring(id)
        end
        table.sort(ids)
        warn("[LevelLoader] GD ids without mapping: " .. table.concat(ids, ", "))
    end

    if #source.Gameplay > 0 and #blocks == 0 then
        return false, "No objects could be converted. See 'GD ids without mapping' above."
    end

    -- 2) Бэкап, затем очистка и построение.
    local backup = makeBackup(level)

    local function step(name, fn)
        local ok, err = pcall(fn)
        if not ok then
            warn("[LevelLoader] Step '" .. name .. "' failed: " .. tostring(err))
            return false, name .. ": " .. tostring(err)
        end
        log("Step ok:", name)
        return true
    end

    local steps = {
        { "clear", function() clearEditorLevel(editor) end },
        { "settings", function() applyLevelSettings(level, source.Info) end },
        { "colors", function() applyColors(level, source.Info) end },
        { "build", function() level:buildFromObjectData(blocks) end },
        { "linker", function() level:reloadLinker() end },
        { "applyLevelSettings", function() level:applyLevelSettings() end },
        -- Повторно применяем цвета уже после построения, чтобы ничто их не перезаписало.
        { "colors (final)", function() applyColors(level, source.Info) end },
        { "applyLevelSettings (final)", function() level:applyLevelSettings() end },
    }

    for _, entry in ipairs(steps) do
        local ok, err = step(entry[1], entry[2])
        if not ok then
            restoreBackup(editor, backup)
            return false, err
        end
    end

    editor.currentEditorLayer = 0
    editor.currentRotationOffset = 0

    dumpChannels(level, "final")

    -- Проверяем, что BG реально получил цвет.
    local okBG, bgColor = pcall(function()
        return level:resolveColorFromId("BG")
    end)
    if okBG then
        log("Resolved BG color:", tostring(bgColor))
    end

    -- 3) Проверка результата.
    local actual = countObjects(level)
    log("Objects in level after build:", actual)

    if #blocks > 0 and actual == 0 then
        restoreBackup(editor, backup)
        return false, "buildFromObjectData ran, but the level has 0 objects."
    end

    return true, {
        name = source.Info.name or "Unnamed",
        loaded = actual,
        skipped = skipped,
    }
end

return Loader
