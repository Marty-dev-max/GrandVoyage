# GUI v2 plan (owner, 10 Dec 2026)

Owner task: redo the GUI of EVERY window and the HUD in the style of a pixel-UI voxel RPG, and merge Sailors + Crew +
Party into one "Crew" window. This replaces the 0.1.141 / 0.1.150 navy + gold look.

The owner sent 10 reference images. They are kept OUTSIDE the repo (`C:\Users\DomToad\gv-refs\ui-v2\`) because 3 of
them are screenshots of other games: we use them for style only. We draw all our own art and copy no assets.
What we took from each one is written down here.

## 1. What the references show

| # | Image | What we take |
|---|---|---|
| 1-2 | voxel RPG HUD | HP (red) and MP (blue) bars side by side, bottom centre, rounded double-border frames ("470/470 HP" inside). Hotbar under them with key labels in the top-left corner of each slot (Q M1 M2 M3 1 2 3 4). XP bar top-left. |
| 1 | same | Menu windows are TILTED in perspective (the outer edge is nearer the camera, the inner edge farther): they wrap around the player instead of covering the centre. |
| 3 | mob nameplates | Name in a bold pixel font with a dark outline, small blue bar under it. |
| 4 | inventory | Dark translucent panel, black outer + white inner border, items as small 3D objects on a grid, a pet info card beside it. Tilted too. |
| 5 | character select | Side panels with the double border; labels white, values cyan; the SELECTED slot has white L-shaped brackets on its 4 corners. |
| 6 | our current HUD | What we replace (see section 3). |
| 7 | pixel orbs | Yellow / purple / red / blue liquid orbs: black pixel outline, V-shaped liquid surface, light shine on the upper left, a small sparkle. |
| 8 | Roblox pirate game | Party list at the far left (name, HP bar, colored dot per player); Observation / Armament / Evasive as round icons bottom centre. |
| 9 | size guide | One big circle (the Level fill) + 4 small orbs in a 2x2 beside it; the 4 together are about as big as the big one. |
| 10 | skill list | Rows of "Skill Name [key letter]". The owner wants it on the LEFT (in the reference it is on the right). |

## 2. Style rules (the owner's list, as we build them)

1. **Double border**: outer black 2 px, inner white / light grey 1 px, then the dark fill.
2. **Backgrounds**: black / very dark grey, 85-95 % opaque (BackgroundTransparency 0.1). Bright colour ONLY on status
   bars, skill icons and rarity. Buttons are dark with white text; the primary action gets a light fill.
3. **Grid**: 4-6 px everywhere (between slots and to the window edge). One spacing token `UI.Gap = 6`.
4. **Perspective**: main menu windows tilt like the camera and sit on the left or right third of the screen, not in
   the middle. No full-screen windows any more. Items are drawn as 3D objects; clicking one opens a small info popup
   with EQUIP / CARD / SELL (the Bag's separate character statue + item list goes away).
5. **Font**: Press Start 2P (pixel, square) for labels, numbers and buttons, a size bigger than today, extra letter
   spacing. Body text stays Builder Sans. Press Start 2P has no arrows / pencil / some symbols: ASCII or a pixel icon.
6. **Level**: a yellow LIQUID circle bottom-left. "LV n" above the circle, "123/456 XP" inside it.
7. **Hover / select**: white L-shaped corner brackets on the 4 corners (image 5), not a gold outline.
8. **Haki**: Armament / Observation / Evasion move to the centre, just above HP / SP: round icons with a radial
   ring around each for its time left / cooldown.
9. **Skills**: the skill slots above the hotbar become a stacked list on the LEFT: icon with its key badge over it +
   the skill name (image 10).
10. **Frame template**: Cube-World-style frame = 3 layers: outer black 2 px, middle white / light grey 1 px, inner
    dark background (BackgroundTransparency 0.1), UICorner (0, 4). It is THE base frame of every UIKit window and
    panel, and a copy ships under StarterGui (`UITemplates/CubeFrame`) for anyone laying out UI in Studio.
11. **Mastery orbs**: ARM / OBS / CONQ / MASTERY (today 4 vertical tubes bottom-right) become 4 small liquid orbs
    (image 7 style) in a 2x2 right next to the Level circle; the Level circle is as big as the 4 together (image 9).
    Colours: ARM purple, OBS blue, CONQ red, MASTERY (fruit / Sea's Favor) yellow-green. "MAX" shows inside a full orb.
12. **HP / SP**: bottom centre, red and blue, 80-85 % opaque (BackgroundTransparency ~0.18).

## 3. HUD layout (PC)

```
 [quest tracker]                                               [currencies]
 [party list: dot name HP SP]
 ...
 [skill list]                       (A)(O)(E)   <- Haki ring icons
 [Q icon] Skill name            [  HP 3164/3164 ][  SP 370/370 ]
 [E icon] Skill name            [hotbar: DASH 1 2 3 ... 0 F1 F2]
 ( LV 70 )(ARM)(OBS)
 ( 0/9 XP)(CNQ)(MAS)                                        [Menu Bag Crew Quests]
```

- Bottom-left: Level circle (~84 px) + the 2x2 orbs (~40 px each). The old EXP / HP / SP card is gone.
- The menu tabs (Menu / Backpack / Crew / Quests) move to the bottom-right corner (where the tubes were).
- Party list: top-left under the quest tracker, one row per member (colour dot, name, HP bar, SP bar).
- Skill list: left side above the Level cluster, max 8 rows; rows fade a little while a skill is on cooldown,
  with the seconds over the icon.

## 4. Open points, answered

### 4a. The 3D tilt: SurfaceGui on a camera-attached part (chosen)

Roblox ScreenGuis cannot be drawn in perspective (GuiObject.Rotation is 2D only; there is no skew). Faking it
(drawing each window into a ViewportFrame, or splitting it into strips) would lose clicks, text input and crisp text.

So each tilted window lives in a **SurfaceGui** on an invisible local Part:
- The Part (Anchored, CanCollide / CanQuery / CanTouch off, CastShadow off, Transparency 1) is parented to
  `workspace.CurrentCamera` (local only, never replicated) and moved every RenderStepped to
  `camera.CFrame * CFrame.new(x, y, -d) * CFrame.Angles(0, yaw, 0)`.
- The SurfaceGui sits in PlayerGui with `Adornee = part`, `AlwaysOnTop = true` (never hidden by walls), `LightInfluence
  = 0`, `SizingMode = PixelsPerStud`. Clicks, hover, TextBoxes and scrolling work on SurfaceGuis in PlayerGui.
- `d` and the part size come from the camera FOV so a window always covers the same share of the screen (sprint FOV
  kicks do not make it breathe: we use the base FOV).
- Yaw ~18 degrees: windows on the right third turn their outer (right) edge toward the camera, windows on the left
  third their left edge, like image 1 / 4. Pitch 0.
- The window code does not change: `UI.Window` still builds the same Frame; a small module (`UI/Tilt.lua`) moves the
  finished frame into the SurfaceGui. Tooltips, toasts, the dim backdrop and drag ghosts stay on the ScreenGui.
- Fallback: a Settings toggle "Tilted menus" (on by default on PC, OFF on phones), and windows that need a big flat
  space (World Map, Ship builder, Card reveal, Cutscenes) never tilt.
- The offline harness renders tilted windows flat; `tools/ui_render.luau` adds a CSS `perspective` + `rotateY` on
  frames tagged `Tilt` so the PNGs show the tilt.
- Risk to check in Studio: UIDragDetector (Loadout drag) inside a SurfaceGui. If it misbehaves, that window opts out.

### 4b. Phone layout

- Bottom-left belongs to the thumbstick, so the Level circle + orbs go top-left under Roblox's top bar (the same
  place as today's phone card), scaled to ~70 %.
- HP / SP: bottom centre, one narrower pair (2 x 150 px) right above the hotbar. Haki icons above them, smaller.
- Skill list: hidden on phones; the existing big round touch buttons on the right stay (thumbs). The key badge is
  not shown on touch.
- Party list: top-left under the Level cluster, compact (dot + HP bar, name on tap).
- Windows: flat (no tilt), full width minus 24 px, the HUD hidden behind them as today.

## 5. Phases (each one is its own playable version)

| Phase | Version | What |
|---|---|---|
| A. Frames + theme | 0.1.305 | New theme tokens (black / dark grey, white text, cyan values), `UI.CubeFrame` 3-layer template used by every `UI.Window` / `UI.Card` / `UI.Section` / slot / button; corner-bracket selection (`UI.Brackets`, used by `UI.SlotSelect`, TabBar, hover); UICorner 4 px (PixelUI keeps 4 instead of squaring); bigger pixel font; `StarterGui.UITemplates.CubeFrame`. Every window changes look at once; layouts stay. |
| B. HUD | 0.1.308 | HP / SP bottom centre, Level liquid circle + 4 mastery orbs bottom-left (replaces the vitals card + FruitGauge / TokiGauge tubes), Haki ring icons above HP / SP (replaces the TokiBars tiles), left skill list (replaces the skill row above the hotbar), hotbar key labels, tabs bottom-right, phone layout. |
| C. Crew window | 0.1.309 | One "Crew" window: Sailors (NPC cards, orders, stances, loyalty) + party (name box, INVITE, KICK, member cards with level / HP / SP / where). Party list on the left of the screen, colour dot per member, the same dots on the minimap / World Map. Sailors and Party keys open it. |
| D. Tilted menus + 3D items | 0.1.310 | `UI/Tilt.lua` SurfaceGui windows on the left / right third, no full-screen mode; Bag grid of 3D item models, click = item popup (EQUIP / CARD / SELL), Settings toggle. |

Each phase: UI harness (PC + phone) with no runtime errors, PNG renders before / after in
`docs/screenshots/ui-v2/`, test.luau + selene, a progress.md row "⏳ รอเทสรวม", a Version-Notes entry, push to
`remake`. Studio checks go through S2 QA. When D is done, the UI rules in CLAUDE.md are rewritten for v2 (done 10 Dec,
after 0.1.310).
