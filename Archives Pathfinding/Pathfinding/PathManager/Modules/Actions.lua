local Actions = {}

function Actions.UpdateAction(self)
	local List = {}

	for _,Action in pairs(self.Actions) do
		table.insert(List, Action)
	end

	table.sort(List, function(A, B)
		return A.Priority > B.Priority
	end)

	for _,Action in ipairs(List) do
		local TargetVector, Params = Action.Callback()
		if not TargetVector then continue end
		
		Action.Params = Params
		self.CurrentAction = Action
		self.TargetVector = TargetVector
		return
	end

	self.CurrentAction = nil
	self.TargetVector = nil
end

function Actions.CreateAction(self, Name: string, Priority: number, Callback: () -> (Vector3?, any?))
	local Action = {Name = Name, Priority = Priority, Callback = Callback}

	Action.PathCompletedEvent = Instance.new("BindableEvent")
	Action.PathCompleted = Action.PathCompletedEvent.Event

	Action.Destroy = function()
		Action.PathCompletedEvent:Destroy()
		self.Actions[Name] = nil

		if self.CurrentAction ~= Action then return end
		self.CurrentAction = nil
		self.TargetVector = nil
		self.PrevVector = nil
		self.ResetPath(true)
	end

	self.Actions[Name] = Action
	return Action
end

return Actions
