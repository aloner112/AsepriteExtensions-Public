"""使用 Python 3 標準函式庫逐一打包獨立外掛，並附上專案授權條款。"""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json

root = Path(__file__).resolve().parents[1]
dist = root / "dist"
dist.mkdir(exist_ok=True)
for extension in sorted((root / "extensions").iterdir()):
    manifest = extension / "package.json"
    if not manifest.is_file():
        continue
    metadata = json.loads(manifest.read_text(encoding="utf-8"))
    destination = dist / f"{metadata['name']}-{metadata['version']}.aseprite-extension"
    with ZipFile(destination, "w", ZIP_DEFLATED) as output:
        # 每個安裝包可單獨交付，統一從專案根目錄取得授權條款。
        output.write(root / "LICENSE", "LICENSE")
        for path in sorted(extension.rglob("*")):
            if path.is_file():
                output.write(path, path.relative_to(extension))
    print(destination)
