local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Block = require(Shared.Classes.Level.Block)
local ZOrderFinder = require(Shared.Classes.Level.ZOrderFinder)
local Nodekit = require(ReplicatedStorage.Packages.Nodekit)
local Director = Nodekit.Director

local Loader = {}

-- Настройки. Если блоки появляются, но слишком далеко/близко - меняй PositionScale
-- (в GD 1 блок = 30 единиц; если в игре 1 блок = 1 стад, поставь 1/30).
Loader.Config = {
    PositionScale = 1,
    PositionOffsetX = 0,
    PositionOffsetY = 0,
    Debug = true,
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

-- ВАЖНО: раньше тут делалось levelSettings.colorChannels = {} - это стирало
-- все дефолтные каналы, и если setColorChannelData не срабатывал, фон оставался
-- белым. Теперь дефолтные каналы НЕ удаляются, а перезаписываются поверх.
local function applyColors(level, info)
    local levelSettings = level.levelSettings

    if type(levelSettings) ~= "table" then
        return
    end

    if type(levelSettings.colorChannels) ~= "table" then
        levelSettings.colorChannels = {}
    end

    local applied, failed = 0, 0

    for _, colorEntry in ipairs(info.colors or {}) do
        local properties = colorEntry.properties or {}
        local colorId = number(colorEntry.id or getProperty(properties, 6), nil)

        if colorId then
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
                copyColor = copiedColorId > 0,
                copiedChannelId = copiedColorId,
                copyOpacity = enabled(getProperty(properties, 17)),
            }

            if hsv then
                channelData.hue = hsv[1]
                channelData.saturation = hsv[2]
                channelData.brightness = hsv[3]
                channelData.useAdditiveSaturation = enabled(hsv[4])
                channelData.useAdditiveBrightness = enabled(hsv[5])
            end

            local viaMethod = false
            if type(level.setColorChannelData) == "function" then
                viaMethod = true
                for property, value in pairs(channelData) do
                    local ok, err = pcall(level.setColorChannelData, level, colorId, property, value)
                    if not ok then
                        viaMethod = false
                        log("setColorChannelData failed for", colorId, property, err)
                        break
                    end
                end
            end

            -- Запасной путь: пишем напрямую в таблицу каналов.
            if not viaMethod then
                local channel = levelSettings.colorChannels[colorId]
                if type(channel) ~= "table" then
                    channel = {}
                    levelSettings.colorChannels[colorId] = channel
                end
                for property, value in pairs(channelData) do
                    channel[property] = value
                end
                failed += 1
            else
                applied += 1
            end
        end
    end

    log("Colors: via method =", applied, "| via fallback =", failed)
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
        [23] = { "targetColorId", "colorId" },
        [28] = { "offsetX", "xOffset" },
        [29] = { "offsetY", "yOffset" },
        [30] = { "easing" },
        [45] = { "fadeIn" },
        [46] = { "hold" },
        [47] = { "fadeOut" },
        [48] = { "pulseMode" },
        [50] = { "copiedChannelId" },
        [51] = { "groupId", "targetGroupId" },
        [56] = { "activateGroup" },
        [62] = { "spawn" },
        [63] = { "delay" },
        [87] = { "multi" },
    }

    for propertyId, fieldNames in pairs(mappings) do
        setExistingValue(triggerData, fieldNames, getProperty(properties, propertyId))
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
    local toolboxId = number(sourceObject.id, nil)

    if not toolboxId then
        return nil, "object has no numeric id"
    end

    local prefab = Block:GetPhysicalBlockFromToolboxId(toolboxId)
    if not prefab then
        return nil, "unknown toolbox id " .. tostring(toolboxId)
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

    objectData.rotation = number(sourceObject.rotation or getProperty(properties, 6), 0)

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

    local mainColor = number(getProperty(properties, 21) or getProperty(properties, 19), nil)
    local detailColor = number(getProperty(properties, 22), nil)
    if mainColor then
        objectData.basecolor_id = mainColor
    end
    if detailColor then
        objectData.detailcolor_id = detailColor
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

    -- Эти шаги не должны ронять весь блок: оборачиваем в pcall.
    local gOk, gErr = pcall(applyGroups, objectData, properties)
    if not gOk then
        log("applyGroups failed for id", toolboxId, gErr)
    end

    local tOk, tErr = pcall(applyTriggerProperties, objectData, properties)
    if not tOk then
        log("applyTriggerProperties failed for id", toolboxId, tErr)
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

function Loader.GetEditor()
    return getEditorInstance()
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

    -- 1) Сначала конвертируем ВСЕ объекты, ничего не трогая в уровне.
    local blocks = {}
    local skipped = 0

    for index, sourceObject in ipairs(source.Gameplay) do
        local success, objectData, reason = pcall(makeBlock, sourceObject)
        if success and objectData then
            blocks[#blocks + 1] = objectData
        else
            skipped += 1
            warn("[LevelLoader] Skipped object #" .. tostring(index)
                .. " (id " .. tostring(sourceObject.id) .. "): "
                .. tostring(success and reason or objectData))
        end
    end

    log("Converted", #blocks, "of", #source.Gameplay, "objects")

    if #source.Gameplay > 0 and #blocks == 0 then
        return false, "No objects could be converted. Check that the exported IDs match this game's Toolbox IDs."
    end

    -- 2) Очищаем и строим. Каждый шаг отдельно, чтобы видеть, где именно падает.
    local function step(name, fn)
        local ok, err = pcall(fn)
        if not ok then
            warn("[LevelLoader] Step '" .. name .. "' failed: " .. tostring(err))
            return false, name .. ": " .. tostring(err)
        end
        log("Step ok:", name)
        return true
    end

    local ok, err

    ok, err = step("clear", function() clearEditorLevel(editor) end)
    if not ok then return false, err end

    ok, err = step("settings", function() applyLevelSettings(level, source.Info) end)
    if not ok then return false, err end

    ok, err = step("colors", function() applyColors(level, source.Info) end)
    if not ok then return false, err end

    ok, err = step("build", function()
        level:buildFromObjectData(blocks)
    end)
    if not ok then return false, err end

    ok, err = step("linker", function() level:reloadLinker() end)
    if not ok then return false, err end

    -- applyLevelSettings вызываем в самом конце, когда настройки и цвета уже записаны.
    ok, err = step("applyLevelSettings", function() level:applyLevelSettings() end)
    if not ok then return false, err end

    editor.currentEditorLayer = 0
    editor.currentRotationOffset = 0

    -- 3) Проверка: реально ли объекты появились в уровне.
    local actual = countObjects(level)
    log("Objects in level after build:", actual)

    if #blocks > 0 and actual == 0 then
        return false, "buildFromObjectData ran, but the level has 0 objects. "
            .. "It probably expects a different data format - send me Level's buildFromObjectData."
    end

    return true, {
        name = source.Info.name or "Unnamed",
        loaded = actual,
        skipped = skipped,
    }
end

return Loader
