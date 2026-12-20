-- 測試 AlonerCustomExport 的影格序列與檔名處理，只依賴 Lua 標準函式庫。
-- 請從專案根目錄以 Lua 或 Aseprite 批次模式執行，讓 dofile 能找到模組。
-- checkFrames 檢查影格順序，checkEqual 比對字串並統計通過的案例。
local sequence = dofile("extensions/AlonerCustomExport/sequence.lua")

-- 每個案例比對成功後才計入總數，讓測試摘要隨案例增減自動更新。
local passedCount = 0

-- 比對實際字串 actual 與預期字串 expected。失敗時顯示案例名稱 description
-- 及兩者的差異，成功時累計通過數。無回傳值。
local function checkEqual(description, actual, expected)
  if actual ~= expected then
    error(string.format("%s：預期 %q，實際得到 %q", description, expected, actual))
  end
  passedCount = passedCount + 1
end

-- 將影格陣列 frames 依序轉成逗號分隔的字串，與預期順序 expected 比對。
-- description 說明此案例要驗證的行為。無回傳值。
local function checkFrames(description, frames, expected)
  local actual = table.concat(frames, ",")
  checkEqual(description, actual, expected)
end

-- 影格範圍與串接
checkFrames("範圍包含起點與終點", sequence.range(3, 5), "3,4,5")
checkFrames("串接保留各段順序", sequence.concat({{1, 2}, {6, 7}, {2}}), "1,2,6,7,2")

-- 單向播放
checkFrames("正向播放三次", sequence.play({3, 4, 5}, "Forward", 3), "3,4,5,3,4,5,3,4,5")
checkFrames("反向播放兩次", sequence.play({3, 4, 5}, "Reverse", 2), "5,4,3,5,4,3")
checkFrames("單格依指定次數重複", sequence.play({8}, "Forward", 3), "8,8,8")

-- 往返播放以單程計次，折返時略過已輸出的轉折點，保留最後的終點。
checkFrames("一次只走單程", sequence.play({1, 2, 3}, "Ping-pong", 1), "1,2,3")
checkFrames("正向往返", sequence.play({1, 2, 3}, "Ping-pong", 2), "1,2,3,2,1")
checkFrames("反向往返", sequence.play({1, 2, 3}, "Ping-pong reverse", 2), "3,2,1,2,3")
checkFrames("零次預設走完一趟來回", sequence.play({1, 2, 3}, "Ping-pong", 0), "1,2,3,2,1")

-- Windows 檔名處理
checkEqual("禁用字元替換為底線", sequence.safeName("a:b/c\\d?"), "a_b_c_d_")
checkEqual("裝置保留名稱加上底線前綴", sequence.safeName("CON"), "_CON")
checkEqual("移除尾端句點後為空時使用預設名稱", sequence.safeName("..."), "tag")

print(string.format("%d sequence and filename checks passed", passedCount))
