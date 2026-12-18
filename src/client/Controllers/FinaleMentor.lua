-- FinaleMentor (G2, 0.1.478, Brief B phase 2; docs/Story-Bible.md sec 6): your Origin's mentor, held on the platform
-- of the Mist Commodore's square on Epilogue from main step E06 until E09 is done. CLIENT-LOCAL: each player sees
-- only their own mentor (Config/Quests Q.Mentors by Origin). Kid-safe (owner rule for this beat): the mentor just
-- stands there in Seastone cuffs (Controllers/Cuffs.Wear); no rope, no kneeling, no raised weapon.
--   * the figure is a copy of the mentor's own map NPC (its Origin island; WorldCull may have stashed it, the parts are
--     still there), tagged NPC with Role "Mentor" / Island "Epilogue", so UI/Quest's `at = { npc = "Mentor" }` pin and
--     Controllers/Cutscene (npc = name: the copy in workspace wins and is hidden while its actor plays) find it
--   * its own Talk prompt is on only during E09: FinaleTalk (server checks the step + that you stand by the platform)
--     -> Cutscene "Finale_<origin>" (Config/Cutscenes; the E09 dialog if it cannot play) -> FinaleDone completes E09
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Modules.Net)
local Quests = require(Shared.Config.Quests)
local Islands = require(Shared.Config.Islands)
local State = require(script.Parent.Parent.State)
local Cuffs = require(script.Parent.Cuffs)
local Cutscene = require(script.Parent.Cutscene)

local FinaleMentor = {}
local player = Players.LocalPlayer

local ACTIVE = { E06 = true, E07 = true, E08 = true, E09 = true }
local NEAR = 650 -- built once you are this close to the platform (flat studs), removed when you sail off

local mentor, prompt, builtFor, busy

-- the platform (World/Epilogue bossSquare), turned with the island like every offset (Config/Islands turn)
local function spot()
	local isl = Islands.ById.Epilogue
	local base = isl and isl.localOffsets and isl.localOffsets.boss
	if not base then
		return nil, nil
	end
	local v = base + Quests.FinalePlatform
	local c, s = math.cos(isl.yaw or 0), math.sin(isl.yaw or 0)
	local pos = Vector3.new(isl.x + c * v.X + s * v.Y, 0, (isl.z or 0) - s * v.X + c * v.Y)
	local face = Vector3.new(s, 0, c) -- local +Z (the square) turned
	return pos, face
end
FinaleMentor.Spot = spot

local function sourceOf(name)
	local stashed
	for _, m in ipairs(CollectionService:GetTagged("NPC")) do
		if m:IsA("Model") and m.Name == name and m ~= mentor and m:FindFirstChildWhichIsA("BasePart", true) then
			if m:IsDescendantOf(workspace) then
				return m
			end
			stashed = stashed or m
		end
	end
	if stashed then
		return stashed
	end
	local world = workspace:FindFirstChild("World")
	local m = world and world:FindFirstChild(name, true)
	return (m and m:IsA("Model")) and m or nil
end

local function clear()
	if mentor then
		pcall(Cuffs.Remove, mentor)
		mentor:Destroy()
	end
	mentor, prompt, builtFor = nil, nil, nil
end

local function talk()
	if busy then
		return
	end
	busy = true
	local r = Net.Request("FinaleTalk")
	if r and r.ok then
		local origin = player:GetAttribute("Origin")
		local id = "Finale_" .. tostring(Quests.Mentors[origin or ""] and origin or Quests.MentorDefault)
		local played = Cutscene.Has(id) and Cutscene.Play(id)
		if not played then
			local Quest = require(script.Parent.Parent.UI.Quest)
			local e09 = Quests.ById.E09
			pcall(Quest.Dialog, Quests.SpeakerOf(e09), Quests.DialogFor(e09, origin))
		end
		Net.Request("FinaleDone")
	end
	busy = false
end

local function build(m, pos, face)
	local src = sourceOf(m.name)
	if not src then
		return nil
	end
	local c = src:Clone()
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(c)) do
		CollectionService:RemoveTag(c, tag)
	end
	c.Name = m.name
	c:SetAttribute("Role", "Mentor")
	c:SetAttribute("Island", "Epilogue")
	c:SetAttribute("SubTitle", nil)
	-- feet on the deck: ray down onto the platform (the island is close, so WorldCull has it in)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excl = { c }
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(excl, p.Character)
	end
	params.FilterDescendantsInstances = excl
	local hit = workspace:Raycast(pos + Vector3.new(0, 300, 0), Vector3.new(0, -600, 0), params)
	if not hit then
		c:Destroy()
		return nil
	end
	local feet = hit.Position
	c:PivotTo(CFrame.lookAt(feet, feet + face))
	local box, size = c:GetBoundingBox()
	c:PivotTo(c:GetPivot() + Vector3.new(0, feet.Y - (box.Y - size.Y / 2), 0))
	local root = c.PrimaryPart or c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart", true)
	if root then
		root.Anchored = true
	end
	c.Parent = workspace
	CollectionService:AddTag(c, "NPC")
	pcall(Cuffs.Wear, c)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Talk"
	pp.ObjectText = m.name
	pp.MaxActivationDistance = 14
	pp.RequiresLineOfSight = false
	pp.Enabled = false
	pp.Parent = root
	pp.Triggered:Connect(function()
		task.spawn(talk)
	end)
	prompt = pp
	return c
end

local function step()
	local q = State.quest
	local id = q and not q.event and q.id
	local origin = player:GetAttribute("Origin")
	local key = id and ACTIVE[id] and tostring(origin) or nil
	local pos, face = spot()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local near = pos and root and Vector2.new(root.Position.X - pos.X, root.Position.Z - pos.Z).Magnitude < NEAR
	if not key or not near then
		if mentor and not Cutscene.Playing then
			clear()
		end
		return
	end
	if mentor and (builtFor ~= key or not mentor.Parent) then
		clear()
	end
	if not mentor then
		mentor = build(Quests.MentorOf(origin), pos, face)
		builtFor = mentor and key or nil
	end
	if prompt then
		prompt.Enabled = id == "E09" and not busy
	end
end

function FinaleMentor.Start()
	task.spawn(function()
		while true do
			pcall(step)
			task.wait(1)
		end
	end)
end

return FinaleMentor
