local ACF     = ACF
local Classes = ACF.Classes
local PAGE    = "acf_rack"

local MISSILE_BASE = "ACF.Missiles.BaseMissile"
local RACK_BASE    = "ACF.Racks.BaseRack"

-- Racks the missile can go on, by name
local function GetRackList(Weapon)
	local Result = {}

	for _, Rack in ipairs(Classes.GetSubtypesAsList(RACK_BASE)) do
		if ACF.CanLinkRack(Rack, Weapon) then Result[Classes.GetTypeName(Rack)] = Rack end
	end

	return Result
end

-- MenuHidden classes are spawned by other code (e.g. SWEPs), not mounted on racks
local function GetListed(List)
	local Result = {}

	for ID, Class in pairs(List) do
		if not Class.MenuHidden then Result[ID] = Class end
	end

	return Result
end

local BaseText    = "Caliber : %s\nMass : %s"
local RackText    = BaseText .. "\nCost : %s\nMunitions : %s%s\n"
local MissileText = BaseText .. "\nArming Delay : %ss%s%s"

local function GetMissileText(Data)
	local Seek = Data.SeekCone and ("\nSeek Cone : " .. Data.SeekCone * 2 .. " degrees") or ""
	local View = Data.ViewCone and ("\nView Cone : " .. Data.ViewCone * 2 .. " degrees") or ""

	return MissileText:format(Data.Caliber .. "mm", ACF.FormatMass(Data.Mass or 10), Data.ArmDelay, Seek, View)
end

-- What a custom missile's sliders add up to, the fixed ones don't show theirs
local function GetDesignText(Weapon, BulletData)
	local Round  = Weapon.Round
	local Thrust = Round.Thrust * ACF.InchToMeter * 0.001 -- in kN
	local Text   = language.GetPhrase("acf.menu.missiles.design_stats")

	return Text:format(math.Round(Weapon.Length, 1), math.Round(BulletData.MuzzleVel), math.Round(Thrust, 2), ACF.FormatMass(BulletData.PropMass), ACF.FormatMass(Round.InertMass))
end

local function GetRackText(Data)
	local Caliber = Data.Caliber and (Data.Caliber .. "mm") or "Any caliber"
	local Protect = Data.ProtectMissile and "\n\nThis rack will protect its payload from getting destroyed." or ""

	local Cost = Data.Cost or Data.MagSize * (Data.CostPerSlot or 1.8) -- Mirrors acf_rack's GetCost

	return RackText:format(Caliber, ACF.FormatMass(Data.Mass or 0), ACF.FormatCost(Cost), Data.MagSize, Protect)
end

local function Build(Menu, Contexts)
	local Rack = Contexts.Rack
	local Ammo = Contexts.Ammo

	local Entries = GetListed(Classes.GetChildren(Classes.GetTypeByName(MISSILE_BASE)))

	Menu:AddTitle("Missile Settings")

	local MissileTypes = Menu:AddComboBox()
	local MissileList  = Menu:AddComboBox()

	local MissileBase    = Menu:AddCollapsible("Missile Information")
	local MissileTitle   = MissileBase:AddTitle()
	local MissileClass   = MissileBase:AddLabel()
	local MissileDesc    = MissileBase:AddLabel()
	local MissilePreview = MissileBase:AddModelPreview(nil, true)
	local MissileDesign  = MissileBase:AddPanel("ACF_Panel")
	local MissileInfo    = MissileBase:AddLabel()

	Menu:AddTitle("Rack Settings")
	Menu:AddPresets(Rack)

	local RackList = Menu:AddComboBox()

	local RackBase    = Menu:AddCollapsible("Rack Information")
	local RackTitle   = RackBase:AddTitle()
	local RackDesc    = RackBase:AddLabel()
	local RackPreview = RackBase:AddModelPreview(nil, true, "Primary")
	local RackInfo    = RackBase:AddLabel()
	local BreechIndex = RackBase:AddComboBox()

	local AmmoList = ACF.CreateAmmoMenu(Menu, Ammo)

	-- Picking one fills in the sliders, the missile doesn't remember which it was
	local function AddDesignList()
		local List = MissileDesign:AddComboBox()
		List:SetValue("#acf.menu.missiles.pick_design")

		local Sorted = table.ClearKeys(ACF.Missiles.Designs)
		table.sort(Sorted, function(A, B) return A.Group .. A.Name < B.Group .. B.Name end)

		for _, Design in ipairs(Sorted) do List:AddChoice(Design.Group .. ": " .. Design.Name, Design) end

		function List:OnSelect(_, _, Design)
			local Round = { Type = Design.AmmoType, Data = { FillerRatio = 1 } }

			ACF.Menu.Copy.ToMenu("acf_ammo", ACF.Missiles.ApplyDesign({ AmmoType = Round, Rounds = { Round }, RoundCounts = { 1 } }, Design))
		end
	end

	-- Length and the split between warhead and motor are with the rest of the round's sliders
	local function AddDesignControls(Class)
		local Weapon = ACF.Menu.SubContext(Ammo, "Weapon")
		local Limits = Class.CaliberLimits
		local Burn   = Weapon:FieldDef("BurnTime").Options

		AddDesignList()

		local Caliber = MissileDesign:AddSlider("#acf.menu.caliber", Limits.Min, Limits.Max, 2)
		Caliber:SetValue(Weapon:Get("Caliber"))

		function Caliber:OnValueChanged(Value)
			Weapon:Set("Caliber", math.Round(Value, 2), true)

			ACF.UpdateAmmoMenu(Menu) -- The round's limits have to be worked out again before anything reads them

			Weapon:Set("Caliber", math.Round(Value, 2))
		end

		local BurnTime = MissileDesign:AddSlider("#acf.menu.missiles.burn_time", Burn.Min, Burn.Max, 2)
		BurnTime:SetValue(Weapon:Get("BurnTime"))

		function BurnTime:OnValueChanged(Value) Weapon:Set("BurnTime", Value) end

		MissileDesign:AddHelp("#acf.menu.missiles.design_help")
	end

	local RackNames

	-- Runs on every change of the round, which custom missiles take their stats from
	local function UpdateMissile()
		local Weapon = Ammo:Get("Weapon")
		local Round  = Ammo:Get("AmmoType")

		if not (Weapon and Weapon.FitsRack and Round.Weapon == Weapon) then return end

		Round:UpdateRoundData()

		local Text = GetMissileText(Weapon)

		if Weapon.IsScalable then
			Text = Text .. "\n" .. GetDesignText(Weapon, Round.BulletData)

			MissilePreview:UpdateShape(Weapon:GetBodyKey(Round.BulletData, "Missile"))
		end

		MissileInfo:SetText(Text)

		-- Only when the racks it fits change, so the selected one stays
		local Racks = GetRackList(Weapon)
		local Names = table.GetKeys(Racks)

		table.sort(Names)

		Names = table.concat(Names, ";")

		if Names == RackNames then return end

		RackNames = Names

		ACF.Menu.LoadClassCombo(RackList, Racks, "MagSize", "Model", PAGE, "rack")

		if Names == "" then RackList:SetValue(language.GetPhrase("acf.menu.missiles.no_racks")) end
	end

	Ammo:OnChange(MissileInfo, nil, UpdateMissile)

	function MissileTypes:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data
		ACF.Menu.SaveClassCombo(PAGE, "group", Data)

		MissileClass:SetText(Data.Description)

		AmmoList:LoadEntries(Data:GetType())
		ACF.Menu.LoadClassCombo(MissileList, GetListed(Classes.GetChildren(Data)), "Caliber", "Model", PAGE, "missile")
	end

	function MissileList:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data
		ACF.Menu.SaveClassCombo(PAGE, "missile", Data)

		-- The missile is the ammo crate's weapon back-reference (drives the round math). Only swap the
		-- nested instance when the missile type actually changes, so a re-select / menu reopen keeps the
		-- configured Guidance/Fuze instead of resetting them to defaults.
		Ammo.Destiny = Data.Destiny or "Missiles"
		local CurWeapon = Ammo:Get("Weapon")
		if not (CurWeapon and CurWeapon.GetType and CurWeapon:GetType() == Data) then
			Ammo:Set("Weapon", { Type = Classes.GetTypeName(Data), Data = {} })
		end

		MissileTitle:SetText(Data.Name)
		MissileDesc:SetText(Data.Description)
		MissilePreview:UpdateModel(Data.Model)
		MissilePreview:UpdateSettings(Data.Preview)

		MissileDesign:ClearTemporal()
		MissileDesign:StartTemporal()
		if Data.IsScalable then AddDesignControls(Data) end
		MissileDesign:EndTemporal()

		ACF.UpdateAmmoMenu(Menu)

		UpdateMissile()
	end

	function RackList:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data
		ACF.Menu.SaveClassCombo(PAGE, "rack", Data)

		Rack:Set("Rack", Classes.GetTypeName(Data))

		RackTitle:SetText(Data.Name)
		RackDesc:SetText(Data.Description)
		RackInfo:SetText(GetRackText(Data))
		RackPreview:UpdateModel(Data.Model)
		RackPreview:UpdateSettings(Data.Preview)

		BreechIndex:Clear()
		if Data.BreechConfigs then
			for Idx, Config in ipairs(Data.BreechConfigs.Locations) do
				BreechIndex:AddChoice("Loaded At: " .. Config.Name, Idx)
			end

			BreechIndex:SetVisible(true)
			function BreechIndex:OnSelect(_, _, Value)
				Rack:Set("BreechIndex", Value)
			end
			BreechIndex:ChooseOptionID(Data.BreechIndex or 1)
		else
			BreechIndex:SetVisible(false)
			Rack:Set("BreechIndex", 1)
		end
	end

	ACF.Menu.LoadClassCombo(MissileTypes, Entries, "ID", "Model", PAGE, "group")
end

--- Whether serialized ammo crate data is for a missile
function ACF.Menu.IsMissileAmmo(Data)
	local Weapon = Data.Weapon
	local Type   = Classes.GetTypeByName(istable(Weapon) and Weapon.Type or Weapon)

	return Type ~= nil and Classes.IsAssignableTo(Type, Classes.GetTypeByName(MISSILE_BASE))
end

ACF.Menu.RegisterPage({
	ID       = "acf_rack",
	Category = "#acf.menu.weaponry",
	Name     = "#acf.menu.missiles",
	Icon     = "wand",
	Order    = 101,

	Contexts = { Rack = "acf_rack", Ammo = "acf_ammo" },

	AcceptsCopy = function(ClassName, Data)
		return ClassName ~= "acf_ammo" or ACF.Menu.IsMissileAmmo(Data)
	end,

	-- Missile crates remember their ammo per missile group
	PrepareCopy = function(Name, Data, Context)
		if Name ~= "Ammo" then return end

		local Weapon  = Data.Weapon
		local Missile = Classes.GetTypeByName(istable(Weapon) and Weapon.Type or Weapon)

		if Missile then ACF.AmmoMenu.SetScope(Context, Classes.GetBaseClass(Missile)) end
	end,

	Actions = {
		{ Bind = "left",       Context = "Rack", Preview = true, Desc = "Spawn a new missile rack, or update the one you're aiming at." },
		{ Bind = "shift+left", Context = "Ammo", Preview = true, Send = function(...) ACF.AmmoMenu.SendCrate(...) end, Desc = "Spawn a new ammo crate, or update the one you're aiming at." },
		{ Bind = "right",      Commit = "link", Desc = "Select entities, then a rack/crate, to link them (hold R to unlink)." },
	},

	Build = Build,
})

-- Missile crates don't use tracers; suppress the ammo menu's tracer checkbox for them.
hook.Add("ACF_PreCreateTracerControls", "ACF Missiles Remove Tracer Checkbox", function(_, ToolData)
	if ToolData.Destiny == "Missiles" then return false end
end)
