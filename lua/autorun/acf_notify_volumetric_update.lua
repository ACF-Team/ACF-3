if SERVER then return end

local COOKIE_NAME = "acf_notice_volumetric_update_dontshowagain"

if cookie.GetString(COOKIE_NAME, "false") == "true" then return end

local STYLE = [[
	<meta charset="utf-8">
	body { margin: 12px 16px; background: #2b2b2b; color: #dcdcdc; font-family: Arial, sans-serif; font-size: 15px; line-height: 1.4; }
	p { margin: 0 0 12px; }
	ul { margin: 0 0 12px; padding-left: 24px; }
	b { color: #ffc85a; }
	a { color: #64aaff; }
]]

local DESCRIPTION = [=[
<p>{intro}</p>
<p>{volumetrize}</p>
<p>{recommend}</p>
<ul>
	<li><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3769415877">Improved Clipping</a>
		<ul><li>{clipping:<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=2256491552">Proper Clipping</a>} <b>{clipping_warning}</b></li></ul></li>
	<li><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=2840295308">Precision alignment retooled</a>
		<ul><li><b>{replaces:<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=457478322">Precision Alignment</a>}</b></li></ul></li>
	<li><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=2840295308">Primitives</a>
		<ul><li>{primitives}</li></ul></li>
	<li><a href="https://steamcommunity.com/workshop/filedetails/?id=3404950276">Ponder</a>
		<ul><li>{ponder}</li></ul></li>
</ul>
<p>{broken:<a href="https://github.com/ACF-Team/ACF-3/issues">{issue_link}</a>|<a href="https://discord.com/invite/jf4cwarPUG">{discord_link}</a>}</p>
<p>{extra_links}</p>
<ul>
	<li><a href="https://www.youtube.com/watch?v=21tsN1_Zb7I">{video}</a></li>
	<li><a href="https://www.youtube.com/watch?v=F0xmVNCfILk">{tutorial}</a></li>
	<li><a href="https://github.com/ACF-Team/ACF-3/pull/707">{changes}</a></li>
</ul>
]=]

-- {key} is a sentence, {key:a|b} fills its %s with the markup given
local function Fill(Text)
	local Phrase = function(Key) return language.GetPhrase("acf.notice." .. Key) end

	Text = Text:gsub("{([%w_]+)}", Phrase)

	return (Text:gsub("{([%w_]+):(.-)}", function(Key, Args) return Phrase(Key):format(unpack(string.Explode("|", Args))) end))
end

local function ShowNotice()
	local Frame = vgui.Create("DFrame")
	Frame:SetTitle("#acf.notice.title")
	Frame:SetSize(math.max(ScrW() / 2, 600), math.max(ScrH() * 0.65, 450))
	Frame:Center()
	Frame:MakePopup()
	Frame:SetSizable(false)

	local CloseButton = vgui.Create("DButton", Frame)
	CloseButton:SetText("#acf.notice.close")
	CloseButton:SetTall(25)
	CloseButton:DockMargin(4, 4, 4, 4)
	CloseButton:Dock(BOTTOM)

	local HTML = vgui.Create("DHTML", Frame)
	HTML:DockMargin(8, 8, 8, 8)
	HTML:Dock(FILL)
	HTML:AddFunction("acf", "open", gui.OpenURL)

	-- Opens links in the overlay browser instead of navigating the page
	local Script = [[document.addEventListener("click", function(e) {
		var a = e.target.closest("a");
		if (!a) return;
		e.preventDefault();
		acf.open(a.href);
	});]]

	HTML:SetHTML("<style>" .. STYLE .. "</style>" .. Fill(DESCRIPTION) .. "<script>" .. Script .. "</script>")

	-- Any way of closing the window counts as seen
	function Frame:OnClose()
		cookie.Set(COOKIE_NAME, "true")
	end

	function CloseButton:DoClick()
		Frame:Close()
	end
end

-- Shown the first time the player equips one of the ACF tools
hook.Add("Think", "ACF_ShowVolumetricUpdateNotice", function()
	local Player = LocalPlayer()
	if not IsValid(Player) then return end

	local Weapon = Player:GetActiveWeapon()
	if not IsValid(Weapon) or Weapon:GetClass() ~= "gmod_tool" then return end

	local Mode = Weapon:GetMode() -- Nil until the tool gun has networked its mode
	if not Mode or not string.StartWith(Mode, "acf") then return end

	hook.Remove("Think", "ACF_ShowVolumetricUpdateNotice")
	ShowNotice()
end)
