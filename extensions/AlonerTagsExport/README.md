# Tags Export by Aloner

Windows 版 Aseprite 1.3.18.7，0.1.0 預覽版。從 Edit → Preferences → Extensions 安裝 `aloner-tags-export-0.1.0.aseprite-extension`，再從 File 的匯出選單開啟 Tags Export by Aloner。可與 Aloner's Custom Export 並存。

## 使用與介面驗收

1. 建立四格內容不同的動畫，各格依序命名 Tag 為 one、two、three、four。開啟外掛，輸入基本檔名 Hero（不含副檔名）及已存在的主資料夾路徑。
2. Layers 可使用可見圖層、勾選圖層樹或指定單一圖層。試按 Select all 和 Clear，再只勾 two、four。確認未選 Tag 時三個輸出按鈕停用。
3. 保留預設合併，另勾分開輸出和編號。選 Export order，按 Export GIF。主目錄應有兩格的 Hero.gif，Split 內應有 Hero_01two.gif 和 Hero_02four.gif。
4. 再次開啟並重選相同 Tag。只勾分開輸出，用 Choose... 選 Split，勾編號並選 File tag order。按 Export Webp，應得到 Hero_02two.webp 和 Hero_04four.webp。
5. 只勾合併，輸入新子資料夾名稱，按 Export PNG Sequence。新目錄應有 Hero_0001.png 和 Hero_0002.png。重做一次並取消覆寫，檔案應維持原狀。確認原稿圖層與影格未改變。

兩個子資料夾欄位都可留空以使用主目錄，或輸入一層資料夾名稱。合併預設留空，分開預設 Split。輸出順序依時間軸排列，檔案編號取自原稿的 Sprite.tags 順序。重名時自動加上 _2、_3 等尾碼。

## 播放規則

- 使用完整畫布和原尺寸。各 Tag 沿用自己的方向。合併時套用主 Tag 重複次數，分開時主 Tag 播放一趟。兩者都展開巢狀 Tag 並套用其重複次數。同層子 Tag 交疊時停止並提示。
- Ignore empty frames 略過空白格並連續編號。若整段皆空，匯出會停止。PNG 覆寫提示依略過前的最大可能張數計算。
- Twitter 選項將每段 GIF 或 WebP 的最後一格時間縮至四分之一，最短 0.01 秒。PNG 不含播放時間。

## 批次驗證

從專案根目錄執行 `aseprite -b --script tests/test_tags_export.lua`。測試模擬主視窗輸入，實際寫檔並重新開啟動畫，暫存路徑印在終端機。
