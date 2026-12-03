local M = {}
local core = require('beamMarketplace/core')

local function triggerState(state)
  if guihooks and type(guihooks.trigger) == 'function' then
    guihooks.trigger('MarketplaceState', state)
  end
end

local function stateWithError(message)
  local state = {available = false, listings = {}, privateListings = {}, error = message}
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

local function getPrivateListings()
  local shopping, err = getShopping()
  if not shopping then return nil, err end
  if type(shopping.getVehiclesInShop) ~= 'function' then
    return nil, 'Private seller listings are unavailable.'
  end
  local ok, vehicles = pcall(shopping.getVehiclesInShop)
  if not ok then return nil, 'Could not read private seller listings: ' .. tostring(vehicles) end
  if type(vehicles) ~= 'table' then return nil, 'Vehicle shopping returned invalid listings.' end
  return core.normalizePrivateListings(vehicles)
end

function M.requestState(message, errorMessage, taxiQuote)
  local marketplace, err = getMarketplace()
  if not marketplace then return stateWithError(errorMessage and (errorMessage .. ' ' .. err) or err) end
  if type(marketplace.getListings) ~= 'function' then
    local message = 'The career marketplace cannot provide listings.'
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message)
  end

  local ok, listings = pcall(marketplace.getListings)
  if not ok then
    local message = 'Could not read marketplace listings: ' .. tostring(listings)
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message)
  end
  if type(listings) ~= 'table' then
    local message = 'The career marketplace returned invalid listings.'
    return stateWithError(errorMessage and (errorMessage .. ' ' .. message) or message)
  end

  local privateListings, shoppingError = getPrivateListings()
  local state = {
    available = true,
    listings = core.normalizeListings(listings),
    privateListings = privateListings or {},
    shoppingError = shoppingError,
    message = message,
    taxiQuote = taxiQuote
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

local function actionError(message, refreshListings)
  if log then log('E', 'beamMarketplace', tostring(message)) end
  if refreshListings then return M.requestState(nil, message) end
  return stateWithError(message)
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

local function finiteNumber(value)
  return type(value) == 'number' and value == value and math.abs(value) < math.huge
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
  if type(vehicle) ~= 'table' or vehicle.sellerId ~= 'private' or
      (finiteNumber(vehicle.soldViewCounter) and vehicle.soldViewCounter > 0) or
      (not vehicle.staticOffer and finiteNumber(vehicle.generationTime) and finiteNumber(vehicle.offerTTL)
        and os.time() - vehicle.generationTime > vehicle.offerTTL) then
    return nil, 'This private listing is no longer available.'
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
  local spot
  spot, err = validateShoppingVehicle(shopping, id)
  if not spot then return actionError(err, true) end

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
  return M.requestState(action == 'route' and 'Starting vehicle inspection and setting route.' or 'Starting taxi to vehicle.')
end

return M
