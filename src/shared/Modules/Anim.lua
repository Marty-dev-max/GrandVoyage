-- Anim: plays the game's animation clips through Roblox's own Animator (works with both Motor6D and the newer
-- AnimationConstraint joints, blends with walk/idle, and replicates: the server plays monsters, each client plays
-- its own character). Clips live in Config/AnimClips; uploaded ids in Config/Animations (tools/build_anims.luau +
-- upload_models.py --type Animation). A clip without an id, or whose asset will not load (e.g. a group-owned place
-- that cannot use the owner's animations), is built at runtime and registered locally with KeyframeSequenceProvider.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Clips = require(ReplicatedStorage.Shared.Config.AnimClips)
local AnimBuild = require(ReplicatedStorage.Shared.Modules.AnimBuild)
local okIds, Ids = pcall(require, ReplicatedStorage.Shared.Config.Animations)
if not okIds then
	Ids = {}
end

local Anim = {}
Anim.Clips = Clips
Anim.Stats = { played = 0, loaded = 0, fallback = 0, failed = 0, last = "-" }
Anim.FALLBACK_WAIT = 12 -- s an uploaded clip may take to load before Studio swaps in a runtime build (was 3)

local animations = {} -- name -> Animation instance
local localIds = {} -- name -> registered temp id
-- animator -> { name -> AnimationTrack }. 0.1.411: a STRONG table, emptied on Animator.Destroying. It was weak-keyed
-- (__mode "k"): Roblox may collect an Instance's Lua wrapper and hand out a new one, so entries vanished at GC and every
-- caller that asks Anim.Track each frame reloaded its clip ("AnimationTrack limit of 64 tracks exceeded" x36 for
-- Loco_Run / LeanL / LeanR once Locomotion stopped caching tracks itself in 0.1.402)
local tracks = {}

local function registered(name)
	if localIds[name] == nil then
		local clip = Clips[name]
		local ok, id = pcall(function()
			local kfs = AnimBuild.Build(name, clip, { Instance = Instance, CFrame = CFrame, Enum = Enum })
			return game:GetService("KeyframeSequenceProvider"):RegisterKeyframeSequence(kfs)
		end)
		localIds[name] = ok and id or false
		if ok then
			Anim.Stats.fallback += 1
		else
			warn("[Anim] could not build " .. name .. ": " .. tostring(id))
		end
	end
	return localIds[name] or nil
end

local function animation(name, forceLocal)
	if not forceLocal and animations[name] then
		return animations[name]
	end
	local clip = Clips[name]
	-- Kimodo / reworked previews: the new keys, not the old upload; in Studio only (a live server cannot play runtime builds)
	local useId = not forceLocal and Ids[name] and not (clip and clip.preview and RunService:IsStudio())
	local id = useId and ("rbxassetid://" .. Ids[name]) or registered(name)
	if not id then
		return nil
	end
	local a = Instance.new("Animation")
	a.Name = name
	a.AnimationId = id
	animations[name] = a
	return a
end

-- 0.1.44: the AnimationId string for a clip (uploaded id, else a Studio-only runtime build), e.g. for Animate slots
function Anim.Id(name)
	local a = animation(name)
	return a and a.AnimationId or nil
end

function Anim.Animator(humanoid)
	if not humanoid then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator and RunService:IsServer() then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	return animator
end

-- the track for `name` on this humanoid (loaded once and cached)
function Anim.Track(humanoid, name)
	local clip = Clips[name]
	local animator = Anim.Animator(humanoid)
	if not clip or not animator then
		return nil
	end
	local list = tracks[animator]
	if not list then
		list = {}
		tracks[animator] = list
		animator.Destroying:Connect(function()
			tracks[animator] = nil
		end)
	end
	local tr = list[name]
	if tr then
		return tr
	end
	local a = animation(name)
	if not a then
		return nil
	end
	local ok, res = pcall(animator.LoadAnimation, animator, a)
	if not ok then
		warn("[Anim] LoadAnimation " .. name .. " failed: " .. tostring(res))
		Anim.Stats.failed += 1
		return nil
	end
	tr = res
	tr.Priority = Enum.AnimationPriority[clip.priority or "Action"]
	tr.Looped = clip.loop == true
	list[name] = tr
	Anim.Stats.loaded += 1
	-- an uploaded asset that never loads (Length stays 0): fall back to the local build on clients.
	-- 0.1.401 (owner: "the run looks like a fast walk"): the old check gave up after 3 s, but tracks loaded at spawn
	-- (Locomotion's Loco_Run / LeanL / LeanR) were still downloading while the client was busy, so a good asset was
	-- swapped for a local copy that started at FULL weight (t2:Play() default) while Locomotion kept weighting the old
	-- track. Now: wait up to FALLBACK_WAIT s for the asset (re-checking every second), swap only in Studio (a live
	-- server cannot play runtime builds: there the asset just keeps loading), and the copy takes over the old track's
	-- weight / speed / time so nothing plays at a weight nobody set. Callers must ask Anim.Track every time (never cache
	-- the track) so they follow the swap.
	if Ids[name] and RunService:IsClient() and RunService:IsStudio() then
		task.spawn(function()
			local t0 = os.clock()
			while tr.Length == 0 and list[name] == tr and os.clock() - t0 < Anim.FALLBACK_WAIT do
				task.wait(1)
			end
			if tr.Length == 0 and list[name] == tr then
				Anim.Stats.failed += 1
				warn(string.format("[Anim] %s (%s) did not load in %d s; using a local copy", name, tostring(Ids[name]), Anim.FALLBACK_WAIT))
				local la = animation(name, true)
				if la then
					local ok2, t2 = pcall(animator.LoadAnimation, animator, la)
					if ok2 then
						t2.Priority = tr.Priority
						t2.Looped = tr.Looped
						-- the old track must not live on untracked: once its asset finished loading it played
						-- forever and nothing could stop it (owner: stuck in the fly pose after a flying dash)
						local wasPlaying, weight, speed, at = tr.IsPlaying, tr.WeightTarget, tr.Speed, tr.TimePosition
						tr:Stop(0)
						list[name] = t2
						Ids[name] = nil
						if wasPlaying then
							t2:Play(0.1, math.max(weight, 0.001), speed)
							pcall(function()
								t2.TimePosition = at
							end)
						end
					end
				end
			end
		end)
	end
	return tr
end

-- play a clip; opts = { fade, speed, weight }
function Anim.Play(humanoid, name, opts)
	local tr = Anim.Track(humanoid, name)
	if not tr then
		return nil
	end
	opts = opts or {}
	tr:Play(opts.fade or 0.06, opts.weight or 1, opts.speed or 1)
	Anim.Stats.played += 1
	Anim.Stats.last = name
	return tr
end

function Anim.Stop(humanoid, name, fade)
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local list = animator and tracks[animator]
	local tr = list and list[name]
	-- no IsPlaying check: a track still loading reads false and then played on forever (fly pose after landing)
	if tr then
		tr:Stop(fade or 0.2)
	end
	-- and every other playing track of this clip (orphans from a reload): matched by the Animation's name
	if animator then
		for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
			if t ~= tr and t.Animation and t.Animation.Name == name then
				t:Stop(fade or 0.2)
			end
		end
	end
end

-- 0.1.327: can every client see this clip when the SERVER plays it? (uploaded, or a Studio test where runtime builds work)
function Anim.Playable(name)
	return Clips[name] ~= nil and (Ids[name] ~= nil or RunService:IsStudio())
end

function Anim.Strike(name)
	local c = Clips[name]
	return c and c.strike or 0.12
end

return Anim
