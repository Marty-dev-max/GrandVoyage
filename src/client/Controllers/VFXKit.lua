-- VFXKit (client, 0.1.213-remake): plays the skill VFX TEMPLATES of Shared/Modules/VFXTemplates (owner-editable in
-- ReplicatedStorage.VFXTemplates, defaults built in code when one is missing). Called from VFX handlers.Skill with the
-- skill FX payload d (from, to, char, radius, strike, travel). Returns true when the template replaces the old code
-- effect (its Replace attribute), false when the code effect should still play (template on top, or no template).
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Templates = require(ReplicatedStorage.Shared.Modules.VFXTemplates)

local Kit = {}
local cache = {} -- name -> default template built here (when the folder has none)

local function fxFolder()
	return workspace:FindFirstChild("ClientFX") or workspace
end

-- the template for `name`: the owner's (ReplicatedStorage.VFXTemplates) first, else the built-in default
function Kit.Get(name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	local folder = ReplicatedStorage:FindFirstChild(Templates.FolderName)
	local t = folder and folder:FindFirstChild(name)
	if t then
		return t
	end
	if cache[name] == nil then
		cache[name] = Templates.Build(name) or false
	end
	return cache[name] or nil
end

local function scaleSeq(s, k)
	local kps = {}
	for _, p in ipairs(s.Keypoints) do
		table.insert(kps, NumberSequenceKeypoint.new(p.Time, p.Value * k, p.Envelope * k))
	end
	return NumberSequence.new(kps)
end

-- 0.1.237: an emitter / beam / light with a `Tint` attribute (0..1) takes the colour of the hit that plays it:
-- Color = tint lightened toward white by Tint -> tint (0 = pure tint, 1 = white)
local WHITE = Color3.new(1, 1, 1)
local function applyTint(e, tint)
	local w = tonumber(e:GetAttribute("Tint"))
	if not w or not tint then
		return
	end
	local head = tint:Lerp(WHITE, math.clamp(w, 0, 1))
	if e:IsA("Light") then
		e.Color = head
	else
		e.Color = ColorSequence.new(head, tint)
	end
end

-- 0.1.237 Beam attributes: Sweep (s) = Attachment1 slides out from Attachment0 to its place (a cut drawn across),
-- FadeOut (s) = after Duration the beam fades away instead of switching off
local function animateBeam(e, dur)
	local sweep = tonumber(e:GetAttribute("Sweep")) or 0
	local fadeOut = tonumber(e:GetAttribute("FadeOut")) or 0
	local a0, a1 = e.Attachment0, e.Attachment1
	local base = e.Transparency
	local to = a1 and a1.Position
	local from = a0 and a0.Position
	if sweep > 0 and a1 and a0 and a1.Parent == a0.Parent then
		a1.Position = from
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if not e.Parent then
			conn:Disconnect()
			return
		end
		if sweep > 0 and to and from and a1.Parent == a0.Parent then
			local s = math.clamp(t / sweep, 0, 1)
			a1.Position = from:Lerp(to, 1 - (1 - s) * (1 - s))
		end
		if fadeOut > 0 and t > dur then
			local f = math.clamp((t - dur) / fadeOut, 0, 1)
			local kps = {}
			for _, kp in ipairs(base.Keypoints) do
				table.insert(kps, NumberSequenceKeypoint.new(kp.Time, kp.Value + (1 - kp.Value) * f))
			end
			e.Transparency = NumberSequence.new(kps)
			if f >= 1 then
				e.Enabled = false
				conn:Disconnect()
			end
		elseif t > math.max(dur, sweep) and fadeOut <= 0 then
			conn:Disconnect()
		end
	end)
end

-- play one phase Part of a template at cf; k = size scale; follow = a part to stay on (auras)
-- opts (0.1.237): tint = Color3 for the Tint-tagged pieces, len = stretch of Attachment positions (a longer cut)
function Kit.PlayPart(tpl, cf, k, follow, opts)
	k = k or 1
	opts = opts or {}
	local p = tpl:Clone()
	local off = p:GetAttribute("Offset")
	local base = cf * CFrame.new(typeof(off) == "Vector3" and off * math.max(1, k * 0.5 + 0.5) or Vector3.zero)
	p.CFrame = base
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.Transparency = 1
	p.Parent = fxFolder()
	local last = 0.2
	local dur = p:GetAttribute("Duration")
	for _, e in ipairs(p:GetDescendants()) do
		if e:IsA("Attachment") and opts.len and opts.len ~= 1 then
			e.Position *= opts.len
		end
	end
	for _, e in ipairs(p:GetDescendants()) do
		if e:IsA("ParticleEmitter") or e:IsA("Beam") or e:IsA("Light") then
			applyTint(e, opts.tint)
		end
		if e:IsA("ParticleEmitter") then
			if k ~= 1 then
				e.Size = scaleSeq(e.Size, k)
				e.Speed = NumberRange.new(e.Speed.Min * k, e.Speed.Max * k)
				e.Acceleration = e.Acceleration * k
			end
			e.Enabled = false
			local delay = tonumber(e:GetAttribute("EmitDelay")) or 0
			local count = tonumber(e:GetAttribute("EmitCount")) or 10
			local span = tonumber(e:GetAttribute("EmitDuration"))
			last = math.max(last, delay + (span or 0) + e.Lifetime.Max)
			task.delay(delay, function()
				if not e.Parent then
					return
				end
				if count > 0 then
					e:Emit(count)
				end
				if span and span > 0 then
					e.Enabled = true
					task.delay(span, function()
						e.Enabled = false
					end)
				end
			end)
		elseif e:IsA("Beam") or e:IsA("Trail") then
			local d = tonumber(e:GetAttribute("Duration")) or 0.4
			local fadeOut = e:IsA("Beam") and tonumber(e:GetAttribute("FadeOut")) or 0
			last = math.max(last, d + fadeOut + 0.5)
			if e:IsA("Beam") then
				if k ~= 1 then
					e.Width0, e.Width1 = e.Width0 * k, e.Width1 * k
				end
				animateBeam(e, d)
			end
			if fadeOut <= 0 then
				task.delay(d, function()
					e.Enabled = false
				end)
			end
		elseif e:IsA("Light") then
			local d = tonumber(e:GetAttribute("Duration")) or 0.4
			local b = e.Brightness
			e.Brightness = 0
			TweenService:Create(e, TweenInfo.new(math.min(0.08, d * 0.3)), { Brightness = b }):Play()
			task.delay(d * 0.3, function()
				TweenService:Create(e, TweenInfo.new(d * 0.7, Enum.EasingStyle.Sine), { Brightness = 0 }):Play()
			end)
			last = math.max(last, d)
		end
	end
	local conn
	if follow then
		conn = RunService.RenderStepped:Connect(function()
			if follow.Parent then
				p.CFrame = follow.CFrame * CFrame.new(typeof(off) == "Vector3" and off or Vector3.zero)
			end
		end)
	end
	task.delay(math.max(last, dur or 0) + 0.3, function()
		if conn then
			conn:Disconnect()
		end
		p:Destroy()
	end)
	return p
end

-- the skill FX payload: Cast at the caster facing the target now, Impact where it lands on the strike frame (+ flight),
-- Aura on the caster's body
function Kit.Skill(d)
	local t = Kit.Get(d.fx)
	if not t then
		return false
	end
	local from = typeof(d.from) == "Vector3" and d.from or nil
	if not from then
		return false
	end
	local to = typeof(d.to) == "Vector3" and d.to or from
	local dir = (to - from) * Vector3.new(1, 0, 1)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local base = tonumber(t:GetAttribute("BaseRadius"))
	local k = (base and tonumber(d.radius)) and math.clamp(tonumber(d.radius) / base, 0.5, 2.5) or 1
	local root = typeof(d.char) == "Instance" and d.char:FindFirstChild("HumanoidRootPart")
	local cast = t:FindFirstChild("Cast")
	if cast then
		local at = root and root.Position or from
		Kit.PlayPart(cast, CFrame.lookAt(at, at + dir), k)
	end
	local impact = t:FindFirstChild("Impact")
	if impact then
		local wait = math.clamp((tonumber(d.strike) or 0) + (tonumber(d.travel) or 0), 0, 1.2)
		task.delay(wait, function()
			Kit.PlayPart(impact, CFrame.lookAt(to, to + dir), k)
		end)
	end
	local aura = t:FindFirstChild("Aura")
	if aura and root then
		Kit.PlayPart(aura, root.CFrame, 1, root)
	end
	return t:GetAttribute("Replace") == true
end

-- other code can play a named template phase (e.g. Kit.Play("Smash", "Impact", cf))
function Kit.Play(name, phase, cf, k, opts)
	local t = Kit.Get(name)
	local p = t and t:FindFirstChild(phase or "Impact")
	if p then
		return Kit.PlayPart(p, cf, k, nil, opts)
	end
end

return Kit
