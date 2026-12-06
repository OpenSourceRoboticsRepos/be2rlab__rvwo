// Headless copy of Examples/RGB-D/rgbd_tum_seg.cc for the replication demo.
// Differences: viewer disabled, frames processed as fast as possible,
// optional frame limit and output trajectory path.
// Usage: rgbd_tum_seg_headless vocab settings seq_dir association out_traj [max_frames]
#include <algorithm>
#include <chrono>
#include <fstream>
#include <iostream>
#include <sstream>
#include <opencv2/core/core.hpp>
#include <opencv2/imgcodecs.hpp>
#include <System.h>

using namespace std;

static void LoadImages(const string &f, vector<string> &rgb, vector<string> &seg,
                       vector<string> &dep, vector<double> &ts) {
  ifstream in(f.c_str());
  string s;
  while (getline(in, s)) {
    if (s.empty() || s[0] == '#') continue;
    stringstream ss(s);
    double t, t2;
    string a, b, c;
    ss >> t >> a >> b >> t2 >> c;
    ts.push_back(t); rgb.push_back(a); seg.push_back(b); dep.push_back(c);
  }
}

int main(int argc, char **argv) {
  if (argc < 6) {
    cerr << "Usage: rgbd_tum_seg_headless vocab settings seq_dir association out_traj [max_frames]" << endl;
    return 1;
  }
  vector<string> rgb, seg, dep;
  vector<double> ts;
  LoadImages(argv[4], rgb, seg, dep, ts);
  int n = rgb.size();
  if (argc > 6) n = min(n, atoi(argv[6]));
  if (n == 0) { cerr << "No images" << endl; return 1; }

  ORB_SLAM3::System SLAM(argv[1], argv[2], ORB_SLAM3::System::RGBD, false);
  float scale = SLAM.GetImageScale();
  vector<float> times(n);
  int lost = 0;
  cout << "Images in the sequence: " << n << endl;
  string dir(argv[3]);
  for (int i = 0; i < n; i++) {
    cv::Mat im = cv::imread(dir + "/" + rgb[i], cv::IMREAD_UNCHANGED);
    cv::Mat d = cv::imread(dir + "/" + dep[i], cv::IMREAD_UNCHANGED);
    cv::Mat sg = cv::imread(dir + "/" + seg[i], cv::IMREAD_UNCHANGED);
    if (im.empty() || d.empty() || sg.empty()) { cerr << "Failed to load frame " << i << endl; return 1; }
    if (scale != 1.f) {
      cv::Size sz(im.cols * scale, im.rows * scale);
      cv::resize(im, im, sz); cv::resize(d, d, sz); cv::resize(sg, sg, sz);
    }
    auto t1 = chrono::steady_clock::now();
    SLAM.TrackRGBDSemantic(im, d, sg, ts[i]);
    auto t2 = chrono::steady_clock::now();
    times[i] = chrono::duration_cast<chrono::duration<double>>(t2 - t1).count();
    int st = SLAM.GetTrackingState();
    if (st != 2) lost++;  // 2 == OK
    if (i % 100 == 0) cout << "[rvwo] frame " << i << "/" << n << " state " << st << endl;
  }
  SLAM.Shutdown();
  SLAM.SaveTrajectoryTUM(argv[5]);
  sort(times.begin(), times.end());
  double tot = 0;
  for (float t : times) tot += t;
  cout << "[rvwo] frames=" << n << " not_ok_frames=" << lost
       << " median_track_s=" << times[n / 2] << " mean_track_s=" << tot / n << endl;
  return 0;
}
