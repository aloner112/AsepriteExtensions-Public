-- Aseprite 1.3.18.7 文件操作。write 寫入或全文件換色，audit 查色，reveal 定位選取，removeUnused 整理色盤。
local M = {}
-- 命名空間配合 package.json，保留舊版 note 欄位並加入命名時的色盤快照。
local namespace = "aloner/aloner-palette-name"
-- 舊文件在首次自動建立對照之前，暫以本次開啟後首次讀取的色盤為準。
local legacy = {}
-- 每個色值用八位十六進位文字，分段避免超過文件字串長度限制。
local chunkSize = 4096

-- 傳入色票陣列，回傳按順序串接的完整 RGBA 對照，包含未命名色票。
local function signature(entries)
  local values = {}
  for i, entry in ipairs(entries) do
    values[i] = string.format("%08x", entry.pixel & 0xffffffff)
  end
  return table.concat(values)
end

-- 傳入文件屬性，回傳已存對照；舊版沒有對照時回傳 nil。
local function savedSignature(props)
  if not props.paletteCount then return nil end
  local parts = {}
  for i = 1, math.ceil(props.paletteCount/chunkSize) do
    parts[i] = props["paletteRGBA" .. i] or ""
  end
  return table.concat(parts)
end

-- 傳入舊色盤、目前色票與文件屬性，只在記憶體配對名稱，不在原生操作期間寫入復原紀錄。
local function resolveNames(old, entries, props)
  local remaining, matched = {}, {}
  for i = 1, #old//8 do
    local pixel = tonumber(old:sub(i*8-7, i*8), 16)
    local name = props["note" .. (i-1)] or ""
    if entries[i] and entries[i].pixel & 0xffffffff == pixel then
      entries[i].name = name
      matched[i] = true
    else
      -- 同色優先留在原位，其餘依出現順序配對。空名稱也必須佔一個位置。
      local queue = remaining[pixel] or {next=1}
      queue[#queue+1] = name
      remaining[pixel] = queue
    end
  end
  for i, entry in ipairs(entries) do
    if not matched[i] then
      local queue = remaining[entry.pixel & 0xffffffff]
      if queue and queue.next <= #queue then
        entry.name = queue[queue.next]
        queue.next = queue.next+1
      end
    end
  end
end

-- 讀取指定文件，回傳依原始索引排列的色票陣列。無文件時回傳空陣列。
function M.read(sprite)
  local entries = {}
  if not sprite then return entries end
  local palette = sprite.palettes[1]
  local props = sprite.properties(namespace)
  for index = 0, #palette-1 do
    local color = palette:getColor(index)
    entries[index+1] = {
      index=index, name="",
      color=color, pixel=color.rgbaPixel
    }
  end
  local current = signature(entries)
  local old = savedSignature(props)
  if not old then
    legacy[sprite.id] = legacy[sprite.id] or current
    old = legacy[sprite.id]
  end
  if old == current then
    for i, entry in ipairs(entries) do entry.name = props["note" .. (i-1)] or "" end
  else
    resolveNames(old, entries, props)
  end
  return entries
end

-- 傳入文件和已配對的色票，在呼叫端交易內一起更新名稱、色值及長度，無回傳值。
local function storeNames(sprite, entries)
  local props = sprite.properties(namespace)
  local oldSize = props.paletteCount or #(legacy[sprite.id] or "")//8
  local current = signature(entries)
  for i = 1, math.max(oldSize, #entries) do
    local key = "note" .. (i-1)
    local name = entries[i] and entries[i].name or ""
    if (props[key] or "") ~= name then props[key] = name end
  end
  for i = 1, math.ceil(math.max(oldSize, #entries)/chunkSize) do
    local key = "paletteRGBA" .. i
    local part = current:sub((i-1)*chunkSize*8+1, i*chunkSize*8)
    if props[key] ~= part then props[key] = part end
  end
  if props.paletteCount ~= #entries then props.paletteCount = #entries end
end

-- 將完整名稱存至指定文件與索引，空字串表示清除。無回傳值。
function M.rename(sprite, index, name)
  local entries = M.read(sprite)
  entries[index+1].name = name
  app.transaction("編輯色票名稱", function() storeNames(sprite, entries) end)
end

-- 依文件模式和色票回傳像素值。索引模式須區分同色的不同索引。
local function pixelValue(sprite, entry)
  if sprite.colorMode == ColorMode.INDEXED then return entry.index end
  if sprite.colorMode == ColorMode.GRAY then return entry.color.grayPixel end
  return entry.pixel
end

-- 將影像中符合指定像素的區段加到選區，依文件、原點及磚塊翻轉旗標換算座標。回傳是否命中。
local function addHits(sprite, image, pos, wanted, hits, flags)
  local found = false
  -- 裁切至畫布範圍，每段連續像素合併為一個矩形。
  local left = math.max(0, -pos.x)
  local right = math.min(image.width, sprite.width-pos.x)
  for y = math.max(0, -pos.y), math.min(image.height, sprite.height-pos.y)-1 do
    local start
    for x = left, right do
      local u, v = x, y
      if flags then
        if flags & 0x80000000 ~= 0 then u = image.width-1-u end
        if flags & 0x40000000 ~= 0 then v = image.height-1-v end
        if flags & 0x20000000 ~= 0 then u, v = v, u end
      end
      if x < right and u < image.width and v < image.height and image:getPixel(u, v) == wanted then
        start = start or x
      elseif start then
        hits:add(Rectangle(start+pos.x, y+pos.y, x-start, 1))
        found = true
        start = nil
      end
    end
  end
  return found
end

-- 傳入文件、目前圖格、色票及 Shift、Alt 狀態，更新選區，回傳是否有可用圖格。
function M.selectPixels(sprite, cel, entry, shift, alt)
  if not cel or cel.layer.isTilemap then return false end
  local hits = Selection()
  addHits(sprite, cel.image, cel.position, pixelValue(sprite, entry), hits)
  local result = Selection()
  if shift or alt then result:add(sprite.selection) end
  if shift and alt then
    result:intersect(hits)
  elseif alt then
    result:subtract(hits)
  else
    result:add(hits)
  end
  sprite.selection = result
  return true
end

-- 傳入文件與依索引排列的色票，回傳三組查色結果。只讀取原始圖格，不合成圖層。
function M.audit(sprite, entries)
  local pc = app.pixelColor
  local indexed = sprite.colorMode == ColorMode.INDEXED
  local gray = sprite.colorMode == ColorMode.GRAY
  local alpha = gray and pc.grayaA or pc.rgbaA
  -- 用像素值去重，避免逐像素搜尋整份色盤。
  local used = {}
  local transparent = sprite.transparentColor

  -- 傳入影像及背景層旗標，累積非透明像素，無回傳值。
  local function collect(image, background)
    for it in image:pixels() do
      local value = it()
      if indexed then
        if background or value ~= transparent then used[value] = true end
      elseif alpha(value) ~= 0 then
        used[value] = true
      end
    end
  end

  for _, cel in ipairs(sprite.cels) do
    local layer = cel.layer
    if layer.isTilemap then
      local tileset, seen = layer.tileset, {}
      for it in cel.image:pixels() do
        -- 磚塊值最高三位為翻轉旗標，不影響用色。索引零是空磚。
        local id = it() & 0x1fffffff
        if id > 0 and not seen[id] then
          seen[id] = true
          local tile = tileset:tile(id)
          if tile then collect(tile.image, false) end
        end
      end
    else
      collect(cel.image, layer.isBackground)
    end
  end

  local missing, unnamed, unused = {}, {}, {}
  local known = {}
  for _, entry in ipairs(entries) do
    local value = pixelValue(sprite, entry)
    known[value] = true
    if not used[value] then
      unused[#unused+1] = entry
    elseif entry.name == "" then
      unnamed[#unnamed+1] = entry
    end
  end
  for value in pairs(used) do
    if not known[value] then missing[#missing+1] = value end
  end
  table.sort(missing)
  for i, value in ipairs(missing) do
    local color, label
    if indexed then
      label = "無效索引 #" .. value
    elseif gray then
      color = Color{gray=pc.grayaV(value), alpha=alpha(value)}
    else
      color = Color{r=pc.rgbaR(value), g=pc.rgbaG(value), b=pc.rgbaB(value), a=alpha(value)}
    end
    if color then
      label = string.format("#%02X%02X%02X%02X", color.red, color.green, color.blue, color.alpha)
    end
    missing[i] = {color=color, label=label, value=value}
  end
  return {missing, unnamed, unused}
end

-- 傳入文件、圖格、像素值與選區，加入所有命中的畫布像素，回傳圖格是否命中。
local function collectHits(sprite, cel, wanted, hits)
  local layer, pos = cel.layer, cel.position
  if sprite.colorMode == ColorMode.INDEXED and not layer.isBackground
      and wanted == sprite.transparentColor then return false end
  if not layer.isTilemap then
    return addHits(sprite, cel.image, pos, wanted, hits)
  end
  local tileset, found = layer.tileset, false
  local size = tileset.grid.tileSize
  for it in cel.image:pixels() do
    local flags = it()
    local id = flags & 0x1fffffff
    local tile = id > 0 and tileset:tile(id)
    if tile then
      local origin = Point(pos.x+it.x*size.width, pos.y+it.y*size.height)
      if addHits(sprite, tile.image, origin, wanted, hits, flags) then found = true end
    end
  end
  return found
end

-- 傳入目前文件和查色項目，定位最早有畫布內像素的影格，回傳是否成功。
function M.reveal(sprite, item)
  local wanted = item.value or pixelValue(sprite, item)
  -- 圖格陣列不保證按時間排序，先依影格分桶。
  local frames = {}
  for _, cel in ipairs(sprite.cels) do
    local n = cel.frameNumber
    frames[n] = frames[n] or {}
    table.insert(frames[n], cel)
  end
  for n = 1, #sprite.frames do
    local hits, layers = Selection(), {}
    for _, cel in ipairs(frames[n] or {}) do
      if collectHits(sprite, cel, wanted, hits) then
        layers[#layers+1] = cel.layer
      end
    end
    if #layers > 0 then
      app.frame = n
      app.layer = layers[1]
      app.transaction("定位同色像素", function()
        for _, layer in ipairs(layers) do
          local current = layer
          while current ~= sprite do
            if not current.isVisible then current.isVisible = true end
            current = current.parent
          end
        end
        sprite.selection = hits
      end)
      return true
    end
  end
  return false
end

-- 依像素對照表建立影像副本，無須改動時回傳 nil。只有 RGB 局部對照允許略過未列出的值。
local function remapped(image, map, partial)
  local copy
  for it in image:pixels() do
    local old = it()
    local new = map[old]
    if new == nil and not partial then error("存在無法對應的像素索引 #" .. old) end
    if new ~= nil and new ~= old then
      copy = copy or image:clone()
      copy:drawPixel(it.x, it.y, new)
    end
  end
  return copy
end

-- 傳入文件和像素對照表。連結圖格只更新一次，磚塊圖層須改磚塊庫而非圖塊編號。無回傳值。
local function remapImages(sprite, map)
  local partial = sprite.colorMode == ColorMode.RGB
  local seen = {}
  for _, cel in ipairs(sprite.cels) do
    local image = cel.image
    if not cel.layer.isTilemap and not seen[image.id] then
      seen[image.id] = true
      local copy = remapped(image, map, partial)
      if copy then image:drawImage(copy, Point(0, 0), 255, BlendMode.SRC) end
    end
  end
  for _, tileset in ipairs(sprite.tilesets) do
    local i = 1
    while tileset:tile(i) do
      local tile = tileset:tile(i)
      local copy = remapped(tile.image, map, partial)
      if copy then tile.image = copy end
      i = i+1
    end
  end
end

-- 傳入文件、原始索引、新色和是否同步替換 RGB 像素。色票、註解對照與影像可一起復原，無回傳值。
function M.write(sprite, index, color, replacePixels)
  local entries = M.read(sprite)
  local entry = entries[index+1]
  local replace = replacePixels and sprite.colorMode == ColorMode.RGB
  local label = replace and "寫入色票並替換全文件同色像素" or "寫入色票並保留名稱"
  app.transaction(label, function()
    local palette = sprite.palettes[1]
    palette:setColor(index, color)
    local newPixel = palette:getColor(index).rgbaPixel
    if replace and entry.pixel ~= newPixel then
      remapImages(sprite, {[entry.pixel]=newPixel})
    end
    entry.pixel = newPixel
    storeNames(sprite, entries)
  end)
end

-- 傳入目前文件和確認過的未使用色票清單。重新檢查使用情形，回傳刪除數量或 nil 與原因。
function M.removeUnused(sprite, requested)
  if #sprite.palettes ~= 1 then return nil, "多色盤文件無法安全重排索引。" end
  local entries = M.read(sprite)
  local unused = {}
  for _, entry in ipairs(M.audit(sprite, entries)[3]) do unused[entry.index] = entry end
  local indexed = sprite.colorMode == ColorMode.INDEXED
  local remove = {}
  for _, item in ipairs(requested) do
    local current = unused[item.index]
    if not current or current.pixel ~= item.pixel or current.name ~= item.name then
      return nil, "查色結果已變更，請重新確認。"
    end
    if not indexed or item.index ~= sprite.transparentColor then remove[item.index] = true end
  end
  -- 未放上畫布的磚塊仍可能使用這些索引，保留其色票以免破壞磚塊庫。
  if indexed then
    for _, tileset in ipairs(sprite.tilesets) do
      local i = 1
      while tileset:tile(i) do
        for it in tileset:tile(i).image:pixels() do remove[it()] = nil end
        i = i+1
      end
    end
  end
  local kept, map = {}, {}
  for _, entry in ipairs(entries) do
    if not remove[entry.index] then
      map[entry.index] = #kept
      kept[#kept+1] = entry
    end
  end
  if #kept == 0 then kept[1] = entries[1] end
  if #kept == #entries then return nil, "需保留透明索引、磚塊庫用色或最後一個色票。" end
  local palette = Palette(#kept)
  for i, entry in ipairs(kept) do palette:setColor(i-1, entry.color) end
  local transparent = sprite.transparentColor
  app.transaction("刪除未使用的顏色", function()
    if indexed then remapImages(sprite, map) end
    sprite:setPalette(palette)
    if indexed and transparent ~= map[transparent] then sprite.transparentColor = map[transparent] end
    storeNames(sprite, kept)
  end)
  return #entries-#kept
end

return M
