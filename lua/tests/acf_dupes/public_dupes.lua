-- Pastes every public dupe on the test server and autotests it. Only the Public Dupe Check workflow runs this, see .github/dupecheck

local DupePath = "data_static/acf_public_dupes/"
local Bot

local function IsDupeCheck() return GetHostName() == "ACF Dupe Check" end

local function Sleep( Seconds )
    local Co = coroutine.running()

    timer.Simple( Seconds, function() coroutine.resume( Co ) end )
    coroutine.yield()
end

-- Dupes save weights under the Improved Weight addon's modifier, which is only on the Workshop
local function RestoreMass()
    if duplicator.EntityModifiers.mass then return end

    duplicator.RegisterEntityModifier( "mass", function( _, Entity, Data )
        local Phys = Entity:GetPhysicsObject()
        if IsValid( Phys ) and Data.Mass then Phys:SetMass( Data.Mass ) end
    end )
end

local function Decode( Name )
    local OK, Dupe = AdvDupe2.Decode( file.Read( DupePath .. Name .. ".txt", "GAME" ) )
    assert( OK, "Could not decode the dupe: " .. tostring( Dupe ) )

    return Dupe
end

-- Chip scan: points a reviewer at Starfall and E2 code worth reading. Finding nothing doesn't prove a chip is safe.
-- "fail" turns the check red, "warn" is only listed
local Libraries = { file = "Files", sql = "SQL", socket = "Sockets", websocket = "Sockets", http = "Web requests" }
local WarnOnly  = { ["Web requests"] = true, ["Web address"] = true, ["Possibly encoded"] = true, ["Calls by name"] = true }

local Functions = {
    Starfall = {
        ["loadURL"] = "Web requests", ["setTextureURL"] = "Web requests", ["concmd"] = "Console commands",
        ["setClipboardText"] = "Clipboard", ["setupPermissionRequest"] = "Permission request",
        ["loadstring"] = "Runs code from strings", ["setfenv"] = "Environment access", ["getfenv"] = "Environment access",
        ["_G"] = "Environment access", ["_ENV"] = "Environment access"
    },
    E2 = { ["runOnFile"] = "Files", ["runOnList"] = "Files", ["runOnHTTP"] = "Web requests", ["concmd"] = "Console commands" }
}

local E2Prefixes = {
    { "^fileLoad", "Files" }, { "^fileRead", "Files" }, { "^fileWrite", "Files" }, { "^fileAppend", "Files" },
    { "^fileList", "Files" }, { "^fileCan", "Files" }, { "^fileName", "Files" }, { "^fileStatus", "Files" },
    { "^fileClk", "Files" }, { "^http%u", "Web requests" },
    { "^remoteUpload", "Uploads code to chips" }, { "^remoteSetCode", "Uploads code to chips" }
}

-- A library counts when it's indexed or passed around, such as "file.read" or "local f = file"
local function IsLibraryUse( Code, Start, Stop )
    local Before = string.sub( Code, math.max( 1, Start - 20 ), Start - 1 )
    local After  = string.sub( Code, Stop, Stop + 40 )

    if not string.find( Before, "[%.:]$" ) and ( string.find( After, "^%s*%.%s*[%a_]" ) or string.find( After, "^%s*%[" ) ) then return true end

    return string.find( Before, "[=%(,{%[]%s*$" ) and not string.find( After, "^%s*=[^=]" )
end

-- Returns { [Label] = { line = first line, count = hits } }
local function ScanCode( Language, Code )
    local Found = {}

    local function Add( Label, Position )
        local Line = select( 2, string.gsub( string.sub( Code, 1, Position ), "\n", "" ) ) + 1
        local Hit  = Found[Label]

        if not Hit then Found[Label] = { line = Line, count = 1 }
        else Hit.count = Hit.count + 1 end
    end

    for Start, Word, Stop in string.gmatch( Code, "()([%a_][%w_]*)()" ) do
        local Label = Functions[Language][Word]

        if Language == "E2" then
            for _, Prefix in ipairs( E2Prefixes ) do
                if string.find( Word, Prefix[1] ) then Label = Prefix[2] end
            end
        elseif Libraries[Word] and IsLibraryUse( Code, Start, Stop ) then
            Label = Libraries[Word]
        end

        if Label then Add( Label, Start ) end
    end

    for Start in string.gmatch( Code, "()[Hh][Tt][Tt][Pp][Ss]?://" ) do Add( "Web address", Start ) end

    if Language == "E2" then
        for Start in string.gmatch( Code, "()\"[^\"\n]*\"%s*%(" ) do Add( "Calls by name", Start ) end
    end

    for Start, Line in string.gmatch( Code, "()([^\n]+)" ) do
        local _, Decimal = string.gsub( Line, "\\%d+", "" )
        local _, Hex     = string.gsub( Line, "\\x%x%x", "" )

        if #Line >= 1000 or Decimal + Hex >= 8 then Add( "Possibly encoded", Start ) end
    end

    return Found
end

local function StarfallFiles( Data )
    if not istable( Data.source ) then
        return Data.files == "" and {} or SF.DecompressFiles( Data.files )
    end

    local Files = {}
    for Name, Code in pairs( Data.source ) do Files[Name] = string.gsub( string.gsub( Code, "\5", "\n" ), "\4", "\"" ) end

    return Files
end

local function E2Files( Data )
    local Files = { [Data._name or "generic"] = string.gsub( string.gsub( Data._original, "\163", "\"" ), "\128", "\n" ) }
    for Name, Code in pairs( Data.inc_files or {} ) do Files[Name] = Code end

    return Files
end

-- Reads every chip's source wherever it sits in the dupe, without running it
local function ScanChips( Saved )
    local Faults, Seen = {}, {}

    local function Report( Language, Files )
        for Name, Code in pairs( Files ) do
            -- The report is rendered as Markdown, so no source code goes in it and names are stripped down
            local File = string.gsub( tostring( Name ), "[^%w %._/%-]", "?" )

            for Label, Hit in pairs( ScanCode( Language, Code ) ) do
                Faults[#Faults + 1] = {
                    id       = "Chip: " .. Label,
                    optional = WarnOnly[Label] or false,
                    count    = Hit.count,
                    message  = "Line " .. Hit.line,
                    entity   = Language .. " " .. File
                }
            end
        end
    end

    local function Walk( Table )
        if Seen[Table] then return end
        Seen[Table] = true

        if istable( Table.starfall ) then Report( "Starfall", StarfallFiles( Table.starfall ) ) end
        if isstring( Table._original ) then Report( "E2", E2Files( Table ) ) end

        for _, Value in pairs( Table ) do
            if istable( Value ) then Walk( Value ) end
        end
    end

    local OK, Error = pcall( Walk, Saved )
    if not OK then
        Faults[#Faults + 1] = { id = "Chip: Not scanned", optional = false, count = 1, message = tostring( Error ) }
    end

    return Faults
end

-- The workflow lists the dupes to check, or "all"
local function GetDupes()
    local Dupes = {}
    local List = string.Trim( file.Read( "data_static/acf_dupecheck.txt", "GAME" ) or "all" )
    local Only = List ~= "all" and {}

    for _, Name in ipairs( Only and string.Explode( " ", List ) or {} ) do Only[Name] = true end
    local _, Packs = file.Find( DupePath .. "*", "GAME" )

    for _, Pack in ipairs( Packs ) do
        local Info = util.JSONToTable( file.Read( DupePath .. Pack .. "/pack.json", "GAME" ) or "" )

        for _, Dupe in ipairs( Info and Info.dupes or {} ) do
            local Name = Pack .. "/" .. Dupe.path
            if not Only or Only[Name] then Dupes[#Dupes + 1] = Name end
        end
    end

    return Dupes
end

-- A baseplate that suppresses more tests than this fails the check, so they can't all be switched off
local MaxSuppressed = 5

-- Lists the autotest faults of every baseplate, skipping the tests the dupe suppresses
local function Autotest( Ents )
    local Faults, Baseplates = {}, 0

    for _, Ent in pairs( Ents ) do
        if not IsValid( Ent ) or Ent:GetClass() ~= "acf_baseplate" then continue end

        Baseplates = Baseplates + 1

        local Suppressed = ACF.GetBaseplateSuppressedTests( Ent )
        local IDs        = table.GetKeys( Suppressed )

        if #IDs > MaxSuppressed then
            table.sort( IDs )
            Faults[#Faults + 1] = { id = "Suppressed tests", optional = false, count = #IDs, message = table.concat( IDs, ", " ) }
        end

        for _, Result in ipairs( ACF.RunAllBaseplateAutotests( Ent, Suppressed ) ) do
            if Result.OK then continue end

            local List = istable( Result.Results ) and Result.Results

            local First = List and List[1]
            local On    = First and IsValid( First.Ent ) and First.Ent

            Faults[#Faults + 1] = {
                id       = Result.Test.ID,
                optional = Result.Test.Severity == ACF.AutotestSeverity.Optimizational,
                count    = List and #List or 1,
                message  = First and First.Msg or tostring( Result.Results ),
                entity   = On and On:GetClass() .. " " .. tostring( On:GetModel() ) or nil
            }
        end
    end

    return Faults, Baseplates
end

-- Splits a cost breakdown into the dupe browser's three bars. Crew, chips and baseplates count towards none of them
local Mobility = { acf_engine = true, acf_gearbox = true, acf_fueltank = true, acf_exhaust = true, acf_waterjet = true }
local Neither  = { acf_crew = true, acf_baseplate = true, acf_receiver = true }

local function Split( Breakdown )
    local Parts = { firepower = 0, mobility = 0, armor = Breakdown["**ARMOR"] or 0 } -- Includes the baseplate's armor

    for Class, Cost in pairs( Breakdown ) do
        if Mobility[Class] then Parts.mobility = Parts.mobility + Cost
        elseif string.StartsWith( Class, "acf_" ) and not Neither[Class] then Parts.firepower = Parts.firepower + Cost end
    end

    for Name, Cost in pairs( Parts ) do Parts[Name] = math.Round( Cost, 2 ) end

    return Parts
end

-- What the dupe browser lists on a hovered tile
local PartClasses = {
    acf_turret_gyro = true, acf_turret_computer = true, acf_autoloader = true, acf_radar = true, acf_irst = true, acf_optic = true
}

-- Adds to the count of the entry with a name, which is created if the list doesn't have it, and returns the entry
local function Tally( List, Name, Count )
    for _, Entry in ipairs( List ) do
        if Entry.name == Name then
            Entry.count = Entry.count + Count

            return Entry
        end
    end

    local Entry = { name = Name, count = Count }
    List[#List + 1] = Entry

    return Entry
end

local function TallyWeapon( Weapons, Name, Count, Caliber )
    local Weapon = Tally( Weapons, Name, Count )
    Weapon.ammo, Weapon.caliber = Weapon.ammo or {}, Caliber

    return Weapon
end

local function GunName( Gun ) return string.gsub( Gun.ShortName, "mm", "" ) end

-- Lists the crate's rounds under the weapon it feeds. Each ammo type shows the figures of its best penetrating round
local function AddCrate( Weapons, Crate )
    local Linked = next( Crate.Weapons )
    if not IsValid( Linked ) or Crate.Weapon == "ACF.Guns.SmokeLauncher" then return end

    -- Such as ACF.Missiles.AntiTankGuided.9M133
    local Group, Missile = string.match( Crate.Weapon, "^(ACF%.Missiles%..+)%.([^%.]+)$" )
    local Weapon = Missile and TallyWeapon( Weapons, Missile .. " " .. ACF.Classes.GetTypeByName( Group ).ID, 0, 0 )
        or TallyWeapon( Weapons, GunName( Linked ), 0, Linked.Caliber )

    for _, Kind in ipairs( Crate.RoundKinds ) do -- A crate can hold a mix
        local Display = Kind.Ammo:GetDisplayData( Kind.BulletData )
        local Type    = string.match( ACF.Classes.GetTypeName( Kind.Ammo:GetType() ), "[^%.]+$" )
        local Round   = Tally( Weapon.ammo, Type, Kind.Target )
        local Pen     = math.Round( Display.MaxPen or 0 )

        if Pen >= ( Round.pen or 0 ) then
            Round.pen      = Pen > 0 and Pen or nil
            Round.blast    = Display.BlastRadius and math.Round( Display.BlastRadius, 1 )
            Round.velocity = not Missile and math.Round( Kind.BulletData.MuzzleVel ) or nil
        end
    end
end

local function IsIdleGyro( Ent )
    return Ent:GetClass() == "acf_turret_gyro" and not ( IsValid( Ent.Turret ) or IsValid( Ent["Turret-H"] ) or IsValid( Ent["Turret-V"] ) )
end

local function GetFeatures( Ents )
    local Weapons, Parts, Crew = {}, {}, {}

    for _, Ent in pairs( Ents ) do
        if not IsValid( Ent ) or IsIdleGyro( Ent ) then continue end

        local Class   = Ent:GetClass()
        local IsSmoke = Class == "acf_gun" and Ent.Class == "ACF.Guns.SmokeLauncher"

        if IsSmoke or PartClasses[Class] then Tally( Parts, Ent.Name or "Autoloader", 1 ).model = Ent:GetModel()
        elseif Class == "acf_gun" then TallyWeapon( Weapons, GunName( Ent ), 1, Ent.Caliber )
        elseif Class == "acf_ammo" then AddCrate( Weapons, Ent )
        elseif Class == "acf_crew" then Tally( Crew, Ent.CrewType.Name, 1 ) end
    end

    -- Sorted, so an unchanged dupe always reads the same
    table.SortByMember( Parts, "name", true )
    table.SortByMember( Crew, "name", true )
    table.sort( Weapons, function( A, B )
        if A.caliber ~= B.caliber then return A.caliber > B.caliber end

        return A.name < B.name
    end )

    for _, Weapon in ipairs( Weapons ) do table.SortByMember( Weapon.ammo, "name", true ) end

    return { weapons = Weapons, parts = Parts, crew = Crew }
end

-- Returns the point cost, the physical mass in kg and the cost split
local function Measure( Ents )
    local List, Weight = {}, 0

    for _, Ent in pairs( Ents ) do
        if not IsValid( Ent ) then continue end

        local Phys = Ent:GetPhysicsObject()
        if IsValid( Phys ) then Weight = Weight + Phys:GetMass() end
        List[#List + 1] = Ent
    end

    local Cost, Breakdown = ACF.Contraption.CostSystem.CalcCostsFromEnts( List )

    return math.Round( Cost, 2 ), math.Round( Weight ), Split( Breakdown )
end

-- Links, crew and primitives settle over a few seconds, so wait until the numbers stop moving
local function MeasureSettled( Ents )
    local Cost, Weight, Parts = Measure( Ents )
    local Stable = 0

    for _ = 1, 20 do
        Sleep( 1 )

        local NewCost, NewWeight, NewParts = Measure( Ents )
        Stable = ( NewCost == Cost and NewWeight == Weight ) and Stable + 1 or 0
        Cost, Weight, Parts = NewCost, NewWeight, NewParts

        if Stable >= 3 then break end
    end

    return Cost, Weight, Parts, Stable >= 3
end

local function GetMissing( Ents, Saved )
    local Missing = {}

    for Index, Data in pairs( Saved ) do
        if not IsValid( Ents[Index] ) then Missing[#Missing + 1] = Data.Class .. " " .. tostring( Data.Model ) end
    end

    return Missing
end

local Cases = {}

for _, Name in ipairs( GetDupes() ) do
    Cases[#Cases + 1] = {
        name      = Name,
        when      = IsDupeCheck,
        async     = true,
        coroutine = true,
        timeout   = 40,

        func = function( State )
            Sleep( 1 ) -- ACF and AdvDupe2 finish loading after the first tick

            if not IsValid( Bot ) then Bot = player.CreateNextBot( "ACF Dupe Check" ) end
            Bot.AdvDupe2 = Bot.AdvDupe2 or {}

            -- A dupe can hold more vehicles or guns than the server's spawn limits allow
            stub( FindMetaTable( "Player" ), "CheckLimit" ).returns( true )

            RestoreMass()

            local Dupe  = Decode( Name )
            local Chips = ScanChips( Dupe.Entities ) -- Before pasting, which can change the saved tables
            local Saved = Dupe.Entities
            local Ents  = AdvDupe2.duplicator.Paste( Bot, Saved, Dupe.Constraints, Vector( 0, 0, 500 ), Angle(), nil, true )
            State.Ents  = Ents

            local Cost, Weight, Parts, Settled = MeasureSettled( Ents )
            local Missing = GetMissing( Ents, Saved )

            local Faults, Baseplates = Autotest( Ents )
            table.Add( Faults, Chips )

            print( "ACFDUPE " .. util.TableToJSON( {
                dupe = Name, cost = Cost, weight = Weight, settled = Settled,
                firepower = Parts.firepower, mobility = Parts.mobility, armor = Parts.armor,
                missing = Missing, baseplates = Baseplates, faults = Faults, features = GetFeatures( Ents )
            } ) )

            done() -- The report job judges the results, so a failing dupe doesn't stop the server run
        end,

        cleanup = function( State )
            for _, Ent in pairs( State.Ents or {} ) do
                if IsValid( Ent ) then Ent:Remove() end
            end
        end
    }
end

return {
    groupName = "ACF public dupes",
    afterAll  = function() if IsValid( Bot ) then Bot:Kick() end end,
    cases     = Cases
}
