-- ShipBottle (client, 0.1.48-remake, owner): "Ship in a Bottle", the first slot of the BASIC set, replaces the old
-- MENU > Ships button and the Shipwright's Launch for calling your ship.
--   ship out            -> use it = the ship goes back into the bottle (server SummonShip without a spot: it docks
--                          at a dock in range, else it is put away; refused while you or crew stand aboard)
--   no ship             -> use it = pick mode: a ring follows the pointer on the sea (green = open water in range,
--                          red = land / too far); click or tap = uncork there (SummonShip { pos }); use it again,
--                          right click or wait PICK_TIME = cancel
-- The server checks the same rules (ShipService openWater, GameConfig.Ship.BottleRange / BottleClear).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local GameConfig = require(Shared.Config.GameConfig)
local UI = require(script.Parent.Parent.UI.UIKit)

local Bottle = {}
local player = Players.LocalPlayer
local CFG = GameConfig.Ship
local PICK_TIME = 20
local GOOD, BAD = Color3.fromRGB(110, 255, 170), Color3.fromRGB(255, 80, 80)

local picking = false
local ring, conn, pickToken
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function myShip()
	local ships = workspace:FindFirstChild("Ships")
	return ships and ships:FindFirstChild("Ship_" .. player.UserId)
end

local function root()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function ignoreList()
	local list = { workspace:FindFirstChild("Ships"), workspace:FindFirstChild("VoxelSea"), workspace.CurrentCamera }
	for _, pl in ipairs(Players:GetPlayers()) do
		table.insert(list, pl.Character)
	end
	return list
end

local function isOcean(hit)
	local n = hit and hit.Instance.Name
	return n == "Water" or n == "CalmWater" or n == "WhirlPlug"
end

-- same test as the server (ShipService openWater): straight down at the spot and BottleClear around it = sea
local function openWater(pos)
	local k = CFG.BottleClear
	for _, o in ipairs({ Vector3.zero, Vector3.new(k, 0, 0), Vector3.new(-k, 0, 0), Vector3.new(0, 0, k), Vector3.new(0, 0, -k) }) do
		local hit = workspace:Raycast(pos + o + Vector3.new(0, 80, 0), Vector3.new(0, -100, 0), params)
		if not isOcean(hit) then
			return false
		end
	end
	return true
end

-- the sea point under the pointer (screen point in GUI space = InputObject.Position / TouchTapInWorld)
local function pointAt(screen)
	local cam = workspace.CurrentCamera
	local ray = cam:ScreenPointToRay(screen.X, screen.Y)
	params.FilterDescendantsInstances = ignoreList()
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
	if hit then
		return Vector3.new(hit.Position.X, GameConfig.SeaLevel, hit.Position.Z), isOcean(hit)
	end
	if ray.Direction.Y < -0.01 then -- past the drawn sea: the sea plane
		local t = (GameConfig.SeaLevel - ray.Origin.Y) / ray.Direction.Y
		return ray.Origin + ray.Direction * t, false
	end
	return nil, false
end

local function judge(pos, sea)
	local r = root()
	if not (pos and sea and r) then
		return false
	end
	if Vector2.new(pos.X - r.Position.X, pos.Z - r.Position.Z).Magnitude > CFG.BottleRange then
		return false
	end
	return openWater(pos)
end

local function makeRing()
	local m = Instance.new("Model")
	m.Name = "BottleRing"
	local cell, n = 2, 10 -- a square ring of blocks (voxel look), BottleClear across
	for i = 0, n - 1 do
		for _, side in ipairs({ { i, 0 }, { i, n - 1 }, { 0, i }, { n - 1, i } }) do
			local p = Instance.new("Part")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.Neon
			p.Size = Vector3.new(cell, 0.4, cell)
			p.Transparency = 0.25
			p:SetAttribute("Off", Vector3.new((side[1] - (n - 1) / 2) * cell * 1.4, 0, (side[2] - (n - 1) / 2) * cell * 1.4))
			p.Parent = m
		end
	end
	m.Parent = workspace.CurrentCamera
	return m
end

local function stop()
	picking = false
	pickToken = nil
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if ring then
		ring:Destroy()
		ring = nil
	end
end

local function place(screen)
	local pos, sea = pointAt(screen)
	local ok = judge(pos, sea)
	stop()
	if not ok then
		UI.Toast(pos and sea and "Too far, or too close to land: pick open water nearby" or "Click open water to uncork your ship", "bad")
		return
	end
	task.spawn(function()
		local res = Net.Request("SummonShip", { pos = pos })
		if res.ok and not res.msg then
			UI.Banner("Set Sail!", "W/S sails  •  A/D steer  •  use the bottle again to put the ship away", UI.Theme.Ocean)
		elseif res.msg then
			UI.Toast(res.msg, res.ok and "info" or "bad")
		end
	end)
end

function Bottle.Busy()
	return picking
end

-- the BASIC-set slot (Combat.CastSkill hands "ShipBottle" here)
function Bottle.Use()
	if picking then
		stop()
		return true
	end
	if myShip() then
		task.spawn(function()
			local res = Net.Request("SummonShip", {})
			if res.msg then
				UI.Toast(res.msg, res.ok and "info" or "bad")
			elseif res.ok then
				UI.Toast("Your ship is back in its bottle", "good")
			end
		end)
		return true
	end
	picking = true
	ring = makeRing()
	local token = {}
	pickToken = token
	UI.Toast("Click open water to uncork your ship", "info")
	conn = RunService.RenderStepped:Connect(function()
		local pos, sea = pointAt(UserInputService:GetMouseLocation() - Vector2.new(0, game:GetService("GuiService"):GetGuiInset().Y))
		local spotOk = judge(pos, sea)
		if ring then
			local parts = {}
			local cfs = {}
			local c = spotOk and GOOD or BAD
			for _, p in ipairs(ring:GetChildren()) do
				p.Color = c
				if pos then
					table.insert(parts, p)
					table.insert(cfs, CFrame.new(pos + p:GetAttribute("Off") + Vector3.new(0, 0.4, 0)))
				end
			end
			workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
	task.delay(PICK_TIME, function()
		if pickToken == token then
			stop()
		end
	end)
	return true
end

function Bottle.Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not picking or processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local at = input.Position
			task.defer(place, Vector2.new(at.X, at.Y))
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			stop()
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(pos, processedByUI)
		if picking and not processedByUI then
			task.defer(place, pos)
		end
	end)
	player.CharacterRemoving:Connect(stop)
end

return Bottle
