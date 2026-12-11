-- Bounce Bounce no Mi v2 (0.1.366-remake, owner 11 Dec 2026): the rubber fruit's names, rig and Gear numbers in ONE
-- place. Server (CombatService) and clients (FruitFX, LimbRig, Combat) all read this table.
--
-- NAMES: the plain (IP-safe) names live here; Config/StoryNames (S.On, owner 11 Dec 2026) turns them into the source
-- names at the end of this file ("Gomu Gomu no Pistol", Jet / Gigant forms, Soru, Hito Hito no Mi, Model: Nika), so a
-- rollback is S.On = false. Internal ids stay plain English (saves).
local B = {}

B.Names = {
	Pistol = "Bounce Pistol",
	Gatling = "Bounce Gatling",
	Bazooka = "Bounce Bazooka",
	Axe = "Bounce Axe",
	Rifle = "Bounce Rifle",
	Short = { Pistol = "Pistol", Gatling = "Gatling", Bazooka = "Bazooka", Axe = "Axe", Rifle = "Rifle" },
	Gear = "Gear",
	Gear2 = "Gear 2",
	Gear3 = "Gear 3",
	Gear4 = "Gear 4",
	Gear5 = "Gear 5",
	-- a move while a Gear runs: "Gear 2: Pistol" / "Gear 3: Axe" (StoryNames: "Gomu Gomu no Jet Pistol" ...); owner:
	-- never shorten a name to fit, the HUD skill list wraps + shrinks the text instead
	Gear2Prefix = "Gear 2: ",
	Gear3Prefix = "Gear 3: ",
	Gear2Dash = "Gear 2 Dash", -- the Gear 2 dash (Q while Gear 2 runs; StoryNames: Soru)
	Gear5Fruit = "Bounce Bounce no Mi", -- the fruit's name while Gear 5 runs (quest-locked for now; StoryNames: Nika)
	-- the grab passive (Controllers/BounceRocket): a tap pull / an enemy grab-slam = Rocket, the held launch = Pachinko,
	-- the Gear 3 slam = Gigant Cannonball (owner picks 11 Dec 2026)
	Rocket = "Bounce Rocket",
	Pachinko = "Slingshot Launch",
	Cannonball = "Giant Cannonball",
}

-- the 5 moves (skill ids are saved in fruit nodes / mastery keeps: never rename an id)
B.Moves = {
	{ key = "Pistol", id = "F_StretchPistol" },
	{ key = "Gatling", id = "F_BounceGatling" },
	{ key = "Bazooka", id = "F_RecoilCannon" },
	{ key = "Axe", id = "F_BounceAxe" },
	{ key = "Rifle", id = "F_BounceRifle" },
}
B.MoveKey = {}
for _, m in ipairs(B.Moves) do
	B.MoveKey[m.id] = m.key
end
B.GearSkill = "F_GearUp" -- the Gear wheel's skill (tap = Gear 2, hold = the wheel)

-- the name players see for a Bounce move, with the running Gear ("Gear2" / "Gear3" / nil)
function B.NameOf(skillId, gear)
	local key = B.MoveKey[skillId]
	local name = key and B.Names[key] or nil
	if not name then
		return nil
	end
	local short = B.Names.Short[key] or name
	if gear == "Gear2" then
		return B.Names.Gear2Prefix .. short
	elseif gear == "Gear3" then
		return B.Names.Gear3Prefix .. short
	end
	return name
end

-- ===== the R15 rig (owner: part / joint names in a table at the top, easy to change) =====
-- LimbRig finds every joint by the two parts it links (Motor6D or the Avatar Joint Upgrade's AnimationConstraint), so the
-- joint names are documentation + a fallback. VoxelBody = the model of voxel blocks welded to these parts
-- (Shared/Modules/VoxelChar.Apply): the visible body. The R15 parts themselves are invisible under the blocks.
B.Rig = {
	Body = "VoxelBody",
	Root = "HumanoidRootPart",
	Torso = { upper = "UpperTorso", lower = "LowerTorso", head = "Head", neck = "Neck", waist = "Waist" },
	Arms = {
		Right = { upper = "RightUpperArm", lower = "RightLowerArm", hand = "RightHand", shoulder = "RightShoulder", elbow = "RightElbow", wrist = "RightWrist" },
		Left = { upper = "LeftUpperArm", lower = "LeftLowerArm", hand = "LeftHand", shoulder = "LeftShoulder", elbow = "LeftElbow", wrist = "LeftWrist" },
	},
	Legs = {
		Right = { upper = "RightUpperLeg", lower = "RightLowerLeg", foot = "RightFoot", hip = "RightHip", knee = "RightKnee", ankle = "RightAnkle" },
		Left = { upper = "LeftUpperLeg", lower = "LeftLowerLeg", foot = "LeftFoot", hip = "LeftHip", knee = "LeftKnee", ankle = "LeftAnkle" },
	},
}

-- ===== rubber stretch (all moves): the REAL forearm / shin grows along its length, the hand / foot rides out on the
-- wrist / ankle joint, the shoulder / hip never moves. Seconds and studs.
B.Stretch = {
	Out = 0.16, -- shooting out (quart out)
	Back = 0.32, -- snapping back (a damped wobble; 0.1.405 0.22 -> 0.32, owner: "rushed")
	Hold = 0.09,
	Trail = Color3.fromRGB(255, 255, 255), -- the faint speed-line Trail at the wrist
	-- 0.1.379 the RUBBER look (owner 12 Dec: "make the rubber arm look like rubber, like the first one", = the thin
	-- skin-coloured grab bands of 0.1.219-0.1.224), on every real-arm stretch (LimbRig.Stretch: Pistol, Gatling, grab...):
	-- the stretched forearm necks down (thick x (len / new len) ^ Neck, never under MinThick), the skin shows through
	-- the sleeve as it lengthens (SkinFrom..SkinFull studs -> up to Skin of the hand colour), and a wobble (thickness
	-- ripple + sideways sway at WobHz) rings out after the arm lands and when it snaps back (dies at WobDecay / s).
	-- 0.1.405 (owner on 0.1.397: "small, rushed, not elastic"): thick again (Neck 0.12, floor 0.8: barely thins), the
	-- ROPE reach (LimbRig.Rope: upper + lower stretch, the elbow sags Sag x stretch studs, at most SagMax, and swings
	-- WobSag x that while wobbling), the fist swells to Fist x, the grab shoots out in GrabOut s and snaps back in
	-- GrabBack s, a longer overshoot (Overshoot) and a slower ring-out (WobDecay).
	Rubber = { Neck = 0.12, MinThick = 0.8, Skin = 0.85, SkinFrom = 1.5, SkinFull = 9, WobHz = 5, WobThick = 0.12, WobSway = 0.6, WobDecay = 3,
		Overshoot = 0.2, Sag = 0.1, SagMax = 2.6, WobSag = 0.7, Fist = 1.45, GrabOut = 0.3, GrabBack = 0.38 },
	Squash = { Time = 0.2, Wide = 1.35, Flat = 0.7 }, -- the fist flattens on an impact (grab slam)
}

-- ===== Gear 2 (speed): pumped blood, pink skin + steam =====
B.Gear2 = {
	Speed = 0.4, -- WalkSpeed +40% (buff speedPct)
	Startup = 0.7, -- every Bounce move's strike comes at 70% of the time (clips play 1/0.7 x faster)
	Cooldown = 0.7, -- and its cooldown is 70%
	PumpPose = 0.4, -- the blood-pump pose before the pink + steam (clip Bounce_Gear2)
	Pink = Color3.fromRGB(255, 120, 150),
	SkinTint = 0.42, -- skin blocks lerp this far toward Pink (clothes ClothTint): colours stay in proportion
	ClothTint = 0.12,
	Steam = Color3.fromRGB(255, 245, 245),
	-- Dash (Q) in Gear 2: fade to 0.8 for a moment, a pink afterimage stays, then a warp forward faster
	Dash = { Fade = 0.8, FadeTime = 0.16, SpeedMult = 1.55, Ghost = Color3.fromRGB(255, 150, 190) },
	BazookaDash = 20, -- Gear 2 Bazooka: rush this far at the enemy in front first, then the palms land at once
	BazookaDashSpeed = 110,
}

-- ===== Gear 3 (inflate) =====
B.Gear3 = {
	Seconds = 15, -- IsGear3Inflated stays true this long (player attribute Gear3Until, server time)
	Inflate = 0.55, -- the torso blows up (EasingStyle.Back) after the thumb-blow clip's puff
	Deflate = 0.18,
	-- the balloon body: torso blocks scale (part space X, Y, Z) round the torso centre, joints pushed out to match
	Torso = Vector3.new(1.65, 1.3, 1.85),
	LowerTorso = Vector3.new(1.45, 1.05, 1.6),
	Def = 0.5, -- the old Balloon Body passive: DEF up, blunt blows + bullets bounce back (Fruits.BodyGuard)
	-- air transfer: a move used while inflated = its giant form, then deflated and the Gear 3 cooldown starts
	Giant = {
		Charge = 0.5, -- the inflation phase before the smash (smoke from the mouth and the arm, the fist grows)
		Dmg = 1.9, -- damage x
		Width = 2.2, -- hitbox width x
		Range = 1.2, -- reach x
		Knock = 1.6, -- knockback distance x
		Fist = 4.5, -- the fist (hand blocks) grows this much (EasingStyle.Back), pushed forward off the wrist
		Arm = 2.1, -- arm thickness x (upper + forearm)
		Leg = 2.0, -- leg thickness x
		Foot = 3.6, -- the foot grows this much
		Shake = 0.9, -- camera shake on impact (near the hit)
	},
	-- which limbs a move inflates (owner: Pistol / Rifle = right arm, Gatling / Bazooka = both arms, Axe = leg)
	Limbs = {
		F_StretchPistol = { "RightArm" },
		F_BounceRifle = { "RightArm" },
		F_BounceGatling = { "RightArm", "LeftArm" },
		F_RecoilCannon = { "RightArm", "LeftArm" },
		F_BounceAxe = { "RightLeg" },
	},
	-- the giant moves' own clips (raise, inflate, smash); a move not listed keeps its own clip
	Anims = { F_StretchPistol = "Bounce_GiantPunch", F_BounceRifle = "Bounce_GiantPunch", F_RecoilCannon = "Bounce_GiantCannon" },
}

-- true while a player is inflated (the Gear 3 balloon body). Works on the server and on every client.
-- ===== the grab passive v2 (0.1.368, owner 11 Dec 2026; Controllers/BounceRocket + CombatService "BounceRocket") =====
-- hold RIGHT mouse = aim; pointing at a monster / player in reach = a red Highlight lock (FillTransparency 0.5); letting go
-- of the right button (or a left click) while locked = both real arms grab it, you fly in and SLAM it (server-checked
-- damage + knockback); phones: tap the enemy to lock, then the ROCKET button. Tap on a spot = pulled to it, the pull
-- lets go Carry studs before it and you fly on with the momentum; hold = pinned, arms taut, let go = flung in an arc.
B.Rocket = {
	Gear2Mult = 1.8, -- Gear 2: arm speed + launch force x this (+80%)
	-- 0.1.405 (owner: "make the Rocket like before"): the 0.1.231 movement is back (tap = pulled to the spot and
	-- standing there, hold = pulled through it and soaring on); 0.1.377 Carry / Arc are gone. The hold is a clear
	-- slingshot: while it charges you slide BACK from the spot (DrawBack studs at full charge, DrawSpeed studs/s),
	-- the arms stretching longer, then the release yanks you through.
	DrawBack = 5,
	DrawSpeed = 7,
	LockColor = Color3.fromRGB(255, 45, 45),
	Slam = {
		Grab = 0.14, -- arms out before the body follows
		Speed = 105, -- flying in (studs/s; Gear 2 x Gear2Mult)
		MaxFlight = 1.3, -- s
		Hit = 3.6, -- the body touches the target this close (Reach.Gap)
		Reach = 10, -- server: the slam lands only if the body really got this close
		Mult = 2.4, Knock = 9, KnockPower = 2.4, -- the hit (x fruit ATK)
		Bounce = 24, BounceUp = 28, -- a small bounce back off the target
		Cooldown = 3,
	},
	-- Gear 3: Gigant Cannonball (the balloon body hits): every enemy round the impact
	Cannonball = { Radius = 16, Height = 14, Mult = 3.6, Knock = 14, KnockPower = 3.2, Reach = 15, Bounce = 34, BounceUp = 40 },
}

function B.Gear3Inflated(player)
	local u = player and player:GetAttribute("Gear3Until")
	return type(u) == "number" and u > workspace:GetServerTimeNow()
end
function B.Gear2On(player)
	local u = player and player:GetAttribute("PumpUntil")
	return type(u) == "number" and u > workspace:GetServerTimeNow()
end

-- 0.1.368-remake (owner 11 Dec 2026, story names): Config/StoryNames turns B.Names into "Gomu Gomu no <move>" (Jet / Gigant
-- in Gear 2 / 3). S.On = false there brings back the plain names above.
require(script.Parent.StoryNames).ApplyBounce(B)

return B
