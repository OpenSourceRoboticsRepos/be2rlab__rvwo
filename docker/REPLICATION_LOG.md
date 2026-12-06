---
venue: IROS
year: 2023
repo: be2rlab__rvwo
url: https://github.com/be2rlab/rvwo
commit: 8d49c36
paper: "RVWO: A Robust Visual-Wheel SLAM System for Mobile Robots in Dynamic Environments"
languages: C++, Python
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/rgbd_tum_seg_headless.cc, docker/make_masks.py, docker/eval_ate.py
base_image: ubuntu:20.04
gpu_required: "no"
data: downloaded TUM RGB-D fr3/walking_xyz (528 MB tgz); semantic masks generated on CPU with pretrained torchvision DeepLabV3-MobileNetV3 (authors' masks not released)
demo: RVWO RGB-D semantic mode on TUM fr3/walking_xyz with person masks vs empty masks, ATE RMSE vs ground truth
run_command: docker build --progress=plain -t osrr/be2rlab__rvwo:demo . && docker run --rm --name osrr_rvwo -v $SCRATCH/data:/data osrr/be2rlab__rvwo:demo
result: partial
result_detail: "walking_xyz 827 frames, 4 runs: ATE RMSE with semantic prior 0.025-0.148 m (0 lost frames) vs 0.60-0.86 m without (up to 89 lost); wheel-odometry (OpenLORIS) path not run, data registration-gated"
fixes: Python/OpenGL/Pangolin link flags for a headless example; created hard-coded author folders (/home/wfram/...) and symlinked label_log.txt to /dev/null (fprintf(NULL) segfault in Optimizer::LabelToProb); viewer disabled via headless copy of rgbd_tum_seg.cc; masks generated with pretrained DeepLabV3 in the colour BGR(61,5,150) RVWO expects
image_size: 4.67 GB
build_minutes: 11
work_minutes: 25
date: "2026-12-06"
---

## Summary

RVWO (ORB-SLAM3 fork) builds cleanly on Ubuntu 20.04 / OpenCV 4.2 / Pangolin v0.6, CPU only.
The headless demo runs the paper's RGB-D semantic mode (landmark reliability model = semantic
prior + reprojection error, adaptive robust kernel) on TUM fr3/walking_xyz, a dynamic sequence with
two people walking. With person masks the system tracks the whole sequence (ATE RMSE 0.025-0.148 m
over 4 runs); with empty masks (no semantic prior) it degrades to 0.60-0.86 m and loses tracking on
up to 89 frames. The wheel-odometry fusion (stereo-inertial-wheel, OpenLORIS-Scene) was not run:
the dataset requires registration and the example expects a custom file layout with segmentation
images that are not distributed. Hence `partial`.

## Repository

- C++ ORB-SLAM3 v1.0 fork; library `libR-VIWO-ARK.so`; Thirdparty DBoW2, g2o, Sophus; no Dockerfile, no ROS.
- Semantic prior: a segmentation image where person pixels are BGR (61,5,150) (ADE20K palette);
  read in `Frame` constructors, fused in `Optimizer::LabelToProb`. The authors' segmentation
  (caffe-segnet) is commented out and no masks are shipped.
- Executables: `rgbd_tum_seg` (TUM RGB-D + seg), `stereo_inertial_w_*_openloris`, `stereo_inertial_w_zed2`
  (wheel odometry), others. A prebuilt `rgbd_tum_seg` binary is tracked in git.
- `System.Kernel` setting is ignored: the adaptive kernel is hard-coded.

## Steps

1. Read README/CMakeLists/examples. Chose the RGB-D semantic example (`rgbd_tum_seg`), since TUM is
   freely downloadable; OpenLORIS (wheel odometry) is registration-gated.
2. Dockerfile: ubuntu:20.04, apt OpenCV/Eigen/glog/TBB/Boost/OpenSSL, Pangolin v0.6 from source,
   CPU torch 2.2.2/torchvision 0.17.2 (mask inference only), build DBoW2, g2o, main library (make -j3).
   Main build succeeded first try (only warnings), ~5 min for the library.
3. Headless runner `docker/rgbd_tum_seg_headless.cc` (copy of the example: viewer off, no real-time
   sleep). Linking failed: `libpangolin.so: DSO missing from command line`, then `undefined reference
   to glTexImage2D` -> added -lpangolin -lDBoW2 -lg2o -lglog -ltbb -lboost_serialization -lcrypto -lGL -lOpenGL -lGLEW.
4. First run segfaulted after frame 0 in LocalMapping thread; gdb:
   `__vfprintf_internal (s=0x0, format="%0.3f \n") ... Optimizer::LabelToProb(..., KeyFrame*)` -
   the library fopen()s `/home/wfram/r_viwo_ark_ws/src/R-VIWO-ARK/label_log.txt` without a NULL check.
   Fix in Dockerfile: create the author directories (also the imwrite debug folders in LocalMapping)
   and symlink the log to /dev/null.
5. Masks: `docker/make_masks.py` runs torchvision DeepLabV3-MobileNetV3 (COCO/VOC weights, person=15)
   on CPU (3 threads), writes person pixels as RGB(150,5,61) PNGs plus an all-black mask and
   association files (rgb-depth matched within 20 ms -> 827 of 859 frames). ~2 min for 827 frames.
6. 60-frame test PASS, then full runs (4x). Fixed log filter (a "mpLocalMapper is not finished" spam
   truncated the output).

## Result

Host load during runs: load average 5.3-7.7 (other replications in parallel). Tracking ~10 ms/frame.

```
[masks] frames=827 frames_with_person=687 mean_person_pixels=16.0%
[demo] step 2: RVWO RGB-D, semantic prior = seg
[rvwo] frames=827 not_ok_frames=0 median_track_s=0.0097994 mean_track_s=0.0099854
[demo] ATE seg: ate_rmse=0.0252 matched=826 gt_length_m=6.55
[demo] step 2: RVWO RGB-D, semantic prior = empty
[rvwo] frames=827 not_ok_frames=89 median_track_s=0.010165 mean_track_s=0.012186
[demo] ATE empty: ate_rmse=0.8174 matched=824 gt_length_m=6.50
[demo] summary: ATE RMSE with semantic prior = 0.0252 m, without = 0.8174 m
[demo] RESULT: PASS
```

All 4 full runs, ATE RMSE (m) with prior / without: 0.050/0.661, 0.025/0.817, 0.118/0.595, 0.148/0.859.
PASS criterion: trajectory produced and ATE with semantic prior < 0.5 m.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/be2rlab__rvwo.git
cd be2rlab__rvwo
docker build --progress=plain -t osrr/be2rlab__rvwo:demo .
docker run --rm --name osrr_rvwo -v /data/ecervera/replication_scratch/be2rlab__rvwo/data:/data osrr/be2rlab__rvwo:demo
# DEMO_FRAMES=60 for a quick test; the sequence is downloaded into /data if absent
```
Build logs: /data/ecervera/replication_scratch/be2rlab__rvwo/build*.log; run logs run_full*.log.

## Limitations / notes

- Masks are not the authors' (they used an ADE20K-trained network, not released); ours come from a
  pretrained COCO/VOC DeepLabV3 on CPU. Results therefore are not directly comparable with the
  paper's table, and run-to-run variance (multithreaded SLAM) is large: 0.025-0.148 m.
- Wheel-odometry fusion (the "W" in RVWO) not exercised: OpenLORIS-Scene needs registration and the
  examples expect a custom layout (`fisheye1_odom.txt`, `fisheye1_seg.txt`, `odom_200.txt`) with
  segmentation images; output paths are hard-coded to /home/wfram.
- The upstream code writes debug PNGs/logs to hard-coded /home/wfram paths; the Dockerfile creates
  these folders (and discards the label log) instead of patching sources.
- CPU-only throughout (GPU unavailable on the host); no GPU is needed.
