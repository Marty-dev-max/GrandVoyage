-- StyleService (0.1.437-remake, owner 12 Dec 2026): style trainers teach fighting styles (Config/Styles).
-- "LearnStyle" { style } while standing by that style's trainer (role "Trainer" with attribute Style, or the Whetstone
-- sword master for the sword style): the style is learned (its Arts open), and the trainer hands over the style's
-- starter weapon once (p.styleGifts). With bare hands the gift goes straight into your hands. The lock itself lives in
-- the shared code (SkillSets, CombatService skillLevel, PlayerService LearnSkill all ask Styles.ArtsOpen).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Styles = require(Shared.Config.Styles)
local ItemDB = require(Shared.Modules.ItemDB)
local Formulas = require(Shared.Modules.Formulas)
local Hotbar = require(Shared.Modules.Hotbar)
local Net = require(Shared.Modules.Net)

local S = {}
local R

function S.Init(registry)
	R = registry
end

-- the trainer of `styleId` standing near the player (nil = none in reach)
local function trainerNear(player, styleId)
	if styleId == "Swordsman" then
		local near, npc = R.WorldBuilder.NearNPC(player, "SwordMaster")
		return near and npc or nil
	end
	local near, npc = R.WorldBuilder.NearNPC(player, "Trainer")
	if near and npc.model and npc.model:GetAttribute("Style") == styleId then
		return npc
	end
	return nil
end

-- put a freshly given weapon in empty / bare hands (as EquipItem would)
local function equipGift(player, p, uid)
	local entry = Formulas.FindItem(p, uid)
	local martial = Hotbar.IsMartial(entry and ItemDB.ForEntry(entry))
	if martial then
		-- 0.1.437 (owner): a martial style (Street Fists, Deckhand Leg) takes over the Fists slot, no slot of its own
		p.martial = uid
	end
	if player:GetAttribute("Vending") or (p.equipment.weapon and not martial) then
		return false
	end
	local held = Hotbar.Held(p)
	if held ~= "" and held ~= "Fists" then
		return false -- (a weapon, the fruit, a Toki or a tool is in hand: leave it)
	end
	p.equipment.weapon = uid
	R.PlayerService.Recompute(player)
	R.WeaponService.RefreshOutfit(player)
	R.PlayerService.FollowWeapon(player)
	p.held = martial and "Fists" or ("w:" .. uid)
	player:SetAttribute("Held", p.held)
	return true
end

function S.Learn(player, styleId)
	local p = R.DataService.Get(player)
	local st = Styles.List[styleId or ""]
	if not p or not st then
		return false, "Unknown style"
	end
	p.styles = type(p.styles) == "table" and p.styles or {}
	p.styleGifts = type(p.styleGifts) == "table" and p.styleGifts or {}
	local learned = p.styles[styleId] == true
	local gift = not p.styleGifts[styleId] and ItemDB.Get(st.item)
	if learned and not gift then
		return false, "You already know the " .. st.name
	end
	local got
	if gift then
		if not R.InventoryService.AddItem(player, st.item, 1) then
			return false, "Make room in your Bag first"
		end
		got = p.inventory[#p.inventory]
		p.styleGifts[styleId] = true
	end
	p.styles[styleId] = true
	local equipped = got and got.id == st.item and equipGift(player, p, got.uid)
	-- the Arts of the style in hand open at once (FollowWeapon set p.class already when it switched)
	R.PlayerService.Recompute(player)
	R.PlayerService.MarkDirty(player)
	if R.QuestService then
		pcall(R.QuestService.Event, player, "Style", styleId)
	end
	local msg = learned and ("Got " .. gift.name) or ("Learned the " .. st.name .. "!")
	if gift and not learned then
		msg ..= " + " .. gift.name
	end
	if gift and Hotbar.IsMartial(gift) then
		msg ..= " (it fights in your Fists slot)" -- 0.1.437: martial styles ride the Fists slot
	elseif gift and not equipped then
		msg ..= " (in your Backpack: press ` and drag it onto the hotbar)"
	end
	R.PlayerService.Notify(player, msg, "good")
	return true, { style = styleId, item = gift and gift.id or nil, equipped = equipped or false }
end

function S.Start()
	Net.Handle("LearnStyle", function(player, data)
		local styleId = type(data) == "table" and data.style
		if type(styleId) ~= "string" or not Styles.List[styleId] then
			return false, "Unknown style"
		end
		if not trainerNear(player, styleId) then
			return false, "Talk to the " .. Styles.List[styleId].name .. " trainer"
		end
		return S.Learn(player, styleId)
	end, 1)
end

return S
