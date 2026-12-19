local PlaceId = 10785055221
if getgenv().gifscript then warn("script is already running") return elseif game.PlaceId ~= PlaceId then warn("Invalid Place") return end

getgenv().gifscript = {connections = {}, hooks = {}}
local gifscript = getgenv().gifscript

