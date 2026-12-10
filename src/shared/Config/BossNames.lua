-- Display names of bosses whose name is still open with the owner: change the ONE line here and every text that
-- names them follows (Config/Monsters, Items, Legends, Quests, Titles read it). Ids never change (ArmadaAdmiral).
-- full = how the boss is called; short = the bare name inside other words ("Kriex's Crimson Cape").
local N = {}

-- Iron Armada boss: "Don Gorrack" (0.1.119) -> "Don Kriex" (0.1.304, owner exception 10 Dec 2026, see CLAUDE.md: chosen
-- after the warning that it is one letter from a One Piece armada captain).
N.ArmadaAdmiral = { full = "Don Kriex", short = "Kriex" }

return N
