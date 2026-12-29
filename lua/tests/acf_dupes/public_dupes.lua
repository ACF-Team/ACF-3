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

local function Paste( Player, Name )
    local OK, Dupe = AdvDupe2.Decode( file.Read( DupePath .. Name .. ".txt", "GAME" ) )
    assert( OK, "Could not decode the dupe: " .. tostring( Dupe ) )

    local Ents = AdvDupe2.duplicator.Paste( Player, Dupe.Entities, Dupe.Constraints, Vector( 0, 0, 500 ), Angle(), nil, true )

    return Ents, Dupe.Entities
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

-- Returns the point cost and the physical mass in kg
local function Measure( Ents )
    local List, Weight = {}, 0

    for _, Ent in pairs( Ents ) do
        if not IsValid( Ent ) then continue end

        local Phys = Ent:GetPhysicsObject()
        if IsValid( Phys ) then Weight = Weight + Phys:GetMass() end
        List[#List + 1] = Ent
    end

    local Cost = ACF.Contraption.CostSystem.CalcCostsFromEnts( List )

    return math.Round( Cost, 2 ), math.Round( Weight )
end

-- Links, crew and primitives settle over a few seconds, so wait until the numbers stop moving
local function MeasureSettled( Ents )
    local Cost, Weight = Measure( Ents )
    local Stable = 0

    for _ = 1, 20 do
        Sleep( 1 )

        local NewCost, NewWeight = Measure( Ents )
        Stable = ( NewCost == Cost and NewWeight == Weight ) and Stable + 1 or 0
        Cost, Weight = NewCost, NewWeight

        if Stable >= 3 then break end
    end

    return Cost, Weight, Stable >= 3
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

            local Ents, Saved = Paste( Bot, Name )
            State.Ents = Ents

            local Cost, Weight, Settled = MeasureSettled( Ents )
            local Missing = GetMissing( Ents, Saved )

            local Faults, Baseplates = Autotest( Ents )

            print( "ACFDUPE " .. util.TableToJSON( {
                dupe = Name, cost = Cost, weight = Weight, settled = Settled,
                missing = Missing, baseplates = Baseplates, faults = Faults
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
