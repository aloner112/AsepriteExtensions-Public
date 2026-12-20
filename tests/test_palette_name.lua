-- 純 Lua 分組測試。可在專案根目錄以 Lua 或 Aseprite 執行，斷言失敗即停止。
local model = dofile("extensions/AlonerPaletteName/model.lua")
-- 重複色票及無標題、空白名稱均需保留原索引。
local entries = {
  {index=0, name="", pixel=1},
  {index=1, name="[莉娜]膚色-2暗色", pixel=2},
  {index=2, name="黑色", pixel=3},
  {index=3, name="[莉娜]膚色-1亮色", pixel=2}
}
local groups = model.group(entries, false)
assert(groups[1][1].index == 1 and groups[2].key == "plain")
assert(#model.rows(groups, {empty=true}) == 6)
model.group(entries, true)
assert(entries[2].label == "膚色-2暗色")
assert(model.match(entries, 2, 3) == 3)
assert(model.match(entries, 4, 1) == nil)
for _, group in ipairs(model.group(entries, true)) do
  if group.title == "莉娜" then
    assert(group[1].index == 3 and group[2].index == 1)
  end
end
print("Model OK")
