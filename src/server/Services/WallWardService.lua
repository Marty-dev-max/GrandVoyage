-- WallWardService (docs/Plan-Council.md sec 7, numbers in Config/Council WallWard): the Crimson Wall Ward. Every tick
-- the server looks for players high on the Crimson Wall / Backflow Peak face outside the canal (Shared/Modules/WallWard;
-- climbing, parkour, flying fruits, standing on top). A dark-violet spark gathers on the wall above them (FX WallWard
-- "charge", ~0.6 s), then a black bolt hits them (FX "blast"): heavy damage (never lethal by itself), a big knockback
-- out from the wall, a short stun, "The Wall does not permit you." The unmasked Sovereign and robed Elders pass (the
-- ward is the Sovereign's will); players seated on ships and the canal are never hit. Runtime only: no map change.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Council = require(Shared.Config.Council)
local SN = require(Shared.Config.StoryNames) -- 0.1.368 source-story display names
local Net = require(Shared.Modules.Net)
local Ward = require(Shared.Modules.WallWard)

local WWS = {}
local R
local busy = {} -- player -> os.clock() until which the ward leaves them alone (charging / cooldown)
local spawned = {} -- player -> os.clock() of the last spawn

function WWS.Init(registry)
	R = registry
end

local function exempt(player, hum)
	if hum.Health <= 0 or hum.SeatPart ~= nil then
		return true
	end
	if R.KnockdownService.IsDowned(player) then
		return true
	end
	return R.CouncilService.IsShown(player) and R.CouncilService.Role(player) ~= nil
end

local function strike(player, root, dir)
	local cfg = Council.WallWard
	local now = os.clock()
	busy[player] = now + cfg.charge + cfg.cooldown
	-- the spark gathers on the wall face above and behind them
	local origin = root.Position - dir * 10 + Vector3.new(0, 24, 0)
	Net.FX("WallWard", { phase = "charge", origin = origin, char = player.Character, t = cfg.charge }, root.Position, 700)
	task.delay(cfg.charge, function()
		local hum = R.PlayerService.Humanoid(player)
		local r = R.PlayerService.Root(player)
		if not (player.Parent and hum and r) or exempt(player, hum) then
			return
		end
		local still, d2 = Ward.Check(r.Position)
		if not still then
			Net.FX("WallWard", { phase = "fizzle", origin = origin }, origin, 700)
			return
		end
		Net.FX("WallWard", { phase = "blast", origin = origin, pos = r.Position, char = player.Character }, r.Position, 900)
		local amount = math.floor(math.min(hum.MaxHealth * cfg.damagePct, hum.Health - 1))
		if amount > 0 then
			R.CombatService.DamagePlayer(player, amount, { kind = "ward" })
		end
		Net.Push(player, "Knock", { dir = d2, power = cfg.knock })
		Net.Push(player, "Stun", { seconds = cfg.stun })
	end)
end

-- Dev tab: put a player onto the wall ("top" = standing on the wall's crest, "face" = in the air just off the face)
function WWS.Teleport(player, where)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return false, "no character"
	end
	local G = require(Shared.Modules.WorldShape)
	local Islands = require(Shared.Config.Islands)
	local z = math.clamp(root.Position.Z, G.North + 400, G.BeltN - 400)
	local pos
	if where == "top" then
		pos = Vector3.new(G.West - 40, (Islands.RedLine.height or 2000) + 60, z)
	else
		pos = Vector3.new(G.West + 12, 400, z)
	end
	spawned[player] = nil
	busy[player] = nil
	char:PivotTo(CFrame.new(pos, pos + Vector3.new(-1, 0, 0)))
	return true, SN.Text("On the Crimson Wall (") .. (where == "top" and "crest" or "face") .. "): the ward strikes in a moment"
end

function WWS.Start()
	local function track(player)
		player.CharacterAdded:Connect(function()
			spawned[player] = os.clock()
		end)
	end
	Players.PlayerAdded:Connect(track)
	for _, pl in ipairs(Players:GetPlayers()) do
		track(pl)
	end
	Players.PlayerRemoving:Connect(function(pl)
		busy[pl] = nil
		spawned[pl] = nil
	end)
	local cfg = Council.WallWard
	task.spawn(function()
		while true do
			task.wait(cfg.tick)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local root = R.PlayerService.Root(player)
				local hum = R.PlayerService.Humanoid(player)
				if root and hum and now >= (busy[player] or 0) and now - (spawned[player] or -math.huge) >= cfg.spawnGrace then
					local hit, dir = Ward.Check(root.Position)
					if hit and not exempt(player, hum) then
						local ok, err = pcall(strike, player, root, dir)
						if not ok then
							warn("[WallWard] " .. tostring(err))
						end
					end
				end
			end
		end
	end)
end

return WWS
