-- SeaEvents (remake R4, 0.1.53): draws the current sea event from workspace attribute "SeaEvent"
-- ("id|kind|name|x|z|endsAt|note", Services/SeaEventService): a tall light column at the spot plus an always-on-top
-- tag with the name, distance, time left and the event's note (crates left), and a banner when a new one starts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local UI = require(script.Parent.Parent.UI.UIKit)

local SeaEvents = {}

local COLORS = { Convoy = Color3.fromRGB(255, 200, 80), Salvage = Color3.fromRGB(110, 220, 210), Camp = Color3.fromRGB(255, 110, 70) }

local folder, label, info
local shownId

local function clear()
	if folder then
		folder:Destroy()
	end
	folder, label, info = nil, nil, nil
end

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

-- the running event (parsed), for the Map window marker
function SeaEvents.Current()
	return parse(workspace:GetAttribute("SeaEvent"))
end
SeaEvents.COLORS = COLORS

local function build(ev)
	clear()
	local color = COLORS[ev.kind] or Color3.new(1, 1, 1)
	folder = Instance.new("Folder")
	folder.Name = "GVSeaEvent"
	local col = Instance.new("Part")
	col.Name = "Beacon"
	col.Anchored, col.CanCollide, col.CanQuery, col.CanTouch, col.CastShadow = true, false, false, false, false
	col.Material = Enum.Material.Neon
	col.Color = color
	col.Transparency = 0.55
	col.Size = Vector3.new(4, 700, 4)
	col.CFrame = CFrame.new(ev.x, GameConfig.SeaLevel + 350, ev.z)
	col.Parent = folder
	local anchor = Instance.new("Part")
	anchor.Name = "Tag"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(ev.x, GameConfig.SeaLevel + 60, ev.z)
	anchor.Parent = folder
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.MaxDistance = math.huge
	bb.Size = UDim2.fromOffset(240, 54)
	bb.LightInfluence = 0
	bb.Parent = anchor
	label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0.55, 0)
	label.Font = Enum.Font.Arcade
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = string.upper(ev.name) -- no emoji: the pixel font draws them as boxes
	label.Parent = bb
	info = label:Clone()
	info.Position = UDim2.fromScale(0, 0.55)
	info.Size = UDim2.new(1, 0, 0.45, 0)
	info.TextColor3 = Color3.new(1, 1, 1)
	info.Text = ""
	info.Parent = bb
	folder.Parent = workspace
end

function SeaEvents.Start()
	local ev
	local function refresh()
		ev = parse(workspace:GetAttribute("SeaEvent"))
		if not ev then
			clear()
			shownId = nil
			return
		end
		if ev.id ~= shownId then
			build(ev)
			if shownId ~= nil or ev.ends - workspace:GetServerTimeNow() > 30 then
				UI.Banner(ev.name, "Sea event: follow the light column", COLORS[ev.kind])
			end
			shownId = ev.id
		end
	end
	workspace:GetAttributeChangedSignal("SeaEvent"):Connect(refresh)
	refresh()
	task.spawn(function()
		while true do
			task.wait(0.5)
			local cam = workspace.CurrentCamera
			if ev and info and cam then
				local p = cam.CFrame.Position
				local d = math.floor(Vector2.new(p.X - ev.x, p.Z - ev.z).Magnitude)
				local left = math.max(0, math.floor(ev.ends - workspace:GetServerTimeNow()))
				info.Text = string.format("%dm  %d:%02d%s", d, left // 60, left % 60, ev.note ~= "" and ("  " .. ev.note) or "")
			end
		end
	end)
end

return SeaEvents
