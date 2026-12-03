"""第 4 级：通过 USB-UART 把图片发给 Nexys A7 上的 uart_npu_top，读回 FPGA 的推理结果，
并和整数孪生模型（第 2 级）对照。两边应当逐位一致。

协议见 M-CNN-NPU/rtl/board/uart_npu_top.sv：
  电脑 -> FPGA：A5 5A + 3136 个 RGB565 像素（小端），共 6274 字节
  FPGA -> 电脑：55 56, class, score(int32 LE), cycles(uint32 LE), checksum，共 12 字节

用法:
    python fpga_uart.py --list                                   # 列出串口
    python fpga_uart.py --port /dev/tty.usbserial-XXXX 图片1.png [图片2.jpg ...]
    python fpga_uart.py --port COM5 ../external/usagi             # 也可以给文件夹
    python fpga_uart.py --port COM5 --model ../runs10/final/integer_model.npz ../MyTestSource   # 10 类
    （类别名自动读 --model 同目录的 classes.json；没有就按 2 类 usagi/other）
需要 pyserial：pip install pyserial
"""
import argparse
import struct
import time
from pathlib import Path

import numpy as np
from PIL import Image

from character_model import layers
from preprocess import to_rgb565_56

CLASSES = ["usagi", "other"]
EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp"}
CLOCK_HZ = 50_000_000


def packet(pixels):
    return b"\xA5\x5A" + pixels.astype("<u2").tobytes()


def parse(reply):
    if len(reply) != 12:
        raise IOError(f"only got {len(reply)} bits (expect 12）")
    if reply[:2] != b"UV":
        raise IOError(f"A5 and 5A header error: {reply.hex()}")
    if sum(reply[:11]) & 0xFF != reply[11]:
        raise IOError(f"Checksum error: {reply.hex()}")
    cls, score, cycles = struct.unpack("<BiI", reply[2:11])
    return cls, score, cycles


def expand(paths):
    for p in paths:
        if p.is_dir():
            yield from sorted(f for f in p.rglob("*") if f.suffix.lower() in EXTS)
        else:
            yield p


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("images", type=Path, nargs="*")
    ap.add_argument("--port")
    ap.add_argument("--baud", type=int, default=1000000)
    ap.add_argument("--model", type=Path, default=Path(__file__).parents[1] / "runs" / "v4" / "integer_model.npz")
    ap.add_argument("--list", action="store_true")
    args = ap.parse_args()

    import serial
    from serial.tools import list_ports

    if args.list or not args.port:
        for p in list_ports.comports():
            print(f"{p.device:30s} {p.description}")
        if not args.port:
            print("\n using --port, using the bigger one or 'Digilent' / 'FT2232'")
        return

    model = dict(np.load(args.model))
    global CLASSES
    names = args.model.parent / "classes.json"
    if names.exists():
        import json
        CLASSES = json.loads(names.read_text(encoding="utf8"))
    print(f"model {args.model}，{len(CLASSES)} class: {CLASSES}")
    files = list(expand(args.images))
    match = 0
    with serial.Serial(args.port, args.baud, timeout=2) as ser:
        ser.reset_input_buffer()
        for f in files:
            with Image.open(f) as img:
                pixels = to_rgb565_56(img)
            twin = layers(pixels, model)[-1]
            t0 = time.perf_counter()
            ser.write(packet(pixels))
            ser.flush()
            cls, score, cycles = parse(ser.read(12))
            dt = time.perf_counter() - t0
            same = cls == int(twin.argmax()) and score == int(twin.max())
            match += same
            name = CLASSES[cls] if cls < len(CLASSES) else f"out of time({cls})"
            print(
                f"{'✓' if same else '✗ not same'}  FPGA: {name:5s} score {score:7d}  "
                f"process {cycles / CLOCK_HZ * 1e3:.1f} ms  cycle {dt * 1e3:.0f} ms  "
                f"twin: {CLASSES[int(twin.argmax())]} {int(twin.max())}  {f.name}"
            )
    print(f"\n{match}/{len(files)} same as twin")


if __name__ == "__main__":
    main()
