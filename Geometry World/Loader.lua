local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Block = require(Shared.Classes.Level.Block)
local ZOrderFinder = require(Shared.Classes.Level.ZOrderFinder)
local Toolbox = require(Shared.Toolbox)
local GDObjectIds = require(Shared.Info.GDObjectIds)
local Nodekit = require(ReplicatedStorage.Packages.Nodekit)
local Director = Nodekit.Director

local Loader = {}

-- GD: 30 единиц = 1 блок, центр первой клетки (15, 15). В игре это (0, 0).
local GD_UNIT = 30
local GD_ORIGIN = 15

-- Цветовые каналы GD -> каналы игры (-3 = BG, -4 = G, 1000 = WHITE и т.д.)
local CHANNEL_MAP = {
    [1000] = -3, [1001] = -4, [1002] = -6, [1003] = -8, [1004] = -7,
    [1005] = -1, [1006] = -2, [1007] = -11, [1009] = -5, [1010] = 1001,
    [1011] = 1000, [1012] = -12, [1013] = -9, [1014] = -10,
}
-- Эти каналы игра считает сама
local FIXED_CHANNELS = { [-1] = true, [-2] = true, [-11] = true, [-12] = true, [1000] = true, [1001] = true }
-- Старое свойство цвета 19 (уровни до 2.0)
local LEGACY_COLORS = { [1] = -1, [2] = -2, [3] = 1, [4] = 2, [5] = -11, [6] = 3, [7] = 4, [8] = -8 }

local Z_LAYER_MAP = {
    [-5] = "B5", [-3] = "B4", [-1] = "B3", [1] = "B2", [3] = "B1",
    [5] = "T1", [7] = "T2", [9] = "T3", [11] = "T4",
}
local SPEED_MAP = { [0] = 2, [1] = 1, [2] = 3, [3] = 4, [4] = 5 }
-- Старые цветовые триггеры GD, у которых канал задан самим ID объекта
local COLOR_TRIGGER_CHANNEL = {
    [29] = -3, [30] = -4, [105] = -7, [221] = 1, [717] = 2,
    [718] = 3, [743] = 4, [744] = -8, [900] = -5, [915] = -6,
}

-- ID, которых нет в таблицах GDObjectIds
local EXTRA_IDS = { [3022] = "TeleportTrigger" }
-- 747: входной портал GD. Выход отдельным объектом не сохраняется,
-- в свойстве 54 лежит только его смещение по высоте.
local TELEPORT_ENTRY_ID = 747
local TELEPORT_EXIT_ID = 2064

local function number(value, fallback)
    return tonumber(value) or fallback
end

local function enabled(value)
    return value == true or value == 1 or value == "1"
end

local function prop(properties, id)
    local value = properties[id]
    if value == nil then
        value = properties[tostring(id)]
    end
    return value
end

local function mapChannel(id)
    id = tonumber(id)
    if not id or id <= 0 then
        return nil
    end
    return CHANNEL_MAP[id] or (id < 1000 and id) or nil
end

-- "h a s a v a sChecked a vChecked"
local function parseHSV(value)
    if type(value) ~= "string" then
        return nil
    end
    local parts = string.split(value, "a")
    if #parts < 3 then
        return nil
    end
    return {
        hue = number(parts[1], 0),
        saturation = number(parts[2], 1),
        brightness = number(parts[3], 1),
        addS = enabled(parts[4]),
        addB = enabled(parts[5]),
    }
end

local function decodeBase64(text)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local out, acc, bits = {}, 0, 0
    for char in string.gmatch((text:gsub("-", "+"):gsub("_", "/")), "[%w%+/]") do
        acc = acc * 64 + string.find(alphabet, char, 1, true) - 1
        bits += 6
        if bits >= 8 then
            bits -= 8
            out[#out + 1] = string.char(math.floor(acc / 2 ^ bits))
            acc %= 2 ^ bits
        end
    end
    return table.concat(out)
end

-- Отдаёт кадр игре, если работаем дольше FRAME_BUDGET секунд подряд
local FRAME_BUDGET = 1 / 120
local lastYield = os.clock()

local function breathe()
    if os.clock() - lastYield >= FRAME_BUDGET then
        task.wait()
        lastYield = os.clock()
    end
end

local function getEditorInstance()
    local success, scene = pcall(function()
        return Director:getInstance():getRunningScene()
    end)
    if not success then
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

local function applyLevelSettings(level, info)
    local header = type(info.raw_header) == "table" and info.raw_header or {}
    local fallback = type(info.settings) == "table" and info.settings or {}
    local settings = level.levelSettings

    local function read(headerKey, settingKey)
        local value = header[headerKey]
        if value == nil and settingKey then
            value = fallback[settingKey]
        end
        return value
    end

    local function set(key, value)
        if value ~= nil then
            settings[key] = value
        end
    end

    local function index(headerKey, settingKey, count)
        local value = tonumber(read(headerKey, settingKey))
        return value and math.clamp(value, 1, count) or nil
    end

    local function flag(headerKey, settingKey)
        local value = read(headerKey, settingKey)
        if value == nil then
            return nil
        end
        return enabled(value)
    end

    local gameMode = tonumber(read("kA2", "gamemode"))
    set("gamemode", gameMode and math.clamp(gameMode + 1, 1, 8))
    set("gameplaySpeed", SPEED_MAP[tonumber(read("kA4", "speed"))])
    set("bgId", index("kA6", "background_id", 59))
    set("gId", index("kA7", "ground_id", 22))
    set("lId", index("kA17", "ground_line_type", 3))

    local font = tonumber(read("kA18", "font"))
    set("fontId", font and math.clamp(font + 1, 1, 62))
    local middleGround = tonumber(read("kA25"))
    set("mgId", middleGround and math.clamp(middleGround, 0, 3))

    set("startMini", flag("kA3", "mini"))
    set("dualMode", flag("kA8", "dual"))
    set("twoPlayer", flag("kA10", "two_player"))
    set("flipGravity", flag("kA11"))
    set("mirrorMode", flag("kA28"))
    local platformer = flag("kA22", "platformer")
    if platformer ~= nil then
        settings.playMode = platformer and 1 or 0
    end
    set("songOffset", tonumber(read("kA13")))
    set("songFadeIn", flag("kA15"))
    set("songFadeOut", flag("kA16"))
end

local function applyColors(level, info)
    -- Сначала те же значения по умолчанию, что и при создании уровня в игре
    level.levelSettings.colorChannels = {}
    local blue = Color3.fromRGB(40, 125, 255)
    local darkBlue = Color3.fromRGB(0, 102, 255)
    level:setColorChannelData("BG", "color", blue)
    level:setColorChannelData("G", "color", darkBlue)
    level:setColorChannelData("G2", "color", darkBlue)
    level:setColorChannelData("MG", "color", blue)
    level:setColorChannelData("MG2", "color", blue)
    level:setColorChannelData("L", "blending", true)
    level:setColorChannelData("OBJ", "color", Color3.new(1, 1, 1))
    level:setColorChannelData("3DL", "color", Color3.new(1, 1, 1))
    level:resetDefaultColorChannels()

    for _, entry in ipairs(info.colors or {}) do
        local p = entry.properties or {}
        local channel = mapChannel(entry.id or prop(p, 6))

        if channel and not FIXED_CHANNELS[channel] then
            local playerColor = number(prop(p, 4), -1)
            local copied = mapChannel(prop(p, 9))
            local data = {
                color = Color3.fromRGB(
                    math.clamp(number(prop(p, 1), 255), 0, 255),
                    math.clamp(number(prop(p, 2), 255), 0, 255),
                    math.clamp(number(prop(p, 3), 255), 0, 255)
                ),
                opacity = math.clamp(number(prop(p, 7), 1), 0, 1),
                blending = enabled(prop(p, 5)),
                pCol1 = playerColor == 1,
                pCol2 = playerColor == 2,
                copyColor = copied ~= nil,
                copiedChannelId = copied or 0,
                copyOpacity = enabled(prop(p, 17)),
            }

            local hsv = parseHSV(prop(p, 10))
            if hsv then
                data.hue = hsv.hue
                data.saturation = hsv.saturation
                data.brightness = hsv.brightness
                data.useAdditiveSaturation = hsv.addS
                data.useAdditiveBrightness = hsv.addB
            end

            level:setColorChannelData(channel, data)
        end
    end
end

local function applyGroups(objectData, p)
    local groups = prop(p, 57)
    if type(groups) == "string" then
        groups = string.split(groups, ".")
    elseif type(groups) ~= "table" then
        groups = {}
    end

    local list = {}
    for _, value in ipairs(groups) do
        list[#list + 1] = tonumber(value)
    end
    local single = tonumber(prop(p, 33))
    if single and single > 0 then
        list[#list + 1] = single
    end

    for _, id in ipairs(list) do
        objectData:AddGroup(id)
        if enabled(prop(p, 34)) then
            objectData:SetGroupParent(id)
        end
    end
end

local function applyTriggerProperties(objectData, gdId, p)
    local data = objectData.triggerData
    if type(data) ~= "table" or next(data) == nil then
        return
    end

    -- Меняем только поля, которые есть у этого триггера
    local function set(key, value)
        if value == nil or data[key] == nil then
            return
        end
        local kind = typeof(data[key])
        if kind == "boolean" then
            data[key] = enabled(value)
        elseif kind == "number" then
            data[key] = number(value, data[key])
        elseif kind == typeof(value) then
            data[key] = value
        end
    end

    set("touch", prop(p, 11))
    set("spawn", prop(p, 62))
    set("multi", prop(p, 87))

    set("duration", prop(p, 10))
    set("group_id", prop(p, 51))
    set("groupId", prop(p, 51))
    set("activate_group", prop(p, 56))
    set("delay", prop(p, 63))
    set("opacity", prop(p, 35))
    set("blending", prop(p, 17))
    set("pcol1", prop(p, 15))
    set("pcol2", prop(p, 16))

    local red, green, blue = prop(p, 7), prop(p, 8), prop(p, 9)
    if red or green or blue then
        set("color", Color3.fromRGB(number(red, 255), number(green, 255), number(blue, 255)))
    end

    local hsv = parseHSV(prop(p, 49))
    if hsv then
        set("hue", hsv.hue)
        set("saturation", hsv.saturation)
        set("brightness", hsv.brightness)
        set("useAdditiveSaturation", hsv.addS)
        set("useAdditiveBrightness", hsv.addB)
    end

    -- Color trigger
    set("id", COLOR_TRIGGER_CHANNEL[gdId] or mapChannel(prop(p, 23)))
    local copied = mapChannel(prop(p, 50))
    if copied then
        set("copy_color", true)
        set("copy_channel_id", copied)
        set("copiedChannelId", copied)
        set("copy_opacity", prop(p, 60))
    end

    -- Pulse trigger
    set("fadeIn", prop(p, 45))
    set("fadein", prop(p, 45))
    set("hold", prop(p, 46))
    set("fadeOut", prop(p, 47))
    set("fadeout", prop(p, 47))
    set("pulseMode", prop(p, 48))
    set("targetType", prop(p, 52))
    set("isExclusive", prop(p, 86))
    if number(prop(p, 52), 0) == 0 then
        set("channelId", mapChannel(prop(p, 51)))
    end
    set("layerTarget", enabled(prop(p, 65)) and 1 or enabled(prop(p, 66)) and 2 or nil)

    -- Easing: в игре список начинается с 1 = None
    local easing = tonumber(prop(p, 30))
    set("easing", easing and easing + 1)
    set("easing_rate", prop(p, 85))

    -- Move: small_step даёт 1/30 блока, это и есть единицы GD
    if data.moveX ~= nil then
        set("small_step", true)
        set("moveX", prop(p, 28))
        set("moveY", prop(p, 29))
        set("lockX_player", prop(p, 58))
        set("lockY_player", prop(p, 59))
        set("lockX_camera", prop(p, 141))
        set("lockY_camera", prop(p, 142))
        set("lockModX", prop(p, 143))
        set("lockModY", prop(p, 144))
        set("centerGroupId", prop(p, 395))
        set("targetPosGroupId", prop(p, 71))
        set("moveMode", enabled(prop(p, 100)) and 1 or nil)
        set("targetAxis", prop(p, 101))
    end

    -- Rotate trigger
    set("degrees", prop(p, 68))
    set("x360", prop(p, 69))
    set("lockObjectRotation", prop(p, 70))
    set("center_id", prop(p, 71))

    -- Start Pos
    local gameMode = tonumber(prop(p, "kA2"))
    set("gamemode", gameMode and gameMode + 1)
    set("gameplay_speed", SPEED_MAP[tonumber(prop(p, "kA4"))])
    set("is_mini", prop(p, "kA3"))
    set("is_dual", prop(p, "kA8"))
    set("flip_gravity", prop(p, "kA11"))
end

local function makeBlock(sourceObject)
    local p = sourceObject.properties or {}
    local gdId = tonumber(sourceObject.id)
    local name = gdId and (GDObjectIds.toDw[gdId] or GDObjectIds.probableToDw[gdId] or EXTRA_IDS[gdId])
    local toolboxId = name and Toolbox.nameIndexed[name]

    if not toolboxId then
        return nil, "нет такого объекта в игре (GD id " .. tostring(sourceObject.id) .. ")"
    end

    local prefab = Block:GetPhysicalBlockFromToolboxId(toolboxId)
    local objectData = prefab and Block.new(toolboxId)
    if not objectData then
        return nil, "нет префаба " .. name
    end

    objectData.position = Vector3.new(
        (number(sourceObject.x, 0) - GD_ORIGIN) / GD_UNIT,
        (number(sourceObject.y, 0) - GD_ORIGIN) / GD_UNIT,
        0
    )
    -- GD крутит по часовой стрелке, игра против
    objectData.rotation = -number(sourceObject.rotation or prop(p, 6), 0) % 360

    local flipX = sourceObject.flipped_x
    if flipX == nil then
        flipX = prop(p, 4)
    end
    local flipY = sourceObject.flipped_y
    if flipY == nil then
        flipY = prop(p, 5)
    end
    objectData.flipX = enabled(flipX) and -1 or 1
    objectData.flipY = enabled(flipY) and -1 or 1

    local scale = number(prop(p, 32), 1)
    objectData.scaleX = number(prop(p, 128), scale)
    objectData.scaleY = number(prop(p, 129), scale)

    local legacy = LEGACY_COLORS[tonumber(prop(p, 19))]
    objectData.basecolor_id = mapChannel(prop(p, 21)) or legacy or objectData.basecolor_id
    objectData.detailcolor_id = mapChannel(prop(p, 22)) or objectData.detailcolor_id

    local flags = 0
    local base = enabled(prop(p, 41)) and parseHSV(prop(p, 43))
    if base then
        objectData.baseHue, objectData.baseSaturation, objectData.baseBrightness = base.hue, base.saturation, base.brightness
        flags += (base.addS and 1 or 0) + (base.addB and 2 or 0)
    end
    local detail = enabled(prop(p, 42)) and parseHSV(prop(p, 44))
    if detail then
        objectData.detailHue, objectData.detailSaturation, objectData.detailBrightness = detail.hue, detail.saturation, detail.brightness
        flags += (detail.addS and 4 or 0) + (detail.addB and 8 or 0)
    end
    objectData.hsvFlags = flags

    objectData.editor_layer = number(prop(p, 20), 0)
    objectData.editor_layer2 = number(prop(p, 61), 0)
    objectData.linkGroup = number(prop(p, 108), 0)

    local layer = Z_LAYER_MAP[tonumber(prop(p, 24))] or prefab:GetAttribute("DefaultZLayer") or "T1"
    local order = tonumber(prop(p, 25)) or prefab:GetAttribute("DefaultZOrder") or 2
    objectData.zorder = ZOrderFinder:findZOrder(layer, order)

    applyGroups(objectData, p)
    applyTriggerProperties(objectData, gdId, p)

    if prop(p, 31) and objectData:GetSpecialValue("text") ~= nil then
        objectData:SetSpecialValue("text", decodeBase64(tostring(prop(p, 31))))
    end
    -- Настройки телепорт-порталов и телепорт-орба
    local targetGroup = tonumber(prop(p, 51))
    if targetGroup and objectData:GetSpecialValue("group_id") ~= nil then
        objectData:SetSpecialValue("group_id", targetGroup)
    end
    if enabled(prop(p, 87)) then
        objectData:SetSpecialValue("multi", true)
    end

    if enabled(prop(p, 96)) then
        objectData:SetExtra("NoGlow")
    end
    if enabled(prop(p, 103)) then
        objectData:SetExtra("HighDetail")
    end
    if enabled(prop(p, 121)) then
        objectData:SetExtra("NoTouch")
    end

    return objectData
end

-- Второй портал пары 747
local function makeTeleportExit(sourceObject)
    local properties = table.clone(sourceObject.properties or {})
    local offset = number(prop(properties, 54), 0)
    if offset == 0 then
        warn("[LevelLoader] У портала 747 нет свойства 54, выход поставлен в ту же точку")
    end

    local exitObject = table.clone(sourceObject)
    exitObject.id = TELEPORT_EXIT_ID
    exitObject.y = number(sourceObject.y, 0) + offset
    exitObject.properties = properties
    return makeBlock(exitObject)
end

local function clearLevel(editor)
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

    local parts = {}
    for part in pairs(level.GameObjects) do
        parts[#parts + 1] = part
    end
    for _, part in ipairs(parts) do
        level:removeObject(part)
        breathe()
    end

    -- Забываем старые пары порталов
    level:reloadLinker()

    -- Старые команды Undo ссылаются на удалённые блоки
    local history = editor.historyManager
    if history then
        table.clear(history.undoStack)
        table.clear(history.redoStack)
        table.clear(history._links)
    end
end

local function build(editor, objects)
    local level = editor.level
    -- Если задан _loadProgress, сама игра делает task.wait() во время постройки,
    -- и блоки появляются постепенно
    level._loadProgress = function() end
    level._loadYieldClock = os.clock()
    local success, errorMessage = pcall(level.buildFromObjectData, level, objects)
    level._loadProgress = nil
    if not success then
        error(errorMessage, 0)
    end
    level:reloadLinker()

    -- Без этого блоки нельзя выделить в редакторе (так делает CreatorScene)
    for part, data in pairs(level.GameObjects) do
        part.CollisionGroup = "EditorSelectable"
        if data:HasTag("HasHitbox") and part:FindFirstChild("Hitbox") then
            part.Hitbox.CollisionGroup = "EditorNonSelectable"
        end
    end

    level:applyLevelSettings()
end

function Loader.GetEditor()
    return getEditorInstance()
end

function Loader.LoadInto(editor, source)
    local level = editor.level
    local blocks = {}
    local skipped, missing = 0, {}
    local pairCount = 0

    for _, sourceObject in ipairs(source.Gameplay) do
        local success, objectData, reason = pcall(makeBlock, sourceObject)
        if success and objectData then
            blocks[#blocks + 1] = objectData

            if tonumber(sourceObject.id) == TELEPORT_ENTRY_ID then
                local made, exitData = pcall(makeTeleportExit, sourceObject)
                if made and exitData then
                    pairCount += 1
                    objectData.pairGroup = pairCount
                    exitData.pairGroup = pairCount
                    blocks[#blocks + 1] = exitData
                else
                    warn("[LevelLoader] Не удалось создать выход портала: " .. tostring(exitData))
                end
            end
        else
            skipped += 1
            local message = tostring(success and reason or objectData)
            missing[message] = (missing[message] or 0) + 1
        end
        breathe()
    end

    for message, count in pairs(missing) do
        warn(("[LevelLoader] Пропущено %d: %s"):format(count, message))
    end

    if #source.Gameplay > 0 and #blocks == 0 then
        return false, "Ни один объект не удалось преобразовать"
    end

    -- Запоминаем старый уровень, чтобы вернуть его при ошибке
    local oldSettings = level.levelSettings
    local oldObjects = {}
    for _, data in pairs(level.GameObjects) do
        oldObjects[#oldObjects + 1] = data
    end

    local success, errorMessage = pcall(function()
        clearLevel(editor)
        level.levelSettings = table.clone(oldSettings)
        applyColors(level, source.Info)
        applyLevelSettings(level, source.Info)
        build(editor, blocks)
        editor.currentEditorLayer = 0
        editor.currentRotationOffset = 0
    end)

    if not success then
        warn("[LevelLoader] Load failed: " .. tostring(errorMessage))
        local restored, restoreError = pcall(function()
            clearLevel(editor)
            level.levelSettings = oldSettings
            build(editor, oldObjects)
        end)
        if not restored then
            warn("[LevelLoader] Restore failed: " .. tostring(restoreError))
        end
        return false, errorMessage
    end

    return true, {
        name = source.Info.name or "Unnamed",
        loaded = #blocks,
        skipped = skipped,
    }
end

function Loader.Load(source)
    if type(source) ~= "table" or type(source.Info) ~= "table" or type(source.Gameplay) ~= "table" then
        return false, "Файл уровня должен возвращать таблицы Info и Gameplay"
    end

    local editor = getEditorInstance()
    if not editor then
        return false, "Editor not found. Open a level in Creator first."
    end
    local level = editor.level
    if not level.__is_editor or not level.__is_editing then
        return false, "The active scene is not an editable level"
    end

    -- Игра подгружает часть модулей (частицы, иконки) прямо во время постройки.
    -- Из потока executor такой require падает, поэтому на время загрузки
    -- ставим identity обычного игрового скрипта (2) и потом возвращаем.
    local setIdentity = setthreadidentity or setidentity or set_thread_identity
    local getIdentity = getthreadidentity or getidentity or get_thread_identity
    local oldIdentity = getIdentity and getIdentity() or 8

    if setIdentity then
        setIdentity(2)
    else
        warn("[LevelLoader] Executor не поддерживает setthreadidentity, сложные уровни могут не загрузиться")
    end

    local success, loaded, result = pcall(Loader.LoadInto, editor, source)

    if setIdentity then
        setIdentity(oldIdentity)
    end

    if not success then
        return false, loaded
    end
    return loaded, result
end

return Loader
