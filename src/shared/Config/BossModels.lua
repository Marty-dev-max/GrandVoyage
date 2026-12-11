-- 0.1.416 boss model kits (owner: "ทำ asset ชุด ผม ตัว accessories กับอาวุธเป็นโมเดลมาเลยของแต่ละตัว"):
-- monster id -> the uploaded kit "Boss_<Id>" (tools/blender/voxel_bosses.py: one mesh per R15 limb x layer, the face
-- painted on, hair / outfit / accessories / the signature weapon as their own meshes). ModelFactory.VoxelMonster and
-- UI.MonsterModel dress the boss with it instead of the VoxelChar blocks + Accessories (Modules/BossKit).
-- Rollback = delete the entry (or On = false): the boss goes back to its MonsterLooks voxel look. A listed boss whose
-- kit is not in Config/Models (not uploaded) or did not load keeps the old look too.
local B = {}

B.On = true

B.Kits = {
	AxeCaptain = "Boss_AxeCaptain",
	CaptainConfetti = "Boss_CaptainConfetti",
	SilentClaw = "Boss_SilentClaw",
	ArmadaAdmiral = "Boss_ArmadaAdmiral",
	SawtoothOverlord = "Boss_SawtoothOverlord",
	MistCommodore = "Boss_MistCommodore",
	PeerlessHawk = "Boss_PeerlessHawk", -- 0.1.417 secret duel boss (tools/blender/voxel_hawk.py, SecretBossService)
	-- 0.1.421 set 2
	BanditChief = "Boss_BanditChief",
	SpoiledEnsign = "Boss_SpoiledEnsign",
	BeastTamer = "Boss_BeastTamer",
	RingMaster = "Boss_RingMaster",
	DepthsWarden = "Boss_DepthsWarden",
	IronreedTwin = "Boss_IronreedTwin",
	IronreedPhantom = "Boss_IronreedTwin", -- same character as IronreedTwin, shares the kit
}

-- the asset name of a monster's kit, or nil
function B.KitName(id)
	return B.On and B.Kits[id or ""] or nil
end

return B
