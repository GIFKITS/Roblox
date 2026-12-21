local gifscript = getgenv().gifscript

local char = gifscript.char
local esp = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Creature%20Chaos/Utils/Esp.lua"))()

local mouse = char.player:GetMouse()
local backpack = char.player.Backpack

local runService = game:GetService("RunService")
local players = game:GetService("Players")
local userInput = game:GetService("UserInputService")

local ui = gifscript.ui
local tabs = ui.tabs

local combatTab = tabs.combat

-- Aimbot --

local function getRangedWeapon()
	local character: Model = char.character
	local backpackWeapon = backpack:FindFirstChild("trident") or backpack:FindFirstChild("bow")
	local characterWeapon = character:FindFirstChild("trident") or character:FindFirstChild("bow")
	return backpackWeapon or characterWeapon or nil
end

local function GetMouseCharacter()
	local closest, distance
	for _, player in pairs(players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or player == players.LocalPlayer then continue end

		local pos, visible = workspace.CurrentCamera:WorldToViewportPoint(root.Position)
		local dist = (Vector2.new(pos.X, pos.Y) - Vector2.new(mouse.X, mouse.Y)).Magnitude

		if not visible or (distance and dist >= distance) then continue end
		closest, distance = character, dist
	end
	return closest
end

combatTab:AddSection("Ranged Weapon Aimbot")

local rangedWeaponTitle = combatTab:AddParagraph({Title = "Current Ranged Weapon: nil"})
local aimbotToggle = combatTab:AddToggle("aimbotToggle", {Title = "Aimbot (Ranged Weapons)", Description = "", Default = false})

local selectedCharacter: Model? = nil

-- Unload --

gifscript.onUnload.Event:Connect(function()
	if aimbotToggle.Value and getRangedWeapon() then getRangedWeapon().Enabled = true end
	esp.removeEsp("aimbotSelection")
end)

-- Connections --

table.insert(gifscript.connections, userInput.InputBegan:Connect(function(input, event)
	if event or input.UserInputType ~= Enum.UserInputType.MouseButton1 or not aimbotToggle.Value then return end
	
	local rangedWeapon = getRangedWeapon()
	if not selectedCharacter or not rangedWeapon then return end
	
	local root: BasePart = selectedCharacter:FindFirstChild("HumanoidRootPart")
	if not root then return end
	
	local position = root.Position + root.AssemblyLinearVelocity
	local event: RemoteEvent = rangedWeapon:FindFirstChildOfClass("RemoteEvent")
	
	if not event then return end
	event:FireServer("Hold")
	task.wait(1.1)
	event:FireServer("Fire", position)
end))

table.insert(gifscript.connections, runService.Heartbeat:Connect(function(DeltaTime)
	if not char.checkCharacter() then return end
	
	local rangedWeapon = getRangedWeapon()
	rangedWeaponTitle:SetTitle("Current Ranged Weapon: "..tostring(rangedWeapon))
	
	if not aimbotToggle.Value then
		if rangedWeapon then rangedWeapon.Enabled = true end
		return
	else
		if rangedWeapon then rangedWeapon.Enabled = false end
	end
	
	local newSelected = GetMouseCharacter()
	if newSelected ~= selectedCharacter then esp.removeEsp("aimbotSelection") end
	selectedCharacter = newSelected
	
	esp.addEsp(selectedCharacter, "aimbotSelection", Color3.fromRGB(0, 255, 0))
end))
