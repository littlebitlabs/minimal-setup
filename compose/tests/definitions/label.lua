local text = require("text_utils")

function min_main()
  return { slug = text.slugify(input.name), title = text.title_case(input.name), short = text.truncate(input.name, 12) }
end
