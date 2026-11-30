// ============================================================
// Develop：撮った画像を「現像」する（写真のテクスチャ画像を作る）
//   ① シーンを別画面（PGraphics）に描く。シャッターが開いている間に動く物は、何時刻か描いて平均（動きのブレ）
//   ② 深度画像：同じカメラで「カメラからの距離」を色にして描く（シェーダー depth.glsl。Z バッファで手前が残る＝第7回）
//   ③ ピントのぼけ（被写界深度）：ガウシアン（3×3 の畳み込み）→ 半分に縮小 をくり返した段階画像を作り、
//      画素ごとに「ピントの距離とのずれ」で決まるぼけの大きさ（錯乱円）に合う段階を選んで混ぜる
//   ④ 手ブレ：シャッターが遅いとき（1/焦点距離 秒より遅い）、一方向の平滑化
//   ⑤ 露出：明るさのずれ（gain）を掛けて、トーンカーブ（第5回C）で白とびの肩を丸める
//   ⑥ ISO のノイズ → ノイズ低減（ガウシアン／メディアン）
//   ⑦ 鮮鋭化（仕上げ）
//   できた画像は背面液晶とアルバムのプリントに texture() で貼る
// ============================================================

class Develop {
  final int LW = 960, LH = 640;       // ファインダー（ライブビュー）の解像度
  final int PW = 1500, PH = 1000;     // 写真の解像度
  PGraphics liveG, liveDepthG, photoG, photoDepthG;
  PShader depthShader;
  PImage liveImg;
  int[] liveOut;
  float[] liveInv;                    // 画素ごとの距離の逆数（1/m）
  float[] hist = new float[64];
  float meter = 0;                    // 露出計（段）。＋は明るすぎ
  float[] peak;
  int state = 0;                      // 0 待機、1 シャッター（暗転）、2 現像
  Shot pending;
  float reviewT = 0;
  ArrayList<Shot> shots = new ArrayList<Shot>();
  int noiseSeed = 1;

  Develop() {
    depthShader = loadShader("depth.frag", "depth.vert");
    liveG = makeG(LW, LH, true);
    liveDepthG = makeG(LW, LH, false);
    photoG = makeG(PW, PH, true);
    photoDepthG = makeG(PW, PH, false);
    liveImg = createImage(LW, LH, RGB);
    liveOut = new int[LW * LH];
    liveInv = new float[LW * LH];
    peak = new float[LW * LH];
  }

  PGraphics makeG(int w, int h, boolean isColor) {
    PGraphics pg = createGraphics(w, h, P3D);
    if (isColor) pg.smooth(4); else pg.noSmooth();     // 深度は混ぜると値が壊れるので、縁をなめらかにしない
    pg.beginDraw();
    pg.textureMode(NORMAL);
    pg.textureWrap(REPEAT);
    if (!isColor) pg.shader(depthShader);
    pg.endDraw();
    return pg;
  }

  PImage lastPhoto() { return shots.isEmpty() ? null : shots.get(shots.size() - 1).img; }

  // ---------- ① ② 描く ----------
  void renderScene(PGraphics pg, float t) {
    pg.beginDraw();
    pg.textureMode(NORMAL);
    pg.textureWrap(REPEAT);
    walker.applyCamera(pg, cam.fovY(), (float) pg.width / pg.height);
    field.render(pg, t, walker.eye());
    pg.endDraw();
  }

  void renderDepth(PGraphics pg, float t) {
    pg.beginDraw();
    pg.textureMode(NORMAL);
    pg.textureWrap(REPEAT);
    pg.shader(depthShader);
    walker.applyCamera(pg, cam.fovY(), (float) pg.width / pg.height);
    field.renderDepth(pg, t, walker.eye());
    pg.endDraw();
  }

  // 深度画像の色 → 距離の逆数（1/m）。シェーダーで R に上位、G に下位の 8 ビットを入れてある（0〜4 /m）
  void decodeDepth(int[] px, float[] inv) {
    for (int i = 0; i < px.length; i++) {
      int c = px[i];
      inv[i] = (((c >> 16) & 0xFF) + ((c >> 8) & 0xFF) / 255.0) / 255.0 * 4;
    }
  }

  // ---------- ライブビュー（毎フレーム） ----------
  void renderLive() {
    renderScene(liveG, worldTime);
    renderDepth(liveDepthG, worldTime);
    liveG.loadPixels();
    liveDepthG.loadPixels();
    decodeDepth(liveDepthG.pixels, liveInv);
    meter = measure(liveG.pixels, LW, LH);
    int[] img = depthOfField(liveG.pixels, liveInv, LW, LH);
    applyTone(img, cam.gain(field));
    addNoise(img, LW, LH, cam.iso(), frameCount);
    if (cam.nr > 0) img = noiseReduce(img, LW, LH, cam.nr);
    if (cam.peaking) peaking(img);
    histogram(img);
    liveImg.loadPixels();
    arrayCopy(img, liveImg.pixels);
    liveImg.updatePixels();
  }

  // AF：枠の中の (nx, ny) の付近で、いちばん手前（近い）ものに合わせる
  void autoFocusAt(float nx, float ny) {
    int cx = (int) (nx * LW), cy = (int) (ny * LH);
    float best = 0;
    for (int y = max(0, cy - 14); y <= min(LH - 1, cy + 14); y += 2)
      for (int x = max(0, cx - 20); x <= min(LW - 1, cx + 20); x += 2) best = max(best, liveInv[y * LW + x]);
    cam.invFocus = best;
    audio.beep();
  }

  void autoFocus() { autoFocusAt(0.5, 0.5); }

  // 錯乱円の半径（画素）：c ＝ f² ／ (N) × |1/距離 − 1/ピントの距離|（薄いレンズの式、距離が焦点距離より十分大きいとき）
  float cocPerDiopter(int w) {
    float f = cam.focal;
    return f * f / cam.fnum() * 1e-3 / 36.0 * w / 2;
  }

  // ---------- ③ ピントのぼけ ----------
  int[] depthOfField(int[] src, float[] inv, int w, int h) {
    final int L = 6;
    int[][] lv = new int[L + 1][];
    int[] ws = new int[L + 1], hs = new int[L + 1];
    lv[0] = src;
    ws[0] = w; hs[0] = h;
    for (int k = 1; k <= L; k++) {
      int[] g = new int[ws[k - 1] * hs[k - 1]];
      convolve(lv[k - 1], g, ws[k - 1], hs[k - 1], K_GAUSS, 0);    // 3×3 ガウシアン
      lv[k] = half(g, ws[k - 1], hs[k - 1]);                       // 半分に縮小（ぼけの大きさが 2 倍の段階）
      ws[k] = max(1, ws[k - 1] / 2);
      hs[k] = max(1, hs[k - 1] / 2);
    }
    float K = cocPerDiopter(w);
    float invF = cam.invFocus;
    int[] out = new int[w * h];
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        int i = y * w + x;
        float r = K * abs(inv[i] - invF);                      // ぼけの半径（画素）
        float l = constrain(log(1 + r * 0.7) / log(2), 0, L - 0.001);
        if (l < 0.15) { out[i] = src[i]; continue; }
        int l0 = (int) l;
        float tt = l - l0;
        int c0 = l0 == 0 ? src[i] : sample(lv[l0], ws[l0], hs[l0], x, y, l0);
        int c1 = sample(lv[l0 + 1], ws[l0 + 1], hs[l0 + 1], x, y, l0 + 1);
        out[i] = mixRGB(c0, c1, tt);
      }
    }
    return out;
  }

  // 段階 k の画像を、元の解像度の (x, y) の位置で読み取る（周りの 4 画素から補間）
  int sample(int[] a, int w, int h, int x, int y, int k) {
    float s = 1 << k;
    float fx = constrain((x + 0.5) / s - 0.5, 0, w - 1.001), fy = constrain((y + 0.5) / s - 0.5, 0, h - 1.001);
    int x0 = (int) fx, y0 = (int) fy;
    int x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1);
    float tx = fx - x0, ty = fy - y0;
    int top = mixRGB(a[y0 * w + x0], a[y0 * w + x1], tx);
    int bot = mixRGB(a[y1 * w + x0], a[y1 * w + x1], tx);
    return mixRGB(top, bot, ty);
  }

  // 2 色を t の割合で混ぜる（整数で計算して速くする）
  int mixRGB(int a, int b, float t) {
    int w = (int) (t * 256), iw = 256 - w;
    int r = (((a >> 16) & 0xFF) * iw + ((b >> 16) & 0xFF) * w) >> 8;
    int g = (((a >> 8) & 0xFF) * iw + ((b >> 8) & 0xFF) * w) >> 8;
    int bl = ((a & 0xFF) * iw + (b & 0xFF) * w) >> 8;
    return 0xFF000000 | (r << 16) | (g << 8) | bl;
  }

  // ---------- ④ 手ブレ ----------
  int[] handShake(int[] src, int w, int h, Shot s) {
    float limit = 1 / s.focal;                  // 手持ちで止まるシャッタースピードの目安：1/焦点距離 秒
    if (s.tripod || s.shutter <= limit) return src;
    float len = constrain((s.shutter / limit - 1) * 0.0045 * w, 1, 70);
    int[][] dirs = { {1, 0}, {1, 1}, {0, 1}, {1, -1} };
    int dx = dirs[s.shakeDir % 4][0], dy = dirs[s.shakeDir % 4][1];
    int[] cur = src;
    for (int step = 1; step <= len; step *= 2) {
      int[] nxt = new int[w * h];
      convolveLine(cur, nxt, w, h, dx, dy, step);
      cur = nxt;
    }
    return cur;
  }

  // ---------- ⑤ 露出とトーンカーブ ----------
  //   画素の値 0〜255 → 光の量（ガンマ 2.2 を外す）→ gain 倍 → 肩を丸める → ガンマを戻す。
  //   入力の値ごとに結果が決まるので、256 個の表（トーンカーブ）にしてから全画素に当てる
  int[] lut = new int[256];
  void buildLut(float gain) {
    for (int i = 0; i < 256; i++) {
      float lin = pow(i / 255.0, 2.2) * gain;
      float t = lin < 0.7 ? lin : 0.7 + 0.3 * (1 - exp(-(lin - 0.7) / 0.3));
      lut[i] = (int) constrain(pow(t, 1 / 2.2) * 255 + 0.5, 0, 255);
    }
  }

  void applyTone(int[] px, float gain) {
    buildLut(gain);
    for (int i = 0; i < px.length; i++) {
      int c = px[i];
      px[i] = 0xFF000000 | (lut[(c >> 16) & 0xFF] << 16) | (lut[(c >> 8) & 0xFF] << 8) | lut[c & 0xFF];
    }
  }

  // ---------- ⑥ ノイズとノイズ低減 ----------
  void addNoise(int[] px, int w, int h, int iso, int seed) {
    float sigma = 1.6 * sqrt(iso / 100.0);
    if (sigma < 1.7) return;
    int s = seed * 7919 + 17;
    for (int i = 0; i < px.length; i++) {
      int c = px[i];
      float lum = luma(c) / 255.0;
      float k = sigma * (1.25 - 0.8 * lum);          // 暗い所ほど目立つ
      s = s * 1103515245 + 12345;
      float n = ((s >> 8) & 0xFFFF) / 65535.0 + (((s >> 3) & 0xFF) / 255.0) - 1;   // だいたい −1〜1
      s = s * 1103515245 + 12345;
      float cr = (((s >> 8) & 0xFF) / 255.0 - 0.5) * 0.7;   // 色のノイズ
      float cb = (((s >> 16) & 0xFF) / 255.0 - 0.5) * 0.7;
      int r = (int) constrain(((c >> 16) & 0xFF) + k * (n + cr) * 1.6, 0, 255);
      int g = (int) constrain(((c >> 8) & 0xFF) + k * n * 1.6, 0, 255);
      int b = (int) constrain((c & 0xFF) + k * (n + cb) * 1.6, 0, 255);
      px[i] = 0xFF000000 | (r << 16) | (g << 8) | b;
    }
  }

  int[] noiseReduce(int[] px, int w, int h, int level) {
    int[] out = new int[px.length];
    if (level >= 2) {
      median3(px, out, w, h);
      int[] o2 = new int[px.length];
      convolve(out, o2, w, h, K_GAUSS, 0);
      return o2;
    }
    convolve(px, out, w, h, K_GAUSS, 0);
    return out;
  }

  // ---------- ピーキング（ピントが合った輪郭を赤く） ----------
  void peaking(int[] px) {
    laplacianLuma(liveG.pixels, peak, LW, LH);
    float K = cocPerDiopter(LW);
    for (int i = 0; i < px.length; i++)
      if (peak[i] > 38 && K * abs(liveInv[i] - cam.invFocus) < 0.8) px[i] = 0xFFFF3030;
  }

  // ---------- ヒストグラムと露出計 ----------
  void histogram(int[] px) {
    java.util.Arrays.fill(hist, 0);
    for (int i = 0; i < px.length; i += 3) hist[min(63, (int) (luma(px[i]) / 4))]++;
    float m = 1;
    for (float v : hist) m = max(m, v);
    for (int i = 0; i < 64; i++) hist[i] /= m;
  }

  // 中央を重くした平均の明るさ（光の量）と、18% グレーとの比 → 何段ずれているか
  float measure(int[] px, int w, int h) {
    float sum = 0, wsum = 0;
    for (int y = 0; y < h; y += 4)
      for (int x = 0; x < w; x += 4) {
        float dx = (x - w / 2.0) / w, dy = (y - h / 2.0) / h;
        float wt = 1.0 / (1 + 12 * (dx * dx + dy * dy));
        sum += pow(luma(px[y * w + x]) / 255.0, 2.2) * wt;
        wsum += wt;
      }
    float avg = max(sum / wsum, 1e-4);
    return log(avg * cam.gain(field) / 0.18) / log(2);
  }

  // ---------- シャッター ----------
  void shutter() {
    if (state != 0) return;
    pending = new Shot();
    pending.t0 = worldTime;
    pending.fnum = cam.fnum();
    pending.shutter = cam.shutter();
    pending.ssLabel = cam.ssLabel();
    pending.iso = cam.iso();
    pending.focal = cam.focal;
    pending.invFocus = cam.invFocus;
    pending.nr = cam.nr;
    pending.nd = cam.nd;
    pending.tripod = cam.tripod;
    pending.gain = cam.gain(field);
    pending.place = field.title;
    pending.shakeDir = (int) random(6);
    pending.pos = walker.pos.copy();
    pending.yaw = walker.yaw;
    pending.pitch = walker.pitch;
    state = 1;
    audio.shutter(cam.shutter());
  }

  void tick() {
    if (reviewT > 0) reviewT -= 1 / max(frameRate, 1);
    if (state == 1) { state = 2; stage = 0; k = 0; }      // 1 フレーム暗転を見せてから現像
    else if (state == 2) {
      // 現像は重いので、1 フレームに 1 段階ずつ進める（1 フレームが長すぎると止まってしまう）
      if (captureStep(pending)) {
        shots.add(pending);
        album.added(pending);
        pending = null;
        state = 0;
        reviewT = 1.6;
      }
    }
  }

  // 現像の段階：0..n-1 動きのブレ用の描画、n 深度、n+1 ピント、n+2 手ブレ・露出・周辺減光・ノイズ、n+3 ノイズ低減、n+4 鮮鋭化
  int stage = 0, k = 0, nSamples = 1;
  long[] acc;
  int[] cimg;
  float[] cinv;

  float progress() { return state == 2 ? constrain((float) stage / (nSamples + 5), 0, 1) : 0; }

  // 撮った瞬間のカメラの位置・向き・焦点距離に一時的に戻して描く（現像中に動いても写真は変わらない）
  PVector svPos;
  float svYaw, svPitch, svFocal;
  void useShotCamera(Shot s) {
    svPos = walker.pos.copy(); svYaw = walker.yaw; svPitch = walker.pitch; svFocal = cam.focal;
    walker.pos.set(s.pos); walker.yaw = s.yaw; walker.pitch = s.pitch; cam.focal = s.focal;
  }
  void restoreCamera() {
    walker.pos.set(svPos); walker.yaw = svYaw; walker.pitch = svPitch; cam.focal = svFocal;
  }

  boolean captureStep(Shot s) {
    int N = PW * PH;
    if (stage == 0 && k == 0) {
      nSamples = field.hasMovers() ? constrain(round(s.shutter * 200), 1, 12) : 1;
      acc = new long[N * 3];
    }
    if (stage < nSamples) {
      // ① シャッターが開いている間の 1 時刻を描いて足す
      float t = s.t0 + s.shutter * (nSamples == 1 ? 0.5 : (float) stage / (nSamples - 1));
      useShotCamera(s);
      renderScene(photoG, t);
      restoreCamera();
      photoG.loadPixels();
      int[] p = photoG.pixels;
      for (int i = 0; i < N; i++) {
        int c = p[i];
        acc[i * 3] += (c >> 16) & 0xFF;
        acc[i * 3 + 1] += (c >> 8) & 0xFF;
        acc[i * 3 + 2] += c & 0xFF;
      }
      stage++;
      return false;
    }
    int st = stage - nSamples;
    if (st == 0) {
      cimg = new int[N];
      int n = nSamples;
      for (int i = 0; i < N; i++)
        cimg[i] = 0xFF000000 | ((int) (acc[i * 3] / n) << 16) | ((int) (acc[i * 3 + 1] / n) << 8) | (int) (acc[i * 3 + 2] / n);
      acc = null;
      // ② 深度
      useShotCamera(s);
      renderDepth(photoDepthG, s.t0 + s.shutter / 2);
      restoreCamera();
      photoDepthG.loadPixels();
      cinv = new float[N];
      decodeDepth(photoDepthG.pixels, cinv);
    } else if (st == 1) {
      // ③ ピントのぼけ（撮影したときのピント・F値・焦点距離で）
      float saveF = cam.invFocus;
      cam.invFocus = s.invFocus;
      cimg = depthOfFieldWith(cimg, cinv, s);
      cam.invFocus = saveF;
      cinv = null;
    } else if (st == 2) {
      cimg = handShake(cimg, PW, PH, s);                  // ④
      applyTone(cimg, s.gain);                            // ⑤
      vignette(cimg, PW, PH, s.fnum);
      addNoise(cimg, PW, PH, s.iso, (int) (s.t0 * 1000)); // ⑥
    } else if (st == 3) {
      if (s.nr > 0) cimg = noiseReduce(cimg, PW, PH, s.nr);
    } else {
      int[] sh = new int[N];
      convolve(cimg, sh, PW, PH, K_SHARPEN, 0);           // ⑦
      s.img = createImage(PW, PH, RGB);
      s.img.loadPixels();
      arrayCopy(sh, s.img.pixels);
      s.img.updatePixels();
      cimg = null;
      return true;
    }
    stage++;
    return false;
  }

  // 撮影したときの F値・焦点距離で被写界深度を計算する
  int[] depthOfFieldWith(int[] img, float[] inv, Shot s) {
    float saveFocal = cam.focal;
    int saveIF = cam.iF;
    cam.focal = s.focal;
    for (int i = 0; i < cam.F.length; i++) if (cam.F[i] == s.fnum) cam.iF = i;
    int[] out = depthOfField(img, inv, PW, PH);
    cam.focal = saveFocal;
    cam.iF = saveIF;
    return out;
  }

  // 周辺減光：絞りを開けるほど四隅が暗くなる（レンズの性質）
  void vignette(int[] px, int w, int h, float fnum) {
    float v = constrain(0.45 / fnum, 0.02, 0.32);
    for (int y = 0; y < h; y++)
      for (int x = 0; x < w; x++) {
        float dx = (x - w / 2.0) / (w / 2.0), dy = (y - h / 2.0) / (h / 2.0);
        float k = 1 - v * (dx * dx + dy * dy) * 0.6;
        int i = y * w + x, c = px[i];
        px[i] = 0xFF000000 | ((int) (((c >> 16) & 0xFF) * k) << 16) | ((int) (((c >> 8) & 0xFF) * k) << 8) | (int) ((c & 0xFF) * k);
      }
  }
}

// 1 枚の写真と撮影データ
class Shot {
  PImage img;
  float t0, fnum, shutter, focal, invFocus, gain;
  String ssLabel, place;
  int iso, nr, shakeDir, nd;
  boolean tripod;
  PVector pos;
  float yaw, pitch;
  // アルバムの机の上の置き場所
  float ax, az, ang;

  String fLabel() { return "F" + (fnum == (int) fnum ? str((int) fnum) : nf(fnum, 0, 1)); }
  String info() {
    return fLabel() + "   " + ssLabel + "   ISO " + iso + "   " + round(focal) + "mm   " +
      (invFocus < 0.002 ? "∞" : nf(1 / invFocus, 0, 1) + "m") + (nd > 0 ? "   ND" + (nd == 1 ? "8" : "64") : "") + (tripod ? "   三脚" : "");
  }
  float evOff() { return log(gain) / log(2); }
}
