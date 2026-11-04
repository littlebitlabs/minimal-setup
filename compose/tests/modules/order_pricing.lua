-- order_pricing: tier discounts and order totals for the sample shop data (customers, orders, order_items).
local M = {}

local DISCOUNT = { bronze = 0, silver = 0.05, gold = 0.10 }

-- discount rate for a customer tier; an unknown tier gets none
function M.discount_for_tier(tier)
  return DISCOUNT[string.lower(tier or "")] or 0
end

-- quantity * unit price, rounded to cents
function M.line_total(quantity, unit_price)
  return math.floor(quantity * unit_price * 100 + 0.5) / 100
end

-- items: an array of { quantity = n, unit_price = p }; returns subtotal, discount, total
function M.order_total(items, tier)
  local subtotal = 0
  for _, item in ipairs(items or {}) do
    subtotal = subtotal + M.line_total(item.quantity, item.unit_price)
  end
  local discount = math.floor(subtotal * M.discount_for_tier(tier) * 100 + 0.5) / 100
  return subtotal, discount, subtotal - discount
end

return M
