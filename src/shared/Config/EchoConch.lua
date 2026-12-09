-- Echo Conch (U5 Legends, docs/Plan-Legends.md sec 5 + owner answers sec 9 #4): a tiny hermit crab in a horn-shaped
-- shell that rides on your shoulder while you carry the item "EchoConch". Use it from the BASIC set:
--   TALK  = one-to-one only (type who you talk to; no server-wide or crew channel). Text is filtered for the receiver
--           (TextService FilterStringAsync PrivateChat + GetChatForUserAsync), and only when Roblox lets the two of
--           them chat (TextChatService:CanUsersDirectChatAsync). Both need an Echo Conch. A call rings the
--           receiver: ring sound + the shell glows + the message pops up next to it.
--   SHOP  = order potions and ammo from anywhere (+ExtraPrice), never within NoShopAfterHit s of being hurt.
-- Owner (4 Dec 2026): the conch REPLACES the chat: while you carry one, the chat window is hidden (HideChat).
-- Server: Services/EchoConchService. Client: Controllers/EchoConch.
local C = {}

C.MaxLength = 120
C.SendEvery = 4 -- seconds between two messages from the same player
C.ExtraPrice = 1.1
C.NoShopAfterHit = 5
C.HideChat = true -- carry a conch = no chat window (Roblox chat is still there for players without one)
C.Stock = { "MeatOnBone", "RoastShank", "BigFeast", "TangerineJuice", "SeaGrog", "CaptainsKeg", "Bandage", "Ammo_Musket" }
-- O5 (0.1.298, docs/Plan-Origins-v2.md sec 4): the HAVEN line = the Black Market of Rumhold (Config/FactionShops
-- BlackMarket stock + its Pirates-standing price) from anywhere, for players with p.conchHaven (Outlaw chapter 2, or a
-- Castaway who took the pirate letter; Config/OriginChapters `haven`). The order is paid at once and a cargo gull
-- drops the parcel next to you after HavenDelay seconds (saved in p.havenOrders, so a logout does not lose it).
C.HavenExtra = 1.15
C.HavenDelay = { 20, 40 }
C.HavenCooldown = 60
C.HavenMaxQty = 20 -- per order
-- Marine-held harbors: "Too many Marine eyes here" (no Haven orders inside these islands' radius)
C.MarineTowns = { ConchBay = true, BastionRock = true }

return C
