-- BallSpawner: drops a ball every 1-2 s, handles landing, collecting (touch or
-- tap), despawning, and keeps each player's per-tier collection counts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("LuckConfig"))
local BallBuilder = require(ServerScriptService:WaitForChild("BallBuilder"))

local Remotes = ReplicatedStorage:WaitForChild("LuckRemotes")
local BallSpawned = Remotes:WaitForChild("BallSpawned") :: RemoteEvent
local BallCollected = Remotes:WaitForChild("BallCollected") :: RemoteEvent
local GetCounts = Remotes:WaitForChild("GetCounts") :: RemoteFunction

local rng = Random.new()

local folder = Instance.new("Folder")
folder.Name = "LuckBalls"
folder.Parent = workspace

-- Player collection counts ----------------------------------------------------
local counts: { [Player]: { number } } = {}

local function setupPlayer(player: Player)
	local c = {}
	for i = 1, #Config.Tiers do
		c[i] = 0
	end
	counts[player] = c

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local total = Instance.new("IntValue")
	total.Name = "Balls"
	total.Parent = stats
	stats.Parent = player
end

Players.PlayerAdded:Connect(setupPlayer)
for _, p in Players:GetPlayers() do
	setupPlayer(p)
end
Players.PlayerRemoving:Connect(function(p)
	counts[p] = nil
end)

GetCounts.OnServerInvoke = function(player)
	return counts[player]
end

-- Balls -------------------------------------------------------------------------
local balls: { BallBuilder.Ball } = {}

local function removeBall(ball)
	local i = table.find(balls, ball)
	if i then
		table.remove(balls, i)
	end
	ball.Model:Destroy()
end

local function collect(ball, player: Player)
	if ball.Collected or not counts[player] then
		return
	end
	ball.Collected = true
	local idx = ball.TierIndex
	counts[player][idx] += 1
	local stats = player:FindFirstChild("leaderstats")
	local total = stats and stats:FindFirstChild("Balls")
	if total then
		(total :: IntValue).Value += 1
	end
	if ball.Tier.Vfx >= Config.VFX.Ultimate then
		BallBuilder.Burst(ball.Core.Position, ball.Tier)
	end
	removeBall(ball)
	BallCollected:FireClient(player, idx, counts[player])
end

local function land(ball)
	if ball.Landed or ball.Collected then
		return
	end
	ball.Landed = true
	local core = ball.Core
	core.AssemblyLinearVelocity = Vector3.zero
	core.AssemblyAngularVelocity = Vector3.zero
	core.Anchored = true
	local force = core:FindFirstChild("Float")
	if force then
		force:Destroy()
	end
	if ball.Trail then
		ball.Trail.Enabled = false
	end
	if ball.Tier.Vfx >= Config.VFX.Ultimate then
		BallBuilder.Shockwave(core.Position - Vector3.new(0, ball.Tier.Size / 2, 0), ball.Tier)
	end
end

local function isBallPart(part: BasePart): boolean
	local m = part:FindFirstAncestorOfClass("Model")
	return m ~= nil and m:GetAttribute("LuckBall") == true
end

local function spawnBall()
	if #balls >= Config.MaxBalls then
		return
	end
	local tierIndex = Config.RollTier(rng)
	local half = Config.SpawnAreaSize / 2
	local pos = Config.SpawnCenter
		+ Vector3.new(rng:NextNumber(-half.X, half.X), Config.SpawnHeight, rng:NextNumber(-half.Y, half.Y))

	local ball = BallBuilder.Build(tierIndex, pos, rng)
	local core = ball.Core
	ball.Model.Parent = folder
	core:SetNetworkOwner(nil)

	-- Counter part of gravity so balls drift down slowly enough to watch.
	local att = Instance.new("Attachment")
	att.Parent = core
	local float = Instance.new("VectorForce")
	float.Name = "Float"
	float.Attachment0 = att
	float.RelativeTo = Enum.ActuatorRelativeTo.World
	float.ApplyAtCenterOfMass = true
	float.Force = Vector3.new(0, core.AssemblyMass * workspace.Gravity * (1 - Config.FallGravityScale), 0)
	float.Parent = core

	table.insert(balls, ball)

	core.Touched:Connect(function(hit)
		if ball.Collected then
			return
		end
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if player then
			local hum = (hit.Parent :: Model):FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				collect(ball, player)
			end
		elseif not ball.Landed and hit.Anchored and not isBallPart(hit) then
			land(ball)
		end
	end)

	local click = ball.Model:FindFirstChildOfClass("ClickDetector")
	if click then
		click.MouseClick:Connect(function(player)
			collect(ball, player)
		end)
	end

	task.delay(Config.Lifetime, function()
		if not ball.Collected and ball.Model.Parent then
			ball.Collected = true
			removeBall(ball)
		end
	end)

	if tierIndex >= Config.AnnounceMinTier then
		BallSpawned:FireAllClients(tierIndex)
	end
end

-- Animate patterns/VFX and catch balls that settle without a Touched event.
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for _, ball in balls do
		local t = now - ball.Born
		for _, anim in ball.Animators do
			anim(t)
		end
		if not ball.Landed and t > 1 and ball.Core.AssemblyLinearVelocity.Magnitude < 0.5 then
			land(ball)
		end
		if not ball.Collected and ball.Core.Position.Y < -50 then
			ball.Collected = true
			task.defer(removeBall, ball)
		end
	end
end)

while true do
	task.wait(rng:NextNumber(Config.SpawnIntervalMin, Config.SpawnIntervalMax))
	spawnBall()
end
