-- HitMarker (client, 0.1.246-remake, owner: "a hit marker when a ranged weapon's shot lands"): when YOUR ranged shot
-- (slingshot, gun, the Doctor's powders: anything WeaponInfo.ShotOf fires) hits a monster or a player, an X flashes
-- around the crosshair with a soft tick. Crits are red, a kill is a bigger, deeper red with a double tick, a
-- blocked hit is fainter. Driven ONLY by the server's confirmation (CombatService hitTarget -> Net.Push "HitMarker" to
-- the shooter alone), so it never shows on a miss and nobody else sees it.
-- The look is the owner-editable 2D template ReplicatedStorage.VFXTemplates.HitMarker (Shared/Modules/VFXTemplates,
-- docs/VFX-Templates.md). It sits where the crosshair is (Controllers/Crosshair: the mouse, the screen center under
-- Shift Lock, the touch aim), else on the target.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Modules.Net)
local Kit = require(script.Parent.VFXKit)
local Audio = require(script.Parent.Audio)
local SlingCharge = require(script.Parent.SlingCharge)

local HitMarker = {}
HitMarker.Stats = { shown = 0, last = "-" }

local WHITE = Color3.new(1, 1, 1)
local gui
local current -- { frame, conn }

-- where the crosshair is, in this gui's space (it ignores the top-bar inset, like the Crosshair gui)
local function aimPoint(pos)
	local cam = workspace.CurrentCamera
	local center = cam and cam.ViewportSize / 2 or Vector2.zero
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return center
	end
	if SlingCharge.TouchAiming() then
		local a = SlingCharge.Aim()
		if a then
			return a + GuiService:GetGuiInset()
		end
	end
	if UserInputService.MouseEnabled then
		return UserInputService:GetMouseLocation()
	end
	-- a touch screen with no aim held (a tap, Auto Battle): on the target itself
	if cam and typeof(pos) == "Vector3" then
		local v, on = cam:WorldToViewportPoint(pos)
		if on then
			return Vector2.new(v.X, v.Y)
		end
	end
	return center
end

local function clear()
	if current then
		current.conn:Disconnect()
		current.frame:Destroy()
		current = nil
	end
end

-- d = { crit, kill, blocked, head, pvp, pos } from the server
function HitMarker.Show(d)
	d = type(d) == "table" and d or {}
	if not gui then
		return
	end
	local tpl = Kit.Get("HitMarker")
	local src = tpl and tpl:FindFirstChild("Marker")
	if not src or not src:IsA("GuiObject") then
		return
	end
	local function attr(k, default)
		local v = tpl:GetAttribute(k)
		if v == nil then
			return default
		end
		return v
	end
	local color = (d.head and attr("HeadColor", WHITE)) or (d.kill and attr("KillColor", WHITE)) or (d.crit and attr("CritColor", WHITE)) or WHITE
	local scale = (d.kill and attr("KillScale", 1.3)) or (d.crit and attr("CritScale", 1.15)) or 1
	local dur = d.kill and attr("KillDuration", 0.38) or attr("Duration", 0.22)
	local fade0 = d.blocked and attr("BlockedTransparency", 0.5) or 0

	clear() -- a new hit replaces the last marker at once (rapid fire reads as a flicker of ticks)
	local f = src:Clone()
	local fades = {}
	for _, e in ipairs(f:GetDescendants()) do
		if e:IsA("GuiObject") then
			if e:GetAttribute("Tint") then
				if e:IsA("ImageLabel") or e:IsA("ImageButton") then
					e.ImageColor3 = color
				else
					e.BackgroundColor3 = color
				end
			end
			local prop = (e:IsA("ImageLabel") or e:IsA("ImageButton")) and "ImageTransparency" or "BackgroundTransparency"
			if e[prop] < 1 then
				e[prop] = e[prop] + (1 - e[prop]) * fade0
				table.insert(fades, { e, prop })
			end
		elseif e:IsA("UIStroke") then
			e.Transparency = e.Transparency + (1 - e.Transparency) * fade0
			table.insert(fades, { e, "Transparency" })
		end
	end
	local ui = Instance.new("UIScale")
	ui.Scale = scale * attr("Pop", 1.45)
	ui.Parent = f
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	local p = aimPoint(d.pos)
	f.Position = UDim2.fromOffset(p.X, p.Y)
	f.Parent = gui
	-- stays on the crosshair while it shows (the mouse keeps moving)
	local conn = RunService.RenderStepped:Connect(function()
		local q = aimPoint(d.pos)
		f.Position = UDim2.fromOffset(q.X, q.Y)
	end)
	local mine = { frame = f, conn = conn }
	current = mine
	TweenService:Create(ui, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = scale }):Play()
	task.delay(dur * 0.4, function()
		if current ~= mine then
			return
		end
		local ti = TweenInfo.new(dur * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, fd in ipairs(fades) do
			TweenService:Create(fd[1], ti, { [fd[2]] = 1 }):Play()
		end
		TweenService:Create(ui, ti, { Scale = scale * 0.9 }):Play()
	end)
	task.delay(dur + 0.05, function()
		if current == mine then
			clear()
		end
	end)
	-- the tick: crits a little deeper, a kill deeper still and doubled
	local sound = attr("Sound", "BlkTick")
	local pitch = attr("Pitch", 1.35) * (d.kill and 0.8 or d.crit and 0.9 or 1)
	local volume = attr("Volume", 0.5) * (d.blocked and 0.6 or 1)
	Audio.Play(sound, { pitch = pitch, volume = volume })
	if d.kill then
		task.delay(0.07, Audio.Play, sound, { pitch = pitch * 0.85, volume = volume })
	end
	HitMarker.Stats.shown += 1
	HitMarker.Stats.last = (d.kill and "kill" or d.crit and "crit" or "hit") .. (d.blocked and " blocked" or "") .. (d.pvp and " pvp" or "")
end

function HitMarker.Start()
	gui = Instance.new("ScreenGui")
	gui.Name = "HitMarker"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 31 -- over the Crosshair (30)
	gui:SetAttribute("PxKeep", true)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Net.OnPush("HitMarker", HitMarker.Show)
end

return HitMarker
