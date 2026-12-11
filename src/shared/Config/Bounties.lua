-- Bounties (remake R4, 0.1.54, docs/Plan-Remake.md sec 5): WANTED notices at the Bounty Board (Panels.BossBoard).
-- A notice = an online player whose bounty came from real deeds (beating Marines, bosses as a Pirate, sinking Marine
-- ships, robbing merchants). Take one, follow the marker, knock the target down in open-world PvP (they must not be
-- in a safe zone: PvPOk) -> the reward. Anti-farm: no party/crew targets, a shield on the target after a takedown,
-- a cooldown per hunter + target pair, one notice at a time, notices expire. Server: Services/BountyService.
local B = {}

B.MinBounty = 20000 -- a "big" WANTED notice: full reward (RewardMin floor, full EXP) and PvP forced ON (GameConfig.PvPOpen.ForceBounty)
-- 0.1.434 (owner): the board shows a wanted poster for EVERY player on the server with a bounty of at least PosterMin;
-- below MinBounty the reward is only RewardShare of the bounty and the EXP shrinks with it (bounty / MinBounty), so
-- small posters are not worth farming between friends.
B.PosterMin = 1
B.Expire = 1800 -- seconds a taken notice lasts
B.Shield = 1200 -- seconds nobody can collect on a target again after a takedown
B.PairCooldown = 3600 -- seconds before the same hunter may collect on the same target again
B.RewardShare = 0.08 -- the hunter gets this share of the target's bounty in Doubloons...
B.RewardMin = 2000 -- ...at least this much
B.ExpPerLevel = 300 -- EXP = target level x this
B.Collect = 0.2 -- the target's bounty drops by this share (the price was paid)
B.MarineMerit = 5 -- extra Merit for a Marine hunter
B.PosEvery = 1 -- seconds between marker updates (hunter attribute HuntPos)

return B
