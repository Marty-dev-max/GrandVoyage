-- Sword styles (0.1.57-remake, owner): every swordsman starts with ONE blade. The sword master on Whetstone Isle
-- (NPC role "SwordMaster", Panels.SwordMaster) teaches more styles. A style changes how you fight with ANY sword item:
-- WeaponInfo.TypeOf turns an equipped Sword into the style's weapon type (DualSword / TriSword), so its combo,
-- reach, Weapon Arts (Config/Classes, PlayerService.ArtsOf), mounts and VFX all follow. Saved as p.swordStyle (the one
-- in use) + p.swordStyles (learned set). Server: PlayerService "SwordStyle" { op = "learn" | "use", style }.
-- Phantom Edge = two blades in hand + a third that floats at your shoulder (our own idea: never a blade in the mouth).
local S = {}

S.Order = { "Single", "Dual", "Triple" }
S.Styles = {
	Single = { name = "One Blade", wtype = "Sword", arts = "Swordsman", icon = "sword", desc = "One sword, steady cuts and long reach. Every swordsman starts here." },
	Dual = {
		name = "Twin Blades", wtype = "DualSword", arts = "DualBlade", icon = "dual_swords",
		desc = "The same sword in both hands: quick left and right cuts, an X finisher.",
		need = { arts = "Swordsman", lv = 10, beli = 20000 },
	},
	Triple = {
		name = "Phantom Edge", wtype = "TriSword", arts = "TriBlade", icon = "tri_swords",
		desc = "Two blades in hand and a third that floats at your shoulder and cuts on its own.",
		need = { arts = "DualBlade", lv = 20, beli = 80000 },
	},
}
S.Master = "SwordMaster" -- NPC role
S.Island = "Whetstone"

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

-- can p learn this style now? -> ok, reason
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
	if (p.beli or 0) < need.beli then
		return false, "Not enough Doubloons."
	end
	return true
end

return S
