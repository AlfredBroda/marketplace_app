local M = {}
local core = require('beamMarketplace/core')

local function triggerState(state)
  if guihooks and type(guihooks.trigger) == 'function' then
    guihooks.trigger('MarketplaceState', state)
  end
end

local function stateWithError(message)
  local state = {available = false, listings = {}, error = message}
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

function M.requestState(message, errorMessage)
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

  local state = {
    available = true,
    listings = core.normalizeListings(listings),
    message = message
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

return M
