local pricing = require("order_pricing")

function min_main()
  local subtotal, discount, total = pricing.order_total(input.items, input.tier)
  return { tier = input.tier, subtotal = subtotal, discount = discount, total = total }
end
