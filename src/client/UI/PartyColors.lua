-- PartyColors (GUI v2 phase C, 0.1.309-remake): one colour per party member, the same on the HUD party list, the
-- Crew window's Party tab and the World Map pins. The colour follows the member's place in the server's party list
-- (PartyService push order), so every member sees the same colour for the same person.
local Players = game:GetService("Players")
local State = require(script.Parent.Parent.State)

local PC = {}

PC.Palette = {
	Color3.fromRGB(80, 200, 255), -- cyan
	Color3.fromRGB(255, 150, 60), -- orange
	Color3.fromRGB(140, 230, 90), -- lime
	Color3.fromRGB(255, 110, 190), -- pink
	Color3.fromRGB(170, 130, 255), -- violet
	Color3.fromRGB(255, 220, 80), -- yellow
}
PC.Solo = Color3.fromRGB(235, 235, 245) -- you, outside a party

function PC.Members()
	local out = {}
	for _, m in ipairs(State.party or {}) do
		if type(m) == "table" and m.userId then
			table.insert(out, m)
		end
	end
	return out
end

function PC.Of(userId)
	for i, m in ipairs(PC.Members()) do
		if m.userId == userId then
			return PC.Palette[(i - 1) % #PC.Palette + 1]
		end
	end
	return PC.Solo
end

-- the member's character root, or nil (not loaded / streamed out)
function PC.Root(userId)
	local pl = Players:GetPlayerByUserId(userId)
	local ch = pl and pl.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

-- HP and SP fractions (0..1) for a member: Humanoid health, SP / MaxSP attributes
function PC.Vitals(userId)
	local pl = Players:GetPlayerByUserId(userId)
	local hum = pl and pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
	local hp = hum and math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1) or 0
	local sp = pl and math.clamp((pl:GetAttribute("SP") or 0) / math.max(1, pl:GetAttribute("MaxSP") or 1), 0, 1) or 0
	return hp, sp, pl
end

return PC
