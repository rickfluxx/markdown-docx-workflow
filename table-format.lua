-- Pandoc 3.x：DOCX 三线表的自适应列宽与对齐。
-- 通过 reference.docx 控制边框、字体、行距和其他 Word 样式。

local MIN_TABLE_WIDTH = 0.75      -- 自适应表格至少占正文宽度的 75%
local MAX_TABLE_WIDTH = 1.00      -- 最多占正文宽度的 100%
local FULL_WIDTH_UNITS = 44       -- 约对应 15.5 cm 版心、10 磅表格字体
local MIN_COLUMN_SHARE = 0.10    -- 普通列最小占表格宽度的比例
local MAX_COLUMN_SHARE = 0.65    -- 普通列最大占表格宽度的比例
local FORMAT_MERGED_TABLES = false -- 默认保留合并表布局，可显式启用自适应
local KEEP_EXPLICIT_WIDTHS = true -- 保留非 Markdown 输入中已有的明确列宽
local RECALCULATE_MARKDOWN_WIDTHS = true -- Markdown 普通表格默认按内容重新计算；显式保留使用 .keep-table-widths
local CENTER_NUMERIC = true       -- 将纯数值列统一居中
local ALIGN_HEADERS_WITH_COLUMNS = true -- 表头与所属数据列的对齐方式一致
local SHORT_TEXT_LIMIT = 6        -- 未指定对齐的短文字列居中阈值（汉字宽度）
local COLUMN_PADDING = 2          -- 列宽分配时为每列预留的空间
local MAX_CONTENT_WIDTH = 30      -- 限制极长单元格对列宽的影响

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- 汉字、全角字符较宽，普通拉丁字符较窄；按单元格最长一行估计。
local function text_width(text)
  local longest = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local width = 0
    for _, codepoint in utf8.codes(line) do
      if codepoint < 128 then
        width = width + 0.55
      elseif codepoint >= 0x300 and codepoint <= 0x36F then
        -- 组合附加符号不额外占宽。
      elseif (codepoint >= 0x2E80 and codepoint <= 0xA4CF) or (codepoint >= 0xAC00 and codepoint <= 0xD7A3) or (codepoint >= 0xF900 and codepoint <= 0xFAFF) or (codepoint >= 0xFF01 and codepoint <= 0xFF60) or codepoint >= 0x20000 then
        width = width + 1
      else
        width = width + 0.65
      end
    end
    longest = math.max(longest, width)
  end
  return longest
end

local function is_missing(text)
  return text == "" or text == "-" or text == "—" or text == "–" or text:upper() == "N/A"
end

local function is_number(text)
  text = trim(text):gsub("−", "-"):gsub("％", "%%"):gsub("%%$", "")
  if text:match("^%(%s*.+%s*%)$") then
    text = "-" .. trim(text:sub(2, -2))
  end
  if text:find(",", 1, true) then
    local integer, suffix = text:match("^[+-]?(%d[%d,]*)(.*)$")
    if not integer or not integer:match("^%d%d?%d?,%d%d%d") or integer:find(",,", 1, true) or suffix:find(",", 1, true) then
      return false
    end
    for group in integer:gmatch(",(%d+)") do
      if #group ~= 3 then
        return false
      end
    end
    if integer:sub(-1) == "," then
      return false
    end
    text = text:gsub(",", "")
  end
  if not text:match("^[+-]?[%d%.]+[eE]?[+-]?%d*$") then
    return false
  end
  return tonumber(text) ~= nil
end

local function collect_rows(tbl)
  local rows = {}
  local section = 0
  local function add(section_rows, header, new_section)
    if new_section then section = section + 1 end
    for _, row in ipairs(section_rows) do
      rows[#rows + 1] = { row = row, header = header, section = section }
    end
  end
  add(tbl.head.rows, true, true)
  for _, body in ipairs(tbl.bodies) do
    add(body.head, true, true)
    add(body.body, false, false)
  end
  add(tbl.foot.rows, false, true)
  return rows
end

-- 对跨行单元格维护占用网格；每个表区重新计算。
local function locate_cells(rows, n, allow_merged)
  local occupied = {}
  local last_section = nil
  for _, entry in ipairs(rows) do
    if entry.section ~= last_section then
      occupied = {}
      last_section = entry.section
    end
    local column = 1
    entry.columns = {}
    for _, cell in ipairs(entry.row.cells) do
      while (occupied[column] or 0) > 0 do
        column = column + 1
      end
      if column + cell.col_span - 1 > n then return false end
      if not allow_merged and (cell.row_span ~= 1 or cell.col_span ~= 1) then return false end
      entry.columns[#entry.columns + 1] = column
      for i = column, column + cell.col_span - 1 do
        if (occupied[i] or 0) > 0 then return false end
        occupied[i] = cell.row_span
      end
      column = column + cell.col_span
    end
    for i = 1, n do
      if (occupied[i] or 0) == 0 then return false end
      occupied[i] = occupied[i] - 1
    end
  end
  return true
end

local function proportional_widths(columns, total_weight)
  local n = #columns
  local minimum = math.min(MIN_COLUMN_SHARE, 0.70 / n)
  local maximum = math.max(MAX_COLUMN_SHARE, 1 / n)
  local low, high = 0, 1 / COLUMN_PADDING
  for _ = 1, 48 do
    local scale = (low + high) / 2
    local sum = 0
    for _, column in ipairs(columns) do
      sum = sum + math.max(minimum, math.min(maximum, column.weight * scale))
    end
    if sum < 1 then low = scale else high = scale end
  end
  local target = math.max(MIN_TABLE_WIDTH, math.min(MAX_TABLE_WIDTH, total_weight / FULL_WIDTH_UNITS))
  local widths = {}
  for i, column in ipairs(columns) do
    widths[i] = target * math.max(minimum, math.min(maximum, column.weight * (low + high) / 2))
  end
  return widths
end

local function is_markdown_input()
  local markdown_extensions = {md=true, markdown=true, mkd=true, mkdn=true, mdown=true, mdtext=true, txt=true}
  for _, filename in ipairs(PANDOC_STATE.input_files) do
    local extension = filename:lower():match("%.([a-z0-9]+)$")
    if extension and not markdown_extensions[extension] then return false end
  end
  return true
end

local function format_table(tbl)
  if tbl.classes:includes("no-table-format") then
    return nil
  end

  local colspecs = tbl.colspecs
  local n = #colspecs
  if n == 0 then
    return nil
  end

  local rows = collect_rows(tbl)
  local columns = {}
  for i = 1, n do
    columns[i] = { width = 0, body_width = 0, count = 0, numeric = 0 }
  end

  if not locate_cells(rows, n, FORMAT_MERGED_TABLES or tbl.classes:includes("adaptive-table")) then return nil end

  for _, entry in ipairs(rows) do
    for i, cell in ipairs(entry.row.cells) do
      local first = entry.columns[i]
      local text = trim(pandoc.utils.stringify(cell.contents))
      local width = text_width(text)
      for j = first, first + cell.col_span - 1 do
        columns[j].width = math.max(columns[j].width, width / cell.col_span)
      end
      local column = columns[first]
      if cell.col_span == 1 and not entry.header and not is_missing(text) then
        column.body_width = math.max(column.body_width, width)
        column.count = column.count + 1
        if is_number(text) then
          column.numeric = column.numeric + 1
        end
      end
    end
  end

  local has_explicit_width = false
  local total_weight = 0
  for i, column in ipairs(columns) do
    local width = colspecs[i][2]
    if type(width) == "number" and width > 0 then
      has_explicit_width = true
    end
    column.weight = COLUMN_PADDING + math.min(column.width, MAX_CONTENT_WIDTH)
    total_weight = total_weight + column.weight
  end
  -- 管道表的分隔符含冒号或不同数量的短横线时，Pandoc 可能推断非等宽比例。
  -- AST 无法区分推断比例与人工设计；Markdown 默认自适应，明确保留以类标记为准。
  local recalculate = RECALCULATE_MARKDOWN_WIDTHS and is_markdown_input()
  local keep_widths = tbl.classes:includes("keep-table-widths") or (KEEP_EXPLICIT_WIDTHS and has_explicit_width and not recalculate)
  local widths = proportional_widths(columns, total_weight)

  for i, column in ipairs(columns) do
    local alignment = colspecs[i][1]
    if CENTER_NUMERIC and column.count > 0 and column.numeric == column.count then
      alignment = "AlignCenter"
    elseif alignment == "AlignDefault" then
      if column.count > 0 and column.body_width <= SHORT_TEXT_LIMIT then
        alignment = "AlignCenter"
      else
        alignment = "AlignLeft"
      end
    end

    local width = colspecs[i][2]
    if not keep_widths then
      width = widths[i]
    end
    colspecs[i] = { alignment, width }
  end
  tbl.colspecs = colspecs

  if ALIGN_HEADERS_WITH_COLUMNS then
    for _, entry in ipairs(rows) do
      if entry.header then
        for i, cell in ipairs(entry.row.cells) do
          if cell.col_span == 1 then cell.alignment = colspecs[entry.columns[i]][1] end
        end
      end
    end
  end

  return tbl
end

if FORMAT:match("^docx") then
  return {
    {
      traverse = "topdown",
      Div = function(div)
        if div.classes:includes("no-table-format") then
          return div, false
        end
      end,
      Table = format_table
    }
  }
end

return {}
