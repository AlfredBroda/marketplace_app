local M = {}
local core = require('beamMarketplace/core')
local pendingRouteId
local pendingRouteSeconds = 0
local inspectionCheckSeconds = 0
local lastInspection

local function finiteNumber(value)
  return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function getInspectionState()
  local inspect = career_modules_inspectVehicle
  if type(inspect) ~= 'table' or type(inspect.getInspectVehiclePoi) ~= 'function' then
    return {error = 'Vehicle inspection status is unavailable.', pendingShopId = pendingRouteId}
  end
  local ok, poi = pcall(inspect.getInspectVehiclePoi)
  if not ok then
    return {error = 'Could not read vehicle inspection status: ' .. tostring(poi), pendingShopId = pendingRouteId}
  end
  if poi == nil then return {pendingShopId = pendingRouteId} end
  local info = type(poi) == 'table' and type(poi.data) == 'table' and poi.data.testDriveInfo
  local vehicle = type(info) == 'table' and info.vehicleInfo
  local id = type(vehicle) == 'table' and vehicle.shopId
  if not finiteNumber(id) or id < 0 or id ~= math.floor(id) then
    return {error = 'The vehicle inspection marker contains invalid vehicle data.', pendingShopId = pendingRouteId}
  end
  if pendingRouteId == id then
    pendingRouteId = nil
    pendingRouteSeconds = 0
  end
  return {shopId = id, pendingShopId = pendingRouteId}
end

local function triggerState(state)
  if guihooks and type(guihooks.trigger) == 'function' then
    guihooks.trigger('MarketplaceState', state)
  end
end

local function stateWithError(message, unavailableShopId)
  local state = {available = false, listings = {}, privateListings = {}, error = message, unavailableShopId = unavailableShopId}
  triggerState(state)
  return state
end

local function getMarketplace()
  local career = career_career
  if not career or type(career.isActive) ~= 'function' then
    return nil, 'Career mode is unavailable.'
  end
  local ok, active = pcall(career.isActive)
  if not ok then return nil, 'Could not check career status: ' .. tostring(active) end
  if not active then return nil, 'Load a career save to manage vehicle offers.' end

  if not career_modules_marketplace and extensions and type(extensions.load) == 'function' then
    local loaded, err = pcall(extensions.load, 'career_modules_marketplace')
    if not loaded then return nil, 'Could not load the career marketplace: ' .. tostring(err) end
  end
  if type(career_modules_marketplace) ~= 'table' then
    return nil, 'The career marketplace is unavailable.'
  end
  return career_modules_marketplace
end

local function getShopping()
  if not career_modules_vehicleShopping and extensions and type(extensions.load) == 'function' then
    local loaded, err = pcall(extensions.load, 'career_modules_vehicleShopping')
    if not loaded then return nil, 'Could not load vehicle shopping: ' .. tostring(err) end
  end
  local shopping = career_modules_vehicleShopping
  if type(shopping) ~= 'table' then
    return nil, 'Private seller listings are unavailable.'
  end
  return shopping
end

local function getPrivateListings(inspectedShopId)
  local shopping, err = getShopping()
  if not shopping then return nil, err end
  if type(shopping.getVehiclesInShop) ~= 'function' then
    return nil, 'Private seller listings are unavailable.'
  end
  local function readListings()
    local ok, vehicles = pcall(shopping.getVehiclesInShop)
    if not ok then return nil, 'Could not read private seller listings: ' .. tostring(vehicles) end
    if type(vehicles) ~= 'table' then return nil, 'Vehicle shopping returned invalid listings.' end
    return core.normalizePrivateListings(vehicles, inspectedShopId)
  end

  local listings
  listings, err = readListings()
  if not listings then return nil, err end
  if #listings > 0 then return listings end
  if type(shopping.updateVehicleList) ~= 'function' then
    return nil, 'Private seller listings cannot be initialized.'
  end
  local updated, updateError = pcall(shopping.updateVehicleList)
  if not updated then
    return nil, 'Could not initialize private seller listings: ' .. tostring(updateError)
  end
  return readListings()
end

function M.requestState(message, errorMessage, taxiQuote, unavailableShopId)
  local marketplace, err = getMarketplace()
  if not marketplace then return stateWithError(errorMessage and (errorMessage .. ' ' .. err) or err, unavailableShopId) end
  if type(marketplace.getListings) ~= 'function' then
    local message = 'The career marketplace cannot provide listings.'
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message, unavailableShopId)
  end

  local ok, listings = pcall(marketplace.getListings)
  if not ok then
    local message = 'Could not read marketplace listings: ' .. tostring(listings)
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message, unavailableShopId)
  end
  if type(listings) ~= 'table' then
    local message = 'The career marketplace returned invalid listings.'
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message, unavailableShopId)
  end

  local inspection = getInspectionState()
  local privateListings, shoppingError = getPrivateListings(inspection.shopId)
  local state = {
    available = true,
    listings = core.normalizeListings(listings),
    privateListings = privateListings or {},
    shoppingError = shoppingError,
    message = message,
    taxiQuote = taxiQuote,
    unavailableShopId = unavailableShopId,
    inspection = inspection
  }
  if errorMessage then state.error = errorMessage end
  triggerState(state)
  return state
end

local function validId(value)
  local id = tonumber(value)
  if not id or id <= 0 or id ~= math.floor(id) or id == math.huge then return nil end
  return id
end

local function actionError(message, refreshListings, unavailableShopId)
  if log then log('E', 'beamMarketplace', tostring(message)) end
  if refreshListings then return M.requestState(nil, message, nil, unavailableShopId) end
  return stateWithError(message, unavailableShopId)
end

function M.action(action, inventoryId, offerId)
  local listingId = validId(inventoryId)
  local requestedOfferId = validId(offerId)
  if (action ~= 'accept' and action ~= 'decline') or not listingId or not requestedOfferId then
    return actionError('Invalid offer action.')
  end

  local marketplace, err = getMarketplace()
  if not marketplace then return actionError(err, false) end
  if type(marketplace.findVehicleListing) ~= 'function' then
    return actionError('The career marketplace cannot look up vehicle listings.', false)
  end

  local ok, listing = pcall(marketplace.findVehicleListing, listingId)
  if not ok then
    return actionError('Could not look up the vehicle listing: ' .. tostring(listing))
  end
  if not core.findOfferIndex(listing, requestedOfferId) then
    return M.requestState('The offer is no longer available.')
  end

  local actionFunction = action == 'accept' and marketplace.acceptOffer or marketplace.declineOffer
  if type(actionFunction) ~= 'function' then
    return actionError('The career marketplace does not support this offer action.', false)
  end
  local completed, result = pcall(actionFunction, listingId, requestedOfferId)
  if not completed then
    return actionError('An error occurred while attempting to ' .. action .. ' the offer. ' ..
      'It may have been partially processed; check your inventory and balance before retrying. Details: ' ..
      tostring(result), true)
  end
  if result == false then
    return actionError('The offer could not be processed; listings were refreshed.', true)
  end

  return M.requestState(action == 'accept' and 'Offer accepted.' or 'Offer declined.')
end

local function validateShoppingVehicle(shopping, shopId)
  if not career_modules_permissions or type(career_modules_permissions.getStatusForTag) ~= 'function' then
    return nil, 'Vehicle shopping permissions are unavailable.'
  end
  local ok, permission = pcall(career_modules_permissions.getStatusForTag, 'vehicleShopping')
  if not ok or type(permission) ~= 'table' then
    return nil, 'Could not check vehicle shopping permissions: ' .. tostring(permission)
  end
  if not permission.allow then return nil, 'Vehicle shopping is currently unavailable.' end

  if type(shopping.getVehicleInfoByShopId) ~= 'function' then
    return nil, 'The vehicle shopping lookup is unavailable.'
  end
  local found, vehicle = pcall(shopping.getVehicleInfoByShopId, shopId)
  if not found then return nil, 'Could not look up the vehicle: ' .. tostring(vehicle) end
  local inspection = getInspectionState()
  if inspection.error then return nil, inspection.error end
  if not core.privateListingAvailable(vehicle, nil, inspection.shopId) then
    return nil, 'This private listing is no longer available.', true
  end
  if not gameplay_parking or type(gameplay_parking.getParkingSpots) ~= 'function' then
    return nil, 'Vehicle parking locations are unavailable.'
  end
  local spotsOk, spots = pcall(gameplay_parking.getParkingSpots)
  if not spotsOk or type(spots) ~= 'table' or type(spots.byName) ~= 'table' then
    return nil, 'Could not read vehicle parking locations: ' .. tostring(spots)
  end
  local spot = type(vehicle.parkingSpotName) == 'string' and spots.byName[vehicle.parkingSpotName] or nil
  if not spot or not spot.pos then return nil, 'The vehicle location is unavailable.' end
  return spot
end

function M.shoppingAction(action, shopId, confirmedFare)
  local id = tonumber(shopId)
  if (action ~= 'route' and action ~= 'quote' and action ~= 'taxi') or
      not finiteNumber(id) or id < 0 or id ~= math.floor(id) then
    return actionError('Invalid private listing action.', true)
  end
  local marketplace, err = getMarketplace()
  if not marketplace then return actionError(err, false) end
  local shopping
  shopping, err = getShopping()
  if not shopping then return actionError(err, true) end
  local spot, unavailable
  spot, err, unavailable = validateShoppingVehicle(shopping, id)
  if not spot then return actionError(err, true, unavailable and id or nil) end

  if action == 'quote' or action == 'taxi' then
    if not career_modules_quickTravel or type(career_modules_quickTravel.getPriceForQuickTravel) ~= 'function'
        or not career_modules_payment or type(career_modules_payment.canPay) ~= 'function' then
      return actionError('Taxi pricing or payment is unavailable.', true)
    end
    local priced, fare = pcall(career_modules_quickTravel.getPriceForQuickTravel, spot.pos)
    if not priced or not finiteNumber(fare) or fare < 0 then
      return actionError('Could not calculate the taxi fare: ' .. tostring(fare), true)
    end
    local checked, canPay = pcall(career_modules_payment.canPay, {money = {amount = fare}})
    if not checked or type(canPay) ~= 'boolean' then
      return actionError('Could not check taxi payment: ' .. tostring(canPay), true)
    end
    if not canPay then return actionError('You cannot afford the taxi fare.', true) end
    if action == 'quote' then return M.requestState(nil, nil, {id = id, fare = fare}) end
    if not finiteNumber(confirmedFare) or confirmedFare < 0 then
      return actionError('Invalid taxi fare confirmation.', true)
    end
    if confirmedFare ~= fare then
      return M.requestState('The taxi fare changed. Please confirm the new estimate.', nil, {id = id, fare = fare})
    end
  end

  local start = action == 'route' and shopping.showVehicle or shopping.quickTravelToVehicle
  if type(start) ~= 'function' then return actionError('This vehicle action is unavailable.', true) end
  local started, result = pcall(start, id)
  if not started then
    return actionError('Could not start the vehicle inspection: ' .. tostring(result), true)
  end
  if result == false then return actionError('The vehicle inspection could not be started.', true) end
  if action == 'route' then
    pendingRouteId = id
    pendingRouteSeconds = 0
  end
  return M.requestState(action == 'route' and 'Starting vehicle inspection and setting route.' or 'Starting taxi to vehicle.')
end

function M.onUpdate(dtReal)
  if not career_career or type(career_career.isActive) ~= 'function' or not career_career.isActive() then
    pendingRouteId = nil
    pendingRouteSeconds = 0
    lastInspection = nil
    inspectionCheckSeconds = 0
    return
  end
  inspectionCheckSeconds = inspectionCheckSeconds + dtReal
  if pendingRouteId ~= nil then pendingRouteSeconds = pendingRouteSeconds + dtReal end
  if inspectionCheckSeconds < 0.5 then return end
  inspectionCheckSeconds = 0
  local inspection = getInspectionState()
  if pendingRouteId ~= nil and pendingRouteSeconds >= 30 then
    local message = 'Vehicle inspection did not start. Check the game before retrying.'
    if log then log('E', 'beamMarketplace', message) end
    pendingRouteId = nil
    pendingRouteSeconds = 0
    inspection.pendingShopId = nil
    inspection.error = message
  end
  if not lastInspection or inspection.shopId ~= lastInspection.shopId or
      inspection.pendingShopId ~= lastInspection.pendingShopId or inspection.error ~= lastInspection.error then
    lastInspection = inspection
    if guihooks and type(guihooks.trigger) == 'function' then
      guihooks.trigger('MarketplaceInspectionState', inspection)
    end
  end
end

function M.cancelPendingRoute()
  if pendingRouteId == nil then return end
  pendingRouteId = nil
  pendingRouteSeconds = 0
  lastInspection = getInspectionState()
  if guihooks and type(guihooks.trigger) == 'function' then
    guihooks.trigger('MarketplaceInspectionState', lastInspection)
  end
end

return M
