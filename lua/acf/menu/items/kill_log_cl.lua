-- Lets players browse the server's kill log by session. The server does the filtering; only
-- matching rows come back.
local ACF = ACF

-- sql.Query results come back as strings for every column, numeric or not.
local function FormatTime(UnixTime)
    UnixTime = tonumber(UnixTime)
    return UnixTime and os.date("%Y-%m-%d %H:%M:%S", UnixTime) or language.GetPhrase("acf.menu.kill_log.unknown")
end

local function FormatCost(Cost)
    Cost = tonumber(Cost)
    return Cost and string.format("%.0f", Cost) or "-"
end

local function FormatSize(Bytes)
    if Bytes >= 1048576 then return string.format("%.1f MB", Bytes / 1048576) end
    if Bytes >= 1024 then return string.format("%.1f KB", Bytes / 1024) end

    return Bytes .. " B"
end

local function RequestSessions()
    net.Start("ACF_KillLog_Sessions")
    net.SendToServer()
end

local function RequestPlayers(Session)
    net.Start("ACF_KillLog_Players")
        net.WriteUInt(Session or 0, 32)
    net.SendToServer()
end

local function RequestQuery(Names, Session)
    net.Start("ACF_KillLog_Query")
        net.WriteString(util.TableToJSON(Names or {}))
        net.WriteUInt(Session or 0, 32)
    net.SendToServer()
end

-- Predicts the server's per-player cooldown (ACF.KillLogQueryCooldown, kill_log_sv.lua) so the
-- button can show progress without waiting on a round trip. Purely cosmetic; the server enforces
-- the real limit.
local NextQueryTime = 0 -- CurTime() we're next allowed to query; persists across menu rebuilds

-- The server starts its cooldown when the query arrives, a bit after we sent it
local CooldownPadding = 1

local QueryChunks = {}

local function CreateMenu(Menu)
    Menu:AddTitle("#acf.menu.kill_log")
    Menu:AddLabel("#acf.menu.kill_log.desc")

    local SessionList = Menu:AddListView()
    SessionList:AddColumn("#acf.menu.kill_log.session")
    SessionList:SetTall(120)

    Menu:AddButton("#acf.menu.kill_log.refresh", RequestSessions)

    local SizeLabel = Menu:AddHelp("")

    local PlayersBase = Menu:AddCollapsible("#acf.menu.kill_log.players", true)
    local PlayerChecks = {}

    local CurrentSession = nil
    local LastNames = {} -- Names used for the query currently on screen, for the kills/deaths split below

    local Queued = nil -- query waiting for the cooldown, the server drops anything sent early

    local function RunQuery(Names, Session)
        if CurTime() < NextQueryTime then
            Queued = { Names = Names or {}, Session = Session }
            return
        end

        Queued = nil
        LastNames = Names or {}
        RequestQuery(LastNames, Session)

        NextQueryTime = CurTime() + ACF.KillLogQueryCooldown + CooldownPadding
    end

    local QueryButton = Menu:AddButton("#acf.menu.kill_log.run", function()
        if not CurrentSession then return end
        if CurTime() < NextQueryTime then return end

        local Selected = {}
        for Name, Check in pairs(PlayerChecks) do
            if IsValid(Check) and Check:GetChecked() then Selected[#Selected + 1] = Name end
        end

        RunQuery(Selected, CurrentSession)
    end)

    function QueryButton:Think()
        local Ready = CurTime() >= NextQueryTime

        self:SetEnabled(Ready)

        if Ready and Queued then RunQuery(Queued.Names, Queued.Session) end
    end

    function QueryButton:PaintOver(w, h)
        local Remaining = NextQueryTime - CurTime()
        if Remaining <= 0 then return end

        local Frac = 1 - (Remaining / (ACF.KillLogQueryCooldown + CooldownPadding))

        surface.SetDrawColor(50, 200, 50, 60)
        surface.DrawRect(0, 0, w * Frac, h)

        draw.SimpleText(string.format("%.0fs", math.ceil(Remaining)), "ACF_Control", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local SummaryList = Menu:AddListView()
    SummaryList:AddColumn("#acf.menu.kill_log.player")
    SummaryList:AddColumn("#acf.menu.kill_log.kills")
    SummaryList:AddColumn("#acf.menu.kill_log.kill_points")
    SummaryList:AddColumn("#acf.menu.kill_log.deaths")
    SummaryList:AddColumn("#acf.menu.kill_log.death_points")
    SummaryList:SetTall(100)

    local KillList = Menu:AddListView()
    KillList:AddColumn("#acf.menu.kill_log.time")
    KillList:AddColumn("#acf.menu.kill_log.attacker")
    KillList:AddColumn("#acf.menu.kill_log.attacker_cost")
    KillList:AddColumn("#acf.menu.kill_log.victim")
    KillList:AddColumn("#acf.menu.kill_log.victim_cost")
    KillList:AddColumn("#acf.menu.kill_log.weapon")

    SessionList.OnRowSelected = function(_, _, Line)
        CurrentSession = Line.Session

        RequestPlayers(CurrentSession)
        RunQuery({}, CurrentSession)
    end

    -- Re-registering on each rebuild just replaces the old handler, which is fine here.
    net.Receive("ACF_KillLog_Sessions", function()
        local Sessions = util.JSONToTable(net.ReadString()) or {}
        local Count = net.ReadUInt(32)
        local Bytes = net.ReadUInt(32)
        local DBSize = net.ReadUInt(32)

        if IsValid(SizeLabel) then
            -- The log lives in SQLite now, so point at the file and estimate the log's share of it
            local Text = string.format(language.GetPhrase("acf.menu.kill_log.size"), string.Comma(Count), FormatSize(Bytes))
            if DBSize > 0 then Text = Text .. string.format(language.GetPhrase("acf.menu.kill_log.size_total"), FormatSize(DBSize)) end

            SizeLabel:SetText(Text)
        end

        if not IsValid(SessionList) then return end

        SessionList:Clear()

        for _, Session in ipairs(Sessions) do
            local Line = SessionList:AddLine(FormatTime(Session))
            Line.Session = Session
        end

        SessionList:SetTall(120) -- Cap the height; the list scrolls internally past this

        if not CurrentSession and Sessions[1] then
            CurrentSession = Sessions[1]

            RequestPlayers(CurrentSession)
            RunQuery({}, CurrentSession)
        end
    end)

    net.Receive("ACF_KillLog_Players", function()
        local Names = util.JSONToTable(net.ReadString()) or {}
        if not IsValid(PlayersBase) then return end

        PlayersBase:ClearAll()
        PlayerChecks = {}

        for _, Name in ipairs(Names) do
            local Check = PlayersBase:AddCheckBox(Name)
            Check:SetValue(true)

            PlayerChecks[Name] = Check
        end
    end)

    net.Receive("ACF_KillLog_Query", function()
        local Last = net.ReadBool()

        QueryChunks[#QueryChunks + 1] = net.ReadData(net.ReadUInt(16))
        if not Last then return end

        local Data = util.Decompress(table.concat(QueryChunks))
        QueryChunks = {}

        local Kills = Data and util.JSONToTable(Data) or {}
        if not IsValid(KillList) then return end

        KillList:Clear()

        -- LastNames empty means "everyone", so treat any name as in scope in that case.
        local NameSet = nil
        if #LastNames > 0 then
            NameSet = {}
            for _, Name in ipairs(LastNames) do NameSet[Name] = true end
        end

        local function InScope(Name)
            return Name ~= nil and (NameSet == nil or NameSet[Name])
        end

        -- Row names come from the explicit selection, or from every known player when "everyone" is selected.
        local RowNames
        if #LastNames > 0 then
            RowNames = LastNames
        else
            RowNames = {}
            for Name in pairs(PlayerChecks) do RowNames[#RowNames + 1] = Name end
            table.sort(RowNames)
        end

        local PlayerStats = {}
        for _, Name in ipairs(RowNames) do
            PlayerStats[Name] = { Kills = 0, KillPoints = 0, Deaths = 0, DeathPoints = 0 }
        end

        local KillCount, KillPoints = 0, 0
        local DeathCount, DeathPoints = 0, 0

        for _, Kill in ipairs(Kills) do
            local Victim = tonumber(Kill.IsDrone) == 1 and language.GetPhrase("acf.menu.kill_log.drone"):format(Kill.Victim) or Kill.Victim
            local Points = tonumber(Kill.VictimCost) or 0

            KillList:AddLine(FormatTime(Kill.Time), Kill.Attacker or "-", FormatCost(Kill.AttackerCost), Victim, FormatCost(Kill.VictimCost), Kill.Inflictor or "-")

            if InScope(Kill.Attacker) then
                KillCount = KillCount + 1
                KillPoints = KillPoints + Points

                local Stats = PlayerStats[Kill.Attacker]
                if Stats then
                    Stats.Kills = Stats.Kills + 1
                    Stats.KillPoints = Stats.KillPoints + Points
                end
            end

            if InScope(Kill.Victim) then
                DeathCount = DeathCount + 1
                DeathPoints = DeathPoints + Points

                local Stats = PlayerStats[Kill.Victim]
                if Stats then
                    Stats.Deaths = Stats.Deaths + 1
                    Stats.DeathPoints = Stats.DeathPoints + Points
                end
            end
        end

        if IsValid(SummaryList) then
            SummaryList:Clear()

            for _, Name in ipairs(RowNames) do
                local Stats = PlayerStats[Name]
                SummaryList:AddLine(Name, Stats.Kills, math.Round(Stats.KillPoints), Stats.Deaths, math.Round(Stats.DeathPoints))
            end

            SummaryList:AddLine("#acf.menu.kill_log.total", KillCount, math.Round(KillPoints), DeathCount, math.Round(DeathPoints))
        end

        KillList:SetTall(400) -- Cap the height; the list scrolls internally past this
    end)

    net.Receive("ACF_KillLog_Wipe", function()
        if IsValid(KillList) then KillList:Clear() end
        if IsValid(SummaryList) then SummaryList:Clear() end

        -- The filter list describes players from sessions that no longer exist
        if IsValid(PlayersBase) then
            PlayersBase:ClearAll()
            PlayerChecks = {}
        end

        CurrentSession = nil

        RequestSessions()
    end)

    -- The server checks this again on receive; hiding the button just keeps it out of the way
    if LocalPlayer():IsSuperAdmin() then
        local WipeButton = Menu:AddButton("#acf.menu.kill_log.clear_all", function()
            Derma_Query("#acf.menu.kill_log.clear_query", "#acf.menu.kill_log.clear_title", "#acf.menu.kill_log.clear", function()
                net.Start("ACF_KillLog_Wipe")
                net.SendToServer()
            end, "#acf.menu.kill_log.cancel")
        end)

        WipeButton:SetTextColor(Color(180, 40, 40))
    end

    RequestSessions()
end

ACF.AddMenuItem(401, nil, "#acf.menu.kill_log", "chart_bar", CreateMenu)
