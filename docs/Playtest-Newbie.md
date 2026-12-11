# Newbie playtest (11-12 Dec 2026, 0.1.371 .. 0.1.392-remake)

Owner request: play as new players of different ages on a NEW slot, find where the guide is too thin (spend stats,
equip the Bandana, pick a Talent ...), and point at the exact control BEFORE the quest asks for it, with a yellow
frame in the Bag selection style that flashes and glows.

## How it was tested

- Studio Play on the owner's place, on a fresh character made with the new **TempSaves** switch:
  set `workspace:SetAttribute("TempSaves", true)` in Edit (do NOT save the place), then Play. DataService keeps every
  save in memory for that run (no DataStore read or write, Pearl ledger skipped), so you get "NEW CHARACTER" on slot 1
  without touching real slots. Clear the attribute afterwards.
- Personas:
  - **(a) 9-year-old on a phone**: skims text, taps whatever flashes.
  - **(b) 14-year-old PC gamer**: knows Roblox RPGs, tries keys first.
  - **(c) 30-year-old casual player**: reads the text, gets lost in menus.
- Only persona (b) ran live in Studio (Castaway + Katana). The run went from character creation and the intro to the
  spawn. The Dev **Skip Training** button and `questnext` moved the save to T07 and T09. (a) and (c) are walk-throughs
  of the same screens with their habits.
- The Studio MCP mouse and screenshot bridge died halfway (timeouts; Luau kept working). The runs for the Stat chain,
  the Talent card click, the bottle step and the Device Simulator were not done live.

## The fix: QuestGuide (flashing yellow frame)

`src/client/Controllers/QuestGuide.lua` reads the current quest step and walks a chain of tagged controls. It frames
the deepest one that is on screen.

| Quest goal | Chain (each link = one control) |
|---|---|
| Stat (T06) | Level orb, Skills hex, STATS tab, every + (one frame around them all), Apply once enough points are planned |
| Equip (T07) | Level orb, Bag hex, the Bandana tile, Equip |
| Talent (T09) | Level orb, Skills hex, TALENTS tab, PICK A CARD, the PICK buttons |
| Launch / first sail | the Ship Bottle hotbar slot; while it is held the label says NOW CLICK (TAP) OPEN WATER |

- The look: yellow L brackets like `UI.Brackets` that breathe, 4 soft glow rings and a light wash, all flashing about
  once a second. A small label under the frame (above it near the screen bottom) says what to press: OPEN MENU [M],
  BAG, BANDANA, EQUIP ...
- Wrong window open: the frame moves to that window's X (label CLOSE).
- Never blocks input: every piece is a non-Active Frame in its own ScreenGui (DisplayOrder 80).
- Hidden while the NPC dialog box is up, since that box eats clicks (0.1.374).
- Controls are marked with `UI.GuideTag(obj, id)` (CollectionService tag `GuideTarget` + attribute `Guide`). A new
  guided step = tag the control + add a chain in `CHAINS`.
- The training's touch pointers (JUMP, DASH, attack, BLOCK, skill) now use the same frame through `QuestGuide.Point`
  instead of the old gold ring.
- Quest text for T06 / T07 / T09 now names the path (Level orb or M, Skills, STATS, + 3 times, Apply ...).

Screenshots (persona b, live):

| | |
|---|---|
| ![orb](screenshots/newbie-guide-1-orb.jpg) Orb first | ![bag](screenshots/newbie-guide-2-wheel-bag.jpg) Then the Bag hex |
| ![bandana](screenshots/newbie-guide-3-bandana.jpg) The Bandana tile | ![equip](screenshots/newbie-guide-4-equip.jpg) Equip |
| ![skills](screenshots/newbie-guide-5-wheel-skills.jpg) T09: Skills hex | ![talents](screenshots/newbie-guide-6-talents-tab.jpg) Then the TALENTS tab |

The next Talent step was checked with Luau: the frame sat on PICK A CARD, at (932,104) size 155x43 against the
button at (938,111) size 143x31.

## Friction per persona

### (a) 9-year-old, phone

- The intro says **HOLD SPACE TO SKIP**; there is no Space key on a phone. **Fixed** (0.1.392: the label reads
  `UIS.PreferredInput`, so a phone shows HOLD TO SKIP, and it shrinks to fit: it was cut to "HOLD SPACE TO SK").
- Phone title / creator / Origin / Weapon screens stayed 900 design px wide: on a phone the menu scale is clamped at
  0.42, the Scale signal never fired once the viewport settled, so the Origin cards were 67 px wide with the text
  spilling under the buttons. **Fixed** (0.1.380-0.1.388: refit on ViewportSize, taller card rows on small screens,
  story line sized in real pixels, card body clips). See `docs/screenshots/newbie-guide-7-phone-origin.jpg`.
- Reads nothing, so before the fix T06 / T07 / T09 were a dead end. The menu is a small Level orb with no word on it.
  **Fixed** (the frame flashes on the orb first).
- The top-left **MENU** button goes back to the title screen (with a confirm). A child taps it first. **Left** (rename it
  "Title" / "Exit", or move it into Settings).
- The level-up toast said "New Talent card to pick! (press T)": no T on a phone. **Fixed** (0.1.374: "Menu (Level orb
  or M), Skills, TALENTS").
- Wheel hexes show their name only on hover, so on touch they are icons only. **Left.**

### (b) 14-year-old, PC

- Tries keys: M opens the menu wheel, I / K do nothing (no window hotkeys in HUD v2). The orb tooltip says
  "Click: menu (M)", fine once found. **Partly fixed** (the frame label says OPEN MENU [M]).
- While the NPC dialog is up, a click on the orb is eaten by the dialog's "click anywhere" layer. **Fixed** (the frame
  waits until the dialog is gone).
- The quest tracker showed **142 m to Rowan** on T06 / T07, which are menu-only steps, so the player walked back to
  the camp. **Fixed** (no waypoint on those two steps).
- The Lv1 skill list on the right edge shows every locked katana skill (Oni Giri, Tatsumaki, 36 Pound Phoenix, ...):
  looks like they should work. **Left.**
- The red points badge on the orb at Lv1 (5 points) has no prompt until T06. **Left** (fine now that T06 frames it).
- A "SHIPWRECK SALVAGE sea event" banner at Lv2 on the beach is noise this early. **Left.**

### (c) 30-year-old, casual

- Reads the dialog, then cannot find "Stats": it is a tab inside Skills, not its own menu tile. **Fixed** (the chain
  goes Skills hex, then the STATS tab).
- Stats need + then **Apply**; people press + and close the window. **Fixed** (the frame moves to Apply once enough
  points are planned).
- Rowan's next-step dialog opened **behind** the open Inventory window. **Fixed** (0.1.378: the dialog is ZIndex 30,
  over windows at 20; checked live over the Stats window).
- The Bandana icon looks like a gift box and its preview is a pale block. **Left** (art).
- An item tooltip stayed stuck over the popup preview after equipping. **Left.**
- Character creation: the help line is cut ("wheel or pinch to"), the Origin / Weapon subtitles are low contrast over
  the sky, and the Relic Seeker card text is cut off. **Fixed** (0.1.378 help line per device + dark plate behind the
  titles; 0.1.379 card lines in a list that grows; phone fixes above).
- The guide label TALENTS overlaps the sub-tab row under it (cosmetic). **Left.**

## Live checks (12 Dec, Studio, fresh TempSaves slot)

1. **T06 Stat chain (PC): PASS.** Orb (OPEN MENU [M]), Skills hex, STATS tab, one frame round the + column
   (PRESS + (CLICK)), then Apply once 3 points are planned; the quest completes. Rowan's next dialog draws over the
   Stats window.
2. **T09 PICK chain (phone sim, Samsung Galaxy A16): PASS.** Orb (OPEN MENU, no key on touch), SKILLS hex, TALENTS tab,
   PICK A CARD, then brackets on all 3 PICK buttons (PICK ONE); the pick lands ("Talent learned: Salt Spark", QUEST
   COMPLETE Find Your Calling). New Dev command `talentpick` (0.1.389) gives one real pick for this test.
3. **T11 Ship Bottle (PC): PASS.** Frame on the bottle slot (SHIP IN A BOTTLE), NOW CLICK OPEN WATER while it is held,
   gone once the ship is out; the quest moves to T12. 0.1.379 keeps the hotbar (a fading CanvasGroup) awake while the
   frame points into it.
4. **Phone (Device Simulator): PASS** for the title, creator, Origin, Weapon, intro skip, dialog "Tap to continue",
   HUD and the guide chain. **Not checked:** the training touch pointers (`QuestGuide.Point`), because the run used
   Skip Training to reach T09.

Test notes (Studio, not game bugs):
- The phone sim reports `KeyboardEnabled = true`, so `UI.IsMobile` is false there; `PreferredInput` is Touch.
- Sim taps: send (gui x + 47, gui y) on this window layout (calibrate with an InputBegan log each time).
- After a long mouse hold the sim got stuck in pinch emulation: every tap came as a mirrored two-finger pair, which
  cancels `Activated` and the top finger hit the window veil (raised the window behind). A keyPress of Alt / Ctrl /
  Shift cleared it.
- Under Server Authority a client `PivotTo` of your own character is undone; move it from the Server datamodel.

## Still open (small, cosmetic)

- The guide label overlaps the sub-tab row (TALENTS) and the HP bar on some steps.
- Weapon pick on phone: the SLINGSHOT title is cut ("SLINGSHO").
- Pick-a-Talent card: the TIDEWALKER title overlaps its "COMMON - FIELD MASTERY" line.
- Bandana icon / preview art, stuck item tooltip after Equip, wheel hex names only on hover (touch).

## Owner decisions (not changed)

- **MENU button (top-left) goes back to the title screen.** Pro of keeping: one tap to switch slots, there is a
  confirm. Con: a new player (esp. a child) reads MENU as "the game menu" and taps it first; the real menu is the Level
  orb. Options: rename it TITLE / EXIT, or move it into Settings, or make MENU open the wheel and put "Back to title"
  inside it.
- **Locked katana skills shown at Lv1** in the right-edge skill list. Pro: shows what is coming (a goal to chase).
  Con: they look usable and do nothing, so a new player thinks the game is broken. Options: hide locked skills until
  the level before they unlock, or dim them with a lock + "Lv N".

## Files

- New: `Controllers/QuestGuide.lua`.
- Tags: `UI.GuideTag` in UIKit (window X), HUD (orb, hotbar slots), MenuWheel (hexes), Panels (page tabs, inventory
  tiles, Equip, Stats + / Apply), Talents (PICK A CARD, PICK).
- Changed: `Controllers/TutorialHints.lua` (uses `QuestGuide.Point`), `Config/Quests.lua` (T06/T07/T09 text, no `at` on
  T06/T07), `TalentService` (toast), `DataService` + `PearlService` (TempSaves).
