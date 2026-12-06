-- Shared day/night clock (server and client agree: both read the synced server time). Atmos draws it, LegendService
-- checks `night` conditions with it. 06:00-18:00 = DayShare of GameConfig.DayNight.CycleMinutes.
local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local DC = {}

function DC.Clock(now)
	local cfg = GameConfig.DayNight
	local phase = ((now or workspace:GetServerTimeNow()) / (cfg.CycleMinutes * 60)) % 1
	if phase < cfg.DayShare then
		return 6 + 12 * (phase / cfg.DayShare)
	end
	return (18 + 12 * ((phase - cfg.DayShare) / (1 - cfg.DayShare))) % 24
end

function DC.IsNightAt(c)
	return c < 6.2 or c > 18.6
end

function DC.IsNight(now)
	return DC.IsNightAt(DC.Clock(now))
end

return DC
