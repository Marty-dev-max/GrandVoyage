-- BossIntro (v0.25.113, owner): the first time you come near a boss (each spawned boss once), its name SLAMS into the
-- middle of the screen, then glides up to the top, a health bar slides in under it and fills from zero to full (so
-- the boss feels huge), and only then the boss music starts (State.bossIntroUntil keeps the music channel quiet,
-- Sailing.updateAudio reads it; State.lastBoss starts the boss track at the end). The boss roars right before the
-- music (owner, Bay Serpent first).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(script.Parent.Parent.UI.UIKit)
local Audio = require(script.Parent.Audio)
local State = require(script.Parent.Parent.State)
local Monsters = require(ReplicatedStorage.Shared.Config.Monsters)
local BossCine = require(ReplicatedStorage.Shared.Config.BossCine)
local SEA_Y = require(ReplicatedStorage.Shared.Config.GameConfig).SeaLevel or 0
local RunService = game:GetService("RunService")

local BossIntro = {}
local New, Tween, T = UI.New, UI.Tween, UI.Theme

local NEAR = 90 -- studs from your character
local SEA_NEAR = 320 -- a sea boss wakes for ships within its wakeRadius (150) and then circles them
local seen = setmetatable({}, { __mode = "k" })
local playing = false

-- 0.1.398 (owner): the cinematic opening (Config/BossCine): black bars slide in top + bottom, the camera glides onto
-- the boss and follows it while it rears up. Returns the "back" function: camera glides back to the player, bars out.
local function cineOpen(gui, model, c)
	local barT = New("Frame", { Name = "CineTop", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, c.bars), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 0, Parent = gui })
	local barB = New("Frame", { Name = "CineBottom", AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, c.bars), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 0, Parent = gui })
	Tween(barT, c.barsIn, { AnchorPoint = Vector2.new(0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Tween(barB, c.barsIn, { AnchorPoint = Vector2.new(0, 1) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	-- 0.1.423 (owner: "ซ่อน HUD ตอนคัตซีนบอสด้วย"): every other ScreenGui of ours (HUD, overlay, sailing panels,
	-- toasts) is switched off while the bars are in and comes back when they slide out; only the guis this turned off
	-- come back (one another system had already hidden stays hidden)
	-- 0.1.451 (Studio check #78): GVMorale (SeaMorale) switches itself back on while sailing, so the hide runs again
	-- every frame until showHud(); a gui some system turned on mid-cine comes back with the rest
	UI.SetHudHidden(true, "cine")
	local hidden, hiding = {}, true
	local function hideAll()
		for _, g in ipairs(Players.LocalPlayer.PlayerGui:GetChildren()) do
			if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
				g.Enabled = false
				if not table.find(hidden, g) then
					table.insert(hidden, g)
				end
			end
		end
	end
	hideAll()
	local function showHud()
		hiding = false
		UI.SetHudHidden(false, "cine")
		for _, g in ipairs(hidden) do
			if g.Parent then
				g.Enabled = true
			end
		end
		table.clear(hidden)
	end
	local cam = workspace.CurrentCamera
	local char = Players.LocalPlayer.Character
	local proot = char and char:FindFirstChild("HumanoidRootPart")
	local cam0, fov0 = cam.CFrame, cam.FieldOfView
	local off0 = proot and (cam0.Position - proot.Position) or Vector3.zero
	local type0 = cam.CameraType
	cam.CameraType = Enum.CameraType.Scriptable
	local function shot()
		local cf, size = model:GetBoundingBox()
		local base = cf.Position - Vector3.new(0, size.Y / 2, 0)
		base = Vector3.new(base.X, math.max(base.Y, SEA_Y), base.Z) -- 0.1.420: a boss still under water is framed at the surface
		local look = base + Vector3.new(0, size.Y * c.lookAt, 0)
		local from = proot and proot.Position or cam0.Position
		local dir = Vector3.new(from.X - base.X, 0, from.Z - base.Z)
		dir = dir.Magnitude > 0.5 and dir.Unit or Vector3.xAxis
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local pos = base + (dir * (1 - c.side) + side * c.side).Unit * c.dist + Vector3.new(0, c.height + size.Y * 0.25, 0)
		pos = Vector3.new(pos.X, math.max(pos.Y, SEA_Y + c.above), pos.Z) -- never under the sea
		return CFrame.lookAt(pos, look)
	end
	local mode, t0, from = "in", os.clock(), cam0
	local conn = RunService.RenderStepped:Connect(function()
		if hiding then
			hideAll()
		end
		if not model.Parent then
			mode = "back"
		end
		local k
		local goal
		if mode == "in" then
			k = math.clamp((os.clock() - t0) / c.zoomIn, 0, 1)
			k = 1 - (1 - k) ^ 3
			goal = model.Parent and shot() or from
			cam.CFrame = from:Lerp(goal, k)
			cam.FieldOfView = fov0 + (c.fov - fov0) * k
		elseif mode == "back" then
			k = math.clamp((os.clock() - t0) / c.back, 0, 1)
			k = k * k * (3 - 2 * k)
			local p = proot and proot.Parent and (proot.Position + off0) or cam0.Position
			goal = CFrame.new(p) * cam0.Rotation
			cam.CFrame = from:Lerp(goal, k)
			cam.FieldOfView = c.fov + (fov0 - c.fov) * k
		end
	end)
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		conn:Disconnect()
		showHud()
		cam.FieldOfView = fov0
		cam.CameraType = type0 == Enum.CameraType.Scriptable and Enum.CameraType.Custom or type0
	end
	return function()
		if mode == "back" or done then
			return
		end
		from, t0, mode = cam.CFrame, os.clock(), "back"
		showHud()
		Tween(barT, c.barsIn, { AnchorPoint = Vector2.new(0, 1) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(barB, c.barsIn, { AnchorPoint = Vector2.new(0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(c.back, finish)
		task.delay(math.max(c.back, c.barsIn) + 0.05, function()
			barT:Destroy()
			barB:Destroy()
		end)
	end, finish
end

local function play(model)
	playing = true
	local cineId = model:GetAttribute("CineFor") == Players.LocalPlayer.UserId and model:GetAttribute("CineId")
	local cine = cineId and BossCine.Get(cineId)
	local mon = Monsters[model:GetAttribute("MonsterId") or ""]
	local name = string.upper(mon and mon.name or model.Name)
	local lvl = model:GetAttribute("Level") or (mon and mon.level) or 1
	local DUR = 6
	State.bossIntroUntil = os.clock() + DUR
	State.bossIntroMarch = os.clock() + DUR -- 0.1.452: Sailing.updateAudio plays MusicBossIntro under the cine

	local gui = New("ScreenGui", { Name = "BossIntro", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 40, Parent = Players.LocalPlayer.PlayerGui })
	local root = New("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 1), Parent = gui }) -- UIScale shrinks toward the anchor: keep it centered
	local sc = New("UIScale", { Scale = UI.GetScale and UI.GetScale() or 1, Parent = root })
	-- 0.1.345 (owner via S2 QA, phone): the boss name + HP bar sat on the quest tracker's 2nd row (top-left on touch
	-- screens). There they centre in the free strip between the tracker and the right-hand button column instead;
	-- UI.BossShift (screen px) lets the HUD's damage panel under it follow
	UI.BossShift = 0
	-- 0.1.347 (owner: "measure from the text width"): the tracker's text overflowed its frame (frame edge 270, text
	-- to 287), so the free strip starts at the right end of the widest visible text line (TextBounds), not at the
	-- frame edge; re-measured every 0.2 s while the bar stays up, so a new / longer quest title moves it along
	local function placeShift()
		if not UI.IsMobile then
			return
		end
		local shift = 0
		pcall(function()
			local tracker = UI.Root:FindFirstChild("QuestTracker")
			local vp = workspace.CurrentCamera.ViewportSize
			if tracker and tracker.Visible and tracker.AbsoluteSize.X > 0 then
				local edge = tracker.AbsolutePosition.X + tracker.AbsoluteSize.X
				for _, d in ipairs(tracker:GetDescendants()) do
					if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 1 then
						local shown = true
						local a = d
						while a and a ~= tracker do
							if a:IsA("GuiObject") and not a.Visible then
								shown = false
								break
							end
							a = a.Parent
						end
						if shown then
							local w = math.min(d.TextBounds.X, d.TextWrapped and d.AbsoluteSize.X or math.huge)
							local x = d.AbsolutePosition.X
							if d.TextXAlignment == Enum.TextXAlignment.Center then
								x += (d.AbsoluteSize.X + w) / 2
							elseif d.TextXAlignment == Enum.TextXAlignment.Right then
								x += d.AbsoluteSize.X
							else
								x += w
							end
							edge = math.max(edge, x)
						end
					end
				end
				local left = edge + 12
				local right = vp.X - 120 -- (BLOCK / LOCK / Haki / attack column)
				shift = math.max(0, math.floor((left + right) / 2 - vp.X / 2))
			end
		end)
		if shift ~= UI.BossShift or root.Position.X.Offset ~= shift then
			UI.BossShift = shift
			root.Position = UDim2.new(0.5, shift, 0, 0)
		end
	end
	placeShift()
	local _ = sc
	-- a dark band behind the name while it sits in the middle
	local band = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.new(1.2, 0, 0, 150), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
	New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.3), NumberSequenceKeypoint.new(0.75, 0.3), NumberSequenceKeypoint.new(1, 1) }), Parent = band })
	local holder = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(900, 120), BackgroundTransparency = 1, Parent = root })
	local hs = New("UIScale", { Scale = 3, Parent = holder })
	local title = UI.Text(holder, name, 64, Color3.fromRGB(255, 90, 80), "Display", { Size = UDim2.new(1, 0, 0, 76), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextTransparency = 1 })
	local stroke = New("UIStroke", { Color = Color3.fromRGB(30, 6, 10), Thickness = 5, Transparency = 1, Parent = title })
	local sub = UI.Text(holder, "BOSS  •  Lv." .. lvl, 22, Color3.fromRGB(255, 220, 120), "Display", { Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextTransparency = 1 })
	New("UIStroke", { Color = T.Edge, Thickness = 3, Parent = sub })

	-- 0) 0.1.398 cinematic (only for the player whose first sail woke it): bars + camera onto the boss first
	local cineBack
	if cine then
		cineBack, BossIntro.cineFinish = cineOpen(gui, model, cine)
		task.wait(cine.nameAt)
	end

	-- 1) SLAM: drops in from huge, a hard boom, the screen jolts
	Tween(band, 0.15, { BackgroundTransparency = 0 })
	Tween(hs, 0.16, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Tween(title, 0.12, { TextTransparency = 0 })
	Tween(stroke, 0.12, { Transparency = 0 })
	task.wait(0.16)
	Audio.Play("FinisherBoom", { volume = 0.9 })
	for i = 1, 6 do
		holder.Position = UDim2.new(0.5, math.random(-14, 14) / i, 0.45, math.random(-10, 10) / i)
		task.wait(0.03)
	end
	holder.Position = UDim2.fromScale(0.5, 0.45)
	Tween(sub, 0.25, { TextTransparency = 0 })
	task.wait(0.9)

	-- 2) the name glides up to the top of the screen and shrinks, the band fades
	Tween(band, 0.4, { BackgroundTransparency = 1 })
	Tween(holder, 0.45, { Position = UDim2.new(0.5, 0, 0, 120) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	Tween(hs, 0.45, { Scale = 0.55 }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	Tween(sub, 0.3, { TextTransparency = 1 })
	task.wait(0.45)
	if cineBack then
		cineBack() -- the name is at the top: camera back to the player, bars out (the fight starts at cine.freeze)
	end

	-- 3) the health bar slides in under it and fills from 0 to full
	local barBox = New("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(1.6, 0, 0, 162), Size = UDim2.fromOffset(520, 30), BackgroundColor3 = T.PanelDeep, Parent = root })
	UI.Stroke(barBox, T.Edge, 3)
	local fill = New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(235, 60, 60), BorderSizePixel = 0, Parent = barBox })
	UI.Gradient(fill, Color3.fromRGB(255, 120, 110), Color3.fromRGB(190, 30, 40), 90)
	UI.Gloss(fill) -- 0.1.357
	local maxHp = model:GetAttribute("MaxHP") or 1
	local num = UI.Text(barBox, "0 / " .. UI.Format(maxHp), 16, Color3.new(1, 1, 1), "Number", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
	New("UIStroke", { Color = T.Edge, Thickness = 2, Parent = num })
	Tween(barBox, 0.3, { Position = UDim2.new(0.5, 0, 0, 162) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.wait(0.3)
	local FILL = 1.2
	local t0, lastTick = os.clock(), 0
	while os.clock() - t0 < FILL do
		local k = (os.clock() - t0) / FILL
		k = 1 - (1 - k) ^ 2
		fill.Size = UDim2.fromScale(k, 1)
		num.Text = UI.Format(math.floor(maxHp * k)) .. " / " .. UI.Format(maxHp)
		if os.clock() - lastTick > 0.07 then
			lastTick = os.clock()
			Audio.Play("BlkTick", { volume = 0.35, pitch = 0.8 + k * 0.6 })
		end
		task.wait()
	end
	fill.Size = UDim2.fromScale(1, 1)
	num.Text = UI.Format(maxHp) .. " / " .. UI.Format(maxHp)
	Audio.Play("CardBass", { volume = 0.6 })

	-- 4) (owner) the boss ROARS before the music: loud roar from the boss + a global one, the camera rumbles
	-- 0.1.446: a captain with a voiced line (Config/Sounds VoiceBoss_<MonsterId>, ElevenLabs) speaks it instead of the roar,
	-- and the music waits a little longer so the line is heard
	State.bossIntroMarch = 0 -- 0.1.452: the march drops out so the roar / line lands in silence
	local voice = "VoiceBoss_" .. tostring(model:GetAttribute("MonsterId") or "")
	if Audio.Has(voice) then
		State.bossIntroUntil = os.clock() + 3.5
		Audio.Play(voice, { volume = 1 })
	else
		State.bossIntroUntil = os.clock() + 2
		if model.Parent then
			Audio.Play("BossRoar", { pos = model:GetPivot().Position, volume = 1 })
		end
		Audio.Play("BossRoar", { volume = 0.7, pitch = 0.85 })
	end
	local cam = workspace.CurrentCamera
	local s0 = os.clock()
	while os.clock() - s0 < 1.3 do
		local k = 1 - (os.clock() - s0) / 1.3
		cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * 0.5 * k, (math.random() - 0.5) * 0.5 * k, 0)
		task.wait()
	end
	-- 5) music in. v0.25.139 (owner): the name + bar STAY at the top while the boss lives and you are near it (live
	-- HP); the HUD target bar steps aside for it (State.bossBar). Gone when the boss dies or you leave for 3 s.
	State.bossIntroUntil = 0
	State.lastBoss = os.clock()
	State.bossBar = model
	local far = model:GetAttribute("SeaState") ~= nil and 420 or 170
	local away = 0
	while model.Parent and (model:GetAttribute("HP") or 0) > 0 do
		local hp, mx = model:GetAttribute("HP") or 0, model:GetAttribute("MaxHP") or maxHp
		fill.Size = UDim2.fromScale(math.clamp(hp / math.max(1, mx), 0, 1), 1)
		num.Text = UI.Format(math.max(0, math.floor(hp))) .. " / " .. UI.Format(mx)
		local char = Players.LocalPlayer.Character
		local r = char and char:FindFirstChild("HumanoidRootPart")
		local p = model:GetPivot().Position
		if not r or Vector2.new(p.X - r.Position.X, p.Z - r.Position.Z).Magnitude > far then
			away += 0.2
		else
			away = 0
		end
		if away >= 3 then
			break
		end
		placeShift()
		task.wait(0.2)
	end
	if State.bossBar == model then
		State.bossBar = nil
	end
	if (model:GetAttribute("HP") or 0) <= 0 and away < 3 then
		State.feastWin = os.clock() + 45 -- 0.1.452: boss down = the feast music (Sailing.updateAudio)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") then
			Tween(d, 0.4, { TextTransparency = 1 })
		elseif d:IsA("UIStroke") then
			Tween(d, 0.4, { Transparency = 1 })
		elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
			Tween(d, 0.4, { BackgroundTransparency = 1 })
		end
	end
	task.wait(0.45)
	gui:Destroy()
	playing = false
end

function BossIntro.Start()
	task.spawn(function()
		while true do
			task.wait(0.3)
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local folder = workspace:FindFirstChild("Monsters")
			if root and folder and not playing then
				for _, m in ipairs(folder:GetChildren()) do
					if m:GetAttribute("Boss") and not seen[m] and (m:GetAttribute("HP") or 1) > 0 then
						local p = m:GetPivot().Position
						-- a sea boss (SeaState from MonsterService) waits under the water: intro once it rises, from
						-- further away (you are on a ship and it surfaces around you)
						local sea = m:GetAttribute("SeaState")
						local ok
						if sea ~= nil then
							ok = (sea == "rising" or sea == "fight") and Vector2.new(p.X - root.Position.X, p.Z - root.Position.Z).Magnitude < SEA_NEAR
						else
							ok = (p - root.Position).Magnitude < NEAR
						end
						if ok then
							seen[m] = true
							playing = true
							task.spawn(function()
								local fine, err = pcall(play, m)
								if not fine then
									-- never leave the music muted or the next intro blocked
									warn("[BossIntro]", err)
									if BossIntro.cineFinish then
										pcall(BossIntro.cineFinish) -- never leave the camera stuck on the boss
									end
									State.bossIntroUntil = 0
									State.bossBar = nil
									State.lastBoss = os.clock()
									local g = Players.LocalPlayer.PlayerGui:FindFirstChild("BossIntro")
									if g then
										g:Destroy()
									end
								end
								playing = false
							end)
							break
						end
					end
				end
			end
		end
	end)
end

return BossIntro
