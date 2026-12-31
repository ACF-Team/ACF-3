local ACF = ACF

include( "shared.lua" )
include( "modules/tool_picker.lua" )

killicon.Add( "acf_ammo", "HUD/killicons/acf_ammo", ACF.KillIconColor )

local Projectiles = ACF.Projectiles

do --MARK: Cookoff
	-- The server only flips the crate's "Cookoff" value on and off, everything else is a particle system
	-- that runs on its own, a looping sound and one flickering light per fire, so a burning tank costs next to nothing
	local Effects     = ACF.Utilities.Effects
	local SmokeTint   = Color( 60, 56, 52 )
	local Fires       = {} -- Burning crates and the fires they leave behind, for the lights
	local MaxLights   = 4
	local LightRange  = 5000 ^ 2

	-- Total propellant mass in kg to effect size, from a few machinegun belts (~0.3) up to a full tank rack (~2.5)
	local function GetScale( Propellant )
		return math.Clamp( Propellant ^ ( 1 / 3 ) / 3, 0.3, 2.5 )
	end

	local function SetControlPoints( Effect, Scale, Pos )
		Effect:SetControlPoint( 1, Vector( Scale, Scale, Scale ) )
		Effect:SetControlPoint( 2, Vector( 1, LocalPlayer():GetInfoNum( "acf_cl_particlemul", 1 ), 1 ) )
		Effect:SetControlPoint( 3, Effects.GetLitColor( SmokeTint, Pos + Vector( 0, 0, 100 ) ) )
	end

	local function UpdateLights()
		local Now    = CurTime()
		local Eye    = EyePos()
		local Lights = 0

		for Fire in pairs( Fires ) do
			local Pos = Fire.Entity and ( IsValid( Fire.Entity ) and Fire.Entity:LocalToWorld( Fire.Entity:OBBCenter() ) ) or Fire.Pos

			if not Pos or ( Fire.Until and Fire.Until < Now ) then
				Fires[Fire] = nil
			elseif Lights < MaxLights and Pos:DistToSqr( Eye ) < LightRange then
				local Light = DynamicLight( 0x7100 + Lights ) -- One slot per light, refreshed in place

				Lights = Lights + 1

				if Light then
					Light.pos        = Pos + Vector( 0, 0, 40 * Fire.Scale )
					Light.r          = 255
					Light.g          = 140
					Light.b          = 60
					Light.brightness = Fire.Brightness * math.Rand( 0.7, 1.2 )
					Light.Size       = 350 * Fire.Scale * math.Rand( 0.9, 1.1 )
					Light.Decay      = 0
					Light.DieTime    = Now + 0.1
				end
			end
		end

		if not next( Fires ) then
			timer.Remove( "ACF Cookoff Lights" )
		end
	end

	local function AddFire( Fire )
		Fires[Fire] = true

		if not timer.Exists( "ACF Cookoff Lights" ) then
			timer.Create( "ACF Cookoff Lights", 0.05, 0, UpdateLights )
		end
	end

	-- A particle system on the crate with its sound and light
	local function StartFire( Entity, Name, Scale, SoundPath, Volume, Brightness )
		local Center = Entity:OBBCenter()
		local Effect = CreateParticleSystem( Entity, Name, PATTACH_ABSORIGIN_FOLLOW, 0, Center )

		if Effect then
			SetControlPoints( Effect, Scale, Entity:LocalToWorld( Center ) )
		end

		local Fire = { Entity = Entity, Effect = Effect, Scale = Scale, Brightness = Brightness, Sound = CreateSound( Entity, SoundPath ) }

		Fire.Sound:PlayEx( Volume, 100 )

		AddFire( Fire )

		return Fire
	end

	-- No more flames come out, the ones already burning are left to die out
	local function StopFire( Fire )
		if not Fire then return end

		if Fire.Effect and Fire.Effect:IsValid() then
			Fire.Effect:StopEmission()
		end

		Fire.Sound:Stop()

		Fires[Fire] = nil
	end

	function ENT:StartCookoff( Propellant )
		local Scale = GetScale( Propellant )

		self.CookoffScale = Scale

		if self.CookoffFire then return end

		StopFire( self.LingeringFire )

		self.LingeringFire = nil
		self.CookoffFire   = StartFire( self, "acf_cookoff", Scale, "ambient/fire/fire_big_loop1.wav", math.Clamp( 0.5 + Scale * 0.25, 0.5, 1 ), 3 )
	end

	function ENT:StopCookoff( Linger )
		if not self.CookoffFire then return end

		StopFire( self.CookoffFire )

		self.CookoffFire = nil

		if not Linger then return end

		-- Whatever is left of the crate keeps burning for a while
		local Fire = StartFire( self, "acf_cookoff_linger", self.CookoffScale * 0.8, "ambient/fire/fire_small_loop2.wav", 0.6, 1.5 )

		self.LingeringFire = Fire

		timer.Simple( math.Rand( 10, 20 ), function()
			StopFire( Fire )

			if IsValid( self ) and self.LingeringFire == Fire then
				self.LingeringFire = nil
			end
		end )
	end

	-- The crate is gone, so are its fires
	function ENT:RemoveFires()
		self:StopCookoff( false )

		StopFire( self.LingeringFire )

		self.LingeringFire = nil
	end

	function ENT:OnCookoffChanged( Propellant )
		if Propellant > 0 then
			self:StartCookoff( Propellant )
		else
			self:StopCookoff( true )
		end
	end
end

local function removeRound( round )
	for _, piece in ipairs( round and round.Pieces or {} ) do
		if IsValid( piece.Model ) then piece.Model:Remove() end
	end
end

local function cleanupRounds( entity )
	for _, round in pairs( entity._Rounds or {} ) do
		removeRound( round )
	end

	entity._Rounds = nil
end

do --MARK: Networking
	local MaxRounds = GetConVar( "acf_maxroundsdrawn" )
	local Queued    = {}

	-- Crate space placement of the pieces of every round that can be drawn. A two piece round takes a charge cell
	-- and the projectile cell after it along the shape's pairing axis, the same pairing the server counts by.
	local function buildRoundPieces( entity )
		local rounds    = {}
		local limit     = math.min( entity.Capacity, ACF.MaxRoundsDrawn )
		local pieces    = entity.IsTwoPiece and 2 or 1
		local roundSize = entity.RoundSize

		local function addPiece( round, pos, ang )
			local list = rounds[round] or {}

			list[#list + 1] = { Pos = pos, Ang = ang, Charge = pieces == 2 and #list == 0 }
			rounds[round]   = list
		end

		if entity.IsDrum then
			local layout  = ACF.GetDrumLayout( entity.DrumShape )
			local primary = entity.DrumPrimary
			local perDisk = layout.GetPerDisk( primary )

			-- Drums pair a disk with the one above it
			for round = 1, limit do
				local layer = math.floor( ( round - 1 ) / perDisk )
				local spot  = ( round - 1 ) % perDisk

				for piece = 1, pieces do
					local index    = ( layer * pieces + piece - 1 ) * perDisk + spot + 1
					local pos, ang = layout.GetRoundOffset( index, primary, entity.DrumStacks, roundSize, entity.IsHexPacked )

					addPiece( round, pos, layout.GetRoundAngle( ang.yaw ) )
				end
			end

			return rounds
		end

		-- Box crates pair a layer with the one above it, cassettes pair end to end along their length
		local axis  = entity.IsCassette and "x" or "z"
		local units = Vector( entity.ProjectileCounts )
		local round = 0

		units[axis] = math.floor( units[axis] / pieces )

		for x = 1, units.x do
			for y = 1, units.y do
				for z = 1, units.z do
					if round >= limit then return rounds end

					-- The cassette's conveyor runs through these cells, so they hold no rounds
					if not ( entity.IsCassette and ACF.IsCassetteVoid( y, z, entity.CassetteCounts:Unpack() ) ) then
						round = round + 1

						for piece = 1, pieces do
							local cell = Vector( x, y, z )

							cell[axis] = ( cell[axis] - 1 ) * pieces + piece

							local pos = entity.CachedLocalStartPos + ACF.GetRoundOffset( cell.x, cell.y, cell.z, roundSize, entity.IsHexPacked )

							addPiece( round, pos, entity.LocalAng )
						end
					end
				end
			end
		end

		return rounds
	end

	local function updateAmmoCount( entity, ammo )
		if not IsValid( entity ) then return end

		if entity:GetClass() ~= "acf_ammo" then return end

		if not entity.HasData then
			if entity.HasData == nil then
				entity:RequestAmmoData()
			end

			return
		end

		local newAmmo = ammo or entity:GetNWInt( "Ammo", 0 )

		if entity.Ammo == newAmmo then return end

		entity.Ammo = newAmmo

		local maxDisplayRounds = math.max( 0, MaxRounds:GetInt() )
		entity.TargetDisplayAmmo = math.min( newAmmo, maxDisplayRounds )
	end

	-- See WriteLook in modules/spawning.lua
	local function readLook()
		local model = net.ReadString()

		if model ~= "" then return { Model = model, Offset = net.ReadVector() } end

		return { Shape = net.ReadString() }
	end

	net.Receive( "ACF_RequestAmmoData", function()
		local entity = ACF.ReadEntity()
		if not entity then return end

		entity.HasData = net.ReadBool()

		if not entity.HasData then return end

		entity.Capacity         = net.ReadUInt( entity.CountBits )
		entity.IsRound          = net.ReadBool()
		entity.RoundSize        = net.ReadVector()
		entity.LocalAng         = net.ReadAngle()
		entity.ProjectileCounts = net.ReadVector()
		entity.Spacing          = net.ReadFloat()
		entity.MagSize          = net.ReadUInt( 10 )
		entity.AmmoStage        = net.ReadUInt( 5 )
		entity.IsBelted         = net.ReadBool()

		entity.IsDrum = net.ReadBool()

		if entity.IsDrum then
			entity.DrumShape   = net.ReadString()
			entity.DrumPrimary = net.ReadUInt( 8 )
			entity.DrumStacks  = net.ReadUInt( 8 )
		end

		entity.IsTwoPiece  = net.ReadBool()
		entity.IsHexPacked = net.ReadBool()
		entity.IsCassette  = net.ReadBool()

		-- Cassette counts are stacks and conveyor size; render from the full grid they wrap into
		if entity.IsCassette then
			local counts = entity.ProjectileCounts

			entity.CassetteCounts   = counts
			entity.ProjectileCounts = ACF.GetCassetteGrid( counts.x, counts.y, counts.z, entity.IsTwoPiece )
		end

		-- Each kind of round top first
		local kinds = {}

		for index = 1, net.ReadUInt( ACF.ProfileBits ) + 1 do
			kinds[index] = {
				Look   = readLook(),
				Charge = readLook(),
				Name   = net.ReadString(),
				Icon   = net.ReadString(),
			}
		end

		entity.RoundKinds = kinds

		-- Cache crate start position for box crates
		if not entity.IsDrum then
			local crateDimensions = ACF.GetCrateDimensions( entity.ProjectileCounts, entity.RoundSize, entity.IsHexPacked )
			entity.CachedLocalStartPos = Vector(
				-crateDimensions.x * 0.5 + entity.RoundSize.x * 0.5,
				-crateDimensions.y * 0.5 + entity.RoundSize.y * 0.5,
				-crateDimensions.z * 0.5 + entity.RoundSize.z * 0.5
			)
		end

		entity.CachedRounds = buildRoundPieces( entity )

		cleanupRounds( entity )

		entity.TargetDisplayAmmo = nil
		entity.Ammo              = nil -- Forces a recount, the data can change without the ammo count changing

		if Queued[entity] then
			Queued[entity] = nil
		end

		updateAmmoCount( entity )
	end )

	function ENT:Initialize()
		self:SetNWVarProxy( "Ammo", function( _, _, _, ammo )
			updateAmmoCount( self, ammo )
		end )

		-- crate can be gone by the time the last value lands
		self:SetNWVarProxy( "Cookoff", function( entity, _, _, propellant )
			if not IsValid( entity ) or not entity.OnCookoffChanged then return end

			entity:OnCookoffChanged( propellant )
		end )

		-- Crates that were already burning when they came into view
		local cookoff = self:GetNWFloat( "Cookoff", 0 )

		if cookoff > 0 then
			self:StartCookoff( cookoff )
		end

		cvars.AddChangeCallback( "acf_maxroundsdrawn", function()
			updateAmmoCount( self )
		end, "Ammo Crate " .. self:EntIndex() )

		self:RequestAmmoData()

		self.BaseClass.Initialize( self )
	end

	function ENT:RequestAmmoData()
		if Queued[self] then return end

		Queued[self] = true

		net.Start( "ACF_RequestAmmoData" )
			ACF.WriteEntity( self )
		net.SendToServer()
	end

	function ENT:OnFullUpdate()
		net.Start( "ACF_RequestAmmoData" )
			ACF.WriteEntity( self )
		net.SendToServer()
	end
end

do --MARK: Ammo rendering
	local drawBoxes      = GetConVar( "acf_drawboxes" )
	local WireRender     = Wire_Render

	-- Kind of each drawn round, every kind in one block in list order
	function ENT:GetDrawnKinds( count )
		local drawn = self._DrawnKinds or {} -- Reused, this runs every frame the crate is looked at
		local total = 0

		self._DrawnKinds = drawn

		for index = 1, #self.RoundKinds do
			local left   = self:GetNW2Int( "RoundCount" .. ACF.GetCrateNWSuffix( index - 1 ) )
			local rounds = math.min( left, count - total )

			for round = total + 1, total + rounds do drawn[round] = index end

			total = total + rounds
		end

		for round = total + 1, #drawn do drawn[round] = nil end

		return drawn
	end

	-- Models are stretched to fill the round's space, shapes already have the right size
	local function createModel( entity, look, pos, ang )
		local model = ClientsideModel( look.Model, RENDERGROUP_OPAQUE )
		if not IsValid( model ) then return end

		local size   = ACF.ModelData.GetModelSize( look.Model )
		local room   = entity.RoundSize
		local matrix = Matrix()

		if size then matrix:SetScale( Vector( room.x / size.x, room.y / size.y, room.z / size.z ) ) end

		pos = LocalToWorld( look.Offset, angle_zero, pos, ang )

		model:SetParent( entity )
		model:SetPos( entity:LocalToWorld( pos ) )
		model:SetAngles( entity:LocalToWorldAngles( ang ) )
		model:SetNoDraw( true )
		model:DrawShadow( false )
		model:EnableMatrix( "RenderMultiply", matrix )

		return model
	end

	local function createRound( entity, index, kind )
		local data   = entity.RoundKinds[kind]
		local pieces = {}

		for _, piece in ipairs( entity.CachedRounds[index] or {} ) do
			local look  = piece.Charge and data.Charge or data.Look
			local shape = look.Shape
			local place = Matrix()

			place:SetTranslation( piece.Pos )
			place:SetAngles( piece.Ang )

			pieces[#pieces + 1] = {
				Pos   = piece.Pos,
				Ang   = piece.Ang,
				Place = place,
				Shape = shape,
				Model = not shape and createModel( entity, look, piece.Pos, piece.Ang ) or nil,
			}
		end

		return { Kind = kind, Pieces = pieces }
	end

	-- Rebuilds every drawn round whose kind changed, the rest are kept
	function ENT:SetRounds( kinds )
		if not self.HasData then return end

		local rounds = self._Rounds or {}

		self._Rounds = rounds

		for index = 1, math.max( #rounds, #kinds ) do
			local round = rounds[index]
			local kind  = kinds[index]

			if not round or round.Kind ~= kind then
				removeRound( round )

				rounds[index] = kind and createRound( self, index, kind ) or nil
			end
		end
	end

	-- Every round is lit the same, as the crate is
	local function drawRounds( entity, rounds )
		local world = entity:GetWorldTransformMatrix()

		Projectiles.StartLighting( entity:WorldSpaceCenter() )

		for _, round in ipairs( rounds ) do
			for _, piece in ipairs( round.Pieces ) do
				if piece.Shape then Projectiles.DrawShape( piece.Shape, world * piece.Place ) end
			end
		end

		Projectiles.EndLighting()

		for _, round in ipairs( rounds ) do
			for _, piece in ipairs( round.Pieces ) do
				if IsValid( piece.Model ) then piece.Model:DrawModel() end
			end
		end
	end

	function ENT:Draw()
		local RenderContext = ACF.RenderContext
		local LookedAt = RenderContext.LookAt == self

		-- Not looking at the crate or ammo drawing is disabled
		if not LookedAt or not drawBoxes:GetBool() or not self.HasData then
			cleanupRounds( self )

			local BaseClass = self.BaseClass

			if BaseClass and BaseClass.Draw then
				BaseClass.Draw( self )
			else
				self:DrawModel()
			end

			return
		end

		-- Optional wireframe outline
		if RenderContext.ShouldDrawOutline then
			self:DrawEntityOutline()
		end

		-- Sync models with the rounds left (only when looking at crate)
		self:SetRounds( self:GetDrawnKinds( self.TargetDisplayAmmo or 0 ) )

		drawRounds( self, self._Rounds )

		-- Draw a wireframe box around each piece showing the true space it occupies, colored by its round
		local half = self.RoundSize * 0.5

		for _, round in ipairs( self._Rounds ) do
			local color = self.GetRoundKindColor( round.Kind )

			for _, piece in ipairs( round.Pieces ) do
				render.DrawWireframeBox( self:LocalToWorld( piece.Pos ), self:LocalToWorldAngles( piece.Ang ), -half, half, color, true )
			end
		end

		render.CullMode( MATERIAL_CULLMODE_CW )
		self:DrawModel()
		render.CullMode( MATERIAL_CULLMODE_CCW )

		if WireRender then
			WireRender( self )
		end
	end

	-- Ammo data doesn't depend on the crate's size, only the models placed for the old size are stale
	function ENT:OnResized( _ )
		cleanupRounds( self )
	end

	function ENT:OnRemove()
		cleanupRounds( self )
		self:RemoveFires()
		cvars.RemoveChangeCallback( "acf_maxroundsdrawn", "Ammo Crate " .. self:EntIndex() )
	end

	function ENT:CanDrawOverlay()
		return drawBoxes:GetBool()
	end
end

do --MARK: Stages overlay
	function ENT:DrawStage()
		local cratePos = self:GetPos():ToScreen()
		local orange   = Color( 255, 127, 0 )

		cam.Start2D()
			draw.SimpleTextOutlined(
				"S: " .. ( self.AmmoStage or -1 ),
				"ACF_Title",
				cratePos.x,
				cratePos.y,
				orange,
				TEXT_ALIGN_CENTER,
				TEXT_ALIGN_CENTER,
				1,
				color_black
			)

			draw.SimpleTextOutlined(
				"A: " .. ( self.Ammo or -1 ),
				"ACF_Title",
				cratePos.x,
				cratePos.y + 15,
				orange,
				TEXT_ALIGN_CENTER,
				TEXT_ALIGN_CENTER,
				1,
				color_black
			)
		cam.End2D()
	end

	function ENT:DrawOverlay()
		self:DrawStage()
	end
end
