-- usage: lune run tools/test_random.luau  (checks tools/RobloxRandom.luau against numbers read from Roblox Studio)
local process = require("@lune/process")
local R = require("./RobloxRandom")
if not R.SelfTest() then process.exit(1) end
