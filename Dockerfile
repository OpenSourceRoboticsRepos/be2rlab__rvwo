# RVWO (IROS 2023) -- Robust Visual-Wheel SLAM, headless replication image (CPU only).
#
# Build:
#   docker build --progress=plain -t osrr/be2rlab__rvwo:demo .
# Run demo (TUM RGB-D fr3/walking_xyz, ~530 MB, downloaded on first run unless mounted):
#   docker run --rm --name osrr_rvwo -v /path/to/scratch/data:/data osrr/be2rlab__rvwo:demo
#   (if /data/rgbd_dataset_freiburg3_walking_xyz exists it is used, else it is downloaded there)
# Env: DEMO_FRAMES=N limits the number of frames (default: all 859).
#
# The demo (docker/run_demo.sh):
#   1. builds person masks (semantic prior) with a pretrained DeepLabV3-MobileNetV3 (torchvision,
#      COCO/VOC labels, CPU inference only), painted in the ADE20K person colour that RVWO expects;
#   2. runs RVWO RGB-D (adaptive kernel + semantic landmark reliability) with the masks and
#      with empty masks (no semantic prior);
#   3. computes ATE RMSE vs TUM ground truth and prints "[demo] RESULT: PASS|FAIL".
FROM ubuntu:20.04
ENV DEBIAN_FRONTEND=noninteractive
ARG MAKEFLAGS=-j3
ENV MAKEFLAGS=${MAKEFLAGS}

RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential cmake git wget ca-certificates pkg-config \
      libeigen3-dev libopencv-dev libgoogle-glog-dev libtbb-dev libboost-all-dev libssl-dev \
      libgl1-mesa-dev libglew-dev libepoxy-dev libegl1-mesa-dev libwayland-dev libxkbcommon-dev wayland-protocols \
      python3 python3-pip python3-numpy python3-dev \
    && rm -rf /var/lib/apt/lists/*

# Pangolin (linked by the library; viewer is disabled in the demo)
RUN git clone --depth 1 --branch v0.6 https://github.com/stevenlovegrove/Pangolin.git /opt/Pangolin && \
    cd /opt/Pangolin && mkdir build && cd build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DBUILD_EXAMPLES=OFF -DBUILD_TESTS=OFF -DBUILD_PANGOLIN_PYTHON=OFF && \
    make -j3 && make install && ldconfig

# CPU-only PyTorch for the mask generator (inference only; no training)
RUN pip3 install --no-cache-dir torch==2.2.2+cpu torchvision==0.17.2+cpu \
      --index-url https://download.pytorch.org/whl/cpu && \
    pip3 install --no-cache-dir pillow && \
    python3 -c "import torchvision; torchvision.models.segmentation.deeplabv3_mobilenet_v3_large(weights='COCO_WITH_VOC_LABELS_V1')"

WORKDIR /opt/rvwo
COPY CMakeLists.txt /opt/rvwo/
COPY cmake /opt/rvwo/cmake
COPY cmake_modules /opt/rvwo/cmake_modules
COPY include /opt/rvwo/include
COPY src /opt/rvwo/src
COPY Thirdparty /opt/rvwo/Thirdparty
COPY Vocabulary /opt/rvwo/Vocabulary
COPY Examples /opt/rvwo/Examples
COPY evaluation /opt/rvwo/evaluation

RUN cd Thirdparty/DBoW2 && mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j3 && \
    cd /opt/rvwo/Thirdparty/g2o && mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j3 && \
    cd /opt/rvwo/Vocabulary && tar -xf ORBvoc.txt.tar.gz && \
    cd /opt/rvwo && mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j3

COPY docker /opt/rvwo/docker
# Headless variant of Examples/RGB-D/rgbd_tum_seg (no viewer, no real-time sleep, configurable outputs)
RUN g++ -O3 -std=c++14 -DCOMPILEDWITHC11 docker/rgbd_tum_seg_headless.cc -o /opt/rvwo/build/rgbd_tum_seg_headless \
      -I/opt/rvwo -I/opt/rvwo/include -I/opt/rvwo/include/CameraModels -I/opt/rvwo/Thirdparty/Sophus \
      -I/usr/include/eigen3 -I/usr/include/opencv4 -I/usr/local/include \
      -L/opt/rvwo/lib -lR-VIWO-ARK -L/usr/local/lib -lpangolin -L/opt/rvwo/Thirdparty/DBoW2/lib -lDBoW2 -L/opt/rvwo/Thirdparty/g2o/lib -lg2o $(pkg-config --libs opencv4) -lglog -ltbb -lboost_serialization -lcrypto -lGL -lOpenGL -lGLEW -lpthread \
      -Wl,-rpath,/opt/rvwo/lib:/opt/rvwo/Thirdparty/DBoW2/lib:/opt/rvwo/Thirdparty/g2o/lib

# The library writes debug output to hard-coded author paths (src/Optimizer.cc fopen()s a log and
# crashes with fprintf(NULL) if the folder is missing; src/LocalMapping.cc imwrite()s keyframes).
RUN mkdir -p /home/wfram/r_viwo_ark_ws/src/R-VIWO-ARK /home/wfram/Datasets/rgbd_dataset_freiburg3_walking_xyz/TestKF \
      /home/wfram/Datasets/rgbd_dataset_freiburg3_walking_xyz/Test /home/wfram/R-VIWO-ARK/testImageShow && \
    ln -s /dev/null /home/wfram/r_viwo_ark_ws/src/R-VIWO-ARK/label_log.txt

CMD ["bash", "/opt/rvwo/docker/run_demo.sh"]
