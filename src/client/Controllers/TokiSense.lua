-- TokiSense (0.1.271, owner 8 Dec 2026, task 4): what you see while YOUR Observation Toki is switched on (G).
-- Owner refs: colored silhouettes through walls; glowing blue silhouettes. Only you see it (local).
--   * every player and monster within range glows through walls (Highlight, AlwaysOnTop), in a color that says
--     good or bad (Config/Toki Toggle.Observation.Colors):
--       Ally    = same party (PartyId), same crew (GuildId) or a Roblox friend
--       Hostile = monsters (bosses violet); players who could fight you right now (both PvP ON, PvPOk) or are WANTED
--                 (Bounty >= GameConfig.PvPOpen.ForceBounty: huntable)
--       Neutral = everyone else
--   * movement is read: a velocity line (with an arrow head) shows where each one will be Lead seconds from now and a
--     short trail of dots shows where they just were (HandleAdornments, AlwaysOnTop: seen through walls too)
--   * range = Range x your Observation Mastery range (Lv 25 = x1.72); nearest MaxTargets only (Roblox draws 31
--     Highlights at most)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local TokiCfg = require(ReplicatedStorage.Shared.Config.Toki)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Sense = {}
local O = TokiCfg.Toggle.Observation
local player = Players.LocalPlayer
local folder
local tracked = {} -- model -> { hl, line, cone, dots = {}, trail = { positions }, color }
local friends = {} -- userId -> true / false (asked once)
local active = false

local function on()
	local char = player.Character
	return char ~= nil and char:GetAttribute("TokiObservation") == true
end

local function range()
	local lv = player:GetAttribute("TokiLv_Observation") or 1
	return O.Range * TokiCfg.RangeMult(lv)
end

local function isFriend(pl)
	local v = friends[pl.UserId]
	if v == nil then
		friends[pl.UserId] = false
		task.spawn(function()
			local ok, yes = pcall(function()
				return player:IsFriendsWith(pl.UserId)
			end)
			friends[pl.UserId] = ok and yes == true
		end)
		return false
	end
	return v
end

-- good or bad (see the top)
function Sense.ColorFor(model)
	local pl = Players:GetPlayerFromCharacter(model)
	if not pl then
		return model:GetAttribute("Boss") and O.Colors.Boss or O.Colors.Hostile
	end
	local party, myParty = pl:GetAttribute("PartyId"), player:GetAttribute("PartyId")
	local crew, myCrew = pl:GetAttribute("GuildId"), player:GetAttribute("GuildId")
	if (party ~= nil and party == myParty) or (crew ~= nil and crew ~= "" and crew == myCrew) or isFriend(pl) then
		return O.Colors.Ally
	end
	local wanted = (pl:GetAttribute("Bounty") or 0) >= ((GameConfig.PvPOpen and GameConfig.PvPOpen.ForceBounty) or 20000)
	if wanted or (pl:GetAttribute("PvPOk") and player:GetAttribute("PvPOk")) then
		return O.Colors.Hostile
	end
	return O.Colors.Neutral
end

local function drop(model)
	local t = tracked[model]
	if t then
		t.hl:Destroy()
		t.line:Destroy()
		t.cone:Destroy()
		for _, d in ipairs(t.dots) do
			d:Destroy()
		end
		tracked[model] = nil
	end
end

local function track(model)
	local t = tracked[model]
	if t then
		return t
	end
	local hl = Instance.new("Highlight")
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.05
	hl.Adornee = model
	hl.Parent = folder
	local line = Instance.new("LineHandleAdornment")
	line.AlwaysOnTop = true
	line.ZIndex = 6
	line.Thickness = 3
	line.Adornee = workspace.Terrain
	line.Transparency = 0.15
	line.Parent = folder
	local cone = Instance.new("ConeHandleAdornment")
	cone.AlwaysOnTop = true
	cone.ZIndex = 6
	cone.Height = 1.1
	cone.Radius = 0.45
	cone.Adornee = workspace.Terrain
	cone.Transparency = 0.15
	cone.Parent = folder
	t = { hl = hl, line = line, cone = cone, dots = {}, trail = {}, last = 0 }
	for i = 1, O.TrailDots do
		local d = Instance.new("SphereHandleAdornment")
		d.AlwaysOnTop = true
		d.ZIndex = 5
		d.Radius = 0.38 - 0.04 * i
		d.Adornee = workspace.Terrain
		d.Transparency = 1
		d.Parent = folder
		t.dots[i] = d
	end
	tracked[model] = t
	return t
end

local function candidates()
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= player and pl.Character then
			table.insert(out, pl.Character)
		end
	end
	local mobs = workspace:FindFirstChild("Monsters")
	for _, m in ipairs(mobs and mobs:GetChildren() or {}) do
		if m:IsA("Model") and not m:GetAttribute("Dead") then
			table.insert(out, m)
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("ShipCrew")) do
		if m:IsA("Model") and not m:GetAttribute("Dead") then
			table.insert(out, m)
		end
	end
	return out
end

local function clearAll()
	for m in pairs(tracked) do
		drop(m)
	end
end

-- pick the nearest targets in range (a few times a second)
local function refresh()
	local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not mine then
		clearAll()
		return
	end
	local r = range()
	local list = {}
	for _, m in ipairs(candidates()) do
		local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
		local hum = m:FindFirstChildOfClass("Humanoid")
		if root and (not hum or hum.Health > 0) then
			local dist = (root.Position - mine.Position).Magnitude
			if dist <= r then
				table.insert(list, { m = m, root = root, d = dist })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local keep = {}
	for i = 1, math.min(#list, O.MaxTargets) do
		local e = list[i]
		keep[e.m] = true
		local t = track(e.m)
		t.root = e.root
		local c = Sense.ColorFor(e.m)
		if t.color ~= c then
			t.color = c
			t.hl.FillColor = c
			t.hl.OutlineColor = c:Lerp(Color3.new(1, 1, 1), 0.35)
			t.line.Color3 = c:Lerp(Color3.new(1, 1, 1), 0.25)
			t.cone.Color3 = t.line.Color3
			for _, d in ipairs(t.dots) do
				d.Color3 = c
			end
		end
	end
	for m in pairs(tracked) do
		if not keep[m] or not m.Parent then
			drop(m)
		end
	end
end

-- every frame: the velocity lines and the trails
local function step()
	local now = os.clock()
	for m, t in pairs(tracked) do
		local root = t.root
		if not root or not root.Parent then
			drop(m)
		else
			local pos = root.Position
			local v = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
			local len = v.Magnitude * O.Lead
			if len > 1.2 then
				local dir = v.Unit
				t.line.CFrame = CFrame.lookAt(pos, pos + dir)
				t.line.Length = len
				t.line.Visible = true
				t.cone.CFrame = CFrame.lookAt(pos + dir * len, pos + dir * (len + 1))
				t.cone.Visible = true
			else
				t.line.Visible = false
				t.cone.Visible = false
			end
			if now - t.last >= O.TrailEvery then
				t.last = now
				table.insert(t.trail, 1, pos)
				if #t.trail > O.TrailDots then
					table.remove(t.trail)
				end
			end
			for i, d in ipairs(t.dots) do
				local p = t.trail[i + 1]
				if p and (p - pos).Magnitude > 0.6 then
					d.CFrame = CFrame.new(p)
					d.Transparency = 0.2 + 0.7 * (i / (#t.dots + 1))
				else
					d.Transparency = 1
				end
			end
		end
	end
end

function Sense.Start()
	folder = Instance.new("Folder")
	folder.Name = "ObservationSense"
	folder.Parent = workspace
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local want = on()
		if want ~= active then
			active = want
			if not active then
				clearAll()
			else
				acc = 1 -- look around at once
			end
		end
		if not active then
			return
		end
		acc += dt
		if acc >= 0.2 then
			acc = 0
			refresh()
		end
		step()
	end)
end

return Sense
