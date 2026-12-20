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
  app=appMock, Dialog=function() return dialog end,
  Timer=function(spec)
    tick = spec.ontick
    return {start=noop}
  end,
  Color=function(spec) return spec end, Rectangle=noop, MouseButton={LEFT=1},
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
-- 兩窗開啟，模擬連續縮放與大量前後景通知。舊查色結果不得直接套用至新色盤。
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
print("Layout OK")
