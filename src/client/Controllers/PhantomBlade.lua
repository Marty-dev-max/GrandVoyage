-- PhantomBlade (0.1.59): the Phantom Edge third blade (WeaponService mounts "GVWeapon_SwordF" welded behind the right
-- shoulder) drifts on every client: the welded original is hidden locally and an anchored copy follows it with a
-- slow bob + sway (BulkMoveTo). Cosmetic only; the server blade stays where it is. Same idea as HeritageAnim.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PhantomBlade = {}

local BOB, BOB_SPEED, SWAY = 0.28, 2.2, math.rad(7)
local NAME = "GVWeapon_SwordF"

local live = {} -- original model -> { copy, parts = { orig }, cparts = { copy part }, offs = { CFrame from pivot } }
local folder

local function drop(orig)
	local s = live[orig]
	if s then
		s.copy:Destroy()
		for _, p in ipairs(s.parts) do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		live[orig] = nil
	end
end

local function add(orig)
	local copy = orig:Clone()
	local s = { copy = copy, parts = {}, cparts = {}, offs = {}, phase = math.random() * 6 }
	local pivot = orig:GetPivot()
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("WeldConstraint") or d:IsA("Weld") then
			d:Destroy()
		end
	end
	local origParts, copyParts = {}, {}
	for _, d in ipairs(orig:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(origParts, d)
		end
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			table.insert(copyParts, d)
		end
	end
	for i, p in ipairs(origParts) do -- Clone keeps descendant order, so the lists pair up
		if copyParts[i] then
			table.insert(s.parts, p)
			table.insert(s.cparts, copyParts[i])
			table.insert(s.offs, pivot:ToObjectSpace(p.CFrame))
		end
	end
	copy.Parent = folder
	live[orig] = s
end

local function step()
	local t = os.clock()
	local found = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local m = pl.Character and pl.Character:FindFirstChild(NAME)
		if m then
			found[m] = true
			if not live[m] then
				add(m)
			end
		end
	end
	local parts, cfs = {}, {}
	for orig, s in pairs(live) do
		if not found[orig] or not orig.Parent then
			drop(orig)
		else
			local ph = s.phase + t
			-- bob straight up/down in world space, tilt about the blade's local X (BladeModel: length along Z)
			local base = (orig:GetPivot() + Vector3.new(0, math.sin(ph * BOB_SPEED) * BOB, 0)) * CFrame.Angles(math.sin(ph * BOB_SPEED * 0.5) * SWAY, 0, 0)
			for i, p in ipairs(s.parts) do
				p.LocalTransparencyModifier = 1 -- re-hidden every frame: the camera resets it on your own character
				table.insert(parts, s.cparts[i])
				table.insert(cfs, base * s.offs[i])
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function PhantomBlade.Start()
	folder = Instance.new("Folder")
	folder.Name = "GVPhantomBlades"
	folder.Parent = workspace
	RunService.RenderStepped:Connect(step)
end

return PhantomBlade
