#!/usr/bin/env python3
"""Generate RVWO semantic-prior images for a TUM RGB-D sequence (CPU inference only).

RVWO (src/Frame.cc) marks a keypoint as 'person' when the pixel of the segmentation image equals
BGR (61,5,150), i.e. the ADE20K person colour used by the authors' segmentation network.
The authors do not ship their masks, so we produce them with a pretrained torchvision
DeepLabV3-MobileNetV3 (COCO/VOC labels, class 15 = person) and paint person pixels in that colour.
Also writes an 'empty' mask (all black, no semantic prior) and two association files:
   <t> rgb/<x>.png seg/<x>.png <t_d> depth/<y>.png
Usage: make_masks.py <seq_dir> [max_frames]
"""
import os, sys, bisect
import numpy as np
import torch, torchvision
from PIL import Image

seq = sys.argv[1]
maxf = int(sys.argv[2]) if len(sys.argv) > 2 and int(sys.argv[2]) > 0 else None
torch.set_num_threads(int(os.environ.get("MASK_THREADS", "3")))

def read_list(f):
    out = []
    for l in open(os.path.join(seq, f)):
        if l.startswith('#') or not l.strip():
            continue
        t, p = l.split()[:2]
        out.append((float(t), p))
    return out

rgb, dep = read_list('rgb.txt'), read_list('depth.txt')
dts = [d[0] for d in dep]
assoc = []
for t, p in rgb:
    i = bisect.bisect_left(dts, t)
    cands = [j for j in (i - 1, i) if 0 <= j < len(dts)]
    j = min(cands, key=lambda k: abs(dts[k] - t))
    if abs(dts[j] - t) < 0.02:
        assoc.append((t, p, dep[j][0], dep[j][1]))
if maxf:
    assoc = assoc[:maxf]

os.makedirs(os.path.join(seq, 'seg'), exist_ok=True)
empty_path = 'seg_empty.png'
Image.fromarray(np.zeros((480, 640, 3), np.uint8)).save(os.path.join(seq, empty_path))

model = torchvision.models.segmentation.deeplabv3_mobilenet_v3_large(weights='COCO_WITH_VOC_LABELS_V1').eval()
mean = torch.tensor([0.485, 0.456, 0.406]).view(3, 1, 1)
std = torch.tensor([0.229, 0.224, 0.225]).view(3, 1, 1)
PERSON_RGB = (150, 5, 61)  # == BGR (61,5,150) once written as PNG and read by OpenCV
person_frac = []
with torch.no_grad():
    for k, (t, p, td, pd) in enumerate(assoc):
        out = os.path.join(seq, 'seg', os.path.basename(p))
        if not os.path.exists(out):
            im = np.asarray(Image.open(os.path.join(seq, p)).convert('RGB'))
            x = (torch.from_numpy(im).permute(2, 0, 1).float() / 255 - mean) / std
            lab = model(x[None])['out'][0].argmax(0).numpy()
            m = np.zeros_like(im)
            m[lab == 15] = PERSON_RGB
            Image.fromarray(m).save(out)
        else:
            m = np.asarray(Image.open(out))
        person_frac.append(float((m[..., 0] == PERSON_RGB[0]).mean()))
        if k % 100 == 0:
            print(f"[masks] {k}/{len(assoc)} person pixels {100*person_frac[-1]:.1f}%", flush=True)

with open(os.path.join(seq, 'assoc_seg.txt'), 'w') as f:
    for t, p, td, pd in assoc:
        f.write(f"{t:.6f} {p} seg/{os.path.basename(p)} {td:.6f} {pd}\n")
with open(os.path.join(seq, 'assoc_empty.txt'), 'w') as f:
    for t, p, td, pd in assoc:
        f.write(f"{t:.6f} {p} {empty_path} {td:.6f} {pd}\n")
pf = np.array(person_frac)
print(f"[masks] frames={len(assoc)} frames_with_person={(pf > 0.005).sum()} mean_person_pixels={100*pf.mean():.1f}%")
