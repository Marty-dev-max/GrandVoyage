-- 0.1.456: the first thing a player sees (ReplicatedFirst runs before anything else replicates): our loading screen,
-- then PRESS ANY KEY, then UI/Menu takes over on the character slots. All the logic is in the LoadingScreen module.
require(script.Parent:WaitForChild("LoadingScreen")).Run()
