-- BallBuilder: builds a ball (pattern + VFX) for a tier out of plain Parts and
-- effects, plus the one-off landing shockwave and collect burst.
-- Every decoration is welded to the core, so the whole ball falls as one piece.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("LuckConfig"))
local VFX = Config.VFX

local BallBuilder = {}

export type Ball = {
	Model: Model,
	Core: Part,
	TierIndex: number,
	Tier: any,
	Trail: Trail?,
	Animators: { (t: number) -> () },
	Born: number,
	Landed: boolean,
	Collected: boolean,
}

local TAU = math.pi * 2

-- Evenly spread unit vectors on a sphere (Fibonacci sphere).
local function spherePoints(n: number): { Vector3 }
	local pts = {}
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 0, n - 1 do
		local y = 1 - (i / (n - 1)) * 2
		local r = math.sqrt(1 - y * y)
		local a = golden * i
		table.insert(pts, Vector3.new(math.cos(a) * r, y, math.sin(a) * r))
	end
	return pts
end

local function basePart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- A decoration welded to the core with a Weld whose C0 can be animated.
local function deco(ball: Ball, props: { [string]: any }, offset: CFrame): (Part, Weld)
	local p = basePart(props)
	p.CFrame = ball.Core.CFrame * offset
	local w = Instance.new("Weld")
	w.Part0 = ball.Core
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
	p.Parent = ball.Model
	return p, w
end

-- Cylinder parts have their axis on X; this turns that axis to point up (Y).
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

-- A flat band hugging the sphere at height h (fraction of radius, -1..1).
local function band(ball: Ball, radius: number, h: number, tilt: CFrame, color: Color3, width: number)
	local y = h * radius
	local d = 2 * math.sqrt(math.max(radius * radius - y * y, 0.01)) + 0.12
	return deco(ball, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(width, d, d),
		Color = color,
		Material = Enum.Material.Neon,
	}, tilt * CFrame.new(0, y, 0) * UPRIGHT)
end

-- A ring of small blocks around an invisible hub. Returns the hub's weld so
-- the whole ring can be spun by changing its C0.
local function ring(ball: Ball, radius: number, thick: number, segments: number, color: Color3, base: CFrame): Weld
	local hub, weld = deco(ball, { Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2) }, base)
	local segLen = TAU * radius / segments * 1.15
	for i = 1, segments do
		local a = (i / segments) * TAU
		local seg = basePart({
			Size = Vector3.new(thick, thick, segLen),
			Color = color,
			Material = Enum.Material.Neon,
		})
		seg.CFrame = hub.CFrame * CFrame.Angles(0, a, 0) * CFrame.new(radius, 0, 0)
		local wc = Instance.new("WeldConstraint")
		wc.Part0 = hub
		wc.Part1 = seg
		wc.Parent = seg
		seg.Parent = ball.Model
	end
	return weld
end

local function spin(ball: Ball, weld: Weld, base: CFrame, speed: number)
	table.insert(ball.Animators, function(t)
		weld.C0 = base * CFrame.Angles(0, t * speed, 0)
	end)
end

local function colorSeq(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, a),
		ColorSequenceKeypoint.new(1, b),
	})
end

local function rainbow(t: number, speed: number, offset: number?): Color3
	return Color3.fromHSV(((t * speed) + (offset or 0)) % 1, 0.85, 1)
end

-------------------------------------------------------------------------------
-- Patterns. Common/Uncommon use a material; Rare+ get a built pattern.
-------------------------------------------------------------------------------
local Patterns = {}

function Patterns.Material(ball: Ball, rng: Random)
	local mats = ball.Tier.Materials
	ball.Core.Material = mats[rng:NextInteger(1, #mats)]
end

-- Rare: three glowing latitude stripes.
function Patterns.Stripes(ball: Ball)
	local r = ball.Tier.Size / 2
	ball.Core.Material = Enum.Material.SmoothPlastic
	for _, h in { -0.55, 0, 0.55 } do
		band(ball, r, h, CFrame.new(), ball.Tier.Color2, 0.3)
	end
end

-- Epic: neon spots dotted over a glossy shell.
function Patterns.Spots(ball: Ball)
	local r = ball.Tier.Size / 2
	ball.Core.Material = Enum.Material.Glass
	ball.Core.Reflectance = 0.2
	for _, dir in spherePoints(16) do
		local s = ball.Tier.Size * 0.26
		deco(ball, {
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s, s, s),
			Color = ball.Tier.Color2,
			Material = Enum.Material.Neon,
		}, CFrame.new(dir * (r - s * 0.3)))
	end
end

-- Legendary: gold foil ball wrapped in three crossing rings (equator + two meridians).
function Patterns.Bands(ball: Ball)
	local r = ball.Tier.Size / 2
	ball.Core.Material = Enum.Material.Foil
	band(ball, r, 0, CFrame.new(), ball.Tier.Color2, 0.35)
	band(ball, r, 0, CFrame.Angles(math.pi / 2, 0, 0), ball.Tier.Color2, 0.35)
	band(ball, r, 0, CFrame.Angles(0, 0, math.pi / 2), ball.Tier.Color2, 0.35)
end

-- Mythic: a dark core inside a translucent neon shell that shifts colour.
function Patterns.NeonShell(ball: Ball)
	local tier = ball.Tier
	ball.Core.Material = Enum.Material.Slate
	ball.Core.Color = Color3.fromRGB(40, 0, 10)
	local s = tier.Size * 1.2
	local shell = deco(ball, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s, s, s),
		Color = tier.Color,
		Material = Enum.Material.Neon,
		Transparency = 0.45,
	}, CFrame.new())
	shell.Name = "Shell"
	table.insert(ball.Animators, function(t)
		local k = (math.sin(t * 3) + 1) / 2
		shell.Color = tier.Color:Lerp(tier.Color2, k)
	end)
end

-- Divine: a glowing gold heart, a pale glass shell and golden rays bursting out.
function Patterns.Sunburst(ball: Ball)
	local tier = ball.Tier
	local r = tier.Size / 2
	ball.Core.Material = Enum.Material.Neon
	ball.Core.Color = tier.Color2
	local s = tier.Size * 1.15
	local shell = deco(ball, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s, s, s),
		Color = tier.Color,
		Material = Enum.Material.Glass,
		Transparency = 0.5,
	}, CFrame.new())
	shell.Name = "Shell"
	for _, dir in spherePoints(18) do
		local len = tier.Size * 0.7
		deco(ball, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(len, 0.22, 0.22),
			Color = tier.Color2,
			Material = Enum.Material.Neon,
		}, CFrame.lookAt(Vector3.zero, dir) * CFrame.new(0, 0, -(r + len * 0.3)) * CFrame.Angles(0, math.pi / 2, 0))
	end
	-- Halo floating above the ball.
	ring(ball, r * 0.8, 0.25, 16, tier.Color, CFrame.new(0, r * 1.6, 0))
end

-- Secret: a near-black void core in a rainbow force-field shell, with moons orbiting it.
function Patterns.Void(ball: Ball)
	local tier = ball.Tier
	local r = tier.Size / 2
	ball.Core.Material = Enum.Material.Neon
	ball.Core.Color = tier.Color
	local s = tier.Size * 1.3
	local shell = deco(ball, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s, s, s),
		Color = tier.Color2,
		Material = Enum.Material.ForceField,
		Transparency = 0,
	}, CFrame.new())
	shell.Name = "Shell"
	-- Inner glowing slit bands.
	local b1 = band(ball, r, 0, CFrame.Angles(0.4, 0, 0), tier.Color2, 0.2)
	local b2 = band(ball, r, 0, CFrame.Angles(-0.4, 0, 0.9), tier.Color2, 0.2)
	-- Three moons on a spinning hub.
	local base = CFrame.Angles(0.3, 0, 0.2)
	local hub, hubWeld = deco(ball, { Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2) }, base)
	local moons = {}
	for i = 1, 3 do
		local a = (i / 3) * TAU
		local m = basePart({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			Color = tier.Color2,
		})
		m.CFrame = hub.CFrame * CFrame.Angles(0, a, 0) * CFrame.new(r * 2.2, 0, 0)
		local wc = Instance.new("WeldConstraint")
		wc.Part0 = hub
		wc.Part1 = m
		wc.Parent = m
		m.Parent = ball.Model
		table.insert(moons, m)
	end
	spin(ball, hubWeld, base, 2.5)
	table.insert(ball.Animators, function(t)
		shell.Color = rainbow(t, 0.25)
		b1.Color = rainbow(t, 0.25, 0.33)
		b2.Color = rainbow(t, 0.25, 0.66)
		for i, m in moons do
			m.Color = rainbow(t, 0.4, i / 3)
		end
	end)
end

-------------------------------------------------------------------------------
-- VFX layers (cumulative by level).
-------------------------------------------------------------------------------
local function addVfx(ball: Ball)
	local tier = ball.Tier
	local level = tier.Vfx
	local core = ball.Core
	local r = tier.Size / 2
	if level < VFX.Glow then
		return
	end

	-- Level 1: glow + trail while falling.
	local light = Instance.new("PointLight")
	light.Color = tier.Color2
	light.Brightness = 1 + level * 0.8
	light.Range = 8 + level * 4
	light.Shadows = false
	light.Parent = core

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-r * 0.8, 0, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(r * 0.8, 0, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = colorSeq(tier.Color, tier.Color2)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.LightEmission = 1
	trail.Lifetime = 0.35 + level * 0.12
	trail.FaceCamera = true
	trail.Parent = core
	ball.Trail = trail

	-- Level 2: sparkles.
	if level >= VFX.Sparkle then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Sparkles"
		pe.Color = colorSeq(tier.Color2, tier.Color)
		pe.LightEmission = 1
		pe.Rate = 6 + level * 6
		pe.Lifetime = NumberRange.new(0.8, 1.6)
		pe.Speed = NumberRange.new(1.5, 4)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2 + level * 0.08),
			NumberSequenceKeypoint.new(1, 0),
		})
		pe.Transparency = NumberSequence.new(0, 1)
		pe.RotSpeed = NumberRange.new(-180, 180)
		pe.Parent = core
	end

	-- Level 3: spinning ring + highlight.
	if level >= VFX.Ring then
		local base = CFrame.Angles(math.rad(20), 0, math.rad(15))
		spin(ball, ring(ball, r * 1.75, 0.28, 22, tier.Color2, base), base, 2)

		local hl = Instance.new("Highlight")
		hl.FillColor = tier.Color
		hl.OutlineColor = tier.Color2
		hl.FillTransparency = 0.75
		hl.OutlineTransparency = 0
		hl.DepthMode = level >= VFX.Ultimate and Enum.HighlightDepthMode.AlwaysOnTop
			or Enum.HighlightDepthMode.Occluded
		hl.Parent = ball.Model
	end

	-- Level 4: beams arcing around the ball + pulsing size/colour.
	if level >= VFX.Beams then
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, r * 1.1, 0)
		top.Parent = core
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -r * 1.1, 0)
		bottom.Parent = core
		local beams = {}
		for i = 1, 4 do
			local bm = Instance.new("Beam")
			bm.Attachment0 = top
			bm.Attachment1 = bottom
			bm.Color = colorSeq(tier.Color, tier.Color2)
			bm.LightEmission = 1
			bm.Width0 = 0.35
			bm.Width1 = 0.35
			bm.FaceCamera = true
			bm.Segments = 20
			bm.Transparency = NumberSequence.new(0.1)
			bm.Parent = core
			table.insert(beams, bm)
		end

		-- Something to pulse: the pattern's shell if it has one, otherwise an aura.
		local pulse = ball.Model:FindFirstChild("Shell") :: Part?
		if not pulse then
			local s = tier.Size * 1.15
			pulse = deco(ball, {
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(s, s, s),
				Color = tier.Color,
				Material = Enum.Material.Neon,
				Transparency = 0.7,
			}, CFrame.new())
		end
		local p = pulse :: Part
		local baseSize = p.Size
		local shifts = tier.Pattern ~= "Void" and tier.Pattern ~= "NeonShell"
		table.insert(ball.Animators, function(t)
			local k = 1 + 0.1 * math.sin(t * 5)
			p.Size = baseSize * k
			if shifts then
				p.Color = tier.Color:Lerp(tier.Color2, (math.sin(t * 2.5) + 1) / 2)
			end
			for i, bm in beams do
				local a = t * 2 + i * (TAU / #beams)
				bm.CurveSize0 = math.cos(a) * r * 3
				bm.CurveSize1 = -math.sin(a) * r * 3
			end
			light.Brightness = 3 + 2 * math.sin(t * 5)
		end)
	end

	-- Level 5: the full show - a second counter-spinning ring, a star field,
	-- stronger light. (Shockwave and collect burst are triggered by the spawner.)
	if level >= VFX.Ultimate then
		local base2 = CFrame.Angles(math.rad(-60), 0, math.rad(30))
		spin(ball, ring(ball, r * 2.1, 0.22, 26, tier.Color, base2), base2, -1.5)

		local stars = Instance.new("ParticleEmitter")
		stars.Name = "Stars"
		stars.Color = colorSeq(tier.Color, tier.Color2)
		stars.LightEmission = 1
		stars.Rate = 40
		stars.Lifetime = NumberRange.new(1.5, 2.5)
		stars.Speed = NumberRange.new(4, 9)
		stars.SpreadAngle = Vector2.new(180, 180)
		stars.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.5, 0.4),
			NumberSequenceKeypoint.new(1, 0),
		})
		stars.Transparency = NumberSequence.new(0, 1)
		stars.Parent = core

		light.Range = 40
		if tier.Pattern == "Void" then
			table.insert(ball.Animators, function(t)
				light.Color = rainbow(t, 0.25)
			end)
		end
	end
end

-------------------------------------------------------------------------------

function BallBuilder.Build(tierIndex: number, position: Vector3, rng: Random): Ball
	local tier = Config.Tiers[tierIndex]
	local model = Instance.new("Model")
	model.Name = tier.Name .. "Ball"
	model:SetAttribute("LuckBall", true)
	model:SetAttribute("Tier", tier.Name)

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(tier.Size, tier.Size, tier.Size)
	core.Color = tier.Color
	core.Material = Enum.Material.SmoothPlastic
	core.TopSurface = Enum.SurfaceType.Smooth
	core.BottomSurface = Enum.SurfaceType.Smooth
	core.CFrame = CFrame.new(position)
	core.CustomPhysicalProperties = PhysicalProperties.new(1, 1, 0, 1, 1)
	core.Parent = model
	model.PrimaryPart = core

	local ball: Ball = {
		Model = model,
		Core = core,
		TierIndex = tierIndex,
		Tier = tier,
		Trail = nil,
		Animators = {},
		Born = os.clock(),
		Landed = false,
		Collected = false,
	}

	local pattern = Patterns[tier.Pattern] or Patterns.Material
	pattern(ball, rng)
	addVfx(ball)

	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = Config.TapDistance
	click.Parent = model

	return ball
end

local function tweenOut(part: BasePart, size: Vector3, time: number)
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = size,
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, time + 0.1)
end

local function fxPart(props: { [string]: any }): Part
	local p = basePart(props)
	p.Anchored = true
	p.CanQuery = false
	p.Parent = workspace
	return p
end

-- Expanding rings on the ground where an Ultimate-tier ball lands.
function BallBuilder.Shockwave(groundPos: Vector3, tier)
	local flat = CFrame.new(groundPos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	for i, info in { { tier.Color2, 70, 1.2 }, { tier.Color, 45, 0.9 } } do
		local disc = fxPart({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.2 + i * 0.05, 2, 2),
			CFrame = flat,
			Color = info[1],
			Material = Enum.Material.Neon,
			Transparency = 0.2,
		})
		tweenOut(disc, Vector3.new(0.2, info[2], info[2]), info[3])
	end
	local dome = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		CFrame = CFrame.new(groundPos),
		Color = tier.Color2,
		Material = Enum.Material.ForceField,
	})
	tweenOut(dome, Vector3.new(30, 30, 30), 0.8)
end

-- Big particle burst + flash where an Ultimate-tier ball is collected.
function BallBuilder.Burst(pos: Vector3, tier)
	local holder = fxPart({ Transparency = 1, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos) })
	for _, info in { { tier.Color, 160, 0.8 }, { tier.Color2, 100, 1.4 } } do
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(info[1])
		pe.LightEmission = 1
		pe.Rate = 0
		pe.Lifetime = NumberRange.new(0.8, 1.8)
		pe.Speed = NumberRange.new(20, 45)
		pe.Drag = 3
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, info[3]),
			NumberSequenceKeypoint.new(1, 0),
		})
		pe.Transparency = NumberSequence.new(0, 1)
		pe.Parent = holder
		pe:Emit(info[2])
	end
	local light = Instance.new("PointLight")
	light.Color = tier.Color2
	light.Brightness = 10
	light.Range = 50
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(1), { Brightness = 0 }):Play()
	Debris:AddItem(holder, 3)

	local flash = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		CFrame = CFrame.new(pos),
		Color = tier.Color2,
		Material = Enum.Material.Neon,
		Transparency = 0.1,
	})
	tweenOut(flash, Vector3.new(18, 18, 18), 0.5)
end

return BallBuilder
