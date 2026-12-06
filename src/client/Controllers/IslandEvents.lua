-- IslandEvents (client, U5 Legends, docs/Plan-Legends.md sec 4): draws the raids running on islands from workspace
-- attributes "IslandEvent_<island>" = "id|kind|name|x|z|endsAt|note" (server Services/IslandEventService): a light
-- column at the spot + an always-on-top tag (name, distance, time left, raiders left), and a banner when one starts on
-- the island you are standing on (player attribute OnIsland, AffinityService).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Islands = require(ReplicatedStorage.Shared.Config.Islands)
local UI = require(script.Parent.Parent.UI.UIKit)

local IslandEvents = {}
local player = Players.LocalPlayer
local PREFIX = "IslandEvent_"

local COLORS = { ShopRaid = Color3.fromRGB(255, 120, 90), FarmRaid = Color3.fromRGB(150, 220, 90), DockRaid = Color3.fromRGB(120, 180, 255), Skirmish = Color3.fromRGB(235, 90, 200) }
IslandEvents.COLORS = COLORS

local shown = {} -- island -> { id, ev, folder, info }

local function parse(s)
	if type(s) ~= "string" or s == "" then
		return nil
	end
	local id, kind, name, x, z, ends, note = string.match(s, "^(%d+)|(%w+)|([^|]*)|(%-?%d+)|(%-?%d+)|(%d+)|(.*)$")
	if not id then
		return nil
	end
	return { id = tonumber(id), kind = kind, name = name, x = tonumber(x), z = tonumber(z), ends = tonumber(ends), note = note }
end

-- every running island event: { [islandId] = ev }
function IslandEvents.Current()
	local out = {}
	for k, v in pairs(workspace:GetAttributes()) do
		if string.sub(k, 1, #PREFIX) == PREFIX then
			out[string.sub(k, #PREFIX + 1)] = parse(v)
		end
	end
	return out
end

local function build(island, ev)
	local color = COLORS[ev.kind] or Color3.new(1, 1, 1)
	local folder = Instance.new("Folder")
	folder.Name = "GVIslandEvent_" .. island
	local col = Instance.new("Part")
	col.Name = "Beacon"
	col.Anchored, col.CanCollide, col.CanQuery, col.CanTouch, col.CastShadow = true, false, false, false, false
	col.Material = Enum.Material.Neon
	col.Color = color
	col.Transparency = 0.6
	col.Size = Vector3.new(3, 500, 3)
	col.CFrame = CFrame.new(ev.x, GameConfig.SeaLevel + 250, ev.z)
	col.Parent = folder
	local anchor = Instance.new("Part")
	anchor.Name = "Tag"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(ev.x, GameConfig.SeaLevel + 70, ev.z)
	anchor.Parent = folder
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.MaxDistance = 2500
	bb.Size = UDim2.fromOffset(240, 54)
	bb.LightInfluence = 0
	bb.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0.55, 0)
	label.Font = Enum.Font.Arcade
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = string.upper(ev.name) -- no emoji: the pixel font draws them as boxes
	label.Parent = bb
	local info = label:Clone()
	info.Position = UDim2.fromScale(0, 0.55)
	info.Size = UDim2.new(1, 0, 0.45, 0)
	info.TextColor3 = Color3.new(1, 1, 1)
	info.Text = ""
	info.Parent = bb
	folder.Parent = workspace
	return folder, info
end

local function refresh(island)
	local ev = parse(workspace:GetAttribute(PREFIX .. island))
	local old = shown[island]
	if not ev then
		if old then
			old.folder:Destroy()
			shown[island] = nil
		end
		return
	end
	if old and old.id == ev.id then
		old.ev = ev -- (raiders left changed)
		return
	end
	if old then
		old.folder:Destroy()
	end
	local folder, info = build(island, ev)
	shown[island] = { id = ev.id, ev = ev, folder = folder, info = info }
	if player:GetAttribute("OnIsland") == island and ev.ends - workspace:GetServerTimeNow() > 20 then
		local isl = Islands.ById[island]
		UI.Banner(ev.name, ev.kind == "Skirmish" and "Marines and pirates clash: help a side" or ((isl and isl.name or "The island") .. " needs you: beat every raider in time"), COLORS[ev.kind])
	end
end

function IslandEvents.Start()
	workspace.AttributeChanged:Connect(function(k)
		if string.sub(k, 1, #PREFIX) == PREFIX then
			refresh(string.sub(k, #PREFIX + 1))
		end
	end)
	for island in pairs(IslandEvents.Current()) do
		refresh(island)
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			local cam = workspace.CurrentCamera
			if cam then
				local p = cam.CFrame.Position
				for _, s in pairs(shown) do
					local ev = s.ev
					local d = math.floor(Vector2.new(p.X - ev.x, p.Z - ev.z).Magnitude)
					local left = math.max(0, math.floor(ev.ends - workspace:GetServerTimeNow()))
					s.info.Text = string.format("%dm  %d:%02d%s", d, left // 60, left % 60, ev.note ~= "" and ("  " .. ev.note) or "")
				end
			end
		end
	end)
end

return IslandEvents
