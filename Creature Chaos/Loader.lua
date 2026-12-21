local PlaceId = 10785055221
if getgenv().gifscript then warn("script is already running") return end

-- SETUP --

getgenv().gifscript = {connections = {}, hooks = {}}
local gifscript = getgenv().gifscript

gifscript.onUnload = Instance.new("BindableEvent")
gifscript.unloaded = false

-- MODULES --

local unloader = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Unloader.lua"))
local char = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Utils/Char.lua"))()
gifscript.char = char

-- UI --

local fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local window = fluent:CreateWindow({
	Title = "Creature Chaos",
	SubTitle = "by gifkits",
	TabWidth = 160,
	Size = UDim2.fromOffset(580, 460),
	Acrylic = false,
	Theme = "Darker",
	MinimizeKey = Enum.KeyCode.LeftAlt,
})

local tabs = {
	main = window:AddTab({ Title = "Main", Icon = "home" }),
	combat = window:AddTab({ Title = "Combat", Icon = "sword" }),
	game = window:AddTab({ Title = "Game", Icon = "crown" }),
}

gifscript.ui = {}
gifscript.ui.lib = fluent
gifscript.ui.window = window
gifscript.ui.tabs = tabs

tabs.main:AddButton({Title = "Unload", Description = "unloads script", Callback = function()
	unloader()
end})
table.insert(gifscript.connections, fluent.GUI.Destroying:Connect(function()
	unloader()
end))

fluent:ToggleTransparency(false)
window:SelectTab(1)

-- General Hearbeat --

local runService = game:GetService("RunService")
gifscript.heartbeat = {}

table.insert(gifscript.connections, runService.Heartbeat:Connect(function(delta)
	for _,callback in pairs(gifscript.heartbeat) do callback(delta) end
end))

-- Tabs --

local combat = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Tabs/Combat.lua"))()
--local _game = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Tabs/Game.lua"))()

-- Callback --
warn("Loaded")
