-- Currently the Density Graph in SSM doesn't work for Courses.
-- Disable the functionality.
if GAMESTATE:IsCourseMode() then return end

local player = ...
local pn = ToEnumShortString(player)
local autoStyle = ThemePrefs.Get("PreferredStyle")=="auto" 

-- Height and width of the density graph.
local height = 64
local width = IsUsingWideScreen() and 286 or 276
if autoStyle then
	width = 352
end
-- In 2-players mode, whether the DensityGraph or PatternInfo is shown
-- Can be toggled by the code "ToggleChartInfo" in metrics.ini
local showPatternInfo = false

local af = Def.ActorFrame{
	InitCommand=function(self)
		self:visible( GAMESTATE:IsHumanPlayer(player) )
		self:xy(_screen.cx-182, _screen.cy+23)
		if autoStyle then
			self:xy(IsUsingWideScreen() and  _screen.cx-170 or  _screen.cx-176, _screen.cy+20):zoom(0.91)
		end
		if player == PLAYER_2 then
			self:addy(autoStyle and height+11 or height+24)
		end

		if IsUsingWideScreen() and not autoStyle then
			self:addx(-5)
		end
	end,
	PlayerJoinedMessageCommand=function(self, params)
		if params.Player == player then
			self:visible(true)
		end
	end,
	PlayerUnjoinedMessageCommand=function(self, params)
		if params.Player == player then
			self:visible(false)
		end
	end,
	PlayerProfileSetMessageCommand=function(self, params)
		if params.Player == player then
			self:queuecommand("Redraw")
		end
	end,
	CodeMessageCommand=function(self, params)
		-- Toggle between the density graph and the pattern info
		if params.Name == "TogglePatternInfo" and params.PlayerNumber == player then
			-- Only need to toggle in versus since in single player modes, both
			-- panes are already displayed.
			if GAMESTATE:GetNumSidesJoined() == 2 then
				showPatternInfo = not showPatternInfo
				self:queuecommand("TogglePatternInfo")
			end
		end
	end,
}

-- Background quad for the density graph
af[#af+1] = Def.Quad{
	InitCommand=function(self)
		self:diffuse(color("#1e282f")):zoomto(width, height)
		if ThemePrefs.Get("RainbowMode") then
			self:diffusealpha(0.9)
		end
		if ThemePrefs.Get("VisualStyle") == "Technique" then
			self:diffusealpha(0.5)
		end
	end
}

af[#af+1] = Def.ActorFrame{
	Name="ChartParser",
	-- Hide when scrolling through the wheel. This also handles the case of
	-- going from song -> folder. It will get unhidden after a chart is parsed
	-- below.
	CurrentSongChangedMessageCommand=function(self)
		self:playcommand("Hide")
	end,
	["CurrentSteps"..pn.."ChangedMessageCommand"]=function(self)
		local steps = GAMESTATE:GetCurrentSteps(player)
		if steps then
			ParseChartInfo(steps, pn)
			self:playcommand("Show")
		end

		-- Computing the GrooveStats hash requires parsing the simfile, which is
		-- expensive. Debounce it so that scrolling through the wheel doesn't
		-- parse every chart we pass over, only the one we settle on.
		-- Only needed for GrooveStats score/leaderboard lookups.
		self:stoptweening()
		self:sleep(0.4)
		self:queuecommand("ComputeHash")
	end,
	ComputeHashCommand=function(self)
		local steps = GAMESTATE:GetCurrentSteps(player)
		if steps then
			ComputeChartHash(steps, pn)
			MESSAGEMAN:Broadcast("ChartParsed")
		end
	end,
	ShowCommand=function(self)
		if GAMESTATE:GetCurrentSong() and
				GAMESTATE:GetCurrentSteps(player) then
			self:playcommand("Redraw")
		else
			self:playcommand("Hide")
		end
	end
}

local af2 = af[#af]

-- The Density Graph itself. It already has a "RedrawCommand".
af2[#af2+1] = NPS_Histogram(player, width, height)..{
	Name="DensityGraph",
	OnCommand=function(self)
		self:addx(-width/2):addy(height/2)
	end,
	HideCommand=function(self)
		self:visible(false)
	end,
	RedrawCommand=function(self)
		self:visible(not showPatternInfo)
	end,
	TogglePatternInfoCommand=function(self)
		self:visible(not showPatternInfo)
	end
}
-- Don't let the density graph parse the chart.
-- We do this in parent actorframe because we want to "stall" before we parse.
af2[#af2]["CurrentSteps"..pn.."ChangedMessageCommand"] = nil

-- The Peak NPS text
local peakNPSText = THEME:GetString(Branch.GameplayScreen(), "PeakNPS")
af2[#af2+1] = LoadFont("Common Normal")..{
	Name="NPS",
	Text=peakNPSText..": ",
	InitCommand=function(self)
		self:horizalign(left):zoom(0.8):maxwidth(133)
		if player == PLAYER_1 then
			self:addx(36):addy(-41)
		else
			self:addx(-143):addy(-41)
		end
		-- We want black text in Rainbow mode except during HolidayCheer(), white otherwise.
		self:diffuse((ThemePrefs.Get("RainbowMode") and not HolidayCheer()) and {0, 0, 0, 1} or {1, 1, 1, 1})
	end,
	HideCommand=function(self)
		self:settext(peakNPSText..": ")
		self:visible(false)
	end,
	RedrawCommand=function(self)
		local streamMeasures, breakMeasures = GetTotalStreamAndBreakMeasures(pn)
		local totalMeasures = streamMeasures + breakMeasures
		local percentageText = "" 
		if streamMeasures ~= 0 then
			percentageText = string.format(" (%0.1f%%)", --[[streamMeasures, totalMeasures,]] streamMeasures/totalMeasures*100)
		end

		if SL[pn].Streams.PeakNPS ~= 0 then
			self:settext((peakNPSText..": %.1f"):format(SL[pn].Streams.PeakNPS * SL.Global.ActiveModifiers.MusicRate) .. percentageText)
			self:visible(not showPatternInfo)
		end
	end,
	TogglePatternInfoCommand=function(self)
		self:visible(not showPatternInfo)
	end
}

-- Breakdown
af2[#af2+1] = Def.ActorFrame{
	Name="Breakdown",
	InitCommand=function(self)
		local actorHeight = 17
		self:addy(height/2 - actorHeight/2)
	end,
	HideCommand=function(self)
		self:visible(false)
	end,
	RedrawCommand=function(self)
		self:visible(not showPatternInfo)
	end,
	TogglePatternInfoCommand=function(self)
		self:visible(not showPatternInfo)
	end,
	Def.Quad{
		InitCommand=function(self)
			local bgHeight = 17
			self:diffuse(color("#000000")):zoomto(width, bgHeight):diffusealpha(0.5)
		end
	},

	LoadFont("Common Normal")..{
		Text="",
		Name="BreakdownText",
		InitCommand=function(self)
			local textZoom = 0.8
			self:maxwidth(width/textZoom):zoom(textZoom)
		end,
		HideCommand=function(self)
			self:settext("")
		end,
		RedrawCommand=function(self)
			local textZoom = 0.8

			self:settext(GenerateBreakdownText(pn, 0))
			local minimization_level = 1
			while self:GetWidth() > (width/textZoom) and minimization_level < 4 do
				self:settext(GenerateBreakdownText(pn, minimization_level))
				minimization_level = minimization_level + 1
			end
		end,
	}
}

af2[#af2+1] = Def.ActorFrame{
	Name="PatternInfo",
	InitCommand=function(self)
		if GAMESTATE:GetNumSidesJoined() == 2 then
			self:y(0)
		else
			self:y((autoStyle and 74 or 88) * (player == PLAYER_1 and 1 or -1))
		end
		self:visible(GAMESTATE:GetNumSidesJoined() == 1)
	end,
	PlayerJoinedMessageCommand=function(self, params)
		self:visible(GAMESTATE:GetNumSidesJoined() == 1)
		if GAMESTATE:GetNumSidesJoined() == 2 then
			self:y(0)
		else
			self:y((autoStyle and 74 or 88) * (player == PLAYER_1 and 1 or -1))
		end
	end,
	PlayerUnjoinedMessageCommand=function(self, params)
		self:visible(GAMESTATE:GetNumSidesJoined() == 1)
		if GAMESTATE:GetNumSidesJoined() == 2 then
			self:y(0)
		else
			self:y((autoStyle and 74 or 88) * (player == PLAYER_1 and 1 or -1))
		end
	end,
	TogglePatternInfoCommand=function(self)
		self:visible(showPatternInfo)
	end,

	-- Background for the additional chart info.
	-- Only shown in 1 Player mode
	Def.Quad{
		InitCommand=function(self)
			self:diffuse(color("#1e282f")):zoomto(width, height)
			if ThemePrefs.Get("VisualStyle") == "Technique" then
				self:diffusealpha(0.5)
			end
		end,
	}
}

local af3 = af2[#af2]

-- Waits for the wheel to rest on a chart: queueing and drawing every chart
-- scrolled past costs frames.
af3.RedrawCommand = function(self)
	self:stoptweening():sleep(0.15):queuecommand("TechPoll")
end
af3.TechPollCommand = function(self)
	local steps = GAMESTATE:GetCurrentSteps(player)
	if not steps then return end
	SL[pn].Streams.TechItems = SLTechItems(steps, player)
	self:playcommand("DrawTech")
	if SL[pn].Streams.TechItems == nil then self:sleep(0.25):queuecommand("TechPoll") end
end

-- Tech lanes: a cell per measure, placed in time like the density graph's.
local MaxLanes = 6
local LanePad = 3
local LaneGap = 2
local LabelZoom = 0.45
local CellColor = {0, 0.678, 0.753}

local lanes = Def.ActorFrame{
	Name="TechLanes",
	InitCommand=function(self)
		self:xy(-width/2, -height/2)
	end,
	HideCommand=function(self)
		self:visible(false)
	end,
	RedrawCommand=function(self)
		self:visible(false)
	end,
	DrawTechCommand=function(self)
		local song = GAMESTATE:GetCurrentSong()
		local steps = GAMESTATE:GetCurrentSteps(player)
		local items = {}
		local techItems = SL[pn].Streams.TechItems
		for i, item in ipairs(type(techItems) == "table" and techItems or {}) do
			if i > MaxLanes then break end
			items[i] = item
		end
		self:visible(song ~= nil and steps ~= nil and #items > 0)
		if not self:GetVisible() then return end

		local timing = steps:GetTimingData()
		local first = math.min(timing:GetElapsedTimeFromBeat(0), 0)
		local last = song:GetLastSecond()
		local x = function(measure)
			local t = timing:GetElapsedTimeFromBeat((measure - 1) * 4)
			return clamp(scale(t, first, last, 0, width), 0, width)
		end

		local n = #items
		local h = math.min(10, math.floor((height - 2*LanePad - LaneGap*(n-1)) / n))
		local top = (height - n*h - LaneGap*(n-1)) / 2
		local laneMax = 1
		for _, item in ipairs(items) do
			for _, bin in ipairs(item.bins) do laneMax = math.max(laneMax, bin[2]) end
		end

		local verts = {}
		local quad = function(x0, x1, y, c)
			verts[#verts+1] = {{x0, y, 0}, c}
			verts[#verts+1] = {{x1, y, 0}, c}
			verts[#verts+1] = {{x1, y + h, 0}, c}
			verts[#verts+1] = {{x0, y + h, 0}, c}
		end
		for i, item in ipairs(items) do
			local y = top + (i-1) * (h + LaneGap)
			quad(0, width, y, {1, 1, 1, 0.05})
			for _, bin in ipairs(item.bins) do
				local x0 = x(bin[1])
				local c = {CellColor[1], CellColor[2], CellColor[3], 0.35 + 0.65 * bin[2] / laneMax}
				quad(x0, math.max(x(bin[1] + 1), x0 + 1), y, c)
			end
		end
		self:GetChild("Cells"):SetNumVertices(#verts):SetVertices(verts)

		for i = 1, MaxLanes do
			local label = self:GetChild("Lane"..i)
			label:visible(i <= n)
			if i <= n then
				label:y(top + (i-1) * (h + LaneGap) + h/2)
				label:GetChild("Code"):settext(items[i].code)
				label:GetChild("Count"):settext(items[i].count)
				for _, side in ipairs({"Code", "Count"}) do
					local text = label:GetChild(side)
					label:GetChild(side.."Bg"):zoomto(text:GetZoomedWidth() + 4, h)
				end
			end
		end
	end,

	Def.ActorMultiVertex{
		Name="Cells",
		InitCommand=function(self)
			self:SetDrawState({Mode="DrawMode_Quads"})
		end,
	},
}

for i = 1, MaxLanes do
	lanes[#lanes+1] = Def.ActorFrame{
		Name="Lane"..i,
		Def.Quad{ Name="CodeBg", InitCommand=function(self) self:horizalign(left):diffuse(0, 0, 0, 0.6) end },
		Def.Quad{ Name="CountBg", InitCommand=function(self) self:horizalign(right):x(width):diffuse(0, 0, 0, 0.6) end },
		LoadFont("Common Normal")..{
			Name="Code",
			InitCommand=function(self) self:horizalign(left):x(2):zoom(LabelZoom) end,
		},
		LoadFont("Common Normal")..{
			Name="Count",
			InitCommand=function(self) self:horizalign(right):x(width - 2):zoom(LabelZoom):diffusealpha(0.8) end,
		},
	}
end

af3[#af3+1] = lanes

af3[#af3+1] = LoadFont("Common Normal")..{
	Name="TechStatus",
	InitCommand=function(self) self:zoom(0.8):diffusealpha(0.5) end,
	HideCommand=function(self) self:settext("") end,
	RedrawCommand=function(self) self:settext("") end,
	DrawTechCommand=function(self)
		self:settext(SLTechStatus(SL[pn].Streams.TechItems, true) or "")
	end,
}

return af
