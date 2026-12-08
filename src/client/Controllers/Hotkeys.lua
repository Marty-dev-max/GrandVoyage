-- Hotkeys (v0.25.44, owner): every rebindable key in one place. Defaults (v0.25.71): 1-6 pick the skill set,
-- E R F Z X C cast its skills (manual mode plays like a normal action game), Stats on Y. Players rebind in
-- Settings -> Hotkeys; overrides are saved in Settings.Values.keys ("Action=KeyName;...").
-- Keys go through ContextActionService at high priority: Roblox's camera sinks I / O (keyboard zoom), which made the
-- Bag key dead when we listened to UserInputService. CAS also stays quiet while you type in a TextBox / the chat.
local ContextActionService = game:GetService("ContextActionService")
local Settings = require(script.Parent.Settings)

local Hotkeys = {}

-- { id, label, default key name }
Hotkeys.Actions = {
	-- remake R1 (owner): F = Block / Parry, so skill 3 moved to V and Race mode to 7
	{ "Block", "Block / Parry", "F" },
	-- 0.1.271 (owner): Ctrl = Evasive in a fight (learned); out of a fight it still climbs (facing a wall) / slides (running)
	{ "Slide", "Evasive (in a fight) / Climb (wall) / Slide (running)", "LeftControl" },
	{ "Armament", "Armament Toki on / off", "J" }, { "Observation", "Observation Toki on / off", "G" }, -- 0.1.271 (owner)
	{ "Skill1", "Skill 1", "E" }, { "Skill2", "Skill 2", "R" }, { "Skill3", "Skill 3", "V" },
	{ "Skill4", "Skill 4", "Z" }, { "Skill5", "Skill 5", "X" }, { "Skill6", "Skill 6", "C" },
	-- 0.1.207 (owner): a normal Roblox hotbar: 1-0 pick what is in your hands (Shared/Modules/Hotbar), the same key
	-- again puts it away; ` opens the Backpack to drag things on / off the bar. (1-6 used to pick skill sets.)
	{ "Slot1", "Hotbar 1", "One" }, { "Slot2", "Hotbar 2", "Two" }, { "Slot3", "Hotbar 3", "Three" },
	{ "Slot4", "Hotbar 4", "Four" }, { "Slot5", "Hotbar 5", "Five" }, { "Slot6", "Hotbar 6", "Six" },
	{ "Slot7", "Hotbar 7", "Seven" }, { "Slot8", "Hotbar 8", "Eight" }, { "Slot9", "Hotbar 9", "Nine" },
	{ "Slot10", "Hotbar 0", "Zero" }, { "Backpack", "Backpack (hotbar items)", "Backquote" },
	{ "Dash", "Dash", "Q" }, { "Auto", "Auto / Manual", "F10" }, { "Target", "Nearest target", "Tab" }, { "Race", "Race mode", "Minus" }, { "Sling", "Bounce Rocket grab (Bounce fruit)", "U" },
	{ "Inventory", "Bag", "I" }, { "Skills", "Skills", "K" }, { "Quests", "Quests", "LeftBracket" }, -- 0.1.271: J went to Armament
	{ "Pets", "Pets", "N" }, { "PearlShop", "Store", "H" }, { "Stats", "Stats", "Y" }, { "Guild", "Crew", "RightBracket" }, -- 0.1.271: G went to Observation
	{ "Party", "Party", "P" }, { "BossBoard", "Bosses", "B" }, { "Settings", "Settings", "O" }, { "MenuHub", "Menu wheel", "M" }, -- 0.1.68: M = the menu wheel; the map is the Sea Chart in the Basic set
	{ "SwordStyle", "Next sword style", "Equals" }, -- 0.1.207: was 8 (hotbar now). 0.1.57: cycles the learned sword styles (Config/SwordStyles)
	{ "Talents", "Talents", "T" }, -- remake R3 (T was Auto Battle, which is off in the remake)
	{ "PvP", "PvP On / Off", "L" }, -- 0.1.136; 0.1.215: the switch is in Settings > General, the key still toggles it
	{ "Sailors", "Sailors (tap) / crew orders wheel (hold)", "Semicolon" }, -- 0.1.144 CR1 (Controllers/CrewOrders); L went to PvP
}
local DEFAULT = {}
for _, a in ipairs(Hotkeys.Actions) do
	DEFAULT[a[1]] = a[3]
end

local SHORT = { One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0", Minus = "-", Equals = "=", Tab = "TAB", LeftShift = "SHF", LeftControl = "CTL", Backquote = "`", Semicolon = ";", Quote = "'", Comma = ",", Period = ".", Slash = "/", LeftBracket = "[", RightBracket = "]", BackSlash = "\\" }
-- never rebindable (movement, chat, menus, quick items)
Hotkeys.Reserved = { W = true, A = true, S = true, D = true, Space = true, Escape = true, Slash = true, Return = true, Backspace = true, LeftShift = true, F1 = true, F2 = true, F3 = true, F4 = true, F5 = true, F6 = true, F7 = true, F8 = true }

Hotkeys.Changed = Instance.new("BindableEvent")
local keyOf, actionOf, cached = {}, {}, nil
local handlers = {} -- action -> fn() returning false to let the key pass on (e.g. E to a ProximityPrompt)
local releases = {} -- action -> fn(cancelled) when the key goes up (hold-to-aim skills)

local function decode(s)
	local out = {}
	for pair in string.gmatch(s or "", "[^;]+") do
		local a, k = string.match(pair, "^(%w+)=(%w+)$")
		if a and k and DEFAULT[a] and Enum.KeyCode[k] then
			out[a] = k
		end
	end
	return out
end

local function bind()
	-- (pcall: the headless UI harness has no ContextActionService)
	pcall(function()
		ContextActionService:UnbindAction("GVHotkeys")
	end)
	local keys = {}
	for k in pairs(actionOf) do
		table.insert(keys, Enum.KeyCode[k])
	end
	local function onKey(_, state, input)
		local a = actionOf[input.KeyCode.Name]
		if state ~= Enum.UserInputState.Begin then
			-- End = key up; Cancel = the binding was interrupted (a TextBox took focus...)
			if a and releases[a] and (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel) then
				releases[a](state == Enum.UserInputState.Cancel)
			end
			return Enum.ContextActionResult.Pass
		end
		local fn = a and handlers[a]
		if fn and fn() ~= false then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end
	pcall(function()
		ContextActionService:BindActionAtPriority("GVHotkeys", onKey, false, Enum.ContextActionPriority.High.Value, table.unpack(keys))
	end)
end

-- rebuild the maps when the saved string changed (Settings.Load / Set)
function Hotkeys.Sync()
	local s = Settings.Values.keys or ""
	if s == cached then
		return
	end
	cached = s
	local over = decode(s)
	keyOf, actionOf = {}, {}
	for _, a in ipairs(Hotkeys.Actions) do
		local k = over[a[1]] or a[3]
		if not actionOf[k] then
			keyOf[a[1]] = k
			actionOf[k] = a[1]
		end
	end
	bind()
	Hotkeys.Changed:Fire()
end

function Hotkeys.Key(action)
	return keyOf[action]
end

-- short text for key caps ("E", "1", "TAB"); "" when unbound
function Hotkeys.Label(action)
	local k = keyOf[action]
	return k and (SHORT[k] or k) or ""
end

function Hotkeys.On(action, fn)
	handlers[action] = fn
end

function Hotkeys.OnRelease(action, fn)
	releases[action] = fn
end

-- give `action` the key `keyName`; whoever had it gets this action's old key (a swap)
function Hotkeys.Set(action, keyName)
	if not DEFAULT[action] or not Enum.KeyCode[keyName] or Hotkeys.Reserved[keyName] then
		return false
	end
	local over = decode(Settings.Values.keys)
	local other = actionOf[keyName]
	if other and other ~= action then
		over[other] = keyOf[action]
	end
	over[action] = keyName
	local parts = {}
	for _, a in ipairs(Hotkeys.Actions) do
		local k = over[a[1]]
		if k and k ~= a[3] then
			table.insert(parts, a[1] .. "=" .. k)
		end
	end
	Settings.Set("keys", table.concat(parts, ";"))
	Hotkeys.Sync()
	return true
end

function Hotkeys.Reset()
	Settings.Set("keys", "")
	Hotkeys.Sync()
end

Settings.OnLoad = Hotkeys.Sync
Hotkeys.Sync()
return Hotkeys
