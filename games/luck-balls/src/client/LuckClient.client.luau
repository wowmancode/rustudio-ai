-- LuckClient: spawn announcements + sounds, "+1 Tier" popups, and the Index.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("LuckConfig"))
local Remotes = ReplicatedStorage:WaitForChild("LuckRemotes")
local BallSpawned = Remotes:WaitForChild("BallSpawned") :: RemoteEvent
local BallCollected = Remotes:WaitForChild("BallCollected") :: RemoteEvent
local GetCounts = Remotes:WaitForChild("GetCounts") :: RemoteFunction

local player = Players.LocalPlayer
local VFX = Config.VFX

-- Sounds -------------------------------------------------------------------------
local function playSound(id: string, volume: number, speed: number?, delay: number?)
	task.delay(delay or 0, function()
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = volume
		s.PlaybackSpeed = speed or 1
		s.Parent = SoundService
		s:Play()
		s.Ended:Connect(function()
			s:Destroy()
		end)
		task.delay(15, function()
			if s.Parent then
				s:Destroy()
			end
		end)
	end)
end

local function playSpawnSounds(tier)
	for _, spec in tier.SpawnSounds do
		playSound(spec.Id, (spec.Volume or 1) * tier.Volume, spec.Speed, spec.Delay)
	end
	local seq = tier.Sequence
	if seq then
		for i = 0, seq.Notes - 1 do
			playSound(seq.Id, seq.Volume * tier.Volume, seq.StartSpeed + i * seq.SpeedStep, seq.Delay + i * seq.Interval)
		end
	end
end

-- GUI root -----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "LuckGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end

-- Announcements -------------------------------------------------------------------
local announceHolder = Instance.new("Frame")
announceHolder.Name = "Announcements"
announceHolder.BackgroundTransparency = 1
announceHolder.Size = UDim2.new(1, 0, 0, 260)
announceHolder.Position = UDim2.new(0, 0, 0, 8)
announceHolder.Parent = gui
local list = Instance.new("UIListLayout")
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, 4)
list.Parent = announceHolder

local announceOrder = 0
local function announce(tier)
	announceOrder += 1
	local label = Instance.new("TextLabel")
	label.LayoutOrder = announceOrder
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, tier.AnnounceSize + 8)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = tier.AnnounceSize
	label.Text = string.format("%s just spawned (1/%d)", tier.Name, tier.Chance)
	label.TextColor3 = tier.Color

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = tier.Vfx >= VFX.Beams and 3 or 2
	stroke.Color = tier.Vfx >= VFX.Ultimate and tier.Color2 or Color3.new(0, 0, 0)
	stroke.Parent = label

	local gradientConn
	if tier.Vfx >= VFX.Ultimate then
		-- Shimmering two-colour text for the top tiers.
		label.TextColor3 = Color3.new(1, 1, 1)
		stroke.Color = Color3.new(0, 0, 0)
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, tier.Color),
			ColorSequenceKeypoint.new(0.5, tier.Color2),
			ColorSequenceKeypoint.new(1, tier.Color),
		})
		g.Parent = label
		gradientConn = RunService.RenderStepped:Connect(function()
			g.Offset = Vector2.new(math.sin(os.clock() * 2) * 0.5, 0)
		end)
	end

	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = label
	label.Parent = announceHolder
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()

	task.delay(tier.AnnounceTime, function()
		local info = TweenInfo.new(1)
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		task.wait(1.05)
		if gradientConn then
			gradientConn:Disconnect()
		end
		label:Destroy()
	end)
end

BallSpawned.OnClientEvent:Connect(function(tierIndex: number)
	local tier = Config.Tiers[tierIndex]
	if not tier then
		return
	end
	announce(tier)
	playSpawnSounds(tier)
end)

-- "+1 Tier" popup ------------------------------------------------------------------
local function popup(tier)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, math.random(-60, 60), 0.62, 0)
	label.Size = UDim2.new(0, 300, 0, 40)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 26
	label.Text = "+1 " .. tier.Name
	label.TextColor3 = tier.Color
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = tier.Name == "Secret" and tier.Color2 or Color3.new(0, 0, 0)
	stroke.Parent = label
	label.Parent = gui

	local info = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, {
		Position = label.Position - UDim2.new(0, 0, 0.12, 0),
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(1.3, function()
		label:Destroy()
	end)
end

-- Index window ----------------------------------------------------------------------
local counts: { number } = {}

local indexButton = Instance.new("TextButton")
indexButton.Name = "IndexButton"
indexButton.AnchorPoint = Vector2.new(0, 1)
indexButton.Position = UDim2.new(0, 16, 1, -16)
indexButton.Size = UDim2.new(0, 110, 0, 44)
indexButton.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
indexButton.TextColor3 = Color3.new(1, 1, 1)
indexButton.Font = Enum.Font.GothamBold
indexButton.TextSize = 20
indexButton.Text = "Index"
indexButton.Parent = gui
corner(indexButton, 10)

local window = Instance.new("Frame")
window.Name = "IndexWindow"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.new(0.5, 0, 0.5, 0)
window.Size = UDim2.new(0, 380, 0, 440)
window.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
window.BackgroundTransparency = 0.05
window.Visible = false
window.Parent = gui
corner(window, 12)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(380, 440)
sizeLimit.Parent = window

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.new(0, 16, 0, 8)
title.Size = UDim2.new(1, -60, 0, 36)
title.Font = Enum.Font.GothamBlack
title.TextSize = 24
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.new(1, 1, 1)
title.Text = "Index"
title.Parent = window

local close = Instance.new("TextButton")
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, -10, 0, 10)
close.Size = UDim2.new(0, 32, 0, 32)
close.BackgroundColor3 = Color3.fromRGB(180, 50, 60)
close.TextColor3 = Color3.new(1, 1, 1)
close.Font = Enum.Font.GothamBold
close.TextSize = 18
close.Text = "X"
close.Parent = window
corner(close, 8)

local scroll = Instance.new("ScrollingFrame")
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.Position = UDim2.new(0, 12, 0, 52)
scroll.Size = UDim2.new(1, -24, 1, -64)
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = window
local rowsLayout = Instance.new("UIListLayout")
rowsLayout.Padding = UDim.new(0, 6)
rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowsLayout.Parent = scroll

local rows = {}
for i, tier in Config.Tiers do
	local row = Instance.new("Frame")
	row.LayoutOrder = i
	row.Size = UDim2.new(1, -8, 0, 42)
	row.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
	row.Parent = scroll
	corner(row, 8)

	local swatch = Instance.new("Frame")
	swatch.Position = UDim2.new(0, 8, 0.5, -13)
	swatch.Size = UDim2.new(0, 26, 0, 26)
	swatch.Parent = row
	corner(swatch, 13)
	local swStroke = Instance.new("UIStroke")
	swStroke.Color = tier.Color2
	swStroke.Thickness = 2
	swStroke.Parent = swatch

	local function text(x: number, w: number, align, size: number)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.new(0, x, 0, 0)
		l.Size = UDim2.new(w, 0, 1, 0)
		l.Font = Enum.Font.GothamBold
		l.TextSize = size
		l.TextXAlignment = align
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Parent = row
		return l
	end
	local name = text(44, 0.42, Enum.TextXAlignment.Left, 18)
	local chance = text(0, 0.72, Enum.TextXAlignment.Right, 16)
	chance.Text = "1/" .. tier.Chance
	chance.TextColor3 = Color3.fromRGB(190, 190, 205)
	local count = text(0, 0.95, Enum.TextXAlignment.Right, 18)

	rows[i] = { Swatch = swatch, Stroke = swStroke, Name = name, Count = count }
end

local function refreshIndex()
	for i, tier in Config.Tiers do
		local r = rows[i]
		local n = counts[i] or 0
		if n > 0 then
			r.Name.Text = tier.Name
			r.Name.TextColor3 = tier.Name == "Secret" and tier.Color2 or tier.Color
			r.Swatch.BackgroundColor3 = tier.Color
			r.Stroke.Enabled = true
		else
			r.Name.Text = "???"
			r.Name.TextColor3 = Color3.fromRGB(120, 120, 130)
			r.Swatch.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
			r.Stroke.Enabled = false
		end
		r.Count.Text = "x" .. n
	end
end

local function setIndexOpen(open: boolean)
	if open and not window.Visible then
		playSound(Config.IndexOpenSound, 0.6)
		refreshIndex()
	end
	window.Visible = open
end

indexButton.Activated:Connect(function()
	setIndexOpen(not window.Visible)
end)
close.Activated:Connect(function()
	setIndexOpen(false)
end)

-- Collecting --------------------------------------------------------------------------
BallCollected.OnClientEvent:Connect(function(tierIndex: number, newCounts: { number })
	local tier = Config.Tiers[tierIndex]
	if not tier then
		return
	end
	counts = newCounts
	refreshIndex()
	popup(tier)
	local id = tierIndex >= Config.AnnounceMinTier and Config.CollectSoundRare or Config.CollectSoundCommon
	playSound(id, 0.5 + 0.06 * tierIndex)
end)

task.spawn(function()
	local ok, result = pcall(function()
		return GetCounts:InvokeServer()
	end)
	if ok and result then
		counts = result
	end
	refreshIndex()
end)
