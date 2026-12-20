-- 純 Lua 色票模型。group 建立分組，match 排除近似色，rows 產生可見列。
local M = {}

-- 比較兩筆完整名稱，回傳先後關係，同名時依原索引。
local function before(a, b)
  if a.name == b.name then return a.index < b.index end
  return a.name < b.name
end

-- 傳入索引順序的色票與排序開關，回傳群組陣列，不移動來源色票。
function M.group(entries, sorted)
  local list, groups, byKey = {}, {}, {}
  for i, entry in ipairs(entries) do list[i] = entry end
  if sorted then table.sort(list, before) end
  for _, entry in ipairs(list) do
    local title = entry.name:match("%[([^%]]+)%]")
    local label, key = entry.name, "plain"
    if title then
      key = "title/" .. title
      label = label:gsub("%[[^%]]+%]", "", 1):match("^%s*(.-)%s*$")
    elseif label == "" then
      key, title = "empty", "未命名"
    else
      title = "未分類"
    end
    local group = byKey[key]
    if not group then
      group = {key=key, title=title}
      byKey[key] = group
      if key ~= "empty" then groups[#groups+1] = group end
    end
    entry.key, entry.label = key, label
    group[#group+1] = entry
  end
  if byKey.empty then groups[#groups+1] = byKey.empty end
  return groups
end

-- 依群組及收合狀態回傳顯示列，標題列沒有 index。
function M.rows(groups, folded)
  local rows = {}
  for _, group in ipairs(groups) do
    rows[#rows+1] = group
    if not folded[group.key] then
      for _, entry in ipairs(group) do rows[#rows+1] = entry end
    end
  end
  return rows
end

-- 以色票陣列、RGBA 和候選索引找出原索引。Color.index 可能只代表近似色。
function M.match(entries, pixel, index)
  local candidate = entries[index+1]
  if candidate and candidate.pixel == pixel then return index end
  for _, entry in ipairs(entries) do
    if entry.pixel == pixel then return entry.index end
  end
  return nil
end

return M
