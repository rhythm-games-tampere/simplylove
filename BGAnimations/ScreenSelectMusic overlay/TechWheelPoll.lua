-- Queues and polls for the wheel rows in SLTechWheelWaiting.
local function Clear()
	SLTechWheelWaiting = {}
	SLTechLineCache = {}
end

return Def.Actor{
	InitCommand=function(self)
		Clear()
		self:queuecommand("Poll")
	end,
	OffCommand=Clear,
	CancelCommand=Clear,
	PollCommand=function(self)
		local now = GetTimeSinceStart()
		for bmt, waiting in pairs(SLTechWheelWaiting) do
			if now >= waiting.at then
				local items = SLTechLineItems(waiting.steps, waiting.player)
				if items ~= nil then
					SLTechLine_Set(bmt, items)
					SLTechWheelWaiting[bmt] = nil
				else
					waiting.at = now + 0.25
				end
			end
		end
		self:sleep(0.1):queuecommand("Poll")
	end,
}
