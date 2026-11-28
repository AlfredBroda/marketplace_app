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
career_modules_marketplace = {
  getListings = function() return {displayedListing} end,
  findVehicleListing = function(id)
    assert(id == rawListing.id)
    return rawListing
  end,
  acceptOffer = function(_, index)
    calls.accept = index
    return true
  end,
  declineOffer = function(_, index)
    calls.decline = index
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
assert(calls.accept == 2)
assert(lastMarketplaceState.message == 'Offer accepted.')

marketplace.action('decline', 9, 1001)
assert(calls.decline == 1)
assert(lastMarketplaceState.message == 'Offer declined.')

marketplace.action('accept', 9, 9999)
assert(calls.accept == 2)
assert(lastMarketplaceState.message == 'The offer is no longer available.')

print('all marketplace extension tests passed')
