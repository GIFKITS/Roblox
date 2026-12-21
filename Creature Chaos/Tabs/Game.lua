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

local savePlatform = Instance.new("Part")
savePlatform.Position = Vector3.new(500, 60, 0)
savePlatform.Anchored = true
savePlatform.Size = Vector3.new(10,1,10)
savePlatform.Transparency = 1

local savedPosition = nil
local autoWinHumanToggle = tab:AddToggle("autoWinHumanToggle", {Title = "Auto Win (Human)", Description = "teleports your character to a safe place", Default = false})

-- Unload --

gifscript.onUnload.Event:Once(function()
	if autoWinHumanToggle.Value and savedPosition then
		if char.checkCharacter() then char.root.CFrame = savedPosition end
		freecam:Disable() savedPosition = nil
	end
end)

-- Connections --

table.insert(gifscript.heartbeat, function(delta)
	if autoWinHumanToggle.Value then
		if not savedPosition then freecam:Enable() savedPosition = char.root.CFrame end
		if char.checkCharacter() then char.root.CFrame = CFrame.new(savePlatform.Position + Vector3.new(0,2,0)) char.root.AssemblyLinearVelocity = Vector3.zero char.root.AssemblyAngularVelocity = Vector3.zero end
	elseif not autoWinHumanToggle.Value and savedPosition then
		if char.checkCharacter() then char.root.CFrame = savedPosition end
		freecam:Disable() savedPosition = nil
	end
end)
