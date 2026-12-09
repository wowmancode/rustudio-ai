--!strict
-- Gives every player 1 point a second (plus upgrades) and builds the four
-- upgrade pads on the ground. Stepping on a pad buys it if it's unlocked
-- and the player has enough points.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Upgrades = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Upgrades"))

-- Ground: use the place's Baseplate if it has one, otherwise make one.
local baseplate = workspace:FindFirstChild("Baseplate") :: BasePart?
if not baseplate then
	local bp = Instance.new("Part")
	bp.Name = "Baseplate"
	bp.Anchored = true
	bp.Size = Vector3.new(512, 16, 512)
	bp.Position = Vector3.new(0, -8, 0)
	bp.Color = Color3.fromRGB(99, 95, 98)
	bp.Material = Enum.Material.Plastic
	bp.Parent = workspace
	baseplate = bp
end
local groundY = (baseplate :: BasePart).Position.Y + (baseplate :: BasePart).Size.Y / 2

if not workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, groundY + 0.5, 0)
	spawn.Parent = workspace
end

-- Pads
local folder = Instance.new("Folder")
folder.Name = "UpgradeButtons"
folder.Parent = workspace

local PAD_SIZE = Vector3.new(6, 0.4, 6)

local function padPosition(u: Upgrades.Upgrade): Vector3
	return Vector3.new(u.position.X, groundY + PAD_SIZE.Y / 2, u.position.Z)
end

-- Thin lines on the ground linking each pad to the ones it requires.
for _, u in Upgrades.list do
	for _, reqId in u.requires do
		local a, b = padPosition(Upgrades.byId[reqId]), padPosition(u)
		local line = Instance.new("Part")
		line.Name = reqId .. "->" .. u.id
		line.Anchored = true
		line.CanCollide = false
		line.CanTouch = false
		line.CanQuery = false
		line.Material = Enum.Material.SmoothPlastic
		line.Color = Color3.fromRGB(60, 60, 60)
		line.Size = Vector3.new(0.6, 0.1, (b - a).Magnitude)
		line.CFrame = CFrame.lookAt((a + b) / 2, b) - Vector3.new(0, PAD_SIZE.Y / 2 - 0.05, 0)
		line.Parent = folder
	end
end

local function tryBuy(player: Player, u: Upgrades.Upgrade)
	if Upgrades.owns(player, u.id) or not Upgrades.unlocked(player, u) then
		return
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	local points = leaderstats and leaderstats:FindFirstChild("Points") :: IntValue?
	if not points or points.Value < u.cost then
		return
	end
	points.Value -= u.cost
	player:SetAttribute(Upgrades.attr(u.id), true)
end

for _, u in Upgrades.list do
	local pad = Instance.new("Part")
	pad.Name = u.id
	pad.Anchored = true
	pad.Size = PAD_SIZE
	pad.Position = padPosition(u)
	pad.Material = Enum.Material.Neon
	pad.Color = Color3.fromRGB(120, 120, 120) -- the client recolours per player

	-- Text painted on the pad itself (the only HUD is the Points leaderstat).
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Top
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.Parent = pad
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = Color3.new(0, 0, 0)
	text.Text = string.format("%s\n%s\n%d pts", u.id, u.label, u.cost)
	text.Parent = surface

	pad.Touched:Connect(function(hit)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if player then
			tryBuy(player, u)
		end
	end)
	pad.Parent = folder
end

-- Points
Players.PlayerAdded:Connect(function(player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local points = Instance.new("IntValue")
	points.Name = "Points"
	points.Parent = leaderstats
	leaderstats.Parent = player
end)

while true do
	task.wait(1)
	for _, player in Players:GetPlayers() do
		local leaderstats = player:FindFirstChild("leaderstats")
		local points = leaderstats and leaderstats:FindFirstChild("Points") :: IntValue?
		if points then
			points.Value += Upgrades.rate(player)
		end
	end
end
