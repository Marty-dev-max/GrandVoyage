-- Exact copy of Roblox's Random for Lune tools (tools/bake.luau and friends).
-- Roblox's Random is the same PCG32 as Luau's math.random (lmathlib.cpp): checked in Studio, 10 Dec 2026:
-- Random.new(42):NextNumber() == (math.randomseed(42); math.random()). Lune has no Random datatype, and math.random
-- is one global stream, while world code keeps many Random objects side by side, so the 64-bit state is kept here as
-- two 32-bit halves. Self-test: lune run tools/test_random.luau
local TWO32 = 4294967296
local TWO16 = 65536
-- multiplier 6364136223846793005 = 0x5851F42D 4C957F2D, increment 105 | 1
local MH, ML = 0x5851F42D, 0x4C957F2D
local INC = 105

-- full 32 x 32 -> 64 product as (hi, lo)
local function mul32(a, b)
	local a0, a1 = a % TWO16, a // TWO16
	local b0, b1 = b % TWO16, b // TWO16
	local mid = a0 * b1 + a1 * b0
	local loFull = a0 * b0 + (mid % TWO16) * TWO16
	local lo = loFull % TWO32
	local hi = (a1 * b1 + mid // TWO16 + loFull // TWO32) % TWO32
	return hi, lo
end
local function low32(a, b) -- (a * b) mod 2^32
	local a0, a1 = a % TWO16, a // TWO16
	local b0, b1 = b % TWO16, b // TWO16
	return (a0 * b0 + ((a0 * b1 + a1 * b0) % TWO16) * TWO16) % TWO32
end

local Random = {}
Random.__index = Random

-- one PCG32 step: returns the output of the OLD state and advances
local function step(self)
	local hi, lo = self.hi, self.lo
	-- output
	local shLo = bit32.bor(bit32.rshift(lo, 18), bit32.lshift(hi, 14))
	local shHi = bit32.rshift(hi, 18)
	local tLo, tHi = bit32.bxor(lo, shLo), bit32.bxor(hi, shHi)
	local xs = bit32.bor(bit32.rshift(tLo, 27), bit32.lshift(tHi, 5))
	local rot = bit32.rshift(hi, 27)
	local out = bit32.rrotate(xs, rot)
	-- advance: state * M + INC (mod 2^64)
	local pHi, pLo = mul32(lo, ML)
	pHi = (pHi + low32(hi, ML) + low32(lo, MH)) % TWO32
	pLo = pLo + INC
	if pLo >= TWO32 then
		pLo -= TWO32
		pHi = (pHi + 1) % TWO32
	end
	self.hi, self.lo = pHi, pLo
	return out
end

function Random.new(seed)
	local self = setmetatable({ hi = 0, lo = 0 }, Random)
	-- Roblox truncates the seed toward zero (Random.new(3.7) == Random.new(3)) and sign-extends it to 64 bits
	local s = seed or os.time()
	s = if s < 0 then -math.floor(-s) else math.floor(s)
	step(self)
	local sHi, sLo
	if s >= 0 then
		sHi, sLo = (s // TWO32) % TWO32, s % TWO32
	else
		local m = -s -- two's complement of m
		local mHi, mLo = (m // TWO32) % TWO32, m % TWO32
		sLo = (TWO32 - mLo) % TWO32
		sHi = (TWO32 - mHi - (if mLo == 0 then 0 else 1)) % TWO32
	end
	local lo = self.lo + sLo
	local carry = if lo >= TWO32 then 1 else 0
	self.lo = lo % TWO32
	self.hi = (self.hi + sHi + carry) % TWO32
	step(self)
	return self
end

function Random:NextNumber(a, b)
	local rl = step(self)
	local rh = step(self)
	local r = (rh * TWO32 + rl) / 2 ^ 64 -- one correctly rounded add = double(uint64), like ldexp in lmathlib
	if a == nil then return r end
	return a * (1 - r) + b * r -- not a + r * (b - a): that one is 1 ulp off now and then
end

function Random:NextInteger(a, b)
	local ul = (b - a) % TWO32
	local hi = mul32((ul + 1) % TWO32, step(self))
	if ul + 1 == TWO32 then hi = step(self) end -- unreachable for map code, kept sane
	return a + hi
end

function Random:Clone()
	return setmetatable({ hi = self.hi, lo = self.lo }, Random)
end

-- self-test against numbers read from Roblox Studio (10 Dec 2026)
function Random.SelfTest()
	local want = {
		[0] = "0.55145569047490739 0.017231024361130141 0.88337692090640296 73 93 54 6.7735449130098839 287168",
		[1] = "0.94843442061922034 0.061285879733742145 0.8770159548057006 9 70 28 8.8795599549686379 -840574",
		[42] = "0.22072993115387124 0.92027372378942629 0.76355000807415585 56 53 74 7.5338416516667772 242637",
		[1234] = "0.10645921279869301 0.64572802332265422 0.47714277796746191 29 37 67 8.2981945640889982 -858711",
		[20261124] = "0.86974303219694649 0.079247482692726259 0.8448875471544266 84 40 17 7.4804751875969346 477343",
		[-5] = "0.73923635790392694 0.59038423909346838 0.32277738517864257 43 87 46 5.5271775229991631 -852920",
	}
	want[3.7] = "0.18063660386662542 0.949166400144005 0.38583812179554161 11 23 97 7.8638533981806367 -902558"
	local bad = 0
	for s, w in want do
		local r = Random.new(s)
		local a = {}
		for _ = 1, 3 do table.insert(a, string.format("%.17g", r:NextNumber())) end
		for _ = 1, 3 do table.insert(a, tostring(r:NextInteger(1, 100))) end
		table.insert(a, string.format("%.17g", r:NextNumber(5, 9)))
		table.insert(a, tostring(r:NextInteger(-1000000, 1000000)))
		local got = table.concat(a, " ")
		if got ~= w then
			bad += 1
			print("MISMATCH seed " .. s .. "\n got  " .. got .. "\n want " .. w)
		end
	end
	print(if bad == 0 then "RobloxRandom: all seeds match Roblox" else "RobloxRandom: " .. bad .. " seeds differ")
	return bad == 0
end

return Random
