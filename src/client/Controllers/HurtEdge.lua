-- HurtEdge (remake R1, M6; owner: no blood, a thin red gradient vignette that is "just visible"): every HP loss of
-- your own character flashes the screen edges red, stronger the bigger the hit (damage / max HP), fading in
-- GameConfig.HurtEdge.Fade s. The low-HP pulse in init.client stays as it is.
-- 0.1.208-remake (owner): a HEAL does the same in green (GameConfig.HurtEdge.Heal), and every healed character in
-- view (yours and other players') gets a heal aura: a green glow over the body that swells then fades, pixel "+"
-- signs and sparkles rising from it, a soft green light. Natural regen ticks are too small to show (MinRatio / MinHp).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Textures = require(ReplicatedStorage.Shared.Config.Textures)

local HurtEdge = {}
local CFG = GameConfig.HurtEdge
local HEAL = table.clone(CFG.Heal or { Color = { 70, 235, 120 }, MinRatio = 0.04, MinHp = 6, Range = 150 })
HEAL.Color = Color3.fromRGB(table.unpack(HEAL.Color))
local player = Players.LocalPlayer

local function edgeSet(gui, color)
	local edges = {}
	-- thinner than the low-HP edges: 12% top/bottom, 9% sides, transparent toward the middle
	for _, e in ipairs({ { UDim2.fromScale(1, 0.12), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, 0.12), UDim2.fromScale(0, 0.88), -90 }, { UDim2.fromScale(0.09, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(0.09, 1), UDim2.fromScale(0.91, 0), 180 } }) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.BackgroundTransparency = 1
		f.Size, f.Position = e[1], e[2]
		local g = Instance.new("UIGradient")
		g.Rotation = e[3]
		g.Transparency = NumberSequence.new(0, 1)
		g.Parent = f
		f.Parent = gui
		table.insert(edges, f)
	end
	return edges
end

local function tween(obj, t, props, style, dir)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- the heal aura on a character (k = 0.3..1 strength). Anticipation: the glow swells in 0.12 s, holds, then eases out;
-- "+" signs are emitted in two small waves so they never all pop at once.
local lastAura = setmetatable({}, { __mode = "k" })
function HurtEdge.HealAura(char, k)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local now = os.clock()
	if (lastAura[char] or 0) > now - 0.3 then
		return
	end
	lastAura[char] = now
	k = math.clamp(k or 0.5, 0.3, 1)
	local color = HEAL.Color
	local hl = Instance.new("Highlight")
	hl.Name = "GVHealGlow"
	hl.FillColor = color
	hl.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.35)
	hl.FillTransparency = 1
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = char
	hl.Parent = char
	tween(hl, 0.12, { FillTransparency = 0.82 - 0.22 * k, OutlineTransparency = 0.35 })
	task.delay(0.35, function()
		tween(hl, 0.7, { FillTransparency = 1, OutlineTransparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	end)
	local att = Instance.new("Attachment")
	att.Name = "GVHealAura"
	att.Position = Vector3.new(0, -1.2, 0)
	att.Parent = root
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 9
	light.Brightness = 0
	light.Shadows = false
	light.Parent = att
	tween(light, 0.15, { Brightness = 1.2 * k })
	task.delay(0.4, function()
		tween(light, 0.6, { Brightness = 0 })
	end)
	-- rising pixel "+" signs
	local plus = Instance.new("ParticleEmitter")
	plus.Texture = Textures.px_plus
	plus.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color)
	plus.LightEmission = 0.5
	plus.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.75), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 0.2) })
	plus.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
	plus.Lifetime = NumberRange.new(0.9, 1.3)
	plus.Speed = NumberRange.new(3, 5)
	plus.Acceleration = Vector3.new(0, 1.5, 0)
	plus.Drag = 1.5
	plus.SpreadAngle = Vector2.new(35, 35)
	plus.EmissionDirection = Enum.NormalId.Top
	plus.Rotation = NumberRange.new(0, 0)
	plus.Rate = 0
	plus.Parent = att
	-- small square sparkles drifting up around the body (the aura)
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = Textures.px_square
	spark.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
	spark.LightEmission = 0.8
	spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.22), NumberSequenceKeypoint.new(1, 0) })
	spark.Transparency = NumberSequence.new(0.1, 1)
	spark.Lifetime = NumberRange.new(0.6, 1)
	spark.Speed = NumberRange.new(1, 2.5)
	spark.SpreadAngle = Vector2.new(80, 80)
	spark.EmissionDirection = Enum.NormalId.Top
	spark.Shape = Enum.ParticleEmitterShape.Cylinder
	spark.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	spark.Rate = 0
	spark.Parent = att
	task.spawn(function()
		spark:Emit(math.floor(10 + 14 * k))
		plus:Emit(math.floor(2 + 3 * k))
		task.wait(0.18)
		plus:Emit(math.floor(1 + 3 * k))
		spark:Emit(math.floor(6 + 8 * k))
	end)
	task.delay(1.6, function()
		hl:Destroy()
		att:Destroy()
	end)
end

function HurtEdge.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HurtEdge"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 28
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local edges = edgeSet(gui, Color3.fromRGB(220, 20, 20))
	local healEdges = edgeSet(gui, HEAL.Color)
	local level, healLevel = 0, 0 -- 0 = off .. 1 = strongest
	local conns = {}
	local function watch(plr, char)
		if conns[plr] then
			conns[plr]:Disconnect()
		end
		local h = char:WaitForChild("Humanoid", 10)
		if not h then
			return
		end
		local last = h.Health
		local born = os.clock()
		local own = plr == player
		conns[plr] = h.HealthChanged:Connect(function(hp)
			local diff = hp - last
			last = hp
			if h.MaxHealth <= 0 then
				return
			end
			if diff < 0 and own then
				-- a 2% scratch shows faintly, a quarter of your HP or more shows at full strength
				level = math.max(level, math.clamp(0.25 + -diff / h.MaxHealth * 3, 0.25, 1))
			elseif diff > 0 and os.clock() - born > 1.5 and diff >= HEAL.MinHp and diff / h.MaxHealth >= HEAL.MinRatio then
				local k = math.clamp(0.3 + diff / h.MaxHealth * 2.5, 0.3, 1)
				if own then
					healLevel = math.max(healLevel, k * 0.9)
				end
				local cam = workspace.CurrentCamera
				local root = char:FindFirstChild("HumanoidRootPart")
				if own or (cam and root and (root.Position - cam.CFrame.Position).Magnitude < HEAL.Range) then
					HurtEdge.HealAura(char, k)
				end
			end
		end)
	end
	local function hook(plr)
		if plr.Character then
			task.spawn(watch, plr, plr.Character)
		end
		plr.CharacterAdded:Connect(function(char)
			watch(plr, char)
		end)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		hook(plr)
	end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(plr)
		if conns[plr] then
			conns[plr]:Disconnect()
			conns[plr] = nil
		end
	end)
	local function paint(list, lv, strongest)
		local tr = 1
		if lv > 0 then
			tr = CFG.Weakest + (strongest - CFG.Weakest) * lv
			tr = 1 - (1 - tr) * math.min(1, lv * 1.5) -- eases out at the end instead of popping off
		end
		for _, f in ipairs(list) do
			f.BackgroundTransparency = tr
		end
	end
	RunService.RenderStepped:Connect(function(dt)
		if level <= 0 and healLevel <= 0 then
			if gui.Enabled then
				gui.Enabled = false
			end
			return
		end
		level = math.max(0, level - dt / CFG.Fade)
		healLevel = math.max(0, healLevel - dt / (CFG.Fade * 1.6))
		gui.Enabled = true
		paint(edges, level, CFG.Strongest)
		paint(healEdges, healLevel, CFG.Strongest + 0.1)
	end)
end

return HurtEdge
