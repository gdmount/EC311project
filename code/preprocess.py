"""输入预处理（只依赖 numpy 和 Pillow，不需要 torch）：和 FPGA 上的处理逐位一致。"""
import numpy as np
from PIL import Image

from character_model import channels, downsample_roi


def square_pad(img, fill=None):
    """padding the input pic as the square size, blanck area using the edge color"""
    img = img.convert("RGB")
    w, h = img.size
    if w == h:
        return img
    if fill is None:
        a = np.asarray(img)
        edge = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
        fill = tuple(int(v) for v in edge.mean(0))
    s = max(w, h)
    canvas = Image.new("RGB", (s, s), fill)
    canvas.paste(img, ((s - w) // 2, (s - h) // 2))
    return canvas


def to_rgb565_56(img):
    "Resize to FPGA input size => 224*224 => 56*56"
    rgb = np.asarray(square_pad(img).resize((224, 224), Image.Resampling.LANCZOS), np.uint8)
    return downsample_roi(rgb)


def to_input(img):
    "return port of input image, two output version. 0-255 RGB or 0-127 RGB"
    return channels(to_rgb565_56(img))


def load_input(path):
    with Image.open(path) as img:
        return to_input(img)


