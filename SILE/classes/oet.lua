-- A register-set diglot. All distances are PDF points, measured from the trim.
-- Both columns use the same row index. A row owns its note calls, so the page
-- break can be chosen after measuring the complete apparatus for either side.
local class = pl.class(require("classes.base"))
class._name = "oet"
local inside, outside, gutter = 43, 33, 16
local grid, firstY, bottomMargin = 12.5, 77, 31
local secondaryGrid = 12.5
local rowsPerPage
local boxWidth, clearance = 88, 6
local number, noteNumber = 0, 0
local pageStarted = false
local books = {}
local pagefile, bookPages
local width, column, otherColumn, primaryOutside
local version, paired, flowing, leftRole, pageNumbers, editionTitle, publicationTitle, publicationAuthor, runningTitle, copyrightHeading
local logos = {}
local screen, palette = false, {}
local editionLabels = {}
local lineBreaks, hyphenPoints = {}, {}
local serif, sans = "Gentium Plus", "Lato"
local styles = {
   rv = { serif, 10.4 }, lv = { serif, 9.8 }, heading = { sans, 8.5, 700 },
   verse = { sans, 6.9, 700 }, call = { sans, 6.0, 700 },
   note = { serif, 8.9 }, key = { sans, 7.5, 700 },
   absence = { serif, 9.3, 400, "italic" },
   label = { sans, 8.3, 700 }, running = { serif, 10, 400, "italic" },
   title = { serif, 29 }, subtitle = { serif, 13, 400, "italic" },
   intro = { serif, 11.1 }, subhead = { sans, 10, 700 }, outline = { serif, 10.4 },
   copyright = { serif, 9.3 }, colophon = { sans, 7.5 }, masthead = { serif, 18 },
}
local fonts, cache = {}, {}
local pieceCache, glyphCache = {}, {}
local rtl = {} -- Which sides are right-to-left, e.g., rtl.rv

-- Scripts that the main fonts don't have. Each is tried with its own fonts (in
-- this order), then the font for the role, then the general fallback fonts.
local scripts = {
   Hebr = { ranges = { { 0x0590, 0x05FF }, { 0xFB1D, 0xFB4F } }, rtl = true, language = "he", serif = { "Ezra SIL", "Noto Serif Hebrew" }, sans = { "Noto Sans Hebrew", "Ezra SIL" } },
   Arab = { ranges = { { 0x0600, 0x06FF }, { 0x0750, 0x077F }, { 0x0870, 0x08FF }, { 0xFB50, 0xFDFF }, { 0xFE70, 0xFEFC } }, rtl = true, language = "ar", serif = { "Scheherazade New", "Amiri", "Noto Naskh Arabic" } },
   Syrc = { ranges = { { 0x0700, 0x074F } }, rtl = true, language = "syr", serif = { "Noto Sans Syriac" } },
   Deva = { ranges = { { 0x0900, 0x097F }, { 0xA8E0, 0xA8FF } }, language = "hi", serif = { "Noto Serif Devanagari" }, sans = { "Noto Sans Devanagari" } },
   Beng = { ranges = { { 0x0980, 0x09FF } }, language = "bn", serif = { "Noto Serif Bengali" }, sans = { "Noto Sans Bengali" } },
   Guru = { ranges = { { 0x0A00, 0x0A7F } }, language = "pa", serif = { "Noto Serif Gurmukhi" }, sans = { "Noto Sans Gurmukhi" } },
   Gujr = { ranges = { { 0x0A80, 0x0AFF } }, language = "gu", serif = { "Noto Serif Gujarati" }, sans = { "Noto Sans Gujarati" } },
   Orya = { ranges = { { 0x0B00, 0x0B7F } }, language = "or", serif = { "Noto Sans Oriya" } },
   Taml = { ranges = { { 0x0B80, 0x0BFF } }, language = "ta", serif = { "Noto Serif Tamil" }, sans = { "Noto Sans Tamil" } },
   Telu = { ranges = { { 0x0C00, 0x0C7F } }, language = "te", serif = { "Noto Serif Telugu" }, sans = { "Noto Sans Telugu" } },
   Knda = { ranges = { { 0x0C80, 0x0CFF } }, language = "kn", serif = { "Noto Serif Kannada" }, sans = { "Noto Sans Kannada" } },
   Mlym = { ranges = { { 0x0D00, 0x0D7F } }, language = "ml", serif = { "Noto Serif Malayalam" }, sans = { "Noto Sans Malayalam" } },
   Sinh = { ranges = { { 0x0D80, 0x0DFF } }, language = "si", serif = { "Noto Serif Sinhala" }, sans = { "Noto Sans Sinhala" } },
   Thai = { ranges = { { 0x0E00, 0x0E7F } }, language = "th", serif = { "Noto Serif Thai" }, sans = { "Noto Sans Thai" } },
   Laoo = { ranges = { { 0x0E80, 0x0EFF } }, language = "lo", serif = { "Noto Serif Lao" }, sans = { "Noto Sans Lao" } },
   Mymr = { ranges = { { 0x1000, 0x109F }, { 0xA9E0, 0xA9FF }, { 0xAA60, 0xAA7F } }, language = "my", serif = { "Padauk", "Noto Serif Myanmar", "Noto Sans Myanmar" } },
   Geor = { ranges = { { 0x10A0, 0x10FF }, { 0x2D00, 0x2D2F } }, language = "ka", serif = { "Noto Serif Georgian" }, sans = { "Noto Sans Georgian" } },
   Armn = { ranges = { { 0x0530, 0x058F } }, language = "hy", serif = { "Noto Serif Armenian" }, sans = { "Noto Sans Armenian" } },
   Ethi = { ranges = { { 0x1200, 0x139F }, { 0x2D80, 0x2DDF } }, language = "am", serif = { "Noto Serif Ethiopic" }, sans = { "Noto Sans Ethiopic" } },
   Khmr = { ranges = { { 0x1780, 0x17FF } }, language = "km", serif = { "Noto Serif Khmer" }, sans = { "Noto Sans Khmer" } },
   Hang = { ranges = { { 0x1100, 0x11FF }, { 0x3130, 0x318F }, { 0xAC00, 0xD7FF } }, language = "ko", serif = { "Noto Serif CJK KR" }, sans = { "Noto Sans CJK KR" } },
   Hani = { ranges = { { 0x2E80, 0x312F }, { 0x3190, 0x9FFF }, { 0xF900, 0xFAFF }, { 0xFE30, 0xFE4F }, { 0xFF00, 0xFFEF }, { 0x20000, 0x323AF } }, language = "zh", unspaced = true, serif = { "Noto Serif CJK SC" }, sans = { "Noto Sans CJK SC" } },
}
local fallbackFamilies = { "DejaVu Sans", "Noto Sans Symbols2", "Noto Sans Symbols", "FreeSerif", "Noto Serif CJK SC" }
-- Chinese and Japanese lines can break anywhere, except before or after these.
local noBreakBefore, noBreakAfter = {}, {}
for _, code in utf8.codes("、。，．！？：；）」』】》〉〕］｝”’…—～·,.!?:;)]}") do noBreakBefore[code] = true end
for _, code in utf8.codes("（「『【《〈〔［｛“‘([{") do noBreakAfter[code] = true end

local function isRightToLeft (role)
   return rtl[(role == "lv" or role == "absence") and "lv" or leftRole] or false
end

local function scriptOf (code)
   if code < 0x0530 then return nil end
   for name, script in pairs(scripts) do
      for _, range in ipairs(script.ranges) do
         if code >= range[1] and code <= range[2] then return name end
      end
   end
end

-- Returns R for right-to-left letters, L for other letters, N for digits, and
-- - for spaces and punctuation (which go in the same direction as what's around them).
local function directionClass (code, script)
   if script == "Arab" and ((code >= 0x0660 and code <= 0x0669) or (code >= 0x06F0 and code <= 0x06F9)) then return "N" end
   if script then return scripts[script].rtl and "R" or "L" end
   if code >= 48 and code <= 57 then return "N" end
   if code < 65 or (code > 90 and code < 97) or (code > 122 and code < 0xAA) or (code >= 0xAB and code <= 0xBF and code ~= 0xB5 and code ~= 0xBA)
         or code == 0xD7 or code == 0xF7 or (code >= 0x2000 and code <= 0x2BFF) or (code >= 0x2E00 and code <= 0x2E7F) then return "-" end
   return "L"
end

local function isMark (code) -- combining marks and joiners that must stay in the same run as the letter before them
   return (code >= 0x0300 and code <= 0x036F) or (code >= 0x200C and code <= 0x200D) or code == 0x2060 or (code >= 0x20D0 and code <= 0x20FF) or (code >= 0xFE00 and code <= 0xFE0F)
end

local function fragment (s, role, flags, href, face)
   flags = flags or ""
   local id = role .. ":" .. flags .. ":" .. (href or "")
   if face then id = id .. ":" .. face.id end
   if s == "◘" then id = id .. ":symbol" end
   if not fonts[id] then
      local spec = styles[role]
      local size, weight, style = spec[2], spec[3] or 400, spec[4] or "normal"
      local rise, gray = 0, 0
      if flags:find("nd") or flags:find("bd") then weight = 700 end
      if flags:find("em") or flags:find("it") or flags:find("bk") or flags:find("ior") then style = "italic" end
      if flags:find("add") then gray = 0.30 end
      if flags:find("zuntr") then gray, size = 0.40, size * 0.82 end
      if flags:find("sup") then rise, size = 3, size * 0.72 end
      if role == "call" then rise = 3.4 end
      if role == "verse" then rise = 1.0 end
      local family = face and face.family or flags:find("wh") and "Ezra SIL" or ((s == "◘" or flags:find("zsymbol")) and "DejaVu Sans" or spec[1])
      fonts[id] = { options = SILE.font.loadDefaults({
         family = family, size = size, weight = weight, style = style,
         language = face and face.language or flags:find("wh") and "he" or "en", direction = (face and face.direction) or (flags:find("wh") and not face and "RTL") or "LTR", script = face and face.script or flags:find("wh") and "Hebr" or "Latn",
         features = (face and face.script ~= "Latn") and "" or (flags:find("sc") and "-liga;-clig;+smcp" or "-liga;-clig"),
      }), gray = gray, rise = rise, strike = flags:find("zuntr") and size * 0.25 }
      cache[id] = {}
   end
   if not cache[id][s] then
      local font = fonts[id]
      local items = SILE.shaper:shapeToken(s, font.options)
      for _, item in ipairs(items) do
         if item.gid == 0 and not (face and face.probe) then error("Missing glyph in " .. font.options.family .. ": " .. s) end
      end
      local node = SILE.shaper:formNnode(items, s, font.options).nodes[1]
      if font.options.direction == "RTL" then
         -- SILE leaves the glyphs in reading order for its bidi package, which we don't use
         if node.value.items then SU.flip_in_place(node.value.items) end
         SU.flip_in_place(node.value.glyphString)
      end
      cache[id][s] = { value = node.value, w = node.width:tonumber(), font = font, text = s, role = role, flags = flags, href = href, face = face }
   end
   return cache[id][s]
end

local faces = {}
local function getFace (family, script, direction)
   local id = (family or "") .. "/" .. script .. "/" .. direction
   if not faces[id] then
      faces[id] = { id = id, family = family, script = script, direction = direction, language = scripts[script] and scripts[script].language or "en" }
   end
   return faces[id]
end

-- Fontconfig quietly gives some other font if the one we ask for isn't installed.
local installed = {}
local function isInstalled (family)
   if installed[family] == nil then
      local found, face = pcall(function () return SILE.fontManager:face(SILE.font.loadDefaults({ family = family, size = 10 })) end)
      installed[family] = found and face and (face.family == nil or face.family == family) or false
   end
   return installed[family]
end

local function hasGlyphs (s, family, weight, style, script)
   local id = family .. "/" .. (weight or 400) .. "/" .. (style or "normal") .. "/" .. s
   if glyphCache[id] == nil then
      local items = SILE.shaper:shapeToken(s, SILE.font.loadDefaults({ family = family, size = 10, weight = weight or 400, style = style or "normal",
                                                                      language = "en", direction = "LTR", script = script or "Latn" }))
      glyphCache[id] = true
      for _, item in ipairs(items) do if item.gid == 0 then glyphCache[id] = false end end
   end
   return glyphCache[id]
end

-- Divide a token into runs which each have a single direction and a font with all
-- the glyphs. Anything that the font for the role can display is still one piece.
local function pieces (s, role, flags, href)
   flags = flags or ""
   local rightToLeft = isRightToLeft(role)
   local key = role .. ":" .. flags .. ":" .. (rightToLeft and "R" or "L") .. ":" .. s
   local result = pieceCache[key]
   if not result then
      result = {}
      local spec, symbol = styles[role], s == "◘" or flags:find("zsymbol")
      local weight = (flags:find("nd") or flags:find("bd")) and 700 or spec[3] or 400
      local family = flags:find("wh") and "Ezra SIL" or (symbol and "DejaVu Sans" or spec[1])
      local plain = not rightToLeft or flags:find("wh") or symbol
      local chars = {}
      for _, code in utf8.codes(s) do
         local char = { text = utf8.char(code), code = code, script = scriptOf(code) }
         char.class = directionClass(code, char.script)
         if char.script and not flags:find("wh") then plain = false end
         chars[#chars + 1] = char
      end
      if plain and hasGlyphs(s, family, weight, spec[4], flags:find("wh") and "Hebr" or nil) then
         result[1] = { text = s }
      else
         -- Numbers include the punctuation between their digits, e.g., 1:5-7
         for i = 2, #chars - 1 do
            if chars[i].class == "-" and chars[i - 1].class == "N" and chars[i + 1].class == "N" then chars[i].class = "N" end
         end
         -- Punctuation goes with the letters on both sides of it, or else in the direction of the paragraph
         local i, previous = 1, nil
         while i <= #chars do
            if chars[i].class == "-" then
               local last = i
               while chars[last + 1] and chars[last + 1].class == "-" do last = last + 1 end
               local before, after = previous and previous.class, chars[last + 1] and chars[last + 1].class
               local direction = (before == after and before == "R") and "R" or (before == after and before == "L") and "L" or rightToLeft and "R" or "L"
               local neighbour = previous or chars[last + 1]
               for j = i, last do
                  if isMark(chars[j].code) and previous then chars[j].direction, chars[j].script = previous.class == "R" and "R" or "L", previous.script
                  else
                     chars[j].direction = direction
                     -- Use the same font as the letters if they're in the same direction
                     if neighbour and (neighbour.class == "R") == (direction == "R") then chars[j].script = neighbour.script end
                  end
               end
               i = last + 1
            else
               local char = chars[i]
               if isMark(char.code) and previous then char.class, char.script = previous.class, previous.script end
               char.direction = char.class == "R" and "R" or "L"
               previous = char
               i = i + 1
            end
         end
         for index, char in ipairs(chars) do
            local script = scripts[char.script]
            local families = {}
            if script then
               for _, name in ipairs((spec[1] == sans and script.sans) or script.serif) do families[#families + 1] = name end
            end
            families[#families + 1] = family
            for _, name in ipairs(fallbackFamilies) do families[#families + 1] = name end
            local invisible = (char.code >= 0x200B and char.code <= 0x200D) or char.code == 0x2060 or char.code == 0xFEFF
            local last = result[#result]
            if last and last.direction == char.direction and last.script == (char.script or "Latn") and last.number == (char.class == "N")
                  and (invisible or hasGlyphs(char.text, last.family, weight, spec[4], char.script)) and last.rank == 1 then
               last.text = last.text .. char.text
            else
               local found, rank
               for _, name in ipairs(families) do
                  if isInstalled(name) then
                     rank = (rank or 0) + 1
                     if invisible or hasGlyphs(char.text, name, weight, spec[4], char.script) then found = name; break end
                  end
               end
               if not found then error("Missing glyph in " .. table.concat(families, ", ") .. ": " .. char.text .. " in " .. s) end
               if last and last.family == found and last.direction == char.direction and last.script == (char.script or "Latn") and last.number == (char.class == "N") then
                  last.text = last.text .. char.text
               else
                  result[#result + 1] = { text = char.text, family = found, script = char.script or "Latn", direction = char.direction, number = char.class == "N", rank = rank }
               end
            end
         end
         for _, piece in ipairs(result) do
            if piece.family ~= family or piece.script ~= "Latn" or piece.direction == "R" then
               piece.face = getFace(piece.family, piece.script, piece.direction == "R" and "RTL" or "LTR")
            end
            piece.unspaced = scripts[piece.script] and scripts[piece.script].unspaced
         end
      end
      pieceCache[key] = result
   end
   return result
end

local function paint (part, x, y)
   local out, font = SILE.outputter, part.font
   y = y - font.rise
   local colour = { l = font.gray }
   if screen then
      local role = part.role
      colour = (part.href and palette.link)
         or ((role == "verse" or role == "call") and palette[role])
         or ((role == "heading" or role == "subhead") and palette.heading)
         or ((role == "title" or role == "masthead" or role == "label") and palette.title)
         or (part.flags:find("wj") and not part.flags:find("add") and palette.wj) or colour
   end
   out:pushColor(colour)
   out:setFont(font.options)
   out:setCursor(x, y)
   out:drawHbox(part.value, part.w)
   if font.strike then out:drawRule(x, y - font.strike, part.w, 0.38) end
   out:popColor()
   if part.href then
      -- The compositor already knows the final position, including URL wraps.
      -- SILE's annotation API uses PDF coordinates measured from the bottom.
      local baseline = SILE.documentState.paperSize[2] - y
      local size = SU.cast("number", font.options.size)
      local dest = part.href:gsub("\\", "\\\\"):gsub("%(", "\\("):gsub("%)", "\\)")
      local opts = { external = true, borderwidth = 0, borderoffset = 0 }
      out:startLink(dest, opts)
      out:endLink(dest, opts, x, baseline - size * 0.25, x + part.w, baseline + size * 0.85)
   end
end

local append, drawLine
local function label (text, role, x, y, right)
   -- It's a single piece unless it needs other fonts (or it's right-to-left)
   local runs = pieces(text, role)
   if #runs == 1 and not runs[1].face then
      local part = fragment(text, role)
      paint(part, right and x - part.w or x, y)
      return
   end
   local words, w = {}, 0
   append(words, text, role)
   local line = { x = 0, gap = fragment(" ", role).w, notes = {}, rtl = isRightToLeft(role) }
   for i, word in ipairs(words) do
      line[i] = word
      w = w + word.w + ((i == 1 or word.joined) and 0 or line.gap)
   end
   drawLine(line, right and x - w or x, y, w)
end

local function drawLogo (role, x, top)
   local logo = logos[role]
   if not logo then return end
   SILE.outputter:drawImage(logo.src, x, top, logo.width, logo.height)
   if logo.href ~= "" then
      local opts = { external = true, borderwidth = 0, borderoffset = 0 }
      local dest = logo.href:gsub("\\", "\\\\"):gsub("%(", "\\("):gsub("%)", "\\)")
      local height = SILE.documentState.paperSize[2]
      SILE.outputter:startLink(dest, opts)
      SILE.outputter:endLink(dest, opts, x, height - top - logo.height, x + logo.width, height - top)
   end
end

local function rule (x, y, w, h, colour)
   SILE.outputter:pushColor(screen and colour or { l = 0.48 })
   SILE.outputter:drawRule(x, y, w, h)
   SILE.outputter:popColor()
end

local directionMarks = {}
for _, code in ipairs({ 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069, 0x061C }) do directionMarks[utf8.char(code)] = "" end

local function lastCode (s) return utf8.codepoint(s, utf8.offset(s, -1)) end

-- Divide Chinese or Japanese text into the smallest parts that a line can break between.
local function breakable (s)
   local result, joinNext = {}, false
   for _, code in utf8.codes(s) do
      if #result > 0 and (joinNext or noBreakBefore[code]) then result[#result] = result[#result] .. utf8.char(code)
      else result[#result + 1] = utf8.char(code) end
      joinNext = noBreakAfter[code]
   end
   return result
end

-- A word may contain several adjacent runs (e.g. "of_" + a sacred name).
-- Store note calls on that same word until its line and page are known.
function append (words, s, role, flags, href)
   -- The order of the words is worked out in drawLine, so direction marks aren't needed
   if s:find("\xE2\x80[\x8E\x8F\xAA-\xAE]") or s:find("\xE2\x81[\xA6-\xA9]") or s:find("\xD8\x9C") then s = s:gsub(utf8.charpattern, directionMarks) end
   for spaces, token in s:gmatch("(%s*)(%S+)") do
      local spaced = words.space or spaces ~= ""
      local closingQuote = #words > 0 and (token == "”" or token == "’")
      if #words == 0 or (spaced and not closingQuote) then
         words[#words + 1] = { w = 0, ref = words.ref, notes = {} }
      end
      -- Retain the source space but keep a standalone closing quote with its text.
      if closingQuote and spaced then token = " " .. token end
      for _, piece in ipairs(pieces(token, role, flags, href)) do
         for _, text in ipairs(piece.unspaced and breakable(piece.text) or { piece.text }) do
            local word = words[#words]
            if piece.unspaced and #word > 0 and not noBreakBefore[utf8.codepoint(text)] and not noBreakAfter[lastCode(word[#word].text)] then
               word = { w = 0, ref = words.ref, notes = {}, joined = true }
               words[#words + 1] = word
            end
            local part = fragment(text, role, flags, href, piece.face)
            word[#word + 1] = part
            word.w = word.w + part.w
         end
      end
      words.space = false
   end
   if s:find("%s$") then words.space = true end
end

local function splitWord (word, available)
   local first = { w = 0, ref = word.ref, notes = {} }
   local rest = { w = 0, ref = word.ref, notes = word.notes, joined = true }
   local full = false
   for _, part in ipairs(word) do
      if full then rest[#rest + 1] = part; rest.w = rest.w + part.w
      elseif first.w + part.w <= available then first[#first + 1] = part; first.w = first.w + part.w
      else
         local cut, preferred = 0, 0
         for position, code in utf8.codes(part.text) do
            local stop = position + #utf8.char(code) - 1
            if first.w + fragment(part.text:sub(1, stop), part.role, part.flags, part.href, part.face).w > available then break end
            cut = stop
            if code == 47 or code == 95 or code == 45 then preferred = stop end
         end
         if preferred > 0 then cut = preferred end
         if cut > 0 then
            local prefix = fragment(part.text:sub(1, cut), part.role, part.flags, part.href, part.face)
            first[#first + 1] = prefix; first.w = first.w + prefix.w
         end
         local suffix = fragment(part.text:sub(cut + 1), part.role, part.flags, part.href, part.face)
         rest[#rest + 1] = suffix; rest.w = rest.w + suffix.w
         full = true
      end
   end
   assert(#first > 0, "A glyph cannot fit in the text measure")
   return first, rest
end

local function splitAt (word, partIndex, stop, before, after)
   local first = { w = 0, ref = word.ref, notes = {}, joined = word.joined }
   local rest = { w = 0, ref = word.ref, notes = {}, joined = true }
   local function push (target, part, text, note)
      if text == "" then return end
      local piece = fragment(text, part.role, part.flags, part.href, part.face)
      target[#target + 1] = piece; target.w = target.w + piece.w
      if note then
         target.notes[#target.notes + 1] = note
         target.noteByPart = target.noteByPart or {}
         target.noteByPart[#target] = note
      end
   end
   for i, part in ipairs(word) do
      local note = word.noteByPart and word.noteByPart[i]
      if i < partIndex then push(first, part, part.text, note)
      elseif i > partIndex then push(rest, part, part.text, note)
      else
         push(first, part, part.text:sub(1, stop) .. before)
         push(rest, part, after .. part.text:sub(stop + 1), note)
      end
   end
   return first, rest
end

local function breakWord (word, available, role)
   local policy = lineBreaks[role]
   if policy ~= "english" and policy ~= "underscore" then return end
   local best, tail
   for i, part in ipairs(word) do
      if part.role == role and not part.href then
         local candidates = {}
         if policy == "underscore" then
            for offset in part.text:gmatch("()_") do candidates[#candidates + 1] = { offset, "", "_" } end
         else
            for start, token in part.text:gmatch("()([A-Za-z]+)") do
               if not hyphenPoints[token] then
                  local pieces, position = SILE.showHyphenationPoints(token, "en"), 0
                  hyphenPoints[token] = {}
                  for piece in pieces:gmatch("[^-]+") do
                     position = position + #piece
                     if position < #token then hyphenPoints[token][#hyphenPoints[token] + 1] = position end
                  end
               end
               for _, position in ipairs(hyphenPoints[token]) do
                  candidates[#candidates + 1] = { start + position - 1, "-", "" }
               end
            end
         end
         for _, candidate in ipairs(candidates) do
            local first, rest = splitAt(word, i, candidate[1], candidate[2], candidate[3])
            local continuation = false
            for _, piece in ipairs(rest) do
               if piece.role == role and piece.text:find("[^_%p%s]") then continuation = true end
            end
            if first.w <= available and continuation and (not best or first.w > best.w) then best, tail = first, rest end
         end
      end
   end
   return best, tail
end

local function wrap (words, measure, role, indent, startRow)
   local lines, i = {}, 1
   local space, rightToLeft = fragment(" ", role).w, isRightToLeft(role)
   while i <= #words do
      local inset = #lines == 0 and indent or 0
      local available = measure(startRow + #lines) - inset
      local line = { x = inset, gap = space, notes = {}, rtl = rightToLeft }
      local used = 0
      repeat
         local word = words[i]
         local advance = word.w + ((#line == 0 or word.joined) and 0 or space)
         local endLine = false
         if used + advance > available then
            local first, rest = breakWord(word, available - used - (advance - word.w), role)
            if first then
               word, words[i] = first, first
               table.insert(words, i + 1, rest)
               advance = first.w + ((#line == 0 or first.joined) and 0 or space)
               endLine = true
            elseif #line > 0 then break end
         end
         if not endLine and word.w > available + 0.02 then
            local rest
            word, rest = splitWord(word, available)
            words[i] = word
            table.insert(words, i + 1, rest)
            advance = word.w
         end
         line[#line + 1] = word
         for _, note in ipairs(word.notes) do line.notes[#line.notes + 1] = note end
         used, i = used + advance, i + 1
         if endLine then break end
      until i > #words
      if i <= #words and #line > 1 and (role == "rv" or role == "lv") then
         -- Keep lines ragged where justification would open distracting rivers.
         line.gap = space + math.min(1.0, (available - used) / (#line - 1))
      end
      lines[#lines + 1] = line
   end
   return lines
end

-- Put the parts of a line into the order that they're displayed in, from left to right.
-- (A simplified version of the Unicode bidirectional algorithm.)
local function displayOrder (items, rightToLeft)
   local base = rightToLeft and 1 or 0
   local function strong (index, step) -- the direction of the nearest letters
      index = index + step
      while items[index] do
         if items[index].class == "L" or items[index].class == "R" then return items[index].class end
         index = index + step
      end
      return rightToLeft and "R" or "L"
   end
   local highest = base
   for index, item in ipairs(items) do
      if item.class == "R" then item.level = 1
      elseif item.class == "L" then item.level = rightToLeft and 2 or 0
      else
         local before, after = strong(index, -1), strong(index, 1)
         if item.class == "N" then item.level = (rightToLeft or (before == "R" and after == "R")) and 2 or 0
         elseif before == after then item.level = before == "R" and 1 or (rightToLeft and 2 or 0)
         else item.level = base end
      end
      highest = math.max(highest, item.level)
   end
   for level = highest, 1, -1 do
      local first = 1
      while first <= #items do
         if items[first].level >= level then
            local last = first
            while items[last + 1] and items[last + 1].level >= level do last = last + 1 end
            for offset = 0, math.floor((last - first + 1) / 2) - 1 do
               items[first + offset], items[last - offset] = items[last - offset], items[first + offset]
            end
            first = last + 1
         else first = first + 1 end
      end
   end
   return items
end

local function partClass (part)
   if part.font.options.direction == "RTL" then
      for _, code in utf8.codes(part.text) do
         if directionClass(code, scriptOf(code)) == "R" then return "R" end
      end
      return "-"
   end
   if part.role == "call" or part.role == "verse" then return "L" end
   local class = "-"
   for _, code in utf8.codes(part.text) do
      local this = directionClass(code, scriptOf(code))
      if this == "L" then return "L" end
      if this == "N" then class = "N" end
   end
   return class
end

-- Right-to-left lines are aligned with the right side of the measure, so they also need its width.
function drawLine (line, x, y, measure)
   local mixed = line.rtl
   for _, word in ipairs(line) do
      for _, part in ipairs(word) do mixed = mixed or part.font.options.direction == "RTL" end
   end
   if mixed then
      local items, total = {}, 0
      for i, word in ipairs(line) do
         for _, part in ipairs(word) do
            items[#items + 1] = { part = part, w = part.w, class = partClass(part) }
            total = total + part.w
         end
         if line[i + 1] and not line[i + 1].joined then
            items[#items + 1] = { w = line.gap, class = "-" }
            total = total + line.gap
         end
      end
      x = line.rtl and x + (measure or total + line.x) - line.x - total or x + line.x
      for _, item in ipairs(displayOrder(items, line.rtl)) do
         if item.part then paint(item.part, x, y) end
         x = x + item.w
      end
      return
   end
   x = x + line.x
   for i, word in ipairs(line) do
      for _, part in ipairs(word) do
         paint(part, x, y)
         x = x + part.w
      end
      x = x + ((line[i + 1] and line[i + 1].joined) and 0 or line.gap)
   end
end

local function fixed (w)
   return function () return w end
end

local function addRuns (words, node, role)
   for _, run in ipairs(node) do
      if run.command == "run" then
         append(words, run[1], role, run.options.style, run.options.href)
      elseif run.command == "note" then
         noteNumber = noteNumber + 1
         local id, opts = tostring(noteNumber), run.options
         local note = {}
         append(note, id .. " " .. opts.edition .. " " .. opts.ref .. " · " .. opts.kind .. "  ", "key")
         for _, part in ipairs(run) do append(note, part[1], "note", part.options.style, part.options.href) end
         append(words, id, "call")
         local calls = words[#words].notes
         local lines = wrap(note, fixed(width), "note", 0, 1)
         for index, line in ipairs(lines) do
            line.note, line.noteLine = noteNumber, index
         end
         calls[#calls + 1] = lines
         words[#words].noteByPart = words[#words].noteByPart or {}
         words[#words].noteByPart[#words[#words]] = lines
      else
         error("Unknown inline element " .. tostring(run.command))
      end
   end
end

local function headingBox (heading)
   local words, bw = {}, boxWidth
   addRuns(words, heading, "heading")
   for _, word in ipairs(words) do bw = math.max(bw, math.min(column - 55, word.w + 10)) end
   return wrap(words, fixed(bw - 10), "heading", 0, 1), bw
end

local function columnLines (blocks, measure, role)
   -- Summarize a whole missing parallel passage once. Isolated omissions
   -- inside a translated passage retain the original verse position.
   local absent = #blocks > 0
   for _, block in ipairs(blocks) do
      if #block > 0 then
         absent = false
         break
      end
   end
   if absent and role == "lv" then
      local first, last = blocks[1].options.ref, blocks[#blocks].options.ref
      local address = first
      if first ~= last then
         local chapter, verse = last:match("^(%d+):(.+)$")
         address = first .. "–" .. (first:match("^(%d+):") == chapter and verse or last)
      end
      local words = { ref = first }
      append(words, address .. "  No text in the Literal Version.", "absence")
      words[#words].ref = last
      return wrap(words, measure, "absence", 0, 1)
   end
   local lines, words, indent, boxes = {}, {}, 0, {}
   local function available (row)
      return measure(row) - (boxes[row] and boxes[row].bw + clearance or 0)
   end
   local function finish ()
      for _, line in ipairs(wrap(words, available, role, indent, #lines + 1)) do
         lines[#lines + 1] = line
      end
      words = {}
   end
   for _, block in ipairs(blocks) do
      local opts = block.options
      if block.command == "heading" then
         finish()
         while boxes[#lines + 1] do lines[#lines + 1] = { x = 0, gap = 0, notes = {} } end
         local box, bw = headingBox(block)
         for r, line in ipairs(box) do
            boxes[#lines + r] = { line = line, bw = bw, height = r == 1 and #box or nil, keep = r < math.max(#box, 2) }
         end
      else
      if opts.para ~= "" then
         finish()
         local depth = tonumber(opts.para:match("%d$")) or 1
         indent = (opts.para == "nb" or opts.para == "m") and 0 or 7 * depth
      end
      words.space, words.ref = true, opts.ref
      if opts.verse then
         local chapter = opts["chapter-label"] or opts.ref:match("^(%d+):")
         local address = (opts["chapter-start"] == "true" or opts.verse == "1") and chapter .. ":" .. opts.verse or opts.verse
         append(words, address:gsub("-", "–") .. " ", "verse")
         -- A narrow space is part of the same word, keeping the number with text.
      end
      if #block == 0 and opts.verse then append(words, "◘", role) end
      addRuns(words, block, role)
      end
   end
   finish()
   while boxes[#lines + 1] do lines[#lines + 1] = { x = 0, gap = 0, notes = {} } end
   return lines, boxes
end

local function sectionRows (section)
   local heading, rv, lv
   for _, child in ipairs(section) do
      if child.command == "heading" then heading = child
      elseif child.command == "rv" then rv = child
      elseif child.command == "lv" then lv = child end
   end
   local box, boxRows, bw = {}, 0, boxWidth
   if heading then
      box, bw = headingBox(heading)
      boxRows = #box
   end
   local left, innerBoxes = columnLines(rv or lv, function (r) return r <= boxRows and column - bw - clearance or column end, leftRole)
   local right = paired and columnLines(lv, fixed(otherColumn), "lv") or {}
   local rightRows = {}
   for i, line in ipairs(right) do
      local position = (i - 1) * secondaryGrid / grid
      local index = math.floor(position + 0.00001) + 1
      rightRows[index] = rightRows[index] or {}
      rightRows[index][#rightRows[index] + 1] = { line = line, offset = (position - index + 1) * grid }
   end
   local rows = {}
   for r = 1, math.max(#left, math.ceil(#right * secondaryGrid / grid), boxRows) do
      local row = { left = left[r], rights = rightRows[r], box = box[r], bw = bw, notes = {}, overhang = 0 }
      -- A page may break only after the entire heading box and its first two
      -- body rows have landed, including any notes called from those rows.
      row.keep = r < math.max(boxRows, 2)
      if r == 1 and boxRows > 0 then row.boxRows = boxRows end
      if innerBoxes and innerBoxes[r] then
         local inner = innerBoxes[r]
         row.box, row.bw, row.boxRows, row.keep = inner.line, inner.bw, inner.height, inner.keep
      end
      for _, field in ipairs({ "box", "left", "right" }) do
         for _, note in ipairs(row[field] and row[field].notes or {}) do
            for _, line in ipairs(note) do row.notes[#row.notes + 1] = line end
         end
      end
      for _, item in ipairs(row.rights or {}) do
         row.overhang = math.max(row.overhang, item.offset)
         for _, note in ipairs(item.line.notes) do
            for _, line in ipairs(note) do row.notes[#row.notes + 1] = line end
         end
      end
      rows[#rows + 1] = row
   end
   rows[#rows].keep = false
   return rows
end

local function startPage ()
   if pageStarted then SILE.outputter:newPage() end
   pageStarted = true
   number = number + 1
   return number % 2 == 1 and inside or outside
end

local function openRecto ()
   -- Count the blank verso physically, without printing furniture on it.
   if number % 2 == 1 then startPage() end
end

local function footer (x)
   local y = firstY + (rowsPerPage + 1) * grid
   local folio = tostring(number)
   if pageNumbers == "centred" then
      label(folio, "label", x + (width - fragment(folio, "label").w) / 2, y)
   else
      label(folio, "label", number % 2 == 1 and x + width or x, y, number % 2 == 1)
   end
   if logos.footer then
      drawLogo("footer", pageNumbers == "centred" and x or x + (width - logos.footer.width) / 2,
               y - logos.footer.height + 1)
   end
end

local lastRange = ""
local function pageRange (rows, a, b)
   local lo, hi
   local function addLine (line)
         for _, word in ipairs(line or {}) do
            local c, v, e = word.ref:match("^(%d+):(%d+)[a-z]?%-?(%d*)[a-z]?$")
            local first = tonumber(c) * 1000 + tonumber(v)
            local last = tonumber(c) * 1000 + tonumber(e ~= "" and e or v)
            lo, hi = math.min(lo or first, first), math.max(hi or last, last)
         end
   end
   for r = a, b do
      addLine(rows[r].left); addLine(rows[r].right)
      for _, item in ipairs(rows[r].rights or {}) do addLine(item.line) end
   end
   local function ref (n) return math.floor(n / 1000) .. ":" .. n % 1000 end
   -- A page with only the end of a long note is for the same verses as the page before it
   if lo then lastRange = lo == hi and ref(lo) or ref(lo) .. " – " .. ref(hi) end
   return lastRange
end

-- If the notes for the rows that have to stay together don't fit on a page, move the
-- end of them to the next page. Returns the last row for this page (or else nil).
local function splitNotes (rows, a)
   local last, overhang, notes = a, 0, {}
   while rows[last].keep and rows[last + 1] do last = last + 1 end
   for i = a, last do
      if rows[i].span then return nil end
      overhang = math.max(overhang, i - last + math.ceil((rows[i].overhang or 0) / grid))
      for _, line in ipairs(rows[i].notes) do notes[#notes + 1] = line end
   end
   local space = rowsPerPage - (last - a + 1) - overhang - 1
   if space < 1 or #notes <= space then return nil end
   local rest = {}
   for i = a, last do rows[i].notes = {} end
   for i, line in ipairs(notes) do
      local target = i <= space and rows[last].notes or rest
      target[#target + 1] = line
   end
   if not rows[last + 1] then rows[last + 1] = { notes = {}, overhang = 0 } end
   for _, line in ipairs(rows[last + 1].notes) do rest[#rest + 1] = line end
   rows[last + 1].notes = rest
   return last
end

local function drawCenteredLine (line, x, y)
   local w = line.x
   for i, word in ipairs(line) do
      w = w + word.w + ((i > 1 and not word.joined) and line.gap or 0)
   end
   drawLine(line, x + (width - w) / 2, y, w)
end

local function renderBody (rows, name)
   local a = 1
   while a <= #rows do
      local count, b, split, spanning = 0, nil, nil, nil
      for i = a, #rows do
         count = count + #rows[i].notes
         if flowing and rows[i].span and not spanning then spanning = i end
         local height = rowsPerPage - count - (count > 0 and 1 or 0)
         if flowing then
            local bodyEnd = (spanning or (i + 1)) - 1
            local tail = spanning and i - spanning + 1 or 0
            height = height - tail
            if bodyEnd - a + 1 > 2 * height or height < 0 then break end
            if not rows[i].keep then
               -- Break only between complete heading groups. On the last page,
               -- balance the columns before the full-width publication credits.
               local candidate, score
               local balanced = spanning or i == #rows
               for j = math.max(a - 1, bodyEnd - height), math.min(bodyEnd, a + height - 1) do
                  if j < a or not rows[j].keep then
                     local distance = balanced and math.abs((j - a + 1) - (bodyEnd - j)) or bodyEnd - j
                     if not score or distance < score then candidate, score = j, distance end
                  end
               end
               if candidate then b, split = i, candidate end
            end
         else
            if i - a + 1 + (rows[i].overhang or 0) / grid > height then break end
            if not rows[i].keep then b = i end
         end
      end
      if not b then
         b = splitNotes(rows, a)
         split = b
      end
      assert(b, "Heading or note cannot fit on a page in " .. name)
      local x = startPage()
      local right = x + column + gutter
      local primary = x
      if paired and primaryOutside and number % 2 == 1 then
         primary, right = x + otherColumn + gutter, x
      end
      local rightToLeft = isRightToLeft(leftRole)
      if flowing and rightToLeft then primary, right = right, primary end
      label(name, "running", rightToLeft and x + width or x, 31, rightToLeft)
      label(pageRange(rows, a, b), "running", rightToLeft and x or x + width, 31, not rightToLeft)
      rule(x, 38, width, 0.45)
      label(editionLabels[leftRole], "label", rightToLeft and primary + column or primary, firstY - 1.5 * grid, rightToLeft)
      if paired then label(editionLabels.lv, "label", rtl.lv and right + otherColumn or right, firstY - 1.5 * grid, rtl.lv) end
      local notes = {}
      local spanStart
      if flowing then
         for i = a, b do if rows[i].span then spanStart = i; break end end
      end
      local bodyEnd = (spanStart or (b + 1)) - 1
      local bodyHeight = flowing and math.max(split - a + 1, bodyEnd - split) or b - a + 1
      for i = a, b do
         local row = rows[i]
         local rowX, rowIndex = primary, i - a
         if flowing then
            if spanStart and i >= spanStart then rowIndex = bodyHeight + i - spanStart
            elseif i > split then rowX, rowIndex = right, i - split - 1 end
         end
         local y = firstY + rowIndex * grid
         if row.left then drawLine(row.left, rowX, y, column) end
         if row.right then drawLine(row.right, right, y, otherColumn) end
         for _, item in ipairs(row.rights or {}) do drawLine(item.line, right, y + item.offset, otherColumn) end
         if row.full then drawCenteredLine(row.full, x, y) end
         if row.logo then drawLogo("ending", x + (width - logos.ending.width) / 2, y - 8) end
         local bx = rightToLeft and rowX or rowX + column - row.bw -- Headings are at the end of the lines
         if row.boxRows then
            local top, h = y - 9.4, row.boxRows * grid
            rule(bx, top, row.bw, 0.4, palette.border)
            rule(bx, top + h, row.bw, 0.4, palette.border)
            rule(bx, top, 0.4, h, palette.border)
            rule(bx + row.bw - 0.4, top, 0.4, h, palette.border)
         end
         if row.box then drawLine(row.box, bx + 5, y, row.bw - 10) end
         for _, line in ipairs(row.notes) do notes[#notes + 1] = line end
      end
      -- A call at the bottom of a heading box may follow a body call with a
      -- higher number. Keep the apparatus in numeric order on this page.
      table.sort(notes, function (a, b)
         if a.note == b.note then return a.noteLine < b.noteLine end
         return a.note < b.note
      end)
      local noteY = firstY + (rowsPerPage - #notes) * grid
      if #notes > 0 then rule(rightToLeft and x + width - 40 or x, noteY - 9.5, 40, 0.6) end
      for i, line in ipairs(notes) do drawLine(line, x, noteY + (i - 1) * grid, width) end
      footer(x)
      a = b + 1
   end
end

local function frontMatter (book, opts, preface)
   local x, y
   local rightToLeft = isRightToLeft(leftRole)
   local pageNotes = {}
   local function finishPage ()
      if #pageNotes == 0 then return end
      local noteY = firstY + (rowsPerPage - #pageNotes) * grid
      rule(rightToLeft and x + width - 40 or x, noteY - 9.5, 40, 0.6)
      for i, line in ipairs(pageNotes) do drawLine(line, x, noteY + (i - 1) * grid, width) end
      pageNotes = {}
   end
   local function newPage ()
      finishPage()
      x, y = startPage(), firstY
      if number ~= 1 or not opts["opening-title"] then
         label(preface == "copyright" and copyrightHeading or runningTitle, "label", rightToLeft and x + width or x, 31, rightToLeft)
         label(editionTitle, "running", rightToLeft and x or x + width, 31, not rightToLeft)
         rule(x, 38, width, 0.45)
      end
      footer(x)
   end
   newPage()
   if opts["opening-title"] then
      if logos.opening then
         drawLogo("opening", x + (width - logos.opening.width) / 2, y - 40)
         y = y + math.max(1, math.ceil((logos.opening.height - 20 + grid) / grid)) * grid
      end
      for phrase in opts["opening-title"]:gmatch("[^\n]+") do
         local words = {}
         append(words, phrase, "masthead")
         for _, line in ipairs(wrap(words, fixed(width), "masthead", 0, 1)) do
            drawCenteredLine(line, x, y)
            y = y + 2 * grid
         end
      end
   end
   for _, node in ipairs(book) do
      if node.command ~= "section" and node.command ~= "credits" and node.command ~= "reading-link" then
         local kind = node.options.kind
         local role, before, after = preface == "copyright" and "copyright" or (preface and "outline" or "intro"), 0, 0
         if kind == "mt1" then role, before, after = "title", 1, 1
         elseif node.command == "title" then role = "subtitle"
         elseif kind == "is1" or kind == "is2" or kind == "iot" then role, before = "subhead", 1
         elseif kind == "io1" or kind == "io2" then role, after = "outline", 0 end
         if preface and (kind == "p" or kind == "m" or kind == "b") then before = 1 end
         if preface == "copyright" then after = 1 end
         if not preface and kind == "is1" then after = 1 end
         local words = {}
         addRuns(words, node, role)
         if kind == "toolchain" then append(words, " " .. SILE.version, role) end
         local indent = preface == "copyright" and 0 or (kind == "li1" and 12 or kind == "li2" and 24 or kind == "io1" and 14 or kind == "io2" and 28 or kind == "ip" and 9 or 0)
         local lines = wrap(words, fixed(width - indent), role, 0, 1)
         y = y + before * grid
         if y + math.min(#lines, 2) * grid > firstY + (rowsPerPage - 1) * grid then newPage() end
         for _, line in ipairs(lines) do
            local addedNotes = {}
            for _, note in ipairs(line.notes) do
               for _, noteLine in ipairs(note) do addedNotes[#addedNotes + 1] = noteLine end
            end
            local function limit ()
               local n = #pageNotes + #addedNotes
               return firstY + (rowsPerPage - 1 - n - (n > 0 and 1 or 0)) * grid
            end
            if y > limit() then newPage() end
            assert(y <= limit(), "Introduction note cannot fit on a page in " .. opts.name)
            for _, noteLine in ipairs(addedNotes) do pageNotes[#pageNotes + 1] = noteLine end
            if not preface and (node.command == "title" or kind == "is1") then
               drawCenteredLine(line, x, y)
            else
               drawLine(line, rightToLeft and x or x + indent, y, width - indent)
            end
            y = y + (role == "title" and 2 or 1) * grid
         end
         y = y + after * grid
      end
   end
   if preface then finishPage(); return end
   local credits = {}
   for _, node in ipairs(book) do if node.command == "credits" then credits = node end end
   local creditLines = {}
   for _, node in ipairs(credits) do
      local words = {}
      addRuns(words, node, "note")
      for _, line in ipairs(wrap(words, fixed(width), "note", 0, 1)) do
         creditLines[#creditLines + 1] = line
      end
   end
   if y + (#creditLines + #pageNotes + 2) * grid > firstY + rowsPerPage * grid then newPage() end
   y = y + grid
   rule(rightToLeft and x + width - 40 or x, y - grid, 40, 0.6)
   for _, line in ipairs(creditLines) do
      if y > firstY + (rowsPerPage - 1) * grid then newPage() end
      drawLine(line, x, y, width)
      y = y + grid
   end
   finishPage()
end

local function configure (opts)
      screen = opts.medium == "screen"
      for _, name in ipairs({ "link", "heading", "border", "verse", "call", "title", "wj" }) do
         local hex = opts["colour-" .. name] or "000000"
         palette[name] = { r = tonumber(hex:sub(1, 2), 16) / 255, g = tonumber(hex:sub(3, 4), 16) / 255, b = tonumber(hex:sub(5, 6), 16) / 255 }
      end
      pageNumbers = opts["page-numbers"] or "outside"
      if opts.startpage then number = tonumber(opts.startpage) - 1 end
      version = opts.version
      paired = opts.sides == "rv lv"
      flowing = not paired and opts["body-columns"] == "2"
      primaryOutside = opts["primary-column"] == "outside"
      styles.rv[2] = tonumber(opts["rv-font-size"]) or 10.4
      styles.lv[2] = tonumber(opts["lv-font-size"]) or 9.8
      grid = tonumber(opts["rv-line-spacing"]) or 12.5
      secondaryGrid = paired and (tonumber(opts["lv-line-spacing"]) or grid) or grid
      leftRole = opts.sides:match("%S+")
      rtl = { rv = opts["rv-direction"] == "rtl", lv = opts["lv-direction"] == "rtl" }
      editionTitle = opts["edition-title"] or version
      publicationTitle = opts["publication-title"] or ""
      publicationAuthor = opts["publication-author"] or ""
      runningTitle = opts["running-title"] or ""
      copyrightHeading = opts["copyright-heading"] or "Publication information"
      editionLabels = { rv = opts["rv-label"] or "", lv = opts["lv-label"] or "" }
      lineBreaks = { rv = opts["rv-line-breaks"] or "none", lv = opts["lv-line-breaks"] or "none" }
      logos = {}
      for _, role in ipairs({ "opening", "ending", "footer" }) do
         local prefix = "logo-" .. role .. "-"
         if opts[prefix .. "src"] then
            logos[role] = { src = opts[prefix .. "src"], width = tonumber(opts[prefix .. "width"]),
                            height = tonumber(opts[prefix .. "height"]), href = opts[prefix .. "href"] or "" }
         end
      end
      width = SILE.documentState.paperSize[1] - inside - outside
      for _, logo in pairs(logos) do
         if logo.width > width then
            logo.height = logo.height * width / logo.width
            logo.width = width
         end
      end
      column = (paired or flowing) and (width - gutter) / 2 or width
      if paired then column = (width - gutter) * (tonumber(opts["primary-width"]) or 0.5) end
      otherColumn = paired and width - gutter - column or column
      rowsPerPage = math.floor((SILE.documentState.paperSize[2] - bottomMargin - firstY) / grid) - 1
      assert(math.min(column, otherColumn) >= 150 and width >= 260, "Paper is too narrow for this edition and its margins")
      assert(rowsPerPage >= 12, "Paper is too short for this layout and its margins")
end

function class:registerCommands ()
   self:registerCommand("publication", function (opts, nodes)
      configure(opts)
      pagefile, bookPages = opts.pagefile, {}
      local x = startPage()
      local y = firstY + 7 * grid
      if logos.opening then drawLogo("opening", x + (width - logos.opening.width) / 2, firstY) end
      if logos.opening then y = math.max(y, firstY + logos.opening.height + 3 * grid) end
      local function centered (text, role)
         local words = {}; append(words, text, role)
         for _, line in ipairs(wrap(words, fixed(width), role, 0, 1)) do
            drawCenteredLine(line, x, y)
            y = y + 2.5 * grid
         end
      end
      for phrase in opts.fulltitle:gmatch("[^\n]+") do centered(phrase, "title") end
      y = y + 2 * grid
      centered(opts.title, "subtitle")
      centered(editionTitle, "subtitle")
      centered(opts.order, "outline")
      y = firstY + (rowsPerPage - 5) * grid
      for _, node in ipairs(nodes) do
         if node.command == "cover-credit" then
            local words = {}; addRuns(words, node, "note")
            for _, line in ipairs(wrap(words, fixed(width), "note", 0, 1)) do
               drawCenteredLine(line, x, y); y = y + grid
            end
         end
      end
      bookPages[#bookPages + 1] = "TITLE\t" .. number
      for _, node in ipairs(nodes) do
         if node.command == "copyright" then
            bookPages[#bookPages + 1] = "COPYRIGHT\t" .. (number + 1)
            frontMatter(node, { name = "Copyright" }, "copyright")
         end
      end
      local function contentsPage ()
         x, y = startPage(), firstY
         label("Contents", "title", x, y); y = y + 3 * grid
         footer(x)
      end
      openRecto()
      bookPages[#bookPages + 1] = "CONTENTS\t" .. (number + 1)
      contentsPage()
      local preface
      for _, node in ipairs(nodes) do
         if node.command == "entry" then
            local words = {}
            append(words, node.options.code == "FRT" and node.options.name or node.options.code .. "   " .. node.options.name, "outline")
            local lines = wrap(words, fixed(width - 45), "outline", 0, 1)
            if y + (#lines - 1) * grid > firstY + (rowsPerPage - 1) * grid then contentsPage() end
            local rightToLeft = isRightToLeft(leftRole)
            label(node.options.page == "0" and "—" or node.options.page, "outline", rightToLeft and x or x + width, y, not rightToLeft)
            for _, line in ipairs(lines) do drawLine(line, rightToLeft and x + 45 or x, y, width - 45); y = y + grid end
         elseif node.command == "preface" then preface = node end
      end
      if preface then
         openRecto()
         bookPages[#bookPages + 1] = "FRT\t" .. (number + 1)
         frontMatter(preface, { name = "Preface" }, true)
      end
   end)
   self:registerCommand("book", function (opts, book)
      configure(opts)
      if opts.recto == "true" then openRecto() end
      if bookPages then bookPages[#bookPages + 1] = opts.code .. "\t" .. (number + 1) end
      fonts, cache, pieceCache = {}, {}, {}
      noteNumber = 0
      books[#books + 1] = opts.name
      frontMatter(book, opts)
      local rows = {}
      for _, node in ipairs(book) do
         if node.command == "section" then
            for _, row in ipairs(sectionRows(node)) do rows[#rows + 1] = row end
         end
      end
      local endingStart = #rows + 1
      local endings, count = {}, 0
      for _, side in ipairs(paired and { "rv", "lv" } or { leftRole }) do
         local words = { ref = "1:1" }
         for r = #rows, 1, -1 do
            local line = rows[r].left or rows[r].right
            if line and #line > 0 then words.ref = line[#line].ref; break end
         end
         append(words, opts[side .. "-colophon"] or "", "colophon")
         endings[side] = wrap(words, fixed(flowing and width or (paired and side == "lv" and otherColumn or column)), "colophon", 0, 1)
         count = math.max(count, #endings[side])
      end
      if count > 0 then
         rows[#rows].keep = true
         rows[#rows + 1] = { notes = {}, keep = true, bw = 0 }
         for r = 1, count do
            rows[#rows + 1] = { left = endings[leftRole][r], right = paired and endings.lv[r] or nil,
                               notes = {}, keep = r < count, bw = 0 }
         end
      end
      if opts.toolchain then
         local words = {}
         append(words, opts.toolchain .. " " .. SILE.version, "colophon")
         rows[#rows].keep = true
         rows[#rows + 1] = { notes = {}, keep = true, bw = 0 }
         for _, line in ipairs(wrap(words, fixed(width), "colophon", 0, 1)) do
            rows[#rows].keep = true
            rows[#rows + 1] = { full = line, notes = {}, bw = 0 }
         end
         for _, node in ipairs(book) do
            if node.command == "reading-link" then
               local linked = {}; addRuns(linked, node, "colophon")
               for _, line in ipairs(wrap(linked, fixed(width), "colophon", 0, 1)) do
                  rows[#rows].keep = true
                  rows[#rows + 1] = { full = line, notes = {}, bw = 0 }
               end
            end
         end
      end
      if logos.ending then
         rows[#rows].keep = true
         rows[#rows + 1] = { notes = {}, keep = true, bw = 0 }
         for r = 1, math.ceil(logos.ending.height / grid) do
            rows[#rows].keep = true
            rows[#rows + 1] = { logo = r == 1, notes = {}, bw = 0 }
         end
      end
      if flowing then
         -- End matter spans both columns, below the final balanced scripture.
         for i = endingStart, #rows do
            rows[i].span = true
            if rows[i].left then rows[i].full, rows[i].left = rows[i].left, nil end
         end
      end
      renderBody(rows, opts.name)
   end)
end

function class:finish ()
   if pagefile then
      local file = assert(io.open(pagefile, "w"))
      file:write(table.concat(bookPages, "\n") .. "\n"); file:close()
   end
   SILE.outputter:setMetadata("Title", publicationTitle .. " · " .. table.concat(books, ", ") .. " · " .. editionTitle)
   SILE.outputter:setMetadata("Author", publicationAuthor)
   SILE.outputter:finish()
end

return class
