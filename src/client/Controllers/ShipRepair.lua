-- ShipRepair (Ships v3 N3, 0.1.272; docs/Plan-Ships-v3.md sec 2): the repair points on your ship. Every prompt the
-- server tags "GVRepair" (a leak, the hull, the mast, the helm, a broken gun; attributes RepairKind / RepairPoint)
-- opens the Shipwright Timing Bar here: RepairPointStart checks the items (Patch Planks / Sail Cloth + a Carpenter's
-- Hammer) and gives the bar, RepairPointFinish judges it. Green = done at once (x1.5), otherwise the repair lands
-- after the point's time (the server notifies the result).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Modules.Net)
local MasteryCfg = require(ReplicatedStorage.Shared.Config.Mastery)
local UI = require(script.Parent.Parent.UI.UIKit)
local TimingBar = require(script.Parent.Parent.UI.TimingBar)

local ShipRepair = {}
local busy = false

local function run(prompt)
	if busy or TimingBar.Busy() then
		return
	end
	busy = true
	local ok, err = pcall(function()
		local res = Net.Request("RepairPointStart", { kind = prompt:GetAttribute("RepairKind"), point = prompt:GetAttribute("RepairPoint") })
		if not (res and res.ok and res.data) then
			if res and res.msg then
				UI.Toast(res.msg, "bad")
			end
			return
		end
		local data = res.data
		local t = TimingBar.Run(data, { title = data.title or "Repairing...", color = MasteryCfg.Fields.Shipwright.color })
		local fin = Net.Request("RepairPointFinish", { token = data.token, t = t })
		if fin and fin.ok and fin.data and fin.data.wait then
			UI.Toast(string.format("Hammering... %.1fs", fin.data.wait), "info")
		elseif fin and fin.msg then
			UI.Toast(fin.msg, fin.ok and "good" or "bad")
		end
	end)
	busy = false
	if not ok then
		warn("[ShipRepair]", err)
	end
end

function ShipRepair.Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who == Players.LocalPlayer and CollectionService:HasTag(prompt, "GVRepair") then
			task.spawn(run, prompt)
		end
	end)
end

return ShipRepair
