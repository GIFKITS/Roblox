local module = {}
local collectionService = game:GetService("CollectionService")

function module.removeEsp(name)
	local espTable = collectionService:GetTagged(name and "esp_"..tostring(name) or "esp")
	for _,esp in pairs(espTable) do
		if esp:IsA("Highlight") then esp:Destroy() else esp:RemoveTag("esp_"..tostring(name)) esp:RemoveTag("esp") end
	end
end

function module.addEsp(object: Instance, name, color: Color3)
	if not object or object:HasTag("esp_"..tostring(name)) then return end
	local esp = Instance.new("Highlight", object)
	esp.Name = "esp_"..tostring(name)
	esp.OutlineTransparency = 1
	esp.FillTransparency = 0.5
	esp.FillColor = color or Color3.new(0, 1, 0)
	esp.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	object:AddTag("esp_"..tostring(name))
	object:AddTag("esp")
	esp:AddTag("esp_"..tostring(name))
	esp:AddTag("esp")
end

return module
