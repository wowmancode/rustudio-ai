--!strict
-- LuckConfig: every tweakable number for the luck game lives here.
-- Server and client both read this module, so a change here applies everywhere.

local S = "rbxasset://sounds/"

local Config = {}

-- Where and how often balls spawn ------------------------------------------
Config.SpawnIntervalMin = 1 -- seconds between spawns (random in [Min, Max])
Config.SpawnIntervalMax = 2
Config.SpawnCenter = Vector3.new(0, 0, 0) -- middle of the play area (ground level)
Config.SpawnAreaSize = Vector2.new(120, 120) -- X/Z size of the area balls can land in
Config.SpawnHeight = 80 -- studs above the ground a ball starts at
Config.FallGravityScale = 0.35 -- 1 = normal gravity; lower = slower, floatier fall
Config.Lifetime = 30 -- seconds an untouched ball stays before vanishing
Config.TapDistance = 60 -- max distance (studs) for collecting by click/tap
Config.MaxBalls = 60 -- safety cap on balls in the world at once

-- UI / audio -----------------------------------------------------------------
Config.IndexOpenSound = S .. "switch.mp3"
Config.CollectSoundCommon = S .. "button.mp3" -- Common / Uncommon
Config.CollectSoundRare = S .. "snap.wav" -- Rare and rarer
Config.AnnounceMinTier = 3 -- announce + play spawn sounds from this tier index up (3 = Rare)

-- VFX levels (each level includes everything below it) ----------------------
--   0 = none (material only)
--   1 = PointLight glow + Trail while falling
--   2 = + sparkle ParticleEmitter
--   3 = + spinning ring + Highlight
--   4 = + Beams + pulsing size/colour
--   5 = + shockwave on landing + big burst on collect ("ultimate")
Config.VFX = { None = 0, Glow = 1, Sparkle = 2, Ring = 3, Beams = 4, Ultimate = 5 }

export type SoundSpec = { Id: string, Volume: number?, Speed: number?, Delay: number? }
export type SequenceSpec = {
	Id: string,
	Notes: number,
	StartSpeed: number,
	SpeedStep: number,
	Interval: number,
	Delay: number,
	Volume: number,
}
export type Tier = {
	Name: string,
	Chance: number, -- 1 in Chance
	Color: Color3,
	Color2: Color3, -- secondary colour used by patterns / effects
	Size: number, -- ball diameter in studs
	Pattern: string, -- "Material" or a custom pattern name (see BallBuilder)
	Materials: { Enum.Material }?, -- used by the "Material" pattern
	Vfx: number,
	Volume: number, -- multiplier on every spawn sound for this tier
	SpawnSounds: { SoundSpec },
	Sequence: SequenceSpec?,
	AnnounceSize: number, -- text size of the "X just spawned" message
	AnnounceTime: number, -- seconds before it fades
}

local ping = S .. "electronicpingshort.mp3"

-- Tiers from most common to rarest. A ball rolls the rarest tier first; the
-- first tier whose 1-in-Chance roll hits wins, and Common is the fallback.
Config.Tiers = {
	{
		Name = "Common",
		Chance = 2,
		Color = Color3.fromRGB(190, 190, 190),
		Color2 = Color3.fromRGB(140, 140, 140),
		Size = 3,
		Pattern = "Material",
		Materials = {
			Enum.Material.Marble, Enum.Material.Granite, Enum.Material.Brick,
			Enum.Material.Wood, Enum.Material.Fabric, Enum.Material.Slate,
			Enum.Material.Concrete, Enum.Material.Pebble,
		},
		Vfx = 0,
		Volume = 0,
		SpawnSounds = {},
		AnnounceSize = 0,
		AnnounceTime = 0,
	},
	{
		Name = "Uncommon",
		Chance = 5,
		Color = Color3.fromRGB(85, 200, 90),
		Color2 = Color3.fromRGB(40, 130, 50),
		Size = 3.2,
		Pattern = "Material",
		Materials = {
			Enum.Material.DiamondPlate, Enum.Material.WoodPlanks, Enum.Material.Cobblestone,
			Enum.Material.CorrodedMetal, Enum.Material.Ice, Enum.Material.Foil,
			Enum.Material.Sandstone, Enum.Material.Basalt,
		},
		Vfx = 0,
		Volume = 0,
		SpawnSounds = {},
		AnnounceSize = 0,
		AnnounceTime = 0,
	},
	{
		Name = "Rare",
		Chance = 25,
		Color = Color3.fromRGB(60, 140, 255),
		Color2 = Color3.fromRGB(220, 240, 255),
		Size = 3.5,
		Pattern = "Stripes",
		Vfx = 1,
		Volume = 0.5,
		SpawnSounds = { { Id = ping } },
		AnnounceSize = 26,
		AnnounceTime = 2.5,
	},
	{
		Name = "Epic",
		Chance = 100,
		Color = Color3.fromRGB(170, 70, 255),
		Color2 = Color3.fromRGB(255, 150, 255),
		Size = 3.8,
		Pattern = "Spots",
		Vfx = 2,
		Volume = 0.6,
		SpawnSounds = { { Id = S .. "Short spring sound.wav" }, { Id = ping, Delay = 0.1 } },
		AnnounceSize = 30,
		AnnounceTime = 3,
	},
	{
		Name = "Legendary",
		Chance = 500,
		Color = Color3.fromRGB(255, 180, 30),
		Color2 = Color3.fromRGB(255, 240, 160),
		Size = 4.2,
		Pattern = "Bands",
		Vfx = 3,
		Volume = 0.7,
		SpawnSounds = { { Id = S .. "flashbulb.mp3" }, { Id = S .. "swoosh.mp3", Delay = 0.05 } },
		AnnounceSize = 34,
		AnnounceTime = 3.5,
	},
	{
		Name = "Mythic",
		Chance = 1000,
		Color = Color3.fromRGB(255, 40, 80),
		Color2 = Color3.fromRGB(255, 120, 40),
		Size = 4.6,
		Pattern = "NeonShell",
		Vfx = 4,
		Volume = 0.8,
		SpawnSounds = { { Id = S .. "HalloweenLightning.wav" }, { Id = S .. "bass.mp3" } },
		AnnounceSize = 40,
		AnnounceTime = 4,
	},
	{
		Name = "Divine",
		Chance = 5000,
		Color = Color3.fromRGB(255, 250, 200),
		Color2 = Color3.fromRGB(255, 210, 80),
		Size = 5.2,
		Pattern = "Sunburst",
		Vfx = 5,
		Volume = 0.9,
		SpawnSounds = { { Id = S .. "victory.mp3" }, { Id = S .. "glassbreak.wav" } },
		Sequence = {
			Id = ping, Notes = 3, StartSpeed = 1, SpeedStep = 0.25,
			Interval = 0.14, Delay = 0.5, Volume = 0.9,
		},
		AnnounceSize = 48,
		AnnounceTime = 5,
	},
	{
		Name = "Secret",
		Chance = 25000,
		Color = Color3.fromRGB(20, 0, 40),
		Color2 = Color3.fromRGB(0, 255, 230),
		Size = 6,
		Pattern = "Void",
		Vfx = 5,
		Volume = 1,
		SpawnSounds = {
			{ Id = S .. "HalloweenThunder.wav" },
			{ Id = S .. "impact_explosion_01.mp3" },
			{ Id = S .. "victory.mp3", Delay = 0.2 },
		},
		Sequence = {
			Id = ping, Notes = 5, StartSpeed = 0.9, SpeedStep = 0.2,
			Interval = 0.12, Delay = 0.7, Volume = 1,
		},
		AnnounceSize = 56,
		AnnounceTime = 6,
	},
} :: { Tier }

-- Roll a tier index using the 1-in-Chance odds above.
function Config.RollTier(rng: Random): number
	for i = #Config.Tiers, 2, -1 do
		if rng:NextInteger(1, Config.Tiers[i].Chance) == 1 then
			return i
		end
	end
	return 1
end

return Config
