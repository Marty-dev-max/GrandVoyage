-- Lune port of tools/ui_render.js for PCs without node/Playwright: turns the GUI-tree JSON dumped by
-- tools/ui_harness.luau into HTML and screenshots each page with headless Microsoft Edge (or Chrome).
--   lune run tools/ui_render.luau build/ui [backgroundImage] [only_shot_substring]
-- Browser: env GV_BROWSER, else the default Edge / Chrome install paths.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")

local dir = process.args[1] or "build/ui"
local bg = process.args[2] or "docs/screenshots/daybreak.png"
local only = process.args[3]

local root = string.gsub(process.cwd, "\\", "/")
if string.sub(root, -1) ~= "/" then
	root ..= "/"
end
local function fileUrl(p)
	p = string.gsub(p, "\\", "/")
	if not (string.match(p, "^%a:/") or string.sub(p, 1, 1) == "/") then
		p = root .. p
	end
	return "file:///" .. string.gsub(string.gsub(p, "^/", ""), " ", "%%20")
end

local W, H, TOPBAR = 1600, 900, 0

local function rgb(c, a)
	return string.format("rgba(%d,%d,%d,%s)", c[1], c[2], c[3], tostring(a or 1))
end
local function ud(s, o, a, b)
	-- a, b = the parent's UIPadding on both sides: Roblox measures scale and offset from the padded content box
	a, b = a or 0, b or 0
	if s == 0 then
		return (o + a) .. "px"
	end
	if a == 0 and b == 0 then
		return string.format("calc(%.3f%% + %spx)", s * 100, tostring(o))
	end
	return string.format("calc(%.4f * (100%% - %spx) + %spx)", s, tostring(a + b), tostring(o + a))
end
local function udSize(s, o, a, b)
	a, b = a or 0, b or 0
	if s == 0 then
		return o .. "px"
	end
	if a == 0 and b == 0 then
		return string.format("calc(%.3f%% + %spx)", s * 100, tostring(o))
	end
	return string.format("calc(%.4f * (100%% - %spx) + %spx)", s, tostring(a + b), tostring(o))
end

local function richText(t)
	t = tostring(t)
	t = string.gsub(t, "&", "&amp;")
	-- escape "<" unless it opens/closes b, i or font
	t = string.gsub(t, "<(/?)(%a*)", function(slash, tag)
		if tag == "b" or tag == "i" or tag == "font" then
			return "<" .. slash .. tag
		end
		return "&lt;" .. slash .. tag
	end)
	t = string.gsub(t, '<font color="#(%x%x%x%x%x%x)">', '<span style="color:#%1">')
	t = string.gsub(t, "<font color='#(%x%x%x%x%x%x)'>", '<span style="color:#%1">')
	t = string.gsub(t, "<font[^>]*>", "<span>")
	t = string.gsub(t, "</font>", "</span>")
	t = string.gsub(t, "\n", "<br>")
	return t
end

-- uploaded asset ids -> local PNGs
local IMAGE_FILES = {}
for _, folder in { "assets/icons", "assets/vfx", "assets/ui", "assets/logo" } do
	local p = folder .. "/uploaded.json"
	if fs.isFile(p) then
		local m = serde.decode("json", fs.readFile(p))
		for name, v in m do
			local f = folder .. "/" .. name .. ".png"
			if fs.isFile(f) and type(v) == "table" and v.id then
				IMAGE_FILES[tostring(v.id)] = f
			end
		end
	end
end
local dims = {}
local function pngSize(f)
	if not dims[f] then
		local data = fs.readFile(f)
		local w, h = string.unpack(">I4I4", data, 17)
		dims[f] = { w, h }
	end
	return dims[f][1], dims[f][2]
end

local render
render = function(n, parentLayout, ppad)
	ppad = ppad or { 0, 0, 0, 0 } -- top right bottom left
	if not n.Size and n.cls ~= "ScreenGui" then
		return ""
	end
	if n.Visible == false or n.name == "Shine" then
		return ""
	end
	local mods = { strokes = {} }
	local kids = {}
	for _, c in (type(n.children) == "table" and n.children or {}) do
		if c.cls == "UICorner" then
			mods.corner = c.radius
		elseif c.cls == "UIStroke" then
			table.insert(mods.strokes, c)
		elseif c.cls == "UIGradient" then
			if c.enabled ~= false and not mods.grad then
				mods.grad = c
			end
		elseif c.cls == "UIPadding" then
			mods.pad = c.pad
		elseif c.cls == "UIListLayout" then
			mods.list = c
		elseif c.cls == "UIGridLayout" then
			mods.grid = c
		elseif c.cls == "UIScale" then
			mods.scale = c.scale
		elseif c.cls == "UITextSizeConstraint" then
			mods.max = c.max
		elseif c.cls == "Folder" then
			-- (GUI v2: UI.CubeFrame / UI.Brackets keep their frames in a Folder: drawn like the parent's own children,
			-- but outside any list / grid layout, as in the game)
			for _, fc in (type(c.children) == "table" and c.children or {}) do
				fc.__free = true
				table.insert(kids, fc)
			end
		else
			table.insert(kids, c)
		end
	end
	for i, c in kids do
		c.__i = i
	end
	table.sort(kids, function(a, b)
		local la, lb = a.LayoutOrder or 0, b.LayoutOrder or 0
		if la ~= lb then
			return la < lb
		end
		return a.__i < b.__i
	end)
	local st = {}
	local function push(s)
		table.insert(st, s)
	end
	if n.cls == "ScreenGui" then
		push(string.format("position:absolute;left:0;top:0;width:%dpx;height:%dpx", W, H))
	else
		local xs, xo, ys, yo = n.Size[1], n.Size[2], n.Size[3], n.Size[4]
		local pos = n.Position or { 0, 0, 0, 0 }
		local anc = n.AnchorPoint or { 0, 0 }
		local ax, ay = anc[1] or 0, anc[2] or 0
		local autoX = n.AutomaticSize == "X" or n.AutomaticSize == "XY"
		local autoY = n.AutomaticSize == "Y" or n.AutomaticSize == "XY"
		if parentLayout and type(parentLayout) == "table" and parentLayout.cell then
			local cs = parentLayout.cellScale or { 0, 0 }
			push("width:" .. udSize(cs[1], parentLayout.cell[1]) .. ";height:" .. udSize(cs[2], parentLayout.cell[2]))
		else
			local pl, pr, pt, pb = ppad[4], ppad[2], ppad[1], ppad[3]
			if parentLayout then
				pl, pr, pt, pb = 0, 0, 0, 0
			end
			push(autoX and ("min-width:" .. udSize(xs, xo, pl, pr) .. ";width:max-content") or ("width:" .. udSize(xs, xo, pl, pr)))
			push(autoY and ("min-height:" .. udSize(ys, yo, pt, pb) .. ";height:auto") or ("height:" .. udSize(ys, yo, pt, pb)))
		end
		if parentLayout then
			push("position:relative;flex:none")
		else
			push("position:absolute;left:" .. ud(pos[1], pos[2], ppad[4], ppad[2]) .. ";top:" .. ud(pos[3], pos[4], ppad[1], ppad[3]))
		end
		local tf = {}
		if not parentLayout and (ax ~= 0 or ay ~= 0) then
			table.insert(tf, string.format("translate(%s%%,%s%%)", tostring(-ax * 100), tostring(-ay * 100)))
		end
		if n.Rotation and n.Rotation ~= 0 then
			table.insert(tf, "rotate(" .. n.Rotation .. "deg)")
		end
		-- GUI v2 phase D (0.1.310): a tilted window (UI/Tilt marks it with a TiltLeft / TiltRight child in the harness)
		for _, c in ipairs(type(n.children) == "table" and n.children or {}) do
			if c.name == "TiltLeft" or c.name == "TiltRight" then
				table.insert(tf, 1, "perspective(1600px)")
				table.insert(tf, string.format("rotateY(%ddeg)", c.name == "TiltLeft" and 16 or -16))
				push(c.name == "TiltLeft" and "transform-origin:0% 50%" or "transform-origin:100% 50%") -- (turns on its near edge, like UI/Tilt)
			end
		end
		if mods.scale and mods.scale ~= 1 then
			table.insert(tf, "scale(" .. mods.scale .. ")")
		end
		if #tf > 0 then
			push("transform:" .. table.concat(tf, " "))
		end
		if mods.scale and mods.scale ~= 1 then
			push(string.format("transform-origin:%s%% %s%%", tostring(ax * 100), tostring(ay * 100)))
		end
		push("z-index:" .. (n.ZIndex or 1))
		local bgT = n.BackgroundTransparency or 0
		if bgT < 1 then
			local base = n.BackgroundColor3 or { 255, 255, 255 }
			if mods.grad and mods.grad.colorSeq then
				local stops = {}
				for _, kv in mods.grad.colorSeq do
					local t, c = kv[1], kv[2]
					table.insert(
						stops,
						string.format(
							"%s %.1f%%",
							rgb({ math.round(c[1] * base[1] / 255), math.round(c[2] * base[2] / 255), math.round(c[3] * base[3] / 255) }, 1 - bgT),
							t * 100
						)
					)
				end
				push(string.format("background:linear-gradient(%sdeg,%s)", tostring((mods.grad.rotation or 0) + 90), table.concat(stops, ",")))
			else
				push("background:" .. rgb(base, 1 - bgT))
			end
			if mods.grad and mods.grad.transSeq then
				local any = false
				for _, kv in mods.grad.transSeq do
					if kv[2] > 0.01 then
						any = true
					end
				end
				if any then
					local ms = {}
					for _, kv in mods.grad.transSeq do
						table.insert(ms, string.format("rgba(0,0,0,%s) %.1f%%", tostring(1 - kv[2]), kv[1] * 100))
					end
					push(string.format("-webkit-mask-image:linear-gradient(%sdeg,%s)", tostring((mods.grad.rotation or 0) + 90), table.concat(ms, ",")))
				end
			end
		end
		if mods.corner then
			if mods.corner[1] and mods.corner[1] ~= 0 then
				push("border-radius:" .. (mods.corner[1] * 100) .. "%")
			else
				push("border-radius:" .. tostring(mods.corner[2]) .. "px")
			end
		end
		for _, s in mods.strokes do
			if s.mode == "Border" and s.enabled ~= false then
				push(string.format("box-shadow:0 0 0 %spx %s", tostring(s.thickness), rgb(s.color, 1 - (s.transparency or 0))))
				break
			end
		end
		if n.ClipsDescendants or n.cls == "ScrollingFrame" then
			push("overflow:hidden")
		end
	end
	if mods.pad then
		push(string.format("padding:%spx %spx %spx %spx;box-sizing:border-box", tostring(mods.pad[1]), tostring(mods.pad[2]), tostring(mods.pad[3]), tostring(mods.pad[4])))
	end
	local layoutKind = nil
	if mods.list then
		layoutKind = "list"
		local hz = mods.list.dir == "Horizontal"
		local ha = ({ Left = "flex-start", Center = "center", Right = "flex-end" })[mods.list.halign] or "flex-start"
		local va = ({ Top = "flex-start", Center = "center", Bottom = "flex-end" })[mods.list.valign] or "flex-start"
		push(
			string.format(
				"display:flex;flex-direction:%s;gap:%spx;%s",
				hz and "row" or "column",
				tostring(mods.list.padding),
				hz and ("justify-content:" .. ha .. ";align-items:" .. va) or ("align-items:" .. ha .. ";justify-content:" .. va)
			)
		)
	elseif mods.grid then
		layoutKind = "grid"
		push(string.format("display:flex;flex-wrap:wrap;gap:%spx %spx;align-content:flex-start", tostring(mods.grid.cellPad[2]), tostring(mods.grid.cellPad[1])))
	end
	local inner = {}
	if n.Image then
		local id = string.gsub(tostring(n.Image), "rbxassetid://", "")
		local file = IMAGE_FILES[id]
		if file then
			local op = 1 - (n.ImageTransparency or 0)
			local url = fileUrl(file)
			if n.ImageRectSize and n.ImageRectSize[1] > 0 then
				local iw, ih = pngSize(file)
				local rw, rh = n.ImageRectSize[1], n.ImageRectSize[2]
				local off = n.ImageRectOffset or { 0, 0 }
				table.insert(
					inner,
					string.format(
						'<div style="position:absolute;inset:0;opacity:%s;background:url(\'%s\') no-repeat;image-rendering:pixelated;background-size:%s%% %s%%;background-position:%s%% %s%%"></div>',
						tostring(op),
						url,
						tostring(iw / rw * 100),
						tostring(ih / rh * 100),
						tostring(iw > rw and off[1] / (iw - rw) * 100 or 0),
						tostring(ih > rh and off[2] / (ih - rh) * 100 or 0)
					)
				)
			elseif n.ScaleType == "Tile" then
				table.insert(inner, string.format("<div style=\"position:absolute;inset:0;opacity:%s;background:url('%s') repeat;background-size:384px 384px\"></div>", tostring(op), url))
			else
				table.insert(inner, string.format('<img src="%s" style="position:absolute;inset:0;width:100%%;height:100%%;object-fit:contain;image-rendering:pixelated;opacity:%s">', url, tostring(op)))
			end
		end
	end
	if n.Text ~= nil and n.cls ~= "ScreenGui" then
		local ctx = nil
		for _, s in mods.strokes do
			if s.mode == "Contextual" and s.enabled ~= false then
				ctx = s
				break
			end
		end
		local ff = n.FontFace or ""
		local font = (string.find(ff, "Arcade") or string.find(ff, "PressStart")) and "Press Start 2P"
			or (string.find(ff, "Fredoka") and "Fredoka One" or "Inter")
		local weight = font == "Inter" and 800 or 400
		local ta = ({ Left = "left", Center = "center", Right = "right" })[n.TextXAlignment] or "center"
		local va = ({ Top = "flex-start", Center = "center", Bottom = "flex-end" })[n.TextYAlignment] or "center"
		local textStroke = ""
		if ctx then
			textStroke = string.format("-webkit-text-stroke:%spx %s;paint-order:stroke fill;", tostring(math.min(ctx.thickness, 6)), rgb(ctx.color))
		elseif n.TextStrokeTransparency ~= nil and n.TextStrokeTransparency < 1 then
			textStroke = "-webkit-text-stroke:2px " .. rgb(n.TextStrokeColor3 or { 0, 0, 0 }) .. ";paint-order:stroke fill;"
		end
		local txt = (n.Text == "" and n.PlaceholderText) and ('<span style="opacity:.5">' .. richText(n.PlaceholderText) .. "</span>") or richText(n.Text)
		table.insert(
			inner,
			string.format(
				'<div class="t" data-scaled="%d" data-max="%s" style="position:%s;inset:%s;display:flex;align-items:%s;justify-content:%s;text-align:%s;font-family:\'%s\',\'Segoe UI Emoji\';font-weight:%d;font-size:%spx;line-height:1.1;color:%s;%swhite-space:%s;overflow:visible;z-index:%d"><span>%s</span></div>',
				n.TextScaled and 1 or 0,
				tostring(mods.max or 100),
				-- AutomaticSize Y/XY text grows its box: keep the text in the flow so the box takes its height
				(n.AutomaticSize == "Y" or n.AutomaticSize == "XY") and "relative" or "absolute",
				(mods.pad and not (n.AutomaticSize == "Y" or n.AutomaticSize == "XY")) and string.format("%spx %spx %spx %spx", tostring(mods.pad[1]), tostring(mods.pad[2]), tostring(mods.pad[3]), tostring(mods.pad[4])) or "0",
				va,
				ta == "left" and "flex-start" or (ta == "right" and "flex-end" or "center"),
				ta,
				font,
				weight,
				tostring(n.TextSize or 14),
				rgb(n.TextColor3 or { 0, 0, 0 }, 1 - (n.TextTransparency or 0)),
				textStroke,
				n.TextWrapped == false and "nowrap" or "normal",
				(n.ZIndex or 1) + 1,
				txt
			)
		)
	end
	local childLayout = layoutKind == "grid" and { cell = mods.grid.cell, cellScale = mods.grid.cellScale } or layoutKind
	local myPad = mods.pad and { mods.pad[1], mods.pad[2], mods.pad[3], mods.pad[4] } or nil
	for _, c in kids do
		table.insert(inner, render(c, (not c.__free) and childLayout or nil, myPad))
	end
	return string.format('<div data-name="%s" style="%s">%s</div>', string.gsub(n.name or "", '"', ""), table.concat(st, ";"), table.concat(inner))
end

local browser = process.env.GV_BROWSER
if not browser then
	for _, p in {
		"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Google/Chrome/Application/chrome.exe",
	} do
		if fs.isFile(p) then
			browser = p
			break
		end
	end
end
assert(browser, "no Edge/Chrome found: set GV_BROWSER")

local index = serde.decode("json", fs.readFile(dir .. "/index.json"))
if index.view then
	W, H = index.view[1], index.view[2]
end
TOPBAR = index.topbar or 0
local scale = math.min(math.max(H / 860, 0.55), 1.25)
local bgCss = fs.isFile(bg) and ("url('" .. fileUrl(bg) .. "') center/cover") or "#7cc4ee"
local SCRIPT = [[<script>
(async()=>{await document.fonts.ready;
for(const t of document.querySelectorAll('.t[data-scaled="1"]')){const box=t.parentElement.getBoundingClientRect();const max=+t.dataset.max;
let size=Math.min(max,Math.max(8,box.height*0.82));const span=t.firstElementChild;t.style.fontSize=size+'px';let guard=40;
while(guard-->0&&size>7&&(span.getBoundingClientRect().width>box.width+1||span.getBoundingClientRect().height>box.height+1)){size*=0.92;t.style.fontSize=size+'px';}}
document.body.dataset.done='1';})();</script>]]
local count = 0
for _, shot in index.shots do
	if only and not string.find(shot, only, 1, true) then
		continue
	end
	local tree = serde.decode("json", fs.readFile(dir .. "/" .. shot .. ".json"))
	local buttons = {}
	for _, c in { "R", "&#9776;", "&#128172;" } do
		table.insert(buttons, '<div style="width:40px;height:40px;border-radius:12px;background:rgba(18,18,22,.75);color:#fff;font:700 18px sans-serif;display:flex;align-items:center;justify-content:center">' .. c .. "</div>")
	end
	local html = string.format(
		[[<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{font-family:'Fredoka One';src:url('%s') format('woff2')}
@font-face{font-family:'Press Start 2P';src:url('%s') format('woff2')}
html,body{margin:0;width:%dpx;height:%dpx;overflow:hidden;background:%s}
#root{position:absolute;left:0;top:0;width:%spx;height:%spx;transform:scale(%s);transform-origin:0 0}
#root > div{width:100%% !important;height:100%% !important}
</style></head><body><div id="root">%s</div><div style="position:absolute;left:8px;top:%spx;display:flex;gap:6px;z-index:9999">%s</div>%s</body></html>]],
		fileUrl("tools/fredoka-one.woff2"),
		fileUrl("tools/press-start-2p.woff2"),
		W,
		H,
		bgCss,
		tostring(W / scale),
		tostring(H / scale),
		tostring(scale),
		render(tree, nil),
		tostring(math.max(4, (TOPBAR - 40) / 2)),
		table.concat(buttons),
		SCRIPT
	)
	local htmlPath = dir .. "/" .. shot .. ".html"
	fs.writeFile(htmlPath, html)
	local out = root .. dir .. "/" .. shot .. ".png"
	if string.match(dir, "^%a:") or string.sub(dir, 1, 1) == "/" then
		out = dir .. "/" .. shot .. ".png"
	end
	local res = process.spawn(browser, {
		"--headless=new",
		"--disable-gpu",
		"--hide-scrollbars",
		"--allow-file-access-from-files",
		"--force-device-scale-factor=1",
		"--window-size=" .. W .. "," .. H,
		"--virtual-time-budget=4000",
		"--screenshot=" .. string.gsub(out, "/", "\\"),
		fileUrl(htmlPath),
	})
	if not res.ok then
		print("[render error]", shot, res.stderr)
	else
		count += 1
		print("rendered", shot)
	end
end
print("rendered " .. count .. " shots")
