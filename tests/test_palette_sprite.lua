-- Aseprite 1.3.18.7 批次整合測試。從根目錄執行，僅在暫存目錄建立測試作品。
dofile("tests/test_palette_name.lua")
dofile("extensions/AlonerPaletteName/main.lua")
-- 用命令接收器代替外掛管理員，檢查載入和註冊，不在批次模式開視窗。
local plugin = {path="extensions/AlonerPaletteName"}
-- 接收命令規格並檢查名稱和入口，無回傳值。
function plugin:newCommand(spec)
  assert(spec.title == "Palette name by Aloner" and type(spec.onclick) == "function")
end
init(plugin)
exit()
local actions = dofile("extensions/AlonerPaletteName/actions.lua")
-- 測試同色異索引、中文屬性及四種選取方式。
local sprite = Sprite(4, 1, ColorMode.INDEXED)
local red = Color{r=255, g=0, b=0}
local name = "[莉娜]膚色-1亮色"
actions.rename(sprite, 1, name)
actions.write(sprite, 1, red)
actions.write(sprite, 2, red)
local cel = sprite.cels[1]
cel.image:drawPixel(0, 0, 1)
cel.image:drawPixel(1, 0, 2)
cel.image:drawPixel(2, 0, 2)
local entries = actions.read(sprite)
-- 透明索引不計入使用量，同色異索引要分別檢查名稱。
local result = actions.audit(sprite, entries)
assert(#result[1] == 0 and #result[2] == 1 and result[2][1].index == 2)
assert(#result[3] == #entries-2 and result[3][1].index == 0)
actions.write(sprite, 3, red)
assert(actions.audit(sprite, actions.read(sprite))[3][2].index == 3)
assert(sprite == app.sprite and app.sprite == app.sprite)
app.fgColor = Color{index=2}
assert(app.fgColor.index == 2 and app.fgColor.rgbaPixel == red.rgbaPixel)
assert(entries[2].name == name and entries[3].name == "")
assert(entries[2].pixel == red.rgbaPixel and entries[3].pixel == red.rgbaPixel)
-- 以索引、修飾鍵和預期寬度檢查連續選區，無回傳值。
local function check(index, shift, alt, width)
  assert(actions.selectPixels(sprite, cel, entries[index+1], shift, alt))
  assert(sprite.selection.bounds.width == width)
end
check(1, false, false, 1)
check(2, true, false, 3)
check(1, false, true, 2)
check(2, true, true, 2)
check(1, true, true, 0)
local file = app.fs.joinPath(app.fs.tempPath, "aloner-test-" .. os.time() .. ".aseprite")
assert(not app.fs.isFile(file))
sprite:saveAs(file)
sprite:close()
local saved = Sprite{fromFile=file}
assert(actions.read(saved)[2].name == name)
assert(actions.read(saved)[2].pixel == red.rgbaPixel)
saved:close()
os.remove(file)
-- 模擬只有索引註解的舊文件，先在記憶體對應，再保存並測試關閉外掛期間的變更。
local reordered = Sprite(2, 1)
-- 依紅色分量陣列建立測試色盤，模擬原生排序和長度變更，無回傳值。
local function setOrder(order)
  local palette = Palette(#order)
  for i, value in ipairs(order) do
    palette:setColor(i-1, Color{r=value, g=10, b=15, a=255})
  end
  reordered:setPalette(palette)
end
setOrder{11,22,33,44}
local notes = reordered.properties("aloner/aloner-palette-name")
notes.note0, notes.note1, notes.note2 = "甲", "乙", "丙"
-- 傳入各索引預期的名稱，檢查整份色盤，無回傳值。
local function checkNames(expected)
  local current = actions.read(reordered)
  assert(#current == #expected)
  for i, label in ipairs(expected) do
    assert(current[i].name == label, "色票名稱錯位 #" .. (i-1))
  end
end
checkNames{"甲","乙","丙",""}
setOrder{33,11,44,22}
checkNames{"丙","甲","","乙"}
assert(notes.paletteCount == nil and notes.note0 == "甲")
actions.rename(reordered, 2, "丁")
assert(notes.paletteCount == 4)
setOrder{55,22,33}
checkNames{"","乙","丙"}
app.undo()
checkNames{"丙","甲","丁","乙"}
setOrder{22,11,33,44,55}
reordered:saveAs(file)
reordered:close()
reordered = Sprite{fromFile=file}
checkNames{"乙","甲","丙","丁",""}
actions.rename(reordered, 1, "新甲")
setOrder{33,11,22}
checkNames{"丙","新甲","乙"}
reordered.palettes[1]:resize(2)
checkNames{"丙","新甲"}
reordered.palettes[1]:resize(4)
checkNames{"丙","新甲","",""}
actions.write(reordered, 0, reordered.palettes[1]:getColor(1))
checkNames{"丙","新甲","",""}
setOrder{55,11,11}
checkNames{"","新甲","丙"}
-- 相同 RGB 的不同透明度必須分開追蹤。
actions.write(reordered, 1, Color{r=11,g=10,b=15,a=128})
local swap = Palette(2)
swap:setColor(0, reordered.palettes[1]:getColor(2))
swap:setColor(1, reordered.palettes[1]:getColor(1))
reordered:setPalette(swap)
checkNames{"丙","新甲"}
reordered:close()
os.remove(file)
local rgb = Sprite(3, 1)
actions.write(rgb, 1, red)
local layerCel = rgb.cels[1]
layerCel.image:drawPixel(1, 0, red.rgbaPixel)
layerCel.image:drawPixel(2, 0, Color{r=255,g=0,b=0,a=128}.rgbaPixel)
layerCel.position = Point(-1, 0)
assert(actions.selectPixels(rgb, layerCel, actions.read(rgb)[2]))
assert(rgb.selection.bounds.x == 0 and rgb.selection.bounds.width == 1)
-- 第二影格的隱藏圖層也要計入，重複像素只列一次。
local hidden = rgb:newLayer()
hidden.isVisible = false
local frame = rgb:newEmptyFrame(2)
local extra = rgb:newCel(hidden, frame)
local other = Color{r=7,g=9,b=21,a=37}
extra.image:drawPixel(0, 0, other.rgbaPixel)
extra.image:drawPixel(1, 0, other.rgbaPixel)
actions.write(rgb, 2, red)
result = actions.audit(rgb, actions.read(rgb))
assert(#result[1] == 2 and result[1][1].label == "#07091525")
assert(result[1][2].label == "#FF000080")
assert(#result[2] >= 2 and rgb.selection.bounds.width == 1)
assert(actions.reveal(rgb, result[1][1]))
assert(app.frame.frameNumber == 2 and app.layer == hidden and hidden.isVisible)
assert(rgb.selection.bounds.width == 2)
assert(actions.reveal(rgb, result[2][1]))
assert(app.frame.frameNumber == 1 and rgb.selection.bounds.width == 1)
-- 同一影格中跨群組的命中像素要合併，較晚影格也有同色時仍定位第一格。
local group = rgb:newGroup()
local sibling = rgb:newLayer()
sibling.parent = group
group.isVisible = false
sibling.isVisible = false
local second = rgb:newCel(sibling, rgb.frames[1])
second.image:drawPixel(2, 0, red.rgbaPixel)
extra.image:drawPixel(2, 0, red.rgbaPixel)
app.frame = 2
assert(actions.reveal(rgb, result[2][1]))
assert(app.frame.frameNumber == 1 and group.isVisible and sibling.isVisible)
assert(rgb.selection.bounds.width == 3 and not rgb.selection:contains(1, 0))
local unused = result[3]
assert(actions.removeUnused(rgb, {unused[1]}) == 1)
assert(#actions.read(rgb) == #unused+#result[2]-1)
assert(actions.removeUnused(rgb, actions.audit(rgb, actions.read(rgb))[3]))
assert(#actions.audit(rgb, actions.read(rgb))[3] == 0)
rgb:close()
-- RGB 全文件替換須精確比對 RGBA，跨影格、隱藏圖層和磚塊庫，且一次復原。
local artwork = Sprite(3, 1)
local original = artwork.cels[1].image
local old = Color{r=32,g=60,b=90,a=150}
local similar = Color{r=32,g=60,b=90,a=149}
actions.write(artwork, 1, old)
actions.write(artwork, 2, old)
actions.rename(artwork, 1, name)
original:drawPixel(0, 0, old.rgbaPixel)
original:drawPixel(1, 0, similar.rgbaPixel)
local invisible = artwork:newLayer()
invisible.isVisible = false
local later = artwork:newCel(invisible, artwork:newEmptyFrame(2))
later.image:drawPixel(2, 0, old.rgbaPixel)
local library = artwork:newTileset(Rectangle(0, 0, 2, 2), 2)
local pattern = Image(2, 2)
for pixel in pattern:pixels() do
  pixel(old.rgbaPixel)
end
library:tile(1).image = pattern
artwork.selection = Selection(Rectangle(1, 0, 1, 1))
-- 傳入預期色票與像素顏色，確認未選中的重複色票、不同透明度及選區均保留，無回傳值。
local function checkWrite(swatch, paint)
  local colors = actions.read(artwork)
  assert(colors[2].pixel == swatch.rgbaPixel and colors[2].name == name)
  assert(colors[3].pixel == old.rgbaPixel)
  assert(original:getPixel(0, 0) == paint.rgbaPixel)
  assert(original:getPixel(1, 0) == similar.rgbaPixel and original:getPixel(2, 0) == 0)
  assert(later.image:getPixel(2, 0) == paint.rgbaPixel and not invisible.isVisible)
  assert(library:tile(1).image:getPixel(0, 0) == paint.rgbaPixel)
  assert(artwork.selection.bounds.x == 1 and artwork.selection.bounds.width == 1)
end
actions.write(artwork, 1, other, false)
checkWrite(other, old)
app.undo()
checkWrite(old, old)
actions.write(artwork, 1, other, true)
checkWrite(other, other)
app.undo()
checkWrite(old, old)
artwork:close()
local gray = Sprite(2, 1, ColorMode.GRAY)
gray.cels[1].image:drawPixel(0, 0, app.pixelColor.graya(65, 93))
result = actions.audit(gray, actions.read(gray))
assert(#result[1] == 1 and result[1][1].label == "#4141415D")
gray:close()
-- 在獨立測試文件反覆縮放原生色盤，確認舊查色快照不妨礙重新讀取。
local resized = Sprite(2, 2)
local initial = actions.read(resized)
local snapshot = actions.audit(resized, initial)
for step = 1, 100 do
  local size = 2 + math.abs(50-step)
  resized.palettes[1]:resize(size)
  local current = actions.read(resized)
  assert(#current == size and current[size].index == size-1)
end
assert(#snapshot[3] == #initial)
resized:close()
-- 刪除中間色票後，原本的索引、透明色與名稱要一起移動。
local indexed = Sprite(3, 1, ColorMode.INDEXED)
indexed.transparentColor = 4
local image = indexed.cels[1].image
image:drawPixel(0, 0, 2)
image:drawPixel(1, 0, 4)
image:drawPixel(2, 0, 6)
actions.rename(indexed, 6, name)
local before = actions.read(indexed)
local stale = actions.audit(indexed, before)[3]
image:drawPixel(0, 0, stale[1].index)
assert(not actions.removeUnused(indexed, stale))
assert(#actions.read(indexed) == #before)
image:drawPixel(0, 0, 2)
local tileset = indexed:newTileset(Rectangle(0, 0, 2, 2), 2)
local tile = Image(2, 2, ColorMode.INDEXED)
for pixel in tile:pixels() do
  pixel(6)
end
tileset:tile(1).image = tile
assert(actions.removeUnused(indexed, actions.audit(indexed, before)[3]))
local after = actions.read(indexed)
assert(#after == 3 and after[3].name == name and after[3].pixel == before[7].pixel)
assert(indexed.transparentColor == 1 and image:getPixel(1, 0) == 1)
assert(image:getPixel(0, 0) == 0 and image:getPixel(2, 0) == 2)
assert(tileset:tile(1).image:getPixel(0, 0) == 2)
app.undo()
local restored = actions.read(indexed)
assert(#restored == #before and restored[7].name == name)
assert(indexed.transparentColor == 4 and image:getPixel(2, 0) == 6)
assert(tileset:tile(1).image:getPixel(0, 0) == 6)
indexed:close()
-- 批次環境驗證顏色事件可註冊及解除。
for _, event in ipairs({"fgcolorchange", "bgcolorchange"}) do
  local listener = app.events:on(event, function() end)
  app.events:off(listener)
end
print("Sprite OK")
