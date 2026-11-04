-- text_utils: small string helpers for labels and URLs.
local M = {}

-- "Blue Harbor Co" -> "blue-harbor-co"
function M.slugify(s)
  s = string.lower(s or "")
  s = string.gsub(s, "[^%w]+", "-")
  s = string.gsub(s, "^%-+", "")
  s = string.gsub(s, "%-+$", "")
  return s
end

-- "acme retail" -> "Acme Retail"
function M.title_case(s)
  return (string.gsub(string.lower(s or ""), "(%a)([%w']*)", function(first, rest)
    return string.upper(first) .. rest
  end))
end

-- cut a string to at most n characters, ending with "..." when it was cut
function M.truncate(s, n)
  s = s or ""
  if #s <= n then
    return s
  end
  return string.sub(s, 1, n - 3) .. "..."
end

return M
