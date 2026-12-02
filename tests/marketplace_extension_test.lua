package.path = 'lua/ge/extensions/?.lua;' .. package.path

career_career = {isActive = function() return true end}

local rawListing = {
  id = 9,
  niceName = 'Hirochi Sunburst',
  value = 5000,
  offers = {
    {id = 1001, value = 4600},
    {id = 1002, value = 4700}
  }
}
local displayedListing = {
  id = rawListing.id,
  niceName = rawListing.niceName,
  value = rawListing.value,
  offers = {rawListing.offers[2], rawListing.offers[1]}
}
local calls = {}
local logs = {}
log = function(level, tag, message)
  logs[#logs + 1] = {level = level, tag = tag, message = message}
end
career_modules_marketplace = {
  getListings = function() return {displayedListing} end,
  findVehicleListing = function(id)
    assert(id == rawListing.id)
    return rawListing
  end,
  acceptOffer = function(_, offerId)
    calls.accept = offerId
    return true
  end,
  declineOffer = function(_, offerId)
    calls.decline = offerId
    return true
  end
}
guihooks = {trigger = function(name, state)
  assert(name == 'MarketplaceState')
  _G.lastMarketplaceState = state
end}

local marketplace = require('beamMarketplace')
local state = marketplace.requestState()
assert(state.available)
assert(#state.listings == 1)
assert(state.listings[1].offers[1].id == 1002)

marketplace.action('accept', 9, 1002)
assert(calls.accept == 1002)
assert(lastMarketplaceState.message == 'Offer accepted.')

marketplace.action('decline', 9, 1001)
assert(calls.decline == 1001)
assert(lastMarketplaceState.message == 'Offer declined.')

marketplace.action('accept', 9, 9999)
assert(calls.accept == 1002)
assert(lastMarketplaceState.message == 'The offer is no longer available.')

career_modules_marketplace.acceptOffer = function()
  table.remove(rawListing.offers, 2)
  table.remove(displayedListing.offers, 1)
  error('simulated accept failure')
end
marketplace.action('accept', 9, 1002)
assert(lastMarketplaceState.available)
assert(#lastMarketplaceState.listings[1].offers == 1)
assert(lastMarketplaceState.error:find('may have been partially processed', 1, true))
assert(lastMarketplaceState.error:find('simulated accept failure', 1, true))
assert(logs[#logs].level == 'E')
assert(logs[#logs].tag == 'beamMarketplace')
assert(logs[#logs].message == lastMarketplaceState.error)

marketplace.requestState()
assert(not lastMarketplaceState.error)

career_modules_marketplace.acceptOffer = function()
  error('another accept failure')
end
career_modules_marketplace.getListings = function()
  error('simulated listing failure')
end
marketplace.action('accept', 9, 1001)
assert(not lastMarketplaceState.available)
assert(lastMarketplaceState.error:find('another accept failure', 1, true))
assert(lastMarketplaceState.error:find('simulated listing failure', 1, true))

print('all marketplace extension tests passed')
