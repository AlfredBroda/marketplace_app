local M = {}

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
          local expired = offer.expired == true or (finiteNumber(offer.ttl) and offer.ttl <= 0)
          normalized.offers[#normalized.offers + 1] = {
            id = offer.id,
            value = offer.value,
            buyerName = type(buyer) == 'string' and buyer or 'Buyer',
            remainingSeconds = finiteNumber(offer.ttl) and math.max(0, offer.ttl) or nil,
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

function M.findOfferIndex(listing, offerId)
  if type(listing) ~= 'table' or type(listing.offers) ~= 'table' or not finiteNumber(offerId) then return nil end
  for index, offer in ipairs(listing.offers) do
    if type(offer) == 'table' and offer.id == offerId then return index end
  end
end

return M
