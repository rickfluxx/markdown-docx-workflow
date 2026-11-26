-- DOCX 参考文献编号与正文使用真正的 Word 制表符。
-- 在 citeproc 之后执行，同时处理手工编号和自动生成的书目。

local function tab()
  return pandoc.RawInline("openxml", '<w:r><w:tab/></w:r>')
end

local function align_manual(block)
  local inlines = block.content
  local first = inlines[1]
  if not first or first.t ~= "Str" then return block end
  local number, rest = first.text:match("^(%[%d+%])(.*)$")
  if not number then return block end

  local result = pandoc.Inlines({pandoc.Str(number), tab()})
  rest = rest:gsub("^%s+", "")
  if rest ~= "" then result:insert(pandoc.Str(rest)) end
  local index = 2
  if rest == "" then
    while inlines[index] and (inlines[index].t == "Space" or inlines[index].t == "SoftBreak") do index = index + 1 end
    if inlines[index] and inlines[index].t == "RawInline" and inlines[index].format == "openxml" and inlines[index].text:find("<w:tab", 1, true) then index = index + 1 end
  end
  for i = index, #inlines do result:insert(inlines[i]) end
  block.content = result
  return block
end

local function align_citeproc(block)
  local inlines = block.content
  local left, right = inlines[1], inlines[2]
  if not left or not right or left.t ~= "Span" or right.t ~= "Span" or not left.classes:includes("csl-left-margin") or not right.classes:includes("csl-right-inline") then return block end
  local number = pandoc.utils.stringify(left):match("^%s*(%[%d+%])%s*$")
  if not number then return block end

  local result = pandoc.Inlines({pandoc.Str(number), tab()})
  result:extend(right.content)
  for i = 3, #inlines do result:insert(inlines[i]) end
  block.content = result
  return block
end

-- 字段之间允许软换行，但连续的 [n] 文献行必须各自成段。
local function split_manual(block)
  local entries, current = pandoc.Blocks({}), pandoc.Inlines({})
  local function flush()
    if #current > 0 then entries:insert(align_manual(pandoc.Para(current))) end
    current = pandoc.Inlines({})
  end
  for i, inline in ipairs(block.content) do
    local next_inline = block.content[i+1]
    if (inline.t == "SoftBreak" or inline.t == "LineBreak") and next_inline and next_inline.t == "Str" and next_inline.text:match("^%[%d+%]") then
      flush()
    else
      current:insert(inline)
    end
  end
  flush()
  return entries
end

local function format_bibliography(div)
  local manual = div.attributes["custom-style"] == "Bibliography"
  local generated = div.classes:includes("csl-entry")
  if not manual and not generated then return nil end
  local content = pandoc.Blocks({})
  for _, block in ipairs(div.content) do
    if block.t == "Para" or block.t == "Plain" then
      if generated then content:insert(align_citeproc(block)) else content:extend(split_manual(block)) end
    else
      content:insert(block)
    end
  end
  div.content = content
  return div
end

if FORMAT:match("^docx") then
  return {{Div = format_bibliography}}
end

return {}
