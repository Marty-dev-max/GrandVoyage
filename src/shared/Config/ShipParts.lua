-- ShipParts: free-form ship building blocks (Build-a-Boat style). Every part has weight.
-- size = grid cells (X,Y,Z), each GameConfig.Ship.GridSize studs
-- thrust = sail power (needs wind), oar = rowing power (needs crew, works in the Doldrums)
-- cannon = one cannon, crew = extra crew capacity
local P = {}
local order = {}
local function part(id, def)
	def.id = id
	def.size = def.size or Vector3.new(1, 1, 1)
	def.hp = def.hp or 50
	def.cost = def.cost or {}
	P[id] = def
	table.insert(order, id)
end

part("Helm", { name = "Helm", category = "Core", weight = 20, hp = 150, size = Vector3.new(1, 1, 1),
	required = true, max = 1, crew = 2, color = Color3.fromRGB(150, 95, 55), cost = { beli = 0 } })
-- v0.25.153 (Plan-Ships-v2 #13): every ship needs a rudder at the stern; a bigger blade turns faster
part("Rudder", { name = "Rudder", category = "Core", weight = 14, hp = 90, size = Vector3.new(0.25, 1, 0.75),
	required = true, max = 1, rudder = true, color = Color3.fromRGB(120, 80, 45), material = "Wood", cost = { beli = 200, Wood = 2 } })
-- Hull
part("PlankBlock", { name = "Plank Block", category = "Hull", weight = 10, hp = 70,
	color = Color3.fromRGB(196, 140, 88), material = "WoodPlanks", cost = { beli = 40, Wood = 1 } })
part("PlankSlab", { name = "Deck Slab", category = "Hull", weight = 5, hp = 35, slab = true,
	color = Color3.fromRGB(214, 165, 110), material = "WoodPlanks", cost = { beli = 25, Wood = 1 } })
part("PlankWedge", { name = "Bow Wedge", category = "Hull", weight = 8, hp = 60, wedge = true,
	color = Color3.fromRGB(196, 140, 88), material = "WoodPlanks", cost = { beli = 40, Wood = 1 } })
part("OakBlock", { name = "Oak Block", category = "Hull", weight = 16, hp = 140,
	color = Color3.fromRGB(140, 95, 60), material = "Wood", cost = { beli = 150, Wood = 3 } })
part("IronPlate", { name = "Iron Plating", category = "Hull", weight = 38, hp = 300,
	color = Color3.fromRGB(120, 125, 135), material = "DiamondPlate", cost = { beli = 600, IronIngot = 2 } })
-- v0.25.150 (owner refs: decked sloop with stairs + rails): walkable stairs (climb toward the part's +Z) and a railing
part("Stairs", { name = "Deck Stairs", category = "Hull", weight = 7, hp = 50, stairs = true,
	color = Color3.fromRGB(205, 155, 100), material = "WoodPlanks", cost = { beli = 40, Wood = 1 } })
part("Railing", { name = "Railing", category = "Hull", weight = 3, hp = 25, railing = true,
	color = Color3.fromRGB(150, 100, 62), material = "Wood", cost = { beli = 20, Wood = 1 } })
-- v0.25.153 (Plan-Ships-v2 #22): a ballast keel under the hull: heavy and low (steadier), cuts the heel from the wind
part("Keel", { name = "Keel", category = "Hull", weight = 40, hp = 120, size = Vector3.new(0.25, 0.5, 3), keel = true,
	color = Color3.fromRGB(70, 50, 36), material = "Wood", cost = { beli = 400, Wood = 3, IronIngot = 1 } })
part("TreasureBlock", { name = "Treasure Wood Block", category = "Hull", weight = 12, hp = 320,
	color = Color3.fromRGB(230, 200, 140), material = "Wood", cost = { beli = 5000, TreasureWood = 1 } })
-- v0.25.154 (Plan-Ships-v2 #5 #9 #10): superstructures that FOLLOW THE HULL: conform = "house" (castle / deckhouse
-- block whose width is the hull's at every stud, minus an inset), "rail" (rails along both deck edges), "awning"
-- (striped canvas on posts). Always on the centre line; the builder scales HEIGHT + LENGTH, the width comes from the
-- hull (ShipHull.Expand). Stack a shorter castle on a castle for tiers, add a Balcony to its stern.
part("Deckhouse", { name = "Castle Deck", category = "Hull", weight = 30, hp = 160, size = Vector3.new(2, 0.75, 2), conform = "house",
	color = Color3.fromRGB(176, 128, 84), material = "WoodPlanks", cost = { beli = 300, Wood = 6 } })
-- 0.1.281 (owner, Ship Home H3: "a captain's cabin to keep treasure"): a walk-in room that follows the hull (walls, a door
-- toward midships, a roof you can stand on, lit windows, a lantern) with the Treasure Chest inside (ShipService chest
-- prompt -> ShipHomeService). One per ship
part("CaptainCabin", { name = "Captain's Cabin", category = "Hull", weight = 40, hp = 200, size = Vector3.new(2, 1.125, 2), conform = "cabin", max = 1,
	color = Color3.fromRGB(150, 100, 62), material = "WoodPlanks", cost = { beli = 2500, Wood = 12, IronIngot = 1 } })
-- 0.1.285 (owner, Ship Home H5: "sleeping rooms fore and aft, twin bunks, walls, lanterns"): the same walk-in room as the
-- cabin (walls along the hull, a door toward midships, a roof you can stand on, lit windows, a lantern) with a rug and
-- no chest; put Bunks inside (the Sloop / Galleon presets do). crew 2 (scaled by the room size: +3 on the Sloop, +5 on the Galleon)
part("Quarters", { name = "Crew Quarters", category = "Hull", weight = 35, hp = 170, size = Vector3.new(2, 1.125, 2), conform = "cabin", quarters = true,
	crew = 2, color = Color3.fromRGB(160, 110, 70), material = "WoodPlanks", cost = { beli = 2000, Wood = 12, SailCloth = 2 } })
part("EdgeRail", { name = "Edge Rail", category = "Hull", weight = 6, hp = 30, size = Vector3.new(2, 0.375, 2), conform = "rail",
	color = Color3.fromRGB(150, 100, 62), material = "Wood", cost = { beli = 60, Wood = 2 } })
part("Balcony", { name = "Balcony", category = "Hull", weight = 14, hp = 60, size = Vector3.new(1.5, 1, 1), balcony = true,
	color = Color3.fromRGB(150, 100, 62), material = "WoodPlanks", cost = { beli = 300, Wood = 4 } })
-- Sails
part("SmallMast", { name = "Small Mast", category = "Sail", weight = 25, hp = 80, size = Vector3.new(1, 4, 1),
	thrust = 30, color = Color3.fromRGB(250, 245, 230), cost = { beli = 500, Wood = 4, SailCloth = 3 } })
part("LargeMast", { name = "Large Mast", category = "Sail", weight = 55, hp = 160, size = Vector3.new(1, 6, 1),
	thrust = 72, color = Color3.fromRGB(250, 245, 230), cost = { beli = 2500, Wood = 8, SailCloth = 8 } })
part("JollySail", { name = "Jolly Roger Mast", category = "Sail", weight = 50, hp = 170, size = Vector3.new(1, 6, 1),
	thrust = 78, color = Color3.fromRGB(40, 40, 45), faction = "Pirate", cost = { beli = 8000, SailCloth = 10, TreasureMap = 1 } })
part("MarineSail", { name = "Marine Mast", category = "Sail", weight = 50, hp = 170, size = Vector3.new(1, 6, 1),
	thrust = 78, color = Color3.fromRGB(245, 248, 255), faction = "Marine", cost = { beli = 8000, SailCloth = 10, MarineBadge = 20 } })
-- v0.25.153 (Plan-Ships-v2 #27): a jib on the bow adds sail area cheaply (sails: the best one counts fully, every next
-- one a bit less; ShipHull.Compute)
part("Jib", { name = "Jib Sail", category = "Sail", weight = 12, hp = 50, size = Vector3.new(0.25, 3, 1.5), thrust = 22, jib = true,
	color = Color3.fromRGB(250, 245, 230), cost = { beli = 600, Wood = 2, SailCloth = 3 } })
-- v0.25.154 (#12): bowsprit = a spar out over the bow (a little extra speed: the jib sets further out)
part("Bowsprit", { name = "Bowsprit", category = "Sail", weight = 10, hp = 40, size = Vector3.new(0.25, 0.25, 2), spar = true, speedBonus = 0.02, max = 1,
	color = Color3.fromRGB(130, 85, 50), material = "Wood", cost = { beli = 400, Wood = 3 } })
-- 0.1.279 (owner: "seats fixed to the boat"): conform = "thwart" = a plank across the hull from wall to wall (ShipHull
-- buildConform), its width follows the hull, not the stats (weightScale counts only sy x sz)
part("OarBench", { name = "Oar Bench", category = "Sail", weight = 15, hp = 50, size = Vector3.new(1, 1, 0.5), conform = "thwart",
	oar = 7, color = Color3.fromRGB(170, 120, 75), cost = { beli = 300, Wood = 3 } })
-- 0.1.279 (owner): passenger seats in the hull. One seat per ~3.4 studs of bench (a Dinghy bench seats one: 3 aboard
-- with the rower is tight); "Sit" prompt, ShipService.benchSeats
part("SeatBench", { name = "Bench Seat", category = "Utility", weight = 3, hp = 30, size = Vector3.new(1, 1, 0.5), conform = "thwart", seats = true,
	color = Color3.fromRGB(176, 128, 82), cost = { beli = 120, Wood = 2 } })
-- Weapons
-- v0.25.153 (Plan-Ships-v2 #24 #25): cannon = { damage, range, trav = half traverse arc (deg), reload x, speed x (shot),
-- bore / len = barrel look, lob = fires over its own ship (mortar) }. Builder scales bore (sx) and barrel length (sz):
-- a fatter bore hits harder and weighs more, a longer barrel reaches further and flies faster (ShipHull.CannonStats)
part("Swivel", { name = "Swivel Gun", category = "Weapon", weight = 10, hp = 50, size = Vector3.new(0.5, 1, 0.5),
	cannon = { damage = 28, range = 170, trav = 120, reload = 0.5, speed = 1.2, bore = 0.22, len = 0.7, swivel = true },
	color = Color3.fromRGB(150, 120, 70), cost = { beli = 600, IronIngot = 1, Gunpowder = 1 } })
part("LightCannon", { name = "Light Cannon", category = "Weapon", weight = 30, hp = 90,
	cannon = { damage = 60, range = 230, trav = 40, reload = 1, speed = 1, bore = 0.4, len = 1.05 }, color = Color3.fromRGB(60, 60, 65), cost = { beli = 1500, IronIngot = 2, Gunpowder = 2 } })
part("LongGun", { name = "Long Gun", category = "Weapon", weight = 55, hp = 110,
	cannon = { damage = 75, range = 340, trav = 32, reload = 1.15, speed = 1.35, bore = 0.36, len = 1.6 }, color = Color3.fromRGB(70, 74, 82), cost = { beli = 4500, IronIngot = 5, Gunpowder = 4 } })
part("Carronade", { name = "Carronade", category = "Weapon", weight = 45, hp = 120,
	cannon = { damage = 165, range = 150, trav = 40, reload = 1.1, speed = 0.8, bore = 0.6, len = 0.8 }, color = Color3.fromRGB(40, 40, 44), cost = { beli = 4000, IronIngot = 4, Gunpowder = 4 } })
part("HeavyCannon", { name = "Heavy Cannon", category = "Weapon", weight = 65, hp = 140,
	cannon = { damage = 120, range = 270, trav = 35, reload = 1.3, speed = 1, bore = 0.5, len = 1.25 }, color = Color3.fromRGB(45, 45, 50), cost = { beli = 6000, IronIngot = 6, Gunpowder = 5 } })
part("Mortar", { name = "Mortar", category = "Weapon", weight = 90, hp = 160,
	cannon = { damage = 210, range = 380, trav = 180, reload = 2.2, speed = 0.7, bore = 0.75, len = 0.7, lob = true }, color = Color3.fromRGB(55, 52, 50), cost = { beli = 9000, IronIngot = 8, Gunpowder = 6 } })
-- v0.25.155 (Plan-Ships-v2 #29 #30): special weapons, fired from the helm with R (not in the cannon broadside):
-- a harpoon gun (the hit ship is slowed while the line holds) and a fire-pot thrower (lobbed, sets the deck burning)
part("Harpoon", { name = "Harpoon Gun", category = "Weapon", weight = 25, hp = 80, size = Vector3.new(0.5, 1, 0.75),
	cannon = { damage = 40, range = 210, trav = 50, reload = 1.6, speed = 1.3, bore = 0.25, len = 1.4, special = "harpoon" },
	color = Color3.fromRGB(110, 90, 70), cost = { beli = 2500, Wood = 2, IronIngot = 2 } })
part("FirePot", { name = "Fire-Pot Thrower", category = "Weapon", weight = 35, hp = 90,
	cannon = { damage = 30, range = 200, trav = 180, reload = 2.4, speed = 0.75, bore = 0.55, len = 0.6, lob = true, special = "firepot" },
	color = Color3.fromRGB(150, 80, 40), cost = { beli = 3000, Wood = 3, IronIngot = 1, Gunpowder = 2 } })
-- powder kegs dropped astern with X (a floating mine that blows up under a hostile hull); each rack holds 3, refills
part("KegRack", { name = "Powder Keg Rack", category = "Weapon", weight = 30, hp = 60, kegs = 3,
	color = Color3.fromRGB(120, 80, 48), cost = { beli = 2000, Wood = 2, Gunpowder = 3 } })
-- Cabins / decoration
part("CrewCabin", { name = "Crew Cabin", category = "Utility", weight = 45, hp = 160, size = Vector3.new(2, 2, 2),
	crew = 4, color = Color3.fromRGB(180, 120, 80), cost = { beli = 2000, Wood = 10 } })
-- 0.1.280 (owner, Ship Home H2: "a bed to set spawn, the Dinghy can sleep aboard too"): "Sleep" on a bed = you wake up
-- on this ship after a knock-out while she floats out at sea (stowed / sunk = ashore). ShipService bedPrompts / BedSpawn
part("Bunk", { name = "Bunk", category = "Utility", weight = 10, hp = 30, size = Vector3.new(0.75, 0.5, 1.25), bed = true,
	color = Color3.fromRGB(150, 100, 62), cost = { beli = 400, Wood = 4, SailCloth = 1 } })
-- 0.1.283 (owner, Ship Home H4: "a room under the deck for food, weapons and cannon shot"): a hatch with a grating
-- on deck; under it a walk-in room cut into the hull (ShipHull.HoldRoom: 10 long, 4 high, as wide as the hull lets it)
-- with provision shelves, an arms rack, powder kegs, a ladder and a lantern. Needs a hull 5.5+ deep there (Sloop and
-- bigger). Its stores (ShipHomeService): Provisions (= the N5 Larder) / Powder & Shot (Chain / Bomb take Gunpowder
-- from here first) / Arms
part("CargoHold", { name = "Cargo Hold", category = "Hull", weight = 30, hp = 160, size = Vector3.new(0.75, 0.125, 0.75), hold = true, max = 1,
	color = Color3.fromRGB(96, 66, 42), material = "WoodPlanks", cost = { beli = 1800, Wood = 10, IronIngot = 1 } })
-- 0.1.287 (Ships v3 N5, docs/Plan-Ships-v3.md sec 5): an iron galley stove with a real fire = cook any recipe at sea
-- (CookService takes the ship's "Cook" prompt like a campfire; the captain and their party). One per ship, Sloop or
-- bigger (hull StoveMinLen+ long). The Ship's Cook on post here gets a wider green zone on the Timing Bar
part("GalleyStove", { name = "Galley Stove", category = "Utility", weight = 25, hp = 80, size = Vector3.new(0.75, 0.75, 0.6), stove = true, max = 1,
	color = Color3.fromRGB(58, 56, 60), material = "Metal", cost = { beli = 2500, IronIngot = 4, Wood = 2 } })
part("Bedroll", { name = "Bedroll", category = "Utility", weight = 1, hp = 10, size = Vector3.new(0.5, 0.25, 0.3), bed = true,
	color = Color3.fromRGB(178, 74, 58), cost = { beli = 80, SailCloth = 1 } })
part("RamHead", { name = "Ram Figurehead", category = "Utility", weight = 15, hp = 60, max = 1, figurehead = true,
	speedBonus = 0.05, color = Color3.fromRGB(255, 255, 240), cost = { beli = 3000, Wood = 5 } })
part("LionHead", { name = "Lion Figurehead", category = "Utility", weight = 25, hp = 120, max = 1, figurehead = true,
	speedBonus = 0.08, color = Color3.fromRGB(255, 200, 60), cost = { beli = 20000, TreasureWood = 1 } })
part("Barrel", { name = "Barrel", category = "Utility", weight = 6, hp = 20,
	color = Color3.fromRGB(160, 108, 64), cost = { beli = 60, Wood = 1 } })
part("Lantern", { name = "Lantern", category = "Utility", weight = 3, hp = 10, slab = true,
	color = Color3.fromRGB(255, 220, 120), light = true, cost = { beli = 100 } })
-- v0.25.155 (#31 #32 #33): crow's nest (range readout in the cannon aim), bilge pumps (less flooding damage),
-- searchlight (a beam ahead at night; LIGHTS on the ship HUD switches every lamp auto / on / off)
part("CrowsNest", { name = "Crow's Nest", category = "Utility", weight = 15, hp = 60, size = Vector3.new(1, 3, 1), spyglass = true, max = 1,
	color = Color3.fromRGB(150, 100, 62), material = "Wood", cost = { beli = 1200, Wood = 4 } })
part("BilgePump", { name = "Bilge Pump", category = "Utility", weight = 12, hp = 40, size = Vector3.new(0.5, 0.75, 0.5), pump = true,
	color = Color3.fromRGB(120, 82, 50), cost = { beli = 800, Wood = 1, IronIngot = 1 } })
part("Searchlight", { name = "Searchlight", category = "Utility", weight = 6, hp = 15, size = Vector3.new(0.5, 0.5, 0.5), light = "spot",
	color = Color3.fromRGB(60, 60, 66), cost = { beli = 600, IronIngot = 1 } })
part("Awning", { name = "Awning", category = "Utility", weight = 8, hp = 20, size = Vector3.new(2, 1.1, 2), conform = "awning",
	color = Color3.fromRGB(246, 241, 226), cost = { beli = 250, Wood = 2, SailCloth = 2 } })
-- v0.25.154 (#12 #35): decor. wall = true parts stick to walls and hull sides (they face out of the face you click)
part("Flag", { name = "Flag", category = "Decor", weight = 2, hp = 10, size = Vector3.new(0.25, 1.5, 0.25), flag = true,
	color = Color3.fromRGB(190, 50, 45), cost = { beli = 80, SailCloth = 1 } })
part("FlagLine", { name = "Signal Flags", category = "Decor", weight = 2, hp = 10, size = Vector3.new(0.25, 1, 3), flagLine = true,
	color = Color3.fromRGB(230, 70, 60), cost = { beli = 120, SailCloth = 1 } })
part("Window", { name = "Window", category = "Decor", weight = 2, hp = 10, size = Vector3.new(0.5, 0.5, 0.1), wall = true,
	color = Color3.fromRGB(110, 72, 42), cost = { beli = 60, Wood = 1 } })
part("EntryPort", { name = "Entry Port", category = "Decor", weight = 3, hp = 15, size = Vector3.new(0.6, 0.9, 0.1), wall = true,
	color = Color3.fromRGB(110, 72, 42), cost = { beli = 80, Wood = 1 } })
part("Ladder", { name = "Ladder", category = "Decor", weight = 3, hp = 15, size = Vector3.new(0.4, 1, 0.1), wall = true, ladder = true,
	color = Color3.fromRGB(150, 100, 62), cost = { beli = 40, Wood = 1 } })
part("Hatch", { name = "Hatch", category = "Decor", weight = 4, hp = 20, size = Vector3.new(0.75, 0.1, 0.75),
	color = Color3.fromRGB(120, 82, 50), cost = { beli = 60, Wood = 1 } })
part("RopeCoil", { name = "Rope Coil", category = "Decor", weight = 2, hp = 10, size = Vector3.new(0.5, 0.15, 0.5),
	color = Color3.fromRGB(205, 175, 120), cost = { beli = 30 } })
part("Crate", { name = "Crate", category = "Decor", weight = 6, hp = 25, size = Vector3.new(0.6, 0.6, 0.6),
	color = Color3.fromRGB(180, 130, 80), cost = { beli = 50, Wood = 1 } })

return { Parts = P, Order = order, Categories = { "Core", "Hull", "Sail", "Weapon", "Utility", "Decor" } }
