-- Sword styles (0.1.57-remake, owner): every swordsman starts with ONE blade. The sword master on Whetstone Isle
-- (NPC role "SwordMaster", Panels.SwordMaster) teaches more styles. A style changes how you fight with ANY sword item:
-- WeaponInfo.TypeOf turns an equipped Sword into the style's weapon type (DualSword / TriSword), so its combo,
-- reach, Weapon Arts (Config/Classes, PlayerService.ArtsOf), mounts and VFX all follow. Saved as p.swordStyle (the one
-- in use) + p.swordStyles (learned set). Server: PlayerService "SwordStyle" { op = "learn" | "use", style }.
-- Phantom Edge = two blades in hand + a third that floats at your shoulder (our own idea: never a blade in the mouth).
-- 0.1.372 (owner 11 Dec 2026, story names): shown as Santoryu, the third blade is held in the MOUTH while
-- Config/StoryNames S.SantoryuMouth is on; S.MouthGrip = where (Head space, pivot = the blade's grip).
local S = {}

S.Order = { "Single", "Dual", "Triple" }
S.Styles = {
	Single = { name = "One Blade", wtype = "Sword", arts = "Swordsman", icon = "sword", desc = "One sword, steady cuts and long reach. Every swordsman starts here." },
	Dual = {
		name = "Twin Blades", wtype = "DualSword", arts = "DualBlade", icon = "dual_swords",
		desc = "The same sword in both hands: quick left and right cuts, an X finisher.",
		need = { arts = "Swordsman", lv = 10, beli = 20000 },
		trial = { mob = "IronreedTwin", seconds = 90 }, -- 0.1.75: beat the master in a spar before he teaches it
	},
	Triple = {
		name = "Phantom Edge", wtype = "TriSword", arts = "TriBlade", icon = "tri_swords",
		desc = "Two blades in hand and a third that floats at your shoulder and cuts on its own.",
		need = { arts = "DualBlade", lv = 20, beli = 80000 },
		trial = { mob = "IronreedPhantom", seconds = 90 },
	},
}
S.Master = "SwordMaster" -- NPC role
-- the bitten grip in front of the mouth, the blade out to the character's right (+X); BladeModel: tip along -Z
S.MouthGrip = CFrame.new(0, -0.2, -1.0) * CFrame.Angles(0, math.rad(-90), 0) -- Studio-checked 0.1.372 (voxel head cube 1.85, face at z -0.93)
S.Island = "Whetstone"

-- 0.1.75: passed the master's trial for this style (saved p.swordTrials)
function S.TrialPassed(p, id)
	local st = S.Styles[id or ""]
	return not (st and st.trial) or (p and type(p.swordTrials) == "table" and p.swordTrials[id] == true) or false
end

function S.Learned(p, id)
	return id == "Single" or (p and type(p.swordStyles) == "table" and p.swordStyles[id] == true) or false
end

-- the style in use (an unknown / unlearned id falls back to one blade)
function S.Current(p)
	local id = p and p.swordStyle
	return (S.Styles[id or ""] and S.Learned(p, id)) and id or "Single"
end

-- Weapon Arts level of a class (the one in use, else its saved progress)
function S.ArtsLevel(p, cls)
	if not p then
		return 0
	end
	if p.class == cls then
		return p.jobLevel or 1
	end
	local saved = p.classProgress and p.classProgress[cls]
	return saved and saved.jobLevel or 0
end

-- can p learn this style now? -> ok, reason, "trial" when only the master's trial is missing
function S.CanLearn(p, id)
	local st = S.Styles[id or ""]
	if not st or not st.need then
		return false, "Nothing to learn."
	end
	if S.Learned(p, id) then
		return false, "You already know " .. st.name .. "."
	end
	local need = st.need
	local cls = need.arts
	local have = S.ArtsLevel(p, cls)
	if have < need.lv then
		local from = cls == "Swordsman" and "One Blade" or "Twin Blades"
		return false, string.format("Reach %s Arts Lv.%d first (you have %d).", from, need.lv, have)
	end
	if not S.TrialPassed(p, id) then
		return false, "Pass Master Ironreed's trial first: beat him in a " .. st.trial.seconds .. " s spar.", "trial"
	end
	if (p.beli or 0) < need.beli then
		return false, "Not enough Doubloons."
	end
	return true
end

-- 0.1.368 source-story display names (Config/StoryNames; ids stay): Ittoryu / Nitoryu / Santoryu
do
	local SN = require(script.Parent.StoryNames)
	if SN.On then
		SN.Names(S.Styles, SN.Styles)
		SN.Deep(S)
	end
end

return S
