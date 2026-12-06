-- MoveGuard (0.1.104, anti-warp): characters are client-owned physics, so an exploit can teleport its own root.
-- The server samples every living root each MoveGuard.Every s and compares it with the last good spot:
--   * flat distance  > BurstSpeed x dt + Slack  (dt = time since the last good sample, capped at MaxGap)
--   * climb          > UpSpeed x dt + Slack     (falling is never limited)
--   * flat distance over the last WindowTime s > WindowSpeed x WindowTime + Slack (sustained speed hacks)
-- breaks = pulled back to the last good spot (velocity zeroed) + a warn in the server log. Never a kick.
-- No false positives from legit moves:
--   * every server move of a root (PS.TeleportTo / fast travel, ship seats, jail, Dev commands, respawn) fires the
--     root's CFrame signal on the server, which replicated client physics never does: that resets the baseline;
--   * seated, anchored, welded to something else (carried), knocked down (ragdoll), dead, or on / beside a ship
--     (ShipService.IsOnShip: decks move at ship speed) = no check, baseline follows;
--   * dash, skill dashes, slingshot (pumped 170), flight (52), knockback, parkour all stay under BurstSpeed.
-- MoveGuard.Grace(player, seconds) skips checks for a moment (for a future fast mover that is not a server move).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local MG = {}
local R
local C = GameConfig.MoveGuard
local st = {} -- player -> { root, conn, good, goodT, trail = { {t, pos} }, graceUntil, strikes }

function MG.Init(registry)
	R = registry
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function reset(s, pos, now)
	s.good, s.goodT = pos, now
	s.trail = { { now, pos } }
end

function MG.Grace(player, seconds)
	local s = st[player]
	if s then
		s.graceUntil = math.max(s.graceUntil or 0, os.clock() + (seconds or 1))
	end
end

-- the root's own state says "not a free-running body right now": follow it, never judge it
local function exempt(player, char, root, hum)
	if root.Anchored or hum.SeatPart or hum.Sit or root.AssemblyRootPart ~= root then
		return true
	end
	if char:GetAttribute("Downed") then
		return true
	end
	local ok, onShip = pcall(function()
		return R.ShipService and R.ShipService.IsOnShip(player)
	end)
	return ok and onShip == true
end

local function pullBack(player, s, char, root, dist, dt, why)
	s.strikes = (s.strikes or 0) + 1
	warn(string.format("[MoveGuard] %s moved %.0f studs in %.2f s (%s) -> pulled back (strike %d)", player.Name, dist, dt, why, s.strikes))
	local rot = root.CFrame - root.Position
	root.AssemblyLinearVelocity = Vector3.zero
	char:PivotTo(CFrame.new(s.good) * rot) -- a server move: the CFrame signal resets the baseline to s.good
end

local function watch(player, s, root)
	if s.conn then
		s.conn:Disconnect()
	end
	s.root = root
	reset(s, root.Position, os.clock())
	s.conn = root:GetPropertyChangedSignal("CFrame"):Connect(function()
		-- only the server's own writes fire this (replicated client physics does not)
		reset(s, root.Position, os.clock())
	end)
end

local function step()
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local s = st[player]
		if not s then
			s = {}
			st[player] = s
		end
		if root and hum and hum.Health > 0 then
			if s.root ~= root then
				watch(player, s, root)
			elseif (s.graceUntil and now < s.graceUntil) or exempt(player, char, root, hum) then
				reset(s, root.Position, now)
			else
				local p = root.Position
				local dt = math.min(now - s.goodT, C.MaxGap)
				local d = flat(p - s.good).Magnitude
				local up = p.Y - s.good.Y
				if d > C.BurstSpeed * dt + C.Slack then
					pullBack(player, s, char, root, d, dt, "burst")
				elseif up > C.UpSpeed * dt + C.Slack then
					pullBack(player, s, char, root, up, dt, "climb")
				else
					-- sustained: distance covered across the window (trail of good samples)
					local trail = s.trail
					table.insert(trail, { now, p })
					while #trail > 2 and now - trail[2][1] >= C.WindowTime do
						table.remove(trail, 1)
					end
					local t0, run = trail[1][1], 0
					for i = 2, #trail do
						run += flat(trail[i][2] - trail[i - 1][2]).Magnitude
					end
					local span = now - t0
					if span >= C.WindowTime * 0.9 and run > C.WindowSpeed * span + C.Slack then
						s.good = trail[1][2] -- back to where the window started
						pullBack(player, s, char, root, run, span, "sustained")
					elseif d > 0.05 or now - s.goodT >= C.MaxGap then
						-- a body that did not move keeps its old time stamp (a frozen client's backlog arrives at once)
						s.good, s.goodT = p, now
					end
				end
			end
		elseif s.conn then
			s.conn:Disconnect()
			s.conn, s.root = nil, nil
		end
	end
end

function MG.Start()
	if not C or not C.Enabled then
		return
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= C.Every then
			acc = 0
			step()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local s = st[player]
		if s and s.conn then
			s.conn:Disconnect()
		end
		st[player] = nil
	end)
end

return MG
