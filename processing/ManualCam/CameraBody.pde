// ============================================================
// CameraBody：カメラの設定と、手に持つカメラの 3D の形
//   露出の 3 要素：F値（絞り）・シャッタースピード・ISO感度
//     露出の量 ∝ (シャッターの秒数 × ISO/100) ／ F²
//     EV（露出値）＝ log2(F² ／ 秒数) − log2(ISO/100)。場所の明るさ（EV）と一致すると「ちょうどよい」
//   焦点距離 f（mm）で視野角が決まる：縦の視野角 ＝ 2·atan(12 ／ f)（35mm フルサイズ 36×24mm の縦 24mm）
// ============================================================

class CameraBody {
  final float[] F = {1.4, 1.8, 2, 2.8, 3.5, 4, 5.6, 6.3, 8, 11, 16, 22};
  final float[] SS = {1/4000.0, 1/2000.0, 1/1000.0, 1/500.0, 1/250.0, 1/125.0, 1/60.0, 1/30.0, 1/15.0, 1/8.0, 1/4.0, 1/2.0, 1};
  final String[] SSL = {"1/4000", "1/2000", "1/1000", "1/500", "1/250", "1/125", "1/60", "1/30", "1/15", "1/8", "1/4", "1/2", "1\""};
  final int[] ISO = {100, 200, 400, 800, 1600, 3200, 6400, 12800};
  final String[] NRL = {"切", "弱", "強"};
  final int[] ND = {0, 3, 6};                 // ND フィルター（光を 1/8、1/64 にする＝3 段、6 段暗く）
  final String[] NDL = {"ND なし", "ND8", "ND64"};
  final String[] ITEMS = {"F値", "シャッター", "ISO", "ノイズ低減", "ND"};

  int iF = 8, iS = 4, iI = 0, nr = 1, nd = 0;
  int sel = 0;                  // ↑↓ で選ぶ項目
  float focal = 50;             // 焦点距離 mm
  float invFocus = 1 / 5.0;     // ピントの距離の逆数（1/m）。0 = 無限遠
  boolean tripod = false, peaking = false;

  void applyDefaults(Field f) {
    iF = f.defaults[0];
    iS = f.defaults[1];
    iI = f.defaults[2];
    nd = 0;
    invFocus = 1 / 6.0;
    focal = 50;
  }

  float fnum() { return F[iF]; }
  float shutter() { return SS[iS]; }
  int iso() { return ISO[iI]; }
  float focusM() { return invFocus < 0.002 ? 9999 : 1 / invFocus; }

  float evSet() {
    return log2(sq(fnum()) / shutter()) - log2(iso() / 100.0) + ND[nd];
  }

  // 正しい露出に対して何倍の光が入るか（1 = ちょうど）
  float gain(Field f) {
    return pow(2, f.ev - evSet());
  }

  float fovY() {
    return degrees(2 * atan(12 / focal));
  }

  float log2(float v) { return log(v) / log(2); }

  void zoom(float c) {
    focal = constrain(focal * pow(1.08, -c), 24, 135);
  }

  void focusStep(float c) {
    // ホイール 1 目盛りで 0.03 ディオプター（近いほど細かく動く）
    invFocus = constrain(invFocus - c * 0.03, 0, 2);
  }

  void keyPressed() {
    if (keyCode == UP) sel = (sel + ITEMS.length - 1) % ITEMS.length;
    if (keyCode == DOWN) sel = (sel + 1) % ITEMS.length;
    if (keyCode == LEFT) change(-1);
    if (keyCode == RIGHT) change(1);
    char k = Character.toLowerCase(key);
    if (k == 'f') dev.autoFocus();
    if (k == 't') tripod = !tripod;
    if (k == 'p') peaking = !peaking;
    if (k == 'q') zoom(1);
    if (k == 'e') zoom(-1);
  }

  void change(int d) {
    if (sel == 0) iF = constrain(iF + d, 0, F.length - 1);
    if (sel == 1) iS = constrain(iS + d, 0, SS.length - 1);
    if (sel == 2) iI = constrain(iI + d, 0, ISO.length - 1);
    if (sel == 3) nr = constrain(nr + d, 0, 2);
    if (sel == 4) nd = constrain(nd + d, 0, 2);
  }

  String fLabel() { return "F" + (fnum() == (int) fnum() ? str((int) fnum()) : nf(fnum(), 0, 1)); }
  String ssLabel() { return SSL[iS]; }
  String isoLabel() { return "ISO " + iso(); }
  String focusLabel() { return invFocus < 0.002 ? "∞" : (focusM() >= 10 ? nf(focusM(), 0, 0) + "m" : nf(focusM(), 0, 1) + "m"); }

  // ---- 手に持つカメラ（背面が見える）を、視点の前に描く ----
  //   raise：0 = 右下に下ろしている、1 = 目の前に構えた
  void drawInHand(PGraphics g, Walker w, float raise) {
    float e = raise * raise * (3 - 2 * raise);
    PVector eye = w.eye(), f = w.forward(), r = w.right();
    PVector u = f.cross(r).normalize();                     // 画面の上向き
    float tilt = 0.42 * (1 - e) + 0.05 * sin(w.bob) * (1 - e);
    PVector uu = PVector.add(PVector.mult(u, cos(tilt)), PVector.mult(f, sin(tilt)));  // 少し上面が見えるように傾ける
    PVector ff = PVector.sub(PVector.mult(f, cos(tilt)), PVector.mult(u, sin(tilt)));
    PVector c = PVector.add(eye, PVector.mult(f, lerp(30, 9, e)));
    c.add(PVector.mult(r, lerp(11.5, 0, e) + sin(w.bob * 0.5) * 0.4 * (1 - e)));
    c.add(PVector.mult(u, lerp(-6.8, 0, e) + abs(cos(w.bob * 0.5)) * 0.4 * (1 - e)));

    PImage back = tex("c_cam_back"), top = tex("c_cam_top");
    float bw = 15, bh = bw * back.height / back.width;
    float tw = bw, td = tw * top.height / top.width;

    g.hint(DISABLE_DEPTH_TEST);
    g.noStroke();
    g.fill(255);
    g.specular(70);
    g.shininess(12);
    g.emissive(0);
    // 上面（奥に伸びる。画像の下＝レンズ側を前へ）
    PVector tc = PVector.add(c, PVector.mult(uu, bh * 0.36)).add(PVector.mult(ff, td / 2 - 0.5));
    quadAt(g, top, tc, PVector.mult(r, tw / 2), PVector.mult(ff, td / 2), PVector.mult(uu, 1), 0, 0, 1, 1, true);
    // 背面
    quadAt(g, back, c, PVector.mult(r, bw / 2), PVector.mult(uu, bh / 2), PVector.mult(ff, -1), 0, 0, 1, 1, false);
    // 背面液晶：最後に撮った写真（自分で光る画面なので emissive）
    PImage lcd = dev.lastPhoto();
    if (lcd != null) {
      float lx0 = 0.095, ly0 = 0.38, lx1 = 0.585, ly1 = 0.91;
      float lw = (lx1 - lx0) * bw, lh = (ly1 - ly0) * bh;
      float pw = min(lw, lh * 1.5), ph = pw / 1.5;
      PVector lc = PVector.add(c, PVector.mult(r, ((lx0 + lx1) / 2 - 0.5) * bw)).add(PVector.mult(uu, (0.5 - (ly0 + ly1) / 2) * bh)).sub(PVector.mult(ff, 0.05));
      g.fill(30);
      g.specular(120);
      g.shininess(40);
      g.emissive(225);
      quadAt(g, lcd, lc, PVector.mult(r, pw / 2), PVector.mult(uu, ph / 2), PVector.mult(ff, -1), 0, 0, 1, 1, false);
      g.emissive(0);
    }
    g.hint(ENABLE_DEPTH_TEST);
  }

  // 中心 c、右向きの半分 hr、上向きの半分 hu の四角形に画像を貼る
  void quadAt(PGraphics g, PImage img, PVector c, PVector hr, PVector hu, PVector n, float u0, float v0, float u1, float v1, boolean topFace) {
    g.beginShape(QUADS);
    g.texture(img);
    g.normal(n.x, n.y, n.z);
    PVector a = PVector.sub(c, hr).add(hu), b = PVector.add(c, hr).add(hu), cc = PVector.add(c, hr).sub(hu), d = PVector.sub(c, hr).sub(hu);
    if (topFace) {   // 上面：hu は奥向き。画像の上（v0）を手前に
      a = PVector.sub(c, hr).sub(hu); b = PVector.add(c, hr).sub(hu); cc = PVector.add(c, hr).add(hu); d = PVector.sub(c, hr).add(hu);
    }
    g.vertex(a.x, a.y, a.z, u0, v0);
    g.vertex(b.x, b.y, b.z, u1, v0);
    g.vertex(cc.x, cc.y, cc.z, u1, v1);
    g.vertex(d.x, d.y, d.z, u0, v1);
    g.endShape();
  }
}
