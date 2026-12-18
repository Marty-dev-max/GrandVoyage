-- MarineService (v0.25.129, owner: docs/Plan-Weapons-v2.md section 0): what being a Marine pays and what it can do.
--   * Salary: every Marine.SalaryEvery seconds online, Marines get Doubloons by rank (Marine titles met by merit).
--   * Down, not dead: a Marine with Seastone gear OR Seastone Handcuffs in the bag brings a Pirate DOWN instead of
--     killing them (CombatService), so they can be cuffed.
--   * F5b (Fruits v3, owner 8 Dec 2026: "handcuffs + jail"): hold the Arrest prompt on a downed Pirate with a pair of
--     Seastone Handcuffs (Items SeastoneCuffs, used up). The prisoner gets up CUFFED for Marine.CuffSeconds: slow, no
--     fighting (attribute Cuffed = server time the window ends, on the player AND the character; Controllers/Cuffs
--     draws the cuffs, the countdown and the slow walk). Anyone but a Marine may hold Break Cuffs on them to set them
--     free; nobody does = the nearest Navy jail. Dying, or leaving the game, while cuffed = the jail at once.
--   * Jails: every map part tagged JailCell is one cell (attributes Jail = the jail's name, Cell = number; its -Z faces
--     the bars, World/Jail). A prisoner goes to the jail nearest to where they were cuffed, into a free cell (a full
--     jail doubles up). Held there until p.jailUntil (os.time, saved, so leaving does not free you; p.jailName brings
--     them back to the same jail); walking out of the cell puts you back; time up = out in the corridor.
--   * ARREST instead of ROB (owner: Marines answer a yielded monster or a welcome gang with Arrest / Spare):
--     MS.ArrestMob (MonsterService.Yield), WelcomeService.Choose.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ItemDB = require(ReplicatedStorage.Shared.Modules.ItemDB)
local Formulas = require(ReplicatedStorage.Shared.Modules.Formulas)
local TitlesCfg = require(ReplicatedStorage.Shared.Config.Titles)

local MS = {}
local R
local CFG = GameConfig.Marine

local cuffs = {} -- player -> { marine, ends (server time), prompt, conn }
local cellOf = {} -- player -> JailCell part
local LEASH = 6 -- studs from the cell's middle before you are put back

function MS.Init(registry)
	R = registry
end

-- 0 = no rank yet, then 1.. per Marine title (Recruit, Seaman, ...) the merit reaches
function MS.Rank(p)
	local n = 0
	for _, t in ipairs(TitlesCfg.List) do
		if t.category == "Marine" and t.need.merit and (p.merit or 0) >= t.need.merit then
			n += 1
		end
	end
	return n
end

-- any equipped Seastone piece (Items `seastone`)
function MS.HasSeastone(player)
	local p = R.PlayerService.Profile(player)
	for _, uid in pairs(p and p.equipment or {}) do
		local entry = Formulas.FindItem(p, uid)
		local def = entry and ItemDB.ForEntry(entry)
		if def and def.seastone then
			return true
		end
	end
	return false
end

function MS.HasCuffs(player)
	return R.InventoryService.Count(player, CFG.CuffItem) > 0
end

function MS.IsMarine(player)
	return typeof(player) == "Instance" and player:GetAttribute("Faction") == "Marine"
end

local function marineVsPirate(marine, victim)
	return MS.IsMarine(marine) and victim:GetAttribute("Faction") == "Pirate"
end

-- CombatService: a lethal PvP blow from this Marine DOWNS the pirate (so they can be cuffed) instead of killing
function MS.CanDown(marine, victim)
	return marineVsPirate(marine, victim) and (MS.HasSeastone(marine) or MS.HasCuffs(marine))
end

function MS.CanCuff(marine, victim)
	return marineVsPirate(marine, victim) and MS.HasCuffs(marine)
end

function MS.Cuffed(player)
	return cuffs[player] ~= nil
end

function MS.Jailed(player)
	local p = R.PlayerService.Profile(player)
	return p ~= nil and (p.jailUntil or 0) > os.time()
end

-- ===== jails =====
-- every cell, grouped by jail: { [name] = { part, ... } }
local function jails()
	local out = {}
	for _, part in ipairs(CollectionService:GetTagged("JailCell")) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local name = part:GetAttribute("Jail") or "Marine Brig"
			out[name] = out[name] or {}
			table.insert(out[name], part)
		end
	end
	return out
end
MS.Jails = jails

local function inCell(part)
	local n = 0
	for pl, c in pairs(cellOf) do
		if c == part and pl.Parent then
			n += 1
		end
	end
	return n
end

-- the jail nearest `pos` (or the one named `want`), then its emptiest cell
function MS.PickCell(pos, want)
	local all = jails()
	local best, bestD = nil, math.huge
	for name, list in pairs(all) do
		if want and name == want then
			best, bestD = name, -1
			break
		end
		for _, part in ipairs(list) do
			local d = pos and (part.Position - pos).Magnitude or 0
			if d < bestD then
				best, bestD = name, d
			end
		end
	end
	local list = best and all[best]
	if not list then
		return nil
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("Cell") or 0) < (b:GetAttribute("Cell") or 0)
	end)
	local pick, fewest = nil, math.huge
	for _, part in ipairs(list) do
		local n = inCell(part)
		if n < fewest then
			pick, fewest = part, n
		end
	end
	return pick, best
end

local function spotOf(part)
	return part.CFrame * CFrame.new(0, part.Size.Y / 2 + 3, 0)
end

local function putInCell(player, far)
	local part = cellOf[player]
	if not part or not part.Parent then
		local p = R.PlayerService.Profile(player)
		local root = R.PlayerService.Root(player)
		part = MS.PickCell(root and root.Position, p and p.jailName)
		cellOf[player] = part
	end
	local char = player.Character
	if part and char and char.PrimaryPart then
		local at = spotOf(part)
		-- a server move (MoveGuard takes it as the new baseline); far = stream the jail in first (TeleportTo adds 3 up)
		R.PlayerService.TeleportTo(player, CFrame.lookAt(at.Position, at.Position + part.CFrame.LookVector) - Vector3.new(0, 3, 0), far)
	end
end

-- ===== cuffs =====
local function clearCuffs(player)
	local c = cuffs[player]
	cuffs[player] = nil
	if c then
		if c.prompt and c.prompt.Parent then
			c.prompt:Destroy()
		end
		if c.conn then
			c.conn:Disconnect()
		end
	end
	player:SetAttribute("Cuffed", nil)
	local char = player.Character
	if char then
		char:SetAttribute("Cuffed", nil)
	end
end

function MS.Jail(victim, marine)
	local p = R.PlayerService.Profile(victim)
	if not p or MS.Jailed(victim) then
		clearCuffs(victim)
		return
	end
	clearCuffs(victim)
	local seconds = math.floor(math.clamp(CFG.JailBase + (p.bounty or 0) * CFG.JailPerBounty, CFG.JailBase, CFG.JailMax))
	local root = R.PlayerService.Root(victim)
	local part, jailName = MS.PickCell(root and root.Position)
	cellOf[victim] = part
	p.jailUntil = os.time() + seconds
	p.jailName = jailName
	victim:SetAttribute("JailUntil", p.jailUntil)
	if R.KnockdownService.IsDowned(victim) then
		R.KnockdownService.StandUp(victim, 0.5)
	end
	putInCell(victim, true)
	R.PlayerService.MarkDirty(victim)
	local where = jailName or "the Marine jail"
	R.PlayerService.Notify(victim, string.format("Locked in %s for %ds", where, seconds), "bad")
	Net.FX("JailDoor", { pos = part and part.Position }, part and part.Position or Vector3.zero, 120)
	local mp = marine and marine.Parent and R.PlayerService.Profile(marine)
	if mp then
		local reward = math.floor((p.bounty or 0) * CFG.ArrestBountyShare)
		mp.merit = (mp.merit or 0) + CFG.ArrestMerit
		R.PlayerService.AddBeli(marine, reward)
		R.PlayerService.MarkDirty(marine)
		R.PlayerService.Notify(marine, string.format("Pirate jailed! +%d Merit, %d Doubloons", CFG.ArrestMerit, reward), "good")
		Net.PushAll("Announce", { text = "⛓️ " .. marine.DisplayName .. " threw pirate " .. victim.DisplayName .. " into " .. where .. "!", kind = "info" })
	else
		Net.PushAll("Announce", { text = "⛓️ Pirate " .. victim.DisplayName .. " was taken to " .. where .. ".", kind = "info" })
	end
end

-- set free in the rescue window (a friend held Break Cuffs)
function MS.Uncuff(victim, helper)
	if not cuffs[victim] then
		return false
	end
	local root = R.PlayerService.Root(victim)
	clearCuffs(victim)
	if root then
		Net.FX("CuffsBreak", { pos = root.Position }, root.Position, 200)
	end
	R.PlayerService.Notify(victim, (helper and helper.DisplayName or "Someone") .. " broke your cuffs! Run!", "good")
	if helper then
		R.PlayerService.Notify(helper, "You broke " .. victim.DisplayName .. "'s cuffs!", "good")
	end
	return true
end

function MS.Cuff(victim, marine)
	if cuffs[victim] or MS.Jailed(victim) then
		return false
	end
	if not R.InventoryService.RemoveItem(marine, CFG.CuffItem, 1) then
		R.PlayerService.Notify(marine, "You need Seastone Handcuffs (Marine Commissary)", "bad")
		return false
	end
	if R.KnockdownService.IsDowned(victim) then
		R.KnockdownService.StandUp(victim, 0.25)
	end
	local char = victim.Character
	local root = R.PlayerService.Root(victim)
	if not char or not root then
		return false
	end
	local ends = workspace:GetServerTimeNow() + CFG.CuffSeconds
	victim:SetAttribute("Cuffed", ends)
	char:SetAttribute("Cuffed", ends)
	R.CombatService.ClearBuffs(victim)
	-- anyone but a Marine (and not the prisoner) may break them: the prompt is hidden from Marines (Interact NotFaction)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BreakCuffsPrompt"
	prompt.ActionText = "Break Cuffs"
	prompt.ObjectText = victim.DisplayName
	prompt.HoldDuration = CFG.RescueHold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("NotFaction", "Marine")
	prompt:SetAttribute("NotSelf", true)
	prompt.Parent = root
	prompt.Triggered:Connect(function(helper)
		if helper == victim or not cuffs[victim] then
			return
		end
		if MS.IsMarine(helper) then
			R.PlayerService.Notify(helper, "A Marine does not free pirates", "bad")
			return
		end
		local hum = R.PlayerService.Humanoid(helper)
		if not hum or hum.Health <= 0 or R.KnockdownService.IsDowned(helper) or MS.Cuffed(helper) then
			return
		end
		MS.Uncuff(victim, helper)
	end)
	local c = { marine = marine, ends = ends, prompt = prompt }
	cuffs[victim] = c
	local hum = R.PlayerService.Humanoid(victim)
	if hum then
		c.conn = hum.Died:Connect(function()
			if cuffs[victim] == c then
				MS.Jail(victim, marine) -- no dying your way out: the jail on respawn
			end
		end)
	end
	Net.FX("Cuffed", { char = char, seconds = CFG.CuffSeconds }, root.Position, 300)
	R.PlayerService.Notify(victim, string.format("Cuffed with Seastone! %d s until the jail, unless a friend breaks them", CFG.CuffSeconds), "bad")
	R.PlayerService.Notify(marine, string.format("Cuffed! %d s, then %s goes to the nearest jail. Keep their friends off.", CFG.CuffSeconds, victim.DisplayName), "good")
	return true
end

-- called by KnockdownService.Down: a downed Pirate gets an Arrest prompt only Marines see (Interact hides it for others)
function MS.OnDowned(player, root)
	if player:GetAttribute("Faction") ~= "Pirate" then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ArrestPrompt"
	prompt.ActionText = "Arrest (Handcuffs)"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = CFG.CuffHold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.T -- 0.1.432 (owner): T interacts with everything (was F)
	prompt:SetAttribute("OnlyFaction", "Marine")
	prompt.Parent = root
	prompt.Triggered:Connect(function(marine)
		if marine == player or not R.KnockdownService.IsDowned(player) then
			return
		end
		if not MS.CanCuff(marine, player) then
			R.PlayerService.Notify(marine, "You need Seastone Handcuffs to arrest a pirate (Marine Commissary)", "bad")
			return
		end
		if MS.Cuff(player, marine) then
			prompt:Destroy()
		end
	end)
	local char = player.Character
	local conn
	conn = char:GetAttributeChangedSignal("Downed"):Connect(function()
		if char:GetAttribute("Downed") == nil then
			conn:Disconnect()
			if prompt.Parent then
				prompt:Destroy()
			end
		end
	end)
end

-- ===== ARREST instead of ROB (yielded monsters; WelcomeService does the gangs) =====
-- the monster is cuffed on the spot (Cuffed FX on its model) and marched off to the jail (gone in a puff after a beat)
function MS.ArrestMob(mob, player)
	local p = R.PlayerService.Profile(player)
	if p then
		p.merit = (p.merit or 0) + CFG.ArrestMobMerit
		R.PlayerService.MarkDirty(player)
	end
	if mob.model and mob.root then
		Net.FX("Cuffed", { char = mob.model, seconds = 2.5, mob = true }, mob.root.Position, 250)
	end
	local _, jailName = MS.PickCell(mob.root and mob.root.Position)
	R.PlayerService.Notify(player, string.format("Arrested %s! +%d Merit. Off to %s.", mob.def.name, CFG.ArrestMobMerit, jailName or "the Marine jail"), "good")
end

function MS.Start()
	-- Salary (only while online and a Marine)
	task.spawn(function()
		while true do
			task.wait(CFG.SalaryEvery)
			for _, pl in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(pl)
				if p and p.faction == "Marine" then
					local pay = CFG.Salary[math.min(MS.Rank(p) + 1, #CFG.Salary)]
					R.PlayerService.AddBeli(pl, pay)
					R.PlayerService.Notify(pl, "⚓ Marine salary: +" .. pay .. " Doubloons", "good")
				end
			end
		end
	end)
	-- the jails keep their prisoners (also across respawns and rejoins)
	local function watch(pl)
		pl.CharacterAdded:Connect(function()
			task.wait(1)
			if MS.Jailed(pl) then
				putInCell(pl, true)
			end
		end)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		watch(pl)
	end
	Players.PlayerAdded:Connect(watch)
	-- leaving while cuffed = the jail now (saved with the profile)
	Players.PlayerRemoving:Connect(function(pl)
		local c = cuffs[pl]
		if c then
			pcall(MS.Jail, pl, c.marine)
		end
		cuffs[pl] = nil
		cellOf[pl] = nil
	end)
	R.DataService.Loaded:Connect(function(pl)
		local p = R.PlayerService.Profile(pl)
		pl:SetAttribute("JailUntil", p and p.jailUntil or nil)
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = workspace:GetServerTimeNow()
			for pl, c in pairs(cuffs) do
				if not pl.Parent then
					cuffs[pl] = nil
				elseif now >= c.ends then
					MS.Jail(pl, c.marine)
				end
			end
			for _, pl in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(pl)
				local root = R.PlayerService.Root(pl)
				if p and p.jailUntil and root then
					if p.jailUntil > os.time() then
						local part = cellOf[pl]
						if not part or not part.Parent or (root.Position - spotOf(part).Position).Magnitude > LEASH then
							putInCell(pl)
						end
					else
						local part = cellOf[pl]
						p.jailUntil = nil
						p.jailName = nil
						cellOf[pl] = nil
						pl:SetAttribute("JailUntil", nil)
						R.PlayerService.MarkDirty(pl)
						if part and part.Parent and pl.Character then
							-- out in the corridor in front of the bars
							pl.Character:PivotTo(part.CFrame * CFrame.new(0, part.Size.Y / 2 + 3, -(part.Size.Z / 2 + 2.5)))
						end
						R.PlayerService.Notify(pl, "You served your time. You are free.", "good")
					end
				end
			end
		end
	end)
end

return MS
