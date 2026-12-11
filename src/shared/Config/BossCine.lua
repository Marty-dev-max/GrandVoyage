-- Boss intro cinematics (0.1.398, owner: "ตอนบอส Bay Serpent สปอนมาตอนแรกให้เข้าคัทซีน อย่าพึ่งตีนะ รอ 3 วิก่อนค่อยตี
-- ทำขอบดำบนล่าง จากนั้นก็ซูมไปที่มัน ค่อยขึ้นชื่อมันตรงกลาง ค่อยลากขึ้นไปข้างบน").
-- Played by the client's BossIntro controller for ONE player (MonsterService sets model attributes CineFor = UserId + CineId):
-- black bars slide in top + bottom, the camera glides to the boss, its name slams into the middle and slides up to
-- the top (it stays there as the boss bar), then the camera glides back and the bars slide out. The server keeps the
-- boss from attacking for `freeze` s (mob.noAttackUntil, MonsterService). Any boss can use it: add an entry to ById
-- (fields not given come from Default) and spawn it with opts.cine = { player = pl, id = "<entry>" }.
local C = {}

C.Default = {
	freeze = 3, -- s from the start of the intro the boss does not attack (server)
	bars = 0.12, -- each black bar, fraction of the screen height
	barsIn = 0.35, -- s for the bars to slide in (and out at the end)
	zoomIn = 0.9, -- s for the camera to glide onto the boss
	dist = 55, -- studs from the boss to the camera (along the boss -> player line)
	height = 12, -- studs above the boss's base
	side = 0.35, -- sideways share of the offset (a 3/4 shot instead of straight on)
	lookAt = 0.6, -- look at this fraction of the boss's height
	fov = 50,
	nameAt = 1.0, -- s after the start the name slams into the middle (the camera has arrived)
	back = 0.6, -- s for the camera to glide back to the player once the name is at the top
	above = 6, -- 0.1.420: the camera stays at least this many studs above SeaLevel, aimed no lower than the surface
	-- (the sea serpent spawns under water and rises: the first frames were under the sea, dark blue)
}

C.ById = {
	-- the first-sail Bay Serpent (BossService firstSpawn): it rears up out of the water while the camera arrives
	BaySerpent = { dist = 70, height = 8, lookAt = 0.75 },
	-- 0.1.417 the secret duel boss (SecretBossService): close and low on a ~17-stud swordsman, his face + hat in frame,
	-- a longer hold (he says his line, arms crossed) before he moves
	PeerlessHawk = { dist = 26, height = 9, side = 0.45, lookAt = 0.82, fov = 42, freeze = 3.6, nameAt = 1.2 },
}

function C.Get(id)
	local out = table.clone(C.Default)
	for k, v in pairs(C.ById[id] or {}) do
		out[k] = v
	end
	return out
end

return C
