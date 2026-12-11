-- Executions + carry (0.1.436-remake, owner 12 Dec 2026): a downed player is finished with an animation PAIR that
-- depends on the executor's weapon type (and a monster's execute too). Services/ExecuteService places the executor at
-- the victim's root * `at` ({ x, y, z, yaw degrees } in the victim's space; the victim faces -Z), plays `exec` on the
-- executor and `victim` on the victim (both Action4, through the Animator on the server so every client sees them),
-- shows `hits` FX (small blows) and kills on `kill` (the final blow). `pose` = how the victim ends up ("kneel" stays
-- on the knees, "lie" falls onto the back first). Roblox-safe: no gore, a blade execution is a slash + white flash.
-- Clips live in Config/AnimClips (section EXECUTIONS), uploaded ids in Config/Animations.
local E = {}

E.Sets = {
	-- straddle the enemy lying on the back, three punches to the face, a two-hand hammer fist down on the head
	Fists = { exec = "Exec_Fists", victim = "ExecV_Fists", pose = "lie", at = { 0, 0, 2.35, 180 }, hits = { 0.95, 1.35, 1.75 }, kill = 2.45,
		length = 3.4, fx = "Punch" },
	-- three side kicks to the face of the kneeling enemy, then an axe kick: the heel down on top of the head
	Kicks = { exec = "Exec_Kicks", victim = "ExecV_Kicks", pose = "kneel", at = { 0, 0, -2.7, 180 }, hits = { 0.55, 1.0, 1.45 }, kill = 2.2,
		length = 3.0, fx = "Kick" },
	-- the blade raised over the kneeling enemy, one cut (a white flash, they slump: no gore)
	Blade = { exec = "Exec_Blade", victim = "ExecV_Blade", pose = "kneel", at = { 2.3, 0, 0.2, 90 }, hits = {}, kill = 1.35,
		length = 2.6, fx = "Slash", wep = "Sword" },
	-- staff raised overhead, brought down on the kneeling enemy's head
	Staff = { exec = "Exec_Staff", victim = "ExecV_Staff", pose = "kneel", at = { 0, 0, -4.3, 180 }, hits = {}, kill = 1.1,
		length = 2.4, fx = "Blunt", wep = "StormBaton" },
	-- a shot in the face from close range (slingshot or any gun)
	Shoot = { exec = "Exec_Shoot", victim = "ExecV_Shoot", pose = "kneel", at = { 0, 0, -3.4, 180 }, hits = {}, kill = 1.25,
		length = 2.6, fx = "Shot", wep = "Slingshot" },
	-- the hammer smashed down on the head of the enemy lying on the back
	Hammer = { exec = "Exec_Hammer", victim = "ExecV_Hammer", pose = "lie", at = { 2.6, 0, 3.0, 90 }, hits = {}, kill = 1.6,
		length = 2.8, fx = "Smash", wep = "Hammer" },
	-- powder thrown in the face of the enemy lying on the back: they choke and go still
	Powder = { exec = "Exec_Powder", victim = "ExecV_Powder", pose = "lie", at = { 1.9, 0, 3.0, 90 }, hits = { 0.95 }, kill = 2.2,
		length = 2.8, fx = "Powder", wep = "MedKit" },
	-- a beast (voxel monster, no human hands): rears up and slams down on the kneeling player; never snapped in place
	Beast = { exec = "Mon_Execute", victim = "ExecV_Staff", pose = "kneel", hits = {}, kill = 0.75, length = 1.6, fx = "Smash", beast = true },
}

-- weapon type (WeaponInfo.TypeOf / a MobFighter's weapon) -> set
E.ByWeapon = {
	Fists = "Fists", Knuckles = "Fists", Shoes = "Kicks", Sword = "Blade", DualSword = "Blade", TriSword = "Blade",
	StormBaton = "Staff", Slingshot = "Shoot", Hammer = "Hammer", MedKit = "Powder",
}

-- set for a weapon type; anything that shoots (Config/Projectiles.ByWeapon: guns, slingshots) shoots
function E.SetFor(wType, shoots)
	if E.ByWeapon[wType or ""] then
		return E.ByWeapon[wType]
	end
	return shoots and "Shoot" or "Fists"
end

-- the executor's root in the victim root's space (CFrame passed in: Lune tools have their own)
function E.OffsetCF(set, CF)
	local a = set.at or { 0, 0, -3, 180 }
	return CF.new(a[1], a[2], a[3]) * CF.Angles(0, math.rad(a[4]), 0)
end

-- Carry (V): the carrier's upper body holds the legs over the right shoulder; the victim's root is welded to the
-- carrier's root at CarryAt (studs) turned CarryRot (degrees x, y, z: belly on the shoulder, head down the back)
E.Carry = { carrier = "Carry_Hold", victim = "Carried_Limp", at = { 1.05, 2.05, 0.15 }, rot = { -90, 180, 0 } }
function E.CarryOffsetCF(CF)
	local c = E.Carry
	return CF.new(c.at[1], c.at[2], c.at[3]) * CF.Angles(0, math.rad(c.rot[2]), 0) * CF.Angles(math.rad(c.rot[1]), 0, math.rad(c.rot[3]))
end

-- the downed pose (kneeling, slumped) and the clip that gets them up
E.DownedClip = "Downed_Idle"

return E
