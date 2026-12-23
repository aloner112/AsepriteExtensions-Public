-- Lua 5.4 或 Aseprite 批次測試。以模擬畫布檢查 main.lua 的列數、點擊座標及查色操作。
local path = "extensions/AlonerPaletteName"
local canvas, toggle, audit, results, closed, revealed, removed
local tabs = {}
local function noop() end
-- 以單一群組的 30 個色票填滿測試面板。
local entries = {}
for i = 1, 30 do
  entries[i] = {index=i-1, name="色票", pixel=i}
end
-- 分開記錄原生事件與計時器，檢查事件中沒有讀取文件或重繪。
local listeners, tick = {}, nil
local reads, scans, paints = 0, 0, 0
local appMock = {
  sprite={palettes={entries}}, fgColor={index=0, rgbaPixel=1}, bgColor={index=1, rgbaPixel=2},
  fs={joinPath=function(dir, file) return dir .. "/" .. file end},
  events={on=function(_, event, handler) listeners[event] = handler end}
}
-- 用簡化的對話框取代實際 GUI。
local dialog = {newrow=noop, show=noop, repaint=function() paints = paints+1 end}
-- 保存查色入口，傳入按鈕設定，無回傳值。
function dialog:button(spec)
  if spec.text == "全文件查色" then audit = spec.onclick end
end
-- 收集主面板及查色畫布的事件，傳入畫布設定，無回傳值。
function dialog:canvas(spec)
  if spec.id == "results" then
    results = spec
    return
  end
  assert(not canvas)
  canvas = spec
end
-- 保存各查色分頁的點擊事件，傳入單選設定，無回傳值。
function dialog:radio(spec)
  tabs[#tabs+1] = spec.onclick
end
-- 記錄視窗關閉，無參數與回傳值。
function dialog:close()
  closed = true
end
local mock = {
  read=function()
    reads = reads+1
    return appMock.sprite.palettes[1]
  end,
  audit=function()
    scans = scans+1
    return {{{label="#010203FF"}}, {entries[1]}, {entries[2], entries[3]}}
  end,
  reveal=function(_, item) revealed = item return true end,
  removeUnused=function(_, items) removed = items return #items end
}
-- 隔離 Aseprite 全域物件，避免更動實際文件或顏色。
local env = setmetatable({
  ColorMode={RGB=1, INDEXED=2, GRAY=3},
  app=appMock, Dialog=function() return dialog end,
  Timer=function(spec)
    tick = spec.ontick
    return {start=noop}
  end,
  Color=function(spec) return spec end, Rectangle=noop, MouseButton={LEFT=1, RIGHT=2},
  dofile=function(file)
    if file == path .. "/actions.lua" then
      return mock
    end
    return dofile(file)
  end
}, {__index=_G})
assert(loadfile(path .. "/main.lua", "t", env))()
env.init{path=path, newCommand=function(_, spec) toggle=spec.onclick end}
toggle()

-- 傳入模擬高度與預期色票數，檢查群組標題、提示列和最後一個色票，無回傳值。
local function check(height, expected)
  local drawn = 0
  local gc = {
    width=340, height=height, fillRect=noop, save=noop, restore=noop,
    beginPath=noop, rect=noop, clip=noop,
    measureText=function() return {height=12} end
  }
  function gc:fillText(value, x, y)
    if x == 60 then
      drawn = drawn+1
      assert(y == (drawn+1)*24+6)
    end
  end
  canvas.onpaint{context=gc}
  assert(drawn == expected)
  appMock.fgColor = {index=0, rgbaPixel=1}
  canvas.onmousedown{x=40, y=height-5, button=1}
  assert(appMock.fgColor.index == 0)
  canvas.onmousedown{x=40, y=(expected+1)*24+5, button=1}
  assert(appMock.fgColor.index == expected-1)
end
check(336, 11)
check(490, 17)
check(192, 5)
-- 拖曳到最底、放開、移動與點軌道回頂；筆尖碰到捲軸不應觸發右側按鈕。
canvas.onmousedown{x=330, y=28, button=1}
canvas.onmousemove{x=300, y=210}
canvas.onmouseup{button=1}
canvas.onmousemove{x=330, y=25}
canvas.onmousedown{x=180, y=154, button=1}
assert(appMock.fgColor.index == 29)
canvas.onmousedown{x=330, y=25, button=1}
canvas.onmouseup{button=1}
canvas.onmousedown{x=5, y=55, button=2}
assert(appMock.bgColor.index == 0 and appMock.fgColor.index == 29)
-- 雙擊名稱第一下選色，第二下開啟編輯；取消命名後保留選色。
local editTitle
local originalDialog = env.Dialog
env.Dialog = function(title)
  editTitle = title
  return {label=noop, newrow=noop, entry=noop, button=noop, show=noop, data={ok=false}}
end
canvas.onmousedown{x=110, y=79, button=1}
canvas.ondblclick{x=110, y=79, button=1}
assert(editTitle == "編輯註解 #1" and appMock.fgColor.index == 1)
env.Dialog = originalDialog
check(192, 5)
-- 用同一個寫入按鈕驗證三種回覆、關閉視窗及不應出現全文件替換的情境。
local written
appMock.refresh = noop
entries[1].color = {red=1, green=0, blue=0, alpha=0}
-- 檢查傳入文件的目標索引、前景色與替換旗標，記錄寫入模式，無回傳值。
function mock.write(_, index, color, replace)
  assert(index == 0 and color == appMock.fgColor)
  written = replace
end
-- 傳入色彩模式、前景值、模擬回覆與預期按鈕數，回傳是否換色，nil 表示未寫入。
local function clickWrite(mode, pixel, answer, buttons)
  written = nil
  appMock.sprite.colorMode = mode
  appMock.fgColor = {index=0, rgbaPixel=pixel, red=20, green=30, blue=40, alpha=128}
  appMock.alert = function(spec)
    assert(#spec.buttons == buttons)
    return answer
  end
  canvas.onmousedown{x=260, y=55, button=1}
  return written
end
assert(clickWrite(env.ColorMode.RGB, 91, 1, 3) == true)
assert(clickWrite(env.ColorMode.RGB, 91, 2, 3) == false)
assert(clickWrite(env.ColorMode.RGB, 91, 3, 3) == nil)
assert(clickWrite(env.ColorMode.RGB, 91, 0, 3) == nil)
assert(clickWrite(env.ColorMode.RGB, 2, 1, 2) == false)
assert(clickWrite(env.ColorMode.INDEXED, 91, 1, 2) == false)
assert(clickWrite(env.ColorMode.GRAY, 91, 2, 2) == nil)
-- 兩種定位均不關窗，點未使用色票的文字也不能誤刪。
appMock.fgColor = {index=0, rgbaPixel=1}
appMock.alert = function() return 1 end
appMock.refresh = noop
entries[2].color = {red=1, green=2, blue=3}
entries[3].color = entries[2].color
audit()
local gc = {
  width=460, height=312, fillRect=noop, save=noop, restore=noop, fillText=noop,
  beginPath=noop, rect=noop, clip=noop, measureText=function() return {height=12} end
}
-- 傳入分頁、座標，模擬重繪與點擊，無回傳值。
local function pick(tab, x, y)
  tabs[tab]()
  results.onpaint{context=gc}
  results.onmousedown{x=x, y=y, button=1}
  assert(not closed)
end
pick(1, 10, 10)
assert(revealed.label == "#010203FF")
pick(2, 10, 10)
assert(revealed == entries[1])
pick(3, 10, 10)
assert(not removed)
pick(3, 440, 28)
assert(#removed == 1 and removed[1] == entries[3])
pick(3, 400, 300)
assert(#removed == 2)
-- 查色清單只有一列可見時，右側捲軸與刪除按鈕仍應分開。
removed = nil
gc.height = 48
pick(3, 450, 3)
results.onmousemove{x=450, y=23}
results.onmouseup{button=1}
assert(not removed)
results.onpaint{context=gc}
results.onmousedown{x=410, y=10, button=1}
assert(removed, "捲動後未命中刪除按鈕")
assert(#removed == 1 and removed[1] == entries[3])
gc.height = 312
-- 兩窗開啟，模擬連續縮放與大量前後景通知。舊查色結果不得直接套用至新色盤。
assert(tick, "主面板未註冊計時器回呼")
reads, scans, paints = 0, 0, 0
for step = 1, 100 do
  local size = 2 + math.abs(50-step)%26
  appMock.sprite.palettes[1] = {table.unpack(entries, 1, size)}
  for i = 1, 50 do
    listeners.fgcolorchange()
    listeners.bgcolorchange()
  end
  tick()
end
assert(reads == 0 and scans == 0 and paints == 0)
tick()
tick()
assert(reads == 0)
tick()
assert(reads == 1 and scans == 0 and paints == 1)
removed = nil
pick(3, 440, 10)
assert(not removed and scans == 1)
-- 一般吸色不必等待完整的輪詢間隔。
appMock.fgColor = {index=20, rgbaPixel=21}
listeners.fgcolorchange()
local previous = reads
tick()
assert(reads == previous+1)
-- 模擬多個非模態視窗，逐一記錄群組標題、畫布、移回按鈕及關閉事件。
local children = {}
env.Dialog = function(spec)
  local child = {newrow=noop, show=noop, repaint=noop}
  children[spec.title] = child
  -- 取得該群組畫布設定，無回傳值。
  function child:canvas(options)
    self.list = options
  end
  -- 保存移回按鈕的回呼，無回傳值。
  function child:button(options)
    assert(options.text == "在主視窗顯示")
    self.restore = options.onclick
  end
  -- 模擬關閉並檢查是否重複關閉，無回傳值。
  function child:close()
    assert(not self.closed)
    self.closed = true
    spec.onclose()
  end
  return child
end

-- 以新的作品重設主清單，讓兩個群組與未分類依序出現。
local palette = {
  {index=0, name="[莉娜]膚色", pixel=1, color=entries[1].color},
  {index=1, name="[莉娜]髮色", pixel=2},
  {index=2, name="[瑟琳]膚色", pixel=3},
  {index=3, name="共用白色", pixel=4}
}
appMock.sprite = {palettes={palette}, colorMode=env.ColorMode.INDEXED}
tick()
gc.width = 340
-- 依列號點擊主面板群組按鈕，無回傳值。
local function pressGroup(row)
  canvas.onpaint{context=gc}
  canvas.onmousedown{x=260, y=row*24+5, button=1}
end
pressGroup(1)
pressGroup(2)
pressGroup(3)
local lina = children["莉娜"]
local other = children["瑟琳"]
local common = children["未分類"]
assert(lina and other and common)
lina.list.onpaint{context=gc}
lina.list.onmousedown{x=70, y=53, button=2}
assert(appMock.bgColor.index == 1)
other.list.onmousedown{x=70, y=29, button=1}
assert(appMock.fgColor.index == 2)
written = nil
lina.list.onmousedown{x=260, y=29, button=1}
assert(written == false)
-- 驗證獨立視窗將色票和修飾鍵傳給原本的選取操作，回傳成功。
function mock.selectPixels(_, _, entry, shift, alt)
  assert(shift and alt)
  mock.selected = entry
  return true
end
lina.list.onmousedown{x=310, y=53, button=1, shiftKey=true, altKey=true}
assert(mock.selected == palette[2])
pressGroup(1)
assert(lina.closed and not other.closed)
canvas.onmousedown{x=70, y=53, button=1}
assert(appMock.fgColor.index == 0)
other.restore()
assert(other.closed and not common.closed)
appMock.sprite = {palettes={entries}}
tick()
assert(common.closed)
print("Layout OK")
