local M = {}

local defaultOfferTTL = 500 -- BeamNG 0.40.6 marketplace fallback for offers without a TTL.

local function finiteNumber(value)
  return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function translatedName(value)
  local name, context = value, nil
  if type(value) == 'table' then
    name = value.txt
    context = value.ctx or value.context
  end
  if type(name) ~= 'string' or not name:find('%S') then return 'Listed vehicle' end
  if type(translateLanguage) == 'function' then
    local ok, translated = pcall(translateLanguage, name, context)
    if ok and type(translated) == 'string' and translated:find('%S') then return translated end
  end
  return name
end

function M.normalizeListings(listings)
  local result = {}
  local now = os.time()
  for _, listing in ipairs(type(listings) == 'table' and listings or {}) do
    if type(listing) == 'table' and finiteNumber(listing.id) then
      local normalized = {
        id = listing.id,
        name = translatedName(listing.niceName or listing.name),
        thumbnail = type(listing.thumbnail) == 'string' and listing.thumbnail or nil,
        askingPrice = finiteNumber(listing.value) and listing.value or nil,
        marketValue = finiteNumber(listing.marketValue) and listing.marketValue or nil,
        disabled = listing.disabled == true,
        offers = {}
      }
      for _, offer in ipairs(type(listing.offers) == 'table' and listing.offers or {}) do
        if type(offer) == 'table' and finiteNumber(offer.id) and finiteNumber(offer.value) then
          local buyer = type(offer.buyerPersonality) == 'table' and offer.buyerPersonality.name or nil
          local ttl = offer.ttl == nil and defaultOfferTTL or offer.ttl
          local expiresAt = finiteNumber(offer.timestamp) and finiteNumber(ttl) and offer.timestamp + ttl or nil
          if not finiteNumber(expiresAt) then expiresAt = nil end
          local expired = offer.expired == true or (offer.expiredViewCounter ~= nil and offer.expiredViewCounter ~= false)
            or (finiteNumber(ttl) and ttl <= 0) or (expiresAt ~= nil and expiresAt <= now)
          normalized.offers[#normalized.offers + 1] = {
            id = offer.id,
            value = offer.value,
            buyerName = type(buyer) == 'string' and buyer or 'Buyer',
            expiresAt = expiresAt,
            expired = expired,
            disabled = normalized.disabled or offer.disabled == true or expired
              or offer.negotiationPossible == false
          }
        end
      end
      result[#result + 1] = normalized
    end
  end
  return result
end

function M.privateListingAvailable(vehicle, now, inspectedShopId)
  return type(vehicle) == 'table' and vehicle.sellerId == 'private' and finiteNumber(vehicle.shopId)
    and not (finiteNumber(vehicle.soldViewCounter) and vehicle.soldViewCounter > 0)
    and not (vehicle.shopId ~= inspectedShopId and not vehicle.staticOffer
      and finiteNumber(vehicle.generationTime) and finiteNumber(vehicle.offerTTL)
      and (now or os.time()) - vehicle.generationTime > vehicle.offerTTL)
end

function M.normalizePrivateListings(vehicles, inspectedShopId)
  local result = {}
  local now = os.time()
  for _, vehicle in ipairs(type(vehicles) == 'table' and vehicles or {}) do
    if M.privateListingAvailable(vehicle, now, inspectedShopId) then
      local name = translatedName(vehicle.Name)
      if finiteNumber(vehicle.year) then name = tostring(vehicle.year) .. ' ' .. name end
      result[#result + 1] = {
        id = vehicle.shopId,
        name = name,
        brand = type(vehicle.Brand) == 'string' and vehicle.Brand or nil,
        sellerName = type(vehicle.sellerName) == 'string' and vehicle.sellerName or nil,
        thumbnail = type(vehicle.preview) == 'string' and vehicle.preview or nil,
        askingPrice = finiteNumber(vehicle.Value) and vehicle.Value or nil,
        marketValue = finiteNumber(vehicle.marketValue) and vehicle.marketValue or nil
      }
    end
  end
  return result
end

function M.findOfferIndex(listing, offerId)
  if type(listing) ~= 'table' or type(listing.offers) ~= 'table' or not finiteNumber(offerId) then return nil end
  for index, offer in ipairs(listing.offers) do
    if type(offer) == 'table' and offer.id == offerId then return index end
  end
end

return M
