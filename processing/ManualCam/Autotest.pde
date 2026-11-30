// ============================================================
// Autotest：動作確認用。スケッチのフォルダに autotest.txt があるときだけ動く
//   決まった手順で歩く・構える・撮る・アルバムを開く を自動で行い、autotest/ にスクリーンショットを保存して終了する
//   （提出物には autotest.txt を含めない。ふだんの起動では何もしない）
// ============================================================

Autotest auto;

class Autotest {
  boolean on;
  int step = 0;
  float wait = 0;
  String shotName = null;
  int shotDelay = 0;

  boolean inspect = false;
  int ip = 0;
  // 点検：場所ごとにいくつかの地点から、8 方向を撮る
  float[][][] spots = {
    { {0, 900}, {-1600, -1700}, {1800, -1700}, {1800, 1400}, {-1500, 1400} },
    { {-60, 1700}, {200, 0}, {-200, -2300}, {220, 2300}, {-200, 600} }
  };

  Autotest() {
    on = new java.io.File(sketchPath("autotest.txt")).exists();
    if (on) inspect = join(loadStrings(sketchPath("autotest.txt")), "").contains("inspect");
    if (on) println("autotest: 開始");
  }

  // 1 つの手順：前の手順から sec 秒たったら do
  void step(float dt) {
    if (!on) return;
    wait -= 1 / 60.0;
    if (dev.state != 0 || shotName != null) return;
    if (shootNext) { dev.shutter(); shootNext = false; return; }
    if (wait > 0) return;
    if (inspect) { inspectStep(); return; }
    switch (step++) {
      case 0: next(2.5); break;
      case 1: snap("01_walk_meadow"); next(0.5); break;
      case 2: walker.yaw = -0.12; walker.pitch = 0.03; raiseTarget = true; next(2.0); break;
      case 3: snap("02_view_meadow"); next(0.5); break;
      // 羊にピント、絞り開放に近い F2・1/4000：手前の花と奥の森がぼける（EV14 ちょうど）
      case 4: cam.iF = 2; cam.iS = 0; cam.iI = 0; cam.focal = 85; cam.invFocus = 1 / 13.0; next(0.8); break;
      case 5: snap("03_view_f2"); shoot(); next(1.5); break;
      case 6: snap("04_review_f2"); next(0.5); break;
      // 手前の花にピント F2.8・1/2000
      case 7: walker.pitch = -0.25; cam.focal = 50; cam.invFocus = 1 / 1.3; cam.iF = 3; cam.iS = 1; next(0.8); break;
      case 8: shoot(); next(1.5); break;
      // ND64 で 1/2 秒：風車の羽根が流れる（三脚）
      case 9: walker.yaw = 0.17; walker.pitch = 0.3; cam.focal = 40; cam.iF = 9; cam.iS = 11; cam.nd = 2; cam.tripod = true; cam.invFocus = 1 / 35.0; next(0.8); break;
      case 10: snap("05_view_nd"); shoot(); next(2.5); break;
      case 11: snap("06_review_nd"); next(0.3); break;
      // 高感度：ISO 12800・F22・1/4000（明るさはちょうど、ノイズが出る）。ノイズ低減なし
      case 12: cam.nd = 0; cam.tripod = false; cam.iS = 0; cam.iI = 7; cam.iF = 11; cam.nr = 0; walker.yaw = -0.1; walker.pitch = 0.0; cam.focal = 50; cam.invFocus = 1 / 10.0; next(0.8); break;
      case 13: snap("07_view_iso"); shoot(); next(1.5); break;
      // 露出オーバー（＋2 段）
      case 14: cam.iI = 0; cam.iS = 6; cam.iF = 8; cam.nr = 1; next(0.8); break;
      case 15: shoot(); next(1.5); break;
      case 16: cam.peaking = true; cam.iS = 4; cam.iF = 2; cam.invFocus = 1 / 13.0; cam.focal = 85; next(0.8); break;
      case 17: snap("08_view_peaking"); cam.peaking = false; next(0.5); break;
      // 駅へ
      case 18: raiseTarget = false; next(1.0); break;
      case 19: switchField(1); next(2.5); break;
      case 20: snap("09_walk_station"); next(0.3); break;
      case 21: raiseTarget = true; next(2.0); break;
      // 通過する電車を 1/1000 で止める（F2.8・ISO800 で EV10 ちょうど）
      case 22: cam.iF = 3; cam.iS = 2; cam.iI = 3; cam.focal = 50; cam.invFocus = 1 / 15.0; walker.yaw = 0.1; walker.pitch = 0.0; next(0.8); break;
      case 23: worldTime = 32.4; snap("10_view_train"); shoot(); next(1.8); break;
      case 24: snap("11_review_train"); next(0.3); break;
      // 同じ電車を 1/30・三脚で（流れる）
      case 25: cam.iS = 7; cam.iI = 1; cam.iF = 8; cam.tripod = true; next(0.8); break;
      case 26: worldTime = 32.4 + 42; shoot(); next(2.0); break;
      case 27: snap("12_review_train_slow"); cam.tripod = false; next(0.3); break;
      // ベンチと自販機：F1.4 で背景をぼかす
      case 28: walker.yaw = -0.11; walker.pitch = -0.06; cam.iS = 3; cam.iI = 0; cam.iF = 0; cam.invFocus = 1 / 13.5; cam.focal = 85; next(1.0); break;
      case 29: snap("13_view_bench"); shoot(); next(1.8); break;
      // アルバム
      case 30: raiseTarget = false; raise = 0; mode = ALBUM; album.open(); next(1.5); break;
      case 31: snap("14_album"); album.holding = true; album.tiltX = 0.25; album.tiltY = -0.2; next(1.5); break;
      case 32: snap("15_album_pick"); next(0.5); break;
      case 33: saveShots(); next(0.5); break;
      default: println("autotest: 終了"); exit();
    }
  }

  boolean shootNext = false;
  void shoot() { shootNext = true; }   // 画面を保存したあとの次のフレームでシャッター

  void inspectStep() {
    int per = 8 * 2;   // 8 方向 × 上下 2
    int total = 0;
    for (float[][] sp : spots) total += sp.length * per;
    if (ip == 0) next(2);
    if (ip >= total) { println("autotest: 終了"); exit(); return; }
    int k = ip, fi = 0;
    while (k >= spots[fi].length * per) { k -= spots[fi].length * per; fi++; }
    if (fi != fieldIndex) {
      if (pendingField < 0) switchField(fi);
      wait = 0.5;
      return;
    }
    int si = k / per, d = k % per;
    float[] p = spots[fi][si];
    walker.pos.set(p[0], -field.groundAt(p[0], p[1]), p[1]);
    walker.yaw = TWO_PI * (d % 8) / 8;
    walker.pitch = d < 8 ? 0.05 : -0.35;
    walker.target = null;
    worldTime = fi == 1 ? 32.6 + (si % 2) * 1.5 : worldTime;
    snap("ins_" + fi + "_" + si + "_" + nf(d, 2));
    ip++;
    wait = 0.25;
  }

  void next(float sec) { wait = sec; }

  void snap(String name) { shotName = name; shotDelay = 0; }

  // draw の最後に呼ぶ：描き終わった画面を保存する
  void post() {
    if (!on || shotName == null) return;
    if (shotDelay-- > 0) return;
    saveFrame(sketchPath("autotest/" + shotName + ".png"));
    println("autotest: " + shotName);
    shotName = null;
  }

  void saveShots() {
    for (int i = 0; i < dev.shots.size(); i++) {
      Shot s = dev.shots.get(i);
      s.img.save(sketchPath("autotest/photo_" + nf(i + 1, 2) + "_" + s.fLabel() + "_" + s.ssLabel.replace("/", "-").replace("\"", "s") + "_ISO" + s.iso + ".png"));
    }
  }
}
