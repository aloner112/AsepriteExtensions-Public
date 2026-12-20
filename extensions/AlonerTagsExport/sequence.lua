-- Tags Export by Aloner 的影格序列與檔名處理模組，只依賴 Lua 標準函式庫。
-- range 建立影格範圍，play 展開播放順序，concat 串接序列，safeName 整理檔名。
local sequence = {}

-- 每個輸出序列最多容納十萬格，避免大量重複或串接耗盡記憶體。
local MAX_OUTPUT_FRAMES = 100000

-- 將影格編號 frame 加到 output 末端。超過上限時拋出錯誤，無回傳值。
local function appendFrame(output, frame)
  assert(#output < MAX_OUTPUT_FRAMES, "Too many output frames (limit: 100,000).")
  output[#output + 1] = frame
end

-- 回傳從 first 到 last 的遞增影格編號，包含兩端。起點大於終點時回傳空序列。
function sequence.range(first, last)
  local output = {}
  for frame = first, last do
    appendFrame(output, frame)
  end
  return output
end

-- 依播放方向 direction 和單程次數 repeats 展開影格陣列 frames。
-- 回傳新的影格序列，保留輸入陣列的順序與內容。
function sequence.play(frames, direction, repeats)
  local output = {}
  local passes = repeats or 0

  -- 單格沒有折返動作，未指定正數次數時只輸出一次。
  if #frames == 1 then
    if passes <= 0 then
      passes = 1
    end
    for _ = 1, passes do
      appendFrame(output, frames[1])
    end
    return output
  end

  -- 往返模式每趟切換方向，起始方向由播放模式決定。
  local pingPong = direction == "Ping-pong" or direction == "Ping-pong reverse"
  local backwards = direction == "Reverse" or direction == "Ping-pong reverse"

  -- 匯出需要有限的序列。次數為零或省略時，往返走兩趟，單向走一趟。
  if passes == 0 then
    passes = pingPong and 2 or 1
  end

  for pass = 1, passes do
    local start, finish, step = 1, #frames, 1
    if backwards then
      start, finish, step = #frames, 1, -1
    end

    -- 上一趟已輸出轉折點，只跳過折返的起點。保留最後一趟的終點，
    -- 讓組合 GIF 中的每個 Tag 都能走完指定的單程數。
    if pingPong and pass > 1 then
      start = start + step
    end
    for index = start, finish, step do
      appendFrame(output, frames[index])
    end

    if pingPong then
      backwards = not backwards
    end
  end
  return output
end

-- 依序串接 parts 中的影格陣列，回傳新序列，保留各段交界處的重複影格。
function sequence.concat(parts)
  local output = {}
  for _, part in ipairs(parts) do
    for _, frame in ipairs(part) do
      appendFrame(output, frame)
    end
  end
  return output
end

-- 將標籤名稱 name 中的 Windows 禁用字元替換為底線，回傳整理後的檔名。
function sequence.safeName(name)
  local filename = name:gsub('[<>:"/\\|?*%c]', "_")
  filename = filename:gsub("[%. ]+$", "")
  if filename == "" then
    return "tag"
  end

  -- Windows 裝置名稱不分大小寫。只在比對時轉大寫，保留原本的拼法。
  local upperName = filename:upper()
  if upperName == "CON" or upperName == "PRN"
      or upperName == "AUX" or upperName == "NUL"
      or upperName:match("^COM[1-9]$") or upperName:match("^LPT[1-9]$") then
    return "_" .. filename
  end
  return filename
end

return sequence
