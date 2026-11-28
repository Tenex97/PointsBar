#!/usr/bin/env python3
"""生成 AppIcon.icns：Apple 网格（824 内容 + 100 留白）+ 青绿渐变 + 白色闪电。
用法：python3 tools/MakeIcon.py
"""
import os
import subprocess
from PIL import Image, ImageDraw, ImageFilter

S = 1024          # 最终尺寸
K = 4             # 超采样倍数
N = S * K
PAD = 100 * K     # Apple 规范：四周留 100/1024
BOX = N - PAD * 2
RAD = int(BOX * 0.2237)   # 连续圆角近似

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def squircle_mask():
    m = Image.new("L", (N, N), 0)
    ImageDraw.Draw(m).rounded_rectangle([PAD, PAD, N - PAD, N - PAD], radius=RAD, fill=255)
    return m


def gradient():
    """左上 → 右下 的青绿渐变 + 左上柔光"""
    top = (52, 216, 171)      # #34D8AB
    bot = (4, 156, 122)       # #049C7A
    g = Image.new("RGB", (N, N))
    px = g.load()
    for y in range(N):
        for x in range(0, N, 8):
            t = (x / N * 0.45 + y / N * 0.55)
            c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
            for dx in range(8):
                if x + dx < N:
                    px[x + dx, y] = c
    # 左上柔光
    glow = Image.new("L", (N, N), 0)
    gd = ImageDraw.Draw(glow)
    gd.ellipse([-N * 0.15, -N * 0.35, N * 0.85, N * 0.55], fill=90)
    glow = glow.filter(ImageFilter.GaussianBlur(N * 0.10))
    white = Image.new("RGB", (N, N), (255, 255, 255))
    g = Image.composite(white, g, glow.point(lambda v: int(v * 0.38)))
    return g


def bolt_points():
    """标准闪电多边形，等比缩放居中"""
    # 自绘闪电（与 SF Symbols 无关，避免图标授权问题）
    poly = [(0.600, 0.000), (0.000, 0.615), (0.395, 0.615),
            (0.335, 1.000), (1.000, 0.375), (0.545, 0.375)]
    h = BOX * 0.50
    w = h * 0.68
    # 按多边形实际包围盒居中，避免视觉重心偏右下
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    cx = (min(xs) + max(xs)) / 2
    cy = (min(ys) + max(ys)) / 2
    return [(PAD + BOX / 2 + (px - cx) * w, PAD + BOX / 2 + (py - cy) * h) for px, py in poly]


def main():
    mask = squircle_mask()
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    img.paste(gradient(), (0, 0), mask)

    # 内描边：顶部高光 + 整体 1px 半透明白
    line = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    ld = ImageDraw.Draw(line)
    ld.rounded_rectangle([PAD, PAD, N - PAD, N - PAD], radius=RAD,
                         outline=(255, 255, 255, 46), width=int(3 * K))
    img.alpha_composite(Image.composite(line, Image.new("RGBA", (N, N), (0, 0, 0, 0)), mask))

    # 闪电投影
    bolt = Image.new("L", (N, N), 0)
    ImageDraw.Draw(bolt).polygon(bolt_points(), fill=255)
    shadow = bolt.filter(ImageFilter.GaussianBlur(16 * K))
    sh = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    sh.paste(Image.new("RGBA", (N, N), (6, 70, 54, 85)), (0, 12 * K), shadow)
    img.alpha_composite(Image.composite(sh, Image.new("RGBA", (N, N), (0, 0, 0, 0)), mask))

    # 闪电本体（略带回弹的白色）
    body = Image.new("RGBA", (N, N), (255, 255, 255, 255))
    img.paste(body, (0, 0), bolt)

    img = img.resize((S, S), Image.LANCZOS)
    iconset = os.path.join(ROOT, "Icon.iconset")
    os.makedirs(iconset, exist_ok=True)
    for sz in (16, 32, 128, 256, 512):
        img.resize((sz, sz), Image.LANCZOS).save(f"{iconset}/icon_{sz}x{sz}.png")
        img.resize((sz * 2, sz * 2), Image.LANCZOS).save(f"{iconset}/icon_{sz}x{sz}@2x.png")
    img.save(os.path.join(ROOT, "icon-preview.png"))

    icns = os.path.join(ROOT, "AppIcon.icns")
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", icns], check=True)
    print("built:", icns)


if __name__ == "__main__":
    main()
