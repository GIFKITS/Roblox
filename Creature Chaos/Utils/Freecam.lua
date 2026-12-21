local freeCam = {}

local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local contextActionService = game:GetService("ContextActionService")

local baseSpeed = 40
local fastMultiplier = 4
local slowMultiplier = 0.25
local sensitivity = 0.25
local smoothness = 14

local enabled = false
local targetPitch, targetYaw = 0, 0
local pitch, yaw = 0, 0
local position = Vector3.zero
local velocity = Vector3.zero
local oldCameraType = Enum.CameraType.Custom
local oldCFrame = CFrame.new()

local function isDown(keyCode: Enum.KeyCode): boolean
	return userInputService:IsKeyDown(keyCode)
end

local function getInput(): Vector3
	if userInputService:GetFocusedTextBox() then
		return Vector3.zero
	end

	local x = (isDown(Enum.KeyCode.D) and 1 or 0) - (isDown(Enum.KeyCode.A) and 1 or 0)
	local y = (isDown(Enum.KeyCode.E) and 1 or 0) - (isDown(Enum.KeyCode.Q) and 1 or 0)
	local z = (isDown(Enum.KeyCode.S) and 1 or 0) - (isDown(Enum.KeyCode.W) and 1 or 0)

	return Vector3.new(x, y, z)
end

local function update(dt: number)
	local camera = workspace.CurrentCamera
	local alpha = 1 - math.exp(-smoothness * dt)

	local looking = userInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	userInputService.MouseBehavior = looking and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default

	if looking then
		local delta = userInputService:GetMouseDelta()
		targetYaw -= math.rad(delta.X * sensitivity)
		targetPitch = math.clamp(targetPitch - math.rad(delta.Y * sensitivity), math.rad(-89), math.rad(89))
	end

	pitch += (targetPitch - pitch) * alpha
	yaw += (targetYaw - yaw) * alpha

	local rotation = CFrame.fromOrientation(pitch, yaw, 0)

	-- движение
	local speed = baseSpeed
	if isDown(Enum.KeyCode.LeftShift) then
		speed *= fastMultiplier
	elseif isDown(Enum.KeyCode.LeftControl) then
		speed *= slowMultiplier
	end

	local input = getInput()
	local targetVelocity = Vector3.zero
	if input.Magnitude > 0 then
		targetVelocity = rotation:VectorToWorldSpace(input.Unit) * speed
	end

	velocity = velocity:Lerp(targetVelocity, alpha)
	position += velocity * dt

	camera.CFrame = CFrame.new(position) * rotation
end

function freeCam:Enable()
	if enabled then
		return
	end
	enabled = true

	local camera = workspace.CurrentCamera
	oldCameraType = camera.CameraType
	oldCFrame = camera.CFrame

	local x, y = camera.CFrame:ToOrientation()
	pitch, yaw = x, y
	targetPitch, targetYaw = x, y
	position = camera.CFrame.Position
	velocity = Vector3.zero

	camera.CameraType = Enum.CameraType.Scriptable

	contextActionService:BindActionAtPriority("FreeCamSink", function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
		Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Space)

	runService:BindToRenderStep("FreeCam", Enum.RenderPriority.Camera.Value + 1, update)
end

function freeCam:Disable()
	if not enabled then
		return
	end
	enabled = false

	runService:UnbindFromRenderStep("FreeCam")
	contextActionService:UnbindAction("FreeCamSink")
	userInputService.MouseBehavior = Enum.MouseBehavior.Default

	local camera = workspace.CurrentCamera
	camera.CameraType = oldCameraType
	camera.CFrame = oldCFrame
end

function freeCam:IsEnabled(): boolean
	return enabled
end

return freeCam
