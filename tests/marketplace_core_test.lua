package.path = 'lua/ge/extensions/?.lua;' .. package.path

local core = require('beamMarketplace/core')
local now = os.time()

local listing = {
  id = 7,
  niceName = {txt = 'Ibishu Covet'},
  value = 2500,
  marketValue = 2700,
  offers = {
    {id = 41, value = 2300, buyerPersonality = {name = 'A. Buyer'}, timestamp = now - 30, ttl = 120},
    {id = 73, value = 2400, buyerPersonality = {name = 'B. Buyer'}, disabled = true}
  }
}

local normalized = core.normalizeListings({listing})
assert(#normalized == 1)
assert(normalized[1].name == 'Ibishu Covet')
assert(normalized[1].askingPrice == 2500)
assert(#normalized[1].offers == 2)
assert(normalized[1].offers[1].buyerName == 'A. Buyer')
assert(normalized[1].offers[1].expiresAt == now + 90)
assert(not normalized[1].offers[1].disabled)
assert(normalized[1].offers[2].disabled)

assert(core.findOfferIndex(listing, 41) == 1)
assert(core.findOfferIndex(listing, 73) == 2)
assert(core.findOfferIndex(listing, 99) == nil)
assert(#core.normalizeListings({{id = 'bad', offers = {}}}) == 0)

local expiredListings = core.normalizeListings({{
  id = 8,
  offers = {
    {id = 81, value = 100, timestamp = now, ttl = 60, expiredViewCounter = 0},
    {id = 82, value = 100, timestamp = now - 120, ttl = 60},
    {id = 83, value = 100, timestamp = now - 30},
    {id = 84, value = 100, ttl = 60},
    {id = 85, value = 100, ttl = 0}
  }
}})
assert(expiredListings[1].offers[1].expired)
assert(expiredListings[1].offers[1].disabled)
assert(expiredListings[1].offers[2].expired)
assert(expiredListings[1].offers[2].disabled)
assert(expiredListings[1].offers[3].expiresAt == now + 470)
assert(expiredListings[1].offers[4].expiresAt == nil)
assert(expiredListings[1].offers[5].expired)

print('all marketplace core tests passed')
