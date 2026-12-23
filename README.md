# Aloner's Aseprite Extensions

這是我（Aloner）用 Codex 做的 Aseprite 外掛集合。大部分程式碼都沒經過人工詳細檢查，歡迎拿去用，也歡迎自己改。

> **使用前請先備份作品，拿副本試跑。** 這些外掛都還是預覽版，我不保證它們在你的環境裡能正常運作。使用風險請自行承擔，詳細條款見 [MIT 授權](LICENSE)。

目標環境為 Windows 版 Aseprite 1.3.18.7。

## 外掛

- [Palette name by Aloner](extensions/AlonerPaletteName/README.md) 提供色票註解、群組獨立視窗、整列選色、吸色定位、全文件查色與換色、同色選取與未使用色票清理（0.6.1 預覽版）。

- [Aloner's Custom Export](extensions/AlonerCustomExport/README.md)：多 Tag、多圖層動畫 GIF 匯出（0.1.0 預覽版）。
- [Tags Export by Aloner](extensions/AlonerTagsExport/README.md)：合併或分開輸出指定 Tag，支援 GIF、PNG 序列與 WebP（0.1.0 預覽版）。

## 開發結構

```
extensions/
  AlonerPaletteName/
    package.json
    main.lua
    actions.lua
    model.lua
    README.md
    CHANGELOG.md
  AlonerCustomExport/
    package.json
    main.lua
    sequence.lua
    README.md
    CHANGELOG.md
  AlonerTagsExport/
    package.json
    main.lua
    sequence.lua
    README.md
    CHANGELOG.md
tests/
  test_palette_name.lua
  test_palette_sprite.lua
  test_sequence.lua
  test_tags_export.lua
tools/
  build.py
```

每個外掛獨立封裝、安裝及版本控管。日後 Palette Notes 等外掛可以新增自己的資料夾，不需與 Custom Export 綁定安裝。

## 在 VS Code 自動更新 Aseprite Types

開啟專案和執行既有測試都可以不安裝 GitHub CLI。若要讓 VS Code 在開啟專案時自動更新 Aseprite API 型別定義，請在每台開發電腦上完成以下設定。

1. 安裝 [GitHub CLI](https://cli.github.com/)（`gh`），然後重新啟動 VS Code。
2. 在終端機執行 `gh auth login` 登入 GitHub，並用 `gh auth status` 確認登入狀態。
3. 用 VS Code 開啟專案根目錄。確認信任此工作區後，允許自動執行工作（Allow Automatic Tasks）。

每次開啟專案時，`Update Aseprite Types` 工作都會從[上游最新 Release](https://github.com/Tsukina-7mochi/aseprite-type-definition/releases/latest) 下載並覆寫 `types/aseprite/aseprite.lua`，即使版本相同也會重新下載。此檔案由 Lua Language Server 透過 `.luarc.json` 載入，Git 會忽略它。

若要手動更新或重試，按 `Ctrl+Shift+P`，執行 `Tasks: Run Task`，再選擇 `Update Aseprite Types`。

## 在 VS Code 執行測試

在每台開發電腦上，請將專案 `.vscode/settings.json` 中的 `aseprite.executable` 設為本機 Aseprite 1.3.18.7 執行檔的完整路徑。Git 會忽略這個設定檔。

按 `Ctrl+Shift+P` 執行 `Tasks: Run Task`，選擇 `Test Sequence` 或 `Test Aseprite Log`，在終端機查看結果。

## 建置

在儲存庫根目錄執行：

```sh
python tools/build.py
lua tests/test_sequence.lua
```

產生的 `dist/*.aseprite-extension` 可直接雙擊安裝，或在 Aseprite Preferences > Extensions > Add Extension 中安裝。

## 授權

本專案採用 [MIT 授權](LICENSE)，可商用、修改、散布及販售。複製或散布本軟體或其重要部分時，請保留著作權聲明與授權聲明。每個外掛安裝包都附有 `LICENSE`。
