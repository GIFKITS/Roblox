local Gifscript = getgenv().Gifscript
local Char = gifscript.Char

local Pathfinding = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Archives%20Pathfinding/Pathfinding/PathService/Main.lua"))()
local Debug = loadstring(game:HttpGet("https://raw.githubusercontent.com/GIFKITS/Roblox/refs/heads/main/Archives%20Pathfinding/Pathfinding/PathManager/Modules/Debug.lua"))()

local Path = {}

local AgentId, FieldId = "Player", "Main"
local ReachRadius = 1.5
local DeviationLimit = 3
local StallDuration = 1
local CompletionRadius = 4
local TargetTolerance = 1
local RetryDelay = 0.5

local Agent, AgentCharacter = nil, nil
local FieldFrame, FieldSize = nil :: (Vector3 | CFrame)?, nil :: Vector3?
local Rescan, Updating, Computing, Outdated = false, false, false, false
local RetryAt, StallSince = 0, nil :: number?

local FieldOutdatedEvent = Instance.new("BindableEvent")
Path.FieldOutdated = FieldOutdatedEvent.Event

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function DistanceToSegment(Point: Vector3, From: Vector3, To: Vector3): number
	local Segment = To - From
	local Length = Segment:Dot(Segment)
	local Alpha = if Length > 0 then math.clamp((Point - From):Dot(Segment) / Length, 0, 1) else 0
	return (Point - (From + Segment * Alpha)).Magnitude
end

local function Contains(Field, Point: Vector3): boolean
	local Offset, Half = Field.Frame:PointToObjectSpace(Point):Abs(), Field.Size / 2
	return Offset.X <= Half.X and Offset.Y <= Half.Y and Offset.Z <= Half.Z
end

function Path.CurrentlyWalking(self): boolean
	return #self.Waypoints ~= 0 and not self.PathCompleted and self.TargetVector ~= nil and self.Enabled
end

function Path.Stop()
	if Char.CheckCharacter() then Char.Humanoid:MoveTo(Char.Root.Position) end
end

function Path.ResetPath(self, Recompute: boolean?)
	self.Waypoints = {}
	self.WaypointIndex = 0
	self.PathCompleted = false
	StallSince = nil

	if Recompute then self.PrevVector = nil end
	Debug.DrawPath(self)
end

local function RefreshAgent(self)
	if AgentCharacter == Char.Character then return end

	if Agent then Agent:Remove() end
	Agent, AgentCharacter, self.Field = nil, Char.Character, nil
	Path.ResetPath(self, true)

	local Params = table.clone(self.AgentParams)
	Params.Ignore = {Char.Character}
	Params.Humanoid = {HipHeight = Char.Humanoid.HipHeight, RootHeight = Char.Root.Size.Y, WalkSpeed = Char.Humanoid.WalkSpeed}

	Agent = Pathfinding.CreateAgent(AgentId, Params)
	Rescan = true
end

local function RefreshField(self)
	if not Rescan or Updating or not Agent or not FieldFrame then return end

	Rescan, Updating = false, true

	local Current = Agent
	local Success, Field = pcall(Current.CalculateField, Current, FieldId, FieldFrame, FieldSize)

	Updating, Outdated = false, false
	if Agent ~= Current then return end

	self.Field = if Success then Field else nil
	Path.ResetPath(self, true)
	Debug.DrawField(self)
end

function Path.UpdateField(self, Frame: Vector3 | CFrame, Size: Vector3)
	FieldFrame, FieldSize, Rescan = Frame, Size, true

	if Char.CheckCharacter() then RefreshAgent(self) end
	RefreshField(self)
end

function Path.CheckPath(self)
	local Waypoint, Previous = self.Waypoints[self.WaypointIndex], self.Waypoints[self.WaypointIndex - 1]
	if not Path.CurrentlyWalking(self) or not Waypoint or not Previous then
		StallSince = nil
		return
	end

	local Root = Char.Root

	if DistanceToSegment(Root.Position, Previous, Waypoint) > DeviationLimit then
		Path.ResetPath(self, true)
		return
	end

	local Frame = CFrame.new(Root.Position - Agent.RestOffset + Agent.BodyOffset)
	if workspace:Blockcast(Frame, Agent.BodySize, Waypoint - Root.Position, Agent.RayParams) then
		Rescan = true
		Path.ResetPath(self, true)
		return
	end

	if Flat(Root.AssemblyLinearVelocity).Magnitude >= Char.Humanoid.WalkSpeed / 10 then
		StallSince = nil
		return
	end

	StallSince = StallSince or os.clock()
	if os.clock() - StallSince < StallDuration then return end

	Rescan = true
	Path.ResetPath(self, true)
end

function Path.FollowWaypoint(self)
	if not Path.CurrentlyWalking(self) then return end

	if self.WaypointIndex > #self.Waypoints then
		self.PathCompleted = true
		Path.Stop()

		local Action = self.CurrentAction
		if Action then Action.PathCompletedEvent:Fire(Action.Params) end
		return
	end

	local Waypoint, Previous = self.Waypoints[self.WaypointIndex], self.Waypoints[self.WaypointIndex - 1]
	local Offset = Flat(Waypoint - Char.Root.Position)

	if Offset.Magnitude < ReachRadius or (Previous and Offset:Dot(Flat(Waypoint - Previous)) <= 0) then
		self.WaypointIndex += 1
		return
	end

	Char.Humanoid:MoveTo(Waypoint)
end

function Path.ComputePath(self)
	RefreshAgent(self)
	RefreshField(self)

	if not self.TargetVector then
		if #self.Waypoints ~= 0 then Path.Stop() end
		Path.ResetPath(self, true)
		return
	end

	local Field = self.Field
	if not Agent or not Field or Updating or Rescan or Computing or os.clock() < RetryAt then return end

	local Position = Char.Root.Position
	if not Contains(Field, Position) or not Contains(Field, self.TargetVector) then
		if not Outdated then
			Outdated = true
			FieldOutdatedEvent:Fire(Position, self.TargetVector)
		end
		return
	end

	if self.PathCompleted and Flat(Position - self.TargetVector).Magnitude > CompletionRadius then
		Path.ResetPath(self, true)
	end

	if self.PrevVector and (self.PrevVector - self.TargetVector).Magnitude < TargetTolerance then return end

	Computing = true
	self.PrevVector = self.TargetVector

	local Success, Waypoints = pcall(Field.ComputePath, Field, Position, self.TargetVector + Agent.RestOffset)
	Computing = false

	if not Success or not Waypoints or self.Field ~= Field then
		RetryAt = os.clock() + RetryDelay
		Path.ResetPath(self, true)
		return
	end

	self.Waypoints, self.WaypointIndex, self.PathCompleted = Waypoints, 2, false
	Debug.DrawPath(self)
end

return Path
