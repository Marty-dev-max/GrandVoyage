-- WallWard (pure geometry, docs/Plan-Council.md sec 7): is a position "on" the Crimson Wall or Backflow Peak's face,
-- outside the canal? Used by Services/WallWardService every tick and by tools/test.luau. Only the middle wall and the
-- mountain count (the world-edge walls do not). Numbers: Config/Council WallWard, Shared/Modules/WorldShape.
local Shared = script.Parent.Parent
local Islands = require(Shared.Config.Islands)
local Council = require(Shared.Config.Council)
local G = require(Shared.Modules.WorldShape)

local W = {}

-- the canal climbs from the Mouth (sea level) up to the summit pass near the Peak: a strip along MouthDir
local CANAL_A = G.Peak
local CANAL_B = G.Mouth + G.MouthDir * 300

function W.InCanal(x, z)
	local half = (Islands.RedLine.canalWidth or 220) / 2 + Council.WallWard.canalMargin
	return (G.SegDist(Vector2.new(x, z), CANAL_A, CANAL_B)) < half
end

-- returns true + the unit push direction (out of the wall, toward the Azure East) when pos is warded
function W.Check(pos)
	local cfg = Council.WallWard
	if pos.Y < cfg.minHeight then
		return false
	end
	local x, z = pos.X, pos.Z
	local dWall = x - G.West -- the Crimson Wall's sea face runs north-south at x = West
	local p2 = Vector2.new(x, z)
	local fromPeak = p2 - G.Peak
	local dMount = fromPeak.Magnitude - G.MountR
	if math.min(dWall, dMount) > cfg.faceMargin then
		return false
	end
	if W.InCanal(x, z) then
		return false
	end
	if dMount < dWall and fromPeak.Magnitude > 1 then
		local u = fromPeak.Unit
		return true, Vector3.new(u.X, 0, u.Y)
	end
	return true, Vector3.new(1, 0, 0)
end

return W
