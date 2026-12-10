-- Rebuild workspace.World in Studio EDIT mode with the code Rojo synced, so a Play finds the current WORLD_VERSION and
-- skips the ~40 s runtime rebuild (0.1.343). Paste into the Studio command bar, or run it through the Studio MCP
-- execute_luau tool on the Edit datamodel, then File > Save / Publish (or the MCP save_place tool).
-- The World folder is cloned first: Edit mode caches required modules, so a plain require would build with the code
-- from when Studio opened. The clone is removed again at the end. The build yields (task.wait) and takes ~40-50 s;
-- poll _G.GV_BAKE until it says "done ..." or "error ...".
-- Why not the Lune bake (tools/bake.luau -> build/GrandVoyage.rbxl)? It is close but not exact: Lune 0.8.9 stores
-- Vector3 / CFrame properties a few millionths off, so a few borderline choices differ (part counts within 1 per island,
-- see docs/Version-Notes.md 0.1.343). The Studio build is the runtime build.
local SSS = game:GetService("ServerScriptService")
local src = SSS.Server.World
local copy = src:Clone()
copy.Name = "WorldBakeCopy"
copy.Parent = SSS.Server
_G.GV_BAKE = "running"
task.spawn(function()
	local t0 = os.clock()
	local ok, err = pcall(function()
		require(copy.WorldBuilder).Build()
	end)
	copy:Destroy()
	local w = workspace:FindFirstChild("World")
	if ok then
		_G.GV_BAKE = string.format("done in %.1fs, World v%s", os.clock() - t0, tostring(w and w:GetAttribute("WorldVersion")))
	else
		_G.GV_BAKE = "error " .. tostring(err)
	end
	print("[studio_bake_world] " .. _G.GV_BAKE)
end)
return "started"
