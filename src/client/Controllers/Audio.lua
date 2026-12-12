-- Audio: plays UI / SFX / music with per-group volume (Settings) and 3D positional sounds.
-- This is the game's SoundManager (0.1.329-remake): every sound key lives in Config/Sounds.
--   Audio.Play2D(key, opts)           UI / notifications (no position)
--   Audio.Play3D(key, at, opts)       at = Vector3 (fixed spot) | BasePart / Attachment / Model (follows it)
--   Audio.PlayVaried(key, range, opts) random pitch +-range so repeats differ (keys with `vary` do it on every Play)
--   Audio.Has(key) / Audio.Pick(new, old)  true / the new key once it has a real id, else the old one
-- A key whose id is "rbxassetid://0" (not picked yet, see docs/Sound-Keywords.md) plays nothing, silently.
-- Why Sound and not the new AudioPlayer/AudioEmitter API: the Settings sliders, the underwater muffle and the warm EQ
-- all ride on SoundGroups + SoundEffects; Sound is not deprecated, so the working pipeline stays.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local Audio = {}
local groups = {}
for _, name in ipairs({ "UI", "SFX", "Music", "Ambience", "Voice" }) do -- Voice (0.1.452): spoken lines, own slider
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = 1
	g.Parent = SoundService
	groups[name] = g
end
local holder = Instance.new("Folder")
holder.Name = "ClientSounds"
holder.Parent = SoundService
local anchor = Instance.new("Part")
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.Transparency = 1
anchor.Size = Vector3.one
anchor.Name = "SoundAnchor"
anchor.Parent = workspace
local master = 1
local lastPlayed = {}

-- a usable asset id: not empty and not the "rbxassetid://0" placeholder (a key still waiting for its Creator Store id)
local function real(id)
	return type(id) == "string" and id ~= "" and id ~= "rbxassetid://0" and id ~= "0"
end
-- 0.1.441 sound sheets: many short takes packed in one uploaded file (upload quota). A key with `sheet` (the sheet's
-- key) + `takes` ({start, length} in seconds) plays one random take through PlaybackRegion; def.id stays the old file
-- (rollback = delete the sheet id or the key's `sheet` line)
local function sheetId(def)
	local sh = def.sheet and Sounds[def.sheet]
	if sh and real(sh.id) and type(def.takes) == "table" and #def.takes > 0 then
		return sh.id
	end
	return nil
end
local function source(def, noSheet)
	-- `prefer` = another sound's file wins when it is uploaded (it is then played at its own pitch, see Audio.Play)
	local pref = def.prefer and Sounds[def.prefer]
	if pref then
		local sid = not noSheet and sheetId(pref)
		if sid then
			return sid, pref, true
		end
		if real(pref.id) then
			return pref.id, pref
		end
	end
	local own = not noSheet and sheetId(def)
	if own then
		return own, nil, true
	end
	if real(def.id) then
		return def.id
	end
	-- `alias` = reuse another sound's uploaded file (played with this one's pitch/volume)
	local other = def.alias and Sounds[def.alias]
	if other and real(other.id) then
		return other.id
	end
	return real(def.fallback) and def.fallback or nil
end

-- seconds since this key last played here (math.huge if never): lets two controllers that react to the same
-- moment skip the second copy (0.1.425: WaterFX splash + Underwater plunge both fired on falling into the sea)
function Audio.Since(name)
	local t = lastPlayed[name]
	return t and os.clock() - t or math.huge
end

-- true once the key has a real id of its own (placeholders "rbxassetid://0" do not count)
function Audio.Has(name)
	local def = Sounds[name]
	return def ~= nil and (real(def.id) or sheetId(def) ~= nil)
end
-- the new key once its id is pasted in, else the old key that played there before (so nothing goes quiet meanwhile)
function Audio.Pick(new, old)
	if Audio.Has(new) then
		return new, true
	end
	return old, false
end

-- 0.1.452: the effective volume of a group (its slider x Master), for audio outside SoundGroups (cutscene TTS)
function Audio.GroupVolume(group)
	local g = groups[group]
	return g and g.Volume or master
end

function Audio.SetVolume(group, v)
	if group == "Master" then
		master = v
		for _, g in pairs(groups) do
			g.Volume = (g:GetAttribute("Base") or 1) * master
		end
		return
	end
	local g = groups[group]
	if g then
		g:SetAttribute("Base", v)
		g.Volume = v * master
	end
end

-- the part a 3D sound should ride on: a BasePart / Attachment as is, a Model by its root
local function carrier(at)
	if typeof(at) ~= "Instance" or not at.Parent then
		return nil
	end
	if at:IsA("BasePart") or at:IsA("Attachment") then
		return at
	end
	if at:IsA("Model") then
		return at.PrimaryPart or at:FindFirstChild("HumanoidRootPart")
	end
	return nil
end

-- opts: { pos = Vector3, at = BasePart | Attachment | Model (sound follows it), pitch = n, volume = n, vary = n }
function Audio.Play(name, opts)
	local def = Sounds[name]
	if not def then
		return
	end
	local id, preferred, fromSheet = source(def)
	if not id or id == "" then
		return
	end
	if preferred then
		def = preferred
	end
	-- a sheet take: random region, its own pitch (`sheetPitch`, default 1: the old `pitch` tamed synth blips), no warm EQ
	local take = fromSheet and def.takes[math.random(#def.takes)] or nil
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < 0.03 then
		return -- avoid stacking the same sound in one frame
	end
	lastPlayed[name] = now
	opts = opts or {}
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (opts.volume or 1) * def.volume
	-- every sound wobbles +-3%; punches / slashes (`vary` in Config/Sounds, or opts.vary) wobble wider so repeats differ
	local vary = opts.vary or def.vary or 0.03
	local base = if take then (def.sheetPitch or 1) else (def.pitch or 1)
	s.PlaybackSpeed = (opts.pitch or 1) * base * (1 + (math.random() * 2 - 1) * vary)
	s.SoundGroup = groups[def.group]
	local life = 6
	if take then
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(take[1], take[1] + take[2])
		s.TimePosition = take[1]
		life = math.max(6, take[2] / math.max(0.3, s.PlaybackSpeed) + 1)
	end
	if def.warm and not take then
		-- v0.25.54: soften bright jingles (owner found the reward sounds shrill)
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain, eq.MidGain, eq.LowGain = -14, -2, 2
		eq.Parent = s
	end
	local ride = opts.at and carrier(opts.at)
	if ride then
		s.RollOffMaxDistance = def.rolloff or 260
		s.RollOffMinDistance = 12
		s.Parent = ride
		Debris:AddItem(s, math.max(life, opts.life or 0))
	elseif opts.pos then
		local att = Instance.new("Attachment")
		att.WorldPosition = opts.pos
		att.Parent = anchor
		s.RollOffMaxDistance = def.rolloff or 260
		s.RollOffMinDistance = 12
		s.Parent = att
		Debris:AddItem(att, life)
	else
		s.Parent = holder
		Debris:AddItem(s, life)
	end
	s:Play()
	return s
end

-- 2D: UI clicks, menus, notifications (heard the same everywhere, no position)
function Audio.Play2D(name, opts)
	local o = table.clone(opts or {})
	o.pos, o.at = nil, nil
	return Audio.Play(name, o)
end

-- 3D at a character / skill origin: `at` = Vector3 (a fixed spot) or a BasePart / Attachment / Model the sound follows.
-- Nothing plays when the instance is already gone (no sound from the middle of the map).
function Audio.Play3D(name, at, opts)
	local o = table.clone(opts or {})
	if typeof(at) == "Vector3" then
		o.pos, o.at = at, nil
	elseif carrier(at) then
		o.at, o.pos = at, nil
	else
		return nil
	end
	return Audio.Play(name, o)
end

-- a random pitch +-range (0.1 = +-10%) on top of the key's own pitch: punches, slashes, footsteps
function Audio.PlayVaried(name, range, opts)
	local o = table.clone(opts or {})
	o.vary = range or 0.1
	return Audio.Play(name, o)
end

-- a looping sound fixed to a part in the world (v0.25.34: the hum of a spawned Cursed Fruit); destroyed with the part
function Audio.Attach(name, parent, range)
	local def = Sounds[name]
	local id = def and source(def, true)
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = def.volume
	s.SoundGroup = groups[def.group]
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = range or 90
	s.Parent = parent
	s:Play()
	return s
end

-- Underwater (v0.22.4): everything you hear in the world goes dull and heavy: an equalizer on the SFX, Ambience and
-- Music groups cuts the highs and mids (UI clicks stay crisp). k = 0 (dry) .. 1 (fully submerged).
local muffles = {}
for _, name in ipairs({ "SFX", "Ambience", "Music" }) do
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "Underwater"
	eq.LowGain, eq.MidGain, eq.HighGain = 0, 0, 0
	eq.Priority = 10
	eq.Enabled = false
	eq.Parent = groups[name]
	muffles[name] = eq
end
function Audio.SetUnderwater(k)
	for name, eq in pairs(muffles) do
		eq.Enabled = k > 0.01
		eq.LowGain = 4 * k
		eq.MidGain = -14 * k
		eq.HighGain = -48 * k
		-- the surface world fades back while the underwater bed takes over
		local g = groups[name]
		g.Volume = (g:GetAttribute("Base") or 1) * master * (1 - (name == "Music" and 0.55 or 0.35) * k)
	end
end

-- Looping music/ambience with crossfade
-- 0.1.65 (owner: the sound sat in the middle of the head): ambience beds are not one 2D loop but 4 copies on 3D
-- emitters around the listener (world diagonals, so turning pans them), each started at a different point of the
-- file: the bed spreads wide around you instead of a mono point between the ears
local loops = {}
local rig = Instance.new("Part")
rig.Name = "AmbienceRig"
rig.Anchored, rig.CanCollide, rig.CanQuery, rig.CanTouch = true, false, false, false
rig.Transparency = 1
rig.Size = Vector3.one
rig.Parent = workspace
local SPOTS = {}
for k = 0, 3 do
	local a = Instance.new("Attachment")
	local ang = math.rad(45 + 90 * k)
	a.Position = Vector3.new(math.cos(ang), 0.2, math.sin(ang)) * 30
	a.Parent = rig
	SPOTS[k + 1] = a
end
game:GetService("RunService").RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		rig.CFrame = CFrame.new(cam.CFrame.Position)
	end
end)
-- the title menu owns the music channel while it is open (gameplay controllers' music requests wait behind it)
local musicOverride
local function newLoop(id, def, parent, spread)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = groups[def.group]
	if spread then
		s.RollOffMode = Enum.RollOffMode.Linear
		s.RollOffMinDistance, s.RollOffMaxDistance = 80, 2000 -- always full volume: only the direction changes
	end
	s.Parent = parent
	s:Play()
	return s
end
local musicDuck = 1 -- R6 L5 (0.1.298): the music channel's share while something louder and closer plays
local function loop(channel, name, fade, gain)
	local cur = loops[channel]
	if cur and cur.name == name and cur.gain == (gain or 1) then
		return
	end
	fade = fade or 1.5
	if cur then
		for _, old in ipairs(cur.sounds) do
			TweenService:Create(old, TweenInfo.new(fade), { Volume = 0 }):Play()
			Debris:AddItem(old, fade + 0.1)
		end
	end
	loops[channel] = nil
	local def = name and Sounds[name]
	local id = def and source(def, true)
	if not def or not id or id == "" then
		return
	end
	-- 0.1.462: the loading screen (src/first) starts the menu jazz before this module exists; take that Sound over
	-- instead of starting a second copy, so the track never restarts between the loading screen and the menu
	local early = channel == "music" and name == "MusicJazz" and SoundService:FindFirstChild("GVMenuJazz")
	if early and early:IsA("Sound") and early.IsPlaying then
		early.Name = "MenuJazzAdopted"
		early.SoundGroup = groups[def.group]
		early.Volume = def.volume * (gain or 1) * musicDuck
		early.Parent = holder
		loops[channel] = { name = name, gain = gain or 1, sounds = { early } }
		return
	elseif early then
		early:Destroy()
	end
	local sounds = {}
	local spread = def.group == "Ambience" and not def.flat -- 0.1.462: `flat` = one 2D wide-stereo bed around you
	local target = def.volume * (gain or 1)
	if channel == "music" then
		target *= musicDuck -- R6 L5: a shanty plays on a ship near you (Audio.DuckMusic)
	end
	if spread then
		for k, spot in ipairs(SPOTS) do
			local s = newLoop(id, def, spot, true)
			table.insert(sounds, s)
			task.spawn(function()
				if not s.IsLoaded then
					s.Loaded:Wait()
				end
				if s.Parent and s.TimeLength > 0 then
					s.TimePosition = s.TimeLength * (k - 1) / 4
				end
			end)
		end
		target *= 0.55 -- 4 uncorrelated copies add up to about twice one
	else
		table.insert(sounds, newLoop(id, def, holder, false))
	end
	for _, s in ipairs(sounds) do
		TweenService:Create(s, TweenInfo.new(fade), { Volume = target }):Play()
	end
	loops[channel] = { name = name, gain = gain or 1, sounds = sounds, unit = target / (gain or 1) }
end

-- 0.1.462: a loop whose level follows something every few frames (the sea bed by distance to open water). Starts the
-- loop if it is not playing, else only eases the volume: never a restart, so no pop.
function Audio.LoopGain(channel, name, gain, fade)
	local cur = loops[channel]
	if not cur or cur.name ~= name then
		loop(channel, name, fade or 1.5, math.max(gain, 0.001))
		return
	end
	cur.gain = gain
	for _, s in ipairs(cur.sounds) do
		if s.Parent then
			TweenService:Create(s, TweenInfo.new(fade or 0.3), { Volume = (cur.unit or 0) * gain }):Play()
		end
	end
end

-- R6 L5 (0.1.298, Controllers/ShipLife): duck the music channel to k (0..1) of its volume, 1 = back to normal
function Audio.DuckMusic(k, fade)
	musicDuck = math.clamp(tonumber(k) or 1, 0, 1)
	local cur = loops.music
	local def = cur and cur.name and Sounds[cur.name]
	if not def then
		return
	end
	for _, snd in ipairs(cur.sounds) do
		if snd.Parent then
			TweenService:Create(snd, TweenInfo.new(fade or 1), { Volume = def.volume * (cur.gain or 1) * musicDuck }):Play()
		end
	end
end

function Audio.Loop(channel, name, fade, gain)
	if channel == "music" and musicOverride then
		return
	end
	loop(channel, name, fade, gain)
end

-- name = a music track to force (menu), nil = give the channel back (silence until the world asks for something)
-- 0.1.64 (owner: the menu sound sat in the middle): in the menu the sea + wind beds carry the scene and the music
-- plays under them, quieter, with a hall reverb and softened highs, like a score rather than a speaker
local menuFx = {}
do
	local rv = Instance.new("ReverbSoundEffect")
	rv.DecayTime, rv.Density, rv.Diffusion, rv.DryLevel, rv.WetLevel = 2.8, 1, 1, -3, -9
	rv.Enabled = false
	rv.Parent = groups.Music
	local eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain, eq.MidGain, eq.HighGain = 0, -1, -3 -- in the world: a little softer than the raw track (score, not speaker)
	eq.Priority = 5
	eq.Parent = groups.Music
	menuFx = { rv, eq }
end
-- 0.1.468: true while the title menu / creator owns the music (Sailing keeps its own sea bed silent then: the menu has one)
function Audio.MenuOpen()
	return musicOverride ~= nil
end

function Audio.SetMenuMusic(name, fade)
	musicOverride = name
	loop("music", name, fade or 1.5, name and 0.6 or 1)
	loop("menuSea", name and "AmbienceSea" or nil, math.max((fade or 1.5) + 1, 3), 0.6) -- 0.1.468: soft bed (was gain 1.3), 3 s fade in
	loop("menuWind", name and "AmbienceWind" or nil, (fade or 1.5) + 1.5, 1.2)
	local rv, eq = menuFx[1], menuFx[2]
	rv.Enabled = name ~= nil
	if name then
		eq.LowGain, eq.MidGain, eq.HighGain = 1, -3, -7
	else
		eq.LowGain, eq.MidGain, eq.HighGain = 0, -1, -3
	end
end

return Audio
