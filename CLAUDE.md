# CLAUDE.md

## What this is

RVWO (IROS 2023, be2rlab): "A Robust Visual-Wheel SLAM System for Mobile Robots in Dynamic
Environments". A fork of ORB-SLAM3 (v1.0) that adds
- a landmark reliability model: per map point, a Bayesian belief of "moving" fused from a semantic
  prior (keypoint lies on a *person* pixel of a segmentation image) and the visual re-projection
  error (`Optimizer::LabelToProb`, `src/Optimizer.cc`); it drives an adaptive robust kernel
  (`g2o::RobustKernelAdaptive`, always on) for visual residuals;
- wheel-odometry factors under a planar-motion assumption (`src/OdomTypes.cpp`, `src/OdomFactor.cpp`,
  `Odom.*` settings) for the stereo-inertial-wheel mode.

The semantic prior is an image whose person pixels have BGR colour (61,5,150) (ADE20K palette);
the authors generated it with an external segmentation network (caffe-segnet code is commented out,
not shipped). No masks or wheel datasets are distributed with the repo.

## Build (native)

`build.sh`: builds `Thirdparty/DBoW2`, `Thirdparty/g2o`, extracts `Vocabulary/ORBvoc.txt.tar.gz`,
then the main CMake project (library `lib/libR-VIWO-ARK.so`). Deps: OpenCV 4, Eigen3, Pangolin,
glog, TBB, Boost (serialization), OpenSSL. Sophus is header-only in `Thirdparty/Sophus`.

Executables built by default: `Examples/RGB-D/rgbd_tum_seg` (RGB-D + semantic image),
`Examples/Stereo-Inertial-W/stereo_inertial_w_{openloris,seg_openloris,zed2}` (stereo-inertial-wheel),
`Examples/Stereo/stereo_semantic_openloris`, `Examples/Stereo-Inertial/*`. Other ORB-SLAM3 examples
need `-DBUILD_EXAMPLES=ON`. Note: a prebuilt `Examples/RGB-D/rgbd_tum_seg` binary is tracked in git.

## Run

- RGB-D semantic (TUM dynamic sequences): `rgbd_tum_seg Vocabulary/ORBvoc.txt Examples/RGB-D/TUM3.yaml <seq> <assoc>`,
  association lines `t rgb/x.png seg/x.png t_d depth/y.png` (see `Examples/RGB-D/rgbd_tum_script.sh`).
- Visual-wheel (OpenLORIS-Scene, registration required): `stereo_inertial_w_seg_openloris` expects
  `fisheye1_odom.txt`, `fisheye1_seg.txt`, `fisheye2_odom.txt`, `t265_imu.txt`, `odom_200.txt` in a
  custom layout and hard-codes output paths under `/home/wfram/...`.
- `evaluation/evaluate_ate_scale.py` (EuRoC, ns timestamps).

## Architecture

ORB-SLAM3 layout: `System` -> `Tracking` (frames, `GrabImageRGBDSemantic`, `GrabImageStereo...Segment`)
-> `LocalMapping` / `LoopClosing` threads, `Atlas`/`Map`/`KeyFrame`/`MapPoint`, `Optimizer` (g2o).
Semantic labels are read in the `Frame` constructors (`mvSegVal`, `mvDynKeys`), propagated to
`KeyFrame`, and turned into `MapPoint::mProbMov`/`mRelInv` used as adaptive-kernel weights.

## Docker (replication)

- `Dockerfile` (Ubuntu 20.04, OpenCV 4.2, Pangolin v0.6 from source, CPU torch 2.2.2 for masks).
- `docker/rgbd_tum_seg_headless.cc`: copy of `rgbd_tum_seg.cc` with viewer off, no real-time sleep,
  frame limit and output path.
- `docker/make_masks.py`: person masks via torchvision DeepLabV3-MobileNetV3 (pretrained, CPU
  inference) in the colour RVWO expects, plus an all-black "no prior" mask; writes associations.
- `docker/eval_ate.py`: ATE RMSE (SE3 alignment) vs TUM ground truth.
- `docker/run_demo.sh` (default CMD): TUM fr3/walking_xyz, runs with and without semantic prior,
  prints ATE and `[demo] RESULT: PASS|FAIL`.

```
docker build --progress=plain -t osrr/be2rlab__rvwo:demo .
docker run --rm --name osrr_rvwo -v /path/to/data:/data osrr/be2rlab__rvwo:demo
```
