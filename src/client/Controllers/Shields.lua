-- Shields (client, 0.1.79-remake, owner): pixel-art shields drawn over a character's chest.
--  * SAFE: a blue / white quartered shield while the player cannot be fought (no PvPOk attribute, PvPService):
--    PvP OFF, respawn protection, or a hub plaza safe zone (0.1.136: no more safe bubbles around NPCs).
--  * BLOCK: a bigger grey shield while the character holds Block (char attribute Blocking). It empties from the top
--    as the server's Posture (GuardService) fills, so you see how many more blows it takes; each blow shakes it.
-- Drawn for every player (other players' shields tell you who is safe / guarding).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local Shields = {}
-- O outline, W rim, A / B the two quarter colors
local ART = {
	"OOOOOOOOOO",
	"OWWWWWWWWO",
	"OWAAABBBWO",
	"OWAAABBBWO",
	"OWAAABBBWO",
	"OWBBBAAAWO",
	".OWBBAAWO.",
	".OWBBAAWO.",
	"..OWBAWO..",
	"...OWWO...",
	"....OO....",
}
local LOOK = {
	safe = { O = Color3.fromRGB(20, 30, 60), W = Color3.fromRGB(235, 240, 255), A = Color3.fromRGB(60, 120, 230), B = Color3.fromRGB(245, 248, 255) },
	block = { O = Color3.fromRGB(18, 18, 22), W = Color3.fromRGB(210, 210, 216), A = Color3.fromRGB(120, 122, 130), B = Color3.fromRGB(170, 172, 180) },
}

local function draw(kind, studs)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Shield_" .. kind
	bb.Size = UDim2.fromScale(studs, studs * #ART / #ART[1])
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Enabled = false
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	local cells = {}
	local w, h = #ART[1], #ART
	for y, row in ipairs(ART) do
		for x = 1, w do
			local ch = string.sub(row, x, x)
			if ch ~= "." then
				local f = Instance.new("Frame")
				f.BorderSizePixel = 0
				f.BackgroundColor3 = LOOK[kind][ch]
				f.Position = UDim2.fromScale((x - 1) / w, (y - 1) / h)
				f.Size = UDim2.fromScale(1 / w + 0.002, 1 / h + 0.002)
				f.Parent = holder
				table.insert(cells, { f = f, y = y, ch = ch })
			end
		end
	end
	return { bb = bb, holder = holder, scale = scale, cells = cells, on = false }
end

local tracked = {} -- character -> { safe, block, player, posture }

local function attach(pl, char)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not root or tracked[char] then
		return
	end
	local t = { player = pl, safe = draw("safe", 1.3), block = draw("block", 2.1), posture = 0, shake = 0 }
	for _, s in ipairs({ t.safe, t.block }) do
		s.bb.Adornee = root
		s.bb.StudsOffsetWorldSpace = Vector3.new(0, 0.4, 0)
		s.bb.Parent = root
	end
	tracked[char] = t
	char.Destroying:Connect(function()
		tracked[char] = nil
	end)
end

local function show(s, on)
	if s.on == on then
		return
	end
	s.on = on
	if on then
		s.bb.Enabled = true
		s.scale.Scale = 0.3
		game:GetService("TweenService"):Create(s.scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	else
		s.bb.Enabled = false
	end
end

function Shields.Start()
	local function watch(pl)
		if pl.Character then
			task.spawn(attach, pl, pl.Character)
		end
		pl.CharacterAdded:Connect(function(c)
			task.spawn(attach, pl, c)
		end)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		watch(pl)
	end
	Players.PlayerAdded:Connect(watch)
	local maxP = GameConfig.Guard.PostureMax
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		for char, t in pairs(tracked) do
			local hum = char:FindFirstChildOfClass("Humanoid")
			local alive = hum and hum.Health > 0 and t.player.Parent ~= nil
			local blocking = alive and char:GetAttribute("Blocking") == true
			show(t.block, blocking)
			show(t.safe, alive and not blocking and not t.player:GetAttribute("PvPOk"))
			if t.safe.on then
				t.safe.scale.Scale = t.safe.scale.Scale > 0.95 and (1 + math.sin(now * 3) * 0.04) or t.safe.scale.Scale
			end
			if blocking then
				local p = char:GetAttribute("Posture") or 0
				if p > t.posture + 0.5 then
					t.shake = 0.25 -- a blow landed on the guard
				end
				t.posture = p
				-- the shield empties from the top as Posture fills
				local gone = math.clamp(p / maxP, 0, 1) * #ART
				for _, c in ipairs(t.block.cells) do
					local empty = c.y <= gone and c.ch ~= "O"
					c.f.BackgroundTransparency = empty and 0.8 or 0
				end
				t.shake = math.max(0, t.shake - dt)
				local k = t.shake / 0.25
				t.block.holder.Position = UDim2.new(0.5, math.sin(now * 70) * 4 * k, 0.5, 0)
				t.block.holder.Rotation = math.sin(now * 55) * 6 * k
			else
				t.posture = 0
			end
		end
	end)
end

return Shields
