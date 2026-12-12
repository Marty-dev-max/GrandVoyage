-- Faces (Fruits v3 F7, 0.1.248, owner: "facial expressions for players AND monsters: blink, look at things, hurt,
-- drowning, and other faces that fit the moment"). CLIENT side, purely cosmetic: a voxel face (VoxelChar) is a stack of
-- Decals named "FaceDecal" (attribute Img = its FaceImages key: eye<N>_white|iris|iris2|over, mouth<N>, mark<Name>).
-- An expression swaps the eye set and/or the mouth for another of the SAME images players pick in Edit Character
-- (Closed, Squint, Shout ...), only on this client, then puts the look's own face back. No new images needed, and the
-- eye colors stay (the iris tint lives on the Decal, not in the image).
--   Faces.Set(model, name, { hold = true } | { secs = n })  hold = until Clear (cutscenes); secs = a timed face
--   Faces.Clear(model)                                      back to the look's own face (+ drops any hold)
--   Faces.SetAuto(model, name|nil)                          a lasting state face (dead, drowning, dazed ...) from Controllers/Faces
--   Faces.Blink(model, secs)                                eyes shut for a moment (under any face that keeps its own eyes)
--   Faces.Look(model, x, y)                                 the irises glance -1..1 across / up (client-made copies on a Weld)
--   Faces.Play(model, { { t, name, secs }, ... })           a timed sequence (eating a fruit)
-- Priority: hold > timed > auto; a blink closes the eyes of any of them that does not set its own eyes.
-- Cutscene.lua finds this module by name (Shared/Modules/Faces with Set + Clear) and drives its `expr` tracks with it.
local Config = script.Parent.Parent.Config
local Looks = require(Config.Looks)
local okImg, FaceImages = pcall(require, Config.FaceImages)
if not okImg then
	FaceImages = {}
end
-- 0.1.471 ink eyes (Config/Eyes): layers "ink<Style>_<e>_<base|pupil|brow>"; an expression's classic eye name picks
-- the ink expression <e> (Eyes.ExprOf: closed / angry / surprised, else neutral)
local Eyes = require(Config.Eyes)
Eyes.Merge(FaceImages)

local Faces = {}

-- every face by Edit Character names (Looks.Eyes / Looks.Mouths); nil = keep the look's own
Faces.EXPR = {
	Neutral = {},
	Blink = { eyes = "Closed", secs = 0.13 },
	-- hurt / danger
	Hurt = { eyes = "Squint", mouth = "Clench", secs = 0.45 },
	Pain = { eyes = "Closed", mouth = "Shout", secs = 0.8 },
	Dead = { eyes = "Spiral", mouth = "Open" },
	Dazed = { eyes = "Spiral", mouth = "Nervous" },
	Fear = { eyes = "Shocked", mouth = "Nervous" },
	Weak = { eyes = "Tired", mouth = "Nervous" },
	HoldBreath = { eyes = "Squint", mouth = "Pucker" },
	Drowning = { eyes = "Teary", mouth = "Open" },
	PuffCheeks = { eyes = "Wide", mouth = "Pucker" }, -- 0.1.389: holding the last breath under water (cutscenes)
	Gasp = { eyes = "Shocked", mouth = "Open" }, -- 0.1.389: the breath bursts out (cutscenes, with mouth bubbles)
	-- moods (also the cutscene `expr` names)
	Surprised = { eyes = "Wide", mouth = "Open", secs = 1.2 },
	Angry = { eyes = "Glare", mouth = "Snarl", secs = 1.2 },
	Shout = { eyes = "Fierce", mouth = "Shout", secs = 0.55 },
	Focused = { eyes = "Determined", mouth = "Flat" },
	Determined = { eyes = "Determined", mouth = "Clench" },
	Grim = { eyes = "Stern", mouth = "Frown" },
	Smile = { eyes = "Happy", mouth = "Smile" },
	Smirk = { eyes = "Sly", mouth = "Smirk" },
	Happy = { eyes = "Happy", mouth = "Laugh", secs = 2.2 },
	Sad = { eyes = "Teary", mouth = "Sad" },
	-- eating a Cursed Fruit (FruitEat: bite -> chew -> bitter -> gag -> throw up -> wipe)
	Bite = { mouth = "Open", secs = 0.3 },
	Chew = { mouth = "Pucker", secs = 0.3 },
	Bitter = { eyes = "Squint", mouth = "Scowl", secs = 0.6 },
	Gag = { eyes = "Closed", mouth = "Sneer", secs = 0.4 },
	Vomit = { eyes = "Closed", mouth = "Shout", secs = 0.6 },
	Queasy = { eyes = "Tired", mouth = "Frown", secs = 1.2 },
}

local EYE, MOUTH = {}, {}
for i, n in ipairs(Looks.Eyes) do
	EYE[n] = i
end
for i, n in ipairs(Looks.Mouths) do
	MOUTH[n] = i
end

local state = setmetatable({}, { __mode = "k" }) -- model -> st

local function now()
	return os.clock()
end

-- the face decals of a model (a character, a monster, a VoxelBody or a preview model); clones made for Look are skipped
local function scan(model)
	local st = { layers = {}, looks = nil, look = Vector2.zero }
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Decal") and d.Name == "FaceDecal" then
			local key = d:GetAttribute("Img")
			if type(key) == "string" then
				local n, suffix = string.match(key, "^eye(%d+)_(%a+%d?)$")
				local style, ex, layer = string.match(key, "^ink(%a+)_(%a)_(%a+)$")
				if n then
					table.insert(st.layers, { decal = d, kind = "eye", suffix = suffix, base = key, cur = key })
				elseif style then
					table.insert(st.layers, { decal = d, kind = "ink", style = style, expr = ex, suffix = layer, base = key, cur = key })
				elseif string.match(key, "^mouth%d+$") then
					table.insert(st.layers, { decal = d, kind = "mouth", base = key, cur = key })
				end
			end
		end
	end
	return st
end

local function get(model)
	if typeof(model) ~= "Instance" then
		return nil
	end
	local st = state[model]
	-- the look was rebuilt (VoxelChar.Apply again): every old decal left with the old VoxelBody
	if st and (#st.layers == 0 or not st.layers[1].decal.Parent) then
		st = nil
	end
	if not st then
		st = scan(model)
		if #st.layers == 0 then
			return nil
		end
		state[model] = st
	end
	return st
end

local function current(st)
	local t = now()
	if st.hold then
		return st.hold
	end
	if st.timed and t < st.timed[2] then
		return st.timed[1]
	end
	st.timed = nil
	return st.auto
end

local function apply(st)
	local e = Faces.EXPR[current(st) or ""] or {}
	local eyes = e.eyes
	if not eyes and st.blinkUntil and now() < st.blinkUntil then
		eyes = "Closed"
	end
	local ei, mi = eyes and EYE[eyes], e.mouth and MOUTH[e.mouth]
	for _, l in ipairs(st.layers) do
		local key
		if l.kind == "eye" then
			key = ei and ("eye" .. ei .. "_" .. l.suffix) or l.base
		elseif l.kind == "ink" then
			local x = eyes and (Eyes.ExprOf[eyes] or "n") or l.expr
			key = "ink" .. l.style .. "_" .. x .. "_" .. l.suffix
		else
			key = mi and ("mouth" .. mi) or l.base
		end
		if key ~= l.cur then
			l.cur = key
			local d = l.look or l.decal
			if d.Parent then
				d.Texture = FaceImages[key] or ""
			end
		end
	end
end

-- re-check timed faces / blinks running out (Controllers/Faces calls it ~10 times a second for faces near the camera)
function Faces.Step(model)
	local st = get(model)
	if st then
		apply(st)
	end
end

function Faces.Set(model, name, opts)
	local st = get(model)
	if not st then
		return false
	end
	opts = opts or {}
	local e = Faces.EXPR[name]
	if opts.hold then
		st.hold = e and name or "Neutral"
	elseif e then
		st.timed = { name, now() + (opts.secs or e.secs or 1) }
	end
	apply(st)
	return true
end

function Faces.Clear(model)
	local st = get(model)
	if st then
		st.hold, st.timed = nil, nil
		apply(st)
	end
end

function Faces.SetAuto(model, name)
	local st = get(model)
	if st and st.auto ~= name then
		st.auto = name
		apply(st)
	end
end

function Faces.Current(model)
	local st = get(model)
	return st and current(st) or nil
end

function Faces.Blink(model, secs)
	local st = get(model)
	if st then
		st.blinkUntil = now() + (secs or 0.13)
		apply(st)
	end
end

function Faces.Play(model, seq)
	for _, s in ipairs(seq) do
		task.delay(s[1], function()
			if model.Parent then
				Faces.Set(model, s[2], { secs = s[3] })
			end
		end)
	end
end

-- ===== eyes that glance around =====
-- Decals cannot slide, so the iris layers get a client-side copy of their plate on a Weld to the head (C0 nudged by
-- the glance) and the original iris Decals go invisible on this client. Only plates welded to a moving head qualify
-- (anchored previews in ViewportFrames are left alone).
local function anchorOf(l)
	local plate = l.decal.Parent
	local wc = plate and plate:FindFirstChildOfClass("WeldConstraint")
	local anchor = wc and (wc.Part0 == plate and wc.Part1 or wc.Part0)
	return anchor and anchor:IsA("BasePart") and anchor or nil, plate
end
local function rigLook(st)
	-- 0.1.249: check every iris plate first (a half-rigged face hid one iris for good); false = this face never glances
	local irises = {}
	for _, l in ipairs(st.layers) do
		if (l.kind == "eye" and (l.suffix == "iris" or l.suffix == "iris2")) or (l.kind == "ink" and l.suffix == "pupil") then
			if not anchorOf(l) then
				return false
			end
			table.insert(irises, l)
		end
	end
	local looks = {}
	for _, l in ipairs(irises) do
		do
			local anchor, plate = anchorOf(l)
			local c = plate:Clone()
			c.Name = "FaceLook"
			for _, x in ipairs(c:GetChildren()) do
				if x:IsA("Decal") then
					x.Name = "FaceDecalLook" -- (scan skips it)
				else
					x:Destroy()
				end
			end
			c.Anchored = false
			c.Massless = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			local base = anchor.CFrame:ToObjectSpace(plate.CFrame)
			local w = Instance.new("Weld")
			w.Part0 = anchor
			w.Part1 = c
			w.C0 = base
			w.Parent = c
			c.Parent = plate.Parent
			l.look = c:FindFirstChildOfClass("Decal")
			l.look.Texture = FaceImages[l.cur] or ""
			l.decal.Transparency = 1
			-- ink pupils are clipped to the sclera: they only shift a little (sx / sy)
			local ink = l.kind == "ink"
			table.insert(looks, { weld = w, base = base, w = plate.Size.X, h = plate.Size.Y, sx = ink and 0.022 or 0.055, sy = ink and 0.025 or 0.08 })
		end
	end
	return #looks > 0 and looks or false
end

-- x: -1..1 toward the face's own left..right as seen from the front (screen-left = model +X), y: -1 down .. 1 up
function Faces.Look(model, x, y)
	local st = get(model)
	if not st or st.looks == false then
		return
	end
	if not st.looks then
		local ok, looks = pcall(rigLook, st)
		st.looks = ok and looks or false
		if not st.looks then
			return
		end
	end
	x, y = math.clamp(x or 0, -1, 1), math.clamp(y or 0, -1, 1)
	for _, k in ipairs(st.looks) do
		if k.weld.Parent then
			k.weld.C0 = k.base * CFrame.new(x * k.w * k.sx, y * k.h * k.sy, 0)
		end
	end
end

return Faces
