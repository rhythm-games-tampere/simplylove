-- Chart tech by libparity's two-letter codes, the most widespread first, the
-- rarer ones fainter. Needs the engine's Steps:GetTechProfile.

-- false for charts the engine doesn't analyze, and on engines without libparity.
SLTechAvailable = function(steps)
	return steps ~= nil and steps.GetTechProfile ~= nil and steps:IsTechSupported()
end

--- A chart's techs by the measures they are in, then by how often they occur:
--- { {code=, count=, measures=, share=, bins={ {measure, n}, ... }}, ... }.
--- `share` is `measures` over the measures with steps; bins' measures are 1-based.
--- nil while the engine is still analyzing the chart; with queue = false it is
--- only looked up, not queued for analysis. In place of the list, "NotSupported"
--- for a chart the engine doesn't analyze and "Failed" when its analysis failed.
SLTechItems = function(steps, player, queue)
	if not SLTechAvailable(steps) then return "NotSupported" end
	local profile = steps:GetTechProfile(player, queue ~= false)
	if profile == nil then return nil end
	if profile == false then return "Failed" end
	local played = 0
	for _, n in ipairs(steps:GetNotesPerMeasure(player)) do
		if n > 0 then played = played + 1 end
	end
	played = math.max(played, 1)

	local items = {}
	for code, bins in pairs(profile) do
		if #bins > 0 then
			local count = 0
			for _, bin in ipairs(bins) do count = count + bin[2] end
			items[#items+1] = { code=code, count=count, measures=#bins, share=#bins / played, bins=bins }
		end
	end
	table.sort(items, function(a, b)
		if a.measures ~= b.measures then return a.measures > b.measures end
		if a.count ~= b.count then return a.count > b.count end
		return a.code < b.code
	end)
	return items
end

-- SLTechItems for wheel rows, which are set again on every scroll step: results
-- are kept so the engine isn't asked each time.
SLTechLineCache = {}
SLTechLineItems = function(steps, player, queue)
	local key = table.concat({ steps:GetFilename(), steps:GetStepsType(), steps:GetDifficulty(), steps:GetDescription(), player }, "|")
	local items = SLTechLineCache[key]
	if items then return items end
	items = SLTechItems(steps, player, queue)
	if type(items) == "table" then
		local line = {}
		for i, item in ipairs(items) do line[i] = { code=item.code, share=item.share } end
		SLTechLineCache[key] = line
	end
	return items
end

-- Same cut-offs as ArrowCloud: about a third of the techs of ITL charts in each step.
SLTechOpacity = function(share)
	return share >= 0.2 and 1 or share >= 0.06 and 0.65 or 0.35
end

--- What to show in place of a chart's tech when SLTechItems has none to list;
--- nil when it has. `queued` says the chart is being analyzed, not just looked up.
SLTechStatus = function(items, queued)
	if items == nil then return queued and THEME:GetString("TechNotation", "Loading") or "" end
	if type(items) == "string" then return THEME:GetString("TechNotation", items) end
	if #items == 0 then return THEME:GetString("TechNotation", "NoTech") end
end

--- Sets a BitmapText to the tech line ("XO FS BR"), each code at its opacity.
SLTechLine_Set = function(bmt, items)
	bmt:ClearAttributes()
	if type(items) ~= "table" then items = {} end
	local codes = {}
	for i, item in ipairs(items) do codes[i] = item.code end
	bmt:settext(table.concat(codes, " "))
	-- an attribute's color replaces the actor's, so carry it over
	local c = bmt:GetDiffuse()
	for i, item in ipairs(items) do
		bmt:AddAttribute((i - 1) * 3, { Length=2, Diffuse={c[1], c[2], c[3], SLTechOpacity(item.share)} })
	end
end

-- Wheel rows waiting for their chart's tech: [BitmapText] = { steps=, player=, at= }.
-- The engine stops positioning wheel rows while anything inside the wheel is tweening,
-- so a row can't sleep and poll by itself; ScreenSelectMusic overlay/TechWheelPoll.lua
-- does it for all of them from outside the wheel.
SLTechWheelWaiting = {}
