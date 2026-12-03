"""不连板子，用整数孪生模型算出每张图的预期结果（和 FPGA 应当逐位一致）。
用法: python twin_predict.py ../test_images > ../expected_results.csv
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image
from character_model import layers
from preprocess import to_rgb565_56
here = Path(__file__).resolve().parents[1]
model = dict(np.load(here / "model" / "integer_model.npz"))
classes = json.loads((here / "model" / "classes.json").read_text(encoding="utf8"))
print("file,expected_class,class_id,score")
for p in sorted(Path(sys.argv[1]).iterdir()):
    if p.suffix.lower() not in {".png", ".jpg", ".jpeg", ".webp", ".bmp"}:
        continue
    with Image.open(p) as im:
        s = np.asarray(layers(to_rgb565_56(im), model)[-1])
    k = int(s.argmax())
    print(f"{p.name},{classes[k]},{k},{int(s[k])}")
