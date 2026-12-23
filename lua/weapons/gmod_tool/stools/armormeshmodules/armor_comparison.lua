-- Builds the "Armor Comparison" collapsible grid inside the armor mesh tool's Material Info panel,
-- letting the user pick any two stats and listing every registered armor type's ratio between them,
-- alongside the raw value of the remaining stats.

local Axes = {
	{ Key = "KineticMul",  Label = "KE", FullLabel = "#acf.menu.armormesh.stat.kinetic",  Tooltip = "#acf.menu.armormesh.stat.kinetic_desc" },
	{ Key = "ChemicalMul", Label = "CE", FullLabel = "#acf.menu.armormesh.stat.chemical", Tooltip = "#acf.menu.armormesh.stat.chemical_desc" },
	{ Key = "CostMul",     Label = "$",  FullLabel = "#acf.menu.armormesh.stat.cost",        Tooltip = "#acf.menu.armormesh.stat.cost_desc" },
	{ Key = "HealthMul",   Label = "HP", FullLabel = "#acf.menu.armormesh.stat.health",      Tooltip = "#acf.menu.armormesh.stat.health_desc" },
	{ Key = "Density",     Label = "Rh", FullLabel = "#acf.menu.armormesh.stat.density",                Tooltip = "#acf.menu.armormesh.stat.density_desc" },
	{ Key = "SpallMul",    Label = "Sp", FullLabel = "#acf.menu.armormesh.stat.spall",       Tooltip = "#acf.menu.armormesh.stat.spall_desc" },
}

return function(CostBase, RawList)
	local Numerator   = CostBase:AddComboBox()
	local Denominator = CostBase:AddComboBox()
	local FlipButton  = CostBase:AddButton("#acf.menu.armormesh.flip")

	for _, Axis in ipairs(Axes) do
		Numerator:AddChoice(Axis.FullLabel, Axis, Axis == Axes[1])
		Denominator:AddChoice(Axis.FullLabel, Axis, Axis == Axes[2])
	end

	local CostList

	local function BuildRows(NumKey, DenKey, LeftoverAxes)
		local Rows = {}

		for _, Data in ipairs(RawList) do
			if Data.SuppressLoad then continue end

			local Num = Data[NumKey] or 0
			local Den = Data[DenKey] or 0

			local Row = {
				Name  = language.GetPhrase(Data.ShortName or Data.Name),
				Ratio = Den ~= 0 and (Num / Den) or math.huge,
			}

			for _, Axis in ipairs(LeftoverAxes) do
				Row[Axis.Key] = Data[Axis.Key] or 0
			end

			Rows[#Rows + 1] = Row
		end

		table.SortByMember(Rows, "Ratio", true)

		return Rows
	end

	-- DListView has no way to add/remove columns after creation, so the panel is rebuilt whenever the
	-- selected axes change the set of leftover columns.
	local function RebuildCostList()
		local NumAxis = Numerator:GetOptionData(Numerator:GetSelectedID())
		local DenAxis = Denominator:GetOptionData(Denominator:GetSelectedID())
		if not NumAxis or not DenAxis then return end

		if CostList then CostList:Remove() end

		local LeftoverAxes = {}
		for _, Axis in ipairs(Axes) do
			if Axis ~= NumAxis and Axis ~= DenAxis then
				LeftoverAxes[#LeftoverAxes + 1] = Axis
			end
		end

		CostList = CostBase:AddListView()

		CostList:AddColumn("#acf.menu.armormesh.column.name").Header:SetTooltip("#acf.menu.armormesh.column.name_desc")
		CostList:AddColumn("#acf.menu.armormesh.column.ratio").Header:SetTooltip(language.GetPhrase("acf.menu.armormesh.column.ratio_desc"):format(NumAxis.Label, DenAxis.Label, language.GetPhrase(NumAxis.Tooltip), language.GetPhrase(DenAxis.Tooltip)))

		for _, Axis in ipairs(LeftoverAxes) do
			CostList:AddColumn(Axis.Label).Header:SetTooltip(Axis.Tooltip)
		end

		local Rows = BuildRows(NumAxis.Key, DenAxis.Key, LeftoverAxes)

		for _, Row in ipairs(Rows) do
			local Line = { Row.Name, Row.Ratio }

			for _, Axis in ipairs(LeftoverAxes) do
				Line[#Line + 1] = Row[Axis.Key]
			end

			CostList:AddLine(unpack(Line))
		end
	end

	function Numerator:OnSelect()
		RebuildCostList()
	end

	function Denominator:OnSelect()
		RebuildCostList()
	end

	function FlipButton:DoClick()
		local NumID, DenID = Numerator:GetSelectedID(), Denominator:GetSelectedID()

		Numerator:ChooseOptionID(DenID)
		Denominator:ChooseOptionID(NumID)
	end

	RebuildCostList()
end
