-- Secret bosses (0.1.417-remake, owner: "บอสลับ Mihawk ก็ด้วย ถ้าใช้วิชา 3 ดาบไป Baratie จะเจอ ทำให้ดูดี หน้าตาต้องเหมือน").
-- A secret boss is never on the boss board and never respawns on a timer: it comes for ONE player who meets its
-- conditions at its spot, plays the Config/BossCine intro for them and fights them as a duel. Run by
-- Services/SecretBossService; its moves are Config/BossMoves Sets[<id>] (phase-gated), its look a Config/BossModels kit.
local S = {}

S.ById = {
	PeerlessHawk = {
		monster = "PeerlessHawk", -- Config/Monsters id
		island = "Barracuda", -- Baratie (StoryNames)
		-- where the challenger must stand: the outer half of the long south pier (island-local, before the island
		-- turns; World/Barracuda pier: 12 wide, z from r - 6 to r + 60, r = 160), radius in studs
		spot = { x = 0, z = 200, radius = 10 },
		arrive = 16, -- he lands at the pier's end, this far further out (local +z = toward the open sea), facing land
		night = true, -- only at night (Modules/DayClock)
		style = "Triple", -- Config/SwordStyles style in use (Santoryu) ...
		weaponType = "TriSword", -- ... with a sword equipped, so the three blades are out (Modules/WeaponInfo.TypeOf)
		minLevel = 45,
		wait = 8, -- s the challenger stands at the spot (still in range) before the roll
		chance = 0.35, -- rolled once per in-game night per player
		playerCooldown = 2 * 3600, -- s after he appeared to that player (win, loss or walk-away)
		winCooldown = 6 * 3600, -- s after that player beat him
		serverGap = 15 * 60, -- s between two appearances on one server (one at a time anyway)
		timeLimit = 6 * 60, -- s: then he sheathes and leaves
		leash = 90, -- studs from his landing spot: the challenger walking off ends the duel
		surviveTitle = 120, -- s alive in the duel = title SurvivedHawk (even without the win)
		-- phases by HP share left: what he holds + which BossMoves are his (move.phase)
		phases = {
			{ above = 0.6, weapon = "Knife", say = "Three swords? Let us see." },
			{ above = 0.25, weapon = "Yoru", say = "Hm. You may see my blade.", cine = true },
			{ above = 0, weapon = "Yoru", say = "Then witness the strongest cut." },
		},
		parry = { chance = 0.25, arc = 70, every = 1.2 }, -- share of plain hits from his front he turns aside (not in a move)
		skiff = { out = 34, length = 14, width = 5 }, -- his coffin boat, moored this far past the spot (local +z), bow to land
		introClip = "Cut_ArmsCrossed", -- Config/AnimClips loop held through the BossCine intro, stopped when he moves
		lines = {
			arrive = "...You carry three blades.",
			win = "Live, and grow stronger. I will wait.",
			leave = "Not yet worth my time.",
			busy = "Not your duel.",
		},
		titleWin = "HawkAcknowledged",
		titleSurvive = "SurvivedHawk",
		-- blade sizes: the pendant knife (phase 1) and the real Yoru (item Blade_Nightfall), scaled on the boss's hands
		knife = { blade = "16181E", guard = "D8AE3E" },
		yoru = "Blade_Nightfall",
		yoruScale = 1.0, -- x the boss's own scale (Yoru is already a greatsword)
	},
}

S.Order = { "PeerlessHawk" }

return S
