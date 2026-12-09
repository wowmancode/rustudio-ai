--!strict
-- The upgrade tree: one entry per button on the ground.
-- Shared by the server (buying, income) and the client (button colours).
--
--            Boost (+1/s)
--           /            \
--   Grind (+2/s)     Booster (x1.5)
--           \            /
--            Overdrive (x2)

export type Upgrade = {
	id: string,
	label: string,
	cost: number,
	add: number?, -- added to points per second
	mult: number?, -- multiplies points per second
	requires: { string },
	position: Vector3, -- pad position on the ground (Y is ignored)
}

local Upgrades = {}

Upgrades.BASE_RATE = 1 -- points per second before any upgrade

Upgrades.list = {
	{ id = "Boost", label = "+1 / sec", cost = 10, add = 1, requires = {}, position = Vector3.new(0, 0, -16) },
	{ id = "Grind", label = "+2 / sec", cost = 40, add = 2, requires = { "Boost" }, position = Vector3.new(-10, 0, -28) },
	{ id = "Booster", label = "x1.5", cost = 60, mult = 1.5, requires = { "Boost" }, position = Vector3.new(10, 0, -28) },
	{ id = "Overdrive", label = "x2", cost = 250, mult = 2, requires = { "Grind", "Booster" }, position = Vector3.new(0, 0, -40) },
} :: { Upgrade }

Upgrades.byId = {} :: { [string]: Upgrade }
for _, u in Upgrades.list do
	Upgrades.byId[u.id] = u
end

function Upgrades.attr(id: string): string
	return "Upgrade_" .. id
end

function Upgrades.owns(player: Player, id: string): boolean
	return player:GetAttribute(Upgrades.attr(id)) == true
end

function Upgrades.unlocked(player: Player, u: Upgrade): boolean
	for _, req in u.requires do
		if not Upgrades.owns(player, req) then
			return false
		end
	end
	return true
end

-- Points per second for a player: (base + adds) * mults.
function Upgrades.rate(player: Player): number
	local add, mult = Upgrades.BASE_RATE, 1
	for _, u in Upgrades.list do
		if Upgrades.owns(player, u.id) then
			add += u.add or 0
			mult *= u.mult or 1
		end
	end
	return math.floor(add * mult)
end

return Upgrades
