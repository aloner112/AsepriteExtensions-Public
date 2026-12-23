-- Palette name by Aloner，適用 Windows Aseprite 1.3.18.7。
-- init 載入 model 與 actions，toggle 開關浮動視窗，refresh 同步文件與顏色，paint 與 audit 共用捲軸。
local model, actions
local title = "Palette name by Aloner"
-- 座標使用 Dialog 畫布單位，按鈕靠右，保留左方標記、色塊與索引。
local rowHeight, buttonWidth = 24, 48
-- 捲軸保留足夠的筆尖操作寬度，各視窗分別記錄自己的拖曳位置。
local barWidth = 20
-- 群組標題右側預留七個中文字及按鈕邊距。
local groupButtonWidth = 144
local window, timer, sprite
-- 非模態查色視窗隨主面板關閉，避免保留失效的文件參照。
local auditWindow
local entries, groups = {}, {}
local folded, sorted = {empty=true}, false
-- 每個群組只對應一個獨立視窗，捲動位置與畫布尺寸各自保存。
local main, detached = nil, {}
local openGroup
local fg, bg
-- 固定畫布上的提示文字與顏色事件代碼，關閉時解除監聽。
local defaultHint = "點列選前景 · 右鍵背景 · 雙擊名稱編輯"
local frontListener, backListener
-- 顏色事件只記錄最後一次變更。每 50 毫秒檢查一次，平時每六次才讀取完整色盤。
local pendingColor, observedSize
local settleTicks, pollTicks = 0, 0

-- 回傳明暗分明的介面色，參數為 RGB 分量。
local function rgb(r, g, b)
  return Color{r=r, g=g, b=b}
end

-- 傳入對話框，回傳畫布狀態。
local function newView(dialog)
  return {dialog=dialog, rows={}, bar={}, first=1, count=12, width=340, lastHint=defaultHint}
end

-- 傳入視窗狀態，限制首列到可捲動範圍，無回傳值。
local function clamp(view)
  view.first = math.max(1, math.min(view.first, #view.rows-math.max(1, view.count)+1))
end

-- 文件切換或主視窗關閉時先解除對應，避免關閉事件重新展開舊資料。無參數與回傳值。
local function closeGroups()
  local previous = detached
  detached = {}
  for _, view in pairs(previous) do
    view.dialog:close()
  end
end

-- 依群組鍵重新連結最新色票，群組消失時關閉其視窗。無參數與回傳值。
local function rebuild()
  local current = {}
  for _, group in ipairs(groups) do
    current[group.key] = group
  end
  for key, view in pairs(detached) do
    if current[key] then
      view.rows = current[key]
      clamp(view)
      view.dialog:repaint()
    else
      detached[key], folded[key] = nil, nil
      view.dialog:close()
    end
  end
  main.rows = model.rows(groups, folded)
  clamp(main)
  window:repaint()
end

-- 傳入兩組色票，回傳名稱及色值是否完全一致。
local function same(a, b)
  if #a ~= #b then return false end
  for i, entry in ipairs(a) do
    if entry.pixel ~= b[i].pixel or entry.name ~= b[i].name then return false end
  end
  return true
end

-- 依目前顏色回傳精確匹配索引，避免沒有文件時查詢索引。
local function match(color)
  if not sprite or #entries == 0 then return nil end
  return model.match(entries, color.rgbaPixel, color.index)
end

-- 定時同步原生操作、復原及文件切換。force 強制重排，回傳資料是否有變以攔截過時點擊。
local function refresh(force)
  local active = app.sprite
  local nextEntries = actions.read(active)
  local changed = force or active ~= sprite or not same(entries, nextEntries)
  if active ~= sprite then
    closeGroups()
    main.first, folded = 1, {empty=true}
  end
  if changed then
    sprite, entries = active, nextEntries
    groups = model.group(entries, sorted)
  end
  local front, back = match(app.fgColor), match(app.bgColor)
  if changed or front ~= fg or back ~= bg then
    fg, bg = front, back
    rebuild()
  end
  return changed
end

-- 以原始索引展開並定位色票，無回傳值。
local function locate(index)
  if not index or not entries[index+1] then return end
  local key = entries[index+1].key
  local view = detached[key] or main
  if view == main then
    folded[key] = false
    main.rows = model.rows(groups, folded)
  end
  for i, row in ipairs(view.rows) do
    if row.index == index then
      view.first = i - (view == main and view.count > 1 and 1 or 0)
      break
    end
  end
  clamp(view)
  view.dialog:repaint()
end

-- 傳入繪圖環境、位置、尺寸和顏色，填滿矩形，無回傳值。
local function box(gc, x, y, w, h, color)
  gc.color = color
  gc:fillRect(Rectangle(x, y, w, h))
end

-- 傳入繪圖環境、捲軸狀態、頂端、可見列數、總列數及首列，回傳清單可用寬度。
local function drawBar(gc, bar, top, visible, total, start)
  if visible < 1 or total <= visible then
    bar.x, bar.grab = nil, nil
    return gc.width
  end
  local height = visible*rowHeight
  -- 即使只有一列也要留出滑動距離，長清單則避免滑塊縮成細線。
  local thumb = math.min(height-8, math.max(rowHeight, math.floor(height*visible/total)))
  bar.x, bar.top, bar.height = gc.width-barWidth, top, height
  bar.range, bar.travel = total-visible, height-thumb
  -- 保留未取整的位置，避免超長清單在筆尖剛按下時就跳到相鄰列。
  bar.position = top + (start-1)*bar.travel/bar.range
  bar.y = math.floor(bar.position+0.5)
  box(gc, bar.x, top, barWidth, height, rgb(25, 26, 33))
  box(gc, bar.x+2, bar.y, barWidth-4, thumb, rgb(134, 145, 166))
  return bar.x
end

-- 傳入捲軸與按下事件。點滑塊保留落筆位置，點軌道以中心跳轉，回傳是否攔截點擊。
local function pressBar(bar, ev)
  bar.grab = nil
  if not bar.x or ev.x < bar.x or ev.y < bar.top or ev.y >= bar.top+bar.height then
    return false
  end
  if ev.button == MouseButton.LEFT then
    local thumb = bar.height-bar.travel
    if ev.y >= bar.y and ev.y < bar.y+thumb then
      bar.grab = ev.y-bar.position
    else
      bar.grab = thumb//2
    end
  end
  return true
end

-- 依捲軸和筆尖高度回傳目標首列，拖出軌道時停在清單端點。
local function dragRow(bar, y)
  local offset = math.max(0, math.min(bar.travel, y-bar.top-bar.grab))
  return 1 + math.floor(offset*bar.range/bar.travel+0.5)
end

-- 傳入繪圖環境、文字、左緣、列頂與可用寬度，裁切長文字，無回傳值。
local function text(gc, value, x, y, space)
  if space <= 0 then return end
  gc:save()
  gc:beginPath()
  gc:rect(Rectangle(x, y, space, rowHeight))
  gc:clip()
  gc.color = rgb(248, 248, 250)
  gc:fillText(value, x, y + (rowHeight-gc:measureText(value).height)//2)
  gc:restore()
end

-- 傳入顏色，回傳含透明度的十六進位色碼，方便核對替換方向。
local function hexColor(color)
  return string.format("#%02X%02X%02X%02X", color.red, color.green, color.blue, color.alpha)
end

-- 傳入目標色票。只有 RGB 色盤外前景色才提供全文件替換，關閉對話框等同取消，無回傳值。
local function confirmWrite(entry)
  local color = app.fgColor
  local message = "將前景色寫入 #" .. entry.index .. " " .. entry.name .. "？"
  local buttons = {"寫入", "取消"}
  local offerReplace = sprite.colorMode == ColorMode.RGB and match(color) == nil
  if offerReplace then
    message = {
      "寫入色票 #" .. entry.index .. " " .. entry.name,
      "舊色 " .. hexColor(entry.color) .. " → 新色 " .. hexColor(color),
      "要一併替換整份文件中的舊色嗎？",
      "包含所有影格、隱藏圖層與磚塊庫，透明度也須相同。"
    }
    buttons = {"寫入並全部替換", "只改色票", "取消"}
  elseif sprite.colorMode == ColorMode.INDEXED then
    message = message .. " 所有使用此索引的像素都會換色。"
  end
  local answer = app.alert{title=title, text=message, buttons=buttons}
  if answer ~= 1 and not (offerReplace and answer == 2) then return end
  if not refresh(false) and entries[entry.index+1] == entry then
    actions.write(sprite, entry.index, color, offerReplace and answer == 1)
    app.refresh()
    refresh(true)
  end
end

-- 傳入視窗狀態與初始高度（列數），綁定共用的色票操作，無回傳值。
local function attachCanvas(view, height)
  -- 依繪圖環境、色票及列頂繪製一列。棋盤格用於辨識透明度，無回傳值。
  local function swatch(gc, entry, y)
    local index = entry.index
    local mark = (index == fg and "前" or "") .. (index == bg and "後" or "")
    if mark ~= "" then
      box(gc, 0, y, view.width, rowHeight-1, rgb(38, 93, 110))
      text(gc, mark, 3, y, 30)
    end
    box(gc, 34, y+2, 20, 20, rgb(190, 190, 190))
    box(gc, 34, y+2, 10, 10, rgb(110, 110, 110))
    box(gc, 44, y+12, 10, 10, rgb(110, 110, 110))
    box(gc, 34, y+2, 20, 20, entry.color)
    local edge = view.width-2*buttonWidth
    text(gc, "#" .. index .. "  " .. entry.label, 60, y, edge-62)
    for i, label in ipairs({"寫入", "選取"}) do
      local x = edge + (i-1)*buttonWidth
      box(gc, x+1, y+2, buttonWidth-3, rowHeight-4, rgb(82, 83, 98))
      text(gc, label, x+8, y, buttonWidth-9)
    end
  end

  -- 傳入繪圖事件，在固定高度內顯示可點擊的定位區與目前排序，無回傳值。
  local function paintStatus(ev)
    local gc = ev.context
    box(gc, 0, 0, gc.width, rowHeight, rgb(59, 62, 77))
    text(gc, "前景 " .. (fg and "#"..fg or "—"), 6, 0, 104)
    text(gc, "背景 " .. (bg and "#"..bg or "—"), 116, 0, 104)
    text(gc, sorted and "依名稱排序" or "原始順序", 226, 0, gc.width-226)
  end

  -- 傳入滑鼠事件，按左右區域定位前景或背景，無回傳值。
  local function clickStatus(ev)
    refresh(false)
    if ev.x < 110 then
      locate(fg)
    elseif ev.x < 220 then
      locate(bg)
    end
  end

  -- 畫布重繪事件，依視窗大小只繪製可見列，無回傳值。
  local function paint(ev)
    local gc = ev.context
    -- 只有這張畫布參與垂直伸縮，頂端索引與底部提示各保留一列。
    view.count = math.max(0, gc.height//rowHeight - 2)
    clamp(view)
    box(gc, 0, 0, gc.width, gc.height, rgb(37, 38, 46))
    view.width = drawBar(gc, view.bar, rowHeight, view.count, #view.rows, view.first)
    paintStatus(ev)
    text(gc, view.lastHint, 4, gc.height-rowHeight, gc.width-8)
    if not sprite and view.count > 0 then
      text(gc, "請開啟作品", 8, rowHeight, view.width-8)
    end
    for i = view.first, math.min(view.first+view.count-1, #view.rows) do
      local row, y = view.rows[i], (i-view.first+1)*rowHeight
      if row.index then
        swatch(gc, row, y)
      else
        box(gc, 0, y, view.width, rowHeight-1, rgb(59, 62, 77))
        local prefix = folded[row.key] and "+  " or "-  "
        local edge = view.width-groupButtonWidth
        local label = detached[row.key] and "在此顯示" or "在獨立視窗顯示"
        text(gc, prefix .. row.title .. "  (" .. #row .. ")", 8, y, edge-10)
        box(gc, edge+1, y+2, groupButtonWidth-3, rowHeight-4, rgb(82, 83, 98))
        text(gc, label, edge+8, y, groupButtonWidth-9)
      end
    end
  end

  -- 用滑鼠事件找出畫面上的列，排除底部空白與已過期的資料。
  local function hit(ev)
    local offset = ev.y//rowHeight - 1
    if offset < 0 or offset >= view.count or refresh(false) then return nil end
    return view.rows[view.first+offset]
  end

  -- 雙擊名稱時顯示完整註解編輯框。傳入滑鼠事件，無回傳值。
  local function edit(ev)
    if ev.button ~= MouseButton.LEFT or ev.x < 55 or ev.x >= view.width-2*buttonWidth then return end
    local entry = hit(ev)
    if not entry or not entry.index then return end
    local dialog = Dialog("編輯註解 #" .. entry.index)
    if not dialog then return end
    dialog:label{text="範例  [莉娜]膚色-1亮色　留白可清除"}
    dialog:newrow()
    dialog:entry{id="note", text=entry.name, focus=true}
    dialog:newrow()
    dialog:button{id="ok", text="套用"}
    dialog:button{text="取消"}
    dialog:show()
    local data = dialog.data
    if data.ok and data.note ~= entry.name and not refresh(false)
        and entries[entry.index+1] == entry then
      actions.rename(sprite, entry.index, data.note)
      refresh(true)
      locate(entry.index)
    end
  end

  -- 依筆尖高度捲動色票清單，跨列才重繪，無回傳值。
  local function dragPalette(y)
    local target = dragRow(view.bar, y)
    if target == view.first then return end
    view.first = target
    clamp(view)
    view.dialog:repaint()
  end

  -- 傳入按下事件，先攔截捲軸，再分派收合、選色和按鈕。雙擊名稱的第一下也會選色。
  local function click(ev)
    if pressBar(view.bar, ev) then
      if view.bar.grab then dragPalette(ev.y) end
      return
    end
    if ev.y < rowHeight then
      clickStatus(ev)
      return
    end
    local entry = hit(ev)
    if not entry then return end
    if not entry.index then
      if ev.button == MouseButton.LEFT then
        local child = detached[entry.key]
        if ev.x >= view.width-groupButtonWidth then
          if child then
            child.dialog:close()
          else
            openGroup(entry)
          end
        elseif not child then
          folded[entry.key] = not folded[entry.key]
          rebuild()
        end
      end
    elseif ev.x < view.width-2*buttonWidth then
      if ev.button == MouseButton.LEFT then
        app.fgColor = Color{index=entry.index}
      elseif ev.button == MouseButton.RIGHT then
        app.bgColor = Color{index=entry.index}
      end
      refresh(false)
    elseif ev.button == MouseButton.LEFT then
      if ev.x >= view.width-buttonWidth then
        if not actions.selectPixels(sprite, app.cel, entry, ev.shiftKey, ev.altKey) then
          app.alert("請先選擇有圖格的一般影像圖層。")
        end
        app.refresh()
      elseif ev.x >= view.width-2*buttonWidth then
        confirmWrite(entry)
      end
    end
  end

  -- 依滾輪事件捲動，無回傳值。
  local function wheel(ev)
    if ev.deltaY == 0 then return end
    view.first = view.first + (ev.deltaY > 0 and 3 or -3)
    clamp(view)
    view.dialog:repaint()
  end

  -- 依滑鼠所在位置顯示按鈕說明。傳入移動事件，無回傳值。
  local function hint(ev)
    if view.bar.grab then
      dragPalette(ev.y)
      return
    end
    local message
    local row = view.rows[view.first + ev.y//rowHeight - 1]
    if ev.y < rowHeight or ev.y >= (view.count+1)*rowHeight then
      message = defaultHint
    elseif ev.x >= view.width then
      message = "拖曳滑塊捲動 · 點擊軌道跳轉"
    elseif not row then
      message = defaultHint
    elseif not row.index then
      message = detached[row.key] and "按「在此顯示」將群組移回主視窗" or "點標題收合或展開 · 右側按鈕另開視窗"
    elseif ev.x >= view.width-buttonWidth then
      message = "選取同色像素 · Shift 加 · Alt 減 · 兩鍵交集"
    elseif ev.x >= view.width-2*buttonWidth then
      message = "將目前前景色寫入這個色票，保留註解"
    else
      message = defaultHint
    end
    if message ~= view.lastHint then
      view.lastHint = message
      view.dialog:repaint()
    end
  end

  view.dialog:canvas{
    id="palette", width=340, height=rowHeight*height, hexpand=true, vexpand=true,
    onpaint=paint, onmousedown=click, ondblclick=edit, onwheel=wheel, onmousemove=hint,
    onmouseup=function() view.bar.grab = nil end
  }
end

-- 傳入群組，另開非模態視窗。兩個移回按鈕及關閉鈕都透過同一事件還原，無回傳值。
openGroup = function(group)
  local key = group.key
  local view
  -- 只處理仍屬於目前作品的視窗。無參數與回傳值。
  local function restore()
    if not view or detached[key] ~= view then return end
    detached[key], folded[key] = nil, false
    rebuild()
    if view.rows[1] then locate(view.rows[1].index) end
  end

  local dialog = Dialog{title=group.title, resizeable=true, onclose=restore}
  if not dialog then return end
  view = newView(dialog)
  view.rows = group
  dialog:button{text="在主視窗顯示", onclick=function() dialog:close() end}
  dialog:newrow()
  attachCanvas(view, math.min(14, #group+2))
  detached[key], folded[key] = view, true
  dialog:show{wait=false}
  rebuild()
end

-- 關閉時停止輪詢並釋放文件參照，無參數與回傳值。
local function close()
  closeGroups()
  if auditWindow then auditWindow:close() end
  if frontListener then app.events:off(frontListener) end
  if backListener then app.events:off(backListener) end
  frontListener, backListener = nil, nil
  pendingColor, observedSize = nil, nil
  settleTicks, pollTicks = 0, 0
  if timer then timer:stop() end
  timer, window, sprite, main = nil, nil, nil, nil
  entries, groups = {}, {}
end

-- 切換面板排序，保留文件中的索引。無參數與回傳值。
local function sortView()
  sorted = not sorted
  main.first = 1
  refresh(true)
end

-- 依同步後的索引展開對應群組，無回傳值。
local function follow(index)
  if index == nil then return end
  local view = detached[entries[index+1].key] or main
  -- 已完整顯示時保持原位，避免面板內點色後列從游標下移走。
  for i = view.first, math.min(view.first+view.count-1, #view.rows) do
    if view.rows[i].index == index then return end
  end
  locate(index)
end

-- 在原生顏色事件結束後合併同步。色盤長度連續變動時延後讀取色票和重繪，無參數與回傳值。
local function syncTick()
  if not window then return end
  local active = app.sprite
  if active ~= sprite then
    pendingColor, observedSize = nil, nil
    settleTicks, pollTicks = 0, 0
    refresh(false)
    return
  end
  if not active then return end
  local palette = active.palettes[1]
  if not palette then return end
  local size = #palette
  if size ~= (observedSize or #entries) then
    observedSize = size
    settleTicks = 3
    return
  end
  if settleTicks > 0 then
    settleTicks = settleTicks-1
    if settleTicks > 0 then return end
  end
  pollTicks = pollTicks+1
  if not observedSize and not pendingColor and pollTicks < 6 then return end
  local target = pendingColor
  pendingColor, observedSize, pollTicks = nil, nil, 0
  refresh(false)
  if target == "fg" then
    follow(fg)
  elseif target == "bg" then
    follow(bg)
  end
end

-- 開啟非模態查色視窗，操作前檢查文件與色票是否仍符合清單。無參數與回傳值。
local function audit()
  refresh(false)
  if not sprite then
    app.alert("請先開啟作品。")
    return
  end
  if auditWindow then auditWindow:close() end
  local source, snapshot = sprite, entries
  local lists = actions.audit(source, snapshot)
  local dialog = Dialog{title="全文件查色", resizeable=true, onclose=function() auditWindow = nil end}
  if not dialog then return end
  auditWindow = dialog
  local tab, start, capacity = 1, 1, 12
  local resultsBar = {}
  local selected, canvasWidth, footer
  local deleteWidth = 116
  local names = {"色盤外", "已用未命名", "未使用"}

  -- 依目前文件重建快照與數量，無參數與回傳值。
  local function reload()
    refresh(true)
    if not sprite then
      dialog:close()
      return
    end
    source, snapshot, selected = sprite, entries, nil
    lists = actions.audit(source, snapshot)
    dialog:repaint()
  end

  -- 傳入要移除的色票陣列，確認後重新驗證並以單一操作刪除，無回傳值。
  local function remove(items)
    if #items == 0 then return end
    local question = "刪除全部 " .. #items .. " 個未使用的顏色？"
    if #items == 1 then question = "從色盤刪除 #" .. items[1].index .. "？" end
    local answer = app.alert{title="刪除未使用的顏色", text={
      question, "剩餘色票和名稱將重新編號。",
      "保留 Indexed 透明索引、磚塊庫用色及至少一個色票。"
    }, buttons={"刪除", "取消"}}
    if answer ~= 1 or app.sprite ~= source then return end
    local ok, countRemoved, reason = pcall(actions.removeUnused, source, items)
    if not ok then
      app.alert("刪除失敗：" .. tostring(countRemoved))
    elseif not countRemoved then
      app.alert(reason)
    end
    app.refresh()
    reload()
  end

  -- 以畫布寬度繪製清單與固定底列，傳入繪圖事件，無回傳值。
  local function drawResults(ev)
    local gc, list = ev.context, lists[tab]
    canvasWidth, footer = gc.width, gc.height-rowHeight
    capacity = math.max(0, footer//rowHeight)
    start = math.max(1, math.min(start, #list-math.max(1, capacity)+1))
    box(gc, 0, 0, gc.width, gc.height, rgb(37, 38, 46))
    local listWidth = drawBar(gc, resultsBar, 0, capacity, #list, start)
    if #list == 0 then text(gc, "沒有符合的顏色", 8, 0, gc.width-8) end
    for i = start, math.min(#list, start+capacity-1) do
      local item, y = list[i], (i-start)*rowHeight
      local label, edge = item.label, listWidth
      if selected == item then box(gc, 0, y, edge, rowHeight, rgb(38, 93, 110)) end
      if item.index then label = "#" .. item.index .. "  " .. item.name end
      if item.color then
        box(gc, 4, y+2, 20, 20, rgb(140, 140, 140))
        box(gc, 4, y+2, 20, 20, item.color)
      end
      if tab == 3 then
        local c = item.color
        label = string.format("#%d  RGB(%d, %d, %d)  %s", item.index, c.red, c.green, c.blue, item.name)
        edge = edge-deleteWidth
        box(gc, edge, y+2, deleteWidth-2, rowHeight-4, rgb(120, 64, 68))
        text(gc, "從色盤刪除", edge+8, y, deleteWidth-10)
      end
      text(gc, label, 32, y, edge-36)
    end
    local summary = names[tab] .. " (" .. #list .. ")"
    if tab == 3 then
      box(gc, gc.width-240, footer, 240, rowHeight, rgb(120, 64, 68))
      text(gc, "刪除全部未使用的顏色", gc.width-230, footer, 226)
    else
      summary = summary .. "    點擊定位並選取同色像素"
    end
    text(gc, summary, 4, footer, tab == 3 and gc.width-248 or gc.width-8)
  end

  -- 傳入滑鼠移動事件，拖曳清單時只更新可見列，無回傳值。
  local function dragResults(ev)
    if not resultsBar.grab then return end
    local target = dragRow(resultsBar, ev.y)
    if target == start then return end
    start = target
    dialog:repaint()
  end

  -- 傳入滑鼠事件，分派捲軸、定位、單筆及批次刪除；保持視窗開啟。無回傳值。
  local function pickResult(ev)
    if ev.button ~= MouseButton.LEFT or ev.y < 0 or not footer then return end
    if pressBar(resultsBar, ev) then
      dragResults(ev)
      return
    end
    refresh(false)
    if source ~= sprite or not same(snapshot, entries) then
      reload()
      app.alert("文件或色盤已變更，請重新確認查色結果。")
      return
    end
    if ev.y >= footer then
      if tab == 3 and ev.x >= canvasWidth-240 then remove(lists[3]) end
      return
    end
    if ev.y >= capacity*rowHeight then return end
    local item = lists[tab][start+ev.y//rowHeight]
    if not item then return end
    if tab == 3 and ev.x >= (resultsBar.x or canvasWidth)-deleteWidth then
      remove({item})
      return
    end
    selected = item
    if item.index then locate(item.index) end
    if tab ~= 3 then
      if actions.reveal(source, item) then
        if not item.index and item.color then app.fgColor = item.color end
        app.refresh()
      else
        app.alert("畫布內找不到這個顏色。可能只在畫布外，或作品已變更。")
      end
    end
    dialog:repaint()
  end

  -- 傳入滾輪事件，以三列為單位捲動，無回傳值。
  local function scrollResults(ev)
    if ev.deltaY == 0 then return end
    start = start + (ev.deltaY > 0 and 3 or -3)
    dialog:repaint()
  end

  for i, name in ipairs(names) do
    dialog:radio{id="tab"..i, selected=i == 1, text=name, onclick=function()
      tab, start, selected = i, 1, nil
      dialog:repaint()
    end}
  end
  dialog:newrow()
  dialog:canvas{id="results", width=460, height=13*rowHeight, hexpand=true, vexpand=true,
    onpaint=drawResults, onmousedown=pickResult, onwheel=scrollResults,
    onmousemove=dragResults, onmouseup=function() resultsBar.grab = nil end}
  dialog:newrow()
  dialog:button{text="重新查色", onclick=reload}
  dialog:button{text="關閉"}
  dialog:show{wait=false}
end

-- 開關非模態視窗。定位按鈕也顯示收合區內的色票索引。無參數與回傳值。
local function toggle()
  if window then
    window:close()
    return
  end
  sorted = false
  window = Dialog{title=title, resizeable=true, onclose=close}
  -- Aseprite 無圖形介面時無法建立對話框，也不應啟動事件監聽和計時器。
  if not window then return end
  main = newView(window)
  window:button{text="全文件查色", onclick=audit}
  window:button{text="切換排序", onclick=sortView}
  window:button{text="重新整理", onclick=function() refresh(true) end}
  window:newrow()
  attachCanvas(main, 14)
  window:show{wait=false}
  refresh(true)
  -- 拖曳原生色盤末端可能密集通知，此時不進入文件讀取或視窗重繪。
  frontListener = app.events:on("fgcolorchange", function() pendingColor = "fg" end)
  backListener = app.events:on("bgcolorchange", function() pendingColor = "bg" end)
  timer = Timer{interval=0.05, ontick=syncTick}
  timer:start()
end

-- Aseprite 傳入外掛物件，載入模組並註冊命令，無回傳值。
function init(plugin)
  model = dofile(app.fs.joinPath(plugin.path, "model.lua"))
  actions = dofile(app.fs.joinPath(plugin.path, "actions.lua"))
  plugin:newCommand{id="AlonerPaletteName", title=title, group="file_scripts", onclick=toggle}
end

-- 外掛卸載時關閉面板，無參數與回傳值。
function exit()
  if window then window:close() end
end
