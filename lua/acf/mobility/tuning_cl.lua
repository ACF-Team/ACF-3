-- The window that sets up a drivetrain, opened on any of its engines or gearboxes. The server does the work.
local MESSAGE = "ACF_Tuning"
local WIDTH   = 400
local HEIGHT  = 520
local RED     = Color(170, 35, 35)
local GREEN   = Color(35, 115, 55)
local YELLOW  = Color(230, 185, 50)
local GAP     = 4

local Window -- The open one

--- @param Speed number # Top speed to set it up for, km/h. 0 only asks whether it can be, which opens the window
--- @param Solution string? # Id of a solution to apply before that
local function Ask(Target, Speed, Resizes, Upgrades, Solution)
	net.Start(MESSAGE)
	net.WriteEntity(Target)
	net.WriteFloat(Speed)
	net.WriteBool(Resizes)
	net.WriteBool(Upgrades)
	net.WriteString(Solution or "")
	net.SendToServer()
end

local ShowAnswer

do -- MARK: Answers
	local function AddButtons(Box, Buttons)
		local Row = Box:AddPanel("Panel")
		Row:SetTall(24)

		for _, Data in ipairs(Buttons) do
			local Button = Row:Add("DButton")
			Button:SetText(Data.Label)
			Button:SetFont("ACF_Control")

			function Button:DoClick()
				local Request = Window.Request

				Ask(Window.Target, Request.Speed, Request.Resizes, false, Data.Id)
			end
		end

		function Row:PerformLayout(W, H)
			local Each = (W + GAP) / #Buttons

			for Index, Button in ipairs(self:GetChildren()) do
				Button:SetPos(math.Round(Each * (Index - 1)), 0)
				Button:SetSize(math.Round(Each - GAP), H)
			end
		end
	end

	local function AddBox(Panel, Title, Lines, Bullet, Back, Front)
		if not Lines[1] then return end

		local Box = Panel:AddPanel("ACF_Panel")
		Box:DockPadding(10, 10, 10, 0)

		function Box:Paint(W, H) draw.RoundedBox(4, 0, 0, W, H, Back) end

		Box:AddTitle(Title):SetTextColor(Front)

		for _, Line in ipairs(Lines) do
			local Label = Box:AddLabel(Bullet .. (Line.Text or Line))
			Label:SetTextColor(Front)

			if Line.Buttons and Line.Buttons[1] then
				Label:DockMargin(0, 0, 0, GAP)

				AddButtons(Box, Line.Buttons)
			end
		end

		Box:AddPanel("Panel"):SetTall(1) -- Keeps a margin below the text
	end

	local function AddTodo(Panel, Todo)
		AddBox(Panel, "You may still need to fix these:", Todo, "• ", YELLOW, color_black)
	end

	--- @param Data table # A Refusal, or lists of what was Done and what is left Todo
	function ShowAnswer(Panel, Data)
		Panel:ClearTemporal()
		Panel:StartTemporal()

		if Data.Refusal then
			AddBox(Panel, Data.Refusal.Title, { Data.Refusal.Text }, "", RED, color_white)
			AddTodo(Panel, Window.Todo or {}) -- Nothing changed

			surface.PlaySound("buttons/button10.wav")
		elseif Data.Done then
			AddBox(Panel, "Changed the following:", Data.Done, "• ", GREEN, color_white)
			AddTodo(Panel, Data.Todo)

			Window.Todo = Data.Todo

			surface.PlaySound("buttons/button14.wav")
		end

		Panel:EndTemporal()
	end
end

do -- MARK: Window
	local function AddSettings(Frame, Data)
		local Panel = Frame:Add("ACF_Panel")
		Panel:Dock(TOP)
		Panel:DockMargin(4, 0, 4, 4)

		local Speed = Panel:AddSlider("Top Speed (km/h)", 20, Data.Most, 0)
		Speed:SetValue(Data.Speed)

		local Resizes = Panel:AddCheckBox("Change gearbox sizes")
		Panel:AddHelp("This is the most efficient, but may not work for all vehicles as it changes mass, cost, and may lead to parts clipping if you don't have enough space.")

		local Upgrades = Panel:AddCheckBox("Upgrade engines to the biggest that fits")

		Frame.Speed   = Speed
		Frame.Resizes = Resizes

		Panel:AddButton("Fix It!", function() Ask(Frame.Target, math.Round(Speed:GetValue()), Resizes:GetChecked(), Upgrades:GetChecked()) end)
		Panel:AddHelp("This feature is experimental!")
	end

	local function Open(Target, Data)
		if IsValid(Window) then Window:Remove() end

		local Frame = g_ContextMenu:Add("DFrame")
		Frame:SetSize(WIDTH, HEIGHT)
		Frame:SetTitle("Fix My Drivetrain")
		Frame:Center()
		Frame:SetSizable(true)
		Frame:MoveToFront()

		Window       = Frame
		Frame.Target = Target

		if Data.Speed then AddSettings(Frame, Data) end -- Without it, it can't be fixed

		local Scroll = Frame:Add("DScrollPanel")
		Scroll:Dock(FILL)

		Frame.List = Scroll:Add("ACF_Panel")
		Frame.List:Dock(TOP)
		Frame.List:DockMargin(4, 0, 4, 0)

		function Frame:Think()
			DFrame.Think(self)

			if not IsValid(self.Target) then self:Remove() end
		end

		ShowAnswer(Frame.List, Data)
	end

	net.Receive(MESSAGE, function()
		local Target = net.ReadEntity()
		local Data   = net.ReadTable()

		if not IsValid(Target) then return end

		if Data.Speed or not IsValid(Window) or Window.Target ~= Target then return Open(Target, Data) end

		if Data.Request and IsValid(Window.Speed) then
			Window.Request = Data.Request
			Window.Speed:SetMax(Data.Most) -- Engines that grew can go faster
			Window.Speed:SetValue(Data.Request.Speed)
			Window.Resizes:SetChecked(Data.Request.Resizes)
		end

		ShowAnswer(Window.List, Data)
	end)

	properties.Add("acf_tuning", {
		MenuLabel = "Fix My Drivetrain",
		Order     = 99997,
		MenuIcon  = "icon16/wrench.png",
		Filter    = function(_, Entity, Player)
			if not IsValid(Entity) or Entity:GetClass() ~= "acf_engine" and Entity:GetClass() ~= "acf_gearbox" then return false end

			return Entity:CPPIGetOwner() == Player
		end,
		Action    = function(_, Entity) Ask(Entity, 0, false, false) end,
	})
end
