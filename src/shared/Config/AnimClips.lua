-- Animation clips as plain data (no Roblox types), the single source for:
--   tools/build_anims.luau -> assets/anims/<Name>.rbxm (KeyframeSequence) -> upload_models.py --type Animation -> Config/Animations
--   Shared/Modules/Anim.lua at runtime (plays the uploaded ids; builds a local KeyframeSequence when an id is missing).
--
-- A pose value is { rx, ry, rz [, x, y, z] }: degrees, then an optional offset in studs. It is the joint's Transform,
-- keyed by the name of the part the joint moves (R15: UpperTorso = waist, RightUpperArm = shoulder, RightLowerArm = elbow...).
-- R15 axes (character faces -Z): +rx on an arm/leg swings it FORWARD; +rx on an elbow bends it; -rx on a knee bends it;
-- -rx on UpperTorso leans forward; +ry on UpperTorso/LowerTorso turns the right side forward; +rz on the right arm lifts it
-- outward, -rz on the left arm lifts it outward. Offsets on LowerTorso move the whole body (y down = crouch, -z = lunge).
-- Parts a key leaves out return to rest (identity) at that key; parts never named in a clip are left to other animations.
-- Monster clips ("Mon" rig) pose the voxel parts (Body, Head, LegL/LegR, LegFL/FR/BL/BR, ArmL/ArmR, Tail, WingL/WingR),
-- which all hang off the HumanoidRootPart; a pose for a part a monster does not have is simply ignored.
-- `strike` is when the blow lands (VFX and hitstop sync to it).

local C = {}

-- ===== Brawler (Knuckles): guard stance, jab -> cross -> hook -> uppercut =====
-- 0.1.226 (owner: "arms hug the body, stiff; give every weapon its own stance and attacks with clear key poses,
-- power from the joints"): an anime boxer's guard. Orthodox, left side forward, chin tucked, BOTH ELBOWS OFF THE
-- BODY (lead fist out in front at chin height, rear fist by the cheek with the elbow flared). The legs live in a
-- separate standing-only clip (Brawler_StanceLegs, CharAnim plays it while you stand still) so walking still works.
-- Attacks are blocked as anticipation -> strike -> follow-through -> recovery, and the power runs hips (LowerTorso)
-- -> torso -> shoulder -> elbow -> fist: the hips turn first, the fist lands last and overshoots a little.
local GUARD = {
	LeftUpperArm = { 62, 0, -40 }, LeftLowerArm = { 98, 0, 0 },
	RightUpperArm = { 36, 0, 52 }, RightLowerArm = { 128, 0, 0 },
	UpperTorso = { -18, -22, 0 }, Head = { 20, 18, 0 },
}
local function with(base, over)
	local t = table.clone(base)
	for k, v in pairs(over or {}) do
		t[k] = v
	end
	return t
end

C.Brawler_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.2, keys = {
	{ t = 0, pose = GUARD },
	{ t = 0.6, pose = with(GUARD, { UpperTorso = { -15, -22, 0 }, LeftUpperArm = { 66, 0, -40 }, RightUpperArm = { 40, 0, 52 } }) },
	{ t = 1.2, pose = GUARD },
} }
-- standing still only: a low bouncing boxer's base, lead (left) foot forward, hips turned with the guard
local BOX_LEGS = {
	LowerTorso = { 0, -16, 0, 0, -0.55, 0 },
	LeftUpperLeg = { 42, 0, -10 }, LeftLowerLeg = { -54, 0, 0 },
	RightUpperLeg = { -10, 0, 14 }, RightLowerLeg = { -44, 0, 0 },
}
C.Brawler_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 0.6, keys = {
	{ t = 0, pose = BOX_LEGS },
	{ t = 0.3, pose = with(BOX_LEGS, { LowerTorso = { 0, -16, 0, 0, -0.66, 0 }, LeftLowerLeg = { -62, 0, 0 }, RightLowerLeg = { -52, 0, 0 }, LeftUpperLeg = { 46, 0, -10 }, RightUpperLeg = { -6, 0, 14 } }) },
	{ t = 0.6, pose = BOX_LEGS },
} }
-- M1 hits pose the upper body only (no LowerTorso / legs): the standing legs (Brawler_StanceLegs) or the walk keep
-- the feet; the hip drive shows as the waist (UpperTorso) turning first and the head staying on the target.
C.Brawler_Jab = { rig = "R15", priority = "Action", strike = 0.07, keys = {
	{ t = 0, pose = GUARD },
	-- anticipation: the waist cocks back a hair, the lead fist dips and the elbow tucks under it
	{ t = 0.03, pose = with(GUARD, { UpperTorso = { -10, -10, 0 }, Head = { 14, 12, 0 }, LeftUpperArm = { 52, 0, -30 }, LeftLowerArm = { 112, 0, 0 } }) },
	-- strike: the waist snaps, the shoulder rolls in, the arm locks out straight at chin height
	{ t = 0.07, pose = with(GUARD, { UpperTorso = { -18, -50, 0 }, Head = { 16, 40, 0 },
		LeftUpperArm = { 92, 0, -4 }, LeftLowerArm = { 2, 0, 0 } }) },
	-- follow-through: the shoulder keeps going a little past the lock-out, the rear hand stays home
	{ t = 0.11, pose = with(GUARD, { UpperTorso = { -20, -56, 0 }, Head = { 16, 44, 0 },
		LeftUpperArm = { 95, 0, 0 }, LeftLowerArm = { 0, 0, 0 } }) },
	{ t = 0.26, pose = GUARD },
} }
C.Brawler_Cross = { rig = "R15", priority = "Action", strike = 0.09, keys = {
	{ t = 0, pose = GUARD },
	-- anticipation: wind the waist further back, the rear fist cocks by the ear with the elbow high and wide
	{ t = 0.04, pose = with(GUARD, { UpperTorso = { -8, -40, 0 }, Head = { 14, 30, 0 }, RightUpperArm = { 24, 0, 66 }, RightLowerArm = { 140, 0, 0 } }) },
	-- strike: waist -> shoulder -> elbow whip through, the rear arm fully out, the lead fist snaps back to the chin
	{ t = 0.09, pose = with(GUARD, { UpperTorso = { -20, 58, 0 }, Head = { 14, -40, 0 },
		RightUpperArm = { 92, 0, 0 }, RightLowerArm = { 3, 0, 0 }, LeftUpperArm = { 40, 0, -56 }, LeftLowerArm = { 130, 0, 0 } }) },
	{ t = 0.13, pose = with(GUARD, { UpperTorso = { -22, 64, 0 }, Head = { 14, -44, 0 },
		RightUpperArm = { 95, 0, -4 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { 40, 0, -56 }, LeftLowerArm = { 130, 0, 0 } }) },
	{ t = 0.3, pose = GUARD },
} }
C.Brawler_Hook = { rig = "R15", priority = "Action", strike = 0.12, keys = {
	{ t = 0, pose = GUARD },
	-- anticipation: the waist loads to the right, the lead elbow lifts OUT to the side (arm abducted, ry swings it)
	{ t = 0.06, pose = with(GUARD, { UpperTorso = { -8, 32, 0 }, Head = { 14, -10, 0 }, LeftUpperArm = { 0, 20, -80 }, LeftLowerArm = { 100, 0, 0 } }) },
	-- strike: the waist whips round, the elbow stays at shoulder height and the forearm sweeps across the centre line
	{ t = 0.12, pose = with(GUARD, { UpperTorso = { -14, -62, 0 }, Head = { 14, 46, 0 },
		LeftUpperArm = { 0, -40, -88 }, LeftLowerArm = { 92, 0, 0 } }) },
	{ t = 0.17, pose = with(GUARD, { UpperTorso = { -16, -72, 0 }, Head = { 14, 50, 0 },
		LeftUpperArm = { 0, -52, -86 }, LeftLowerArm = { 98, 0, 0 } }) },
	{ t = 0.34, pose = GUARD },
} }
C.Brawler_Uppercut = { rig = "R15", priority = "Action", strike = 0.18, wave = true, keys = {
	{ t = 0, pose = GUARD },
	{ t = 0.09, pose = { RightUpperArm = { 10, 0, 15 }, RightLowerArm = { 105, 0, 0 }, LeftUpperArm = { 45, 0, -20 }, LeftLowerArm = { 110, 0, 0 },
		UpperTorso = { 12, -28, 0 }, LowerTorso = { 0, 0, 0, 0, -0.55, 0 },
		RightUpperLeg = { 40, 0, 0 }, RightLowerLeg = { -64, 0, 0 }, LeftUpperLeg = { 40, 0, 0 }, LeftLowerLeg = { -64, 0, 0 } } },
	{ t = 0.18, pose = { RightUpperArm = { 160, 0, 0 }, RightLowerArm = { 35, 0, 0 }, LeftUpperArm = { 30, 0, -25 }, LeftLowerArm = { 100, 0, 0 },
		UpperTorso = { 14, 32, 0 }, LowerTorso = { 0, 0, 0, 0, 0.35, 0 }, Head = { 14, 0, 0 } } },
	{ t = 0.42, pose = GUARD },
} }

-- ===== Brawler freestyle (street fighting): body blow, elbow, knee, spinning backfist, punch flurry =====
local CROUCH = { LowerTorso = { 0, 0, 0, 0, -0.35, 0 }, RightUpperLeg = { 22, 0, 0 }, RightLowerLeg = { -30, 0, 0 }, LeftUpperLeg = { 22, 0, 0 }, LeftLowerLeg = { -30, 0, 0 } }
C.Brawler_BodyBlow = { rig = "R15", priority = "Action", strike = 0.13, keys = {
	{ t = 0, pose = GUARD },
	{ t = 0.06, pose = with(with(GUARD, CROUCH), { UpperTorso = { 8, 28, 0 }, LeftUpperArm = { 35, 0, -30 } }) },
	{ t = 0.13, pose = with(with(GUARD, CROUCH), { LeftUpperArm = { 55, 0, -55 }, LeftLowerArm = { 80, 0, 0 }, UpperTorso = { -16, -38, 0 }, LowerTorso = { 0, -12, 0, 0, -0.4, 0 } }) },
	{ t = 0.32, pose = GUARD },
} }
C.Brawler_Elbow = { rig = "R15", priority = "Action", strike = 0.12, keys = {
	{ t = 0, pose = GUARD },
	{ t = 0.06, pose = with(GUARD, { RightUpperArm = { 40, 0, 72 }, RightLowerArm = { 140, 0, 0 }, UpperTorso = { 0, -28, 0 } }) },
	{ t = 0.12, pose = with(GUARD, { RightUpperArm = { 82, 0, 18 }, RightLowerArm = { 150, 0, 0 }, UpperTorso = { -10, 48, 0 }, LowerTorso = { 0, 14, 0 } }) },
	{ t = 0.3, pose = GUARD },
} }
C.Brawler_Knee = { rig = "R15", priority = "Action", strike = 0.15, keys = {
	{ t = 0, pose = GUARD },
	{ t = 0.07, pose = with(GUARD, { LeftUpperArm = { 95, 0, -8 }, RightUpperArm = { 95, 0, 8 }, LeftLowerArm = { 40, 0, 0 }, RightLowerArm = { 40, 0, 0 } }) },
	{ t = 0.15, pose = with(GUARD, { RightUpperLeg = { 112, 0, 0 }, RightLowerLeg = { -130, 0, 0 }, LeftUpperArm = { 70, 0, -10 }, RightUpperArm = { 70, 0, 10 }, LeftLowerArm = { 70, 0, 0 }, RightLowerArm = { 70, 0, 0 }, UpperTorso = { -16, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.1, -0.3 } }) },
	{ t = 0.34, pose = GUARD },
} }
-- the 4th hit: a spinning backfist, full body (it owns the hips and legs, crouched like the standing base): the head
-- whips round first to find the target, the hips follow, the arm unfurls straight out at shoulder height last
local SPIN_BASE = with(GUARD, BOX_LEGS)
C.Brawler_Backfist = { rig = "R15", priority = "Action", strike = 0.22, keys = {
	{ t = 0, pose = SPIN_BASE },
	{ t = 0.08, pose = with(SPIN_BASE, { LowerTorso = { 0, -100, 0, 0, -0.5, 0 }, Head = { 6, -60, 0 }, UpperTorso = { -10, 10, 0 },
		RightUpperArm = { 30, 0, 40 }, RightLowerArm = { 132, 0, 0 }, LeftLowerLeg = { -52, 0, 0 }, RightLowerLeg = { -40, 0, 0 } }) },
	{ t = 0.16, pose = with(SPIN_BASE, { LowerTorso = { 0, -200, 0, 0, -0.45, 0 }, Head = { 8, -20, 0 }, UpperTorso = { -8, 18, -6 },
		RightUpperArm = { 14, 0, 70 }, RightLowerArm = { 80, 0, 0 } }) },
	{ t = 0.22, pose = with(SPIN_BASE, { LowerTorso = { 0, -272, 0, 0, -0.35, -0.25 }, UpperTorso = { -6, -10, -14 }, Head = { 10, 70, 0 },
		RightUpperArm = { 0, 0, 96 }, RightLowerArm = { 4, 0, 0 }, LeftUpperArm = { 30, 0, -70 }, LeftLowerArm = { 100, 0, 0 } }) },
	{ t = 0.28, pose = with(SPIN_BASE, { LowerTorso = { 0, -300, 0, 0, -0.4, -0.25 }, UpperTorso = { -8, -14, -14 }, Head = { 10, 66, 0 },
		RightUpperArm = { 0, -25, 92 }, RightLowerArm = { 8, 0, 0 }, LeftUpperArm = { 30, 0, -70 }, LeftLowerArm = { 100, 0, 0 } }) },
	{ t = 0.38, pose = with(SPIN_BASE, { LowerTorso = { 0, -352, 0, 0, -0.42, 0 } }) },
	{ t = 0.46, pose = SPIN_BASE },
} }
local JAB_L = with(GUARD, { LeftUpperArm = { 88, 0, -4 }, LeftLowerArm = { 4, 0, 0 }, UpperTorso = { -8, -24, 0 } })
local JAB_R = with(GUARD, { RightUpperArm = { 88, 0, 4 }, RightLowerArm = { 4, 0, 0 }, UpperTorso = { -8, 24, 0 } })
C.Brawler_Flurry = { rig = "R15", priority = "Action", strike = 0.32, keys = {
	{ t = 0, pose = GUARD }, { t = 0.05, pose = JAB_L }, { t = 0.1, pose = JAB_R }, { t = 0.15, pose = JAB_L }, { t = 0.2, pose = JAB_R },
	{ t = 0.25, pose = GUARD },
	{ t = 0.32, pose = with(GUARD, { RightUpperArm = { 92, 0, 0 }, RightLowerArm = { 2, 0, 0 }, UpperTorso = { -14, 42, 0 }, LowerTorso = { 0, 14, 0, 0, 0, -0.4 } }) },
	{ t = 0.5, pose = GUARD },
} }

-- ===== Sea Cook (Shoes): taekwondo. Ready stance (side-on, fists up, bouncing), then
--       front kick (ap chagi) -> side kick (yeop chagi) -> spinning back kick (dwit chagi) -> axe kick (naeryo chagi);
--       the flying side kick (twimyo yeop chagi) is the big skill kick. Right leg kicks; the left leg leads.
-- 0.1.226: wider guard (elbows off the body): the lead hand open and low in front, the rear fist at the chest with the
-- elbow out; side-on on the balls of the feet (the legs: Cook_StanceLegs, standing still only)
local TKD = {
	LowerTorso = { 0, -60, 0, 0, -0.3, 0 }, UpperTorso = { -4, 20, 0 }, Head = { 4, 36, 0 },
	LeftUpperArm = { 74, 0, -22 }, LeftLowerArm = { 28, 0, 0 }, RightUpperArm = { -12, 0, 32 }, RightLowerArm = { 112, 0, 0 },
	LeftUpperLeg = { 26, 0, -6 }, LeftLowerLeg = { -34, 0, 0 }, RightUpperLeg = { -16, 0, 8 }, RightLowerLeg = { -26, 0, 0 },
}
-- stances only pose the upper body (arms up in guard): the legs keep walking / idling normally (v0.19 posed the legs
-- too and the character stood frozen in the stance even while running)
local TKD_UPPER = { UpperTorso = { -4, -16, 0 }, Head = { 4, 16, 0 }, LeftUpperArm = { 74, 0, -22 }, LeftLowerArm = { 28, 0, 0 }, RightUpperArm = { -12, 0, 32 }, RightLowerArm = { 112, 0, 0 } }
C.Cook_Stance = { rig = "R15", loop = true, priority = "Idle", length = 0.8, keys = {
	{ t = 0, pose = TKD_UPPER },
	{ t = 0.4, pose = with(TKD_UPPER, { UpperTorso = { -6, -16, 0 }, LeftUpperArm = { 78, 0, -22 }, RightUpperArm = { -8, 0, 32 } }) },
	{ t = 0.8, pose = TKD_UPPER },
} }
-- standing still only: side-on, light on the balls of the feet, bouncing (taekwondo sparring rhythm)
local TKD_LEGS = { LowerTorso = TKD.LowerTorso, LeftUpperLeg = TKD.LeftUpperLeg, LeftLowerLeg = TKD.LeftLowerLeg, RightUpperLeg = TKD.RightUpperLeg, RightLowerLeg = TKD.RightLowerLeg }
C.Cook_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 0.5, keys = {
	{ t = 0, pose = TKD_LEGS },
	{ t = 0.25, pose = with(TKD_LEGS, { LowerTorso = { 0, -60, 0, 0, -0.16, 0 }, LeftLowerLeg = { -22, 0, 0 }, RightLowerLeg = { -14, 0, 0 }, LeftUpperLeg = { 18, 0, -6 }, RightUpperLeg = { -12, 0, 8 } }) },
	{ t = 0.5, pose = TKD_LEGS },
} }

-- ===== Bare hands (Fists, no weapon equipped): a loose street-fight guard, fists out at chest height, not a boxer =====
local FIST_GUARD = {
	UpperTorso = { 2, -12, 0 }, Head = { -4, 10, 0 },
	LeftUpperArm = { 62, 0, -30 }, LeftLowerArm = { 70, 0, 0 }, RightUpperArm = { 10, 0, 32 }, RightLowerArm = { 100, 0, 0 },
}
C.Fists_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = {
	{ t = 0, pose = FIST_GUARD },
	{ t = 0.8, pose = with(FIST_GUARD, { UpperTorso = { 0, -8, 2 }, LeftUpperArm = { 66, 0, -30 }, RightUpperArm = { 14, 0, 32 } }) },
	{ t = 1.6, pose = FIST_GUARD },
} }
local FIST_LEGS = {
	LowerTorso = { 0, -8, 0, 0, -0.2, 0 },
	LeftUpperLeg = { 14, 0, -18 }, LeftLowerLeg = { -22, 0, 0 }, RightUpperLeg = { -8, 0, 20 }, RightLowerLeg = { -16, 0, 0 },
}
C.Fists_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = {
	{ t = 0, pose = FIST_LEGS },
	{ t = 0.8, pose = with(FIST_LEGS, { LowerTorso = { 0, -4, 0, 0, -0.24, 0 }, LeftLowerLeg = { -28, 0, 0 }, RightLowerLeg = { -22, 0, 0 } }) },
	{ t = 1.6, pose = FIST_LEGS },
} }
C.Cook_FrontKick = { rig = "R15", priority = "Action", strike = 0.15, keys = {
	{ t = 0, pose = TKD },
	{ t = 0.07, pose = with(TKD, { LowerTorso = { 0, -10, 0, 0, -0.1, 0 }, RightUpperLeg = { 95, 0, 0 }, RightLowerLeg = { -115, 0, 0 }, UpperTorso = { 6, 5, 0 } }) },
	{ t = 0.15, pose = with(TKD, { LowerTorso = { 0, -5, 0, 0, 0, -0.3 }, RightUpperLeg = { 100, 0, 0 }, RightLowerLeg = { -4, 0, 0 }, UpperTorso = { 14, 0, 0 }, LeftLowerLeg = { -10, 0, 0 }, LeftUpperArm = { 20, 0, -62 }, LeftLowerArm = { 60, 0, 0 }, RightUpperArm = { -20, 0, 58 }, RightLowerArm = { 70, 0, 0 } }) },
	{ t = 0.24, pose = with(TKD, { RightUpperLeg = { 90, 0, 0 }, RightLowerLeg = { -110, 0, 0 } }) },
	{ t = 0.36, pose = TKD },
} }
C.Cook_SideKick = { rig = "R15", priority = "Action", strike = 0.17, keys = {
	{ t = 0, pose = TKD },
	{ t = 0.08, pose = with(TKD, { LowerTorso = { 0, 60, 0, 0, -0.15, 0 }, RightUpperLeg = { 65, 0, 45 }, RightLowerLeg = { -120, 0, 0 }, UpperTorso = { 0, 10, -8 } }) },
	{ t = 0.17, pose = with(TKD, { LowerTorso = { 0, 85, -10, 0, 0, 0 }, RightUpperLeg = { 8, 0, 88 }, RightLowerLeg = { -2, 0, 0 }, UpperTorso = { 0, 5, -28 }, Head = { 0, -60, 20 }, LeftUpperLeg = { 0, 0, -8 }, LeftLowerLeg = { -8, 0, 0 }, RightUpperArm = { 8, 0, 42 }, RightLowerArm = { 18, 0, 0 }, LeftUpperArm = { 70, 0, -52 }, LeftLowerArm = { 112, 0, 0 } }) },
	{ t = 0.27, pose = with(TKD, { LowerTorso = { 0, 60, 0 }, RightUpperLeg = { 60, 0, 45 }, RightLowerLeg = { -115, 0, 0 } }) },
	{ t = 0.4, pose = TKD },
} }
C.Cook_BackKick = { rig = "R15", priority = "Action", strike = 0.21, keys = {
	{ t = 0, pose = TKD },
	{ t = 0.09, pose = with(TKD, { LowerTorso = { 0, -120, 0, 0, -0.2, 0 }, Head = { 0, -50, 0 }, RightUpperLeg = { 50, 0, 0 }, RightLowerLeg = { -110, 0, 0 } }) },
	{ t = 0.21, pose = with(TKD, { LowerTorso = { 0, -180, 0, 0, 0, 0.2 }, UpperTorso = { -28, 0, 0 }, Head = { -10, -70, 0 }, RightUpperLeg = { -85, 0, 0 }, RightLowerLeg = { -4, 0, 0 }, LeftUpperLeg = { 15, 0, 0 }, LeftUpperArm = { 40, 0, -72 }, LeftLowerArm = { 96, 0, 0 }, RightUpperArm = { 50, 0, 64 }, RightLowerArm = { 100, 0, 0 } }) },
	{ t = 0.31, pose = with(TKD, { LowerTorso = { 0, -300, 0 }, RightUpperLeg = { 20, 0, 0 }, RightLowerLeg = { -60, 0, 0 } }) },
	{ t = 0.44, pose = with(TKD, { LowerTorso = { 0, -400, 0, 0, -0.25, 0 } }) },
	{ t = 0.5, pose = with(TKD, { LowerTorso = { 0, -420, 0, 0, -0.3, 0 } }) },
} }
C.Cook_AxeKick = { rig = "R15", priority = "Action", strike = 0.22, trailLimbs = { "RightFoot" }, keys = {
	{ t = 0, pose = TKD },
	{ t = 0.13, pose = with(TKD, { LowerTorso = { 0, -15, 0, 0, 0.1, 0 }, RightUpperLeg = { 140, 0, 12 }, RightLowerLeg = { -4, 0, 0 }, UpperTorso = { 18, 0, 0 }, LeftUpperArm = { 30, 0, -82 }, LeftLowerArm = { 40, 0, 0 }, RightUpperArm = { 30, 0, 82 }, RightLowerArm = { 40, 0, 0 } }) },
	{ t = 0.22, pose = with(TKD, { LowerTorso = { 0, -15, 0, 0, -0.45, -0.3 }, RightUpperLeg = { 25, 0, 0 }, RightLowerLeg = { -10, 0, 0 }, UpperTorso = { -18, 0, 0 }, LeftUpperArm = { 62, 0, -44 }, LeftLowerArm = { 104, 0, 0 }, RightUpperArm = { 58, 0, 44 }, RightLowerArm = { 104, 0, 0 } }) },
	{ t = 0.44, pose = TKD },
} }
C.Cook_FlyingKick = { rig = "R15", priority = "Action2", strike = 0.32, wave = true, keys = {
	{ t = 0, pose = TKD },
	{ t = 0.1, pose = with(TKD, { LowerTorso = { 0, -20, 0, 0, -0.7, 0 }, LeftUpperLeg = { 50, 0, 0 }, LeftLowerLeg = { -90, 0, 0 }, RightUpperLeg = { 50, 0, 0 }, RightLowerLeg = { -90, 0, 0 } }) },
	{ t = 0.22, pose = with(TKD, { LowerTorso = { 0, 60, 0, 0, 1.8, -0.6 }, LeftUpperLeg = { 85, 0, 0 }, LeftLowerLeg = { -125, 0, 0 }, RightUpperLeg = { 60, 0, 45 }, RightLowerLeg = { -120, 0, 0 } }) },
	{ t = 0.32, pose = with(TKD, { LowerTorso = { 0, 88, -12, 0, 2.2, -1.2 }, UpperTorso = { 0, 5, -25 }, Head = { 0, -60, 20 }, LeftUpperLeg = { 80, 0, 0 }, LeftLowerLeg = { -125, 0, 0 }, RightUpperLeg = { 6, 0, 90 }, RightLowerLeg = { -2, 0, 0 } }) },
	{ t = 0.46, pose = with(TKD, { LowerTorso = { 0, 40, 0, 0, 0.6, -0.6 }, RightUpperLeg = { 40, 0, 30 }, RightLowerLeg = { -90, 0, 0 } }) },
	{ t = 0.6, pose = with(TKD, { LowerTorso = { 0, -35, 0, 0, -0.6, 0 }, LeftLowerLeg = { -50, 0, 0 }, RightLowerLeg = { -45, 0, 0 } }) },
	{ t = 0.72, pose = TKD },
} }

-- ===== Swordsman (Sword) =====
-- 0.1.229 anime key poses: swashbuckler guard (side-on, blade pointed at the foe, free hand raised behind the head),
-- overhead diagonal -> backhand sweep -> diagonal -> lunge thrust. Each cut: wind-up (torso coils, blade cocked) ->
-- the torso fires first (overlap key) -> strike (arm + wrist catch up) -> follow-through past the target -> recovery.
-- M1 cuts are upper body only (the standing legs layer keeps the low base); the thrust finisher lunges the whole body.
local EN_GARDE = {
	UpperTorso = { -10, 16, 0 }, Head = { 8, -20, 0 },
	RightUpperArm = { 44, 0, 24 }, RightLowerArm = { 22, 0, 0 }, RightHand = { 4, 0, 0 },
	LeftUpperArm = { 0, 40, -112 }, LeftLowerArm = { 70, 0, 0 },
}
C.Sword_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.4, keys = {
	{ t = 0, pose = EN_GARDE },
	{ t = 0.7, pose = with(EN_GARDE, { UpperTorso = { -12, 16, 0 }, RightUpperArm = { 48, 0, 24 }, LeftUpperArm = { 0, 40, -106 } }) },
	{ t = 1.4, pose = EN_GARDE },
} }
-- standing legs: deep fencing base, right foot leading, hips turned right side to the foe
local GARDE_LEGS = {
	LowerTorso = { 0, 30, 0, 0, -0.55, 0 },
	RightUpperLeg = { 46, 0, 8 }, RightLowerLeg = { -52, 0, 0 },
	LeftUpperLeg = { -12, 0, -14 }, LeftLowerLeg = { -40, 0, 0 },
}
C.Sword_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.4, keys = {
	{ t = 0, pose = GARDE_LEGS },
	{ t = 0.7, pose = with(GARDE_LEGS, { LowerTorso = { 0, 30, 0, 0, -0.62, 0 }, RightUpperLeg = { 48, 0, 8 }, RightLowerLeg = { -58, 0, 0 }, LeftLowerLeg = { -46, 0, 0 } }) },
	{ t = 1.4, pose = GARDE_LEGS },
} }
-- overhead diagonal: blade cocked behind the right shoulder, torso coiled back -> cut down across to the left hip
C.Sword_Slash = { rig = "R15", priority = "Action", strike = 0.16, keys = {
	{ t = 0, pose = EN_GARDE },
	{ t = 0.08, pose = { UpperTorso = { 10, -34, 0 }, Head = { 0, 24, 0 },
		RightUpperArm = { 168, 0, 34 }, RightLowerArm = { 60, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { 70, 0, -30 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 0.12, pose = { UpperTorso = { -6, 14, 0 }, Head = { 4, 0, 0 },
		RightUpperArm = { 150, 0, 10 }, RightLowerArm = { 24, 0, 0 }, RightHand = { 20, 0, 0 },
		LeftUpperArm = { 40, 0, -40 }, LeftLowerArm = { 30, 0, 0 } } },
	{ t = 0.16, pose = { UpperTorso = { -22, 44, 0 }, Head = { 10, -30, 0 },
		RightUpperArm = { 58, 0, -34 }, RightLowerArm = { 4, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { -20, 0, -60 }, LeftLowerArm = { 30, 0, 0 } } },
	{ t = 0.23, pose = { UpperTorso = { -26, 54, 0 }, Head = { 12, -36, 0 },
		RightUpperArm = { 24, 0, -48 }, RightLowerArm = { 10, 0, 0 }, RightHand = { -40, 0, 0 },
		LeftUpperArm = { -26, 0, -70 }, LeftLowerArm = { 34, 0, 0 } } },
	{ t = 0.38, pose = EN_GARDE },
} }
-- backhand: blade drawn across to the left shoulder (right shoulder rolled in) -> flat sweep out to the right
C.Sword_Backhand = { rig = "R15", priority = "Action", strike = 0.15, keys = {
	{ t = 0, pose = EN_GARDE },
	{ t = 0.08, pose = { UpperTorso = { -6, 56, 0 }, Head = { 6, -40, 0 },
		RightUpperArm = { 84, 0, -70 }, RightLowerArm = { 96, 0, 0 }, RightHand = { 0, 0, -70 },
		LeftUpperArm = { 0, 40, -96 }, LeftLowerArm = { 50, 0, 0 } } },
	{ t = 0.115, pose = { UpperTorso = { -10, 10, 0 }, Head = { 6, -10, 0 },
		RightUpperArm = { 92, 0, -40 }, RightLowerArm = { 70, 0, 0 }, RightHand = { -35, 0, -35 },
		LeftUpperArm = { 0, 30, -100 }, LeftLowerArm = { 50, 0, 0 } } },
	{ t = 0.15, pose = { UpperTorso = { -16, -40, 0 }, Head = { 8, 30, 0 },
		RightUpperArm = { 92, 0, 78 }, RightLowerArm = { 6, 0, 0 }, RightHand = { -70, 0, 0 },
		LeftUpperArm = { 40, 0, -60 }, LeftLowerArm = { 60, 0, 0 } } },
	{ t = 0.22, pose = { UpperTorso = { -18, -52, 0 }, Head = { 8, 38, 0 },
		RightUpperArm = { 80, 0, 98 }, RightLowerArm = { 10, 0, 0 }, RightHand = { -80, 0, 0 },
		LeftUpperArm = { 50, 0, -56 }, LeftLowerArm = { 70, 0, 0 } } },
	{ t = 0.36, pose = EN_GARDE },
} }
-- lunge thrust (finisher): blade drawn back to the hip, weight on the back leg -> full lunge, arm and blade one line,
-- free arm flung back for balance
C.Sword_Thrust = { rig = "R15", priority = "Action", strike = 0.17, keys = {
	{ t = 0, pose = with(EN_GARDE, GARDE_LEGS) },
	{ t = 0.1, pose = { LowerTorso = { 0, 10, 0, 0, -0.7, 0.45 }, UpperTorso = { -4, -30, 0 }, Head = { 4, 30, 0 },
		RightUpperArm = { -34, 0, 26 }, RightLowerArm = { 96, 0, 0 }, RightHand = { -15, 0, 0 },
		LeftUpperArm = { 84, 0, -14 }, LeftLowerArm = { 6, 0, 0 },
		RightUpperLeg = { 30, 0, 8 }, RightLowerLeg = { -70, 0, 0 }, LeftUpperLeg = { 14, 0, -14 }, LeftLowerLeg = { -70, 0, 0 } } },
	{ t = 0.17, pose = { LowerTorso = { 0, 40, 0, 0, -0.95, -1.1 }, UpperTorso = { -24, 30, 0 }, Head = { 16, -40, 0 },
		RightUpperArm = { 94, 0, 6 }, RightLowerArm = { 0, 0, 0 }, RightHand = { -35, 0, 0 },
		LeftUpperArm = { -40, 50, -70 }, LeftLowerArm = { 10, 0, 0 },
		RightUpperLeg = { 70, 0, 6 }, RightLowerLeg = { -76, 0, 0 }, LeftUpperLeg = { -44, 0, -10 }, LeftLowerLeg = { -6, 0, 0 } } },
	{ t = 0.24, pose = { LowerTorso = { 0, 42, 0, 0, -1.0, -1.25 }, UpperTorso = { -28, 34, 0 }, Head = { 18, -42, 0 },
		RightUpperArm = { 98, 0, 4 }, RightLowerArm = { 0, 0, 0 }, RightHand = { -32, 0, 0 },
		LeftUpperArm = { -46, 54, -72 }, LeftLowerArm = { 14, 0, 0 },
		RightUpperLeg = { 72, 0, 6 }, RightLowerLeg = { -80, 0, 0 }, LeftUpperLeg = { -46, 0, -10 }, LeftLowerLeg = { -6, 0, 0 } } },
	{ t = 0.42, pose = with(EN_GARDE, GARDE_LEGS) },
} }

-- ===== remake 0.1.56 Dual Katana (DualSword): a blade in each hand. Right cut -> left cut -> right cut -> X finisher =====
-- mirror(pose): the same move done by the other side (Right <-> Left, turn / roll / sideways offset flipped)
local function mirror(pose)
	local out = {}
	for part, v in pairs(pose) do
		local other = part:sub(1, 5) == "Right" and ("Left" .. part:sub(6)) or (part:sub(1, 4) == "Left" and ("Right" .. part:sub(5)) or part)
		local m = { v[1], -(v[2] or 0), -(v[3] or 0) }
		if v[4] then
			m[4], m[5], m[6] = -v[4], v[5], v[6]
		end
		out[other] = m
	end
	return out
end
-- 0.1.229 anime key poses: low "wings" guard, blades spread wide and angled at the foe, chest forward; cuts are upper
-- body only (TWIN has no legs: Dual_StanceLegs holds the wide crouch while standing), the X finisher drops the body
local TWIN = {
	UpperTorso = { -20, 0, 0 }, Head = { 18, 0, 0 },
	RightUpperArm = { 38, 0, 58 }, RightLowerArm = { 40, 0, 0 }, RightHand = { 0, 0, 0 },
	LeftUpperArm = { 38, 0, -58 }, LeftLowerArm = { 40, 0, 0 }, LeftHand = { 0, 0, 0 },
}
local TWIN_LEGS = {
	LowerTorso = { 0, 0, 0, 0, -0.64, 0 },
	RightUpperLeg = { 40, 0, 26 }, RightLowerLeg = { -62, 0, 0 },
	LeftUpperLeg = { 24, 0, -26 }, LeftLowerLeg = { -54, 0, 0 },
}
local TWIN_WIND_R = with(TWIN, { UpperTorso = { -4, -34, 0 }, Head = { 10, 30, 0 }, RightUpperArm = { 164, 0, 46 }, RightLowerArm = { 70, 0, 0 }, RightHand = { -30, 0, 0 },
	LeftUpperArm = { 46, 0, -54 }, LeftLowerArm = { 36, 0, 0 } })
local TWIN_FIRE_R = with(TWIN, { UpperTorso = { -14, 10, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 140, 0, 12 }, RightLowerArm = { 24, 0, 0 }, RightHand = { 20, 0, 0 },
	LeftUpperArm = { 44, 0, -56 }, LeftLowerArm = { 38, 0, 0 } })
local TWIN_CUT_R = with(TWIN, { UpperTorso = { -26, 42, 0 }, Head = { 20, -34, 0 }, RightUpperArm = { 52, 0, -36 }, RightLowerArm = { 4, 0, 0 }, RightHand = { 14, 0, 0 },
	LeftUpperArm = { 30, 0, -70 }, LeftLowerArm = { 40, 0, 0 } })
local TWIN_FOLLOW_R = with(TWIN_CUT_R, { UpperTorso = { -28, 50, 0 }, RightUpperArm = { 26, 0, -50 }, RightLowerArm = { 12, 0, 0 }, RightHand = { 26, 0, 0 } })
local TWIN_WIND_L, TWIN_FIRE_L, TWIN_CUT_L, TWIN_FOLLOW_L = mirror(TWIN_WIND_R), mirror(TWIN_FIRE_R), mirror(TWIN_CUT_R), mirror(TWIN_FOLLOW_R)
C.Dual_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.3, keys = {
	{ t = 0, pose = TWIN },
	{ t = 0.65, pose = with(TWIN, { UpperTorso = { -23, 0, 0 }, RightUpperArm = { 42, 0, 58 }, LeftUpperArm = { 42, 0, -58 } }) },
	{ t = 1.3, pose = TWIN },
} }
C.Dual_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.3, keys = {
	{ t = 0, pose = TWIN_LEGS },
	{ t = 0.65, pose = with(TWIN_LEGS, { LowerTorso = { 0, 0, 0, 0, -0.72, 0 }, RightLowerLeg = { -70, 0, 0 }, LeftLowerLeg = { -62, 0, 0 } }) },
	{ t = 1.3, pose = TWIN_LEGS },
} }
C.Dual_SlashR = { rig = "R15", priority = "Action", strike = 0.13, keys = {
	{ t = 0, pose = TWIN }, { t = 0.06, pose = TWIN_WIND_R }, { t = 0.095, pose = TWIN_FIRE_R }, { t = 0.13, pose = TWIN_CUT_R },
	{ t = 0.19, pose = TWIN_FOLLOW_R }, { t = 0.32, pose = TWIN },
} }
C.Dual_SlashL = { rig = "R15", priority = "Action", strike = 0.13, keys = {
	{ t = 0, pose = TWIN }, { t = 0.06, pose = TWIN_WIND_L }, { t = 0.095, pose = TWIN_FIRE_L }, { t = 0.13, pose = TWIN_CUT_L },
	{ t = 0.19, pose = TWIN_FOLLOW_L }, { t = 0.32, pose = TWIN },
} }
-- X finisher: both blades raised crossed overhead, body rising on the toes -> drop into a deep crouch cutting down and
-- out at once, blades flung wide past the hips
C.Dual_Cross = { rig = "R15", priority = "Action", strike = 0.18, keys = {
	{ t = 0, pose = with(TWIN, TWIN_LEGS) },
	{ t = 0.1, pose = { LowerTorso = { 0, 0, 0, 0, 0.15, 0.2 }, UpperTorso = { 12, 0, 0 }, Head = { -8, 0, 0 },
		RightUpperArm = { 170, 0, -28 }, RightLowerArm = { 40, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { 170, 0, 28 }, LeftLowerArm = { 40, 0, 0 }, LeftHand = { -30, 0, 0 },
		RightUpperLeg = { 10, 0, 6 }, RightLowerLeg = { -6, 0, 0 }, LeftUpperLeg = { -6, 0, -6 }, LeftLowerLeg = { -10, 0, 0 } } },
	{ t = 0.14, pose = { LowerTorso = { 0, 0, 0, 0, -0.3, -0.3 }, UpperTorso = { -8, 0, 0 }, Head = { 6, 0, 0 },
		RightUpperArm = { 150, 0, -6 }, RightLowerArm = { 30, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { 150, 0, 6 }, LeftLowerArm = { 30, 0, 0 }, LeftHand = { -30, 0, 0 },
		RightUpperLeg = { 30, 0, 10 }, RightLowerLeg = { -36, 0, 0 }, LeftUpperLeg = { -10, 0, -10 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 0.18, pose = { LowerTorso = { 0, 0, 0, 0, -0.85, -0.6 }, UpperTorso = { -30, 0, 0 }, Head = { 24, 0, 0 },
		RightUpperArm = { 44, 0, 76 }, RightLowerArm = { 4, 0, 0 }, RightHand = { 12, 0, 0 },
		LeftUpperArm = { 44, 0, -76 }, LeftLowerArm = { 4, 0, 0 }, LeftHand = { 12, 0, 0 },
		RightUpperLeg = { 56, 0, 22 }, RightLowerLeg = { -80, 0, 0 }, LeftUpperLeg = { 6, 0, -22 }, LeftLowerLeg = { -60, 0, 0 } } },
	{ t = 0.26, pose = { LowerTorso = { 0, 0, 0, 0, -0.9, -0.65 }, UpperTorso = { -32, 0, 0 }, Head = { 26, 0, 0 },
		RightUpperArm = { 30, 0, 80 }, RightLowerArm = { 10, 0, 0 }, RightHand = { 24, 0, 0 },
		LeftUpperArm = { 30, 0, -80 }, LeftLowerArm = { 10, 0, 0 }, LeftHand = { 24, 0, 0 },
		RightUpperLeg = { 58, 0, 22 }, RightLowerLeg = { -84, 0, 0 }, LeftUpperLeg = { 6, 0, -22 }, LeftLowerLeg = { -62, 0, 0 } } },
	{ t = 0.46, pose = with(TWIN, TWIN_LEGS) },
} }
-- Twin Rush: four cuts, right / left / right / left, 0.11 s apart (the skill's hitEvery): each cut fires from the
-- last one's follow-through, so the blades never stop
C.Dual_Flurry = { rig = "R15", priority = "Action", strike = 0.12, keys = {
	{ t = 0, pose = TWIN },
	{ t = 0.06, pose = TWIN_WIND_R }, { t = 0.12, pose = TWIN_CUT_R },
	{ t = 0.175, pose = TWIN_WIND_L }, { t = 0.23, pose = TWIN_CUT_L },
	{ t = 0.285, pose = TWIN_WIND_R }, { t = 0.34, pose = TWIN_CUT_R },
	{ t = 0.395, pose = TWIN_WIND_L }, { t = 0.45, pose = TWIN_CUT_L },
	{ t = 0.52, pose = TWIN_FOLLOW_L },
	{ t = 0.66, pose = TWIN },
} }

-- ===== Shipwright (Hammer) =====
-- 0.1.232 anime key poses: a brute's base (maul on the right shoulder, elbow high, the other hand fisted on the
-- haft, wide sumo legs). Sweep (left -> right) and Backswing (right -> left) alternate so the string never stops; the
-- Smash finisher rears up on the toes with the maul high behind, then drops the whole body into the ground.
-- Sweeps are upper body only (the standing legs layer holds the base); the Smash names every leg.
local SHOULDER = {
	UpperTorso = { -14, -8, 0 }, Head = { 12, 8, 0 },
	RightUpperArm = { 26, 0, 62 }, RightLowerArm = { 124, 0, 0 }, RightHand = { 0, 0, 0 },
	LeftUpperArm = { 70, 0, 14 }, LeftLowerArm = { 84, 0, 0 },
}
local HAM_LEGS = {
	LowerTorso = { 0, 0, 0, 0, -0.62, 0 },
	RightUpperLeg = { 30, 0, 26 }, RightLowerLeg = { -52, 0, 0 },
	LeftUpperLeg = { 30, 0, -26 }, LeftLowerLeg = { -52, 0, 0 },
}
C.Hammer_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = {
	{ t = 0, pose = SHOULDER },
	{ t = 0.8, pose = with(SHOULDER, { UpperTorso = { -17, -8, 0 }, RightUpperArm = { 28, 0, 64 }, LeftUpperArm = { 73, 0, 14 } }) },
	{ t = 1.6, pose = SHOULDER },
} }
C.Hammer_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = {
	{ t = 0, pose = HAM_LEGS },
	{ t = 0.8, pose = with(HAM_LEGS, { LowerTorso = { 0, 0, 0, 0, -0.7, 0 }, RightLowerLeg = { -58, 0, 0 }, LeftLowerLeg = { -58, 0, 0 } }) },
	{ t = 1.6, pose = HAM_LEGS },
} }
-- both hands on the haft, the maul wrapped round to the left (L) or flung out to the right (R)
local HAM_LEFT = { UpperTorso = { -6, 62, 0 }, Head = { 6, -44, 0 },
	RightUpperArm = { 84, 0, -46 }, RightLowerArm = { 34, 0, 0 }, RightHand = { 0, 70, 0 },
	LeftUpperArm = { 64, 0, -30 }, LeftLowerArm = { 60, 0, 0 } }
local HAM_RIGHT = { UpperTorso = { -16, -58, 0 }, Head = { 10, 42, 0 },
	RightUpperArm = { 88, 0, 72 }, RightLowerArm = { 6, 0, 0 }, RightHand = { -80, 0, 0 },
	LeftUpperArm = { 84, 0, 36 }, LeftLowerArm = { 24, 0, 0 } }
local HAM_MID = { UpperTorso = { -12, 4, 0 }, Head = { 8, 0, 0 },
	RightUpperArm = { 90, 0, 10 }, RightLowerArm = { 20, 0, 0 }, RightHand = { -76, 0, 0 },
	LeftUpperArm = { 80, 0, 2 }, LeftLowerArm = { 40, 0, 0 } }
C.Hammer_Sweep = { rig = "R15", priority = "Action", strike = 0.2, keys = {
	{ t = 0, pose = SHOULDER },
	{ t = 0.11, pose = HAM_LEFT },
	{ t = 0.16, pose = HAM_MID },
	{ t = 0.2, pose = HAM_RIGHT },
	{ t = 0.28, pose = with(HAM_RIGHT, { UpperTorso = { -18, -72, 0 }, RightUpperArm = { 70, 0, 96 }, LeftUpperArm = { 72, 0, 58 }, RightHand = { -86, 0, 0 } }) },
	{ t = 0.46, pose = SHOULDER },
} }
C.Hammer_Backswing = { rig = "R15", priority = "Action", strike = 0.2, keys = {
	{ t = 0, pose = SHOULDER },
	{ t = 0.11, pose = with(HAM_RIGHT, { UpperTorso = { -10, -66, 0 }, RightUpperArm = { 76, 0, 92 } }) },
	{ t = 0.16, pose = HAM_MID },
	{ t = 0.2, pose = with(HAM_LEFT, { RightHand = { 0, -70, 0 } }) },
	{ t = 0.28, pose = with(HAM_LEFT, { UpperTorso = { -10, 74, 0 }, RightUpperArm = { 74, 0, -62 }, LeftUpperArm = { 50, 0, -46 }, RightHand = { 0, -80, 0 } }) },
	{ t = 0.46, pose = SHOULDER },
} }
C.Hammer_Smash = { rig = "R15", priority = "Action", strike = 0.26, wave = true, keys = {
	{ t = 0, pose = with(SHOULDER, HAM_LEGS) },
	{ t = 0.15, pose = { LowerTorso = { 0, 0, 0, 0, 0.2, 0.2 }, UpperTorso = { 20, 0, 0 }, Head = { -10, 0, 0 },
		RightUpperArm = { 172, 0, 14 }, RightLowerArm = { 50, 0, 0 }, RightHand = { 0, 0, 0 },
		LeftUpperArm = { 166, 0, -10 }, LeftLowerArm = { 46, 0, 0 },
		RightUpperLeg = { 4, 0, 10 }, RightLowerLeg = { -4, 0, 0 }, LeftUpperLeg = { 4, 0, -10 }, LeftLowerLeg = { -4, 0, 0 } } },
	{ t = 0.21, pose = { LowerTorso = { 0, 0, 0, 0, -0.2, -0.2 }, UpperTorso = { -8, 0, 0 }, Head = { 6, 0, 0 },
		RightUpperArm = { 140, 0, 8 }, RightLowerArm = { 30, 0, 0 }, RightHand = { 0, 0, 0 },
		LeftUpperArm = { 136, 0, -6 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperLeg = { 20, 0, 18 }, RightLowerLeg = { -30, 0, 0 }, LeftUpperLeg = { 20, 0, -18 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 0.26, pose = { LowerTorso = { 0, 0, 0, 0, -1.0, -0.5 }, UpperTorso = { -42, 0, 0 }, Head = { 30, 0, 0 },
		RightUpperArm = { 58, 0, 6 }, RightLowerArm = { 4, 0, 0 }, RightHand = { -38, 0, 0 },
		LeftUpperArm = { 54, 0, -4 }, LeftLowerArm = { 8, 0, 0 },
		RightUpperLeg = { 64, 0, 26 }, RightLowerLeg = { -84, 0, 0 }, LeftUpperLeg = { 30, 0, -26 }, LeftLowerLeg = { -80, 0, 0 } } },
	{ t = 0.36, pose = { LowerTorso = { 0, 0, 0, 0, -0.95, -0.45 }, UpperTorso = { -38, 0, 0 }, Head = { 28, 0, 0 },
		RightUpperArm = { 62, 0, 8 }, RightLowerArm = { 6, 0, 0 }, RightHand = { -34, 0, 0 },
		LeftUpperArm = { 58, 0, -6 }, LeftLowerArm = { 10, 0, 0 },
		RightUpperLeg = { 62, 0, 26 }, RightLowerLeg = { -82, 0, 0 }, LeftUpperLeg = { 30, 0, -26 }, LeftLowerLeg = { -78, 0, 0 } } },
	{ t = 0.56, pose = with(SHOULDER, HAM_LEGS) },
} }

-- ===== Sniper (Slingshot): draw and release =====
local SLING_READY = { LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 30, 0, 0 }, RightUpperArm = { 20, 0, 10 }, RightLowerArm = { 50, 0, 0 } }
-- 0.1.235 anime key poses: a sharpshooter's guard (side-on, left shoulder to the target, the fork held out at chest
-- height in the LEFT hand (WeaponService DRAWN + SlingBand read that hand), the right hand cocked by the chest ready
-- to grab the pouch, eyes along the line) + Sling_StanceLegs. Own table: Sling_Shoot (hotbar lane) still uses SLING_READY
local SLING_GUARD = {
	UpperTorso = { -8, -24, 0 }, Head = { 6, 22, 0 },
	LeftUpperArm = { 64, 0, -26 }, LeftLowerArm = { 36, 0, 0 }, LeftHand = { 0, 0, 0 },
	RightUpperArm = { 40, 0, 32 }, RightLowerArm = { 112, 0, 0 },
}
local SLING_LEGS = {
	LowerTorso = { 0, -30, 0, 0, -0.45, 0 },
	LeftUpperLeg = { 38, 0, -10 }, LeftLowerLeg = { -44, 0, 0 },
	RightUpperLeg = { -8, 0, 16 }, RightLowerLeg = { -36, 0, 0 },
}
C.Sling_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.4, keys = {
	{ t = 0, pose = SLING_GUARD },
	{ t = 0.7, pose = with(SLING_GUARD, { UpperTorso = { -10, -24, 0 }, LeftUpperArm = { 66, 0, -26 }, RightUpperArm = { 43, 0, 32 } }) },
	{ t = 1.4, pose = SLING_GUARD },
} }
C.Sling_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.4, keys = {
	{ t = 0, pose = SLING_LEGS },
	{ t = 0.7, pose = with(SLING_LEGS, { LowerTorso = { 0, -30, 0, 0, -0.52, 0 }, LeftLowerLeg = { -50, 0, 0 }, RightLowerLeg = { -42, 0, 0 } }) },
	{ t = 1.4, pose = SLING_LEGS },
} }
-- 0.1.209 (owner): the charged slingshot holds the band drawn while the button is held (looped, SlingCharge): fork arm
-- straight out, the pouch pulled back past the cheek, a slight tremble of the drawing arm as it strains
local SLING_DRAW = { LeftUpperArm = { 90, 0, 0 }, LeftLowerArm = { 0, 0, 0 }, RightUpperArm = { 85, 0, -32 }, RightLowerArm = { 125, 0, 0 }, UpperTorso = { 0, -25, 0 }, Head = { 0, 20, 0 } }
C.Sling_Draw = { rig = "R15", loop = true, priority = "Action", length = 0.5, keys = {
	{ t = 0, pose = SLING_DRAW },
	{ t = 0.25, pose = with(SLING_DRAW, { RightUpperArm = { 86, 0, -36 }, UpperTorso = { 2, -27, 0 } }) },
	{ t = 0.5, pose = SLING_DRAW },
} }
C.Sling_Shoot = { rig = "R15", priority = "Action", strike = 0.13, trail = false, keys = {
	{ t = 0, pose = SLING_READY },
	{ t = 0.1, pose = { LeftUpperArm = { 90, 0, 0 }, LeftLowerArm = { 0, 0, 0 }, RightUpperArm = { 85, 0, -32 }, RightLowerArm = { 125, 0, 0 }, UpperTorso = { 0, -25, 0 }, Head = { 0, 20, 0 } } },
	{ t = 0.13, pose = { LeftUpperArm = { 92, 0, 0 }, LeftLowerArm = { 0, 0, 0 }, RightUpperArm = { 70, 0, 25 }, RightLowerArm = { 50, 0, 0 }, UpperTorso = { 4, -25, 0 }, Head = { 0, 20, 0 } } },
	{ t = 0.36, pose = SLING_READY },
} }

-- ===== Musket (Accessories.HeldRifle in the right hand): rifle monsters, Branch 167 Navy NPCs + the Firing Drill =====
-- 0.1.185 (owner: "look at how the gun is held" + navy flintlock reference). The Sling clips pulled the right hand back
-- like a slingshot band, which pointed a held musket at the sky. 0.1.188 (owner: "upload the gun animations, make
-- good keyframes"): every key pose is solved offline by forward kinematics on the VoxelChar rest layout (the same
-- math as tools/export_pose.luau), warm-started from the pose before so the arms never flip between keys: the right
-- hand sits on the wrist of the stock, the RightHand (wrist) rotation lays the gun where the pose wants it (the
-- musket runs along the hand's -Z), the left hand sits just under the barrel 1.35 studs ahead.
--   READY  port arms: diagonal across the chest, butt by the right hip, muzzle up past the left shoulder
--   RAISE  on the way up: muzzle 38 degrees up in front of the chest, torso half turned
--   AIM    bladed stance (torso turned, left shoulder toward the target, head turned back), level at cheek height
--   SETTLE the anticipation: a hair forward and down before the shot
--   KICK   the recoil peak: shoulder + head snap back, muzzle 18 degrees up
--   DIP    the follow-through: muzzle 3 degrees under the line, then it settles back on aim
-- Keys ease Cubic (InOut) unless they say so; `dir = "Out"` = a fast start that slows (the recoil snap).
local RIFLE_READY = { UpperTorso = { 0, -8, 0 }, Head = { 0, 6, 0 }, RightUpperArm = { 40, 35, -27 }, RightLowerArm = { 39, 0, 0 }, RightHand = { -8, 19, -137 },
	LeftUpperArm = { 51, -33, 46 }, LeftLowerArm = { 87, 0, 0 } }
local RIFLE_RAISE = { UpperTorso = { 0, -18, 0 }, Head = { 0, 16, 0 }, RightUpperArm = { 53, 44, -36 }, RightLowerArm = { 74, 0, 0 }, RightHand = { -67, -31, 20 },
	LeftUpperArm = { 45, 26, 54 }, LeftLowerArm = { 25, 0, 0 } }
local RIFLE_AIM = { UpperTorso = { 0, -30, 0 }, Head = { -4, 28, 0 }, RightUpperArm = { 116, 48, -57 }, RightLowerArm = { 63, 0, 0 }, RightHand = { -146, -18, -50 },
	LeftUpperArm = { 20, 48, 64 }, LeftLowerArm = { 27, 0, 0 } }
local RIFLE_SETTLE = { UpperTorso = { 2, -31, 0 }, Head = { -2, 29, 0 }, RightUpperArm = { 114, 43, -58 }, RightLowerArm = { 49, 0, 0 }, RightHand = { -136, -17, -47 },
	LeftUpperArm = { 20, 51, 60 }, LeftLowerArm = { 25, 0, 0 } }
local RIFLE_KICK = { UpperTorso = { -7, -30, 0 }, Head = { -12, 28, 0 }, RightUpperArm = { 109, 53, -56 }, RightLowerArm = { 101, 0, 0 }, RightHand = { -155, -40, -37 },
	LeftUpperArm = { 32, 27, 76 }, LeftLowerArm = { 48, 0, 0 } }
local RIFLE_DIP = { UpperTorso = { 1, -30, 0 }, Head = { -3, 28, 0 }, RightUpperArm = { 117, 46, -58 }, RightLowerArm = { 56, 0, 0 }, RightHand = { -143, -16, -51 },
	LeftUpperArm = { 20, 49, 60 }, LeftLowerArm = { 25, 0, 0 } }
-- breathing: the whole upper body rocks (arms + gun ride along, so the hands never leave it), the head counters
local function breathe(pose, pitch, roll)
	local tz = pose.UpperTorso
	local hd = pose.Head
	return with(pose, { UpperTorso = { tz[1] + pitch, tz[2], tz[3] + (roll or 0) }, Head = { hd[1] - pitch * 0.7, hd[2], hd[3] - (roll or 0) * 0.6 } })
end
-- rifle monsters + Navy NPCs carry it at port arms while they idle and walk (upper body only: the legs keep Roblox's
-- walk); a slow breath with a small weight shift
C.Rifle_Ready = { rig = "R15", loop = true, priority = "Idle", length = 3.2, keys = {
	{ t = 0, pose = RIFLE_READY },
	{ t = 1.1, pose = breathe(RIFLE_READY, -2.5, 1.2) },
	{ t = 1.9, pose = breathe(RIFLE_READY, -1.5, 1.6) },
	{ t = 3.2, pose = RIFLE_READY },
} }
-- the monster attack: shoulder it (raise), aim, settle, FIRE (strike 0.32: CombatService hits + VFX read it), recoil
-- snap, follow-through dip, back on aim, lower back to port arms
C.Rifle_Shoot = { rig = "R15", priority = "Action", strike = 0.32, trail = false, keys = {
	{ t = 0, pose = RIFLE_READY },
	{ t = 0.11, pose = RIFLE_RAISE },
	{ t = 0.22, pose = RIFLE_AIM },
	{ t = 0.29, pose = RIFLE_SETTLE, ease = "Linear" },
	{ t = 0.32, pose = RIFLE_AIM, ease = "Cubic", dir = "Out" },
	{ t = 0.37, pose = RIFLE_KICK },
	{ t = 0.55, pose = RIFLE_DIP },
	{ t = 0.68, pose = RIFLE_AIM },
	{ t = 0.86, pose = RIFLE_RAISE },
	{ t = 1.02, pose = RIFLE_READY },
} }
-- the Firing Drill: aimed the whole drill with a slow breath (the head counters so the sight stays put)
C.Rifle_Aim = { rig = "R15", loop = true, priority = "Action", length = 2.8, keys = {
	{ t = 0, pose = RIFLE_AIM },
	{ t = 1.4, pose = breathe(RIFLE_AIM, 1.2, 0.4) },
	{ t = 2.8, pose = RIFLE_AIM },
} }
-- one drill shot (Action2: over the aim loop; shots come every 0.42 s or more): settle, snap back, dip, settle on aim
C.Rifle_Fire = { rig = "R15", priority = "Action2", strike = 0.03, trail = false, keys = {
	{ t = 0, pose = RIFLE_AIM, ease = "Linear" },
	{ t = 0.025, pose = RIFLE_SETTLE, ease = "Cubic", dir = "Out" },
	{ t = 0.07, pose = RIFLE_KICK },
	{ t = 0.2, pose = RIFLE_DIP },
	{ t = 0.34, pose = RIFLE_AIM },
} }

-- ===== Navigator (StormBaton): staff strike that throws lightning =====
-- 0.1.232 anime key poses: staff guard, side-on, the baton levelled at the foe with both hands, low cat stance
local STAFF = {
	UpperTorso = { -12, 30, 0 }, Head = { 8, -24, 0 },
	RightUpperArm = { 24, 0, 36 }, RightLowerArm = { 72, 0, 0 }, RightHand = { -80, 0, 0 },
	LeftUpperArm = { 76, 0, -6 }, LeftLowerArm = { 26, 0, 0 },
}
local BATON_LEGS = {
	LowerTorso = { 0, 30, 0, 0, -0.5, 0 },
	RightUpperLeg = { 40, 0, 10 }, RightLowerLeg = { -40, 0, 0 },
	LeftUpperLeg = { 6, 0, -16 }, LeftLowerLeg = { -62, 0, 0 },
}
C.Baton_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = { { t = 0, pose = STAFF }, { t = 0.8, pose = with(STAFF, { UpperTorso = { -14, 30, 0 }, RightUpperArm = { 27, 0, 36 }, LeftUpperArm = { 79, 0, -6 } }) }, { t = 1.6, pose = STAFF } } }
C.Baton_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.6, keys = {
	{ t = 0, pose = BATON_LEGS },
	{ t = 0.8, pose = with(BATON_LEGS, { LowerTorso = { 0, 30, 0, 0, -0.58, 0 }, RightLowerLeg = { -46, 0, 0 }, LeftLowerLeg = { -70, 0, 0 } }) },
	{ t = 1.6, pose = BATON_LEGS },
} }
C.Baton_Strike = { rig = "R15", priority = "Action", strike = 0.18, keys = {
	{ t = 0, pose = STAFF },
	{ t = 0.1, pose = { RightUpperArm = { 140, 0, 12 }, RightLowerArm = { 35, 0, 0 }, UpperTorso = { 8, -15, 0 }, LeftUpperArm = { 30, 0, -30 } } },
	{ t = 0.18, pose = { RightUpperArm = { 88, 0, 0 }, RightLowerArm = { 0, 0, 0 }, UpperTorso = { -12, 25, 0 }, LeftUpperArm = { 40, 0, -35 }, LeftLowerArm = { 30, 0, 0 } } },
	{ t = 0.42, pose = STAFF },
} }

-- ===== Doctor (MedKit = Powder Pouch) =====
-- 0.1.234 anime key poses: an alchemist's guard (pouch raised before the chest, the free hand pinched ready, sly lean,
-- light fencing legs). Toss = underhand scoop that flings the powder up and out; Fling = side-arm whip across.
-- The string alternates them; both strike at 0.17 like the old toss (Burst Tonic's flask timing reads it).
local MED_GUARD = {
	UpperTorso = { -10, 20, 0 }, Head = { 10, -16, 0 },
	RightUpperArm = { 40, 0, 30 }, RightLowerArm = { 100, 0, 0 }, RightHand = { 0, 0, 0 },
	LeftUpperArm = { 50, 0, -44 }, LeftLowerArm = { 80, 0, 0 },
}
local MED_LEGS = {
	LowerTorso = { 0, 20, 0, 0, -0.4, 0 },
	RightUpperLeg = { 30, 0, 10 }, RightLowerLeg = { -34, 0, 0 },
	LeftUpperLeg = { -6, 0, -14 }, LeftLowerLeg = { -30, 0, 0 },
}
C.Med_Stance = { rig = "R15", loop = true, priority = "Idle", length = 1.5, keys = {
	{ t = 0, pose = MED_GUARD },
	{ t = 0.75, pose = with(MED_GUARD, { UpperTorso = { -12, 20, 0 }, RightUpperArm = { 43, 0, 30 }, LeftUpperArm = { 53, 0, -44 } }) },
	{ t = 1.5, pose = MED_GUARD },
} }
C.Med_StanceLegs = { rig = "R15", loop = true, priority = "Idle", length = 1.5, keys = {
	{ t = 0, pose = MED_LEGS },
	{ t = 0.75, pose = with(MED_LEGS, { LowerTorso = { 0, 20, 0, 0, -0.46, 0 }, RightLowerLeg = { -40, 0, 0 }, LeftLowerLeg = { -36, 0, 0 } }) },
	{ t = 1.5, pose = MED_LEGS },
} }
C.Med_Toss = { rig = "R15", priority = "Action", strike = 0.17, keys = {
	{ t = 0, pose = MED_GUARD },
	{ t = 0.1, pose = { UpperTorso = { -16, -26, 0 }, Head = { 14, 20, 0 }, RightUpperArm = { -54, 0, 20 }, RightLowerArm = { 20, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { 70, 0, -30 }, LeftLowerArm = { 30, 0, 0 } } },
	{ t = 0.135, pose = { UpperTorso = { -10, 4, 0 }, Head = { 10, 0, 0 }, RightUpperArm = { -10, 0, 16 }, RightLowerArm = { 16, 0, 0 }, RightHand = { -30, 0, 0 },
		LeftUpperArm = { 50, 0, -40 }, LeftLowerArm = { 40, 0, 0 } } },
	{ t = 0.17, pose = { UpperTorso = { -14, 26, 0 }, Head = { 10, -20, 0 }, RightUpperArm = { 84, 0, 8 }, RightLowerArm = { 16, 0, 0 }, RightHand = { 30, 0, 0 },
		LeftUpperArm = { 0, 30, -70 }, LeftLowerArm = { 40, 0, 0 } } },
	{ t = 0.24, pose = { UpperTorso = { -10, 32, 0 }, Head = { 8, -24, 0 }, RightUpperArm = { 116, 0, 10 }, RightLowerArm = { 20, 0, 0 }, RightHand = { 40, 0, 0 },
		LeftUpperArm = { 0, 36, -76 }, LeftLowerArm = { 44, 0, 0 } } },
	{ t = 0.38, pose = MED_GUARD },
} }
C.Med_Fling = { rig = "R15", priority = "Action", strike = 0.17, keys = {
	{ t = 0, pose = MED_GUARD },
	{ t = 0.1, pose = { UpperTorso = { -8, 54, 0 }, Head = { 6, -40, 0 }, RightUpperArm = { 84, 0, -60 }, RightLowerArm = { 90, 0, 0 }, RightHand = { 0, 0, 20 },
		LeftUpperArm = { 30, 0, -60 }, LeftLowerArm = { 60, 0, 0 } } },
	{ t = 0.135, pose = { UpperTorso = { -12, 10, 0 }, Head = { 8, -6, 0 }, RightUpperArm = { 88, 0, -10 }, RightLowerArm = { 60, 0, 0 }, RightHand = { 0, 0, 20 },
		LeftUpperArm = { 40, 0, -50 }, LeftLowerArm = { 50, 0, 0 } } },
	{ t = 0.17, pose = { UpperTorso = { -16, -44, 0 }, Head = { 10, 32, 0 }, RightUpperArm = { 86, 0, 70 }, RightLowerArm = { 10, 0, 0 }, RightHand = { 0, 0, -20 },
		LeftUpperArm = { 60, 0, -30 }, LeftLowerArm = { 70, 0, 0 } } },
	{ t = 0.24, pose = { UpperTorso = { -18, -56, 0 }, Head = { 10, 40, 0 }, RightUpperArm = { 74, 0, 92 }, RightLowerArm = { 14, 0, 0 }, RightHand = { 0, 0, -30 },
		LeftUpperArm = { 64, 0, -24 }, LeftLowerArm = { 80, 0, 0 } } },
	{ t = 0.38, pose = MED_GUARD },
} }

-- ===== skills (shared by every class) =====
C.Skill_Spin = { rig = "R15", priority = "Action", strike = 0.2, wave = true, keys = {
	{ t = 0 },
	{ t = 0.1, pose = { LowerTorso = { 0, -120, 0 }, RightUpperArm = { 0, 0, 85 }, LeftUpperArm = { 0, 0, -85 }, RightUpperLeg = { 0, 0, 25 } } },
	{ t = 0.2, pose = { LowerTorso = { 0, -240, 0 }, RightUpperArm = { 0, 0, 85 }, LeftUpperArm = { 0, 0, -85 }, RightUpperLeg = { 0, 0, 25 } } },
	{ t = 0.3, pose = { LowerTorso = { 0, -359, 0 }, RightUpperArm = { 0, 0, 85 }, LeftUpperArm = { 0, 0, -85 } } },
	{ t = 0.45 },
} }
C.Skill_GroundPunch = { rig = "R15", priority = "Action", strike = 0.24, wave = true, keys = {
	{ t = 0 },
	{ t = 0.14, pose = { RightUpperArm = { 175, 0, 15 }, RightLowerArm = { 20, 0, 0 }, UpperTorso = { 18, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.4, 0 } } },
	{ t = 0.24, pose = { RightUpperArm = { 70, 0, 0 }, RightLowerArm = { 0, 0, 0 }, UpperTorso = { -40, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -1.0, 0 },
		RightUpperLeg = { 45, 0, 0 }, RightLowerLeg = { -70, 0, 0 }, LeftUpperLeg = { 10, 0, 0 }, LeftLowerLeg = { -80, 0, 0 } } },
	{ t = 0.55 },
} }
C.Skill_Cast = { rig = "R15", priority = "Action", strike = 0.3, trail = false, keys = {
	{ t = 0 },
	{ t = 0.15, pose = { RightUpperArm = { 150, 0, 20 }, LeftUpperArm = { 150, 0, -20 }, UpperTorso = { 14, 0, 0 }, Head = { 14, 0, 0 } } },
	{ t = 0.3, pose = { RightUpperArm = { 88, 0, 5 }, LeftUpperArm = { 88, 0, -5 }, UpperTorso = { -14, 0, 0 } } },
	{ t = 0.58 },
} }
C.Skill_PowerUp = { rig = "R15", priority = "Action", strike = 0.2, trail = false, keys = {
	{ t = 0 },
	{ t = 0.2, pose = { RightUpperArm = { 20, 0, 70 }, LeftUpperArm = { 20, 0, -70 }, RightLowerArm = { 100, 0, 0 }, LeftLowerArm = { 100, 0, 0 },
		UpperTorso = { 12, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.35, 0 }, RightUpperLeg = { 15, 0, 15 }, LeftUpperLeg = { 15, 0, -15 }, RightLowerLeg = { -20, 0, 0 }, LeftLowerLeg = { -20, 0, 0 } } },
	{ t = 0.55, pose = { RightUpperArm = { 15, 0, 60 }, LeftUpperArm = { 15, 0, -60 }, RightLowerArm = { 110, 0, 0 }, LeftLowerArm = { 110, 0, 0 }, UpperTorso = { 16, 0, 0 }, Head = { 15, 0, 0 } } },
	{ t = 0.8 },
} }
C.Skill_Bless = { rig = "R15", priority = "Action", strike = 0.25, trail = false, keys = {
	{ t = 0 },
	{ t = 0.25, pose = { RightUpperArm = { 150, 0, 35 }, LeftUpperArm = { 150, 0, -35 }, RightLowerArm = { 10, 0, 0 }, LeftLowerArm = { 10, 0, 0 }, UpperTorso = { 10, 0, 0 }, Head = { 20, 0, 0 } } },
	{ t = 0.6, pose = { RightUpperArm = { 140, 0, 45 }, LeftUpperArm = { 140, 0, -45 }, UpperTorso = { 8, 0, 0 }, Head = { 15, 0, 0 } } },
	{ t = 0.85 },
} }
-- 0.1.61 (owner: "flinch when hit"): a real flinch = snap back (head + chest thrown back, arms fling out, knees give),
-- a small hunch forward as you catch yourself, then settle. Re-uploaded in 0.1.108 (was `preview` until then).
C.Hurt = { rig = "R15", priority = "Action2", keys = {
	{ t = 0 },
	{ t = 0.06, pose = { UpperTorso = { 26, 8, 7 }, Head = { 24, -6, 0 }, RightUpperArm = { -28, 0, 38 }, LeftUpperArm = { -28, 0, -38 },
		RightLowerArm = { 30, 0, 0 }, LeftLowerArm = { 30, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.35, 0.25 },
		RightUpperLeg = { 14, 0, 0 }, LeftUpperLeg = { 14, 0, 0 }, RightLowerLeg = { -24, 0, 0 }, LeftLowerLeg = { -24, 0, 0 } } },
	{ t = 0.17, pose = { UpperTorso = { -10, -3, -2 }, Head = { -8, 0, 0 }, RightUpperArm = { 22, 0, 16 }, LeftUpperArm = { 22, 0, -16 },
		RightLowerArm = { 50, 0, 0 }, LeftLowerArm = { 50, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.2, 0 },
		RightUpperLeg = { 8, 0, 0 }, LeftUpperLeg = { 8, 0, 0 }, RightLowerLeg = { -14, 0, 0 }, LeftLowerLeg = { -14, 0, 0 } } },
	{ t = 0.42 },
} }

-- ===== swimming (v0.24.14, owner): front crawl while moving, treading water when still (Controllers/CharAnim) =====
-- the arms windmill half a cycle apart (up -> forward -> down -> back -> over the top), legs flutter twice per stroke
local function crawl(r, l, kick, twist)
	return {
		RightUpperArm = { r, 0, 12 }, LeftUpperArm = { l, 0, -12 },
		RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 20, 0, 0 },
		UpperTorso = { -28, twist, 0 }, Head = { 18, -twist * 0.6, 0 },
		RightUpperLeg = { kick, 0, 0 }, LeftUpperLeg = { -kick, 0, 0 },
		RightLowerLeg = { -18, 0, 0 }, LeftLowerLeg = { -18, 0, 0 },
	}
end
C.Swim = { rig = "R15", loop = true, priority = "Action", length = 1.1, keys = {
	{ t = 0, pose = crawl(180, 0, 22, 14) },
	{ t = 0.275, pose = crawl(90, -90, -22, 6) },
	{ t = 0.55, pose = crawl(0, -180, 22, -14) },
	{ t = 0.825, pose = crawl(-90, -270, -22, -6) },
	{ t = 1.1, pose = crawl(-180, -360, 22, 14) },
} }
local function tread(k)
	return {
		RightUpperArm = { 25 + 10 * k, 0, 55 + 12 * k }, LeftUpperArm = { 25 - 10 * k, 0, -(55 - 12 * k) },
		RightLowerArm = { 35, 0, 0 }, LeftLowerArm = { 35, 0, 0 },
		RightUpperLeg = { 30 * k, 0, 6 }, LeftUpperLeg = { -30 * k, 0, -6 },
		RightLowerLeg = { -50 - 15 * k, 0, 0 }, LeftLowerLeg = { -50 + 15 * k, 0, 0 },
		UpperTorso = { -6, 0, 0 }, Head = { 6, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.12 * k, 0 },
	}
end
C.SwimIdle = { rig = "R15", loop = true, priority = "Action", length = 1.6, keys = {
	{ t = 0, pose = tread(1) }, { t = 0.8, pose = tread(-1) }, { t = 1.6, pose = tread(1) },
} }
-- 0.1.331 (owner: "kick the water, then glide and slow down, in a rhythm"): one breaststroke cycle for a body that
-- Controllers/Swim lays along the way it swims (so "overhead" points ahead). t 0 = legs drawn in, t 0.1 = the KICK
-- (legs snap straight together, arms shoot forward), glide in a streamline, then the arms sweep out and back in while
-- the knees draw up for the next kick. Swim restarts the track at every kick (its speed pulse peaks at t 0.1), so keep
-- the length = GameConfig.Swim.Stroke.Period.
local function stroke(arm, armZ, elbow, thigh, thighZ, knee, head)
	return {
		RightUpperArm = { arm, 0, armZ }, LeftUpperArm = { arm, 0, -armZ },
		RightLowerArm = { elbow, 0, 0 }, LeftLowerArm = { elbow, 0, 0 },
		RightUpperLeg = { thigh, 0, thighZ }, LeftUpperLeg = { thigh, 0, -thighZ },
		RightLowerLeg = { knee, 0, 0 }, LeftLowerLeg = { knee, 0, 0 },
		UpperTorso = { 0, 0, 0 }, Head = { head, 0, 0 },
	}
end
-- 0.1.339 (owner: "Q at the surface dives under"): duck dive, played once over SwimStroke (Action2) while Swim
-- tips the body head-first: jackknife at the waist with the arms reaching down, then the legs swing up and the
-- body straightens into a streamline
C.SwimDive = { rig = "R15", loop = false, priority = "Action2", length = 0.6, keys = {
	{ t = 0, pose = { RightUpperArm = { 160, 0, 10 }, LeftUpperArm = { 160, 0, -10 }, UpperTorso = { -10, 0, 0 }, Head = { -10, 0, 0 }, RightUpperLeg = { 10, 0, 0 }, LeftUpperLeg = { 10, 0, 0 } } },
	{ t = 0.15, pose = { RightUpperArm = { 178, 0, 4 }, LeftUpperArm = { 178, 0, -4 }, UpperTorso = { -45, 0, 0 }, Head = { -20, 0, 0 }, RightUpperLeg = { 50, 0, 0 }, LeftUpperLeg = { 50, 0, 0 } } },
	{ t = 0.35, pose = { RightUpperArm = { 178, 0, 2 }, LeftUpperArm = { 178, 0, -2 }, UpperTorso = { -15, 0, 0 }, Head = { -10, 0, 0 }, RightUpperLeg = { -15, 0, 0 }, LeftUpperLeg = { -15, 0, 0 }, RightLowerLeg = { -20, 0, 0 }, LeftLowerLeg = { -20, 0, 0 } } },
	{ t = 0.6, pose = { RightUpperArm = { 178, 0, 2 }, LeftUpperArm = { 178, 0, -2 }, UpperTorso = { 0, 0, 0 }, Head = { -6, 0, 0 }, RightUpperLeg = { -4, 0, 0 }, LeftUpperLeg = { -4, 0, 0 }, RightLowerLeg = { 0, 0, 0 }, LeftLowerLeg = { 0, 0, 0 } } },
} }
C.SwimStroke = { rig = "R15", loop = true, priority = "Action", length = 0.95, keys = {
	{ t = 0, pose = stroke(135, 18, 95, 42, 22, -105, 14) }, -- knees drawn in, hands at the chin
	{ t = 0.1, pose = stroke(176, 6, 0, -6, 2, 0, -6) }, -- KICK: legs snap shut, arms shoot ahead
	{ t = 0.5, pose = stroke(178, 4, 0, -4, 0, -4, -8) }, -- glide (streamline)
	{ t = 0.68, pose = stroke(100, 62, 35, 0, 4, -10, 6) }, -- arms sweep out and back
	{ t = 0.84, pose = stroke(118, 22, 100, 30, 18, -80, 14) }, -- hands in, knees draw up
	{ t = 0.95, pose = stroke(135, 18, 95, 42, 22, -105, 14) },
} }

-- R5 rowing (owner ref: a rowing dinghy): seated on the oar bench, facing the bow, the rower PUSHES the oars:
-- t 0 = catch (hands pulled in at the chest, leaning back, blades forward in the water), t 0.88 = finish (arms out,
-- leaning forward), then the recovery back. Controllers/Rowing reads this track's phase to move the oars (blade in
-- the water from 0.1 to 0.55 of the loop), so keep the length 1.6 and the finish at 0.55 x 1.6.
local function rowPose(k) -- k 0 = catch, 1 = finish
	local lerp = function(a, b)
		return a + (b - a) * k
	end
	return {
		RightUpperArm = { lerp(30, 78), 0, lerp(16, 8) }, LeftUpperArm = { lerp(30, 78), 0, lerp(-16, -8) },
		RightLowerArm = { lerp(100, 14), 0, 0 }, LeftLowerArm = { lerp(100, 14), 0, 0 },
		UpperTorso = { lerp(8, -18), 0, 0 }, Head = { lerp(-6, 12), 0, 0 },
	}
end
C.Row = { rig = "R15", loop = true, priority = "Action", length = 1.6, keys = {
	{ t = 0, pose = rowPose(0) },
	{ t = 0.88, pose = rowPose(1) },
	{ t = 1.6, pose = rowPose(0) },
} }
-- holding the oars still (boat not moving): hands in front at the chest, a slow breath
C.RowIdle = { rig = "R15", loop = true, priority = "Action", length = 2.4, keys = {
	{ t = 0, pose = rowPose(0.25) },
	{ t = 1.2, pose = with(rowPose(0.25), { UpperTorso = { 2, 0, 0 } }) },
	{ t = 2.4, pose = rowPose(0.25) },
} }

-- flight (v0.25.17, owner: flying looked stiff or borrowed the swim stroke). Flight.lua tilts the whole body forward
-- with speed, so these only pose limbs: Fly = glide (arms swept back, chin up, legs fluttering), FlyIdle = hover.
local function glide(k)
	return {
		RightUpperArm = { -25 + 6 * k, 0, 16 }, LeftUpperArm = { -25 - 6 * k, 0, -16 },
		RightLowerArm = { 12, 0, 0 }, LeftLowerArm = { 12, 0, 0 },
		UpperTorso = { -10, 0, 0 }, Head = { -30, 0, 0 },
		RightUpperLeg = { 10 * k, 0, 4 }, LeftUpperLeg = { -10 * k, 0, -4 },
		RightLowerLeg = { -14 - 8 * k, 0, 0 }, LeftLowerLeg = { -14 + 8 * k, 0, 0 },
	}
end
C.Fly = { rig = "R15", loop = true, priority = "Action", length = 0.9, keys = {
	{ t = 0, pose = glide(1) }, { t = 0.45, pose = glide(-1) }, { t = 0.9, pose = glide(1) },
} }
local function hover(k)
	return {
		RightUpperArm = { 10, 0, 42 + 8 * k }, LeftUpperArm = { 10, 0, -(42 + 8 * k) },
		RightLowerArm = { 25, 0, 0 }, LeftLowerArm = { 25, 0, 0 },
		RightUpperLeg = { 22 + 4 * k, 0, 4 }, LeftUpperLeg = { 6 - 4 * k, 0, -4 },
		RightLowerLeg = { -45, 0, 0 }, LeftLowerLeg = { -22, 0, 0 },
		UpperTorso = { -4, 0, 0 }, Head = { 4, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.15 * k, 0 },
	}
end
C.FlyIdle = { rig = "R15", loop = true, priority = "Action", length = 1.8, keys = {
	{ t = 0, pose = hover(1) }, { t = 0.9, pose = hover(-1) }, { t = 1.8, pose = hover(1) },
} }

-- ===== monsters (one universal set: every voxel monster has some of these parts) =====
C.Mon_Idle = { rig = "Mon", loop = true, priority = "Idle", length = 2.4, keys = {
	{ t = 0, pose = { Body = { 0, 0, 0 }, Head = { 0, 8, 0 }, Tail = { 0, 14, 0 }, WingL = { 0, 0, 12 }, WingR = { 0, 0, -12 }, ArmL = { 4, 0, 0 }, ArmR = { 4, 0, 0 } } },
	{ t = 0.6, pose = { Body = { -2, 0, 0 }, Head = { 4, 0, 0 }, Tail = { 0, 0, 0 }, WingL = { 0, 0, -10 }, WingR = { 0, 0, 10 }, ArmL = { 0, 0, 0 }, ArmR = { 0, 0, 0 } } },
	{ t = 1.2, pose = { Body = { 0, 0, 0 }, Head = { 0, -8, 0 }, Tail = { 0, -14, 0 }, WingL = { 0, 0, 12 }, WingR = { 0, 0, -12 }, ArmL = { 4, 0, 0 }, ArmR = { 4, 0, 0 } } },
	{ t = 1.8, pose = { Body = { -2, 0, 0 }, Head = { 4, 0, 0 }, Tail = { 0, 0, 0 }, WingL = { 0, 0, -10 }, WingR = { 0, 0, 10 }, ArmL = { 0, 0, 0 }, ArmR = { 0, 0, 0 } } },
	{ t = 2.4, pose = { Body = { 0, 0, 0 }, Head = { 0, 8, 0 }, Tail = { 0, 14, 0 }, WingL = { 0, 0, 12 }, WingR = { 0, 0, -12 }, ArmL = { 4, 0, 0 }, ArmR = { 4, 0, 0 } } },
} }
local function stride(s)
	return { LegL = { 38 * s, 0, 0 }, LegR = { -38 * s, 0, 0 }, LegFL = { 34 * s, 0, 0 }, LegBR = { 34 * s, 0, 0 }, LegFR = { -34 * s, 0, 0 }, LegBL = { -34 * s, 0, 0 },
		ArmL = { -28 * s, 0, 0 }, ArmR = { 28 * s, 0, 0 }, Body = { 0, 4 * s, 3 * s }, Head = { 0, -5 * s, 0 }, Tail = { 0, 22 * s, 0 },
		WingL = { 0, 0, 38 * s }, WingR = { 0, 0, -38 * s } }
end
local PASS = { Body = { -3, 0, 0 }, Head = { 3, 0, 0 }, WingL = { 0, 0, -30 }, WingR = { 0, 0, 30 } }
C.Mon_Walk = { rig = "Mon", loop = true, priority = "Movement", length = 0.6, keys = {
	{ t = 0, pose = stride(1) }, { t = 0.15, pose = PASS }, { t = 0.3, pose = stride(-1) }, { t = 0.45, pose = PASS }, { t = 0.6, pose = stride(1) },
} }
-- 0.1.327 (owner: backing off read as walking in circles): a wary backpedal played instead of Mon_Walk while the
-- monster backs away facing the player (MobBrain face lock): body leans back, head stays on the foe, arms / wings
-- up on guard, short quick steps with the feet reaching BACK first (stride reversed), tail low for balance.
-- +X on Body tips the front up (leans back), like Mon_SerpentBite's Head.
local function backStride(s)
	return { LegL = { -24 * s, 0, 0 }, LegR = { 24 * s, 0, 0 }, LegFL = { -20 * s, 0, 0 }, LegBR = { -20 * s, 0, 0 }, LegFR = { 20 * s, 0, 0 }, LegBL = { 20 * s, 0, 0 },
		ArmL = { 34, 0, -6 }, ArmR = { 34, 0, 6 }, Body = { 7, 3 * s, 2 * s }, Head = { -9, -3 * s, 0 }, Tail = { -6, 12 * s, 0 },
		WingL = { 0, 0, 20 }, WingR = { 0, 0, -20 } }
end
local BACK_PASS = { LegL = { 6, 0, 0 }, LegR = { 6, 0, 0 }, LegFL = { 5, 0, 0 }, LegFR = { 5, 0, 0 }, LegBL = { 5, 0, 0 }, LegBR = { 5, 0, 0 },
	ArmL = { 40, 0, -6 }, ArmR = { 40, 0, 6 }, Body = { 10, 0, 0 }, Head = { -12, 0, 0 }, Tail = { -8, 0, 0 },
	WingL = { 0, 0, 8 }, WingR = { 0, 0, -8 } }
C.Mon_StepBack = { rig = "Mon", loop = true, priority = "Movement", length = 0.5, keys = {
	{ t = 0, pose = backStride(1) }, { t = 0.125, pose = BACK_PASS }, { t = 0.25, pose = backStride(-1) }, { t = 0.375, pose = BACK_PASS }, { t = 0.5, pose = backStride(1) },
} }
C.Mon_Attack = { rig = "Mon", priority = "Action", strike = 0.24, keys = {
	{ t = 0 },
	{ t = 0.14, pose = { ArmR = { 150, 0, 0 }, ArmL = { 90, 0, 0 }, Body = { 10, 0, 0 }, Head = { 14, 0, 0 }, LegFL = { -35, 0, 0 }, LegFR = { -35, 0, 0 }, Tail = { 0, 35, 0 }, WingL = { 0, 0, 45 }, WingR = { 0, 0, -45 } } },
	{ t = 0.24, pose = { ArmR = { 55, 0, 0 }, ArmL = { 35, 0, 0 }, Body = { -16, 0, 0 }, Head = { -24, 0, 0 }, LegFL = { 40, 0, 0 }, LegFR = { 40, 0, 0 }, Tail = { 0, -30, 0 }, WingL = { 0, 0, -40 }, WingR = { 0, 0, 40 } } },
	{ t = 0.52 },
} }
-- Bay Serpent (v0.22.5; parts Head + Jaw, Jaw hinged at its back): rear back with the jaw gaping, then snap / spit.
-- +X tips the front up (rear back), -X snaps it down; the jaw opens with -X.
C.Mon_SerpentBite = { rig = "Mon", priority = "Action", strike = 0.25, keys = {
	{ t = 0 },
	{ t = 0.18, pose = { Head = { 16, 0, 0 }, Jaw = { -38, 0, 0 } } },
	{ t = 0.25, pose = { Head = { -14, 0, 0 }, Jaw = { -42, 0, 0 } } },
	{ t = 0.36, pose = { Head = { -10, 0, 0 }, Jaw = { 0, 0, 0 } } },
	{ t = 0.75 },
} }
C.Mon_SerpentSpit = { rig = "Mon", priority = "Action", strike = 0.5, keys = {
	{ t = 0 },
	{ t = 0.4, pose = { Head = { 22, 0, 0 }, Jaw = { -20, 0, 0 } } },
	{ t = 0.5, pose = { Head = { -8, 0, 0 }, Jaw = { -40, 0, 0 } } },
	{ t = 0.95, pose = { Head = { -6, 0, 0 }, Jaw = { -36, 0, 0 } } },
	{ t = 1.2 },
} }
-- 0.1.61: a bigger monster flinch (recoil, then a forward lurch before it settles); re-uploaded in 0.1.108
C.Mon_Hit = { rig = "Mon", priority = "Action2", keys = {
	{ t = 0 },
	{ t = 0.06, pose = { Body = { 22, 6, 0 }, Head = { 30, -8, 0 }, ArmL = { -38, 0, -10 }, ArmR = { -38, 0, 10 }, Tail = { 0, 28, 0 }, LegL = { -10, 0, 0 }, LegR = { -10, 0, 0 } } },
	{ t = 0.17, pose = { Body = { -8, -2, 0 }, Head = { -12, 4, 0 }, ArmL = { 14, 0, 0 }, ArmR = { 14, 0, 0 }, Tail = { 0, -12, 0 } } },
	{ t = 0.4 },
} }

-- ===== Cursed Fruit: Bounce Bounce (v0.25.66, docs/Plan-Fruits-v2.md) =====
-- Skills name these with `anim`; `chargeAnim` loops while a charge skill's key is held (Controllers/Combat startAim).
-- The stretching arms themselves are FX (Controllers/FruitFX): the real forearm + hand hide while the rubber arm is out.
local WIND_R = { -- right arm flung far back, left arm points at the target, weight on the back leg
	RightUpperArm = { -78, 0, 22 }, RightLowerArm = { 12, 0, 0 }, LeftUpperArm = { 75, 0, -8 }, LeftLowerArm = { 12, 0, 0 },
	UpperTorso = { -6, -42, 0 }, Head = { 0, 34, 0 }, LowerTorso = { 0, -14, 0, 0, -0.3, 0.15 },
	RightUpperLeg = { -12, 0, 6 }, RightLowerLeg = { -28, 0, 0 }, LeftUpperLeg = { 30, 0, -4 }, LeftLowerLeg = { -32, 0, 0 },
}
local PISTOL = { -- straight right punch, shoulder thrown into it
	RightUpperArm = { 90, 0, 2 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { 28, 0, -28 }, LeftLowerArm = { 95, 0, 0 },
	UpperTorso = { -12, 40, 0 }, Head = { 0, -26, 0 }, LowerTorso = { 0, 14, 0, 0, -0.25, -0.25 },
	RightUpperLeg = { -18, 0, 4 }, RightLowerLeg = { -12, 0, 0 }, LeftUpperLeg = { 34, 0, -4 }, LeftLowerLeg = { -30, 0, 0 },
}
C.Bounce_Wind = { rig = "R15", loop = true, priority = "Action", length = 0.3, keys = {
	{ t = 0, pose = WIND_R },
	{ t = 0.15, pose = with(WIND_R, { RightUpperArm = { -86, 0, 26 }, UpperTorso = { -6, -46, 0 } }) },
	{ t = 0.3, pose = WIND_R },
} }
C.Bounce_Pistol = { rig = "R15", priority = "Action", strike = 0.08, keys = {
	{ t = 0, pose = WIND_R },
	{ t = 0.08, pose = PISTOL },
	{ t = 0.42, pose = with(PISTOL, { UpperTorso = { -10, 34, 0 } }) },
	{ t = 0.62 },
} }
-- Bounce Gatling: both fists pumping in turn (8 punches in 0.56 s), low wide stance
local GAT_LEGS = { LowerTorso = { 0, 0, 0, 0, -0.35, 0 }, RightUpperLeg = { -8, 0, 10 }, RightLowerLeg = { -22, 0, 0 }, LeftUpperLeg = { 26, 0, -10 }, LeftLowerLeg = { -30, 0, 0 } }
local GAT_R = with(GAT_LEGS, { RightUpperArm = { 90, 0, 4 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { 40, 0, -18 }, LeftLowerArm = { 115, 0, 0 }, UpperTorso = { -12, 24, 0 }, Head = { 0, -18, 0 } })
local GAT_L = with(GAT_LEGS, { LeftUpperArm = { 90, 0, -4 }, LeftLowerArm = { 0, 0, 0 }, RightUpperArm = { 40, 0, 18 }, RightLowerArm = { 115, 0, 0 }, UpperTorso = { -12, -24, 0 }, Head = { 0, 18, 0 } })
do
	local keys = { { t = 0, pose = with(GAT_LEGS, GUARD) } }
	for i = 1, 8 do
		table.insert(keys, { t = 0.07 * i - 0.03, pose = i % 2 == 1 and GAT_R or GAT_L })
	end
	table.insert(keys, { t = 0.78 })
	C.Bounce_Gatling = { rig = "R15", priority = "Action", strike = 0.04, keys = keys }
end
-- Recoil Cannon: both arms stretched far back (crouched like a drawn slingshot), then a two-palm shove
local WIND_BOTH = {
	RightUpperArm = { -72, 0, 26 }, LeftUpperArm = { -72, 0, -26 }, RightLowerArm = { 15, 0, 0 }, LeftLowerArm = { 15, 0, 0 },
	UpperTorso = { -20, 0, 0 }, Head = { 18, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.55, 0.2 },
	RightUpperLeg = { 34, 0, 6 }, RightLowerLeg = { -55, 0, 0 }, LeftUpperLeg = { -14, 0, -6 }, LeftLowerLeg = { -30, 0, 0 },
}
local CANNON = {
	RightUpperArm = { 88, 0, -8 }, LeftUpperArm = { 88, 0, 8 }, RightLowerArm = { 0, 0, 0 }, LeftLowerArm = { 0, 0, 0 },
	RightHand = { -70, 0, 0 }, LeftHand = { -70, 0, 0 },
	UpperTorso = { -16, 0, 0 }, Head = { 10, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.35, -0.45 },
	RightUpperLeg = { 36, 0, 4 }, RightLowerLeg = { -40, 0, 0 }, LeftUpperLeg = { -26, 0, -4 }, LeftLowerLeg = { -10, 0, 0 },
}
C.Bounce_WindBoth = { rig = "R15", loop = true, priority = "Action", length = 0.3, keys = {
	{ t = 0, pose = WIND_BOTH },
	{ t = 0.15, pose = with(WIND_BOTH, { RightUpperArm = { -80, 0, 30 }, LeftUpperArm = { -80, 0, -30 } }) },
	{ t = 0.3, pose = WIND_BOTH },
} }
C.Bounce_Cannon = { rig = "R15", priority = "Action", strike = 0.1, keys = {
	{ t = 0, pose = WIND_BOTH },
	{ t = 0.1, pose = CANNON },
	{ t = 0.48, pose = with(CANNON, { UpperTorso = { -12, 0, 0 } }) },
	{ t = 0.72 },
} }
-- Balloon Body: a huge breath in (lean back, arms out), then puffed up with the arms held wide
local PUFFED = { RightUpperArm = { 8, 0, 70 }, LeftUpperArm = { 8, 0, -70 }, RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 20, 0, 0 },
	UpperTorso = { 6, 0, 0 }, Head = { 8, 0, 0 }, RightUpperLeg = { 0, 0, 14 }, LeftUpperLeg = { 0, 0, -14 } }
C.Bounce_Balloon = { rig = "R15", priority = "Action", strike = 0.45, trail = false, keys = {
	{ t = 0 },
	{ t = 0.28, pose = { UpperTorso = { 22, 0, 0 }, Head = { 26, 0, 0 }, RightUpperArm = { -10, 0, 38 }, LeftUpperArm = { -10, 0, -38 },
		RightLowerArm = { 30, 0, 0 }, LeftLowerArm = { 30, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.1, 0 } } },
	{ t = 0.45, pose = PUFFED },
	{ t = 0.75, pose = PUFFED },
	{ t = 0.95 },
} }
-- Pump Up: a low crouch, fists at the hips pumping twice, then a flex as the steam bursts out
local PUMP = with(CROUCH, { RightUpperArm = { -18, 0, 28 }, LeftUpperArm = { -18, 0, -28 }, RightLowerArm = { 95, 0, 0 }, LeftLowerArm = { 95, 0, 0 },
	UpperTorso = { -22, 0, 0 }, Head = { 18, 0, 0 } })
local PUMP_DEEP = with(PUMP, { LowerTorso = { 0, 0, 0, 0, -0.6, 0 }, RightUpperLeg = { 40, 0, 8 }, LeftUpperLeg = { 40, 0, -8 }, RightLowerLeg = { -60, 0, 0 }, LeftLowerLeg = { -60, 0, 0 }, UpperTorso = { -30, 0, 0 } })
C.Bounce_PumpUp = { rig = "R15", priority = "Action", strike = 0.48, trail = false, keys = {
	{ t = 0 },
	{ t = 0.12, pose = PUMP }, { t = 0.24, pose = PUMP_DEEP }, { t = 0.36, pose = PUMP }, { t = 0.48, pose = PUMP_DEEP },
	{ t = 0.62, pose = { RightUpperArm = { 0, 0, 88 }, LeftUpperArm = { 0, 0, -88 }, RightLowerArm = { 0, 0, 100 }, LeftLowerArm = { 0, 0, -100 },
		UpperTorso = { 10, 0, 0 }, Head = { 12, 0, 0 }, RightUpperLeg = { 0, 0, 12 }, LeftUpperLeg = { 0, 0, -12 } } },
	{ t = 0.9, pose = { RightUpperArm = { 0, 0, 85 }, LeftUpperArm = { 0, 0, -85 }, RightLowerArm = { 0, 0, 95 }, LeftLowerArm = { 0, 0, -95 }, UpperTorso = { 8, 0, 0 } } },
	{ t = 1.1 },
} }
-- 0.1.244 Gear 3 (Fruits v3 F6): thumb to the mouth and BLOW (two puffs, the head rocks), the arm swings up high, then
-- a deep-crouch slam of the giant fist into the ground (strike = the slam: FruitFX shockwave rings)
local G3_BLOW = { RightUpperArm = { 62, 0, -24 }, RightLowerArm = { 128, 0, 0 }, UpperTorso = { -6, 0, 0 }, Head = { -4, 0, 0 },
	LeftUpperArm = { -8, 0, -10 } }
local G3_RAISE = { RightUpperArm = { 165, 0, 10 }, RightLowerArm = { 12, 0, 0 }, UpperTorso = { 14, 0, 0 }, Head = { 10, 0, 0 },
	LeftUpperArm = { 20, 0, -30 }, LeftLowerArm = { 40, 0, 0 } }
local G3_SLAM = { LowerTorso = { 0, 0, 0, 0, -0.9, 0 }, UpperTorso = { -35, 0, 0 }, Head = { 22, 0, 0 },
	RightUpperArm = { 62, 0, 4 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { -30, 0, -14 }, LeftLowerArm = { 20, 0, 0 },
	RightUpperLeg = { 55, 0, 8 }, RightLowerLeg = { -75, 0, 0 }, LeftUpperLeg = { 35, 0, -8 }, LeftLowerLeg = { -60, 0, 0 } }
C.Bounce_Gear3 = { rig = "R15", priority = "Action", strike = 0.82, trail = false, keys = {
	{ t = 0 },
	{ t = 0.15, pose = G3_BLOW }, { t = 0.3, pose = with(G3_BLOW, { Head = { -12, 0, 0 }, UpperTorso = { -10, 0, 0 } }) },
	{ t = 0.45, pose = G3_BLOW },
	{ t = 0.62, pose = G3_RAISE },
	{ t = 0.82, pose = G3_SLAM }, { t = 1.05, pose = G3_SLAM },
	{ t = 1.35 },
} }
-- ===== 0.1.366 Bounce v2 (owner 11 Dec 2026). The stretch / inflation itself is LimbRig on the real limbs (FruitFX). =====
-- Gear 2: the 0.4 s blood pump (crouch, two pumps of the fists), then the flex as the skin flushes pink and steams
local G2_FLEX = { RightUpperArm = { 0, 0, 88 }, LeftUpperArm = { 0, 0, -88 }, RightLowerArm = { 0, 0, 100 }, LeftLowerArm = { 0, 0, -100 },
	UpperTorso = { 10, 0, 0 }, Head = { 12, 0, 0 }, RightUpperLeg = { 0, 0, 12 }, LeftUpperLeg = { 0, 0, -12 } }
C.Bounce_Gear2 = { rig = "R15", priority = "Action", strike = 0.4, trail = false, keys = {
	{ t = 0 },
	{ t = 0.1, pose = PUMP }, { t = 0.2, pose = PUMP_DEEP }, { t = 0.3, pose = PUMP }, { t = 0.36, pose = PUMP_DEEP },
	{ t = 0.4, pose = G2_FLEX }, { t = 0.65, pose = with(G2_FLEX, { UpperTorso = { 6, 0, 0 } }) },
	{ t = 0.9 },
} }
-- Gear 3 (inflate): thumb to the mouth, two big blows, then puffed out with the arms held wide (strike = the torso
-- swells, EasingStyle.Back in FruitFX)
C.Bounce_Inflate = { rig = "R15", priority = "Action", strike = 0.45, trail = false, keys = {
	{ t = 0 },
	{ t = 0.15, pose = G3_BLOW }, { t = 0.3, pose = with(G3_BLOW, { Head = { -12, 0, 0 }, UpperTorso = { -10, 0, 0 } }) },
	{ t = 0.45, pose = PUFFED }, { t = 0.8, pose = PUFFED },
	{ t = 1.05 },
} }
-- Bounce Axe: the right leg swings straight up into the sky (LimbRig stretches the shin up high), a beat at the top,
-- then slammed down in front (strike = the slam: the long narrow line box)
local AXE_UP = { RightUpperLeg = { 168, 0, 4 }, RightLowerLeg = { 0, 0, 0 }, RightFoot = { 20, 0, 0 },
	LeftUpperLeg = { -6, 0, -4 }, LeftLowerLeg = { -14, 0, 0 }, LowerTorso = { 12, 0, 0, 0, -0.15, 0.2 }, UpperTorso = { 10, 0, 0 }, Head = { -8, 0, 0 },
	RightUpperArm = { 20, 0, 40 }, LeftUpperArm = { 20, 0, -40 }, RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 20, 0, 0 } }
local AXE_DOWN = { RightUpperLeg = { 84, 0, 2 }, RightLowerLeg = { 0, 0, 0 }, RightFoot = { -30, 0, 0 },
	LeftUpperLeg = { -22, 0, -4 }, LeftLowerLeg = { -42, 0, 0 }, LowerTorso = { -14, 0, 0, 0, -0.6, -0.2 }, UpperTorso = { -22, 0, 0 }, Head = { 16, 0, 0 },
	RightUpperArm = { -30, 0, 30 }, LeftUpperArm = { -30, 0, -30 }, RightLowerArm = { 10, 0, 0 }, LeftLowerArm = { 10, 0, 0 } }
C.Bounce_Axe = { rig = "R15", priority = "Action", strike = 0.62, trail = false, keys = {
	{ t = 0 },
	{ t = 0.3, pose = AXE_UP }, { t = 0.5, pose = with(AXE_UP, { RightUpperLeg = { 176, 0, 4 }, LowerTorso = { 16, 0, 0, 0, -0.15, 0.25 } }) },
	{ t = 0.62, pose = AXE_DOWN }, { t = 0.95, pose = AXE_DOWN },
	{ t = 1.2 },
} }
-- Gear 3 giant punch (Pistol / Rifle): thumb blow, the arm swings up high while the fist swells (the 0.5 s inflation
-- phase), then the giant straight punch (strike)
local GP_RAISE = { RightUpperArm = { 160, 0, 18 }, RightLowerArm = { 20, 0, 0 }, UpperTorso = { 14, -22, 0 }, Head = { 8, 10, 0 },
	LeftUpperArm = { 40, 0, -40 }, LeftLowerArm = { 30, 0, 0 }, LowerTorso = { 0, -10, 0, 0, -0.2, 0.2 },
	RightUpperLeg = { -14, 0, 6 }, RightLowerLeg = { -24, 0, 0 }, LeftUpperLeg = { 28, 0, -4 }, LeftLowerLeg = { -28, 0, 0 } }
C.Bounce_GiantPunch = { rig = "R15", priority = "Action", strike = 0.62, keys = {
	{ t = 0 },
	{ t = 0.12, pose = G3_BLOW }, { t = 0.24, pose = with(G3_BLOW, { Head = { -12, 0, 0 } }) },
	{ t = 0.42, pose = GP_RAISE }, { t = 0.54, pose = with(GP_RAISE, { RightUpperArm = { 172, 0, 22 }, UpperTorso = { 18, -26, 0 } }) },
	{ t = 0.62, pose = with(PISTOL, { UpperTorso = { -18, 40, 0 } }) }, { t = 0.95, pose = PISTOL },
	{ t = 1.25 },
} }
-- Gear 3 giant Bazooka: a blow, both arms swing up and back while the palms swell, then the giant double palm strike
local GC_RAISE = { RightUpperArm = { 150, 0, 30 }, LeftUpperArm = { 150, 0, -30 }, RightLowerArm = { 25, 0, 0 }, LeftLowerArm = { 25, 0, 0 },
	UpperTorso = { 16, 0, 0 }, Head = { 8, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.3, 0.2 } }
C.Bounce_GiantCannon = { rig = "R15", priority = "Action", strike = 0.62, keys = {
	{ t = 0 },
	{ t = 0.12, pose = G3_BLOW }, { t = 0.24, pose = with(G3_BLOW, { Head = { -12, 0, 0 } }) },
	{ t = 0.42, pose = GC_RAISE }, { t = 0.54, pose = with(GC_RAISE, { RightUpperArm = { 160, 0, 34 }, LeftUpperArm = { 160, 0, -34 } }) },
	{ t = 0.62, pose = CANNON }, { t = 1.0, pose = CANNON },
	{ t = 1.3 },
} }
-- 0.1.248 Fruits v3 F7 Fruit_Eat (owner: "bite -> bitter face -> throw up"): the fruit (Controllers/FruitEat welds it to
-- the right hand) comes up to the mouth, a big bite torn off, chewing, a shudder with the head turned away, then doubled
-- over with a hand on the stomach and throwing up (strike = the retch, the vomit voxels), then wiping the mouth.
-- Faces (Shared/Modules/Faces) plays Bite / Chew / Bitter / Gag / Vomit / Queasy in step with it.
local EAT_BITE = { RightUpperArm = { 62, 0, -24 }, RightLowerArm = { 128, 0, 0 }, Head = { -8, 0, 0 }, UpperTorso = { -6, 0, 0 } }
local EAT_CHEW = { RightUpperArm = { 30, 0, -12 }, RightLowerArm = { 85, 0, 0 }, Head = { -3, 0, 0 } }
local EAT_BITTER = { UpperTorso = { 4, 0, 0 }, Head = { -6, 28, 8 }, RightUpperArm = { 20, 0, -34 }, RightLowerArm = { 40, 0, 0 },
	LeftUpperArm = { 10, 0, -20 }, LeftLowerArm = { 20, 0, 0 } }
local EAT_GAG = { LowerTorso = { 0, 0, 0, 0, -0.35, 0 }, UpperTorso = { -26, 0, 0 }, Head = { -12, 0, 0 },
	LeftUpperArm = { 45, 0, 8 }, LeftLowerArm = { 95, 0, 0 }, RightUpperArm = { -10, 0, -14 }, RightLowerArm = { 20, 0, 0 },
	RightUpperLeg = { 25, 0, 4 }, RightLowerLeg = { -35, 0, 0 }, LeftUpperLeg = { 25, 0, -4 }, LeftLowerLeg = { -35, 0, 0 } }
local EAT_RETCH = { LowerTorso = { 0, 0, 0, 0, -0.55, 0 }, UpperTorso = { -42, 0, 0 }, Head = { -22, 0, 0 },
	LeftUpperArm = { 55, 0, 10 }, LeftLowerArm = { 100, 0, 0 }, RightUpperArm = { -20, 0, -16 }, RightLowerArm = { 25, 0, 0 },
	RightUpperLeg = { 35, 0, 4 }, RightLowerLeg = { -50, 0, 0 }, LeftUpperLeg = { 35, 0, -4 }, LeftLowerLeg = { -50, 0, 0 } }
C.Fruit_Eat = { rig = "R15", priority = "Action", strike = 2.2, trail = false, keys = {
	{ t = 0 },
	{ t = 0.3, pose = { RightUpperArm = { 45, 0, -18 }, RightLowerArm = { 95, 0, 0 }, Head = { -4, 0, 0 } } },
	{ t = 0.55, pose = EAT_BITE },
	{ t = 0.7, pose = { RightUpperArm = { 55, 0, -20 }, RightLowerArm = { 112, 0, 0 }, Head = { 6, 0, 0 }, UpperTorso = { -2, 0, 0 } } },
	{ t = 0.85, pose = EAT_CHEW },
	{ t = 1.0, pose = with(EAT_CHEW, { Head = { 2, 0, 0 } }) },
	{ t = 1.15, pose = EAT_CHEW },
	{ t = 1.3, pose = with(EAT_CHEW, { Head = { 2, 0, 0 } }) },
	{ t = 1.55, pose = EAT_BITTER },
	{ t = 1.7, pose = with(EAT_BITTER, { Head = { -6, -14, -6 } }) },
	{ t = 1.82, pose = with(EAT_BITTER, { Head = { -6, 22, 6 } }) },
	{ t = 1.95, pose = EAT_GAG },
	{ t = 2.2, pose = EAT_RETCH },
	{ t = 2.45, pose = with(EAT_RETCH, { Head = { -26, 0, 0 } }) },
	{ t = 2.7, pose = { UpperTorso = { -10, 0, 0 }, RightUpperArm = { 70, 0, -30 }, RightLowerArm = { 120, 0, 0 }, Head = { 2, 8, 0 } } },
	{ t = 2.95 },
} }
-- 0.1.407 eating food (owner: "หยิบเนื้อขึ้นมากินตามขนาดของเนื้อที่กิน"): the item's own voxel model sits in the right
-- fist (ItemModels.BuildHeld, InventoryService eatScene) and these clips raise it, bite (the bitten blocks vanish on
-- `bites`), pull it away to chew and lower it. Upper body only: you can walk while you eat. S = a snack (2 bites),
-- M = a big shank / a bowl (3 bites), L = a feast-size bone-in meat held up with both hands (3 big tearing bites).
-- `bites` = when the teeth close (blocks go, crumbs + crunch); the clip length is the last key.
local FOOD_LIFT = { RightUpperArm = { 48, 0, -16 }, RightLowerArm = { 96, 0, 0 }, Head = { -4, 0, 0 } }
local FOOD_BITE = { RightUpperArm = { 58, 0, -26 }, RightLowerArm = { 122, 0, 0 }, Head = { -10, 0, 0 }, UpperTorso = { -5, 0, 0 } }
local FOOD_CHEW = { RightUpperArm = { 34, 0, -14 }, RightLowerArm = { 92, 0, 0 }, Head = { -2, 0, 0 } }
C.Food_Eat_S = { rig = "R15", priority = "Action", strike = 0.4, trail = false, bites = { 0.4, 0.82 }, keys = {
	{ t = 0 },
	{ t = 0.22, pose = FOOD_LIFT },
	{ t = 0.4, pose = FOOD_BITE },
	{ t = 0.54, pose = with(FOOD_CHEW, { Head = { 4, 0, 0 } }) },
	{ t = 0.68, pose = FOOD_LIFT },
	{ t = 0.82, pose = FOOD_BITE },
	{ t = 0.96, pose = with(FOOD_CHEW, { Head = { 4, 0, 0 } }) },
	{ t = 1.1, pose = with(FOOD_CHEW, { Head = { -3, 0, 0 } }) },
	{ t = 1.24, pose = with(FOOD_CHEW, { Head = { 3, 0, 0 } }) },
	{ t = 1.45 },
} }
C.Food_Eat_M = { rig = "R15", priority = "Action", strike = 0.42, trail = false, bites = { 0.42, 0.86, 1.3 }, keys = {
	{ t = 0 },
	{ t = 0.24, pose = FOOD_LIFT },
	{ t = 0.42, pose = FOOD_BITE },
	{ t = 0.58, pose = with(FOOD_CHEW, { Head = { 5, 0, 0 } }) },
	{ t = 0.72, pose = FOOD_LIFT },
	{ t = 0.86, pose = with(FOOD_BITE, { Head = { -12, 6, 0 } }) },
	{ t = 1.02, pose = with(FOOD_CHEW, { Head = { 5, 0, 0 } }) },
	{ t = 1.16, pose = FOOD_LIFT },
	{ t = 1.3, pose = with(FOOD_BITE, { Head = { -12, -6, 0 } }) },
	{ t = 1.46, pose = with(FOOD_CHEW, { Head = { 4, 0, 0 } }) },
	{ t = 1.62, pose = with(FOOD_CHEW, { Head = { -3, 0, 0 } }) },
	{ t = 1.85 },
} }
-- feast size: the left hand comes up under the meat, the head tears sideways on each bite
local FEAST_LIFT = { RightUpperArm = { 52, 0, -10 }, RightLowerArm = { 88, 0, 0 }, LeftUpperArm = { 40, 0, 20 }, LeftLowerArm = { 80, 0, 0 }, Head = { -2, 0, 0 } }
local FEAST_BITE = { RightUpperArm = { 60, 0, -20 }, RightLowerArm = { 108, 0, 0 }, LeftUpperArm = { 48, 0, 26 }, LeftLowerArm = { 92, 0, 0 },
	Head = { -8, 0, 0 }, UpperTorso = { -6, 0, 0 } }
local FEAST_TEAR = { RightUpperArm = { 44, 0, -12 }, RightLowerArm = { 90, 0, 0 }, LeftUpperArm = { 36, 0, 20 }, LeftLowerArm = { 78, 0, 0 },
	Head = { 6, -18, -6 }, UpperTorso = { 2, -6, 0 } }
C.Food_Eat_L = { rig = "R15", priority = "Action", strike = 0.5, trail = false, bites = { 0.5, 1.08, 1.66 }, keys = {
	{ t = 0 },
	{ t = 0.3, pose = FEAST_LIFT },
	{ t = 0.5, pose = FEAST_BITE },
	{ t = 0.68, pose = FEAST_TEAR },
	{ t = 0.86, pose = FEAST_LIFT },
	{ t = 1.08, pose = FEAST_BITE },
	{ t = 1.26, pose = with(FEAST_TEAR, { Head = { 6, 18, 6 }, UpperTorso = { 2, 6, 0 } }) },
	{ t = 1.44, pose = FEAST_LIFT },
	{ t = 1.66, pose = FEAST_BITE },
	{ t = 1.84, pose = FEAST_TEAR },
	{ t = 2.02, pose = with(FEAST_LIFT, { Head = { 4, 0, 0 } }) },
	{ t = 2.3 },
} }
-- Slingshot Launch: braced and leaning back while both arms hold the far point, then flying arms-first after them
C.Bounce_SlingGrab = { rig = "R15", loop = true, priority = "Action", length = 0.4, keys = {
	{ t = 0, pose = { RightUpperArm = { 98, 0, -6 }, LeftUpperArm = { 98, 0, 6 }, UpperTorso = { 16, 0, 0 }, Head = { -10, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.45, 0.35 }, RightUpperLeg = { 30, 0, 4 }, RightLowerLeg = { -55, 0, 0 }, LeftUpperLeg = { -10, 0, -4 }, LeftLowerLeg = { -25, 0, 0 } } },
	{ t = 0.2, pose = { RightUpperArm = { 100, 0, -6 }, LeftUpperArm = { 100, 0, 6 }, UpperTorso = { 20, 0, 0 }, Head = { -12, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.5, 0.4 }, RightUpperLeg = { 32, 0, 4 }, RightLowerLeg = { -58, 0, 0 }, LeftUpperLeg = { -12, 0, -4 }, LeftLowerLeg = { -25, 0, 0 } } },
	{ t = 0.4, pose = { RightUpperArm = { 98, 0, -6 }, LeftUpperArm = { 98, 0, 6 }, UpperTorso = { 16, 0, 0 }, Head = { -10, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.45, 0.35 }, RightUpperLeg = { 30, 0, 4 }, RightLowerLeg = { -55, 0, 0 }, LeftUpperLeg = { -10, 0, -4 }, LeftLowerLeg = { -25, 0, 0 } } },
} }
local SLING_FLY = { LowerTorso = { -70, 0, 0 }, RightUpperArm = { 165, 0, 6 }, LeftUpperArm = { 165, 0, -6 }, Head = { 40, 0, 0 },
	RightUpperLeg = { -12, 0, 4 }, LeftUpperLeg = { -22, 0, -4 }, LeftLowerLeg = { -35, 0, 0 }, RightLowerLeg = { -10, 0, 0 } }
C.Bounce_SlingFly = { rig = "R15", loop = true, priority = "Action", length = 0.4, keys = {
	{ t = 0, pose = SLING_FLY },
	{ t = 0.2, pose = with(SLING_FLY, { RightUpperLeg = { -20, 0, 4 }, LeftUpperLeg = { -14, 0, -4 }, LeftLowerLeg = { -20, 0, 0 }, RightLowerLeg = { -30, 0, 0 } }) },
	{ t = 0.4, pose = SLING_FLY },
} }

-- 0.1.212 Bounce Rocket (owner's pose reference: a low prone dash, arms swept back). WIND = sunk into a deep crouch,
-- leaning forward, both arms stretched back past the hips, head up toward where you will fly; a small strain loop.
-- FLY = flat out like a dart (the whole body pitched forward through the root), arms trailing back along the sides,
-- legs straight behind, head up looking ahead.
local ROCKET_WIND = { LowerTorso = { -32, 0, 0, 0, -1.0, 0 }, UpperTorso = { -14, 0, 0 }, Head = { 38, 0, 0 },
	RightUpperArm = { -58, 0, 18 }, LeftUpperArm = { -58, 0, -18 }, RightLowerArm = { 8, 0, 0 }, LeftLowerArm = { 8, 0, 0 },
	RightUpperLeg = { 88, 0, 6 }, RightLowerLeg = { -100, 0, 0 }, LeftUpperLeg = { 52, 0, -6 }, LeftLowerLeg = { -82, 0, 0 } }
C.Bounce_RocketWind = { rig = "R15", loop = true, priority = "Action", length = 0.36, keys = {
	{ t = 0, pose = ROCKET_WIND },
	{ t = 0.18, pose = with(ROCKET_WIND, { RightUpperArm = { -64, 0, 20 }, LeftUpperArm = { -64, 0, -20 }, UpperTorso = { -17, 0, 0 } }) },
	{ t = 0.36, pose = ROCKET_WIND },
} }
local ROCKET_FLY = { LowerTorso = { -82, 0, 0 }, UpperTorso = { -4, 0, 0 }, Head = { 62, 0, 0 },
	RightUpperArm = { -28, 0, 14 }, LeftUpperArm = { -28, 0, -14 }, RightLowerArm = { 6, 0, 0 }, LeftLowerArm = { 6, 0, 0 },
	RightUpperLeg = { -6, 0, 4 }, LeftUpperLeg = { -12, 0, -4 }, RightLowerLeg = { -8, 0, 0 }, LeftLowerLeg = { -18, 0, 0 } }
C.Bounce_RocketFly = { rig = "R15", loop = true, priority = "Action", length = 0.3, keys = {
	{ t = 0, pose = ROCKET_FLY },
	{ t = 0.15, pose = with(ROCKET_FLY, { RightUpperArm = { -32, 0, 18 }, LeftUpperArm = { -32, 0, -18 }, RightUpperLeg = { -10, 0, 4 }, LeftUpperLeg = { -8, 0, -4 } }) },
	{ t = 0.3, pose = ROCKET_FLY },
} }

-- ===== Cursed Fruit: Blaze Blaze (v0.25.74, docs/Plan-Fruits-v2.md phase 3) =====
local BLAZE_WIND = with(WIND_R, { RightUpperArm = { -42, 0, 32 }, RightLowerArm = { 105, 0, 0 }, UpperTorso = { -12, -52, 0 }, Head = { 0, 40, 0 },
	LeftUpperArm = { 70, 0, -14 }, LeftLowerArm = { 25, 0, 0 }, LowerTorso = { 0, -16, 0, 0, -0.45, 0.15 } })
local BLAZE_PUNCH = with(PISTOL, { UpperTorso = { -16, 46, 0 }, LowerTorso = { 0, 18, 0, 0, -0.4, -0.45 }, RightUpperLeg = { -26, 0, 4 }, LeftUpperLeg = { 44, 0, -4 }, LeftLowerLeg = { -40, 0, 0 } })
C.Blaze_Wind = { rig = "R15", loop = true, priority = "Action", length = 0.3, keys = {
	{ t = 0, pose = BLAZE_WIND },
	{ t = 0.15, pose = with(BLAZE_WIND, { UpperTorso = { -12, -56, 0 }, RightUpperArm = { -46, 0, 34 } }) },
	{ t = 0.3, pose = BLAZE_WIND },
} }
C.Blaze_Fist = { rig = "R15", priority = "Action", strike = 0.08, keys = {
	{ t = 0, pose = BLAZE_WIND },
	{ t = 0.08, pose = BLAZE_PUNCH },
	{ t = 0.4, pose = with(BLAZE_PUNCH, { UpperTorso = { -12, 40, 0 } }) },
	{ t = 0.62 },
} }
-- Flame Twister: a crouch, then the right hand thrust up at the sky (the twister rises from the ground)
local SKY = { RightUpperArm = { 178, 0, 8 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { 25, 0, -55 }, LeftLowerArm = { 30, 0, 0 },
	UpperTorso = { 12, 0, 0 }, Head = { 24, 0, 0 }, RightUpperLeg = { 0, 0, 10 }, LeftUpperLeg = { 0, 0, -10 } }
-- 0.1.122: -20 -> 178 in one key turned the arm backwards (short-way blend): a pass key in front keeps it forward
C.Blaze_Twister = { rig = "R15", priority = "Action", strike = 0.3, preview = true, keys = {
	{ t = 0 },
	{ t = 0.16, ease = "Linear", pose = with(CROUCH, { RightUpperArm = { -20, 0, 20 }, LeftUpperArm = { -20, 0, -20 }, UpperTorso = { -18, 0, 0 } }) },
	{ t = 0.23, ease = "Linear", pose = { RightUpperArm = { 80, 0, 14 }, LeftUpperArm = { 2, 0, -38 }, LeftLowerArm = { 15, 0, 0 }, UpperTorso = { -3, 0, 0 }, Head = { 12, 0, 0 },
		RightUpperLeg = { 11, 0, 5 }, RightLowerLeg = { -15, 0, 0 }, LeftUpperLeg = { 11, 0, -5 }, LeftLowerLeg = { -15, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.17, 0 } } },
	{ t = 0.3, pose = SKY },
	{ t = 0.75, pose = with(SKY, { RightUpperArm = { 174, 0, 12 } }) },
	{ t = 0.95 },
} }
-- Emberflies: a finger pointed at the enemy (the sparks drift off it)
local POINT = { RightUpperArm = { 88, 0, -2 }, RightLowerArm = { 0, 0, 0 }, RightHand = { 0, 0, 0 }, LeftUpperArm = { -10, 0, -18 }, LeftLowerArm = { 30, 0, 0 },
	UpperTorso = { -4, 28, 0 }, Head = { 0, -22, 0 }, LowerTorso = { 0, 10, 0 } }
C.Blaze_Ember = { rig = "R15", priority = "Action", strike = 0.2, keys = {
	{ t = 0 },
	{ t = 0.12, pose = with(POINT, { RightUpperArm = { 70, 0, -2 } }) },
	{ t = 0.2, pose = POINT },
	{ t = 0.6, pose = POINT },
	{ t = 0.8 },
} }
-- Inferno: arms crossed in front, then flung wide as the sea of fire bursts out
local FLUNG = { RightUpperArm = { 30, 0, 115 }, LeftUpperArm = { 30, 0, -115 }, RightLowerArm = { 10, 0, 0 }, LeftLowerArm = { 10, 0, 0 },
	UpperTorso = { 16, 0, 0 }, Head = { 22, 0, 0 }, RightUpperLeg = { 0, 0, 16 }, LeftUpperLeg = { 0, 0, -16 }, LowerTorso = { 0, 0, 0, 0, -0.15, 0 } }
C.Blaze_Inferno = { rig = "R15", priority = "Action", strike = 0.35, keys = {
	{ t = 0 },
	{ t = 0.2, pose = with(CROUCH, { RightUpperArm = { 62, 0, -38 }, LeftUpperArm = { 62, 0, 38 }, RightLowerArm = { 95, 0, 0 }, LeftLowerArm = { 95, 0, 0 }, UpperTorso = { -22, 0, 0 } }) },
	{ t = 0.35, pose = FLUNG },
	{ t = 0.85, pose = FLUNG },
	{ t = 1.05 },
} }

-- ===== Cursed Fruit: Haze Haze (v0.25.76, phase 4). Smoke Fist reuses Blaze_Wind / Blaze_Fist =====
-- Smoke Grip: the arm shoots out at the target, then yanks back hard (the smoke arm drags the enemy in)
local REACH = { RightUpperArm = { 92, 0, -4 }, RightLowerArm = { 0, 0, 0 }, RightHand = { -20, 0, 0 }, LeftUpperArm = { 20, 0, -30 }, LeftLowerArm = { 60, 0, 0 },
	UpperTorso = { -14, 30, 0 }, Head = { 0, -24, 0 }, LowerTorso = { 0, 12, 0, 0, -0.2, -0.3 }, RightUpperLeg = { -14, 0, 0 }, LeftUpperLeg = { 30, 0, 0 }, LeftLowerLeg = { -30, 0, 0 } }
local YANK = { RightUpperArm = { 20, 0, 30 }, RightLowerArm = { 120, 0, 0 }, RightHand = { 40, 0, 0 }, LeftUpperArm = { 40, 0, -20 }, LeftLowerArm = { 70, 0, 0 },
	UpperTorso = { 10, -30, 0 }, Head = { 6, 20, 0 }, LowerTorso = { 0, -14, 0, 0, -0.3, 0.35 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -50, 0, 0 }, LeftUpperLeg = { -14, 0, 0 } }
C.Haze_Grip = { rig = "R15", priority = "Action", strike = 0.12, keys = {
	{ t = 0 },
	{ t = 0.12, pose = REACH },
	{ t = 0.34, pose = REACH },
	{ t = 0.46, pose = YANK },
	{ t = 0.7, pose = YANK },
	{ t = 0.9 },
} }
-- Smoke Screen: a wide sweep of both arms (the cloud rolls out)
C.Haze_Screen = { rig = "R15", priority = "Action", strike = 0.28, keys = {
	{ t = 0 },
	{ t = 0.14, pose = { RightUpperArm = { 60, 0, -50 }, LeftUpperArm = { 60, 0, 50 }, RightLowerArm = { 40, 0, 0 }, LeftLowerArm = { 40, 0, 0 }, UpperTorso = { -10, 0, 0 } } },
	{ t = 0.28, pose = { RightUpperArm = { 70, 0, 80 }, LeftUpperArm = { 70, 0, -80 }, RightLowerArm = { 0, 0, 0 }, LeftLowerArm = { 0, 0, 0 }, UpperTorso = { -6, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.25, 0 },
		RightUpperLeg = { 14, 0, 12 }, LeftUpperLeg = { 14, 0, -12 }, RightLowerLeg = { -22, 0, 0 }, LeftLowerLeg = { -22, 0, 0 } } },
	{ t = 0.6, pose = { RightUpperArm = { 60, 0, 85 }, LeftUpperArm = { 60, 0, -85 }, UpperTorso = { -4, 0, 0 } } },
	{ t = 0.8 },
} }
-- White Out: arms crossed tight, a spin as the body dissolves into the twister
C.Haze_Vanish = { rig = "R15", priority = "Action", strike = 0.25, keys = {
	{ t = 0 },
	{ t = 0.12, pose = with(CROUCH, { RightUpperArm = { 70, 0, -45 }, LeftUpperArm = { 70, 0, 45 }, RightLowerArm = { 110, 0, 0 }, LeftLowerArm = { 110, 0, 0 }, UpperTorso = { -20, 0, 0 } }) },
	{ t = 0.25, pose = { LowerTorso = { 0, -180, 0, 0, 0.3, 0 }, RightUpperArm = { 20, 0, 70 }, LeftUpperArm = { 20, 0, -70 }, Head = { 15, 0, 0 } } },
	{ t = 0.4, pose = { LowerTorso = { 0, -359, 0, 0, 0.3, 0 }, RightUpperArm = { 20, 0, 70 }, LeftUpperArm = { 20, 0, -70 } } },
	{ t = 0.6 },
} }

-- ===== v0.25.77 (owner): Navigator swings the baton TWO-HANDED like a club (not a sword): left hand on the shaft =====
-- 0.1.232 anime key poses: M1 swings are upper body only (Baton_StanceLegs holds the low cat stance), each with a
-- wind-up, a "fire" key (torso ahead of the arms), the strike and a follow-through; the wrist sets the staff's angle.
-- Slam4 (the finisher) leaps up on the toes and drops into a deep crouch with every leg named.
local TWO_UP = { RightUpperArm = { 150, 0, 30 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 140, 0, 35 }, LeftLowerArm = { 50, 0, 0 } }
C.Baton_Smash1 = { rig = "R15", priority = "Action", strike = 0.16, keys = { -- diagonal chop from over the right shoulder
	{ t = 0, pose = STAFF },
	{ t = 0.09, pose = with(TWO_UP, { UpperTorso = { 10, 42, 0 }, Head = { 0, -30, 0 }, RightHand = { 20, 0, 0 } }) },
	{ t = 0.125, pose = { RightUpperArm = { 130, 0, 10 }, RightLowerArm = { 26, 0, 0 }, RightHand = { 10, 0, 0 }, LeftUpperArm = { 124, 0, 30 }, LeftLowerArm = { 36, 0, 0 },
		UpperTorso = { -4, 0, 0 }, Head = { 4, 0, 0 } } },
	{ t = 0.16, pose = { RightUpperArm = { 55, 0, -20 }, RightLowerArm = { 10, 0, 0 }, RightHand = { -10, 0, 0 }, LeftUpperArm = { 60, 0, 32 }, LeftLowerArm = { 25, 0, 0 },
		UpperTorso = { -24, -44, 0 }, Head = { 14, 30, 0 } } },
	{ t = 0.22, pose = { RightUpperArm = { 30, 0, -34 }, RightLowerArm = { 14, 0, 0 }, RightHand = { -24, 0, 0 }, LeftUpperArm = { 40, 0, 26 }, LeftLowerArm = { 30, 0, 0 },
		UpperTorso = { -28, -54, 0 }, Head = { 16, 36, 0 } } },
	{ t = 0.4, pose = STAFF },
} }
C.Baton_Swing2 = { rig = "R15", priority = "Action", strike = 0.15, keys = { -- flat backhand sweep, right to left
	{ t = 0, pose = STAFF },
	{ t = 0.08, pose = { RightUpperArm = { 82, 0, 70 }, RightLowerArm = { 24, 0, 0 }, RightHand = { -70, 0, 0 }, LeftUpperArm = { 76, 0, 50 }, LeftLowerArm = { 50, 0, 0 },
		UpperTorso = { -6, -60, 0 }, Head = { 6, 44, 0 } } },
	{ t = 0.115, pose = { RightUpperArm = { 88, 0, 14 }, RightLowerArm = { 20, 0, 0 }, RightHand = { -60, -30, 0 }, LeftUpperArm = { 84, 0, 4 }, LeftLowerArm = { 40, 0, 0 },
		UpperTorso = { -10, -6, 0 }, Head = { 8, 4, 0 } } },
	{ t = 0.15, pose = { RightUpperArm = { 86, 0, -50 }, RightLowerArm = { 10, 0, 0 }, RightHand = { 0, -70, 0 }, LeftUpperArm = { 82, 0, -30 }, LeftLowerArm = { 25, 0, 0 },
		UpperTorso = { -14, 56, 0 }, Head = { 10, -40, 0 } } },
	{ t = 0.22, pose = { RightUpperArm = { 76, 0, -66 }, RightLowerArm = { 14, 0, 0 }, RightHand = { 0, -80, 0 }, LeftUpperArm = { 60, 0, -46 }, LeftLowerArm = { 40, 0, 0 },
		UpperTorso = { -16, 70, 0 }, Head = { 10, -48, 0 } } },
	{ t = 0.4, pose = STAFF },
} }
-- 0.1.122: the right arm went -30 -> 160 in one key (190 deg): the Animator blends the short way, so it swung BACK over
-- the head while the left arm rose in front. A pass key in front (both arms level) makes the rise go forward; the
-- wind-up and pass keys ease Linear so the swing does not stop halfway.
C.Baton_Rise3 = { rig = "R15", priority = "Action", strike = 0.16, keys = { -- low to high rising swing
	{ t = 0, pose = STAFF },
	{ t = 0.08, ease = "Linear", pose = { RightUpperArm = { -34, 0, 30 }, RightLowerArm = { 20, 0, 0 }, RightHand = { 24, 0, 0 }, LeftUpperArm = { -24, 0, 38 }, LeftLowerArm = { 30, 0, 0 },
		UpperTorso = { -30, 30, 0 }, Head = { 24, -20, 0 } } },
	{ t = 0.12, ease = "Linear", pose = { RightUpperArm = { 65, 0, 18 }, RightLowerArm = { 15, 0, 0 }, RightHand = { -10, 0, 0 }, LeftUpperArm = { 65, 0, 30 }, LeftLowerArm = { 28, 0, 0 },
		UpperTorso = { -6, 6, 0 }, Head = { 6, 0, 0 } } },
	{ t = 0.16, pose = { RightUpperArm = { 160, 0, 10 }, RightLowerArm = { 10, 0, 0 }, RightHand = { 0, 0, 0 }, LeftUpperArm = { 150, 0, 25 }, LeftLowerArm = { 25, 0, 0 },
		UpperTorso = { 16, -14, 0 }, Head = { 12, 0, 0 } } },
	{ t = 0.22, pose = { RightUpperArm = { 170, 0, 14 }, RightLowerArm = { 16, 0, 0 }, RightHand = { 10, 0, 0 }, LeftUpperArm = { 160, 0, 28 }, LeftLowerArm = { 30, 0, 0 },
		UpperTorso = { 20, -18, 0 }, Head = { 14, 0, 0 } } },
	{ t = 0.42, pose = STAFF },
} }
C.Baton_Slam4 = { rig = "R15", priority = "Action", strike = 0.24, wave = true, keys = { -- the finisher: a huge two-hand overhead slam
	{ t = 0, pose = with(STAFF, BATON_LEGS) },
	{ t = 0.14, pose = with(TWO_UP, { RightUpperArm = { 175, 0, 8 }, LeftUpperArm = { 170, 0, 12 }, RightHand = { 20, 0, 0 }, UpperTorso = { 18, 0, 0 }, Head = { 14, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, 0.3, 0.1 }, RightUpperLeg = { 6, 0, 6 }, RightLowerLeg = { -4, 0, 0 }, LeftUpperLeg = { -4, 0, -6 }, LeftLowerLeg = { -6, 0, 0 } }) },
	{ t = 0.2, pose = { RightUpperArm = { 130, 0, 0 }, LeftUpperArm = { 128, 0, 8 }, RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 26, 0, 0 }, RightHand = { 10, 0, 0 }, UpperTorso = { -10, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.3, -0.1 }, RightUpperLeg = { 24, 0, 4 }, RightLowerLeg = { -34, 0, 0 }, LeftUpperLeg = { -2, 0, -4 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 0.24, pose = { RightUpperArm = { 40, 0, -8 }, LeftUpperArm = { 42, 0, 12 }, RightLowerArm = { 0, 0, 0 }, LeftLowerArm = { 10, 0, 0 }, RightHand = { -6, 0, 0 }, UpperTorso = { -40, 0, 0 }, Head = { 26, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.95, -0.3 }, RightUpperLeg = { 56, 0, 6 }, RightLowerLeg = { -84, 0, 0 }, LeftUpperLeg = { 4, 0, -8 }, LeftLowerLeg = { -70, 0, 0 } } },
	{ t = 0.34, pose = { RightUpperArm = { 44, 0, -8 }, LeftUpperArm = { 46, 0, 12 }, RightLowerArm = { 2, 0, 0 }, LeftLowerArm = { 12, 0, 0 }, RightHand = { -4, 0, 0 }, UpperTorso = { -36, 0, 0 }, Head = { 24, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.9, -0.28 }, RightUpperLeg = { 54, 0, 6 }, RightLowerLeg = { -80, 0, 0 }, LeftUpperLeg = { 4, 0, -8 }, LeftLowerLeg = { -66, 0, 0 } } },
	{ t = 0.55, pose = with(STAFF, BATON_LEGS) },
} }
-- Baton Flurry: the baton whirled round you three times (three hits)
local TWIRL = { RightUpperArm = { 80, 0, 70 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { 40, 0, -50 }, LowerTorso = { 0, 0, 0, 0, -0.2, 0 }, RightUpperLeg = { 10, 0, 12 }, LeftUpperLeg = { 10, 0, -12 } }
C.Baton_Twirl = { rig = "R15", priority = "Action", strike = 0.14, keys = {
	{ t = 0, pose = STAFF },
	{ t = 0.06, pose = TWIRL },
	{ t = 0.14, pose = with(TWIRL, { LowerTorso = { 0, -120, 0, 0, -0.2, 0 } }) },
	{ t = 0.22, pose = with(TWIRL, { LowerTorso = { 0, -240, 0, 0, -0.2, 0 } }) },
	{ t = 0.3, pose = with(TWIRL, { LowerTorso = { 0, -359, 0, 0, -0.2, 0 } }) },
	{ t = 0.38, pose = with(TWIRL, { LowerTorso = { 0, -479, 0, 0, -0.2, 0 } }) },
	{ t = 0.46, pose = with(TWIRL, { LowerTorso = { 0, -599, 0, 0, -0.2, 0 } }) },
	{ t = 0.54, pose = with(TWIRL, { LowerTorso = { 0, -719, 0, 0, -0.2, 0 } }) },
	{ t = 0.75, pose = STAFF },
} }
-- Trick Vault: the baton planted behind, then a one-legged flying kick forward along the dash
local VAULT_KICK = { RightUpperLeg = { 95, 0, 0 }, RightLowerLeg = { -5, 0, 0 }, LeftUpperLeg = { -30, 0, 0 }, LeftLowerLeg = { -70, 0, 0 },
	UpperTorso = { 20, 0, 0 }, RightUpperArm = { -60, 0, 25 }, RightLowerArm = { 10, 0, 0 }, LeftUpperArm = { 50, 0, -40 }, Head = { -10, 0, 0 } }
C.Baton_Vault = { rig = "R15", priority = "Action", strike = 0.1, keys = {
	{ t = 0, pose = { RightUpperArm = { -40, 0, 20 }, RightLowerArm = { 20, 0, 0 }, UpperTorso = { -15, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.3, 0 }, RightUpperLeg = { 20, 0, 0 }, RightLowerLeg = { -40, 0, 0 } } },
	{ t = 0.1, pose = VAULT_KICK },
	{ t = 0.45, pose = VAULT_KICK },
	{ t = 0.65 },
} }
-- ===== v0.25.77 Sea Cook "Tabletop Tempest": a handstand, legs spread, spinning fast to sweep everything around =====
local HANDSTAND = { LowerTorso = { 180, 0, 0, 0, 2.3, 0 }, RightUpperArm = { 180, 0, 0 }, LeftUpperArm = { 180, 0, 0 }, RightLowerArm = { 0, 0, 0 }, LeftLowerArm = { 0, 0, 0 },
	RightUpperLeg = { 0, 0, 70 }, LeftUpperLeg = { 0, 0, -70 }, RightLowerLeg = { 0, 0, 0 }, LeftLowerLeg = { 0, 0, 0 }, Head = { -20, 0, 0 } }
do
	local keys = { { t = 0 }, { t = 0.12, pose = HANDSTAND } }
	for i = 1, 8 do
		local h = table.clone(HANDSTAND)
		h.LowerTorso = { 180, i * 120, 0, 0, 2.3, 0 }
		table.insert(keys, { t = 0.12 + i * 0.1, pose = h })
	end
	table.insert(keys, { t = 1.12 })
	C.Cook_Tempest = { rig = "R15", priority = "Action", strike = 0.22, wave = true, trailLimbs = { "RightFoot", "LeftFoot" }, keys = keys }
end
-- ===== v0.25.77 Blaze Inferno (owner): both arms up feeding a giant fireball, then hurled forward =====
local BALL_UP = { RightUpperArm = { 170, 0, 18 }, LeftUpperArm = { 170, 0, -18 }, RightLowerArm = { 25, 0, 0 }, LeftLowerArm = { 25, 0, 0 }, UpperTorso = { 14, 0, 0 }, Head = { 22, 0, 0 },
	RightUpperLeg = { 0, 0, 10 }, LeftUpperLeg = { 0, 0, -10 } }
C.Blaze_BallCharge = { rig = "R15", loop = true, priority = "Action", length = 0.4, keys = {
	{ t = 0, pose = BALL_UP },
	{ t = 0.2, pose = with(BALL_UP, { RightUpperArm = { 166, 0, 22 }, LeftUpperArm = { 166, 0, -22 }, UpperTorso = { 16, 0, 0 } }) },
	{ t = 0.4, pose = BALL_UP },
} }
C.Blaze_BallThrow = { rig = "R15", priority = "Action", strike = 0.14, keys = {
	{ t = 0, pose = BALL_UP },
	{ t = 0.14, pose = { RightUpperArm = { 80, 0, -10 }, LeftUpperArm = { 80, 0, 10 }, RightLowerArm = { 0, 0, 0 }, LeftLowerArm = { 0, 0, 0 }, UpperTorso = { -24, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.3, -0.35 }, RightUpperLeg = { 34, 0, 4 }, RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -20, 0, -4 } } },
	{ t = 0.5, pose = { RightUpperArm = { 75, 0, -10 }, LeftUpperArm = { 75, 0, 10 }, UpperTorso = { -18, 0, 0 } } },
	{ t = 0.7 },
} }

-- ===== Cursed Fruit: Shield Shield (v0.25.79, phase 5): held barriers =====
-- Barrier Wall: both palms pushed out, braced (looped while held); release = Bounce_Cannon's two-palm shove
C.Shield_Hold = { rig = "R15", loop = true, priority = "Action", length = 0.5, keys = {
	{ t = 0, pose = with(CANNON, { UpperTorso = { -10, 0, 0 } }) },
	{ t = 0.25, pose = with(CANNON, { UpperTorso = { -12, 0, 0 }, RightUpperArm = { 86, 0, -8 }, LeftUpperArm = { 86, 0, 8 } }) },
	{ t = 0.5, pose = with(CANNON, { UpperTorso = { -10, 0, 0 } }) },
} }
-- ===== Remake R1: Block (hold F, Controllers/Guard): forearms crossed in front of the face, upper body only =====
local BLOCK = { RightUpperArm = { 78, 0, -32 }, RightLowerArm = { 112, 0, 0 }, LeftUpperArm = { 84, 0, 30 }, LeftLowerArm = { 108, 0, 0 },
	UpperTorso = { -10, 0, 0 }, Head = { -6, 0, 0 } }
C.Guard_Block = { rig = "R15", loop = true, priority = "Action", length = 0.8, keys = {
	{ t = 0, pose = BLOCK },
	{ t = 0.4, pose = with(BLOCK, { UpperTorso = { -12, 0, 0 }, RightUpperArm = { 80, 0, -32 }, LeftUpperArm = { 86, 0, 30 } }) },
	{ t = 0.8, pose = BLOCK },
} }
-- remake R6: a humanoid monster that gave up (MobBrain.Surrender): hands up, head down, a little sway
local YIELD = { RightUpperArm = { 160, 0, 22 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 160, 0, -22 }, LeftLowerArm = { 40, 0, 0 },
	UpperTorso = { -4, 0, 0 }, Head = { -18, 0, 0 } }
C.Mob_Yield = { rig = "R15", loop = true, priority = "Action", length = 1.6, keys = {
	{ t = 0, pose = YIELD },
	{ t = 0.8, pose = with(YIELD, { RightUpperArm = { 166, 0, 18 }, LeftUpperArm = { 166, 0, -18 }, Head = { -22, 4, 0 } }) },
	{ t = 1.6, pose = YIELD },
} }
-- F5b (Controllers/Cuffs): cuffed in Seastone, hands together in front of the belly, head down; upper body only so the
-- legs keep walking (slowly). Runtime-built (no uploaded id yet).
local CUFFED = { RightUpperArm = { 26, 0, -26 }, RightLowerArm = { 62, 0, 0 }, LeftUpperArm = { 26, 0, 26 }, LeftLowerArm = { 62, 0, 0 },
	UpperTorso = { -3, 0, 0 }, Head = { -12, 0, 0 } }
C.Cuffed = { rig = "R15", loop = true, priority = "Action3", length = 2.4, keys = {
	{ t = 0, pose = CUFFED },
	{ t = 1.2, pose = with(CUFFED, { RightUpperArm = { 30, 0, -24 }, LeftUpperArm = { 30, 0, 24 }, Head = { -8, 10, 0 } }) },
	{ t = 2.4, pose = CUFFED },
} }
-- ===== remake R1 parkour (Controllers/Parkour): climb, hang, mantle, vault, wall run, wall jump / flip, slide, roll =====
-- Whole-body flips and rolls turn LowerTorso (the root joint) in 90 degree steps so every key-to-key blend takes the
-- intended way round: +rx = head goes back (back flip), -rx = head goes forward (forward roll).
local CLIMB_A = { RightUpperArm = { 165, 0, 8 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 115, 0, -8 }, LeftLowerArm = { 70, 0, 0 },
	RightUpperLeg = { 12, 0, 0 }, RightLowerLeg = { -25, 0, 0 }, LeftUpperLeg = { 62, 0, 0 }, LeftLowerLeg = { -85, 0, 0 },
	UpperTorso = { -6, 4, 0 }, Head = { 12, 0, 0 } }
local CLIMB_B = { RightUpperArm = { 115, 0, 8 }, RightLowerArm = { 70, 0, 0 }, LeftUpperArm = { 165, 0, -8 }, LeftLowerArm = { 20, 0, 0 },
	RightUpperLeg = { 62, 0, 0 }, RightLowerLeg = { -85, 0, 0 }, LeftUpperLeg = { 12, 0, 0 }, LeftLowerLeg = { -25, 0, 0 },
	UpperTorso = { -6, -4, 0 }, Head = { 12, 0, 0 } }
C.Parkour_Climb = { rig = "R15", loop = true, priority = "Action", length = 0.7, keys = {
	{ t = 0, pose = CLIMB_A }, { t = 0.35, pose = CLIMB_B }, { t = 0.7, pose = CLIMB_A },
} }
local HANG = { RightUpperArm = { 168, 0, 12 }, RightLowerArm = { 14, 0, 0 }, LeftUpperArm = { 168, 0, -12 }, LeftLowerArm = { 14, 0, 0 },
	RightUpperLeg = { 12, 0, 0 }, RightLowerLeg = { -18, 0, 0 }, LeftUpperLeg = { 4, 0, 0 }, LeftLowerLeg = { -10, 0, 0 },
	UpperTorso = { 4, 0, 0 }, Head = { 16, 0, 0 } }
C.Parkour_Hang = { rig = "R15", loop = true, priority = "Action", length = 1.6, keys = {
	{ t = 0, pose = HANG },
	{ t = 0.8, pose = with(HANG, { RightUpperLeg = { 6, 0, 0 }, LeftUpperLeg = { 12, 0, 0 }, LeftLowerLeg = { -20, 0, 0 }, UpperTorso = { 2, 0, 0 } }) },
	{ t = 1.6, pose = HANG },
} }
C.Parkour_Mantle = { rig = "R15", priority = "Action", keys = {
	{ t = 0, pose = HANG },
	{ t = 0.14, pose = { RightUpperArm = { 95, 0, 14 }, RightLowerArm = { 115, 0, 0 }, LeftUpperArm = { 95, 0, -14 }, LeftLowerArm = { 115, 0, 0 },
		RightUpperLeg = { 78, 0, 0 }, RightLowerLeg = { -105, 0, 0 }, LeftUpperLeg = { 20, 0, 0 }, LeftLowerLeg = { -40, 0, 0 }, UpperTorso = { -18, 0, 0 } } },
	{ t = 0.28, pose = { RightUpperArm = { -12, 0, 16 }, RightLowerArm = { 10, 0, 0 }, LeftUpperArm = { -12, 0, -16 }, LeftLowerArm = { 10, 0, 0 },
		RightUpperLeg = { 40, 0, 0 }, RightLowerLeg = { -60, 0, 0 }, LeftUpperLeg = { 85, 0, 0 }, LeftLowerLeg = { -110, 0, 0 }, UpperTorso = { -28, 0, 0 } } },
	{ t = 0.42, pose = { UpperTorso = { -8, 0, 0 }, RightUpperLeg = { 10, 0, 0 }, RightLowerLeg = { -15, 0, 0 } } },
} }
C.Parkour_Vault = { rig = "R15", priority = "Action", keys = {
	{ t = 0, pose = { RightUpperArm = { 40, 0, 0 }, LeftUpperArm = { -30, 0, 0 }, UpperTorso = { -12, 0, 0 } } },
	{ t = 0.12, pose = { RightUpperArm = { 55, 0, 10 }, RightLowerArm = { 5, 0, 0 }, LeftUpperArm = { 110, 0, -50 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperLeg = { 70, 0, 20 }, RightLowerLeg = { -95, 0, 0 }, LeftUpperLeg = { 75, 0, 20 }, LeftLowerLeg = { -100, 0, 0 },
		UpperTorso = { -20, -10, -12 }, LowerTorso = { 0, 0, 18 }, Head = { 10, 0, 0 } } },
	{ t = 0.26, pose = { RightUpperArm = { 20, 0, 30 }, LeftUpperArm = { 90, 0, -60 }, LeftLowerArm = { 20, 0, 0 },
		RightUpperLeg = { 85, 0, 10 }, RightLowerLeg = { -60, 0, 0 }, LeftUpperLeg = { 60, 0, 10 }, LeftLowerLeg = { -50, 0, 0 },
		UpperTorso = { -8, -6, -6 }, LowerTorso = { 0, 0, 10 } } },
	{ t = 0.42, pose = { RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -40, 0, 0 }, LeftUpperLeg = { -10, 0, 0 }, UpperTorso = { -10, 0, 0 } } },
} }
-- wall run: a running cycle, the wall-side arm reaching out to the wall (the body tilt comes from Parkour's AlignOrientation)
local function wallRun(side)
	local s = side == "L" and -1 or 1
	local function key(k)
		local p = {
			RightUpperLeg = { 55 * k, 0, 0 }, RightLowerLeg = { k > 0 and -70 or -25, 0, 0 },
			LeftUpperLeg = { -55 * k, 0, 0 }, LeftLowerLeg = { k > 0 and -25 or -70, 0, 0 },
			RightUpperArm = { -45 * k, 0, 6 }, RightLowerArm = { 60, 0, 0 },
			LeftUpperArm = { 45 * k, 0, -6 }, LeftLowerArm = { 60, 0, 0 },
			UpperTorso = { -14, 0, 0 }, Head = { 8, 0, 0 },
		}
		if s < 0 then
			p.LeftUpperArm = { 30, 0, -70 }
			p.LeftLowerArm = { 15, 0, 0 }
		else
			p.RightUpperArm = { 30, 0, 70 }
			p.RightLowerArm = { 15, 0, 0 }
		end
		return p
	end
	return { rig = "R15", loop = true, priority = "Action", length = 0.44, keys = {
		{ t = 0, pose = key(1) }, { t = 0.22, pose = key(-1) }, { t = 0.44, pose = key(1) },
	} }
end
C.Parkour_WallRunL = wallRun("L")
C.Parkour_WallRunR = wallRun("R")
C.Parkour_WallJump = { rig = "R15", priority = "Action", keys = {
	{ t = 0, pose = { RightUpperLeg = { 60, 0, 0 }, RightLowerLeg = { -90, 0, 0 }, LeftUpperLeg = { 50, 0, 0 }, LeftLowerLeg = { -80, 0, 0 }, UpperTorso = { -15, 0, 0 } } },
	{ t = 0.12, pose = { RightUpperArm = { 150, 0, 20 }, LeftUpperArm = { 150, 0, -20 }, RightUpperLeg = { -15, 0, 0 }, LeftUpperLeg = { 10, 0, 0 }, LeftLowerLeg = { -30, 0, 0 }, UpperTorso = { 8, 0, 0 } } },
	{ t = 0.4, pose = {} },
} }
local TUCK = { RightUpperLeg = { 100, 0, 0 }, RightLowerLeg = { -120, 0, 0 }, LeftUpperLeg = { 100, 0, 0 }, LeftLowerLeg = { -120, 0, 0 },
	RightUpperArm = { 60, 0, 10 }, RightLowerArm = { 90, 0, 0 }, LeftUpperArm = { 60, 0, -10 }, LeftLowerArm = { 90, 0, 0 }, Head = { -15, 0, 0 } }
C.Parkour_WallFlip = { rig = "R15", priority = "Action2", keys = {
	{ t = 0, pose = { RightUpperArm = { 150, 0, 20 }, LeftUpperArm = { 150, 0, -20 } } },
	{ t = 0.1, pose = with(TUCK, { LowerTorso = { 90, 0, 0, 0, 0.8, 0 } }) },
	{ t = 0.2, pose = with(TUCK, { LowerTorso = { 180, 0, 0, 0, 1.0, 0 } }) },
	{ t = 0.3, pose = with(TUCK, { LowerTorso = { 270, 0, 0, 0, 0.8, 0 } }) },
	{ t = 0.42, pose = { LowerTorso = { 360, 0, 0 }, RightUpperLeg = { 25, 0, 0 }, RightLowerLeg = { -30, 0, 0 }, RightUpperArm = { 40, 0, 40 }, LeftUpperArm = { 40, 0, -40 } } },
	{ t = 0.55, pose = {} },
} }
C.Parkour_Roll = { rig = "R15", priority = "Action2", keys = {
	{ t = 0, pose = with(TUCK, { LowerTorso = { 0, 0, 0, 0, -1.0, 0 }, UpperTorso = { -30, 0, 0 } }) },
	{ t = 0.1, pose = with(TUCK, { LowerTorso = { -90, 0, 0, 0, -1.4, 0 } }) },
	{ t = 0.2, pose = with(TUCK, { LowerTorso = { -180, 0, 0, 0, -1.6, 0 } }) },
	{ t = 0.3, pose = with(TUCK, { LowerTorso = { -270, 0, 0, 0, -1.4, 0 } }) },
	{ t = 0.4, pose = { LowerTorso = { -360, 0, 0, 0, -0.8, 0 }, RightUpperLeg = { 60, 0, 0 }, RightLowerLeg = { -90, 0, 0 }, LeftUpperLeg = { 20, 0, 0 }, LeftLowerLeg = { -60, 0, 0 }, UpperTorso = { -20, 0, 0 } } },
	{ t = 0.55, pose = {} },
} }
local SLIDE = { LowerTorso = { 22, 0, 0, 0, -1.3, 0 }, UpperTorso = { -14, 0, 0 }, Head = { -10, 0, 0 },
	RightUpperLeg = { 72, 0, 0 }, RightLowerLeg = { -6, 0, 0 }, LeftUpperLeg = { 30, 0, -8 }, LeftLowerLeg = { -95, 0, 0 },
	RightUpperArm = { 35, 0, 35 }, RightLowerArm = { 30, 0, 0 }, LeftUpperArm = { -25, 0, -45 }, LeftLowerArm = { 10, 0, 0 } }
C.Parkour_Slide = { rig = "R15", loop = true, priority = "Action", length = 0.6, keys = {
	{ t = 0, pose = SLIDE },
	{ t = 0.3, pose = with(SLIDE, { LowerTorso = { 20, 0, 0, 0, -1.25, 0 }, RightUpperArm = { 38, 0, 38 } }) },
	{ t = 0.6, pose = SLIDE },
} }
-- Barrier Dome: arms raised wide, holding the dome up
local DOME = { RightUpperArm = { 150, 0, 40 }, LeftUpperArm = { 150, 0, -40 }, RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 20, 0, 0 },
	UpperTorso = { 8, 0, 0 }, Head = { 14, 0, 0 }, RightUpperLeg = { 0, 0, 12 }, LeftUpperLeg = { 0, 0, -12 }, LowerTorso = { 0, 0, 0, 0, -0.15, 0 } }
C.Shield_DomeHold = { rig = "R15", loop = true, priority = "Action", length = 0.6, keys = {
	{ t = 0, pose = DOME },
	{ t = 0.3, pose = with(DOME, { RightUpperArm = { 154, 0, 44 }, LeftUpperArm = { 154, 0, -44 } }) },
	{ t = 0.6, pose = DOME },
} }

-- ===== Cursed Fruit: Slick Slick (v0.25.84, phase 7): oil =====
-- Slick Slide: a sprinter's set (deep crouch, left fingertips on the ground, right fist cocked at the hip) held while
-- charging, then a long low slide forward on one knee into a straight right punch
local SLICK_SET = { LowerTorso = { 0, 0, 0, 0, -1, 0.25 }, UpperTorso = { -38, 0, 0 }, Head = { 28, 0, 0 },
	RightUpperLeg = { 58, 0, 6 }, RightLowerLeg = { -100, 0, 0 }, LeftUpperLeg = { 18, 0, -6 }, LeftLowerLeg = { -72, 0, 0 },
	RightUpperArm = { -42, 0, 22 }, RightLowerArm = { 105, 0, 0 }, LeftUpperArm = { 62, 0, -8 }, LeftLowerArm = { 8, 0, 0 } }
local SLICK_SLIDE = { LowerTorso = { 0, 0, 0, 0, -0.95, -0.45 }, UpperTorso = { -28, 8, 0 }, Head = { 20, -6, 0 },
	RightUpperArm = { 94, 0, 2 }, RightLowerArm = { 0, 0, 0 }, LeftUpperArm = { -48, 0, -24 }, LeftLowerArm = { 20, 0, 0 },
	RightUpperLeg = { 62, 0, 4 }, RightLowerLeg = { -24, 0, 0 }, LeftUpperLeg = { -22, 0, -4 }, LeftLowerLeg = { -78, 0, 0 } }
C.Slick_Crouch = { rig = "R15", loop = true, priority = "Action", length = 0.4, keys = {
	{ t = 0, pose = SLICK_SET },
	{ t = 0.2, pose = with(SLICK_SET, { UpperTorso = { -40, 0, 0 }, RightUpperArm = { -46, 0, 24 }, LowerTorso = { 0, 0, 0, 0, -1.05, 0.25 } }) },
	{ t = 0.4, pose = SLICK_SET },
} }
C.Slick_SlidePunch = { rig = "R15", priority = "Action", strike = 0.08, keys = {
	{ t = 0, pose = SLICK_SET },
	{ t = 0.08, pose = SLICK_SLIDE },
	{ t = 0.45, pose = with(SLICK_SLIDE, { UpperTorso = { -24, 8, 0 } }) },
	{ t = 0.7 },
} }
-- Slick Spin: drop into a handstand (Sea Cook's HANDSTAND) and spin, legs spread wide (v0.25.89, owner: as long as
-- Tabletop Tempest: 8 x 120 degrees, one kick per tick)
do
	local keys = { { t = 0 }, { t = 0.1, pose = HANDSTAND } }
	for i = 1, 8 do
		local h = table.clone(HANDSTAND)
		h.LowerTorso = { 180, i * 120, 0, 0, 2.3, 0 }
		table.insert(keys, { t = 0.1 + i * 0.1, pose = h })
	end
	table.insert(keys, { t = 1.1 })
	C.Slick_Spin = { rig = "R15", priority = "Action", strike = 0.2, trailLimbs = { "RightFoot", "LeftFoot" }, keys = keys }
end
-- Oil Slick: a low backhand sweep across the body that flings the oil out at the spot
C.Slick_Pour = { rig = "R15", priority = "Action", strike = 0.22, keys = {
	{ t = 0 },
	{ t = 0.1, pose = with(CROUCH, { RightUpperArm = { 42, 0, -52 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 10, 0, -30 }, UpperTorso = { -16, -32, 0 }, Head = { 0, 20, 0 } }) },
	{ t = 0.22, pose = with(CROUCH, { RightUpperArm = { 72, 0, 62 }, RightLowerArm = { 0, 0, 0 }, RightHand = { -40, 0, 0 }, LeftUpperArm = { 20, 0, -40 },
		UpperTorso = { -22, 34, 0 }, Head = { 0, -24, 0 }, LowerTorso = { 0, 12, 0, 0, -0.4, -0.1 } }) },
	{ t = 0.5, pose = with(CROUCH, { RightUpperArm = { 66, 0, 66 }, RightLowerArm = { 0, 0, 0 }, UpperTorso = { -18, 30, 0 } }) },
	{ t = 0.72 },
} }
-- Slick Skate (passive, hold Space): side-on surfer stance, knees bent, arms out for balance, a slow sway
local SKATE = { LowerTorso = { 0, 55, 0, 0, -0.55, 0 }, UpperTorso = { -12, -40, 0 }, Head = { 0, -18, 0 },
	RightUpperLeg = { 30, 0, 14 }, RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { 30, 0, -14 }, LeftLowerLeg = { -45, 0, 0 },
	RightUpperArm = { 20, 0, 70 }, RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 20, 0, -70 }, LeftLowerArm = { 15, 0, 0 } }
C.Slick_Skate = { rig = "R15", loop = true, priority = "Action", length = 1.2, keys = {
	{ t = 0, pose = SKATE },
	{ t = 0.6, pose = with(SKATE, { UpperTorso = { -10, -36, 6 }, RightUpperArm = { 24, 0, 62 }, LeftUpperArm = { 16, 0, -78 }, LowerTorso = { 0, 55, 0, 0, -0.6, 0 } }) },
	{ t = 1.2, pose = SKATE },
} }

-- weapon -> combo clips (in order), stance, and the clips each skill kind uses
C.Weapons = {
	-- freestyle street fighting: jab, cross, body blow, hook, knee, elbow, spinning backfist (the uppercut is a skill now)
	-- 4-hit strings (GameConfig.M1): the 4th clip is the knockback finisher
	Knuckles = { combo = { "Brawler_Jab", "Brawler_Cross", "Brawler_Hook", "Brawler_Backfist" }, stance = "Brawler_Stance", stanceLegs = "Brawler_StanceLegs", Melee = "Brawler_Uppercut", AoE = "Skill_GroundPunch" },
	-- bare hands (no weapon equipped): simple jab-cross punches; 0.1.226 a loose street guard of its own
	-- stanceLegs (0.1.226): a standing-only legs clip for the stance (CharAnim plays it while you stand still)
	Fists = { combo = { "Brawler_Jab", "Brawler_Cross", "Brawler_Jab", "Brawler_Hook" }, stance = "Fists_Stance", stanceLegs = "Fists_StanceLegs", Melee = "Brawler_Uppercut", AoE = "Skill_GroundPunch" },
	Shoes = { combo = { "Cook_FrontKick", "Cook_SideKick", "Cook_BackKick", "Cook_AxeKick" }, stance = "Cook_Stance", stanceLegs = "Cook_StanceLegs", Melee = "Cook_FlyingKick", AoE = "Skill_Spin" },
	-- 0.1.122: weapon users swing their weapon for every skill kind (a Dash or a Ranged slash fell back to Brawler_Cross /
	-- Skill_Cast: a punch / a cast with a sword in hand, the trail had nothing to follow)
	Sword = { combo = { "Sword_Slash", "Sword_Backhand", "Sword_Slash", "Sword_Thrust" }, stance = "Sword_Stance", stanceLegs = "Sword_StanceLegs", Melee = "Sword_Thrust", AoE = "Skill_Spin", Dash = "Sword_Thrust", Ranged = "Sword_Slash" },
	DualSword = { combo = { "Dual_SlashR", "Dual_SlashL", "Dual_SlashR", "Dual_Cross" }, stance = "Dual_Stance", stanceLegs = "Dual_StanceLegs", Melee = "Dual_Flurry", AoE = "Skill_Spin", Ranged = "Dual_Cross", Dash = "Dual_Cross" },
	-- 0.1.57 Phantom Edge: the twin cuts, then a spinning finisher with the floating blade
	TriSword = { combo = { "Dual_SlashR", "Dual_SlashL", "Dual_Cross", "Skill_Spin" }, stance = "Dual_Stance", stanceLegs = "Dual_StanceLegs", Melee = "Dual_Flurry", AoE = "Skill_Spin", Ranged = "Dual_Cross", Dash = "Dual_Cross" },
	Hammer = { combo = { "Hammer_Sweep", "Hammer_Backswing", "Hammer_Sweep", "Hammer_Smash" }, stance = "Hammer_Stance", stanceLegs = "Hammer_StanceLegs", Melee = "Hammer_Smash", AoE = "Hammer_Smash", Dash = "Hammer_Sweep", Ranged = "Hammer_Sweep" },
	Slingshot = { combo = { "Sling_Shoot", "Sling_Shoot", "Sling_Shoot", "Sling_Shoot" }, stance = "Sling_Stance", stanceLegs = "Sling_StanceLegs", Ranged = "Sling_Shoot", Melee = "Sling_Shoot" },
	StormBaton = { combo = { "Baton_Smash1", "Baton_Swing2", "Baton_Rise3", "Baton_Slam4" }, stance = "Baton_Stance", stanceLegs = "Baton_StanceLegs", Ranged = "Baton_Smash1", Melee = "Baton_Smash1", AoE = "Baton_Slam4", Dash = "Baton_Swing2" },
	MedKit = { combo = { "Med_Toss", "Med_Fling", "Med_Toss", "Med_Fling" }, stance = "Med_Stance", stanceLegs = "Med_StanceLegs", Ranged = "Med_Toss", Melee = "Med_Toss" },
}
-- Heavy Attack (the starter skill): a big kick for kick fighters, a big punch for everyone else
-- 0.1.122 (owner: the trail sat on the fist while a weapon was held): a weapon user's Heavy Attack is a big swing of
-- that weapon, not the left hook every class threw before
local HEAVY = { Shoes = "Cook_AxeKick", Sword = "Sword_Slash", DualSword = "Dual_Cross", TriSword = "Dual_Cross", Hammer = "Hammer_Smash", StormBaton = "Baton_Slam4" }
function C.HeavyFor(weaponType)
	return HEAVY[weaponType or ""] or "Brawler_Hook"
end
C.SkillKinds = { Melee = "Brawler_Uppercut", Dash = "Brawler_Cross", Ranged = "Skill_Cast", AoE = "Skill_GroundPunch", GroundAoE = "Skill_Cast",
	Heal = "Skill_Bless", PartyHeal = "Skill_Bless", Buff = "Skill_PowerUp", PartyBuff = "Skill_PowerUp" }

-- ===== 0.1.44 LOCOMOTION SET (owner reference clips, docs/Plan-Movement-Combat-v3.md M1/M2/M7 + sec 4) =====
-- Controllers/Locomotion swaps these into each character's Animate script (idle / walk / run / jump / fall: Core
-- priority, Animate scales walk + run speed with the move speed), plays Loco_SprintLean while sprinting and
-- Loco_LeanL / Loco_LeanR by turn rate (Movement priority, weight = how much), Loco_SprintStart on the first step
-- of a sprint and Loco_Land / Loco_LandHard by how fast you hit the ground.
local function gaitPose(side, s, passing)
	-- side 1 = right leg forward (contact), -1 = left; passing = the swinging leg passes under the body
	local R, L = side == 1, side == -1
	if passing then
		local swingR = side == -1 -- the right leg swings forward after a left contact
		return {
			RightUpperLeg = { swingR and s.leg * 0.35 or -s.leg * 0.1, 0, 0 }, RightLowerLeg = { swingR and -s.knee or -6, 0, 0 },
			LeftUpperLeg = { swingR and -s.leg * 0.1 or s.leg * 0.35, 0, 0 }, LeftLowerLeg = { swingR and -6 or -s.knee, 0, 0 },
			RightUpperArm = { 0, 0, s.armOut }, LeftUpperArm = { 0, 0, -s.armOut },
			RightLowerArm = { s.elbow, 0, 0 }, LeftLowerArm = { s.elbow, 0, 0 },
			UpperTorso = { s.lean, 0, 0 }, Head = { -s.lean * 0.6, 0, 0 },
			LowerTorso = { 0, 0, 0, 0, s.bob, 0 },
		}
	end
	return {
		RightUpperLeg = { R and s.leg or -s.back, 0, 0 }, RightLowerLeg = { R and -s.plant or -s.push, 0, 0 },
		LeftUpperLeg = { L and s.leg or -s.back, 0, 0 }, LeftLowerLeg = { L and -s.plant or -s.push, 0, 0 },
		-- arms swing against the legs
		RightUpperArm = { R and -s.arm * 0.8 or s.arm, 0, s.armOut }, LeftUpperArm = { L and -s.arm * 0.8 or s.arm, 0, -s.armOut },
		RightLowerArm = { s.elbow + (R and 0 or s.elbowSwing), 0, 0 }, LeftLowerArm = { s.elbow + (L and 0 or s.elbowSwing), 0, 0 },
		UpperTorso = { s.lean, -side * s.twist, 0 }, Head = { -s.lean * 0.6, side * s.twist * 0.6, 0 },
		LowerTorso = { 0, side * s.twist * 0.7, 0, 0, -s.bob * 0.4, 0 },
	}
end
local function gait(len, s)
	return {
		{ t = 0, pose = gaitPose(1, s) },
		{ t = len * 0.25, pose = gaitPose(1, s, true) },
		{ t = len * 0.5, pose = gaitPose(-1, s) },
		{ t = len * 0.75, pose = gaitPose(-1, s, true) },
		{ t = len, pose = gaitPose(1, s) },
	}
end
-- 0.1.46 (owner: "1 2 3 4, almost a second a step"): Animate plays this for normal moving (its walk AND run slots),
-- 0.9 s a step at speed 16; the run below is only the sprint (Controllers/Locomotion plays it over this)
C.Loco_Walk = { rig = "R15", loop = true, priority = "Core", length = 1.8, keys = gait(1.8, {
	leg = 24, back = 16, knee = 38, plant = 5, push = 16, arm = 18, armOut = 6, elbow = 12, elbowSwing = 8,
	lean = -3, twist = 6, bob = 0.1,
}) }
C.Loco_Run = { rig = "R15", loop = true, priority = "Core", length = 0.72, keys = gait(0.72, {
	leg = 50, back = 34, knee = 100, plant = 22, push = 46, arm = 52, armOut = 8, elbow = 80, elbowSwing = 18,
	lean = -32, twist = 12, bob = 0.32, -- 0.1.46: the sprint leans hard for as long as it lasts (owner)
}) }
local function breathe(k)
	return {
		RightUpperArm = { 2, 0, 5 + k }, LeftUpperArm = { 2, 0, -5 - k }, RightLowerArm = { 10, 0, 0 }, LeftLowerArm = { 10, 0, 0 },
		UpperTorso = { -1 - k * 0.8, 0, 0 }, Head = { 1 + k * 0.5, 0, 0 },
		RightUpperLeg = { 0, 0, 2 }, LeftUpperLeg = { 0, 0, -2 }, LowerTorso = { 0, 0, 0, 0, -0.03 * k, 0 },
	}
end
C.Loco_Idle = { rig = "R15", loop = true, priority = "Core", length = 3.2, keys = {
	{ t = 0, pose = breathe(0) }, { t = 1.6, pose = breathe(1.5) }, { t = 3.2, pose = breathe(0) },
} }
local JUMP_UP = { RightUpperArm = { 55, 0, 20 }, LeftUpperArm = { 40, 0, -20 }, RightLowerArm = { 35, 0, 0 }, LeftLowerArm = { 35, 0, 0 },
	RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -55, 0, 0 }, LeftUpperLeg = { -8, 0, 0 }, LeftLowerLeg = { -15, 0, 0 },
	UpperTorso = { -8, 0, 0 }, Head = { 6, 0, 0 } }
C.Loco_Jump = { rig = "R15", priority = "Core", length = 0.4, keys = {
	{ t = 0, pose = { RightUpperArm = { -20, 0, 10 }, LeftUpperArm = { -20, 0, -10 }, UpperTorso = { -12, 0, 0 }, RightUpperLeg = { 10, 0, 0 }, LeftUpperLeg = { 10, 0, 0 } } },
	{ t = 0.12, pose = JUMP_UP },
	{ t = 0.4, pose = JUMP_UP },
} }
local function fallPose(k)
	return { RightUpperArm = { 20, 0, 70 + k * 8 }, LeftUpperArm = { 20, 0, -70 - k * 8 }, RightLowerArm = { 20, 0, 0 }, LeftLowerArm = { 20, 0, 0 },
		RightUpperLeg = { 28 + k * 6, 0, 4 }, RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -6 - k * 6, 0, -4 }, LeftLowerLeg = { -25, 0, 0 },
		UpperTorso = { 4, 0, 0 }, Head = { -6, 0, 0 } }
end
C.Loco_Fall = { rig = "R15", loop = true, priority = "Core", length = 0.8, keys = {
	{ t = 0, pose = fallPose(0) }, { t = 0.4, pose = fallPose(1) }, { t = 0.8, pose = fallPose(0) },
} }
C.Loco_SprintLean = { rig = "R15", loop = true, priority = "Movement", length = 1.0, keys = {
	{ t = 0, pose = { UpperTorso = { -24, 0, 0 }, Head = { 16, 0, 0 } } },
	{ t = 1.0, pose = { UpperTorso = { -24, 0, 0 }, Head = { 16, 0, 0 } } },
} }
C.Loco_LeanL = { rig = "R15", loop = true, priority = "Movement", length = 1.0, keys = {
	{ t = 0, pose = { UpperTorso = { -6, 0, 12 }, Head = { 4, 0, -5 } } }, { t = 1.0, pose = { UpperTorso = { -6, 0, 12 }, Head = { 4, 0, -5 } } },
} }
C.Loco_LeanR = { rig = "R15", loop = true, priority = "Movement", length = 1.0, keys = {
	{ t = 0, pose = { UpperTorso = { -6, 0, -12 }, Head = { 4, 0, 5 } } }, { t = 1.0, pose = { UpperTorso = { -6, 0, -12 }, Head = { 4, 0, 5 } } },
} }
-- 0.1.242 (owner: "in Shift Lock face where Shift Lock faces and lean the body toward where you walk"): moving while
-- the body faces elsewhere (Shift Lock, aiming) used to slide the forward walk sideways. Controllers/Locomotion now
-- blends these by the move direction in the body's space (Movement priority over Animate's Core walk, phase-locked to
-- it: same 1.8 s cycle, so the feet stay in step through a diagonal): side-steps right / left, a backpedal, and a small
-- forward / backward pitch (the side tilt is Loco_LeanL / Loco_LeanR, which also lean into turns). Legs + hips only on
-- the steps: the weapon stance (Idle) keeps the arms.
local function sideStep(k)
	-- k: 0 = wide (right foot out), 1 = left foot pulled in under the body, 2 = feet close, 3 = right foot lifting out
	local P = {
		[0] = { RightUpperLeg = { 0, 0, 16 }, RightLowerLeg = { -8, 0, 0 }, LeftUpperLeg = { 0, 0, -9 }, LeftLowerLeg = { -10, 0, 0 },
			LowerTorso = { 0, 0, -3, 0, -0.12, 0 } },
		[1] = { RightUpperLeg = { 2, 0, 7 }, RightLowerLeg = { -10, 0, 0 }, LeftUpperLeg = { 16, 0, 6 }, LeftLowerLeg = { -34, 0, 0 },
			LowerTorso = { 0, 0, -1, 0, 0.04, 0 } },
		[2] = { RightUpperLeg = { 0, 0, 3 }, RightLowerLeg = { -8, 0, 0 }, LeftUpperLeg = { 0, 0, -2 }, LeftLowerLeg = { -8, 0, 0 },
			LowerTorso = { 0, 0, 1, 0, -0.08, 0 } },
		[3] = { RightUpperLeg = { 16, 0, 14 }, RightLowerLeg = { -34, 0, 0 }, LeftUpperLeg = { 2, 0, -4 }, LeftLowerLeg = { -10, 0, 0 },
			LowerTorso = { 0, 0, -2, 0, 0.04, 0 } },
	}
	return P[k]
end
local function stepKeys(flip)
	local f = flip and mirror or function(p)
		return p
	end
	return {
		{ t = 0, pose = f(sideStep(0)) }, { t = 0.45, pose = f(sideStep(1)) }, { t = 0.9, pose = f(sideStep(2)) },
		{ t = 1.35, pose = f(sideStep(3)) }, { t = 1.8, pose = f(sideStep(0)) },
	}
end
C.Loco_StrafeR = { rig = "R15", loop = true, priority = "Movement", length = 1.8, keys = stepKeys(false) }
C.Loco_StrafeL = { rig = "R15", loop = true, priority = "Movement", length = 1.8, keys = stepKeys(true) }
-- backpedal: the walk's gait with the legs reaching back instead of forward (legs + hips only, like the steps)
do
	local keys = gait(1.8, { leg = -20, back = -10, knee = 30, plant = 4, push = 22, arm = 0, armOut = 0, elbow = 0, elbowSwing = 0, lean = 0, twist = 4, bob = 0.08 })
	for _, k in ipairs(keys) do
		for _, part in ipairs({ "RightUpperArm", "LeftUpperArm", "RightLowerArm", "LeftLowerArm", "UpperTorso", "Head" }) do
			k.pose[part] = nil
		end
	end
	C.Loco_Back = { rig = "R15", loop = true, priority = "Movement", length = 1.8, keys = keys }
end
C.Loco_LeanF = { rig = "R15", loop = true, priority = "Movement", length = 1.0, keys = {
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 }, Head = { 6, 0, 0 } } }, { t = 1.0, pose = { UpperTorso = { -10, 0, 0 }, Head = { 6, 0, 0 } } },
} }
C.Loco_LeanB = { rig = "R15", loop = true, priority = "Movement", length = 1.0, keys = {
	{ t = 0, pose = { UpperTorso = { 9, 0, 0 }, Head = { -5, 0, 0 } } }, { t = 1.0, pose = { UpperTorso = { 9, 0, 0 }, Head = { -5, 0, 0 } } },
} }
C.Loco_SprintStart = { rig = "R15", priority = "Action", length = 0.34, keys = {
	{ t = 0, pose = { LowerTorso = { 0, 0, 0, 0, -0.55, -0.3 }, UpperTorso = { -34, 0, 0 }, Head = { 20, 0, 0 },
		RightUpperLeg = { 58, 0, 0 }, RightLowerLeg = { -75, 0, 0 }, LeftUpperLeg = { -32, 0, 0 }, LeftLowerLeg = { -45, 0, 0 },
		LeftUpperArm = { 70, 0, -10 }, LeftLowerArm = { 90, 0, 0 }, RightUpperArm = { -55, 0, 10 }, RightLowerArm = { 70, 0, 0 } } },
	{ t = 0.12, pose = { LowerTorso = { 0, 0, 0, 0, -0.35, -0.2 }, UpperTorso = { -28, 0, 0 }, Head = { 16, 0, 0 },
		RightUpperLeg = { -20, 0, 0 }, RightLowerLeg = { -40, 0, 0 }, LeftUpperLeg = { 55, 0, 0 }, LeftLowerLeg = { -80, 0, 0 },
		LeftUpperArm = { -45, 0, -10 }, LeftLowerArm = { 70, 0, 0 }, RightUpperArm = { 65, 0, 10 }, RightLowerArm = { 90, 0, 0 } } },
	{ t = 0.34, pose = {} },
} }
local CROUCH = { LowerTorso = { 0, 0, 0, 0, -0.8, 0 }, UpperTorso = { -22, 0, 0 }, Head = { 14, 0, 0 },
	RightUpperLeg = { 48, 0, 6 }, RightLowerLeg = { -85, 0, 0 }, LeftUpperLeg = { 48, 0, -6 }, LeftLowerLeg = { -85, 0, 0 },
	RightFoot = { 36, 0, 0 }, LeftFoot = { 36, 0, 0 },
	RightUpperArm = { 25, 0, 30 }, LeftUpperArm = { 25, 0, -30 }, RightLowerArm = { 25, 0, 0 }, LeftLowerArm = { 25, 0, 0 } }
C.Loco_Land = { rig = "R15", priority = "Action", length = 0.38, keys = {
	{ t = 0, pose = CROUCH }, { t = 0.08, pose = CROUCH }, { t = 0.38, pose = {} },
} }
local SLAM = { LowerTorso = { 0, 0, 0, 0, -1.35, 0 }, UpperTorso = { -38, 0, 0 }, Head = { 26, 0, 0 },
	RightUpperLeg = { 80, 0, 10 }, RightLowerLeg = { -120, 0, 0 }, LeftUpperLeg = { 20, 0, -12 }, LeftLowerLeg = { -110, 0, 0 },
	RightFoot = { 40, 0, 0 }, LeftFoot = { 60, 0, 0 },
	RightUpperArm = { 70, 0, 25 }, RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 10, 0, -60 }, LeftLowerArm = { 30, 0, 0 } }
C.Loco_LandHard = { rig = "R15", priority = "Action", length = 0.75, keys = {
	{ t = 0, pose = SLAM }, { t = 0.3, pose = SLAM }, { t = 0.75, pose = {} },
} }

-- ===== Kimodo clips (tools/kimodo_to_clip.py --out src/shared/Config/AnimClips.lua writes marked blocks here) =====

-- ===== C1 Origin cutscenes (Plan-OriginCutscenes, Config/Cutscenes): actor poses, keys on the 1/24 s grid =====
-- Controllers/Cutscene holds each track at speed 0 and steps TimePosition itself (characters on twos = 1/12 s, on ones
-- inside a shot's `ones` ranges; every frame since 0.1.401). All Cut_ clips + their _Hold twins are uploaded (0.1.408,
-- owner Animation assets, ids in Config/Animations): after changing one, rebuild + re-upload it, or mark it `preview = true`.
local F = 1 / 24
C.Cut_GripRail = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- clinging to the rail in a storm
	{ t = 0, pose = { UpperTorso = { -22, 0, 0 }, Head = { -12, 0, 0 }, RightUpperArm = { 75, 0, 12 }, RightLowerArm = { 35, 0, 0 },
		LeftUpperArm = { 75, 0, -12 }, LeftLowerArm = { 35, 0, 0 }, RightUpperLeg = { 25, 0, 0 }, RightLowerLeg = { -35, 0, 0 },
		LeftUpperLeg = { -12, 0, 0 }, LeftLowerLeg = { -10, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.35, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -30, 0, 6 }, Head = { -18, 8, 0 }, RightUpperArm = { 82, 0, 10 }, RightLowerArm = { 25, 0, 0 },
		LeftUpperArm = { 70, 0, -16 }, LeftLowerArm = { 45, 0, 0 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -42, 0, 0 },
		LeftUpperLeg = { -8, 0, 0 }, LeftLowerLeg = { -14, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.45, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -22, 0, 0 }, Head = { -12, 0, 0 }, RightUpperArm = { 75, 0, 12 }, RightLowerArm = { 35, 0, 0 },
		LeftUpperArm = { 75, 0, -12 }, LeftLowerArm = { 35, 0, 0 }, RightUpperLeg = { 25, 0, 0 }, RightLowerLeg = { -35, 0, 0 },
		LeftUpperLeg = { -12, 0, 0 }, LeftLowerLeg = { -10, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.35, 0 } } },
} }
C.Cut_Thrown = { rig = "R15", priority = "Action", length = 24 * F, keys = { -- a wave knocks you off your feet
	-- 0.1.224 re-block: a jolt (the body folds into the hit) before the flail, arms swap mid-air, legs trail
	{ t = 0, pose = { UpperTorso = { -22, 0, 0 }, RightUpperArm = { 75, 0, 12 }, LeftUpperArm = { 75, 0, -12 } } },
	{ t = 2 * F, pose = { UpperTorso = { -30, 0, -6 }, Head = { -20, 0, 0 }, RightUpperArm = { 82, 0, 8 }, RightLowerArm = { 50, 0, 0 },
		LeftUpperArm = { 80, 0, -8 }, LeftLowerArm = { 50, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, RightLowerLeg = { -40, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.4, 0 } } },
	{ t = 5 * F, pose = { UpperTorso = { 22, 0, 24 }, Head = { 32, 24, 0 }, RightUpperArm = { 160, 0, 50 }, RightLowerArm = { 15, 0, 0 },
		LeftUpperArm = { 125, 0, -68 }, LeftLowerArm = { 25, 0, 0 }, RightUpperLeg = { 50, 0, 18 }, RightLowerLeg = { -45, 0, 0 },
		LeftUpperLeg = { -25, 0, -12 }, LeftLowerLeg = { -15, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { 20, 0, 22 }, Head = { 24, 18, 0 }, RightUpperArm = { 135, 0, 25 }, RightLowerArm = { 35, 0, 0 },
		LeftUpperArm = { 150, 0, -55 }, LeftLowerArm = { 10, 0, 0 }, RightUpperLeg = { 40, 0, 12 }, RightLowerLeg = { -75, 0, 0 },
		LeftUpperLeg = { -10, 0, -8 }, LeftLowerLeg = { -40, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { 25, 0, 28 }, Head = { 30, 25, 0 }, RightUpperArm = { 165, 0, 30 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { 140, 0, -70 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 60, 0, 20 }, RightLowerLeg = { -70, 0, 0 },
		LeftUpperLeg = { -30, 0, -15 }, LeftLowerLeg = { -30, 0, 0 } } },
} }
C.Cut_Sink = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- drifting down under water
	{ t = 0, pose = { UpperTorso = { 10, 0, 0 }, Head = { 15, 0, 0 }, RightUpperArm = { 150, 0, 25 }, LeftUpperArm = { 140, 0, -30 },
		RightUpperLeg = { 15, 0, 5 }, RightLowerLeg = { -25, 0, 0 }, LeftUpperLeg = { -10, 0, -5 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { 14, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 160, 0, 15 }, LeftUpperArm = { 150, 0, -20 },
		RightUpperLeg = { 5, 0, 5 }, RightLowerLeg = { -35, 0, 0 }, LeftUpperLeg = { 0, 0, -5 }, LeftLowerLeg = { -20, 0, 0 } } },
	{ t = 48 * F, pose = { UpperTorso = { 10, 0, 0 }, Head = { 15, 0, 0 }, RightUpperArm = { 150, 0, 25 }, LeftUpperArm = { 140, 0, -30 },
		RightUpperLeg = { 15, 0, 5 }, RightLowerLeg = { -25, 0, 0 }, LeftUpperLeg = { -10, 0, -5 }, LeftLowerLeg = { -30, 0, 0 } } },
} }
C.Cut_SwimReach = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- the hand shoots out for the pendant
	-- 0.1.224 re-block: the arm coils in first, shoots past the pendant, settles back as the fingers close
	{ t = 0, pose = { UpperTorso = { 10, 0, 0 }, RightUpperArm = { 150, 0, 25 }, LeftUpperArm = { 140, 0, -30 } } },
	{ t = 3 * F, pose = { UpperTorso = { 16, 10, 0 }, Head = { 6, 0, 0 }, RightUpperArm = { 125, 0, 30 }, RightLowerArm = { 70, 0, 0 },
		LeftUpperArm = { 150, 0, -30 }, RightUpperLeg = { 10, 0, 0 }, LeftUpperLeg = { -5, 0, 0 }, LeftLowerLeg = { -25, 0, 0 } } },
	{ t = 6 * F, pose = { UpperTorso = { -18, -24, 0 }, Head = { -18, 0, 0 }, RightUpperArm = { 92, 0, 2 }, RightLowerArm = { 0, 0, 0 },
		LeftUpperArm = { 165, 0, -38 }, RightUpperLeg = { -20, 0, 0 }, LeftUpperLeg = { 24, 0, 0 }, LeftLowerLeg = { -45, 0, 0 } } },
	{ t = 9 * F, pose = { UpperTorso = { -15, -20, 0 }, Head = { -15, 0, 0 }, RightUpperArm = { 98, 0, 5 }, RightLowerArm = { 20, 0, 0 },
		LeftUpperArm = { 160, 0, -35 }, RightUpperLeg = { -15, 0, 0 }, LeftUpperLeg = { 20, 0, 0 }, LeftLowerLeg = { -40, 0, 0 } } },
	{ t = 16 * F, pose = { UpperTorso = { -18, -25, 0 }, Head = { -18, 0, 0 }, RightUpperArm = { 95, 0, 5 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 155, 0, -35 }, RightUpperLeg = { -15, 0, 0 }, LeftUpperLeg = { 20, 0, 0 }, LeftLowerLeg = { -40, 0, 0 } } },
} }
C.Cut_Prone = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- washed up, face down (the actor itself is laid flat)
	{ t = 0, pose = { Head = { 0, 40, 0 }, RightUpperArm = { 25, 0, 25 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 160, 0, -20 },
		LeftLowerArm = { 15, 0, 0 }, RightUpperLeg = { 5, 0, 8 }, LeftUpperLeg = { -5, 0, -4 }, LeftLowerLeg = { -20, 0, 0 } } },
	{ t = 24 * F, pose = { Head = { 0, 40, 0 }, UpperTorso = { 2, 0, 0 }, RightUpperArm = { 25, 0, 25 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 160, 0, -20 },
		LeftLowerArm = { 15, 0, 0 }, RightUpperLeg = { 5, 0, 8 }, LeftUpperLeg = { -5, 0, -4 }, LeftLowerLeg = { -20, 0, 0 } } },
	{ t = 48 * F, pose = { Head = { 0, 40, 0 }, RightUpperArm = { 25, 0, 25 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 160, 0, -20 },
		LeftLowerArm = { 15, 0, 0 }, RightUpperLeg = { 5, 0, 8 }, LeftUpperLeg = { -5, 0, -4 }, LeftLowerLeg = { -20, 0, 0 } } },
} }
-- cutscenes v3 (owner 12 Dec, Castaway: "thrown overboard by the wave, not jumping; while sinking turn face-up and
-- drift down into the deep; a real washed-ashore pose"). preview = true until the Studio slot uploads them.
C.Cut_Flail = { rig = "R15", loop = true, priority = "Action", preview = true, length = 16 * F, keys = { -- tumbling through the air, limbs windmilling
	{ t = 0, pose = { UpperTorso = { 18, 0, 14 }, Head = { 22, 15, 0 }, RightUpperArm = { 160, 0, 55 }, RightLowerArm = { 25, 0, 0 },
		LeftUpperArm = { 60, 0, -80 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 55, 0, 20 }, RightLowerLeg = { -70, 0, 0 },
		LeftUpperLeg = { -25, 0, -18 }, LeftLowerLeg = { -35, 0, 0 } } },
	{ t = 8 * F, pose = { UpperTorso = { 24, 0, -12 }, Head = { 28, -15, 0 }, RightUpperArm = { 70, 0, 85 }, RightLowerArm = { 45, 0, 0 },
		LeftUpperArm = { 165, 0, -50 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { -20, 0, 20 }, RightLowerLeg = { -30, 0, 0 },
		LeftUpperLeg = { 60, 0, -15 }, LeftLowerLeg = { -80, 0, 0 } } },
	{ t = 16 * F, pose = { UpperTorso = { 18, 0, 14 }, Head = { 22, 15, 0 }, RightUpperArm = { 160, 0, 55 }, RightLowerArm = { 25, 0, 0 },
		LeftUpperArm = { 60, 0, -80 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 55, 0, 20 }, RightLowerLeg = { -70, 0, 0 },
		LeftUpperLeg = { -25, 0, -18 }, LeftLowerLeg = { -35, 0, 0 } } },
} }
-- lying on the back in the water (the actor is turned face-up by its spin keys): the drag of sinking lifts the limbs
-- toward the surface (= in front of the body), slack and swaying; the head lolls back
C.Cut_DriftUp = { rig = "R15", loop = true, priority = "Action", preview = true, length = 72 * F, keys = {
	{ t = 0, pose = { UpperTorso = { -6, 0, 0 }, Head = { -16, 6, 0 }, RightUpperArm = { 78, 0, 48 }, RightLowerArm = { 32, 0, 0 },
		LeftUpperArm = { 70, 0, -55 }, LeftLowerArm = { 26, 0, 0 }, RightUpperLeg = { 28, 0, 8 }, RightLowerLeg = { -38, 0, 0 },
		LeftUpperLeg = { 18, 0, -10 }, LeftLowerLeg = { -26, 0, 0 }, RightFoot = { -20, 0, 0 }, LeftFoot = { -15, 0, 0 } } },
	{ t = 36 * F, pose = { UpperTorso = { -2, 0, 3 }, Head = { -10, -6, 0 }, RightUpperArm = { 92, 0, 40 }, RightLowerArm = { 44, 0, 0 },
		LeftUpperArm = { 84, 0, -46 }, LeftLowerArm = { 36, 0, 0 }, RightUpperLeg = { 20, 0, 10 }, RightLowerLeg = { -30, 0, 0 },
		LeftUpperLeg = { 30, 0, -8 }, LeftLowerLeg = { -42, 0, 0 }, RightFoot = { -12, 0, 0 }, LeftFoot = { -24, 0, 0 } } },
	{ t = 72 * F, pose = { UpperTorso = { -6, 0, 0 }, Head = { -16, 6, 0 }, RightUpperArm = { 78, 0, 48 }, RightLowerArm = { 32, 0, 0 },
		LeftUpperArm = { 70, 0, -55 }, LeftLowerArm = { 26, 0, 0 }, RightUpperLeg = { 28, 0, 8 }, RightLowerLeg = { -38, 0, 0 },
		LeftUpperLeg = { 18, 0, -10 }, LeftLowerLeg = { -26, 0, 0 }, RightFoot = { -20, 0, 0 }, LeftFoot = { -15, 0, 0 } } },
} }
-- washed up face down (the actor is laid flat by rot -90): cheek on the sand, the near arm bent up by the face, the
-- far arm limp along the side, one knee drawn up; slow shallow breaths, a finger twitch at the end of each breath
C.Cut_WashedUp = { rig = "R15", loop = true, priority = "Action", preview = true, length = 72 * F, keys = {
	{ t = 0, pose = { Head = { -8, 72, 0 }, UpperTorso = { 0, 0, 0 }, RightUpperArm = { 165, 0, 38 }, RightLowerArm = { 95, 0, 0 },
		RightHand = { 0, 0, 10 }, LeftUpperArm = { -8, 0, -12 }, LeftLowerArm = { 12, 0, 0 }, RightUpperLeg = { 18, 0, 42 },
		RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -4, 0, -6 }, LeftLowerLeg = { -8, 0, 0 }, RightFoot = { 20, 0, 0 },
		LeftFoot = { 35, 0, 0 } } },
	{ t = 36 * F, pose = { Head = { -10, 72, 0 }, UpperTorso = { 3, 0, 0, 0, 0.04, 0 }, RightUpperArm = { 165, 0, 38 }, RightLowerArm = { 95, 0, 0 },
		RightHand = { 0, 0, 10 }, LeftUpperArm = { -8, 0, -12 }, LeftLowerArm = { 12, 0, 0 }, RightUpperLeg = { 18, 0, 42 },
		RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -4, 0, -6 }, LeftLowerLeg = { -8, 0, 0 }, RightFoot = { 20, 0, 0 },
		LeftFoot = { 35, 0, 0 } } },
	{ t = 60 * F, pose = { Head = { -8, 72, 0 }, UpperTorso = { 0, 0, 0 }, RightUpperArm = { 165, 0, 38 }, RightLowerArm = { 95, 0, 0 },
		RightHand = { 0, 0, 24 }, LeftUpperArm = { -8, 0, -12 }, LeftLowerArm = { 12, 0, 0 }, RightUpperLeg = { 18, 0, 42 },
		RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -4, 0, -6 }, LeftLowerLeg = { -8, 0, 0 }, RightFoot = { 20, 0, 0 },
		LeftFoot = { 35, 0, 0 } } },
	{ t = 72 * F, pose = { Head = { -8, 72, 0 }, UpperTorso = { 0, 0, 0 }, RightUpperArm = { 165, 0, 38 }, RightLowerArm = { 95, 0, 0 },
		RightHand = { 0, 0, 10 }, LeftUpperArm = { -8, 0, -12 }, LeftLowerArm = { 12, 0, 0 }, RightUpperLeg = { 18, 0, 42 },
		RightLowerLeg = { -45, 0, 0 }, LeftUpperLeg = { -4, 0, -6 }, LeftLowerLeg = { -8, 0, 0 }, RightFoot = { 20, 0, 0 },
		LeftFoot = { 35, 0, 0 } } },
} }
C.Cut_LeanLook = { rig = "R15", priority = "Action", length = 24 * F, keys = { -- Rowan bends over the castaway, lantern out
	{ t = 0, pose = { RightUpperArm = { 20, 0, 8 }, RightLowerArm = { 30, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -32, 0, 0 }, Head = { 15, 0, 0 }, RightUpperArm = { 55, 0, 12 }, RightLowerArm = { 35, 0, 0 },
		LeftUpperArm = { 15, 0, -10 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, RightLowerLeg = { -25, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -38, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 60, 0, 12 }, RightLowerArm = { 30, 0, 0 },
		LeftUpperArm = { 15, 0, -10 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 22, 0, 0 }, RightLowerLeg = { -28, 0, 0 } } },
} }
C.Cut_OfferHand = { rig = "R15", priority = "Action", length = 24 * F, keys = { -- "up you get": a hand held down
	{ t = 0, pose = { UpperTorso = { -38, 0, 0 }, Head = { 20, 0, 0 }, LeftUpperArm = { 30, 0, -10 }, LeftLowerArm = { 30, 0, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { -40, 10, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 85, 0, -8 }, RightLowerArm = { 15, 0, 0 },
		LeftUpperArm = { 30, 0, -10 }, LeftLowerArm = { 30, 0, 0 }, RightUpperLeg = { 22, 0, 0 }, RightLowerLeg = { -28, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -40, 10, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 80, 0, -8 }, RightLowerArm = { 22, 0, 0 },
		LeftUpperArm = { 30, 0, -10 }, LeftLowerArm = { 30, 0, 0 }, RightUpperLeg = { 22, 0, 0 }, RightLowerLeg = { -28, 0, 0 } } },
} }

-- ===== C2 Marine Cadet (Plan-OriginCutscenes 2.2) =====
C.Cut_Bugle = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- the morning call
	{ t = 0, pose = { UpperTorso = { 6, 0, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 85, 0, -12 }, RightLowerArm = { 115, 0, 0 },
		LeftUpperArm = { -10, 0, 18 }, LeftLowerArm = { 70, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { 9, 0, 0 }, Head = { 18, 0, 0 }, RightUpperArm = { 88, 0, -12 }, RightLowerArm = { 118, 0, 0 },
		LeftUpperArm = { -10, 0, 18 }, LeftLowerArm = { 70, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.05, 0 } } },
	{ t = 48 * F, pose = { UpperTorso = { 6, 0, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 85, 0, -12 }, RightLowerArm = { 115, 0, 0 },
		LeftUpperArm = { -10, 0, 18 }, LeftLowerArm = { 70, 0, 0 } } },
} }
local DRILL_UP = { UpperTorso = { 6, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 165, 0, 8 }, RightLowerArm = { 35, 0, 0 },
	LeftUpperArm = { 8, 0, -8 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 12, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } }
local DRILL_DOWN = { UpperTorso = { -14, 0, 0 }, Head = { -4, 0, 0 }, RightUpperArm = { 62, 0, 4 }, RightLowerArm = { 4, 0, 0 },
	LeftUpperArm = { -18, 0, -8 }, LeftLowerArm = { 25, 0, 0 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -25, 0, 0 },
	LeftUpperLeg = { -16, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.25, -0.3 } }
C.Cut_DrillStrike = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- baton drill, strike on 6
	{ t = 0, pose = DRILL_UP }, { t = 6 * F, pose = DRILL_DOWN }, { t = 12 * F, pose = DRILL_DOWN }, { t = 24 * F, pose = DRILL_UP },
} }
C.Cut_DrillLate = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- one beat behind the line
	{ t = 0, pose = DRILL_UP }, { t = 6 * F, pose = with(DRILL_UP, { Head = { 6, -25, 0 } }) },
	{ t = 11 * F, pose = DRILL_DOWN }, { t = 16 * F, pose = DRILL_DOWN }, { t = 24 * F, pose = DRILL_UP },
} }
local ATTENTION = { UpperTorso = { 5, 0, 0 }, Head = { 5, 0, 0 }, RightUpperArm = { 0, 0, -3 }, LeftUpperArm = { 0, 0, 3 },
	RightLowerArm = { 5, 0, 0 }, LeftLowerArm = { 5, 0, 0 } }
C.Cut_Attention = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- stand straight
	{ t = 0, pose = ATTENTION }, { t = 24 * F, pose = with(ATTENTION, { UpperTorso = { 6, 0, 0 } }) }, { t = 48 * F, pose = ATTENTION },
} }
local BEHIND = { RightUpperArm = { -28, 0, -12 }, RightLowerArm = { 70, 0, 0 }, LeftUpperArm = { -28, 0, 12 }, LeftLowerArm = { 70, 0, 0 } }
C.Cut_Inspect = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- hands behind the back, leaning in
	{ t = 0, pose = with(BEHIND, { UpperTorso = { -10, 0, 0 }, Head = { -4, 0, 0 } }) },
	{ t = 24 * F, pose = with(BEHIND, { UpperTorso = { -14, 0, 0 }, Head = { -6, 8, 0 } }) },
	{ t = 48 * F, pose = with(BEHIND, { UpperTorso = { -10, 0, 0 }, Head = { -4, 0, 0 } }) },
} }
C.Cut_Stamp = { rig = "R15", priority = "Action", length = 36 * F, strike = 12 * F, keys = { -- the seal comes down on 12
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 }, Head = { -12, 0, 0 }, RightUpperArm = { 70, 0, 6 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 35, 0, -6 }, LeftLowerArm = { 50, 0, 0 } } },
	{ t = 8 * F, pose = { UpperTorso = { -6, 0, 0 }, Head = { -10, 0, 0 }, RightUpperArm = { 120, 0, 8 }, RightLowerArm = { 80, 0, 0 },
		LeftUpperArm = { 35, 0, -6 }, LeftLowerArm = { 50, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -24, 0, 0 }, Head = { -16, 0, 0 }, RightUpperArm = { 58, 0, 4 }, RightLowerArm = { 38, 0, 0 },
		LeftUpperArm = { 35, 0, -6 }, LeftLowerArm = { 50, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.1, 0 } } },
	{ t = 22 * F, pose = { UpperTorso = { -24, 0, 0 }, Head = { -16, 0, 0 }, RightUpperArm = { 58, 0, 4 }, RightLowerArm = { 38, 0, 0 },
		LeftUpperArm = { 35, 0, -6 }, LeftLowerArm = { 50, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.1, 0 } } },
	{ t = 36 * F, pose = { UpperTorso = { -12, 0, 0 }, Head = { -8, 0, 0 }, RightUpperArm = { 80, 0, 6 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 35, 0, -6 }, LeftLowerArm = { 50, 0, 0 } } },
} }
C.Cut_Give = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- the orders held out
	{ t = 0, pose = { RightUpperArm = { 40, 0, 4 }, RightLowerArm = { 50, 0, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { -12, 0, 0 }, RightUpperArm = { 82, 0, 2 }, RightLowerArm = { 8, 0, 0 } } },
	{ t = 16 * F, pose = { UpperTorso = { -12, 0, 0 }, RightUpperArm = { 84, 0, 2 }, RightLowerArm = { 6, 0, 0 } } },
} }
C.Cut_Receive = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- reaching for them
	-- 0.1.224 re-block: the hand draws back a little, reaches a touch too far, settles as it takes hold
	{ t = 0, pose = ATTENTION },
	{ t = 3 * F, pose = with(ATTENTION, { UpperTorso = { 3, 0, 0 }, Head = { 2, 0, 0 }, RightUpperArm = { -8, 0, 4 }, RightLowerArm = { 30, 0, 0 } }) },
	{ t = 9 * F, pose = { UpperTorso = { -12, 4, 0 }, Head = { -7, 0, 0 }, RightUpperArm = { 84, 0, -2 }, RightLowerArm = { 8, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -9, 2, 0 }, Head = { -5, 0, 0 }, RightUpperArm = { 73, 0, 0 }, RightLowerArm = { 22, 0, 0 } } },
	{ t = 16 * F, pose = { UpperTorso = { -10, 0, 0 }, Head = { -4, 0, 0 }, RightUpperArm = { 76, 0, 0 }, RightLowerArm = { 18, 0, 0 } } },
} }
C.Cut_Startle = { rig = "R15", priority = "Action", length = 12 * F, keys = { -- whoa! (the gull)
	-- 0.1.224 re-block: a flinch in (shoulders up, head ducks) before the jolt back, which overshoots and settles
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 }, RightUpperArm = { 76, 0, 0 }, RightLowerArm = { 18, 0, 0 } } },
	{ t = 2 * F, pose = { UpperTorso = { -16, 0, 0 }, Head = { -10, 0, 0 }, RightUpperArm = { 60, 0, 8 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 20, 0, -12 }, LeftLowerArm = { 40, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -0.15, 0 } } },
	{ t = 5 * F, pose = { UpperTorso = { 18, 0, 0 }, Head = { 26, 0, 0 }, RightUpperArm = { 138, 0, 32 }, RightLowerArm = { 38, 0, 0 },
		LeftUpperArm = { 118, 0, -38 }, LeftLowerArm = { 42, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0.05, 0.3 } } },
	{ t = 8 * F, pose = { UpperTorso = { 9, 0, 0 }, Head = { 21, 0, 0 }, RightUpperArm = { 118, 0, 26 }, RightLowerArm = { 46, 0, 0 },
		LeftUpperArm = { 98, 0, -28 }, LeftLowerArm = { 50, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0, 0.25 } } },
	{ t = 12 * F, pose = { UpperTorso = { 10, 0, 0 }, Head = { 24, 0, 0 }, RightUpperArm = { 120, 0, 28 }, RightLowerArm = { 45, 0, 0 },
		LeftUpperArm = { 100, 0, -30 }, LeftLowerArm = { 50, 0, 0 }, LowerTorso = { 0, 0, 0, 0, 0, 0.25 } } },
} }
local PALM = { UpperTorso = { -12, 0, 0 }, RightUpperArm = { 105, 0, -28 }, RightLowerArm = { 128, 0, 0 },
	LeftUpperArm = { -18, 0, 14 }, LeftLowerArm = { 60, 0, 0 } }
C.Cut_Facepalm = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- ...cadet.
	{ t = 0, pose = with(PALM, { Head = { -22, -10, 0 } }) }, { t = 12 * F, pose = with(PALM, { Head = { -22, 10, 0 } }) },
	{ t = 24 * F, pose = with(PALM, { Head = { -24, -10, 0 } }) }, { t = 36 * F, pose = with(PALM, { Head = { -22, 10, 0 } }) },
	{ t = 48 * F, pose = with(PALM, { Head = { -22, -10, 0 } }) },
} }
C.Cut_Leap = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- the jump for the gull (held from 16)
	-- 0.1.224 re-block: deeper load (arms swing back), full extension off the toes, the reach overshoots, legs tuck after
	{ t = 0, pose = { UpperTorso = { -20, 0, 0 }, RightUpperArm = { -30, 0, 10 }, LeftUpperArm = { -30, 0, -10 },
		RightUpperLeg = { 45, 0, 0 }, RightLowerLeg = { -80, 0, 0 }, LeftUpperLeg = { 30, 0, 0 }, LeftLowerLeg = { -60, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.7, 0 } } },
	{ t = 3 * F, pose = { UpperTorso = { -28, 0, 0 }, Head = { 10, 0, 0 }, RightUpperArm = { -48, 0, 12 }, LeftUpperArm = { -46, 0, -12 },
		RightUpperLeg = { 55, 0, 0 }, RightLowerLeg = { -95, 0, 0 }, LeftUpperLeg = { 40, 0, 0 }, LeftLowerLeg = { -75, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.95, 0 } } },
	{ t = 7 * F, pose = { UpperTorso = { 6, 0, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 155, 0, 12 }, LeftUpperArm = { 70, 0, -28 },
		RightUpperLeg = { -18, 0, 0 }, RightLowerLeg = { -5, 0, 0 }, LeftUpperLeg = { 12, 0, 0 }, LeftLowerLeg = { -20, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, 0.15, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { 13, 0, 0 }, Head = { 30, 0, 0 }, RightUpperArm = { 178, 0, 16 }, RightLowerArm = { 4, 0, 0 },
		LeftUpperArm = { 52, 0, -44 }, LeftLowerArm = { 24, 0, 0 }, RightUpperLeg = { 25, 0, 0 }, RightLowerLeg = { -45, 0, 0 },
		LeftUpperLeg = { -20, 0, 0 }, LeftLowerLeg = { -35, 0, 0 } } },
	{ t = 16 * F, pose = { UpperTorso = { 10, 0, 0 }, Head = { 28, 0, 0 }, RightUpperArm = { 172, 0, 14 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { 45, 0, -50 }, LeftLowerArm = { 30, 0, 0 }, RightUpperLeg = { 50, 0, 0 }, RightLowerLeg = { -75, 0, 0 },
		LeftUpperLeg = { -30, 0, 0 }, LeftLowerLeg = { -45, 0, 0 } } },
} }

-- ===== C2 Bounty Hunter (Plan-OriginCutscenes 2.3) =====
local SIT = { LowerTorso = { 0, 0, 0, 0, -1.25, 0 }, RightUpperLeg = { 82, 0, 4 }, LeftUpperLeg = { 82, 0, -4 },
	RightLowerLeg = { -78, 0, 0 }, LeftLowerLeg = { -78, 0, 0 } }
C.Cut_Row = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- pulling the oars (sat, facing the stern)
	{ t = 0, pose = with(SIT, { UpperTorso = { -24, 0, 0 }, RightUpperArm = { 85, 0, 18 }, LeftUpperArm = { 85, 0, -18 },
		RightLowerArm = { 5, 0, 0 }, LeftLowerArm = { 5, 0, 0 } }) },
	{ t = 12 * F, pose = with(SIT, { UpperTorso = { 16, 0, 0 }, Head = { -8, 0, 0 }, RightUpperArm = { 40, 0, 22 }, LeftUpperArm = { 40, 0, -22 },
		RightLowerArm = { 95, 0, 0 }, LeftLowerArm = { 95, 0, 0 } }) },
	{ t = 24 * F, pose = with(SIT, { UpperTorso = { -24, 0, 0 }, RightUpperArm = { 85, 0, 18 }, LeftUpperArm = { 85, 0, -18 },
		RightLowerArm = { 5, 0, 0 }, LeftLowerArm = { 5, 0, 0 } }) },
} }
C.Cut_Haggle = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- talking prices, one hand busy
	{ t = 0, pose = { UpperTorso = { -6, 8, 0 }, Head = { 0, 10, 0 }, RightUpperArm = { 45, 0, 12 }, RightLowerArm = { 75, 0, 0 },
		LeftUpperArm = { 5, 0, -6 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -8, 0, 0 }, Head = { 4, -6, 0 }, RightUpperArm = { 60, 25, 22 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 5, 0, -6 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -6, 8, 0 }, Head = { 0, 10, 0 }, RightUpperArm = { 40, -15, 8 }, RightLowerArm = { 85, 0, 0 },
		LeftUpperArm = { 5, 0, -6 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 36 * F, pose = { UpperTorso = { -9, 4, 0 }, Head = { -4, 4, 0 }, RightUpperArm = { 55, 10, 18 }, RightLowerArm = { 70, 0, 0 },
		LeftUpperArm = { 5, 0, -6 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 48 * F, pose = { UpperTorso = { -6, 8, 0 }, Head = { 0, 10, 0 }, RightUpperArm = { 45, 0, 12 }, RightLowerArm = { 75, 0, 0 },
		LeftUpperArm = { 5, 0, -6 }, LeftLowerArm = { 20, 0, 0 } } },
} }
C.Cut_Point = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- "that one"
	{ t = 0, pose = { UpperTorso = { -4, -10, 0 }, RightUpperArm = { 88, 0, 4 }, RightLowerArm = { 4, 0, 0 }, LeftUpperArm = { -15, 0, 12 }, LeftLowerArm = { 55, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -6, -14, 0 }, RightUpperArm = { 92, 0, 0 }, RightLowerArm = { 2, 0, 0 }, LeftUpperArm = { -15, 0, 12 }, LeftLowerArm = { 55, 0, 0 } } },
	{ t = 48 * F, pose = { UpperTorso = { -4, -10, 0 }, RightUpperArm = { 88, 0, 4 }, RightLowerArm = { 4, 0, 0 }, LeftUpperArm = { -15, 0, 12 }, LeftLowerArm = { 55, 0, 0 } } },
} }
local CROSSED = { RightUpperArm = { 42, 0, -24 }, RightLowerArm = { 105, 0, 0 }, LeftUpperArm = { 38, 0, 24 }, LeftLowerArm = { 105, 0, 0 } }
C.Cut_ArmsCrossed = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- arms folded, unimpressed
	{ t = 0, pose = with(CROSSED, { UpperTorso = { 4, 0, 0 }, Head = { -4, 0, 0 } }) },
	{ t = 24 * F, pose = with(CROSSED, { UpperTorso = { 6, 0, 0 }, Head = { -2, -8, 0 } }) },
	{ t = 48 * F, pose = with(CROSSED, { UpperTorso = { 4, 0, 0 }, Head = { -4, 0, 0 } }) },
} }
C.Cut_CountCoins = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- sat at the table sliding coins
	{ t = 0, pose = with(SIT, { UpperTorso = { -18, 0, 0 }, Head = { -22, 0, 0 }, RightUpperArm = { 50, -10, 8 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 45, 0, -8 }, LeftLowerArm = { 70, 0, 0 } }) },
	{ t = 12 * F, pose = with(SIT, { UpperTorso = { -18, 0, 0 }, Head = { -22, 0, 0 }, RightUpperArm = { 55, 15, 4 }, RightLowerArm = { 45, 0, 0 },
		LeftUpperArm = { 45, 0, -8 }, LeftLowerArm = { 70, 0, 0 } }) },
	{ t = 24 * F, pose = with(SIT, { UpperTorso = { -18, 0, 0 }, Head = { -22, 0, 0 }, RightUpperArm = { 50, -10, 8 }, RightLowerArm = { 60, 0, 0 },
		LeftUpperArm = { 45, 0, -8 }, LeftLowerArm = { 70, 0, 0 } }) },
} }
local GRIN = with(SIT, { UpperTorso = { -20, 0, 0 }, Head = { 12, 0, 0 }, RightUpperArm = { 68, 0, 12 }, RightLowerArm = { 75, 0, 0 },
	LeftUpperArm = { 68, 0, -12 }, LeftLowerArm = { 75, 0, 0 } })
C.Cut_Grin = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- elbows on the table, a low laugh
	{ t = 0, pose = GRIN },
	{ t = 6 * F, pose = with(GRIN, { UpperTorso = { -22, 0, 0 }, Head = { 14, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -1.2, 0 } }) },
	{ t = 12 * F, pose = GRIN },
	{ t = 18 * F, pose = with(GRIN, { UpperTorso = { -22, 0, 0 }, Head = { 14, 0, 0 }, LowerTorso = { 0, 0, 0, 0, -1.2, 0 } }) },
	{ t = 24 * F, pose = GRIN },
} }
C.Cut_Hammer = { rig = "R15", priority = "Action", length = 24 * F, strike = 14 * F, keys = { -- nails a poster up, blow on 14
	{ t = 0, pose = { UpperTorso = { -6, 10, 0 }, LeftUpperArm = { 100, 0, 10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperArm = { 95, 0, 15 }, RightLowerArm = { 70, 0, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { 2, 14, 0 }, Head = { 6, 0, 0 }, LeftUpperArm = { 100, 0, 10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperArm = { 150, 0, 20 }, RightLowerArm = { 80, 0, 0 } } },
	{ t = 14 * F, pose = { UpperTorso = { -10, 4, 0 }, LeftUpperArm = { 100, 0, 10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperArm = { 92, 0, 10 }, RightLowerArm = { 20, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -6, 4, 0 }, LeftUpperArm = { 40, 0, -6 }, LeftLowerArm = { 30, 0, 0 }, RightUpperArm = { 60, 0, 10 }, RightLowerArm = { 50, 0, 0 } } },
} }
C.Cut_TakePoster = { rig = "R15", priority = "Action", length = 24 * F, keys = { -- reaches past Gaff, tears it off (left hand)
	-- 0.1.224 re-block: weight shifts first, the reach overshoots onto the paper, a sharp yank (the tear), then the read
	{ t = 0, pose = { LeftUpperArm = { 5, 0, -5 } } },
	{ t = 4 * F, pose = { UpperTorso = { 2, 8, 0 }, Head = { 2, -6, 0 }, LeftUpperArm = { -6, 0, -8 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { -11, -19, 0 }, Head = { 5, -12, 0 }, LeftUpperArm = { 108, 0, -12 }, LeftLowerArm = { 0, 0, 0 } } },
	{ t = 13 * F, pose = { UpperTorso = { -8, -15, 0 }, Head = { 4, -10, 0 }, LeftUpperArm = { 100, 0, -12 }, LeftLowerArm = { 10, 0, 0 } } },
	{ t = 16 * F, ease = "Linear", pose = { UpperTorso = { 6, -2, 0 }, Head = { -4, -4, 0 }, LeftUpperArm = { 66, 0, -14 }, LeftLowerArm = { 45, 0, 0 } } },
	{ t = 19 * F, pose = { UpperTorso = { 0, -6, 0 }, Head = { -12, 0, 0 }, LeftUpperArm = { 52, 0, -10 }, LeftLowerArm = { 75, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { 2, -5, 0 }, Head = { -10, 0, 0 }, LeftUpperArm = { 55, 0, -10 }, LeftLowerArm = { 70, 0, 0 } } },
} }

-- ===== C2 Outlaw (Plan-OriginCutscenes 2.4) =====
local CHAINED = with(SIT, { UpperTorso = { -16, 0, 0 }, Head = { -16, 0, 0 }, RightUpperArm = { 38, 0, -14 }, RightLowerArm = { 45, 0, 0 },
	LeftUpperArm = { 38, 0, 14 }, LeftLowerArm = { 45, 0, 0 } })
C.Cut_SitChained = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- slumped on the bench, cuffed hands between the knees
	{ t = 0, pose = CHAINED },
	{ t = 24 * F, pose = with(CHAINED, { UpperTorso = { -14, 0, 0 }, Head = { -13, 4, 0 } }) },
	{ t = 48 * F, pose = CHAINED },
} }
C.Cut_SitGlare = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- head up: a hard look at the jailer
	-- 0.1.224: the loop comes back to its first pose (it jumped every 24 frames)
	{ t = 0, pose = with(CHAINED, { UpperTorso = { -10, 0, 0 }, Head = { 8, 0, 0 } }) },
	{ t = 12 * F, pose = with(CHAINED, { UpperTorso = { -10, 0, 0 }, Head = { 9, -3, 0 } }) },
	{ t = 24 * F, pose = with(CHAINED, { UpperTorso = { -10, 0, 0 }, Head = { 8, 0, 0 } }) },
} }
local FALLEN = { LowerTorso = { 18, 0, 0, 0, -2.0, 0.5 }, UpperTorso = { 14, 0, -8 }, Head = { -10, 15, 0 }, RightUpperArm = { -20, 0, 30 },
	LeftUpperArm = { -15, 0, -35 }, RightUpperLeg = { 75, 0, 8 }, LeftUpperLeg = { 60, 0, -10 }, RightLowerLeg = { -25, 0, 0 }, LeftLowerLeg = { -40, 0, 0 } }
C.Cut_FallBack = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- thrown back by the crash, down against the bars
	{ t = 0, pose = { UpperTorso = { 4, 0, 0 } } },
	{ t = 5 * F, pose = { LowerTorso = { 10, 0, -10, 0, -0.4, 0.3 }, UpperTorso = { 22, 0, -14 }, Head = { 20, 0, 0 }, RightUpperArm = { 130, 0, 50 },
		LeftUpperArm = { 110, 0, -45 }, RightUpperLeg = { 30, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } } },
	{ t = 16 * F, pose = FALLEN },
} }
C.Cut_SitFallen = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- out cold for a moment
	-- 0.1.224: the loop comes back to its first pose (it jumped every 24 frames)
	{ t = 0, pose = FALLEN },
	{ t = 12 * F, pose = with(FALLEN, { Head = { -14, 12, 0 } }) },
	{ t = 24 * F, pose = FALLEN },
} }
C.Cut_GetUp = { rig = "R15", priority = "Action", length = 20 * F, keys = { -- back on his feet, shaking it off
	{ t = 0, pose = FALLEN },
	{ t = 10 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.2, 0 }, UpperTorso = { -30, 0, 0 }, Head = { 10, 0, 0 }, RightUpperLeg = { 80, 0, 0 },
		RightLowerLeg = { -90, 0, 0 }, LeftUpperLeg = { 20, 0, 0 }, LeftLowerLeg = { -60, 0, 0 }, RightUpperArm = { 30, 0, 10 }, LeftUpperArm = { 20, 0, -20 } } },
	{ t = 20 * F, pose = { UpperTorso = { -6, 0, 0 }, Head = { 4, 10, 0 }, RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 30, 0, 0 } } },
} }
C.Cut_BatonSwing = { rig = "R15", priority = "Action", length = 20 * F, strike = 8 * F, keys = { -- overhead swing, misses on 8
	{ t = 0, pose = { UpperTorso = { 6, 14, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 170, 0, 25 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 30, 0, -20 } } },
	{ t = 8 * F, pose = { UpperTorso = { -28, -8, 0 }, Head = { -10, 0, 0 }, RightUpperArm = { 45, 0, 8 }, RightLowerArm = { 5, 0, 0 },
		LeftUpperArm = { -20, 0, -20 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -30, 0, 0 } } },
	{ t = 20 * F, pose = { UpperTorso = { -24, -10, 0 }, Head = { -6, 0, 0 }, RightUpperArm = { 35, 0, 8 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { -20, 0, -20 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -30, 0, 0 } } },
} }
C.Cut_Counter = { rig = "R15", priority = "Action", length = 30 * F, strike = 18 * F, keys = { -- duck under the swing, rising uppercut on 18
	-- 0.1.224 re-block: the guard tightens as the baton comes (4), the duck (8), the coil (14), the uppercut on 18 rises
	-- past the target (21: up on the toes), then drops back to the finish
	{ t = 0, pose = { UpperTorso = { -6, 0, 0 }, RightUpperArm = { 40, 0, 10 }, RightLowerArm = { 90, 0, 0 }, LeftUpperArm = { 50, 0, -10 }, LeftLowerArm = { 100, 0, 0 } } },
	{ t = 4 * F, pose = { LowerTorso = { 0, 0, 0, 0, -0.2, 0 }, UpperTorso = { -10, 0, 4 }, Head = { -6, 0, 0 }, RightUpperArm = { 52, 0, 14 }, RightLowerArm = { 105, 0, 0 },
		LeftUpperArm = { 62, 0, -12 }, LeftLowerArm = { 112, 0, 0 } } },
	{ t = 8 * F, pose = { LowerTorso = { 0, 0, 0, -0.6, -1.0, 0 }, UpperTorso = { -30, 0, 22 }, Head = { 0, 0, -10 }, RightUpperArm = { 30, 0, 20 },
		RightLowerArm = { 110, 0, 0 }, LeftUpperArm = { 60, 0, -10 }, LeftLowerArm = { 110, 0, 0 }, RightUpperLeg = { 50, 0, 0 }, RightLowerLeg = { -60, 0, 0 },
		LeftUpperLeg = { 30, 0, 0 }, LeftLowerLeg = { -50, 0, 0 } } },
	{ t = 14 * F, ease = "Linear", pose = { LowerTorso = { 0, 0, 0, -0.3, -0.8, 0 }, UpperTorso = { -22, 24, 10 }, RightUpperArm = { 15, 0, 15 }, RightLowerArm = { 125, 0, 0 },
		LeftUpperArm = { 60, 0, -10 }, LeftLowerArm = { 110, 0, 0 }, RightUpperLeg = { 45, 0, 0 }, RightLowerLeg = { -55, 0, 0 } } },
	{ t = 18 * F, pose = { LowerTorso = { 0, 0, 0, 0, 0.2, 0 }, UpperTorso = { 12, -25, 0 }, Head = { 10, 0, 0 }, RightUpperArm = { 165, 0, 5 },
		RightLowerArm = { 25, 0, 0 }, LeftUpperArm = { 20, 0, -25 }, LeftLowerArm = { 90, 0, 0 }, LeftUpperLeg = { -15, 0, 0 } } },
	{ t = 21 * F, pose = { LowerTorso = { 0, 0, 0, 0, 0.35, 0 }, UpperTorso = { 16, -30, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 176, 0, 4 },
		RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 14, 0, -28 }, LeftLowerArm = { 95, 0, 0 }, LeftUpperLeg = { -18, 0, 0 } } },
	{ t = 30 * F, pose = { UpperTorso = { 6, -18, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 140, 0, 8 }, RightLowerArm = { 35, 0, 0 },
		LeftUpperArm = { 20, 0, -25 }, LeftLowerArm = { 90, 0, 0 } } },
} }
C.Cut_Knocked = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- chin up, flat on his back
	{ t = 0, pose = { UpperTorso = { -24, -10, 0 }, RightUpperArm = { 35, 0, 8 } } },
	{ t = 4 * F, pose = { LowerTorso = { 20, 0, 0, 0, 0.1, 0.4 }, UpperTorso = { 25, 0, 0 }, Head = { 40, 0, 0 }, RightUpperArm = { 120, 0, 60 },
		LeftUpperArm = { 100, 0, -60 }, RightUpperLeg = { 25, 0, 0 } } },
	{ t = 16 * F, pose = { LowerTorso = { 80, 0, 0, 0, -2.3, 1.4 }, UpperTorso = { 6, 0, 0 }, Head = { 10, 15, 0 }, RightUpperArm = { 160, 0, 40 },
		LeftUpperArm = { 150, 0, -40 }, RightUpperLeg = { 20, 0, 6 }, LeftUpperLeg = { 30, 0, -6 }, LeftLowerLeg = { -30, 0, 0 } } },
} }
C.Cut_ReachKeys = { rig = "R15", priority = "Action", length = 18 * F, keys = { -- down on one knee, an arm through the bars
	-- 0.1.224 re-block: the knee goes down in two beats (a small bounce at the bottom), the arm stretches, then hooks the ring
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 } } },
	{ t = 4 * F, pose = { LowerTorso = { 0, 0, 0, 0, -0.7, 0 }, UpperTorso = { -24, 0, 0 }, Head = { 8, 0, 0 }, RightUpperArm = { 30, 0, 5 },
		RightLowerArm = { 30, 0, 0 }, RightUpperLeg = { 45, 0, 0 }, RightLowerLeg = { -50, 0, 0 }, LeftUpperLeg = { -5, 0, 0 }, LeftLowerLeg = { -45, 0, 0 } } },
	{ t = 8 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.72, 0 }, UpperTorso = { -48, 0, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 62, 0, 5 },
		RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 20, 0, -15 }, RightUpperLeg = { 85, 0, 0 }, RightLowerLeg = { -95, 0, 0 },
		LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
	{ t = 11 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.6, 0 }, UpperTorso = { -45, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 76, 0, 5 },
		RightLowerArm = { 2, 0, 0 }, LeftUpperArm = { 20, 0, -15 }, RightUpperLeg = { 85, 0, 0 }, RightLowerLeg = { -95, 0, 0 },
		LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
	{ t = 18 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.6, 0 }, UpperTorso = { -40, 0, 0 }, Head = { 18, 0, 0 }, RightUpperArm = { 40, 0, 5 },
		RightLowerArm = { 60, 0, 0 }, LeftUpperArm = { 20, 0, -15 }, RightUpperLeg = { 85, 0, 0 }, RightLowerLeg = { -95, 0, 0 },
		LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
} }
C.Cut_Unlock = { rig = "R15", loop = true, priority = "Action", length = 12 * F, keys = { -- the key in the lock, a twist
	{ t = 0, pose = { UpperTorso = { -12, 0, 0 }, Head = { -14, 0, 0 }, RightUpperArm = { 70, 0, 12 }, RightLowerArm = { 55, 0, 0 },
		LeftUpperArm = { 60, 0, -16 }, LeftLowerArm = { 65, 0, 0 } } },
	{ t = 6 * F, pose = { UpperTorso = { -12, 0, 0 }, Head = { -14, 0, 0 }, RightUpperArm = { 70, 20, 12 }, RightLowerArm = { 55, 0, 0 },
		LeftUpperArm = { 60, 0, -16 }, LeftLowerArm = { 65, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { -12, 0, 0 }, Head = { -14, 0, 0 }, RightUpperArm = { 70, 0, 12 }, RightLowerArm = { 55, 0, 0 },
		LeftUpperArm = { 60, 0, -16 }, LeftLowerArm = { 65, 0, 0 } } },
} }
C.Cut_LookOut = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- a hand over the eyes against the rain
	{ t = 0, pose = { UpperTorso = { -4, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 125, 0, -30 }, RightLowerArm = { 95, 0, 0 },
		LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -6, 6, 0 }, Head = { 6, 8, 0 }, RightUpperArm = { 128, 0, -30 }, RightLowerArm = { 95, 0, 0 },
		LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } } },
	{ t = 48 * F, pose = { UpperTorso = { -4, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 125, 0, -30 }, RightLowerArm = { 95, 0, 0 },
		LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } } },
} }
C.Cut_LanternWave = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- lantern up high, "this way"
	{ t = 0, pose = { UpperTorso = { 4, 10, 0 }, Head = { 6, 10, 0 }, RightUpperArm = { 150, 0, 15 }, RightLowerArm = { 15, 0, 0 },
		LeftUpperArm = { 90, 0, -60 }, LeftLowerArm = { 60, 0, 0 } } },
	{ t = 12 * F, pose = { UpperTorso = { 4, 14, 0 }, Head = { 6, 12, 0 }, RightUpperArm = { 155, 0, 12 }, RightLowerArm = { 12, 0, 0 },
		LeftUpperArm = { 95, 0, -30 }, LeftLowerArm = { 100, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { 4, 10, 0 }, Head = { 6, 10, 0 }, RightUpperArm = { 150, 0, 15 }, RightLowerArm = { 15, 0, 0 },
		LeftUpperArm = { 90, 0, -60 }, LeftLowerArm = { 60, 0, 0 } } },
} }
C.Cut_Throw = { rig = "R15", priority = "Action", length = 24 * F, strike = 14 * F, keys = { -- crumple it, then over the shoulder into the sea (release on 14)
	-- 0.1.224 re-block: two squeezes on the paper, a wind-up that keeps loading to 11, release on 14, follow-through
	-- past the throw (17), then the settle
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 }, Head = { -18, 0, 0 }, RightUpperArm = { 55, 0, 15 }, RightLowerArm = { 80, 0, 0 },
		LeftUpperArm = { 55, 0, -15 }, LeftLowerArm = { 80, 0, 0 } } },
	{ t = 4 * F, pose = { UpperTorso = { -14, 0, 0 }, Head = { -22, 0, 0 }, RightUpperArm = { 50, 0, 8 }, RightLowerArm = { 95, 0, 0 },
		LeftUpperArm = { 50, 0, -8 }, LeftLowerArm = { 95, 0, 0 } } },
	{ t = 8 * F, pose = { UpperTorso = { 14, 25, 0 }, Head = { 6, -10, 0 }, RightUpperArm = { 160, 0, 30 }, RightLowerArm = { 70, 0, 0 },
		LeftUpperArm = { 70, 0, -20 }, LeftLowerArm = { 20, 0, 0 }, LeftUpperLeg = { 25, 0, 0 }, RightUpperLeg = { -20, 0, 0 } } },
	{ t = 11 * F, ease = "Linear", pose = { UpperTorso = { 18, 32, 0 }, Head = { 4, -14, 0 }, RightUpperArm = { 172, 0, 34 }, RightLowerArm = { 80, 0, 0 },
		LeftUpperArm = { 78, 0, -18 }, LeftLowerArm = { 15, 0, 0 }, LeftUpperLeg = { 28, 0, 0 }, RightUpperLeg = { -22, 0, 0 } } },
	{ t = 14 * F, pose = { UpperTorso = { -20, -25, 0 }, Head = { 8, 10, 0 }, RightUpperArm = { 80, 0, 5 }, RightLowerArm = { 5, 0, 0 },
		LeftUpperArm = { 10, 0, -30 }, LeftLowerArm = { 30, 0, 0 }, LeftUpperLeg = { 30, 0, 0 }, LeftLowerLeg = { -20, 0, 0 }, RightUpperLeg = { -25, 0, 0 } } },
	{ t = 17 * F, pose = { UpperTorso = { -26, -31, 0 }, Head = { 12, 12, 0 }, RightUpperArm = { 50, 0, 2 }, RightLowerArm = { 8, 0, 0 },
		LeftUpperArm = { 0, 0, -32 }, LeftLowerArm = { 34, 0, 0 }, LeftUpperLeg = { 32, 0, 0 }, LeftLowerLeg = { -24, 0, 0 }, RightUpperLeg = { -26, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -10, -15, 0 }, Head = { 10, 6, 0 }, RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 20, 0, 0 },
		LeftUpperArm = { 5, 0, -15 }, LeftLowerArm = { 30, 0, 0 } } },
} }

-- ===== C2 Relic Seeker (Plan-OriginCutscenes 2.5) =====
local STUDY = with(SIT, { UpperTorso = { -22, 0, 0 }, Head = { -26, 0, 0 }, RightUpperArm = { 62, -8, 8 }, RightLowerArm = { 40, 0, 0 },
	LeftUpperArm = { 50, 0, -10 }, LeftLowerArm = { 50, 0, 0 } })
C.Cut_Study = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- bent over the rubbing, the glass sliding along a line
	{ t = 0, pose = STUDY },
	{ t = 24 * F, pose = with(STUDY, { RightUpperArm = { 60, 14, 8 }, Head = { -26, 6, 0 } }) },
	{ t = 48 * F, pose = STUDY },
} }
local WRITE = with(SIT, { UpperTorso = { -20, 0, 0 }, Head = { -24, -8, 0 }, RightUpperArm = { 48, 0, 6 }, RightLowerArm = { 70, 0, 0 },
	LeftUpperArm = { 45, 0, -8 }, LeftLowerArm = { 60, 0, 0 } })
C.Cut_Write = { rig = "R15", loop = true, priority = "Action", length = 12 * F, keys = { -- the quill scratching out a word
	{ t = 0, pose = WRITE },
	{ t = 6 * F, pose = with(WRITE, { RightUpperArm = { 50, 6, 6 }, RightLowerArm = { 74, 0, 0 } }) },
	{ t = 12 * F, pose = WRITE },
} }
C.Cut_SitSurprised = { rig = "R15", priority = "Action", length = 16 * F, keys = { -- head snaps up, eyes wide
	-- 0.1.224: no longer looped (the head snapped up again every 16 frames); the head dips into the snap, overshoots, settles
	{ t = 0, pose = STUDY },
	{ t = 2 * F, pose = with(STUDY, { Head = { -32, 0, 0 }, UpperTorso = { -25, 0, 0 } }) },
	{ t = 5 * F, pose = with(SIT, { UpperTorso = { 10, 0, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 26, 0, 26 }, RightLowerArm = { 46, 0, 0 },
		LeftUpperArm = { 26, 0, -26 }, LeftLowerArm = { 46, 0, 0 } }) },
	{ t = 9 * F, pose = with(SIT, { UpperTorso = { 5, 0, 0 }, Head = { 13, 0, 0 }, RightUpperArm = { 33, 0, 19 }, RightLowerArm = { 51, 0, 0 },
		LeftUpperArm = { 33, 0, -19 }, LeftLowerArm = { 51, 0, 0 } }) },
	{ t = 16 * F, pose = with(SIT, { UpperTorso = { 4, 0, 0 }, Head = { 12, 0, 0 }, RightUpperArm = { 34, 0, 18 }, RightLowerArm = { 50, 0, 0 },
		LeftUpperArm = { 34, 0, -18 }, LeftLowerArm = { 50, 0, 0 } }) },
} }
local POINTDOWN = { UpperTorso = { -30, 0, 0 }, Head = { -18, 0, 0 }, RightUpperArm = { 72, 0, 6 }, RightLowerArm = { 18, 0, 0 },
	LeftUpperArm = { -20, 0, -10 }, LeftLowerArm = { 60, 0, 0 } }
C.Cut_PointDown = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- leaning over the table: "that mark"
	{ t = 0, pose = POINTDOWN },
	{ t = 12 * F, pose = with(POINTDOWN, { RightUpperArm = { 66, 0, 6 } }) }, -- a tap
	{ t = 18 * F, pose = POINTDOWN },
	{ t = 34 * F, pose = with(POINTDOWN, { Head = { -14, 8, 0 } }) }, -- 0.1.224: back to the start by 48 (it jumped)
	{ t = 48 * F, pose = POINTDOWN },
} }
local SHIELD = { UpperTorso = { 6, 0, 0 }, Head = { -8, 0, 0 }, RightUpperArm = { 105, 0, -35 }, RightLowerArm = { 70, 0, 0 },
	LeftUpperArm = { 105, 0, 35 }, LeftLowerArm = { 70, 0, 0 }, RightUpperLeg = { -12, 0, 10 }, LeftUpperLeg = { 14, 0, -10 },
	LeftLowerLeg = { -20, 0, 0 } }
C.Cut_Shield = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- arms up, standing his ground in front of the table
	{ t = 0, pose = SHIELD },
	{ t = 12 * F, pose = with(SHIELD, { UpperTorso = { 10, 6, 0 } }) },
	{ t = 24 * F, pose = SHIELD },
} }
C.Cut_Sweep = { rig = "R15", loop = true, priority = "Action", length = 24 * F, keys = { -- one arm rakes a shelf into the sack held open
	{ t = 0, pose = { UpperTorso = { -10, 30, 0 }, Head = { 0, 10, 0 }, RightUpperArm = { 85, 40, 30 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 60, 0, 0 } } },
	{ t = 10 * F, pose = { UpperTorso = { -14, -20, 0 }, Head = { 0, -10, 0 }, RightUpperArm = { 80, -30, -10 }, RightLowerArm = { 30, 0, 0 },
		LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 60, 0, 0 } } },
	{ t = 24 * F, pose = { UpperTorso = { -10, 30, 0 }, Head = { 0, 10, 0 }, RightUpperArm = { 85, 40, 30 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 60, 0, 0 } } },
} }
do -- a heavy sack over the right shoulder, walking (the walk's legs under it)
	local keys = gait(36 * F, { leg = 22, back = 14, knee = 36, plant = 5, push = 14, arm = 14, armOut = 6, elbow = 12, elbowSwing = 8,
		lean = -8, twist = 4, bob = 0.12 })
	for _, k in ipairs(keys) do
		k.pose = with(k.pose, { RightUpperArm = { 165, 0, 12 }, RightLowerArm = { 100, 0, 0 }, UpperTorso = { -12, 0, 8 }, Head = { 4, 0, -4 } })
	end
	C.Cut_CarrySack = { rig = "R15", loop = true, priority = "Action", preview = true, length = 36 * F, keys = keys }
end
C.Cut_KneelOffer = { rig = "R15", loop = true, priority = "Action", length = 48 * F, keys = { -- on one knee, the notebook held out
	{ t = 0, pose = { LowerTorso = { 0, 0, 0, 0, -1.6, 0 }, UpperTorso = { -6, 0, 0 }, Head = { 6, 0, 0 }, RightUpperArm = { 78, 0, 4 },
		RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 85, 0, 0 },
		RightLowerLeg = { -95, 0, 0 }, LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
	{ t = 24 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.6, 0 }, UpperTorso = { -8, 0, 0 }, Head = { 8, 0, 0 }, RightUpperArm = { 80, 0, 4 },
		RightLowerArm = { 12, 0, 0 }, LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 85, 0, 0 },
		RightLowerLeg = { -95, 0, 0 }, LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
	{ t = 48 * F, pose = { LowerTorso = { 0, 0, 0, 0, -1.6, 0 }, UpperTorso = { -6, 0, 0 }, Head = { 6, 0, 0 }, RightUpperArm = { 78, 0, 4 },
		RightLowerArm = { 15, 0, 0 }, LeftUpperArm = { 10, 0, -10 }, LeftLowerArm = { 40, 0, 0 }, RightUpperLeg = { 85, 0, 0 },
		RightLowerLeg = { -95, 0, 0 }, LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -95, 0, 0 } } },
} }

-- 0.1.389 (owner: "cutscene animation looks stuck on a frame sometimes"): a one-shot Cut_ clip used to freeze on its
-- last pose until the actor's next clip key (often seconds under a talk line). Each one gets a "<name>_Hold" twin: that
-- same last pose breathing in a slow 3 s loop (chest rises, head settles, shoulders lift a touch, the hips sink a hair),
-- which Controllers/Cutscene switches to on the frame the clip ends (same pose: seamless). Built by AnimBuild like the
-- rest (smooth), uploaded with them.
do
	local BREATH = { -- added to the last pose at the top of the breath: degrees (x, y, z), then the LowerTorso offset
		UpperTorso = { 2.2, 0, 0 },
		Head = { -1.4, 0, 0 },
		LeftUpperArm = { 1.2, 0, 0 },
		RightUpperArm = { 1.2, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, 0.035, 0 },
	}
	local holds = {}
	for name, clip in pairs(C) do
		if type(clip) == "table" and string.sub(name, 1, 4) == "Cut_" and not clip.loop and clip.keys and #clip.keys > 0 then
			local last = clip.keys[#clip.keys].pose or {}
			local top = {}
			for part, v in pairs(last) do
				top[part] = table.clone(v)
			end
			for part, d in pairs(BREATH) do
				local v = top[part] or { 0, 0, 0 }
				local out = {}
				for c = 1, math.max(#v, #d) do
					out[c] = (v[c] or 0) + (d[c] or 0)
				end
				top[part] = out
			end
			holds[name .. "_Hold"] = { rig = clip.rig, loop = true, priority = clip.priority, preview = clip.preview,
				length = 72 * F, keys = { { t = 0, pose = last }, { t = 32 * F, pose = top }, { t = 72 * F, pose = last } } }
		end
	end
	for name, clip in pairs(holds) do
		C[name] = clip
	end
end


-- ===== EXECUTIONS + CARRY + DOWNED (0.1.436-remake, owner 12 Dec 2026; Config/Executions, Services/ExecuteService) =====
-- Downed = on both knees, slumped (no more ragdoll: R15 joints are AnimationConstraints, the Motor6D swap did nothing).
-- Executions are PAIRS: the executor clip (Exec_<Set>) and the victim's reaction (ExecV_<Set>) start on the same frame;
-- the server places the executor at the victim * Executions.Sets[set].at. Blows land on Sets[set].hits / .kill.
-- Victims either stay on their knees (kneel sets) or fall onto the back in the first 0.4 s (lie sets).
-- Priority Action4: nothing else (stance, walk, hurt) shows through. Roblox-safe: no gore, a cut is a flash + slump.
local XF = { -- kneeling: both knees down, thighs upright, shins flat behind
	LowerTorso = { 0, 0, 0, 0, -1.28, 0.1 }, RightUpperLeg = { 6, 0, 3 }, RightLowerLeg = { -96, 0, 0 },
	LeftUpperLeg = { 6, 0, -3 }, LeftLowerLeg = { -96, 0, 0 }, RightFoot = { 40, 0, 0 }, LeftFoot = { 40, 0, 0 },
}
local function kneel(over)
	return with(XF, over)
end
-- slumped on the knees (the downed pose), head hanging, arms limp
local SLUMP = kneel({ UpperTorso = { -26, 0, 0 }, Head = { -28, 0, 0 }, RightUpperArm = { 18, 0, 8 }, RightLowerArm = { 22, 0, 0 },
	LeftUpperArm = { 14, 0, -8 }, LeftLowerArm = { 18, 0, 0 } })
-- kneeling upright, head up (an execution's victim faces it)
local KNEEL_UP = kneel({ UpperTorso = { -8, 0, 0 }, Head = { -6, 0, 0 }, RightUpperArm = { 10, 0, 6 }, RightLowerArm = { 15, 0, 0 },
	LeftUpperArm = { 10, 0, -6 }, LeftLowerArm = { 15, 0, 0 } })
-- flat on the back (head toward +Z), knees a little up, arms out
local LIE = { LowerTorso = { 88, 0, 0, 0, -2.42, 1.25 }, UpperTorso = { 4, 0, 0 }, Head = { 8, 0, 0 }, RightUpperArm = { 20, 0, 40 },
	RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 20, 0, -40 }, LeftLowerArm = { 20, 0, 0 }, RightUpperLeg = { 18, 0, 6 },
	RightLowerLeg = { -26, 0, 0 }, LeftUpperLeg = { 24, 0, -6 }, LeftLowerLeg = { -32, 0, 0 } }
-- falling from the knees onto the back
local LIE_TIP = { LowerTorso = { 40, 0, 0, 0, -1.9, 0.7 }, UpperTorso = { 10, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 60, 0, 40 },
	RightLowerArm = { 30, 0, 0 }, LeftUpperArm = { 60, 0, -40 }, LeftLowerArm = { 30, 0, 0 }, RightUpperLeg = { 40, 0, 4 },
	RightLowerLeg = { -80, 0, 0 }, LeftUpperLeg = { 40, 0, -4 }, LeftLowerLeg = { -80, 0, 0 } }
local function lie(over)
	return with(LIE, over)
end

C.Downed_Idle = { rig = "R15", loop = true, priority = "Action3", length = 3.2, keys = {
	{ t = 0, pose = SLUMP },
	{ t = 1.6, pose = with(SLUMP, { UpperTorso = { -22, 0, 0 }, Head = { -24, 0, 2 }, RightUpperArm = { 16, 0, 9 } }) },
	{ t = 3.2, pose = SLUMP },
} }

-- ===== Carry (V): fireman's carry over the right shoulder (Executions.Carry places the victim's root) =====
-- carrier: upper body only, so the walk cycle keeps the legs; the right arm wraps the victim's thighs at the shoulder
C.Carry_Hold = { rig = "R15", loop = true, priority = "Action", length = 1.6, keys = {
	{ t = 0, pose = { UpperTorso = { -8, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 150, 0, -6 }, RightLowerArm = { 105, 0, 0 },
		LeftUpperArm = { 8, 0, -10 }, LeftLowerArm = { 20, 0, 0 } } },
	{ t = 0.8, pose = { UpperTorso = { -10, 0, 0 }, Head = { 5, 0, 0 }, RightUpperArm = { 148, 0, -6 }, RightLowerArm = { 108, 0, 0 },
		LeftUpperArm = { 12, 0, -10 }, LeftLowerArm = { 24, 0, 0 } } },
	{ t = 1.6, pose = { UpperTorso = { -8, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 150, 0, -6 }, RightLowerArm = { 105, 0, 0 },
		LeftUpperArm = { 8, 0, -10 }, LeftLowerArm = { 20, 0, 0 } } },
} }
-- carried: folded at the hips over the shoulder, head and arms hanging down the carrier's back, legs in front
-- (0.1.458 Studio check: arms ~130 so they hang toward the ground behind the carrier, not straight out)
local LIMP = { UpperTorso = { -55, 0, 0 }, Head = { -30, 0, 0 }, RightUpperArm = { 130, 0, 6 }, RightLowerArm = { 10, 0, 0 },
	LeftUpperArm = { 135, 0, -6 }, LeftLowerArm = { 10, 0, 0 }, RightUpperLeg = { 84, 0, 4 }, RightLowerLeg = { -22, 0, 0 },
	LeftUpperLeg = { 80, 0, -4 }, LeftLowerLeg = { -18, 0, 0 } }
C.Carried_Limp = { rig = "R15", loop = true, priority = "Action4", length = 1.6, keys = {
	{ t = 0, pose = LIMP },
	{ t = 0.8, pose = with(LIMP, { RightUpperArm = { 138, 0, 4 }, LeftUpperArm = { 127, 0, -4 }, Head = { -34, 0, 0 } }) },
	{ t = 1.6, pose = LIMP },
} }

-- ===== Fists: straddle, three punches to the face, a two-hand hammer fist on the head (Sets.Fists) =====
local STRADDLE = { LowerTorso = { 0, 0, 0, 0, -1.2, 0 }, RightUpperLeg = { 10, 0, 26 }, RightLowerLeg = { -100, 0, 0 },
	LeftUpperLeg = { 10, 0, -26 }, LeftLowerLeg = { -100, 0, 0 } }
local function straddle(over)
	return with(STRADDLE, over)
end
C.Exec_Fists = { rig = "R15", priority = "Action4", strike = 2.45, length = 3.4, keys = {
	{ t = 0, pose = { UpperTorso = { -10, 0, 0 } } },
	{ t = 0.4, pose = straddle({ UpperTorso = { -20, 0, 0 }, LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 70, 0, 0 },
		RightUpperArm = { 20, 0, 10 }, RightLowerArm = { 90, 0, 0 } }) },
	-- left hand pins the chest, right fist cocks back
	{ t = 0.75, pose = straddle({ UpperTorso = { -30, 20, 0 }, Head = { 10, 0, 0 }, LeftUpperArm = { 55, 0, -8 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperArm = { -10, 0, 30 }, RightLowerArm = { 120, 0, 0 } }) },
	{ t = 0.95, pose = straddle({ UpperTorso = { -42, -18, 0 }, Head = { 14, 0, 0 }, LeftUpperArm = { 55, 0, -8 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperArm = { 62, 0, 0 }, RightLowerArm = { 10, 0, 0 } }) },
	{ t = 1.15, pose = straddle({ UpperTorso = { -30, -20, 0 }, Head = { 10, 0, 0 }, RightUpperArm = { 55, 0, 8 }, RightLowerArm = { 30, 0, 0 },
		LeftUpperArm = { -10, 0, -30 }, LeftLowerArm = { 120, 0, 0 } }) },
	{ t = 1.35, pose = straddle({ UpperTorso = { -42, 18, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 55, 0, 8 }, RightLowerArm = { 30, 0, 0 },
		LeftUpperArm = { 62, 0, 0 }, LeftLowerArm = { 10, 0, 0 } }) },
	{ t = 1.55, pose = straddle({ UpperTorso = { -30, 22, 0 }, Head = { 10, 0, 0 }, LeftUpperArm = { 55, 0, -8 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperArm = { -14, 0, 30 }, RightLowerArm = { 125, 0, 0 } }) },
	{ t = 1.75, pose = straddle({ UpperTorso = { -44, -20, 0 }, Head = { 14, 0, 0 }, LeftUpperArm = { 55, 0, -8 }, LeftLowerArm = { 30, 0, 0 },
		RightUpperArm = { 64, 0, 0 }, RightLowerArm = { 8, 0, 0 } }) },
	-- both fists clasped high over the head
	{ t = 2.2, pose = straddle({ LowerTorso = { 0, 0, 0, 0, -1.0, 0 }, UpperTorso = { 12, 0, 0 }, Head = { 6, 0, 0 },
		RightUpperArm = { 168, 0, -12 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 168, 0, 12 }, LeftLowerArm = { 40, 0, 0 } }) },
	{ t = 2.45, pose = straddle({ LowerTorso = { 0, 0, 0, 0, -1.3, 0 }, UpperTorso = { -52, 0, 0 }, Head = { 18, 0, 0 },
		RightUpperArm = { 70, 0, -16 }, RightLowerArm = { 10, 0, 0 }, LeftUpperArm = { 70, 0, 16 }, LeftLowerArm = { 10, 0, 0 } }) },
	{ t = 2.9, pose = straddle({ UpperTorso = { -40, 0, 0 }, Head = { 6, 0, 0 },
		RightUpperArm = { 55, 0, -12 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 55, 0, 12 }, LeftLowerArm = { 20, 0, 0 } }) },
	{ t = 3.4, pose = { UpperTorso = { -6, 0, 0 } } },
} }
C.ExecV_Fists = { rig = "R15", priority = "Action4", length = 3.4, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.2, pose = LIE_TIP },
	{ t = 0.42, pose = LIE },
	{ t = 0.95, pose = lie({ Head = { 8, -35, 0 } }) },
	{ t = 1.1, pose = lie({ Head = { 8, -20, 0 } }) },
	{ t = 1.35, pose = lie({ Head = { 8, 35, 0 } }) },
	{ t = 1.5, pose = lie({ Head = { 8, 20, 0 } }) },
	{ t = 1.75, pose = lie({ Head = { 8, -38, 0 }, RightUpperArm = { 10, 0, 60 } }) },
	{ t = 2.45, pose = lie({ Head = { 20, 0, 0 }, UpperTorso = { 10, 0, 0 }, RightUpperArm = { 4, 0, 80 }, LeftUpperArm = { 4, 0, -80 } }) },
	{ t = 2.65, pose = lie({ Head = { 10, 15, 0 }, RightUpperArm = { 0, 0, 75 }, LeftUpperArm = { 0, 0, -78 },
		RightLowerArm = { 5, 0, 0 }, LeftLowerArm = { 5, 0, 0 }, RightUpperLeg = { 4, 0, 8 }, RightLowerLeg = { -6, 0, 0 } }) },
	{ t = 3.4, pose = lie({ Head = { 10, 18, 0 }, RightUpperArm = { 0, 0, 75 }, LeftUpperArm = { 0, 0, -78 },
		RightLowerArm = { 5, 0, 0 }, LeftLowerArm = { 5, 0, 0 }, RightUpperLeg = { 4, 0, 8 }, RightLowerLeg = { -6, 0, 0 } }) },
} }

-- ===== Kicks: three side kicks to the face of the kneeling enemy, then the axe kick (Sets.Kicks) =====
-- side kick: hips turned 90 (left side to the target), the right leg shoots out sideways at head height
local SIDE_CHAMBER = { LowerTorso = { 0, 80, 0, 0, -0.15, 0 }, UpperTorso = { 0, -30, 14 }, Head = { 0, -50, 0 },
	RightUpperLeg = { 90, 0, 30 }, RightLowerLeg = { -120, 0, 0 }, LeftUpperLeg = { -4, 0, 0 }, LeftLowerLeg = { -14, 0, 0 },
	RightUpperArm = { 40, 0, 20 }, RightLowerArm = { 110, 0, 0 }, LeftUpperArm = { 60, 0, -30 }, LeftLowerArm = { 100, 0, 0 } }
local SIDE_OUT = { LowerTorso = { 0, 84, 0, 0, -0.1, 0 }, UpperTorso = { 0, -30, 30 }, Head = { 0, -54, -16 },
	RightUpperLeg = { 0, 0, 100 }, RightLowerLeg = { 0, 0, 0 }, LeftUpperLeg = { -4, 0, 6 }, LeftLowerLeg = { -10, 0, 0 },
	RightUpperArm = { 20, 0, 40 }, RightLowerArm = { 60, 0, 0 }, LeftUpperArm = { 60, 0, -30 }, LeftLowerArm = { 100, 0, 0 } }
C.Exec_Kicks = { rig = "R15", priority = "Action4", strike = 2.2, length = 3.0, keys = {
	{ t = 0, pose = { UpperTorso = { -6, 0, 0 } } },
	{ t = 0.35, pose = SIDE_CHAMBER },
	{ t = 0.55, pose = SIDE_OUT },
	{ t = 0.75, pose = SIDE_CHAMBER },
	{ t = 1.0, pose = SIDE_OUT },
	{ t = 1.2, pose = SIDE_CHAMBER },
	{ t = 1.45, pose = SIDE_OUT },
	{ t = 1.65, pose = { LowerTorso = { 0, 0, 0, 0, -0.1, 0 }, UpperTorso = { -6, 0, 0 }, RightUpperArm = { 30, 0, 20 }, LeftUpperArm = { 30, 0, -20 } } },
	-- axe kick: the leg swings straight up, then the heel falls on the head
	{ t = 1.95, pose = { LowerTorso = { 0, 0, 0, 0, 0.1, 0.2 }, UpperTorso = { 14, 0, 0 }, Head = { -10, 0, 0 }, RightUpperLeg = { 165, 0, 0 },
		RightLowerLeg = { -6, 0, 0 }, LeftUpperLeg = { -8, 0, 0 }, RightUpperArm = { 20, 0, 50 }, LeftUpperArm = { 20, 0, -50 } } },
	{ t = 2.2, pose = { LowerTorso = { 0, 0, 0, 0, -0.1, -0.2 }, UpperTorso = { -12, 0, 0 }, Head = { 8, 0, 0 }, RightUpperLeg = { 112, 0, 0 },
		RightLowerLeg = { -4, 0, 0 }, LeftUpperLeg = { -10, 0, 0 }, LeftLowerLeg = { -10, 0, 0 }, RightUpperArm = { -20, 0, 40 }, LeftUpperArm = { -20, 0, -40 } } },
	-- the heel rides the head down, then a step back
	{ t = 2.4, pose = { LowerTorso = { 0, 0, 0, 0, -0.3, -0.2 }, UpperTorso = { -16, 0, 0 }, Head = { 12, 0, 0 }, RightUpperLeg = { 60, 0, 0 },
		RightLowerLeg = { -10, 0, 0 }, LeftUpperLeg = { -12, 0, 0 }, LeftLowerLeg = { -24, 0, 0 }, RightUpperArm = { -10, 0, 30 }, LeftUpperArm = { -10, 0, -30 } } },
	{ t = 2.7, pose = { LowerTorso = { 0, 0, 0, 0, -0.1, 0.7 }, UpperTorso = { -6, 0, 0 }, RightUpperLeg = { -10, 0, 0 }, RightLowerLeg = { -20, 0, 0 } } },
	{ t = 3.0, pose = { LowerTorso = { 0, 0, 0, 0, 0, 0.8 }, UpperTorso = { -4, 0, 0 } } },
} }
C.ExecV_Kicks = { rig = "R15", priority = "Action4", length = 3.0, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.55, pose = kneel({ UpperTorso = { 8, -14, 0 }, Head = { 28, -40, 0 }, RightUpperArm = { 10, 0, 20 }, LeftUpperArm = { 10, 0, -14 } }) },
	{ t = 0.8, pose = KNEEL_UP },
	{ t = 1.0, pose = kneel({ UpperTorso = { 10, -16, 0 }, Head = { 30, -42, 0 }, RightUpperArm = { 10, 0, 24 } }) },
	{ t = 1.25, pose = kneel({ UpperTorso = { -2, 0, 0 }, Head = { 6, -10, 0 } }) },
	{ t = 1.45, pose = kneel({ UpperTorso = { 12, -20, 0 }, Head = { 34, -48, 0 }, RightUpperArm = { 6, 0, 30 }, LeftUpperArm = { 6, 0, -20 } }) },
	{ t = 1.9, pose = kneel({ UpperTorso = { -10, -6, 0 }, Head = { -10, -12, 0 } }) },
	{ t = 2.2, pose = kneel({ LowerTorso = { 0, 0, 0, 0, -1.4, 0.1 }, UpperTorso = { -50, 0, 0 }, Head = { -40, 0, 0 },
		RightUpperArm = { 30, 0, 10 }, LeftUpperArm = { 30, 0, -10 } }) },
	-- folded forward into a heap on the knees, face on the ground
	{ t = 2.45, pose = kneel({ LowerTorso = { -30, 0, 0, 0, -1.6, -0.3 }, UpperTorso = { -70, 0, 0 }, Head = { -20, 30, 0 },
		RightUpperArm = { 60, 0, 30 }, RightLowerArm = { 10, 0, 0 }, LeftUpperArm = { 50, 0, -30 }, LeftLowerArm = { 10, 0, 0 },
		RightUpperLeg = { 40, 0, 3 }, LeftUpperLeg = { 40, 0, -3 } }) },
	{ t = 3.0, pose = kneel({ LowerTorso = { -34, 0, 0, 0, -1.65, -0.3 }, UpperTorso = { -74, 0, 0 }, Head = { -18, 36, 0 },
		RightUpperArm = { 40, 0, 40 }, RightLowerArm = { 6, 0, 0 }, LeftUpperArm = { 36, 0, -36 }, LeftLowerArm = { 6, 0, 0 },
		RightUpperLeg = { 44, 0, 3 }, LeftUpperLeg = { 44, 0, -3 } }) },
} }

-- ===== Blade: raised over the kneeling enemy, one cut, white flash (Sets.Blade; the executor stands at their right) =====
C.Exec_Blade = { rig = "R15", priority = "Action4", strike = 1.35, length = 2.6, keys = {
	{ t = 0, pose = { RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 40, 0, 0 } } },
	-- two hands, blade high behind the head
	{ t = 0.6, pose = { UpperTorso = { 10, 10, 0 }, Head = { -10, -10, 0 }, RightUpperArm = { 172, 0, 4 }, RightLowerArm = { 50, 0, 0 },
		LeftUpperArm = { 165, 0, 14 }, LeftLowerArm = { 60, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, LeftUpperLeg = { -14, 0, 0 } } },
	{ t = 1.1, pose = { UpperTorso = { 14, 12, 0 }, Head = { -12, -12, 0 }, RightUpperArm = { 176, 0, 4 }, RightLowerArm = { 56, 0, 0 },
		LeftUpperArm = { 170, 0, 14 }, LeftLowerArm = { 64, 0, 0 }, RightUpperLeg = { 20, 0, 0 }, LeftUpperLeg = { -14, 0, 0 } } },
	{ t = 1.35, pose = { LowerTorso = { 0, 0, 0, 0, -0.5, -0.3 }, UpperTorso = { -36, -10, 0 }, Head = { 20, 6, 0 }, RightUpperArm = { 78, 0, 0 },
		RightLowerArm = { 4, 0, 0 }, LeftUpperArm = { 74, 0, 14 }, LeftLowerArm = { 10, 0, 0 }, RightUpperLeg = { 40, 0, 0 },
		RightLowerLeg = { -40, 0, 0 }, LeftUpperLeg = { -20, 0, 0 } } },
	{ t = 1.6, pose = { LowerTorso = { 0, 0, 0, 0, -0.55, -0.3 }, UpperTorso = { -40, -14, 0 }, Head = { 22, 8, 0 }, RightUpperArm = { 40, 0, 0 },
		RightLowerArm = { 4, 0, 0 }, LeftUpperArm = { 40, 0, 14 }, LeftLowerArm = { 10, 0, 0 }, RightUpperLeg = { 40, 0, 0 },
		RightLowerLeg = { -40, 0, 0 }, LeftUpperLeg = { -20, 0, 0 } } },
	-- flick the blade clean, stand
	{ t = 2.1, pose = { UpperTorso = { -6, 0, 0 }, RightUpperArm = { 40, 0, 40 }, RightLowerArm = { 30, 0, 0 } } },
	{ t = 2.6, pose = { RightUpperArm = { 20, 0, 12 }, RightLowerArm = { 30, 0, 0 } } },
} }
C.ExecV_Blade = { rig = "R15", priority = "Action4", length = 2.6, keys = {
	{ t = 0, pose = SLUMP },
	{ t = 0.6, pose = kneel({ UpperTorso = { -32, 0, 0 }, Head = { -40, 0, 0 }, RightUpperArm = { 14, 0, 6 }, LeftUpperArm = { 14, 0, -6 } }) },
	{ t = 1.35, pose = kneel({ UpperTorso = { -34, 0, 0 }, Head = { -42, 0, 0 }, RightUpperArm = { 14, 0, 6 }, LeftUpperArm = { 14, 0, -6 } }) },
	{ t = 1.5, pose = kneel({ UpperTorso = { -20, 0, 8 }, Head = { -10, 0, 20 }, RightUpperArm = { 20, 0, 20 }, LeftUpperArm = { 20, 0, -20 } }) },
	-- slumps over sideways and forward
	{ t = 1.95, pose = { LowerTorso = { -60, 20, 30, 0.4, -2.0, -0.8 }, UpperTorso = { -10, 0, 10 }, Head = { -10, 0, 30 },
		RightUpperArm = { 120, 0, 20 }, LeftUpperArm = { 100, 0, -10 }, RightUpperLeg = { 30, 0, 0 }, RightLowerLeg = { -80, 0, 0 },
		LeftUpperLeg = { 30, 0, 0 }, LeftLowerLeg = { -80, 0, 0 } } },
	{ t = 2.6, pose = { LowerTorso = { -84, 20, 30, 0.5, -2.35, -0.9 }, UpperTorso = { -6, 0, 10 }, Head = { -4, 0, 36 },
		RightUpperArm = { 150, 0, 20 }, LeftUpperArm = { 120, 0, -10 }, RightUpperLeg = { 20, 0, 0 }, RightLowerLeg = { -50, 0, 0 },
		LeftUpperLeg = { 16, 0, 0 }, LeftLowerLeg = { -40, 0, 0 } } },
} }

-- ===== Staff: raised overhead, brought down on the head (Sets.Staff) =====
C.Exec_Staff = { rig = "R15", priority = "Action4", strike = 1.1, length = 2.4, keys = {
	{ t = 0, pose = { RightUpperArm = { 40, 0, 10 }, RightLowerArm = { 40, 0, 0 } } },
	{ t = 0.65, pose = { UpperTorso = { 16, 0, 0 }, Head = { -12, 0, 0 }, RightUpperArm = { 175, 0, 0 }, RightLowerArm = { 40, 0, 0 },
		LeftUpperArm = { 165, 0, 20 }, LeftLowerArm = { 70, 0, 0 }, RightUpperLeg = { 18, 0, 0 }, LeftUpperLeg = { -12, 0, 0 } } },
	{ t = 0.9, pose = { UpperTorso = { 20, 0, 0 }, Head = { -14, 0, 0 }, RightUpperArm = { 180, 0, 0 }, RightLowerArm = { 46, 0, 0 },
		LeftUpperArm = { 170, 0, 20 }, LeftLowerArm = { 74, 0, 0 }, RightUpperLeg = { 18, 0, 0 }, LeftUpperLeg = { -12, 0, 0 } } },
	{ t = 1.1, pose = { LowerTorso = { 0, 0, 0, 0, -0.45, -0.3 }, UpperTorso = { -34, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 92, 0, 0 },
		RightLowerArm = { 2, 0, 0 }, RightHand = { -46, 0, 0 }, LeftUpperArm = { 84, 0, 26 }, LeftLowerArm = { 20, 0, 0 }, LeftHand = { -34, 0, 0 }, RightUpperLeg = { 36, 0, 0 },
		RightLowerLeg = { -36, 0, 0 }, LeftUpperLeg = { -18, 0, 0 } } },
	{ t = 1.45, pose = { LowerTorso = { 0, 0, 0, 0, -0.4, -0.25 }, UpperTorso = { -30, 0, 0 }, Head = { 16, 0, 0 }, RightUpperArm = { 80, 0, 0 },
		RightLowerArm = { 6, 0, 0 }, RightHand = { -40, 0, 0 }, LeftUpperArm = { 74, 0, 26 }, LeftLowerArm = { 24, 0, 0 }, LeftHand = { -30, 0, 0 }, RightUpperLeg = { 34, 0, 0 },
		RightLowerLeg = { -34, 0, 0 }, LeftUpperLeg = { -18, 0, 0 } } },
	{ t = 2.4, pose = { RightUpperArm = { 40, 0, 10 }, RightLowerArm = { 40, 0, 0 } } },
} }
C.ExecV_Staff = { rig = "R15", priority = "Action4", length = 2.4, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.7, pose = kneel({ UpperTorso = { 6, 0, 0 }, Head = { 20, 0, 0 }, RightUpperArm = { 40, 0, 10 }, RightLowerArm = { 80, 0, 0 },
		LeftUpperArm = { 40, 0, -10 }, LeftLowerArm = { 80, 0, 0 } }) },
	{ t = 1.0, pose = kneel({ UpperTorso = { 4, 0, 0 }, Head = { 18, 0, 0 }, RightUpperArm = { 60, 0, 10 }, RightLowerArm = { 90, 0, 0 },
		LeftUpperArm = { 60, 0, -10 }, LeftLowerArm = { 90, 0, 0 } }) },
	{ t = 1.1, pose = kneel({ LowerTorso = { 0, 0, 0, 0, -1.45, 0.1 }, UpperTorso = { -40, 0, 0 }, Head = { -50, 0, 0 },
		RightUpperArm = { 20, 0, 20 }, RightLowerArm = { 20, 0, 0 }, LeftUpperArm = { 20, 0, -20 }, LeftLowerArm = { 20, 0, 0 } }) },
	{ t = 1.6, pose = { LowerTorso = { -80, 0, 0, 0, -2.4, -1.0 }, UpperTorso = { -6, 0, 0 }, Head = { 0, -40, 0 },
		RightUpperArm = { 170, 0, 10 }, LeftUpperArm = { 160, 0, -10 }, RightUpperLeg = { -10, 0, 0 }, LeftUpperLeg = { -10, 0, 0 } } },
	{ t = 2.4, pose = { LowerTorso = { -86, 0, 0, 0, -2.45, -1.1 }, UpperTorso = { -4, 0, 0 }, Head = { 0, -50, 0 },
		RightUpperArm = { 165, 0, 14 }, LeftUpperArm = { 158, 0, -12 }, RightUpperLeg = { -6, 0, 0 }, LeftUpperLeg = { -6, 0, 0 } } },
} }

-- ===== Shoot: slingshot / gun at the face from close range (Sets.Shoot) =====
local AIM = { UpperTorso = { 0, -28, 0 }, Head = { -14, 24, 0 }, LeftUpperArm = { 80, 0, 0 }, LeftLowerArm = { 0, 0, 0 },
	RightUpperArm = { 88, 0, -36 }, RightLowerArm = { 128, 0, 0 } }
C.Exec_Shoot = { rig = "R15", priority = "Action4", strike = 1.25, length = 2.6, keys = {
	{ t = 0, pose = { LeftUpperArm = { 30, 0, 0 } } },
	{ t = 0.5, pose = AIM },
	{ t = 1.15, pose = with(AIM, { RightUpperArm = { 90, 0, -44 }, RightLowerArm = { 140, 0, 0 } }) },
	{ t = 1.25, pose = with(AIM, { UpperTorso = { 6, -28, 0 }, RightUpperArm = { 70, 0, 25 }, RightLowerArm = { 50, 0, 0 }, LeftUpperArm = { 96, 0, 0 } }) },
	{ t = 1.6, pose = with(AIM, { UpperTorso = { 2, -24, 0 }, RightUpperArm = { 50, 0, 20 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 70, 0, 0 } }) },
	{ t = 2.6, pose = { LeftUpperArm = { 30, 0, 0 } } },
} }
C.ExecV_Shoot = { rig = "R15", priority = "Action4", length = 2.6, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.6, pose = kneel({ UpperTorso = { -4, 0, 0 }, Head = { 6, 0, 0 }, RightUpperArm = { 70, 0, 10 }, RightLowerArm = { 70, 0, 0 },
		LeftUpperArm = { 64, 0, -14 }, LeftLowerArm = { 60, 0, 0 } }) },
	{ t = 1.2, pose = kneel({ UpperTorso = { -2, 0, 0 }, Head = { 4, 0, 0 }, RightUpperArm = { 76, 0, 10 }, RightLowerArm = { 76, 0, 0 },
		LeftUpperArm = { 70, 0, -14 }, LeftLowerArm = { 66, 0, 0 } }) },
	{ t = 1.3, pose = kneel({ UpperTorso = { 30, 0, 0 }, Head = { 50, 0, 0 }, RightUpperArm = { 40, 0, 40 }, LeftUpperArm = { 40, 0, -40 } }) },
	{ t = 1.6, pose = LIE_TIP },
	{ t = 1.9, pose = LIE },
	{ t = 2.6, pose = lie({ Head = { 10, 20, 0 } }) },
} }

-- ===== Hammer: smashed down on the head of the enemy lying on the back (Sets.Hammer; executor at their right) =====
C.Exec_Hammer = { rig = "R15", priority = "Action4", strike = 1.6, length = 2.8, keys = {
	{ t = 0, pose = { RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 30, 0, 0 } } },
	{ t = 0.5, pose = { UpperTorso = { -10, 0, 0 }, RightUpperArm = { 40, 0, 10 }, RightLowerArm = { 40, 0, 0 }, LeftUpperArm = { 40, 0, 10 },
		LeftLowerArm = { 50, 0, 0 } } },
	{ t = 1.15, pose = { UpperTorso = { 18, 0, 0 }, Head = { -14, 0, 0 }, RightUpperArm = { 178, 0, 0 }, RightLowerArm = { 30, 0, 0 },
		LeftUpperArm = { 170, 0, 24 }, LeftLowerArm = { 60, 0, 0 }, RightUpperLeg = { 16, 0, 0 }, LeftUpperLeg = { -12, 0, 0 } } },
	{ t = 1.35, pose = { UpperTorso = { 22, 0, 0 }, Head = { -16, 0, 0 }, RightUpperArm = { 184, 0, 0 }, RightLowerArm = { 34, 0, 0 },
		LeftUpperArm = { 174, 0, 24 }, LeftLowerArm = { 64, 0, 0 }, RightUpperLeg = { 16, 0, 0 }, LeftUpperLeg = { -12, 0, 0 } } },
	{ t = 1.6, pose = { LowerTorso = { 0, 0, 0, 0, -0.9, -0.4 }, UpperTorso = { -50, 0, 0 }, Head = { 26, 0, 0 }, RightUpperArm = { 40, 0, 0 },
		RightLowerArm = { 0, 0, 0 }, RightHand = { 2, 0, 0 }, LeftUpperArm = { 36, 0, 26 }, LeftLowerArm = { 14, 0, 0 }, LeftHand = { 6, 0, 0 }, RightUpperLeg = { 56, 0, 0 },
		RightLowerLeg = { -60, 0, 0 }, LeftUpperLeg = { -24, 0, 0 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 2.0, pose = { LowerTorso = { 0, 0, 0, 0, -0.85, -0.4 }, UpperTorso = { -46, 0, 0 }, Head = { 22, 0, 0 }, RightUpperArm = { 38, 0, 0 },
		RightLowerArm = { 4, 0, 0 }, RightHand = { 4, 0, 0 }, LeftUpperArm = { 34, 0, 26 }, LeftLowerArm = { 16, 0, 0 }, LeftHand = { 8, 0, 0 }, RightUpperLeg = { 54, 0, 0 },
		RightLowerLeg = { -58, 0, 0 }, LeftUpperLeg = { -24, 0, 0 }, LeftLowerLeg = { -30, 0, 0 } } },
	{ t = 2.8, pose = { RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 30, 0, 0 } } },
} }
C.ExecV_Hammer = { rig = "R15", priority = "Action4", length = 2.8, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.2, pose = LIE_TIP },
	{ t = 0.42, pose = LIE },
	{ t = 1.2, pose = lie({ Head = { 14, 30, 0 }, RightUpperArm = { 60, 0, 30 }, RightLowerArm = { 80, 0, 0 } }) },
	{ t = 1.5, pose = lie({ Head = { 14, 34, 0 }, RightUpperArm = { 80, 0, 24 }, RightLowerArm = { 90, 0, 0 } }) },
	{ t = 1.6, pose = lie({ Head = { 24, 0, 0 }, UpperTorso = { 10, 0, 0 }, RightUpperArm = { 4, 0, 80 }, LeftUpperArm = { 4, 0, -80 } }) },
	{ t = 1.85, pose = lie({ Head = { 10, -16, 0 }, RightUpperArm = { 0, 0, 76 }, LeftUpperArm = { 0, 0, -78 }, RightLowerArm = { 5, 0, 0 },
		LeftLowerArm = { 5, 0, 0 }, RightUpperLeg = { 4, 0, 8 }, RightLowerLeg = { -6, 0, 0 } }) },
	{ t = 2.8, pose = lie({ Head = { 10, -18, 0 }, RightUpperArm = { 0, 0, 76 }, LeftUpperArm = { 0, 0, -78 }, RightLowerArm = { 5, 0, 0 },
		LeftLowerArm = { 5, 0, 0 }, RightUpperLeg = { 4, 0, 8 }, RightLowerLeg = { -6, 0, 0 } }) },
} }

-- ===== Powder: crouched by the head, a fistful of powder thrown in the face; they choke and go still (Sets.Powder) =====
local CROUCH = { LowerTorso = { 0, 0, 0, 0, -1.2, 0 }, RightUpperLeg = { 90, 0, 6 }, RightLowerLeg = { -120, 0, 0 },
	LeftUpperLeg = { 14, 0, -6 }, LeftLowerLeg = { -110, 0, 0 } }
C.Exec_Powder = { rig = "R15", priority = "Action4", strike = 0.95, length = 2.8, keys = {
	{ t = 0, pose = { RightUpperArm = { 20, 0, 10 } } },
	{ t = 0.45, pose = with(CROUCH, { UpperTorso = { -26, 0, 0 }, Head = { 10, 0, 0 }, RightUpperArm = { 20, 0, 30 }, RightLowerArm = { 120, 0, 0 },
		LeftUpperArm = { 30, 0, -14 }, LeftLowerArm = { 30, 0, 0 } }) },
	{ t = 0.75, pose = with(CROUCH, { UpperTorso = { -18, 30, 0 }, Head = { 6, -20, 0 }, RightUpperArm = { -30, 0, 40 }, RightLowerArm = { 110, 0, 0 },
		LeftUpperArm = { 40, 0, -14 }, LeftLowerArm = { 30, 0, 0 } }) },
	{ t = 0.95, pose = with(CROUCH, { UpperTorso = { -40, -20, 0 }, Head = { 18, 10, 0 }, RightUpperArm = { 70, 0, -10 }, RightLowerArm = { 4, 0, 0 },
		LeftUpperArm = { 40, 0, -14 }, LeftLowerArm = { 30, 0, 0 } }) },
	{ t = 1.3, pose = with(CROUCH, { UpperTorso = { -30, -10, 0 }, Head = { 14, 0, 0 }, RightUpperArm = { 50, 0, 0 }, RightLowerArm = { 10, 0, 0 },
		LeftUpperArm = { 40, 0, -14 }, LeftLowerArm = { 30, 0, 0 } }) },
	{ t = 2.2, pose = with(CROUCH, { UpperTorso = { -20, 0, 0 }, Head = { 6, 0, 0 }, RightUpperArm = { 30, 0, 10 }, RightLowerArm = { 40, 0, 0 } }) },
	{ t = 2.8, pose = { RightUpperArm = { 20, 0, 10 } } },
} }
C.ExecV_Powder = { rig = "R15", priority = "Action4", length = 2.8, keys = {
	{ t = 0, pose = KNEEL_UP },
	{ t = 0.2, pose = LIE_TIP },
	{ t = 0.42, pose = LIE },
	{ t = 0.95, pose = lie({ Head = { 30, 0, 0 }, RightUpperArm = { 100, 0, 30 }, RightLowerArm = { 120, 0, 0 } }) },
	-- choking: hands to the face, the head shakes, the chest heaves
	{ t = 1.2, pose = lie({ Head = { 20, -20, 0 }, UpperTorso = { -14, 0, 0 }, RightUpperArm = { 130, 0, 30 }, RightLowerArm = { 130, 0, 0 },
		LeftUpperArm = { 130, 0, -30 }, LeftLowerArm = { 130, 0, 0 } }) },
	{ t = 1.45, pose = lie({ Head = { 20, 20, 0 }, UpperTorso = { -6, 0, 0 }, RightUpperArm = { 120, 0, 30 }, RightLowerArm = { 125, 0, 0 },
		LeftUpperArm = { 124, 0, -30 }, LeftLowerArm = { 128, 0, 0 } }) },
	{ t = 1.7, pose = lie({ Head = { 24, -20, 0 }, UpperTorso = { -16, 0, 0 }, RightUpperArm = { 128, 0, 30 }, RightLowerArm = { 130, 0, 0 },
		LeftUpperArm = { 120, 0, -30 }, LeftLowerArm = { 125, 0, 0 } }) },
	{ t = 1.95, pose = lie({ Head = { 16, 14, 0 }, UpperTorso = { -4, 0, 0 }, RightUpperArm = { 90, 0, 30 }, RightLowerArm = { 90, 0, 0 },
		LeftUpperArm = { 80, 0, -30 }, LeftLowerArm = { 90, 0, 0 } }) },
	{ t = 2.2, pose = lie({ Head = { 10, 20, 0 }, RightUpperArm = { 10, 0, 60 }, LeftUpperArm = { 10, 0, -60 } }) },
	{ t = 2.8, pose = lie({ Head = { 10, 22, 0 }, RightUpperArm = { 2, 0, 70 }, LeftUpperArm = { 2, 0, -70 } }) },
} }

-- ===== Monster execute (voxel beasts: Body / Head / Arm / Leg parts): rear up, slam down on the downed player =====
C.Mon_Execute = { rig = "Mon", priority = "Action4", strike = 0.75, length = 1.6, keys = {
	{ t = 0 },
	{ t = 0.5, pose = { Body = { 24, 0, 0 }, Head = { 26, 0, 0 }, ArmR = { 165, 0, 0 }, ArmL = { 165, 0, 0 }, LegFL = { -50, 0, 0 },
		LegFR = { -50, 0, 0 }, Tail = { 0, 40, 0 }, WingL = { 0, 0, 60 }, WingR = { 0, 0, -60 } } },
	{ t = 0.75, pose = { Body = { -24, 0, 0 }, Head = { -34, 0, 0 }, ArmR = { 50, 0, 0 }, ArmL = { 50, 0, 0 }, LegFL = { 45, 0, 0 },
		LegFR = { 45, 0, 0 }, Tail = { 0, -36, 0 }, WingL = { 0, 0, -45 }, WingR = { 0, 0, 45 } } },
	{ t = 1.05, pose = { Body = { -18, 0, 0 }, Head = { -26, 0, 0 }, ArmR = { 56, 0, 0 }, ArmL = { 56, 0, 0 }, LegFL = { 36, 0, 0 },
		LegFR = { 36, 0, 0 } } },
	{ t = 1.6 },
} }
-- 0.1.45: clips kimodo-gen.bat converted on the owner's PC live in AnimClipsLocal.lua (gitignored). In Studio only
-- they replace the clips of the same name as a preview (`preview` = built at runtime, never the uploaded id);
-- a published place ignores them (KeyframeSequenceProvider ids do not play live).
local okStudio, isStudio = pcall(function()
	return game:GetService("RunService"):IsStudio()
end)
local localMod = okStudio and isStudio and script.Parent:FindFirstChild("AnimClipsLocal")
if localMod then
	local ok, extra = pcall(require, localMod)
	if ok and type(extra) == "table" then
		for name, clip in pairs(extra) do
			clip.preview = true
			C[name] = clip
		end
	else
		warn("[AnimClips] AnimClipsLocal did not load: " .. tostring(extra))
	end
end

return C
