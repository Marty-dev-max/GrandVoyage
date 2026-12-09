-- ShipLife (R6 L5, 0.1.298-remake): the client side of Services/ShipLifeService + the guards' lines of
-- Services/TownGateService (Config/LivingWorld).
--  * FX "CrewSay" { model, text, seconds }: a speech bubble over a sailor / guard (NpcTalk.Bubble)
--  * FX "Shanty" { model, root, song, seconds, leader, singers, instrument }: the song plays ON the ship (a looped
--    licensed track attached to the ship's root, heard around it), your own music channel ducks while you are close,
--    singers bob their lyric lines in bubbles (gold) every Shanty.LyricEvery s, music notes float off the leader
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local LW = require(ReplicatedStorage.Shared.Config.LivingWorld)
local Audio = require(script.Parent.Audio)
local NpcTalk = require(script.Parent.NpcTalk)

local ShipLife = {}

local player = Players.LocalPlayer
local SH = LW.Shanty
local LYRIC = Color3.fromRGB(255, 238, 170)
local playing = {} -- ship model -> { sound, untilT }
local ducked = false

local function myPos()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

-- notes: small gold blocks that float up off the leader and fade (no glyphs: the pixel font has none)
local function notes(model, seconds)
	local part = model and model.Parent and (model:FindFirstChild("VoxelHead", true) or model.PrimaryPart)
	if not part then
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds and part.Parent do
			local n = Instance.new("Part")
			n.Anchored, n.CanCollide, n.CanQuery, n.CanTouch = true, false, false, false
			n.Size = Vector3.new(0.35, 0.35, 0.35)
			n.Material = Enum.Material.Neon
			n.Color = Color3.fromRGB(255, 214, 90)
			local side = (math.random() - 0.5) * 2.4
			n.CFrame = part.CFrame * CFrame.new(side, 1.6, 0)
			n.Parent = workspace
			-- a note = a head block + a stem block
			local stem = n:Clone()
			stem.Size = Vector3.new(0.12, 0.6, 0.12)
			stem.CFrame = n.CFrame * CFrame.new(0.15, 0.35, 0)
			stem.Parent = workspace
			local rise = Vector3.new((math.random() - 0.5) * 1.5, 3.5, (math.random() - 0.5) * 1.5)
			for _, b in ipairs({ n, stem }) do
				TweenService:Create(b, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { CFrame = b.CFrame + rise, Transparency = 1 }):Play()
				Debris:AddItem(b, 1.7)
			end
			task.wait(0.45 + math.random() * 0.3)
		end
	end)
end

local function updateDuck()
	local pos = myPos()
	local want = false
	local now = os.clock()
	for m, s in pairs(playing) do
		if now >= s.untilT or not m.Parent then
			playing[m] = nil
		elseif pos and s.root and s.root.Parent and (s.root.Position - pos).Magnitude <= SH.Range then
			want = true
		end
	end
	if want ~= ducked then
		ducked = want
		if Audio.DuckMusic then
			Audio.DuckMusic(want and SH.Duck or 1, 1.2)
		end
	end
end

local function onShanty(d)
	local model, root = d.model, d.root
	if not (model and root and root.Parent) then
		return
	end
	local seconds = tonumber(d.seconds) or SH.Seconds
	local song = SH.Songs[tonumber(d.song) or 1] or SH.Songs[1]
	local old = playing[model]
	if old and old.sound then
		old.sound:Destroy()
	end
	local sound = Audio.Attach(SH.Music, root, SH.Range)
	local entry = { sound = sound, untilT = os.clock() + seconds, root = root }
	playing[model] = entry
	if sound then
		local vol = sound.Volume -- Config/Sounds volume
		sound.Volume = 0
		TweenService:Create(sound, TweenInfo.new(1.5), { Volume = vol }):Play()
		task.delay(seconds - 2, function()
			if sound.Parent then
				TweenService:Create(sound, TweenInfo.new(2), { Volume = 0 }):Play()
				Debris:AddItem(sound, 2.1)
			end
		end)
	end
	updateDuck()
	notes(d.leader, seconds - 2)
	-- lyric bubbles: the lines in order, sung by the singers in turn (the leader first)
	local singers = {}
	if d.leader then
		table.insert(singers, d.leader)
	end
	for _, s in ipairs(type(d.singers) == "table" and d.singers or {}) do
		if s ~= d.leader then
			table.insert(singers, s)
		end
	end
	if #singers == 0 then
		return
	end
	task.spawn(function()
		local i = 0
		local t0 = os.clock()
		task.wait(1.5)
		while os.clock() - t0 < seconds - 3 and playing[model] == entry do
			i += 1
			local line = song.lines[(i - 1) % #song.lines + 1]
			local who = singers[(i - 1) % #singers + 1]
			local pos = myPos()
			if who and who.Parent and pos and (root.Position - pos).Magnitude <= SH.Range then
				NpcTalk.Bubble(who, line, SH.LyricEvery - 0.3, LYRIC)
			end
			task.wait(SH.LyricEvery)
		end
	end)
end

function ShipLife.Start()
	Net.OnFX(function(kind, d)
		if type(d) ~= "table" then
			return
		end
		if kind == "CrewSay" then
			if d.model and type(d.text) == "string" then
				pcall(NpcTalk.Bubble, d.model, d.text, tonumber(d.seconds) or LW.Chatter.Seconds)
			end
		elseif kind == "Shanty" then
			local ok, err = pcall(onShanty, d)
			if not ok then
				warn("[ShipLife]", err)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			pcall(updateDuck)
		end
	end)
end

return ShipLife
