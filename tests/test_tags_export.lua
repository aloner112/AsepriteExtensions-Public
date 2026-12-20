-- Aseprite 1.3.18.7 批次測試。以模擬視窗呼叫外掛命令，實際寫入並重新開啟動畫。
-- 從專案根目錄執行，使用獨立暫存目錄，保留輸出供人工檢查。
local root = app.fs.joinPath(app.fs.tempPath, "TagsExport-" .. math.random(1000000000))
assert(not app.fs.isDirectory(root))
app.fs.makeDirectory(root)
assert(app.fs.isDirectory(root))
print(root)
local source = Sprite(8, 8)
for i = 1, 4 do
  if i > 1 then
    source:newEmptyFrame(i)
  end
  local image = Image(8, 8)
  image:drawPixel(i, i, app.pixelColor.rgba(255, 0, 0, 255))
  source:newCel(source.layers[1], source.frames[i], image)
end
-- 先建完所有影格，避免插入新格時延長前一個標籤的範圍。
for i, name in ipairs({"one", "two", "three", "four"}) do
  source:newTag(i, i).name = name
end

-- 測試替身只提供主視窗使用的介面。按鈕仍呼叫正式的匯出流程。
local format, command
local data = {
  root = root, base = "Hero", layers = "Visible layers",
  combined = true, separate = true, mergeFolder = "", splitFolder = "Split",
  tag2 = true, tag4 = true, numbered = true, order = "Export order"
}
local buttons = {}
-- 接收視窗設定，回傳可串接控制項的測試視窗。
function Dialog(options)
  -- 測試視窗同時存放表單資料及動態加入的控制項方法。
  ---@type table<string, table|function>
  local dialog = {data = data}
  -- 忽略排版參數並回傳視窗。
  local function chain(self)
    return self
  end
  for _, key in ipairs({"entry", "combobox", "check", "newrow", "separator", "modify", "close"}) do
    dialog[key] = chain
  end
  -- 記錄按鈕設定 spec 的回呼，回傳視窗。
  function dialog:button(spec)
    buttons[spec.id] = spec.onclick
    return self
  end
  -- 模擬點擊本輪格式按鈕，無回傳值。
  function dialog:show()
    buttons[format]()
  end
  return dialog
end

dofile("extensions/AlonerTagsExport/main.lua")
init {
  path = "extensions/AlonerTagsExport",
  -- 從命令設定 spec 取得入口，無回傳值。
  newCommand = function(plugin, spec)
    command = spec.onclick
  end
}
for _, ext in ipairs({"gif", "webp", "png"}) do
  format = ext
  local png = ext == "png"
  data.order = png and "File tag order" or "Export order"
  app.sprite = source
  print(ext)
  command()
  assert(app.sprite == source and #source.frames == 4)
  local suffix = png and "_0001.png" or "." .. ext
  local split = app.fs.joinPath(root, "Split")
  assert(app.fs.isFile(app.fs.joinPath(split, (png and "Hero_02two" or "Hero_01two") .. suffix)))
  assert(app.fs.isFile(app.fs.joinPath(split, (png and "Hero_04four" or "Hero_02four") .. suffix)))
  local path = app.fs.joinPath(root, "Hero" .. suffix)
  assert(app.fs.isFile(path))
  if png then
    assert(app.fs.isFile(app.fs.joinPath(root, "Hero_0002.png")))
  else
    local result = Sprite {fromFile = path}
    assert(#result.frames == 2)
    result:close()
  end
end
print("Tags export checks passed")
