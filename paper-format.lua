-- Pandoc 3.x 中文论文规则。与 table-format.lua、figure-spacing.lua 配合。
-- # 是文档标题，转换时使用 --shift-heading-level-by=-1。

local BODY_WIDTH_CM = 15.5
local MAX_IMAGE_HEIGHT_CM = 21.0
local TOP_HEADING_LEVEL = 2 -- Lua 在 --shift-heading-level-by 生效前读取 Markdown 标题

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function styled(block, name)
  return pandoc.Div({block}, pandoc.Attr("", {}, { ["custom-style"] = name }))
end

local function protected(div)
  return div.attributes["custom-style"] or div.classes:includes("no-paper-format")
end

local function metadata_value(meta, key, fallback)
  if meta[key] == nil then return fallback end
  return pandoc.utils.stringify(meta[key])
end

local function number_from_caption(text, label)
  local number, suffix = text:match("^" .. label .. "%s*([A-Za-z]?%d[%d%.%-]*)(.*)$")
  if not number or (suffix ~= "" and not suffix:match("^%s") and suffix:sub(1, 1) ~= ":" and suffix:sub(1, 3) ~= "：") then return nil end
  return number, number:match("^(.-)%d+$") or "", tonumber(number:match("(%d+)$"))
end

local function caption_text(block)
  return block.caption and trim(pandoc.utils.stringify(block.caption.long)) or ""
end

local function has_manual_caption(block, kind)
  if not block or (block.t ~= "Para" and block.t ~= "Plain") then return false end
  local text = trim(pandoc.utils.stringify(block))
  if not number_from_caption(text, kind) then return false end
  -- 生成约定：独立的简短题名无句末标点；正文使用“如图/见表”等开头。
  for _, mark in ipairs({"。", "！", "？", "；", "!", "?", ";"}) do
    if text:sub(-#mark) == mark then return false end
  end
  return not text:match("%.$")
end

-- 空替代文本的标准 Markdown 图片不生成 Pandoc 原生题注。
local function image_block(block)
  if not block or (block.t ~= "Para" and block.t ~= "Plain") then return nil end
  local images = {}
  for _, item in ipairs(block.content) do
    if item.t == "Image" then
      images[#images + 1] = item
    elseif item.t == "Span" and #item.content == 1 and item.content[1].t == "Image" then
      images[#images + 1] = item.content[1]
    elseif item.t ~= "Space" and item.t ~= "SoftBreak" and item.t ~= "LineBreak" then
      return nil
    end
  end
  return #images > 0 and images or nil
end

local function float_kind(block)
  if not block then return nil end
  if block.t == "Table" then return "table" end
  if block.t == "Figure" or image_block(block) then return "figure" end
end

local function float_label(kind)
  return kind == "table" and "表" or "图"
end

local function manual_caption(text_block)
  return pandoc.Caption({pandoc.Plain(text_block.content)})
end

local REF_PREFIX = {figure="fig:", table="tbl:", equation="eq:"}
local SPECIAL_HEADINGS = {
  ["摘要"]="abstract", ["中文摘要"]="abstract", ["英文摘要"]="abstract", abstract="abstract", chineseabstract="abstract", englishabstract="abstract",
  ["摘要（中文）"]="abstract", ["摘要（英文）"]="abstract", ["摘要(中文)"]="abstract", ["摘要(英文)"]="abstract",
  ["参考文献"]="bibliography", references="bibliography", bibliography="bibliography",
  ["致谢"]="nonchapter", acknowledgments="nonchapter", acknowledgements="nonchapter",
  ["目录"]="contents", contents="contents", tableofcontents="contents"
}

local function heading_token(title)
  return title:match("^(%S+)%s+(.+)$")
end

local function special_heading(title)
  local kind = SPECIAL_HEADINGS[title:gsub("%s+", ""):lower()]
  if kind then return kind end
  local number, name = heading_token(title)
  if number and number:match("^%d[%d%.]*$") then return SPECIAL_HEADINGS[name:gsub("%s+", ""):lower()], number end
end

local function appendix_heading(title, block)
  local lower = title:lower()
  if not title:match("^附录") and not lower:match("^appendix%f[%A]") and not block.classes:includes("appendix") then return false end
  local letter = title:match("^附录%s*([A-Za-z])%f[^A-Za-z]") or lower:match("^appendix%s*([a-z])%f[^a-z]")
  local canonical = title:match("^附录 [A-Z] .+$") or title:match("^Appendix [A-Z] .+$")
  return true, letter and letter:upper(), canonical ~= nil
end

local function insert_caption_prefix(block, label)
  local caption = block.caption
  if #caption.long == 0 then
    caption.long = pandoc.Blocks({pandoc.Plain({pandoc.Str(label)})})
  else
    local first = caption.long[1]
    if first.t ~= "Plain" and first.t ~= "Para" then return end
    first.content:insert(1, pandoc.Space())
    first.content:insert(1, pandoc.Str(label))
    caption.long[1] = first
  end
  block.caption = caption
end

local function dimension_cm(value, base)
  if not value then return nil end
  local amount, unit = value:match("^%s*([%d.]+)%s*([%a%%]*)%s*$")
  amount = tonumber(amount)
  if not amount or amount <= 0 then return nil end
  if unit == "%" then return amount * base / 100 end
  local conversion = { cm=1, mm=0.1, ['in']=2.54, pt=2.54/72, px=2.54/96, ['']=2.54/96 }
  return conversion[unit] and amount * conversion[unit] or nil
end

-- 仅缩小超出版心的图片，优先保持用户指定尺寸与原始宽高比。
local function limit_image(img)
  if img.classes:includes("no-image-limit") or img.src:match("^%a[%w+.-]*://") or img.src:match("^data:") then return nil end
  local ok, size = pcall(function()
    local _, bytes = pandoc.mediabag.fetch(img.src)
    return pandoc.image.size(bytes)
  end)
  if not ok or not size or not size.height or not size.width or size.width <= 0 or size.height <= 0 then return nil end
  local natural_w = size.width * 2.54 / (size.dpi_horz or 96)
  local natural_h = size.height * 2.54 / (size.dpi_vert or 96)
  if natural_w <= 0 or natural_h <= 0 then return nil end
  local width = dimension_cm(img.attributes.width, BODY_WIDTH_CM)
  local height = dimension_cm(img.attributes.height, MAX_IMAGE_HEIGHT_CM)
  if width and not height then height = width * natural_h / natural_w end
  if height and not width then width = height * natural_w / natural_h end
  width, height = width or natural_w, height or natural_h
  local factor = math.min(1, BODY_WIDTH_CM / width, MAX_IMAGE_HEIGHT_CM / height)
  if factor < 1 then
    img.attributes.width = string.format("%.3fcm", width * factor)
    img.attributes.height = string.format("%.3fcm", height * factor)
    return img
  end
end

local function page_break()
  return pandoc.RawBlock("openxml", '<w:p><w:r><w:br w:type="page"/></w:r></w:p>')
end

local function tab()
  return pandoc.RawInline("openxml", '<w:r><w:tab/></w:r>')
end

function Pandoc(doc)
  if not FORMAT:match("^docx") then return nil end
  if PANDOC_WRITER_OPTIONS.table_of_contents then error("目录已禁用，请移除 --toc 或 --table-of-contents 参数。") end
  if PANDOC_WRITER_OPTIONS.number_sections then error("章节编号由 Markdown 提供，请移除 --number-sections 或 -N 参数。") end
  local numbering_mode = metadata_value(doc.meta, "caption-numbering", "chapter")
  local caption_numbers = numbering_mode ~= "none"
  local caption_check = metadata_value(doc.meta, "caption-check", "true") ~= "false"
  local equation_mode = metadata_value(doc.meta, "equation-numbering", "labelled")
  local chapter_breaks = metadata_value(doc.meta, "chapter-page-breaks", "false") == "true"
  local counters = { figure={}, table={}, equation={} }
  local reserved = { figure={}, table={}, equation={} }
  local refs = {}
  local used_ids, bookmark_count = {}, 0
  local seen_captions = { figure={}, table={} }
  local caption_positions = { figure={}, table={} }
  local manual_references = { figure={}, table={} }
  local chapter, appendix, chapter_order, appendix_order = nil, nil, 0, 0
  local heading_root, heading_counts = nil, {}
  local seen_heading_numbers, title_count = {}, 0
  local section_kind = nil
  local section_level = 0
  local chapter_seen = false

  -- Word 书签使用短 ASCII 名称，保留源 Markdown 标识符与书签的映射。
  local function reserve_id(element)
    if element.identifier and element.identifier ~= "" then used_ids[element.identifier] = true end
  end
  doc:walk({Header=reserve_id, Div=reserve_id, Figure=reserve_id, Table=reserve_id, Image=reserve_id, Span=reserve_id, CodeBlock=reserve_id, Code=reserve_id, Link=reserve_id})

  local function prefix()
    if appendix then return appendix end
    if numbering_mode == "chapter" and chapter then return chapter .. "-" end
    return ""
  end

  local function heading_warn(message)
    pandoc.log.warn("[标题校验] " .. message)
  end

  local function record_heading_number(number)
    if not number then return end
    if seen_heading_numbers[number] then heading_warn("标题编号 " .. number .. " 重复；保留原文。") end
    seen_heading_numbers[number] = true
  end

  local function set_heading_root(root)
    heading_root, heading_counts = root, {}
    record_heading_number(root)
  end

  local function begin_chapter(title)
    chapter_order = chapter_order + 1
    local expected = tostring(chapter_order)
    local token = heading_token(title)
    local explicit = token and token:match("^[1-9]%d*$")
    if not explicit then
      heading_warn("“" .. title .. "”缺少规范的一级标题编号，预期 " .. expected .. "；保留原文，图表及公式暂按出现顺序编号。")
    elseif explicit ~= expected then
      heading_warn("“" .. title .. "”的章节编号与顺序不符，预期 " .. expected .. "；保留并使用原编号。")
    end
    chapter, appendix = explicit or expected, nil
    set_heading_root(chapter)
  end

  local function begin_appendix(title, letter, canonical)
    appendix_order = appendix_order + 1
    local expected = appendix_order <= 26 and string.char(64 + appendix_order) or nil
    if not letter or not canonical then
      heading_warn("“" .. title .. "”附录标题格式不规范，应为“附录 " .. (expected or "A") .. " 名称”；保留原文。")
    end
    if letter and letter ~= expected then
      heading_warn("“" .. title .. "”的附录编号与顺序不符，预期 " .. (expected or "A–Z") .. "；保留并使用原编号。")
    end
    chapter, appendix = nil, letter or expected
    set_heading_root(appendix)
  end

  local function validate_subheading(title, level)
    if not heading_root then
      heading_warn("“" .. title .. "”缺少所属正文或附录的一级标题；保留原文。")
      return
    end
    local depth = level - TOP_HEADING_LEVEL + 1
    local expected, skipped = heading_root, false
    for i = 2, depth - 1 do
      if not heading_counts[i] then skipped = true end
      expected = expected .. "." .. (heading_counts[i] or 1)
    end
    heading_counts[depth] = (heading_counts[depth] or 0) + 1
    for i = depth + 1, 9 do heading_counts[i] = nil end
    expected = expected .. "." .. heading_counts[depth]
    if skipped then heading_warn("“" .. title .. "”跳过了上一级标题；保留原文。") end
    local actual = heading_token(title)
    if actual and (actual:match("^%d[%d%.]*$") or actual:match("^[A-Z]%.[%d%.]+$")) then record_heading_number(actual) end
    if actual ~= expected then heading_warn("“" .. title .. "”标题编号与层级或顺序不符，预期 " .. expected .. "；保留原编号。") end
  end

  local function warn(message)
    if caption_check then pandoc.log.warn("[图表校验] " .. message) end
  end

  local function normalized_number(number)
    return number:upper():gsub("%.", "-")
  end

  local function record_caption(kind, number, manual)
    local label, p = float_label(kind), prefix()
    local position = (caption_positions[kind][p] or 0) + 1
    caption_positions[kind][p] = position
    local expected = p .. position
    local key = normalized_number(number)
    if seen_captions[kind][key] then warn(label .. " " .. number .. " 编号重复。") end
    seen_captions[kind][key] = true
    if manual and numbering_mode ~= "none" and key ~= expected then warn(label .. " " .. number .. " 与章节/顺序不符，预期 " .. label .. " " .. expected .. "；保留原编号。") end
  end

  local function collect_references(block)
    if not caption_check then return end
    local readable = block:walk({Code = function() return pandoc.Str("") end, Math = function() return pandoc.Str("") end, Cite = function() return pandoc.Str("") end})
    local text = pandoc.utils.stringify(readable)
    for _, kind in ipairs({"figure", "table"}) do
      local label = float_label(kind)
      for number, after in text:gmatch(label .. "%s*([A-Za-z]?%d[%d%.%-]*)()") do
        if not text:sub(after, after):match("[A-Za-z0-9_]") then
          number = number:gsub("[%.%-]+$", "")
          manual_references[kind][normalized_number(number)] = true
        end
      end
    end
  end

  local function allocate(kind)
    local p = prefix()
    local number
    repeat
      counters[kind][p] = (counters[kind][p] or 0) + 1
      number = p .. counters[kind][p]
    until not reserved[kind][kind == "equation" and number or normalized_number(number)]
    return number
  end

  local function reserve_captions(blocks)
    for i, block in ipairs(blocks) do
      if block.t == "Div" and not protected(block) then
        reserve_captions(block.content)
      elseif float_kind(block) then
        local kind = float_kind(block)
        local label = float_label(kind)
        local text = caption_text(block)
        local offset = kind == "table" and -1 or 1
        local adjacent = blocks[i+offset]
        if text == "" and has_manual_caption(adjacent, label) then text = trim(pandoc.utils.stringify(adjacent)) end
        local number = number_from_caption(text, label)
        if number then reserved[kind][normalized_number(number)] = true end
      elseif block.t == "Para" and #block.content == 1 then
        local inline = block.content[1]
        if inline.t == "Math" and inline.mathtype == "DisplayMath" then
          local tag = inline.text:match("\\tag%s*{([^{}]+)}")
          if tag then reserved.equation[tag] = true end
        end
      end
    end
  end
  reserve_captions(doc.blocks)

  local function remember(kind, p, n)
    if n then
      if kind ~= "equation" then p = normalized_number(p) end
      counters[kind][p] = math.max(counters[kind][p] or 0, n)
    end
  end

  local function register(kind, id, text, anchor)
    if id and id:sub(1, #REF_PREFIX[kind]) == REF_PREFIX[kind] then
      if refs[id] then error("Duplicate cross-reference id: " .. id) end
      if not anchor then
        repeat
          bookmark_count = bookmark_count + 1
          anchor = "pandoc_xref_" .. bookmark_count
        until not used_ids[anchor]
        used_ids[anchor] = true
      end
      refs[id] = {text=text, anchor=anchor}
    end
    return anchor
  end

  local function process_caption(block, kind, manual, wrong_side)
    local label = float_label(kind)
    local native = block.t == "Table" or block.t == "Figure"
    local text = caption_text(block)
    local images = not native and image_block(block) or nil
    if images then
      -- 用规范 Figure 结构输出，避免独立图片继承正文缩进。
      block = pandoc.Figure({pandoc.Plain(block.content)}, pandoc.Caption({}))
    end
    if manual then
      block.caption = manual_caption(manual)
      text = trim(pandoc.utils.stringify(manual))
    end
    local number, p, n = number_from_caption(text, label)
    local manual_number = number ~= nil
    if number then
      remember(kind, p, n)
      if manual and trim(text:sub(#label + 1)):match("^[A-Za-z]?%d[%d%.%-]*%s*$") then warn(label .. " " .. number .. " 缺少题注名称。") end
    elseif native and caption_numbers and text ~= "" then
      number = allocate(kind)
      insert_caption_prefix(block, label .. " " .. number)
    end
    if number then
      record_caption(kind, number, manual_number)
      local anchor = register(kind, block.identifier, label .. " " .. number)
      if images then for _, image in ipairs(images) do anchor = register(kind, image.identifier, label .. " " .. number, anchor) end end
      if anchor then block.identifier = anchor end
    elseif wrong_side then
      warn(label .. "题位置错误，应位于" .. (kind == "figure" and "图片下方。" or "表格上方。"))
    elseif text == "" then
      warn("发现无题注的" .. (kind == "figure" and "图片。" or "表格。"))
    end
    return block
  end

  local process_blocks
  process_blocks = function(blocks, top_level)
    local result = pandoc.Blocks({})
    local caption_blocks = {}
    for i, block in ipairs(blocks) do
      local kind = float_kind(block)
      if kind then
        local offset = kind == "table" and -1 or 1
        if has_manual_caption(blocks[i+offset], float_label(kind)) then
          if caption_text(block) == "" then
            caption_blocks[i+offset] = true
          else
            warn(float_label(kind) .. "已有原生题注，相邻段落疑似重复题注；保留原生题注和原段落，请检查 Markdown。")
          end
        end
      end
    end
    local misplaced_captions = {}
    for i, block in ipairs(blocks) do
      local kind = float_kind(block)
      if kind and caption_text(block) == "" then
        local offset = kind == "table" and -1 or 1
        if not caption_blocks[i+offset] and not caption_blocks[i-offset] and has_manual_caption(blocks[i-offset], float_label(kind)) then misplaced_captions[i-offset] = true end
      end
    end
    for i, block in ipairs(blocks) do
      if caption_blocks[i] then
        -- 仅在转换后的图表结构中保留题注，避免重复输出。
      elseif block.t == "Header" and top_level then
        local title = trim(pandoc.utils.stringify(block.content))
        if section_kind and block.level <= section_level then section_kind = nil end
        if block.level < TOP_HEADING_LEVEL then
          title_count = title_count + 1
        else
          local kind, unwanted_number = special_heading(title)
          local is_appendix, letter, canonical = appendix_heading(title, block)
          if kind then
            if block.level ~= TOP_HEADING_LEVEL then heading_warn("“" .. title .. "”应使用无编号一级标题。") end
            if unwanted_number then heading_warn("“" .. title .. "”不应添加章节编号；保留原文。") end
            if kind == "contents" then heading_warn("目录由用户在 Word 中管理，请勿在 Markdown 中生成目录占位。") end
            section_kind, section_level = kind, block.level
            if block.level == TOP_HEADING_LEVEL then
              chapter, appendix, heading_root, heading_counts = nil, nil, nil, {}
            end
            if kind == "abstract" then
              local heading = styled(pandoc.Para(block.content), "Abstract Title")
              heading.identifier = block.identifier
              block = heading
            end
          elseif is_appendix then
            if block.level ~= TOP_HEADING_LEVEL then heading_warn("“" .. title .. "”附录应使用一级标题；保留原层级。") end
            begin_appendix(title, letter, canonical)
          elseif block.level == TOP_HEADING_LEVEL then
            begin_chapter(title)
            if chapter_breaks and chapter_seen then result:insert(page_break()) end
            chapter_seen = true
          elseif not section_kind then
            validate_subheading(title, block.level)
          end
        end
        result:insert(block)
      elseif block.t == "Div" and not protected(block) then
        block.content = process_blocks(block.content, false)
        result:insert(block)
      elseif float_kind(block) then
        local kind = float_kind(block)
        local offset = kind == "table" and -1 or 1
        local adjacent = blocks[i+offset]
        local manual = caption_blocks[i+offset] and adjacent or nil
        local wrong_side = not manual and misplaced_captions[i-offset]
        result:insert(process_caption(block, kind, manual, wrong_side))
      elseif block.t == "Para" then
        local text = trim(pandoc.utils.stringify(block))
        local math = #block.content == 1 and block.content[1].t == "Math" and block.content[1] or nil
        if not caption_blocks[i] and not misplaced_captions[i] and section_kind ~= "bibliography" then collect_references(block) end
        if math and math.mathtype == "DisplayMath" and equation_mode ~= "false" and (equation_mode == "true" or math.text:match("\\label%s*{") or math.text:match("\\tag%s*{")) then
          local label = math.text:match("\\label%s*{([^{}]+)}")
          local tag = math.text:match("\\tag%s*{([^{}]+)}")
          math.text = math.text:gsub("\\label%s*{[^{}]+}", ""):gsub("\\tag%s*{[^{}]+}", "")
          local number = tag or allocate("equation")
          if tag then
            local p, n = tag:match("^(.-)(%d+)$")
            remember("equation", p or "", tonumber(n))
          end
          local anchor = register("equation", label, "式（" .. number .. "）")
          local equation = pandoc.Para({tab(), pandoc.Math("InlineMath", math.text), tab(), pandoc.Str("(" .. number .. ")")})
          local equation_block = styled(equation, "Equation")
          if anchor then equation_block.identifier = anchor end
          result:insert(equation_block)
        elseif text:match("^关键词%s*[:：]") or text:lower():match("^key%s*words?%s*[:：]") then
          result:insert(styled(block, "Keywords"))
        elseif section_kind == "abstract" then
          result:insert(styled(block, "Abstract Text"))
        elseif section_kind == "bibliography" and text:match("^%[%d+%]") then
          result:insert(styled(block, "Bibliography"))
        else
          result:insert(block)
        end
      else
        if section_kind ~= "bibliography" and (block.t == "BulletList" or block.t == "OrderedList" or block.t == "BlockQuote" or block.t == "DefinitionList") then collect_references(block) end
        result:insert(block)
      end
    end
    return result
  end

  doc.blocks = process_blocks(doc.blocks, true)
  if title_count ~= 1 then heading_warn("文档应包含唯一的 Markdown 一级标题（# 文档标题），实际发现 " .. title_count .. " 个。") end
  for _, kind in ipairs({"figure", "table"}) do
    local missing = {}
    for number in pairs(manual_references[kind]) do
      if not seen_captions[kind][number] then missing[#missing + 1] = number end
    end
    table.sort(missing)
    for _, number in ipairs(missing) do warn("正文引用的" .. float_label(kind) .. " " .. number .. " 未找到对应题注。") end
  end
  return doc:walk({
    traverse = "topdown",
    Div = function(div)
      if div.classes:includes("no-paper-format") then return div, false end
    end,
    Image = limit_image,
    Link = function(link)
      local id = link.target:match("^#(.+)$")
      if id and refs[id] then
        link.target = "#" .. refs[id].anchor
        return link
      end
    end,
    Cite = function(cite)
      local inlines = pandoc.Inlines({})
      local pending = pandoc.List()
      local has_cross_reference = false
      local function separator()
        if #inlines > 0 then inlines:insert(pandoc.Str("、")) end
      end
      local function flush_bibliography()
        if #pending == 0 then return end
        separator()
        inlines:insert(pandoc.Cite({}, pending))
        pending = pandoc.List()
      end
      for _, citation in ipairs(cite.citations) do
        local ref = refs[citation.id]
        if ref then
          has_cross_reference = true
          flush_bibliography()
          separator()
          inlines:extend(citation.prefix)
          inlines:insert(pandoc.Link({pandoc.Str(ref.text)}, "#" .. ref.anchor))
          inlines:extend(citation.suffix)
        elseif citation.id:match("^fig:") or citation.id:match("^tbl:") or citation.id:match("^eq:") then
          error("Unresolved cross-reference: " .. citation.id)
        else
          pending:insert(citation)
        end
      end
      if not has_cross_reference then return nil end
      flush_bibliography()
      return inlines
    end
  })
end
