-- Pandoc 3.x：仅负责规范图表的前后间距和说明样式。
-- paper-format.lua 已将标准 Markdown 手工题注转换为 Figure/Table。

local NOTE_PREFIXES = {"资料来源", "数据来源", "图片来源", "图源", "来源", "备注", "注意", "说明", "图注", "表注", "注", "Source", "Note", "source", "note"}

local function is_note(block)
  if not block or (block.t ~= "Para" and block.t ~= "Plain") then return false end
  local text = pandoc.utils.stringify(block.content):gsub("^%s+", ""):gsub("%s+$", "")
  for _, prefix in ipairs(NOTE_PREFIXES) do
    if text:sub(1, #prefix) == prefix then
      local rest = text:sub(#prefix + 1):gsub("^%s+", "")
      if rest:sub(1, 1) == ":" or rest:sub(1, 3) == "：" then return true end
    end
  end
  return text:match("^注%s*%d+%s*：") ~= nil or text:match("^注%s*%d+%s*:") ~= nil
end

local function protected(block)
  return block.t == "Div" and (block.attributes["custom-style"] or block.classes:includes("no-float-spacing") or block.classes:includes("no-paper-format"))
end

-- 纯图表 Div 作为一个整体，最后一个图表的类型决定外部说明样式。
local function float_kind(block)
  if not block then return nil end
  if block.t == "Table" then return "Table" end
  if block.t == "Figure" then return "Figure" end
  if block.t ~= "Div" or protected(block) then return nil end
  local kind
  for _, child in ipairs(block.content) do
    local child_kind = float_kind(child)
    if child_kind then kind = child_kind elseif not is_note(child) then return nil end
  end
  return kind
end

local function ends_in_note(block)
  if is_note(block) then return true end
  return block and block.t == "Div" and not protected(block) and #block.content > 0 and ends_in_note(block.content[#block.content])
end

local function styled(block, name)
  return pandoc.Div({block}, pandoc.Attr("", {}, {["custom-style"] = name}))
end

local function process_blocks(blocks)
  local group_start, group_end, note_styles = {}, {}, {}
  for i, block in ipairs(blocks) do
    local kind = float_kind(block)
    if kind then
      group_start[i] = true
      if not ends_in_note(block) then
        if is_note(blocks[i+1]) then
          -- 有说明时仅使用说明的段前/段后间距，不再应用 After Float。
          note_styles[i+1] = kind .. " Note"
        else
          group_end[i] = true
        end
      end
    end
  end

  local result = pandoc.Blocks({})
  for i, block in ipairs(blocks) do
    if block.t == "Div" and not protected(block) then block.content = process_blocks(block.content) end
    local style = note_styles[i]
    if not style and block.t == "Para" and not is_note(block) then
      local before, after = group_start[i+1], group_end[i-1]
      if before and after then style = "Between Floats" elseif before then style = "Before Float" elseif after then style = "After Float" end
    end
    result:insert(style and styled(block, style) or block)
  end
  return result
end

function Pandoc(doc)
  if not FORMAT:match("^docx") then return nil end
  doc.blocks = process_blocks(doc.blocks)
  return doc
end
