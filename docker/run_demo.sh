#!/bin/bash
# RVWO replication demo: TUM RGB-D fr3/walking_xyz (dynamic scene, people walking).
set -u
DATA=${DATA:-/data}
SEQ=$DATA/rgbd_dataset_freiburg3_walking_xyz
URL=https://cvg.cit.tum.de/rgbd/dataset/freiburg3/rgbd_dataset_freiburg3_walking_xyz.tgz
FRAMES=${DEMO_FRAMES:-0}
R=/opt/rvwo
mkdir -p "$DATA"
if [ ! -f "$SEQ/rgb.txt" ]; then
  echo "[demo] downloading $URL"
  wget -q -O "$DATA/walking_xyz.tgz" "$URL" && tar xzf "$DATA/walking_xyz.tgz" -C "$DATA" || { echo "[demo] RESULT: FAIL (download)"; exit 1; }
fi
echo "[demo] step 1: semantic prior masks (DeepLabV3-MobileNetV3, CPU)"
python3 $R/docker/make_masks.py "$SEQ" "$FRAMES" || { echo "[demo] RESULT: FAIL (masks)"; exit 1; }
OUT=$DATA/rvwo_out; mkdir -p "$OUT"
N=${FRAMES}; [ "$N" = "0" ] && N=100000
status=0
for mode in seg empty; do
  echo "[demo] step 2: RVWO RGB-D, semantic prior = $mode"
  start=$(date +%s)
  $R/build/rgbd_tum_seg_headless $R/Vocabulary/ORBvoc.txt $R/Examples/RGB-D/TUM3.yaml "$SEQ" \
     "$SEQ/assoc_$mode.txt" "$OUT/traj_$mode.txt" $N 2>&1 | grep -v "^\s*$" | grep -v "mpLocalMapper is not finished" | grep -E "\[rvwo\]|Fail|ERROR|rror|New Map|Saving"
  echo "[demo] $mode wall_s=$(( $(date +%s) - start ))"
  if [ -s "$OUT/traj_$mode.txt" ]; then
    res=$(python3 $R/docker/eval_ate.py "$SEQ/groundtruth.txt" "$OUT/traj_$mode.txt")
    echo "[demo] ATE $mode: $res"
    eval "ate_$mode=$(echo $res | sed 's/.*ate_rmse=\([0-9.]*\).*/\1/')"
  else
    echo "[demo] no trajectory for $mode"; status=1
  fi
done
echo "[demo] summary: ATE RMSE with semantic prior = ${ate_seg:-NA} m, without = ${ate_empty:-NA} m"
if [ $status -eq 0 ] && python3 -c "import sys; sys.exit(0 if float('${ate_seg:-99}') < 0.5 else 1)"; then
  echo "[demo] RESULT: PASS"
else
  echo "[demo] RESULT: FAIL"; exit 1
fi
