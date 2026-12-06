-- Veterans (U3 Legends, docs/Plan-Legends.md sec 2 "Veteran Mobs" + catalog #52 / #53). Server: Services/VeteranService.
-- A field monster that EXECUTES a downed player (or is the one that downed you when you give up) becomes a Veteran:
-- bigger, a red aura, "Veteran <name>" + "killed <player>" on its plate, more HP, the guard-break / feint tricks of a
-- clever monster (MobTactics treats it as cunning), it never surrenders, it stays until somebody kills it (owner,
-- 4 Dec: anyone may kill it). Its loot rolls better. A player it took down who helps kill it settles a GRUDGE: extra EXP
-- + one more loot roll + the "The Sea Remembers" story. One Veteran per monster area at a time.
-- The Red Tide: every ~3 h the moon bleeds and every field monster turns Veteran for 10 minutes ("Night of the Red Tide").
return {
	HpMult = 2.5,
	Scale = 1.25,
	DropMult = 2, -- every drop chance of its table
	AccessoryMult = 4, -- accessory drops on top of DropMult (owner plan: accessories x4)
	BeliMult = 2,
	MaxNames = 2, -- victims shown on the plate ("killed A, B")
	Grudge = { ExpMult = 1.0, ExtraRolls = 1 }, -- + def.exp x ExpMult and another loot roll for each victim who helps
	RedTide = {
		FirstAfter = { 25 * 60, 45 * 60 }, -- seconds after server start (random in range)
		Every = { 150 * 60, 210 * 60 }, -- between two tides (~3 h)
		Duration = 10 * 60,
		HpMult = 1.8, -- tide veterans are a bit softer than real ones (every monster at once)
		Scale = 1.12,
		Sweep = 5, -- seconds: newly spawned monsters join the tide
	},
}
