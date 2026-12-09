--!strict
-- Colours the upgrade pads for this player:
--   grey   = locked (buy what it branches from first)
--   orange = unlocked, not enough points yet
--   green  = can buy now, step on it
--   blue   = owned

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Upgrades = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Upgrades"))

local player = Players.LocalPlayer
local folder = workspace:WaitForChild("UpgradeButtons")
local points = player:WaitForChild("leaderstats"):WaitForChild("Points") :: IntValue

local LOCKED = Color3.fromRGB(120, 120, 120)
local SAVING = Color3.fromRGB(255, 150, 40)
local BUYABLE = Color3.fromRGB(70, 220, 90)
local OWNED = Color3.fromRGB(60, 120, 255)

local function refresh()
	for _, u in Upgrades.list do
		local pad = folder:FindFirstChild(u.id) :: BasePart?
		if pad then
			if Upgrades.owns(player, u.id) then
				pad.Color = OWNED
			elseif not Upgrades.unlocked(player, u) then
				pad.Color = LOCKED
			elseif points.Value >= u.cost then
				pad.Color = BUYABLE
			else
				pad.Color = SAVING
			end
		end
	end
end

points.Changed:Connect(refresh)
player.AttributeChanged:Connect(refresh)
folder.ChildAdded:Connect(refresh)
refresh()
