local Debug = {}

local FieldColor = Color3.fromRGB(0, 255, 0)
local PathColor = Color3.fromRGB(255, 220, 0)

local Container = Instance.new("Folder")
Container.Name = "PathVisual"
Container.Parent = workspace

local FieldFolder = Instance.new("Folder")
FieldFolder.Name = "Field"
FieldFolder.Parent = Container

local PathFolder = Instance.new("Folder")
PathFolder.Name = "Path"
PathFolder.Parent = Container

local function Mark(Parent: Folder, Frame: CFrame, Size: Vector3, Color: Color3, Shape: Enum.PartType)
	local Part = Instance.new("Part")
	Part.Shape = Shape
	Part.Size = Size
	Part.CFrame = Frame
	Part.Color = Color
	Part.Material = Enum.Material.Neon
	Part.Anchored = true
	Part.CanCollide = false
	Part.CanQuery = false
	Part.CanTouch = false
	Part.Parent = Parent
end

function Debug.DrawField(Manager)
	FieldFolder:ClearAllChildren()

	local Field = Manager.Field
	if not Manager.Debug or not Field or not Field.Positions then return end

	for _,Position in ipairs(Field.Positions) do
		Mark(FieldFolder, CFrame.new(Position + Vector3.new(0, 0.2, 0)), Vector3.one * 0.4, FieldColor, Enum.PartType.Ball)
	end
end

function Debug.DrawPath(Manager)
	PathFolder:ClearAllChildren()
	if not Manager.Debug then return end

	local Waypoints = Manager.Waypoints
	for Index,Point in ipairs(Waypoints) do
		Mark(PathFolder, CFrame.new(Point), Vector3.one * 0.8, PathColor, Enum.PartType.Ball)

		local Previous = Waypoints[Index - 1]
		if Previous then
			Mark(PathFolder, CFrame.lookAt((Previous + Point) / 2, Point), Vector3.new(0.2, 0.2, (Point - Previous).Magnitude), PathColor, Enum.PartType.Block)
		end
	end
end

return Debug
