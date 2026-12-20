# Aloner's Custom Export 0.1.0 (Preview)

目標 Aseprite 1.3.18.7。安裝完成後，開啟 Sprite 並使用 File > Export > Aloner's Custom Export。

## 使用

- Frames：All frames、Selected frames、Selected tags、單一 Tag。
- Selected tags：直接勾選多個 Tag；依 Timeline 起始影格排列。可同時勾選合併及分開輸出，至少需要一種。分開輸出的檔名為「原檔名_Tag名稱.gif」，名稱撞名時加數字。
- 在 Selected tags 模式下，合併 GIF 依各 Tag 的 Repeat 次數播放，0 視為 1 次。勾選「Export each tag as its own GIF」時，個別 GIF 忽略所選 Tag 的 Repeat，只輸出一個單程。兩種輸出都保留指定的播放方向。Ping-pong 的一次是單程，往返為兩次。
- Layers：Visible layers、Selected layers、單一圖層。Selected layers 的 Choose layers 為階層式勾選視窗；群組可收合，勾選群組會選取其所有子圖層；部分勾選以 [partial] 標示。
- Output：顯示目前輸出資料夾；支援比例、Canvas、Selection bounds、Slice、Apply pixel ratio、Ignore empty frames、Twitter 尾格延遲調整。
- Play nested subtags：可選擇展開完全包含的子 Tag，交錯或相同範圍的歧義會報錯。預設關閉，避免選中的外層 Tag 又隱含播放另一個選中的 Tag。
- 匯出前檢查已有同名檔案並要求確認。透過臨時 Sprite 重新組合影格，應不改變原始 Sprite。

## 預覽版限制與待驗證項目

- 本版自訂輸出只支援 GIF；其他格式請使用下方 Open original Export As 或原本的 Export As。
- 特別是 nested tags、ping-pong 轉折/最後端點、Twitter、slice、indexed color、reference layer、tilemap、blend mode、alpha/color quantization 與原版行為是否完全一致，須在實機驗證。
- 尚未有 Aseprite 執行環境進行實機測試。已進行 Lua 語法檢查與純 Lua 序列測試。
- 不支援每個 Tag 任意排序；之後可加入拖放或上下移動。
- 若匯出中途遇到錯誤，之前已成功寫出的檔案會保留。請勿在未備份的資料上測試預覽版。

## 實機驗收清單

1. 安裝外掛，確認原本 Export As 保留，新增選單出現在 File > Export。
2. 建立 6 影格、不同 duration 的動畫，設定 Tag A (1–2, repeat 2) 和 Tag B (4–6, repeat off)。同時勾選兩種輸出，合併順序預期為 1,2,1,2,4,5,6，個別 GIF 分別為 1,2 與 4,5,6。只勾選個別輸出時，兩個 GIF 的影格順序應維持相同。
3. 兩個輸出模式可同時選，同時取消或不勾 Tag 時 Export 應停用。
4. 測試隱藏群組、巢狀群組、部分選取、展開收合、取消 Apply、同名圖層。
5. 測試不同位置的 selection/slice、200% 最近鄰縮放、空影格、輸出路徑變動。
6. 測試覆寫取消、唯讀資料夾、失敗後原稿內容與 dirty state 不變。
7. 比對原版 Export As 的結果（尤其方向、重複、子 Tag、Twitter），再迭代。
