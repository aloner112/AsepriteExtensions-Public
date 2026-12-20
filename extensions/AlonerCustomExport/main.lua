--[[
  Aloner's Custom Export：將選取的圖層、影格或標籤合成一個或多個 GIF。
  執行環境：Windows 版 Aseprite 1.3.18.7，依賴同目錄的 sequence.lua。

  init 註冊命令，showExport 收集選項並建立工作。
  layerTree 與 layerPicker 建立圖層樹及選取草稿。
  applyLayers 與 exportJobs 只在暫存 Sprite 上調整圖層、合成及縮放。
  exit 處理外掛卸載。
]]

-- 初始化時載入的純 Lua 模組，負責排列影格與清理檔名。
local seq

-- 第一項沿用標籤方向，其餘項目可直接傳給 seq.play。
local directions = { "Tag direction", "Forward", "Reverse", "Ping-pong", "Ping-pong reverse" }

-- 將標籤 tag 的播放方向轉為序列模組接受的字串，未指定時回傳正向播放。
local function tagDirection(tag)
  if tag.aniDir == AniDir.REVERSE then
    return "Reverse"
  end
  if tag.aniDir == AniDir.PING_PONG then
    return "Ping-pong"
  end
  if tag.aniDir == AniDir.PING_PONG_REVERSE then
    return "Ping-pong reverse"
  end
  return "Forward"
end

-- 依時間軸由上到下走訪 sprite，依序回傳根節點陣列與非群組圖層陣列。
local function layerTree(sprite)
  -- 原稿與複本使用相同走訪順序，以葉節點索引對應圖層，避免同名圖層混淆。
  local leaves, roots = {}, {}

  -- 建立並回傳 layer 的節點。parentVisible 表示所有上層群組是否都可見。
  local function visit(layer, parentVisible)
    local n = { layer = layer, children = {}, expanded = true,
      visible = parentVisible and layer.isVisible }
    if layer.isGroup then
      for i = #layer.layers, 1, -1 do
        n.children[#n.children + 1] = visit(layer.layers[i], n.visible)
      end
    else
      leaves[#leaves + 1] = n
      n.index = #leaves
    end
    return n
  end
  for i = #sprite.layers, 1, -1 do
    roots[#roots + 1] = visit(sprite.layers[i], true)
  end
  return roots, leaves
end

-- 顯示 roots 的圖層樹。套用時回傳新的勾選表，取消或無法顯示時回傳原表 chosen。
local function layerPicker(roots, chosen)
  -- 草稿選擇獨立於主視窗；取消時不更新原選擇。
  local draft = {}
  for k, v in pairs(chosen) do
    draft[k] = v
  end
  local dlg = Dialog {title = "Choose layers", resizeable = true}
  if not dlg then
    return chosen
  end
  -- nodes 依控制項建立順序排列；只有按下套用才會將 accepted 設為真。
  local nodes, accepted = {}, false

  -- 將節點 n 下所有葉節點的勾選狀態設為 value，直接修改草稿，無回傳值。
  local function setBranch(n, value)
    if n.index then
      draft[n.index] = value
    else
      for _, c in ipairs(n.children) do
        setBranch(c, value)
      end
    end
  end

  -- 統計節點 n 的子樹，依序回傳已勾選的葉節點數與葉節點總數。
  local function count(n)
    if n.index then
      return draft[n.index] and 1 or 0, 1
    end
    local a, b = 0, 0
    for _, c in ipairs(n.children) do
      local x, y = count(c)
      a, b = a + x, b + y
    end
    return a, b
  end

  -- 依草稿與群組展開狀態更新控制項。無參數、無回傳值。
  local function refresh()
    for _, n in ipairs(nodes) do
      -- 介面列是否顯示只取決於祖先是否展開，與圖層本身的可見性無關。
      local visible, p = true, n.parent
      while p do
        visible = visible and p.expanded
        p = p.parent
      end
      local a, b = count(n)
      dlg:modify {id = n.check, visible = visible, selected = b > 0 and a == b,
        text = string.rep("    ", n.depth) .. n.layer.name .. ((a > 0 and a < b) and " [partial]" or "")}
      if n.toggle then
        dlg:modify {id = n.toggle, visible = visible, text = n.expanded and "[-]" or "[+]"}
      end
    end
  end

  -- 為節點 n 及子節點建立控制項。depth 決定縮排，parent 供向上追溯，根節點傳 nil。無回傳值。
  local function add(n, depth, parent)
    n.parent, n.depth = parent, depth
    nodes[#nodes + 1] = n
    n.check = "layer" .. #nodes
    if n.layer.isGroup then
      n.toggle = "toggle" .. #nodes
      dlg:button {
        id = n.toggle, text = "[-]",
        onclick = function()
          n.expanded = not n.expanded
          refresh()
        end
      }
    end
    dlg:check {
      id = n.check, text = n.layer.name,
      onclick = function()
        setBranch(n, dlg.data[n.check])
        refresh()
      end
    }:newrow()
    for _, c in ipairs(n.children) do
      add(c, depth + 1, n)
    end
  end
  dlg:button {
    text = "All",
    onclick = function()
      for _, n in ipairs(roots) do
        setBranch(n, true)
      end
      refresh()
    end
  }
    :button {
      text = "None",
      onclick = function()
        for _, n in ipairs(roots) do
          setBranch(n, false)
        end
        refresh()
      end
    }
    :button {
      text = "Visible",
      onclick = function()
        for _, n in ipairs(nodes) do
          if n.index then
            draft[n.index] = n.visible
          end
        end
        refresh()
      end
    }:newrow()
  for _, n in ipairs(roots) do
    add(n, 0, nil)
  end
  dlg:separator {}:button {
    text = "Apply",
    onclick = function()
      accepted = true
      dlg:close()
    end
  }
    :button {
      text = "Cancel",
      onclick = function()
        dlg:close()
      end
    }
  refresh()
  dlg:show {autoscrollbars = true}
  return accepted and draft or chosen
end

-- 依勾選表 selected 修改複本 copy 的圖層可見性，無回傳值。
local function applyLayers(copy, selected)
  local roots = layerTree(copy)

  -- 更新節點 n 及其子樹，回傳該節點是否應顯示。群組內任一圖層可見就開啟群組。
  local function apply(n)
    local visible = false
    if n.index then
      visible = not not selected[n.index]
    else
      for _, child in ipairs(n.children) do
        if apply(child) then
          visible = true
        end
      end
    end
    n.layer.isVisible = visible
    return visible
  end
  for _, n in ipairs(roots) do
    apply(n)
  end
end

-- 以外掛名稱為標題顯示訊息 message，無回傳值。
local function alert(message)
  app.alert {title = "Aloner's Custom Export", text = message}
end

-- 從原稿 source 複製圖層，依 selected 勾選表與 settings 匯出設定執行 jobs。
-- 每項工作包含 path 與依播放順序排列的 frames。完成或失敗時顯示結果，無回傳值。
local function exportJobs(source, selected, jobs, settings)
  -- 建立暫存 Sprite 會切換編輯焦點，先記住原稿的作用中影格、圖層與時間軸選取範圍。
  local originalFrame, originalLayer = app.frame, app.layer
  local originalRangeFrames, originalRangeLayers = app.range.frames, app.range.layers
  -- copy 供所有工作合成影格，output 只供單一 GIF 使用。保留參照以便失敗時關閉。
  local copy, output
  -- 只記錄已確認寫出的檔名，讓錯誤訊息能回報部分完成的數量。
  local completed = {}
  -- 受保護的匯出流程不接收參數或回傳值，失敗時保留呼叫堆疊供診斷。
  local ok, err = xpcall(function()
    copy = Sprite(source)
    applyLayers(copy, selected)
    app.sprite = copy
    if copy.colorMode ~= ColorMode.RGB then
      app.command.ChangePixelFormat {format = "rgb"}
    end
    local area = settings.area
    local w, h = area.width, area.height
    -- 啟用像素比例時，水平與垂直縮放倍率需分別計算。
    local sx, sy = settings.scale, settings.scale
    if settings.pixelRatio then
      sx = sx * source.pixelRatio.width
      sy = sy * source.pixelRatio.height
    end
    -- 尺寸四捨五入後至少保留一個像素，GIF 的單邊上限為 65535。
    local ow, oh = math.max(1, math.floor(w * sx + 0.5)), math.max(1, math.floor(h * sy + 0.5))
    assert(ow <= 65535 and oh <= 65535, "GIF dimensions exceed 65535 pixels.")
    for _, job in ipairs(jobs) do
      output = Sprite(w, h, ColorMode.RGB)
      local layer = output.layers[1]
      -- 略過空白影格後，輸出影格編號可能與原稿不同。
      local count = 0
      for _, frameNumber in ipairs(job.frames) do
        local image = Image(w, h, ColorMode.RGB)
        -- 將裁切區左上角移到原點，交由 Aseprite 合成複本上的可見圖層。
        image:drawSprite(copy, frameNumber, Point(-area.x, -area.y))
        if not settings.ignoreEmpty or not image:isEmpty() then
          count = count + 1
          -- 新建的 Sprite 已有第一格，後續才新增影格。若該格已有 Cel，先移除再寫入。
          local frame = count == 1 and output.frames[1] or output:newEmptyFrame(count)
          local old = layer:cel(frame)
          if old then
            output:deleteCel(old)
          end
          output:newCel(layer, frame, image, Point(0, 0))
          frame.duration = source.frames[frameNumber].duration
        end
      end
      assert(count > 0, "No non-empty frames in " .. job.path)
      if settings.twitter then
        -- Twitter 選項只縮短最後一格，最短保留 0.01 秒。
        local last = output.frames[#output.frames]
        last.duration = math.max(0.01, last.duration / 4)
      end
      if w ~= ow or h ~= oh then
        app.sprite = output
        app.command.SpriteSize {ui = false, width = ow, height = oh, lockRatio = false, method = "nearest"}
      end
      output:saveCopyAs(job.path)
      assert(app.fs.isFile(job.path), "File wasn't written: " .. job.path)
      completed[#completed + 1] = app.fs.fileName(job.path)
      output:close()
      output = nil
    end
  end, debug.traceback)
  -- 每個清理步驟獨立捕捉錯誤，避免關閉失敗時中斷後續還原。
  if output then
    pcall(function()
      output:close()
    end)
  end
  if copy then
    pcall(function()
      copy:close()
    end)
  end
  app.sprite = source
  if originalLayer then
    app.layer = originalLayer
  end
  if originalFrame then
    app.frame = originalFrame
  end
  pcall(function()
    app.range.frames = originalRangeFrames
    app.range.layers = originalRangeLayers
  end)
  if not ok then
    alert("Export failed. Already written: " .. #completed .. " file(s).\n" .. tostring(err))
  else
    alert("Exported " .. #completed .. " GIF file(s).")
  end
end

-- 讀取目前文件的時間軸選取狀態，顯示匯出視窗並建立 GIF 工作。無參數、無回傳值。
local function showExport()
  local source = app.sprite
  if not source then
    return
  end
  local roots, leaves = layerTree(source)
  -- 以葉節點索引記錄勾選狀態，初始值包含上層群組的可見性。
  local chosen = {}
  for i, n in ipairs(leaves) do
    chosen[i] = n.visible
  end
  -- 開啟視窗前保留所選影格編號；未選取範圍時使用目前影格。
  local pickedFrames = {}
  for _, f in ipairs(app.range.frames) do
    pickedFrames[#pickedFrames + 1] = f.frameNumber
  end
  if #pickedFrames == 0 and app.frame then
    pickedFrames[1] = app.frame.frameNumber
  end
  local tags = {}
  for i, t in ipairs(source.tags) do
    tags[#tags + 1] = {tag = t, order = i}
  end
  -- 比較兩筆標籤資料 a、b，回傳 a 是否排在前面。起始格相同時維持原順序。
  table.sort(tags, function(a, b)
    local x, y = a.tag.fromFrame.frameNumber, b.tag.fromFrame.frameNumber
    if x ~= y then
      return x < y
    end
    return a.order < b.order
  end)

  local frameOptions = {"All frames", "Selected frames", "Selected tags"}
  -- 用包含序號的選項文字查回標籤，讓同名標籤仍可分別選取。
  local singleTags = {}
  for i, t in ipairs(tags) do
    local label = string.format("Tag %d: %s", i, t.tag.name)
    frameOptions[#frameOptions + 1] = label
    singleTags[label] = t.tag
  end
  local layerOptions = {"Visible layers", "Selected layers"}
  -- 將下拉選項對應到葉節點索引，與圖層選擇視窗共用同一套編號。
  local singleLayers = {}
  for i, n in ipairs(leaves) do
    local label = string.format("Layer %d: %s", i, n.layer.name)
    layerOptions[#layerOptions + 1] = label
    singleLayers[label] = i
  end
  local areas = {"Canvas"}
  -- 依選項名稱查找裁切矩形；選取範圍只使用外框，不套用遮罩。
  local bounds = {Canvas = source.bounds}
  if not source.selection.isEmpty then
    areas[#areas + 1] = "Selection bounds"
    bounds["Selection bounds"] = source.selection.bounds
  end
  for i, s in ipairs(source.slices) do
    local label = string.format("Slice %d: %s", i, s.name)
    if s.bounds then
      areas[#areas + 1] = label
      bounds[label] = s.bounds
    end
  end
  -- 未儲存的原稿可能沒有有效路徑，改用文件目錄與預設檔名。
  local filename = source.filename
  local dir = app.fs.filePath(filename)
  if dir == "" or not app.fs.isDirectory(dir) then
    dir = app.fs.userDocsPath
  end
  local stem = app.fs.fileTitle(filename)
  if stem == "" then
    stem = "Sprite"
  end
  local defaultFile = app.fs.joinPath(dir, stem .. ".gif")
  local dlg = Dialog {title = "Aloner's Custom Export", resizeable = true}
  -- 沒有圖形介面時，Aseprite 無法建立對話框。
  if not dlg then
    return
  end
  -- 分開記錄自訂匯出與內建匯出；兩者皆為假表示取消。
  local accepted, native = false, false

  -- 回傳目前勾選的非群組圖層數。無參數。
  local function countLayers()
    local n = 0
    for _, v in pairs(chosen) do
      if v then
        n = n + 1
      end
    end
    return n
  end

  -- 依目前表單資料同步選項顯示狀態與匯出按鈕。無參數、無回傳值。
  local function update()
    local d = dlg.data
    local multi = d.frames == "Selected tags"
    for i = 1, #tags do
      dlg:modify {id = "tag" .. i, visible = multi}
    end
    for _, id in ipairs({"tagHeader", "allTags", "noTags", "combined", "separate"}) do
      dlg:modify {id = id, visible = multi}
    end
    dlg:modify {
      id = "pickLayers",
      visible = d.layers == "Selected layers",
      text = "Choose layers (" .. countLayers() .. ")..."
    }
    local output = d.output
    if type(output) ~= "string" then
      output = defaultFile
    end
    dlg:modify {id = "directory", text = app.fs.filePath(output)}
    -- 多標籤模式至少要選一個標籤與一種輸出方式，合併與分開可以同時勾選。
    local valid = not multi or (d.combined or d.separate)
    if multi then
      local tagged = false
      for i = 1, #tags do
        if d["tag" .. i] then
          tagged = true
          break
        end
      end
      valid = valid and tagged
    end
    if d.layers == "Selected layers" then
      valid = valid and countLayers() > 0
    end
    dlg:modify {id = "export", enabled = not not valid}
  end
  dlg:separator {text = "Destination"}
    :file {
      id = "output",
      label = "GIF file",
      filename = defaultFile,
      save = true,
      entry = true,
      filetypes = {"gif"},
      onchange = update
    }
    :label {id = "directory", label = "Folder", text = dir}
    :number {id = "scale", label = "Scale (%)", text = "100", decimals = 2}
    :combobox {id = "area", label = "Area", options = areas}
    :check {id = "pixelRatio", text = "Apply pixel ratio", selected = false}
    :separator {text = "Content"}
    :combobox {id = "layers", label = "Layers", options = layerOptions, onchange = update}
    :button {
      id = "pickLayers", text = "Choose layers...",
      onclick = function()
        chosen = layerPicker(roots, chosen)
        update()
      end
    }
    :combobox {id = "frames", label = "Frames", options = frameOptions, onchange = update}
    :separator {id = "tagHeader", text = "Tags (timeline order)"}
    :button {
      id = "allTags", text = "Select all",
      onclick = function()
        for i = 1, #tags do
          dlg:modify {id = "tag" .. i, selected = true}
        end
        update()
      end
    }
    :button {
      id = "noTags", text = "Clear",
      onclick = function()
        for i = 1, #tags do
          dlg:modify {id = "tag" .. i, selected = false}
        end
        update()
      end
    }:newrow()
  for i, t in ipairs(tags) do
    dlg:check {
      id = "tag" .. i,
      text = string.format(
        "%s [%d–%d] ×%d", t.tag.name,
        t.tag.fromFrame.frameNumber, t.tag.toFrame.frameNumber,
        math.max(1, t.tag.repeats)
      ),
      selected = false,
      onclick = update
    }:newrow()
  end
  dlg:check {
    id = "combined",
    text = "Combine selected tags into one GIF",
    selected = true,
    onclick = update
  }:newrow()
    :check {
      id = "separate",
      text = "Export each tag as its own GIF",
      selected = false,
      onclick = update
    }
    :separator {text = "Playback"}
    :combobox {id = "direction", label = "Direction", options = directions}
    :check {
      id = "repetitions",
      text = "Play tag repetitions (non-batch)",
      selected = true
    }:newrow()
    :check {id = "subtags", text = "Play nested subtags", selected = false}:newrow()
    :check {
      id = "twitter",
      text = "Export for Twitter (quarter last delay)",
      selected = false
    }:newrow()
    :check {id = "ignoreEmpty", text = "Ignore empty frames", selected = false}
    :separator {}
    :button {
      id = "export", text = "Export GIF",
      onclick = function()
        accepted = true
        dlg:close()
      end
    }
    :button {
      text = "Cancel",
      onclick = function()
        dlg:close()
      end
    }:newrow()
    :button {
      text = "Open original Export As...",
      onclick = function()
        native = true
        dlg:close()
      end
    }
  update()
  dlg:show {autoscrollbars = true}
  if native then
    app.command.SaveFileCopyAs()
    return
  end
  if not accepted then
    return
  end
  local d = dlg.data
  -- 在受保護的區塊中驗證輸入並建立工作，將錯誤交給視窗顯示。
  local ok, err = pcall(function()
    local path = d.output
    assert(type(path) == "string" and path ~= "", "Choose an output filename.")
    if app.fs.fileExtension(path):lower() ~= "gif" then
      path = path .. ".gif"
    end
    assert(app.fs.isDirectory(app.fs.filePath(path)), "Output folder does not exist.")
    -- 介面使用百分比，建立工作時才除以 100 轉成倍率。
    local scale = tonumber(d.scale)
    assert(scale and scale > 0 and scale <= 10000, "Scale must be between 0 and 10000 percent.")
    local selected = {}
    if d.layers == "Visible layers" then
      for i, n in ipairs(leaves) do
        selected[i] = n.visible
      end
    elseif d.layers == "Selected layers" then
      selected = chosen
    else
      selected[singleLayers[d.layers]] = true
    end
    assert(next(selected), "Select at least one layer.")
    -- 即使所有值都是 false，勾選表仍可能有鍵，因此還要檢查實際選取值。
    local any = false
    for _, v in pairs(selected) do
      any = any or v
    end
    assert(any, "Select at least one layer.")

    -- 展開首尾皆包含的 first 到 last，回傳依播放順序排列的影格編號。
    -- parent 是目前標籤，最外層傳 nil。遞迴時排除與父標籤等長的範圍，避免無限遞迴。
    local function subtagFrames(first, last, parent)
      local children = {}
      if d.subtags then
        for _, entry in ipairs(tags) do
          local child = entry.tag
          local a, b = child.fromFrame.frameNumber, child.toFrame.frameNumber
          if a >= first and b <= last and (not parent or a > first or b < last) then
            -- 只收集本層直接子標籤。被其他子標籤包住的範圍留給下一層展開。
            local contained = false
            for _, other in ipairs(tags) do
              local x, y = other.tag.fromFrame.frameNumber, other.tag.toFrame.frameNumber
              if x >= first and y <= last and (not parent or x > first or y < last)
                and x <= a and y >= b and (x < a or y > b) then
                contained = true
                break
              end
            end
            if not contained then
              children[#children + 1] = child
            end
          end
        end
      end
      -- cursor 指向尚未處理的第一格，標籤之間的空隙依原順序補齊。
      local parts, cursor = {}, first
      for _, child in ipairs(children) do
        local a, b = child.fromFrame.frameNumber, child.toFrame.frameNumber
        assert(a >= cursor, "Overlapping subtags are ambiguous. Turn off Play subtags.")
        if a > cursor then
          parts[#parts + 1] = seq.range(cursor, a - 1)
        end
        local inner = subtagFrames(a, b, child)
        local repeats = d.repetitions and math.max(1, child.repeats) or 1
        parts[#parts + 1] = seq.play(inner, tagDirection(child), repeats)
        cursor = b + 1
      end
      if cursor <= last then
        parts[#parts + 1] = seq.range(cursor, last)
      end
      return seq.concat(parts)
    end

    -- 回傳標籤 tag 展開後的影格序列。repeatTag 決定是否採用標籤設定的重複次數。
    local function playTag(tag, repeatTag)
      local direction = d.direction == "Tag direction" and tagDirection(tag) or d.direction
      local reps = repeatTag and tag.repeats or 1
      -- Repeat 未指定時本工具依需求播放一個單程。
      return seq.play(
        subtagFrames(tag.fromFrame.frameNumber, tag.toFrame.frameNumber, tag),
        direction,
        math.max(1, reps)
      )
    end
    -- 每個工作對應一個 GIF；若同時選擇合併與分開，合併工作排在最前面。
    local jobs = {}
    if d.frames == "Selected tags" then
      -- 用小寫路徑保留主檔名並排除同批重名，避免 Windows 上只差大小寫的檔案互相覆寫。
      local parts, used = {}, {}
      used[path:lower()] = true
      for i, t in ipairs(tags) do
        if d["tag" .. i] then
          if d.combined then
            parts[#parts + 1] = playTag(t.tag, true)
          end
          if d.separate then
            -- 個別 GIF 只輸出一個單程，避免沿用合併時已重複的影格。
            local frames = playTag(t.tag, false)
            local stem = app.fs.fileTitle(path) .. "_" .. seq.safeName(t.tag.name)
            local fn = app.fs.joinPath(app.fs.filePath(path), stem .. ".gif")
            local suffix = 2
            while used[fn:lower()] do
              fn = app.fs.joinPath(app.fs.filePath(path), stem .. "_" .. suffix .. ".gif")
              suffix = suffix + 1
            end
            used[fn:lower()] = true
            jobs[#jobs + 1] = {path = fn, frames = frames}
          end
        end
      end
      assert(#parts > 0 or #jobs > 0, "Choose tags and at least one export mode.")
      if d.combined then
        table.insert(jobs, 1, {path = path, frames = seq.concat(parts)})
      end
    else
      local frames
      if singleTags[d.frames] then
        frames = playTag(singleTags[d.frames], d.repetitions)
      else
        frames = d.frames == "Selected frames" and pickedFrames or subtagFrames(1, #source.frames, nil)
        frames = seq.play(frames, d.direction == "Tag direction" and "Forward" or d.direction, 0)
      end
      assert(#frames > 0, "No selected frames.")
      jobs = {{path = path, frames = frames}}
    end
    -- 先收集所有已存在的目標檔名，一次詢問是否覆寫，取消時尚未開始輸出。
    local overwrite = {}
    for _, j in ipairs(jobs) do
      if app.fs.isFile(j.path) then
        overwrite[#overwrite + 1] = app.fs.fileName(j.path)
      end
    end
    if #overwrite > 0 and app.alert {
      title = "Overwrite existing GIFs?",
      text = overwrite,
      buttons = {"Overwrite", "Cancel"}
    } ~= 1 then
      return
    end
    local area = bounds[d.area]
    assert(area and area.width > 0 and area.height > 0, "Invalid export area.")
    exportJobs(source, selected, jobs, {
      area = area,
      scale = scale / 100,
      pixelRatio = d.pixelRatio,
      ignoreEmpty = d.ignoreEmpty,
      twitter = d.twitter
    })
  end)
  if not ok then
    alert(tostring(err))
  end
end

-- 載入序列模組，透過外掛物件 plugin 註冊匯出選單命令，無回傳值。
function init(plugin)
  seq = dofile(app.fs.joinPath(plugin.path, "sequence.lua"))
  plugin:newCommand {
    id = "AlonerCustomExport",
    title = "Aloner's Custom Export",
    group = "file_export",
    -- 不需參數，回傳目前是否有可匯出的文件。
    onenabled = function()
      return app.sprite ~= nil
    end,
    onclick = showExport
  }
end

-- 卸載外掛時由 Aseprite 傳入 plugin。目前沒有常駐資源需要釋放，無回傳值。
function exit(plugin)
end
