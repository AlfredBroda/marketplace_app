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
local vehicle = {shopId = 20, sellerId = 'private', Name = 'Covet', Value = 2000, parkingSpotName = 'spot'}
local fare, allowed, affordable = 12.5, true, true
local spot = {pos = {x = 1, y = 2, z = 3}}
local inspectedShopId
career_modules_inspectVehicle = {getInspectVehiclePoi = function()
  if inspectedShopId ~= nil then
    return {data = {testDriveInfo = {vehicleInfo = {shopId = inspectedShopId}}}}
  end
end}
career_modules_permissions = {getStatusForTag = function(tag)
  assert(tag == 'vehicleShopping')
  return {allow = allowed}
end}
gameplay_parking = {getParkingSpots = function() return {byName = {spot = spot}} end}
career_modules_quickTravel = {getPriceForQuickTravel = function(pos)
  assert(pos == spot.pos)
  return fare
end}
career_modules_payment = {canPay = function(price)
  assert(price.money.amount == fare)
  return affordable
end}
career_modules_vehicleShopping = {
  getVehiclesInShop = function()
    return vehicle and {vehicle} or {}
  end,
  updateVehicleList = function()
    calls.updateVehicleList = (calls.updateVehicleList or 0) + 1
  end,
  getVehicleInfoByShopId = function(id)
    if vehicle and vehicle.shopId == id then return vehicle end
  end,
  showVehicle = function(id) calls.route = id end,
  quickTravelToVehicle = function(id) calls.taxi = id end
}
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
  if name == 'MarketplaceState' then _G.lastMarketplaceState = state
  elseif name == 'MarketplaceInspectionState' then _G.lastInspectionState = state
  else error('Unexpected event: ' .. tostring(name)) end
end}

local marketplace = require('beamMarketplace')
local state = marketplace.requestState()
assert(state.available)
assert(#state.listings == 1)
assert(state.listings[1].offers[1].id == 1002)
assert(#state.privateListings == 1)
assert(state.privateListings[1].name == 'Covet')
assert(calls.updateVehicleList == nil)

marketplace.shoppingAction('route', 20)
assert(calls.route == 20)
assert(lastMarketplaceState.message:find('setting route', 1, true))
assert(lastMarketplaceState.inspection.pendingShopId == 20)
marketplace.onUpdate(0.5)
assert(lastInspectionState.pendingShopId == 20)
inspectedShopId = 20
marketplace.onUpdate(0.5)
assert(lastInspectionState.shopId == 20 and lastInspectionState.pendingShopId == nil)
vehicle.generationTime, vehicle.offerTTL = os.time() - 10, 5
assert(#marketplace.requestState().privateListings == 1)
vehicle.generationTime, vehicle.offerTTL = nil, nil
inspectedShopId = 21
marketplace.onUpdate(0.5)
assert(lastInspectionState.shopId == 21)
inspectedShopId = nil
marketplace.onUpdate(0.5)
assert(lastInspectionState.shopId == nil)

marketplace.shoppingAction('route', 20)
marketplace.onUpdate(30)
assert(lastInspectionState.pendingShopId == nil)
assert(lastInspectionState.error:find('did not start', 1, true))
marketplace.shoppingAction('route', 20)
marketplace.cancelPendingRoute()
assert(lastInspectionState.pendingShopId == nil)
career_modules_inspectVehicle.getInspectVehiclePoi = function() error('POI failure') end
assert(marketplace.requestState().inspection.error:find('POI failure', 1, true))
career_modules_inspectVehicle.getInspectVehiclePoi = function()
  if inspectedShopId ~= nil then
    return {data = {testDriveInfo = {vehicleInfo = {shopId = inspectedShopId}}}}
  end
end

marketplace.shoppingAction('quote', 20)
assert(lastMarketplaceState.taxiQuote.id == 20 and lastMarketplaceState.taxiQuote.fare == 12.5)
fare = 15
marketplace.shoppingAction('taxi', 20, 12.5)
assert(not calls.taxi and lastMarketplaceState.taxiQuote.fare == 15)
assert(lastMarketplaceState.message:find('fare changed', 1, true))
marketplace.shoppingAction('taxi', 20, 15)
assert(calls.taxi == 20)

calls.taxi = nil
affordable = false
marketplace.shoppingAction('taxi', 20, 15)
assert(not calls.taxi and lastMarketplaceState.error:find('cannot afford', 1, true))
affordable = true
allowed = false
calls.route = nil
marketplace.shoppingAction('route', 20)
assert(not calls.route and lastMarketplaceState.error:find('currently unavailable', 1, true))
assert(lastMarketplaceState.unavailableShopId == nil)
allowed = true
vehicle.soldViewCounter = 1
marketplace.shoppingAction('route', 20)
assert(not calls.route and lastMarketplaceState.error:find('no longer available', 1, true))
assert(lastMarketplaceState.unavailableShopId == 20)
vehicle.soldViewCounter = nil
vehicle.generationTime, vehicle.offerTTL = os.time() - 10, 5
marketplace.shoppingAction('route', 20)
assert(not calls.route and lastMarketplaceState.error:find('no longer available', 1, true))
assert(lastMarketplaceState.unavailableShopId == 20)
assert(#lastMarketplaceState.privateListings == 0)
vehicle.generationTime, vehicle.offerTTL = nil, nil
vehicle.sellerId = 'dealer'
marketplace.shoppingAction('route', 20)
assert(not calls.route and lastMarketplaceState.error:find('no longer available', 1, true))
vehicle.sellerId = 'private'
vehicle.parkingSpotName = 'missing'
marketplace.shoppingAction('route', 20)
assert(not calls.route and lastMarketplaceState.error:find('location is unavailable', 1, true))
vehicle.parkingSpotName = 'spot'
marketplace.shoppingAction('taxi', 20)
assert(not calls.taxi and lastMarketplaceState.error:find('Invalid taxi fare', 1, true))
marketplace.shoppingAction('route', -1)
assert(not calls.route and lastMarketplaceState.error:find('Invalid private listing action', 1, true))
vehicle = nil
marketplace.shoppingAction('taxi', 20, 15)
assert(not calls.taxi and lastMarketplaceState.error:find('no longer available', 1, true))
assert(lastMarketplaceState.unavailableShopId == 20)
vehicle = {shopId = 20, sellerId = 'private', Name = 'Covet', Value = 2000, parkingSpotName = 'spot'}
career_modules_vehicleShopping.showVehicle = function() error('inspection error') end
marketplace.shoppingAction('route', 20)
assert(lastMarketplaceState.error:find('inspection error', 1, true))

career_modules_vehicleShopping.getVehiclesInShop = function() error('shopping failure') end
state = marketplace.requestState()
assert(state.available and #state.listings == 1)
assert(#state.privateListings == 0)
assert(state.shoppingError:find('shopping failure', 1, true))
career_modules_vehicleShopping.getVehiclesInShop = function() return {} end
local updateCountBeforeEmptyInventory = calls.updateVehicleList or 0
career_modules_vehicleShopping.updateVehicleList = function()
  calls.updateVehicleList = (calls.updateVehicleList or 0) + 1
  career_modules_vehicleShopping.getVehiclesInShop = function() return {vehicle} end
end
state = marketplace.requestState()
assert(calls.updateVehicleList == updateCountBeforeEmptyInventory + 1)
assert(#state.privateListings == 1)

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
