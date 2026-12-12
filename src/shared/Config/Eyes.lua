-- Eyes (0.1.471-remake, owner: manga ink eyes, drawn like the owner's reference sheet; 0.1.472 owner: "put them IN
-- the EYES option"): tools/gen_eyes.py draws them (clean vector shapes, art style only: no copied character art).
-- They are entries of Looks.Eyes named "Ink <Style>" (appended: old saves keep their eye index), picked in the EYES
-- row of the creator / Edit Character like any other eye. Both eyes sit in one 512x256 image laid out like the classic
-- eye images, a little bigger on the face (VoxelChar faceLayer -0.03, 0.19, 1.06, 0.53). 3 layers per style x
-- expression, each a FaceDecal with Img = "ink<Style>_<e>_<layer>":
--   base  = sclera + every ink line (untinted; Beast's sclera takes E.Sclera)
--   pupil = the iris drawn WHITE with its highlight cut out, clipped to the sclera, tinted E.IrisTint(Eyes Color 1)
--           (Modules/Faces glances it a little; closed = no iris)
--   brow  = WHITE brows tinted with E.BrowTint(hair colour 1)
-- <e>: n neutral, a angry, s surprised, c closed. Modules/Faces swaps <e> for its expressions (E.ExprOf).
local E = {}

E.Styles = { "Hero", "Fierce", "Bright", "Beast" }
E.Prefix = "Ink " -- Looks.Eyes name = E.Prefix .. style
E.Sclera = Color3.fromRGB(250, 214, 90) -- Beast eyes
-- (animal monsters, the Mon_<Id> voxel GLBs, keep their own voxel eyes: owner, 12 Dec 2026)
local INK = Color3.fromRGB(20, 16, 24)

-- the ink style of a Looks.Eyes name ("Ink Fierce" -> "Fierce"), or nil for a classic eye
function E.StyleOf(name)
	if type(name) == "string" and string.sub(name, 1, #E.Prefix) == E.Prefix then
		local s = string.sub(name, #E.Prefix + 1)
		if table.find(E.Styles, s) then
			return s
		end
	end
	return nil
end

-- brows follow the hair, pulled toward ink black so they still read as bold lines
function E.BrowTint(hair)
	return (hair or INK):Lerp(INK, 0.45)
end
-- the iris keeps a hint of Eyes Color 1 but reads as dark ink
function E.IrisTint(c)
	return (c or INK):Lerp(INK, 0.62)
end

E.Images = {
	inkBeast_a_base = "rbxassetid://113401890405471",
	inkBeast_a_brow = "rbxassetid://117590490141047",
	inkBeast_a_pupil = "rbxassetid://114634715762745",
	inkBeast_c_base = "rbxassetid://73258594650056",
	inkBeast_n_base = "rbxassetid://122446305829006",
	inkBeast_n_brow = "rbxassetid://87591197791129",
	inkBeast_n_pupil = "rbxassetid://75533334798444",
	inkBeast_s_base = "rbxassetid://77115507621914",
	inkBeast_s_brow = "rbxassetid://91471630792059",
	inkBeast_s_pupil = "rbxassetid://117567466602344",
	inkBright_a_base = "rbxassetid://133948640490630",
	inkBright_a_brow = "rbxassetid://130299044040596",
	inkBright_a_pupil = "rbxassetid://139122625336762",
	inkBright_c_base = "rbxassetid://136711436444314",
	inkBright_n_base = "rbxassetid://111440066421669",
	inkBright_n_brow = "rbxassetid://139259619913321",
	inkBright_n_pupil = "rbxassetid://82957688271308",
	inkBright_s_base = "rbxassetid://105475975637151",
	inkBright_s_brow = "rbxassetid://139748460295424",
	inkBright_s_pupil = "rbxassetid://125208349053808",
	inkFierce_a_base = "rbxassetid://110543023429419",
	inkFierce_a_brow = "rbxassetid://132350849743073",
	inkFierce_a_pupil = "rbxassetid://114267267409437",
	inkFierce_c_base = "rbxassetid://122303183058643",
	inkFierce_n_base = "rbxassetid://88118118917229",
	inkFierce_n_brow = "rbxassetid://93476228629919",
	inkFierce_n_pupil = "rbxassetid://110806891016955",
	inkFierce_s_base = "rbxassetid://111009798544424",
	inkFierce_s_brow = "rbxassetid://83506650039678",
	inkFierce_s_pupil = "rbxassetid://96850737794479",
	inkHero_a_base = "rbxassetid://72654945044489",
	inkHero_a_brow = "rbxassetid://120350080584273",
	inkHero_a_pupil = "rbxassetid://114625402995974",
	inkHero_c_base = "rbxassetid://72887028723239",
	inkHero_n_base = "rbxassetid://75531372114394",
	inkHero_n_brow = "rbxassetid://81344750551986",
	inkHero_n_pupil = "rbxassetid://93966500336600",
	inkHero_s_base = "rbxassetid://93067582134088",
	inkHero_s_brow = "rbxassetid://79386111331740",
	inkHero_s_pupil = "rbxassetid://129069233220077",
}
-- closed eyes keep the neutral brow (and have no pupil: Faces sets the pupil Texture to "")
for _, s in ipairs(E.Styles) do
	E.Images["ink" .. s .. "_c_brow"] = E.Images["ink" .. s .. "_n_brow"]
end

-- the ink images join the face image table (VoxelChar / Faces look every key up there); idempotent
function E.Merge(faceImages)
	for k, v in pairs(E.Images) do
		if faceImages[k] == nil then
			faceImages[k] = v
		end
	end
	return faceImages
end

-- Faces expressions name a classic eye (Looks.Eyes); on ink eyes that becomes one of n / a / s / c
E.ExprOf = {
	Closed = "c", Happy = "c", Spiral = "c", Sleepy = "c",
	Squint = "a", Glare = "a", Fierce = "a", Determined = "a", Stern = "a", Sly = "a", Thug = "a", Crazed = "a",
	Shocked = "s", Wide = "s", Teary = "s", Round = "s",
}

-- humanoid monsters (Config/MonsterLooks) name a classic eye; MonsterLooks.Look swaps it for the closest ink style
-- (players and NPCs keep the eye they have)
E.InkOf = {
	Sharp = "Fierce", Fierce = "Fierce", Cool = "Fierce", Determined = "Fierce", Thug = "Fierce", Stern = "Fierce",
	Narrow = "Fierce", Upturned = "Fierce", Hooded = "Fierce", Sly = "Fierce", Glare = "Fierce", Squint = "Fierce",
	Beady = "Fierce", Calm = "Fierce", Tired = "Hero", Bright = "Hero", Round = "Hero",
	Gentle = "Bright", Sparkle = "Bright", Starry = "Bright", Lovestruck = "Bright", Shy = "Bright", Doe = "Bright",
	Teary = "Bright", Gem = "Bright",
	Cat = "Beast", Crazed = "Beast", Feral = "Beast",
}

return E
