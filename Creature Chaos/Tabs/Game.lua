if not getgenv().gifscript then return end
local gifscript = getgenv().gifscript

-- Modules --

local char = gifscript.char
local freecam = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Utils/Freecam.lua"))()

-- UI --

local fluent = gifscript.ui.lib
local tabs = gifscript.ui.tabs
local tab = tabs.game

-- Auto Win (Human) --

tab:AddSection("Auto Win")

local savedPosition = nil
local autoWinHumanToggle = tab:AddToggle("autoWinHumanToggle", {Title = "Auto Win (Human)", Description = "teleports your character to a safe place", Default = false})

-- Unload --

gifscript.onUnload.Event:Once(function()
	if not autoWinHumanToggle.Value or not savedPosition or not char.checkCharacter() then return end
	char.root.Position = savedPosition
	savedPosition = nil
	char.root.Anchored = false
	freecam:Disable()
end)

-- Connections --

table.insert(gifscript.heartbeat, function(delta)
	if not autoWinHumanToggle.Value and savedPosition and char.checkCharacter() then
		char.root.Position = savedPosition
		savedPosition = nil
		char.root.Anchored = false
		freecam:Disable()
	end
	if not autoWinHumanToggle or savedPosition or not char.checkCharacter() then return end
	freecam:Enable()
	savedPosition = char.root.Position
	char.root.Position = Vector3.new(0, 10000, 0)
	char.root.Anchored = true
end)
