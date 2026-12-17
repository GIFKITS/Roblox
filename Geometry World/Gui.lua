if getgenv().LevelLoaderLoaded then return end
getgenv().LevelLoaderLoaded = true

local FilesFolderName = "DecompiledLevels"
local FileLoadDelay = 0.05

local BoldFont = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold)

local Colors = {
    White = Color3.new(1, 1, 1),
    Gray = Color3.fromRGB(200, 200, 200),
    Blue = Color3.fromRGB(25, 180, 255),
    Green = Color3.fromRGB(25, 255, 0),
    Red = Color3.fromRGB(255, 0, 0),
}

local Loader = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Geometry%20World/Loader.lua"))()

if type(Loader) ~= "table" or type(Loader.Load) ~= "function" then
    getgenv().LevelLoaderLoaded = false
    error("[LevelLoader] Loader.lua did not return a table with Load()")
end

local function Log(message) warn("[LevelLoader] " .. message) end
local function GetFileName(path) return path:match("[^/\\]+$") end

local function FindOrCreateFolder()
    for _, item in ipairs(listfiles("")) do
        local name = isfolder(item) and GetFileName(item)
        if name and name:lower() == FilesFolderName:lower() then return item end
    end

    makefolder(FilesFolderName)
    return FilesFolderName
end

local Folder = FindOrCreateFolder()

local LocalPlayer = game:GetService("Players").LocalPlayer
local GuiParent = game:FindFirstChild("CoreGui") or LocalPlayer:WaitForChild("PlayerGui")

local Connections = {}
local Loading = false
local Refreshing = false
local Selected = nil
local SelectedName = nil

local Gui = Instance.new("ScreenGui")
local FilesHandler = nil
local SelectedTitle = nil

local function CreateButton(text, color, parent, callback, layoutOrder)
    local button = Instance.new("TextButton")
    button.BorderSizePixel = 2
    button.BackgroundColor3 = color
    button.Text = text
    button.TextSize = 14
    button.Size = UDim2.fromOffset(180, 50)
    button.FontFace = BoldFont
    button.LayoutOrder = layoutOrder or 0
    button.Parent = parent

    local connection = button.MouseButton1Click:Connect(callback)
    table.insert(Connections, connection)

    button.AncestryChanged:Connect(function(_, newParent) if newParent == nil then connection:Disconnect() end end)

    return button
end

local function CreateTitle(text, scaled, parent)
    local title = Instance.new("TextLabel")
    title.Size = UDim2.fromOffset(180, 25)
    title.BackgroundTransparency = 1
    title.Text = text
    title.FontFace = BoldFont
    title.TextSize = 20
    title.TextScaled = scaled
    title.Parent = parent

    return title
end

local function CreateListLayout(verticalAlignment, parent)
    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 10)
    layout.FillDirection = Enum.FillDirection.Vertical
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = verticalAlignment
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = parent

    return layout
end

local function Select(source, name)
    Selected = source
    SelectedName = name

    if SelectedTitle then SelectedTitle.Text = "Selected: " .. tostring(name or "") end
end

local function IsValidLevel(source)
    return type(source) == "table" and type(source.Info) == "table" and type(source.Gameplay) == "table"
end

local function AddFile(file)
    local name = GetFileName(file)
    if not name or not name:lower():match("%.lua$") then return end

    local readSuccess, sourceText = pcall(readfile, file)
    if not readSuccess then return Log("Could not read " .. name .. ": " .. tostring(sourceText)) end

    local chunk, compileError = loadstring(sourceText)
    if not chunk then return Log("Compile error in " .. name .. ": " .. tostring(compileError)) end

    CreateButton(name, Colors.Gray, FilesHandler, function()
        local success, source = pcall(chunk)

        if not success then return Log("Error while reading " .. name .. ": " .. tostring(source)) end
        if not IsValidLevel(source) then return Log(name .. " does not return Info and Gameplay tables") end

        Select(source, name)
    end)
end

local function LoadFiles()
    local success, files = pcall(listfiles, Folder)
    if not success then return Log("Could not list level files: " .. tostring(files)) end

    for _, file in ipairs(files) do
        task.wait(FileLoadDelay)
        AddFile(file)
    end
end

local function ClearFileButtons()
    for _, child in ipairs(FilesHandler:GetChildren()) do if child:IsA("TextButton") then child:Destroy() end end
end

local function RefreshFiles()
    if Refreshing then return end
    Refreshing = true

    Select(nil, "")
    ClearFileButtons()
    LoadFiles()

    Refreshing = false
end

local function LoadSelectedLevel()
    if not Selected or Loading then return end
    Loading = true

    Log("Loading " .. tostring(SelectedName))

    local success, loaded, result = pcall(Loader.Load, Selected)

    if not success then
        Log("Error: " .. tostring(loaded))
    elseif not loaded then
        Log(tostring(result))
    else
        Log("Loaded " .. tostring(result.name) .. " | Objects: " .. tostring(result.loaded) .. " | Skipped: " .. tostring(result.skipped))
    end

    Loading = false
end

local function Unload()
    for _, connection in ipairs(Connections) do connection:Disconnect() end
    table.clear(Connections)

    Selected = nil
    SelectedName = nil

    Gui:Destroy()
    getgenv().LevelLoaderLoaded = false

    Log("Unloaded")
end

Gui.Name = "Loader"
Gui.ResetOnSpawn = false
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Gui.DisplayOrder = 100000
Gui.Parent = GuiParent

local Main = Instance.new("Frame")
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.Size = UDim2.fromOffset(400, 250)
Main.BorderSizePixel = 2
Main.BackgroundColor3 = Colors.White
Main.Parent = Gui

local Topbar = Instance.new("TextLabel")
Topbar.AnchorPoint = Vector2.new(0, 1)
Topbar.Size = UDim2.new(1, 0, 0, 50)
Topbar.BorderSizePixel = 2
Topbar.BackgroundColor3 = Colors.White
Topbar.Text = "Loader"
Topbar.FontFace = BoldFont
Topbar.TextSize = 25
Topbar.Parent = Main

local ButtonsHandler = Instance.new("Frame")
ButtonsHandler.AnchorPoint = Vector2.new(1, 0)
ButtonsHandler.Position = UDim2.fromScale(1, 0)
ButtonsHandler.Size = UDim2.fromScale(0.5, 1)
ButtonsHandler.BorderSizePixel = 2
ButtonsHandler.BackgroundColor3 = Colors.White
ButtonsHandler.Parent = Main

CreateListLayout(Enum.VerticalAlignment.Center, ButtonsHandler)
SelectedTitle = CreateTitle("Selected:", true, ButtonsHandler)

FilesHandler = Instance.new("ScrollingFrame")
FilesHandler.Size = UDim2.fromScale(0.5, 1)
FilesHandler.BorderSizePixel = 2
FilesHandler.BackgroundColor3 = Colors.Gray
FilesHandler.AutomaticCanvasSize = Enum.AutomaticSize.Y
FilesHandler.CanvasSize = UDim2.fromScale(0, 0)
FilesHandler.ScrollBarThickness = 2
FilesHandler.Parent = Main

CreateListLayout(Enum.VerticalAlignment.Top, FilesHandler)
CreateTitle("Files:", false, FilesHandler)

CreateButton("Refresh List", Colors.Blue, ButtonsHandler, RefreshFiles, 1)
CreateButton("Load Level", Colors.Green, ButtonsHandler, LoadSelectedLevel, 2)
CreateButton("Unload Script", Colors.Red, ButtonsHandler, Unload, 3)

LoadFiles()
Log("GUI loaded")
