-- EchoConchService (U5 Legends, docs/Plan-Legends.md sec 5): the Echo Conch. Numbers + stock: Config/EchoConch.
--   "ConchSend"  { to = name, text } -> filtered for the receiver, push "ConchMsg" to them + "ConchSent" back to you
--   "ConchShop"  { id, qty }         -> the SHOP tab: the General Store from anywhere (+10%, not right after being hurt);
--                                     townsfolk Hated -> the Black Market by cargo gull instead (0.1.430, BlackExtra)
--                { id, qty, line = "Haven" } -> O5 (0.1.298): Black Market order (p.conchHaven), a gull drops it later
--   "ConchBlock" { userId }          -> stop / allow calls from that player (saved p.conchBlocked)
--   "ConchWho"                       -> online players you can call (they carry a conch, not you)
-- While a player carries an EchoConch: player attribute HasConch = true and a little crab-in-a-shell model welded on
-- the right shoulder ("EchoConchModel"; the client makes it glow when a call comes in).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local TextChatService = game:GetService("TextChatService")
local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Modules.Net)
local ItemDB = require(Shared.Modules.ItemDB)
local Cfg = require(Shared.Config.EchoConch)
local FactionShops = require(Shared.Config.FactionShops)
local SeaZones = require(Shared.Modules.SeaZones)

local EC = {}
local R
local lastSend = {} -- player -> os.clock()
local lastHaven = {} -- player -> os.clock() of the last Haven order

function EC.Init(registry)
	R = registry
end

local function has(player)
	return R.InventoryService.Count(player, "EchoConch") > 0
end
EC.Has = has

-- ===== the shoulder model: a horn-shaped shell (stacked blocks, flaring to a bell) with a crab peeking out =====
local SHELL = Color3.fromRGB(240, 196, 160)
local SHELL_DARK = Color3.fromRGB(200, 140, 110)
local LIP = Color3.fromRGB(255, 150, 160)
local CRAB = Color3.fromRGB(230, 90, 60)

local function block(model, name, size, cf, color, base)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, true, false
	p.CFrame = base * cf
	p.Parent = model
	return p
end

function EC.BuildModel(torso)
	local model = Instance.new("Model")
	model.Name = "EchoConchModel"
	-- sits on top of the right shoulder, the bell opening facing forward
	local seat = CFrame.new(torso.Size.X * 0.42, torso.Size.Y * 0.5 + 0.32, 0.05)
	local base = torso.CFrame * seat
	local shell = block(model, "Shell", Vector3.new(0.62, 0.62, 0.62), CFrame.new(), SHELL, base)
	block(model, "Ring1", Vector3.new(0.66, 0.16, 0.66), CFrame.new(0, -0.12, 0), SHELL_DARK, base)
	block(model, "Spire1", Vector3.new(0.42, 0.3, 0.42), CFrame.new(0, 0.4, 0.12), SHELL, base)
	block(model, "Spire2", Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 0.62, 0.22), SHELL_DARK, base)
	block(model, "Spire3", Vector3.new(0.12, 0.16, 0.12), CFrame.new(0, 0.78, 0.3), SHELL, base)
	block(model, "Bell", Vector3.new(0.78, 0.7, 0.16), CFrame.new(0, -0.02, -0.36), SHELL, base)
	block(model, "Lip", Vector3.new(0.6, 0.52, 0.06), CFrame.new(0, -0.02, -0.45), LIP, base)
	block(model, "EyeStalkL", Vector3.new(0.06, 0.22, 0.06), CFrame.new(-0.12, 0.18, -0.48), CRAB, base)
	block(model, "EyeStalkR", Vector3.new(0.06, 0.22, 0.06), CFrame.new(0.12, 0.18, -0.48), CRAB, base)
	block(model, "EyeL", Vector3.new(0.1, 0.1, 0.1), CFrame.new(-0.12, 0.32, -0.48), Color3.fromRGB(25, 25, 30), base)
	block(model, "EyeR", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0.12, 0.32, -0.48), Color3.fromRGB(25, 25, 30), base)
	block(model, "ClawL", Vector3.new(0.16, 0.12, 0.18), CFrame.new(-0.22, -0.18, -0.52), CRAB, base)
	block(model, "ClawR", Vector3.new(0.2, 0.16, 0.22), CFrame.new(0.22, -0.18, -0.54), CRAB, base)
	model.PrimaryPart = shell
	for _, p in ipairs(model:GetChildren()) do
		if p ~= shell then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = shell, p
			w.Parent = p
		end
	end
	-- a plain Weld (not a constraint) to the torso: the client shakes the shell on a call by moving its C0
	local w = Instance.new("Weld")
	w.Name = "ConchWeld"
	w.Part0, w.Part1, w.C0 = torso, shell, seat
	w.Parent = shell
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color, light.Range, light.Brightness = LIP, 8, 0
	light.Parent = shell
	return model
end

local function refresh(player)
	local char = player.Character
	local torso = char and char:FindFirstChild("UpperTorso")
	local on = has(player)
	if player:GetAttribute("HasConch") ~= (on or nil) then
		player:SetAttribute("HasConch", on or nil)
	end
	if not torso then
		return
	end
	local old = char:FindFirstChild("EchoConchModel")
	if on and not old then
		EC.BuildModel(torso).Parent = char
	elseif not on and old then
		old:Destroy()
	end
end

-- ===== talk =====
local function findPlayer(name)
	if type(name) ~= "string" then
		return nil
	end
	local n = string.lower(name)
	for _, pl in ipairs(Players:GetPlayers()) do
		if string.lower(pl.Name) == n or string.lower(pl.DisplayName) == n then
			return pl
		end
	end
	return nil
end

-- Roblox's own rules: may these two chat at all (age / parental settings)? Unknown (an API error) = no
local function mayChat(from, to)
	local ok, ids = pcall(function()
		return TextChatService:CanUsersDirectChatAsync(from.UserId, { to.UserId })
	end)
	if ok then
		return type(ids) == "table" and table.find(ids, to.UserId) ~= nil
	end
	return game:GetService("RunService"):IsStudio() -- (the call is not available in Studio playtests)
end

function EC.Send(from, data)
	if type(data) ~= "table" or type(data.text) ~= "string" then
		return false
	end
	if not has(from) then
		return false, "You need an Echo Conch"
	end
	local text = string.gsub(data.text, "%c", " ")
	text = string.gsub(text, "^%s+", "")
	if #text == 0 then
		return false
	end
	if utf8.len(text) == nil or #text > Cfg.MaxLength * 4 or utf8.len(text) > Cfg.MaxLength then
		return false, "Too long (" .. Cfg.MaxLength .. " letters at most)"
	end
	local now = os.clock()
	if lastSend[from] and now - lastSend[from] < Cfg.SendEvery then
		return false, "The crab is still catching its breath"
	end
	local to = findPlayer(data.to)
	if not to or to == from then
		return false, "Nobody by that name on this sea"
	end
	if not has(to) then
		return false, to.DisplayName .. " has no Echo Conch"
	end
	local tp = R.PlayerService.Profile(to)
	if tp and type(tp.conchBlocked) == "table" and tp.conchBlocked[tostring(from.UserId)] then
		return false, to.DisplayName .. " is not taking calls"
	end
	if not mayChat(from, to) then
		return false, "You can't chat with " .. to.DisplayName
	end
	lastSend[from] = now
	local okF, result = pcall(function()
		return TextService:FilterStringAsync(text, from.UserId, Enum.TextFilterContext.PrivateChat)
	end)
	if not okF or not result then
		return false, "The shell crackled (try again)"
	end
	local okT, forTo = pcall(function()
		return result:GetChatForUserAsync(to.UserId)
	end)
	local okS, forFrom = pcall(function()
		return result:GetChatForUserAsync(from.UserId)
	end)
	if not okT or type(forTo) ~= "string" then
		return false, "The shell crackled (try again)"
	end
	Net.Push(to, "ConchMsg", { from = from.DisplayName, name = from.Name, fromId = from.UserId, text = forTo })
	Net.FX("ConchRing", { char = to.Character }, R.PlayerService.Root(to) and R.PlayerService.Root(to).Position or Vector3.zero, 120)
	return { ok = true, data = { to = to.DisplayName, name = to.Name, text = okS and forFrom or text } }
end

-- ===== O5 (0.1.298): the Haven line (Black Market by cargo gull) =====
-- pure: the Haven price of one unit for a Pirates standing tier; nil = not Black Market stock. 0.1.465 (owner): the
-- Black Market sells to anyone, Hated included (FactionShops open shop: Hated pays the Hostile price)
-- 0.1.430: `extra` = the mark-up (default HavenExtra; the SHOP tab's Black Market fallback passes BlackExtra)
function EC.HavenUnit(def, pirateTier, extra)
	if not def or not table.find(FactionShops.Stock("BlackMarket", ItemDB.Shop), def.id) then
		return nil
	end
	local u = FactionShops.Unit("BlackMarket", def, pirateTier)
	return u and math.max(1, math.ceil(u * (extra or Cfg.HavenExtra))) or nil
end

local function inMarineTown(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	-- 0.1.302 (S2 combined test): was `root and SeaZones.NearestIsland(...)`, which keeps only the first return, so
	-- `d` was nil and every Haven order near a Marine town failed with "attempt to compare nil <= number"
	local isl, d
	if root then
		isl, d = SeaZones.NearestIsland(root.Position)
	end
	return isl ~= nil and Cfg.MarineTowns[isl.id] == true and d <= (isl.radius or 0)
end

-- fallback = true: the SHOP tab rang the Black Market because the townsfolk refuse you (no Haven line needed)
function EC.BuyHaven(player, data, fallback)
	local p = R.PlayerService.Profile(player)
	if not p or not (p.conchHaven or fallback) then
		return false, "Your conch isn't tuned to the Haven line"
	end
	if not has(player) then
		return false, "You need an Echo Conch"
	end
	local def = ItemDB.Get(data.id)
	local unit = EC.HavenUnit(def, player:GetAttribute("RepTier_Pirate") or 0, Cfg.BlackExtra(p.conchHaven))
	if not def or not unit then
		return false, "The Black Market doesn't carry that" -- 0.1.465 (owner): no standing refusal any more
	end
	if R.CombatService.HurtAgo(player) < Cfg.NoShopAfterHit then
		return false, "Not in the middle of a fight!"
	end
	if inMarineTown(player) then
		return false, "Too many Marine eyes here. Order once you're out of this harbor."
	end
	local now = os.clock()
	if lastHaven[player] and now - lastHaven[player] < Cfg.HavenCooldown then
		return false, "The gulls are still out: next order in " .. math.ceil(Cfg.HavenCooldown - (now - lastHaven[player])) .. " s"
	end
	local qty = def.stack and math.clamp(math.floor(tonumber(data.qty) or 1), 1, Cfg.HavenMaxQty) or 1
	if not R.PlayerService.AddBeli(player, -unit * qty) then
		return false, "Not enough Doubloons"
	end
	lastHaven[player] = now
	p.havenOrders = type(p.havenOrders) == "table" and p.havenOrders or {}
	local wait = math.random(Cfg.HavenDelay[1], Cfg.HavenDelay[2])
	table.insert(p.havenOrders, { id = def.id, qty = qty, at = os.time() + wait })
	R.PlayerService.MarkDirty(player)
	return true, "Order placed: " .. def.name .. " x" .. qty .. ". A cargo gull is on its way (~" .. wait .. " s)"
end

-- parcels whose time has come: into the bag, with a gull overhead (also right after a rejoin)
local function deliverHaven(player, p)
	local list = type(p.havenOrders) == "table" and p.havenOrders or nil
	if not list or #list == 0 then
		return
	end
	local now = os.time()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for i = #list, 1, -1 do
		local o = list[i]
		if type(o) ~= "table" or not ItemDB.Get(o.id) then
			table.remove(list, i)
		elseif (o.at or 0) <= now and root then
			table.remove(list, i)
			R.InventoryService.AddItem(player, o.id, o.qty or 1)
			Net.FX("GullDrop", { char = player.Character }, root.Position, 200)
			Net.Push(player, "Toast", { text = "📦 A cargo gull drops your Black Market parcel: " .. ItemDB.Get(o.id).name .. " x" .. (o.qty or 1), kind = "good" })
		end
	end
	if #list == 0 then
		p.havenOrders = nil
	end
	R.PlayerService.MarkDirty(player)
end
EC.DeliverHaven = deliverHaven

-- ===== remote shop =====
function EC.Buy(player, data)
	if type(data) ~= "table" then
		return false
	end
	if data.line == "Haven" then
		return EC.BuyHaven(player, data)
	end
	if not has(player) then
		return false, "You need an Echo Conch"
	end
	-- 0.1.430 (owner): the townsfolk refuse you (the General Store would too) -> the crab rings the Black Market
	R.RepService.Refresh(player, true)
	if Cfg.LineOf(player:GetAttribute("RepTier_Town") or 0) == "BlackMarket" then
		return EC.BuyHaven(player, data, true)
	end
	local def = ItemDB.Get(data.id)
	if not def or not table.find(ItemDB.Shop, def.id) then
		return false, "The General Store doesn't carry that"
	end
	if R.CombatService.HurtAgo(player) < Cfg.NoShopAfterHit then
		return false, "Not in the middle of a fight!"
	end
	local qty = def.stack and math.clamp(math.floor(tonumber(data.qty) or 1), 1, 99) or 1
	local unit = R.RepService.Price(player, (def.price or 0) * Cfg.ExtraPrice)
	if not R.PlayerService.AddBeli(player, -unit * qty) then
		return false, "Not enough Doubloons"
	end
	R.InventoryService.AddItem(player, def.id, qty)
	return true, "Delivered: " .. def.name .. " x" .. qty
end

function EC.Start()
	Net.Handle("ConchSend", EC.Send, 1)
	Net.Handle("ConchShop", EC.Buy, 0.3)
	Net.Handle("ConchBlock", function(player, data)
		local p = R.PlayerService.Profile(player)
		if not p or type(data) ~= "table" or type(data.userId) ~= "number" then
			return false
		end
		p.conchBlocked = type(p.conchBlocked) == "table" and p.conchBlocked or {}
		local k = tostring(math.floor(data.userId))
		p.conchBlocked[k] = (not p.conchBlocked[k]) or nil
		R.PlayerService.MarkDirty(player)
		return { ok = true, msg = p.conchBlocked[k] and "Blocked: no more calls from them" or "Unblocked", data = { blocked = p.conchBlocked[k] == true } }
	end, 0.5)
	Net.Handle("ConchWho", function(player)
		local out = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= player and pl:GetAttribute("HasConch") then
				table.insert(out, { name = pl.Name, display = pl.DisplayName, id = pl.UserId })
			end
		end
		return { ok = true, data = out }
	end, 1)
	Players.PlayerRemoving:Connect(function(pl)
		lastSend[pl] = nil
		lastHaven[pl] = nil
	end)
	local function hook(pl)
		pl.CharacterAdded:Connect(function()
			task.delay(1.5, refresh, pl)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, pl in ipairs(Players:GetPlayers()) do
		hook(pl)
	end
	-- the item can come and go (bought, a story ending, a reset): keep the model + attribute in step
	task.spawn(function()
		while true do
			task.wait(3)
			for _, pl in ipairs(Players:GetPlayers()) do
				local p = R.PlayerService.Profile(pl)
				if p then
					pcall(refresh, pl)
					if p.havenOrders then
						pcall(deliverHaven, pl, p) -- O5: Haven parcels due
					end
				end
			end
		end
	end)
end

return EC
