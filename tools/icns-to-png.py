#!/usr/bin/env python3
"""把 AppIcon.icns 转成网页可用的 PNG。

.icns 是 macOS 专有图标容器格式, GitHub README / 浏览器都不认, 显示成破图。
所以文档里统一用 PNG, 这里负责从 icns 导出。

用法:
    python tools/icns-to-png.py [icns路径] [输出目录]

默认:
    icns   = Resources/AppIcon.icns
    输出   = docs/icon.png (512) 和 docs/icon-256.png (256)

依赖: Pillow (PIL 自带 ICNS 插件, 可直接读 .icns)
    pip install pillow
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit("需要 Pillow: pip install pillow")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZES = {512: "icon.png", 256: "icon-256.png"}


def main() -> None:
    icns = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "Resources", "AppIcon.icns")
    outdir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "docs")

    if not os.path.isfile(icns):
        sys.exit(f"找不到 icns: {icns}")

    os.makedirs(outdir, exist_ok=True)
    im = Image.open(icns)
    im.load()

    for size, name in SIZES.items():
        out = os.path.join(outdir, name)
        im.resize((size, size), Image.LANCZOS).save(out, optimize=True)
        print(f"{out}  ({size}x{size}, {os.path.getsize(out)} bytes)")


if __name__ == "__main__":
    main()
