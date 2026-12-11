-- Sprint (v0.25.89, owner): double-tap W (or the forward key you hold) to run; keep W held to keep running.
-- The server owns the walk speed (player attribute BaseSpeed = Formulas moveSpeed); while running this controller
-- sets WalkSpeed to BaseSpeed x GameConfig.Sprint.Mult every frame and puts it back when you stop.
-- Not while swimming, flying, downed or vending (those set their own speeds).
-- 0.1.198 (owner): Settings -> Auto Run (Settings.Values.autoRun): you run whenever you move (keys, phone joystick,
-- gamepad stick), no double-tap; a double-tap of W then walks until you stop moving (sneak past mobs: running is heard).
-- The FOV push is the gentler Sprint.AutoFov then, so the camera does not pulse at every start.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local Sprint = {}
local CFG = GameConfig.Sprint
local player = Players.LocalPlayer
local running, lastTap = false, 0
local walking = false -- Auto Run on: double-tapped W to walk until you stop

function Sprint.IsRunning()
	return running
end

local function autoRun()
	local ok, on = pcall(function()
		return require(script.Parent.Settings).Values.autoRun
	end)
	return ok and on == true
end

local function blocked(char)
	local ok, swimming = pcall(function()
		local Swim = require(script.Parent.Swim)
		return Swim.IsSwimming() or Swim.IsSinking() -- 0.1.331: a fruit user sinking has no strength to run
	end)
	local okF, flying = pcall(function()
		return require(script.Parent.Flight).IsFlying()
	end)
	return (ok and swimming) or (okF and flying) or char:GetAttribute("Downed") or player:GetAttribute("Vending")
		or char:GetAttribute("Carrying") or char:GetAttribute("Executing") -- 0.1.436: a carry walks (Controllers/CarryExecute)
		or (char:FindFirstChildOfClass("Humanoid") and char:FindFirstChildOfClass("Humanoid"):GetAttribute("HitStunned"))
		or require(script.Parent.Parent.State).blocking -- remake R1: no running behind a raised guard
		or (require(script.Parent.Parkour).Busy() and require(script.Parent.Parkour).Mode() ~= "slide") -- remake R1: climbing / wall running set their own speed (a slide keeps the run going)
end

function Sprint.Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.W then
			return
		end
		local now = os.clock()
		if now - lastTap <= CFG.TapWindow then
			if autoRun() then
				walking = not walking
				now = 0 -- a third tap starts a new pair
			else
				running = true
			end
		end
		lastTap = now
	end)
	local wasRunning, fov, stillFor = false, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then
			running = false
			return
		end
		local auto = autoRun()
		local moving = hum.MoveDirection.Magnitude >= 0.1
		if auto then
			-- stood still for a moment = the next start runs again (the gap between the two W taps is shorter)
			if moving then
				stillFor = 0
			else
				stillFor += dt
				if stillFor > 0.6 then
					walking = false
				end
			end
			running = moving and not walking and not blocked(char)
		else
			walking = false
			if running and (not UserInputService:IsKeyDown(Enum.KeyCode.W) or not moving or blocked(char)) then
				running = false
			end
		end
		-- remake R1: running costs stamina when SprintPerSec > 0 (0.1.44 owner: 0 = free); empty = back to walking
		local cost = GameConfig.Stamina.SprintPerSec
		if running and cost > 0 and not require(script.Parent.Stamina).Drain(cost * dt) then
			running = false
		end
		local base = player:GetAttribute("BaseSpeed")
		if running and base then
			hum.WalkSpeed = base * CFG.Mult
		elseif wasRunning and base and not blocked(char) then
			hum.WalkSpeed = base
		end
		wasRunning = running
		-- a small FOV push while running
		local cam = workspace.CurrentCamera
		local want = running and (auto and (CFG.AutoFov or 0) or CFG.Fov) or 0
		local k = 1 - math.exp(-dt * (auto and 3 or 8))
		local nf = fov + (want - fov) * k
		if cam and cam.CameraType == Enum.CameraType.Custom then
			cam.FieldOfView += nf - fov
		end
		fov = nf
	end)
end

return Sprint
