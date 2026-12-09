--!strict
-- On-screen Points counter. The leaderstat alone isn't enough: on phones
-- the player list is hidden, so Points would be invisible.

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local points = player:WaitForChild("leaderstats"):WaitForChild("Points") :: IntValue

local gui = Instance.new("ScreenGui")
gui.Name = "PointsDisplay"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- stays below the top bar / notch

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 8)
label.Size = UDim2.fromOffset(200, 44)
label.BackgroundColor3 = Color3.new(0, 0, 0)
label.BackgroundTransparency = 0.4
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.GothamBold
label.TextSize = 26
label.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = label

local function update()
	label.Text = "Points: " .. points.Value
end
points.Changed:Connect(update)
update()

gui.Parent = player:WaitForChild("PlayerGui")
