// ============================================================
// Viewfinder：構えたときの画面（ミラーレスの電子ビューファインダー風）
//   中央：ライブビュー（露出・ピントのぼけ・ノイズまで反映、3:2）。ドラッグで向きを変え、クリックした所にピント
//   下：F値・シャッタースピード・ISO・ND・ノイズ低減のダイヤルと露出計
//   左：ピントとズームのものさし、三脚・ピーキング・グリッド
//   右：下ろす・シャッター・アルバム
// ============================================================

class Viewfinder {
  UiLayer ui = new UiLayer();
  Strip sF, sS, sI, sND, sNR;
  Ruler rFocus, rZoom;
  Button bShutter, bLower, bAlbum, bTripod, bPeak, bGrid;
  boolean grid = true;
  float afX = 0.5, afY = 0.5;      // ピントを合わせた位置（枠の中の割合）
  float afFlash = 0;
  float[] fr;

  void build() {
    sF = new Strip("F値", new IntProp() {
      public int get() { return cam.iF; } public void set(int v) { cam.iF = v; }
      public int count() { return cam.F.length; } public String label(int i) { return fmtF(cam.F[i]); } });
    sS = new Strip("シャッター", new IntProp() {
      public int get() { return cam.iS; } public void set(int v) { cam.iS = v; }
      public int count() { return cam.SS.length; } public String label(int i) { return cam.SSL[i]; } });
    sI = new Strip("ISO", new IntProp() {
      public int get() { return cam.iI; } public void set(int v) { cam.iI = v; }
      public int count() { return cam.ISO.length; } public String label(int i) { return str(cam.ISO[i]); } });
    sND = new Strip("ND", new IntProp() {
      public int get() { return cam.nd; } public void set(int v) { cam.nd = v; }
      public int count() { return 3; } public String label(int i) { return new String[] {"なし", "8", "64"}[i]; } });
    sNR = new Strip("ノイズ低減", new IntProp() {
      public int get() { return cam.nr; } public void set(int v) { cam.nr = v; }
      public int count() { return 3; } public String label(int i) { return cam.NRL[i]; } });
    rFocus = new Ruler("ピント", new FloatProp() {
      public float get() { return pow(cam.invFocus / 2, 1 / 1.6); } public void set(float v) { cam.invFocus = 2 * pow(v, 1.6); } },
      new String[] {"∞", "10m", "3m", "1m", "0.5m"}, new float[] {0, 0.153, 0.326, 0.648, 1}) {
      String current() { return cam.focusLabel(); } };
    float lz = log(135 / 24.0);
    rZoom = new Ruler("ズーム", new FloatProp() {
      public float get() { return 1 - log(cam.focal / 24) / log(135 / 24.0); } public void set(float v) { cam.focal = 24 * pow(135 / 24.0, 1 - v); } },
      new String[] {"135", "85", "50", "35", "24"}, new float[] {0, 1 - log(85 / 24.0) / lz, 1 - log(50 / 24.0) / lz, 1 - log(35 / 24.0) / lz, 1}) {
      String current() { return round(cam.focal) + "mm"; } };
    bShutter = new Button(null, null, new Action() { public void run() { dev.shutter(); } });
    bShutter.round = true;
    bLower = new Button("down", null, new Action() { public void run() { raiseTarget = false; } });
    bLower.round = true;
    bAlbum = new Button("album", null, new Action() { public void run() { openAlbum(); } });
    bTripod = new Button("tripod", "三脚", new Action() { public void run() { cam.tripod = !cam.tripod; } });
    bPeak = new Button("peak", "ピーキング", new Action() { public void run() { cam.peaking = !cam.peaking; } });
    bGrid = new Button("grid", "グリッド", new Action() { public void run() { grid = !grid; } });
    Widget[] all = {sF, sS, sI, sND, sNR, rFocus, rZoom, bShutter, bLower, bAlbum, bTripod, bPeak, bGrid};
    for (Widget wd : all) ui.list.add(wd);
  }

  String fmtF(float f) { return f == (int) f ? str((int) f) : nf(f, 0, 1); }

  // 画面の中の写真の枠（3:2）。左右に操作部品の場所を残す
  float[] frameRect() {
    float s = hud.u();
    float h = height * 0.80, w = h * 1.5;
    float side = 230 * s;
    if (w > width - 2 * side) { w = width - 2 * side; h = w / 1.5; }
    return new float[] {(width - w) / 2, height * 0.035, w, h};
  }

  float meterX, meterY, meterW, meterH;

  void layout() {
    float s = hud.u();
    fr = frameRect();
    float x0 = fr[0], y0 = fr[1], fw = fr[2], fh = fr[3];
    // 下の帯
    float by = y0 + fh + 16 * s, bh = min(height - by - 18 * s, 96 * s);
    float gap = fw * 0.012;
    float wBig = fw * 0.2, wMeter = fw * 0.13, wSmall = (fw - 3 * wBig - wMeter - 5 * gap) / 2;
    float x = x0;
    sF.place(x, by, wBig, bh); x += wBig + gap;
    sS.place(x, by, wBig, bh); x += wBig + gap;
    sI.place(x, by, wBig, bh); x += wBig + gap;
    meterX = x; meterY = by; meterW = wMeter; meterH = bh; x += wMeter + gap;
    sND.place(x, by, wSmall, bh); x += wSmall + gap;
    sNR.place(x, by, wSmall, bh);
    // 左：ものさしと切り替え
    float rw = 76 * s, rh = fh * 0.62;
    float lx = x0 - 2 * rw - 34 * s;
    rZoom.place(lx, y0 + fh - rh, rw, rh);
    rFocus.place(lx + rw + 14 * s, y0 + fh - rh, rw, rh);
    float tb = 74 * s;
    bTripod.place(lx, y0, tb, tb);
    bPeak.place(lx + tb + 12 * s, y0, tb, tb);
    bGrid.place(lx, y0 + tb + 12 * s, tb, tb);
    bTripod.on = cam.tripod;
    bPeak.on = cam.peaking;
    bGrid.on = grid;
    // 右：下ろす・シャッター・アルバム
    float rx = x0 + fw, rm = width - rx, cx = rx + rm / 2;
    float sb = min(132 * s, rm * 0.62);
    bShutter.place(cx - sb / 2, y0 + fh / 2 - sb / 2, sb, sb);
    float lb = 64 * s;
    bLower.place(cx - lb / 2, y0, lb, lb);
    PImage last = dev.lastPhoto();
    bAlbum.img = last;
    bAlbum.icon = last == null ? "album" : null;
    float aw = min(150 * s, rm * 0.75), ah = aw / 1.5;
    if (last == null) { aw = lb; ah = lb; }
    bAlbum.place(cx - aw / 2, y0 + fh - ah, aw, ah);
  }

  boolean inFrame(float mx, float my) {
    return fr != null && mx >= fr[0] && mx <= fr[0] + fr[2] && my >= fr[1] && my <= fr[1] + fr[3];
  }

  // 枠の中をドラッグ：つかんだ景色が指についてくるように向きを変える
  void aim(float dx, float dy) {
    float fv = radians(cam.fovY()), fh2 = 2 * atan(tan(fv / 2) * 1.5);
    walker.yaw -= dx / fr[2] * fh2;
    walker.pitch = constrain(walker.pitch + dy / fr[3] * fv, -1.2, 1.2);
  }

  // 枠の中をクリック：その場所にピントを合わせる
  void focusAt(float mx, float my) {
    afX = constrain((mx - fr[0]) / fr[2], 0.02, 0.98);
    afY = constrain((my - fr[1]) / fr[3], 0.02, 0.98);
    dev.autoFocusAt(afX, afY);
    afFlash = 1;
  }

  void draw(float dt) {
    background(0);
    hud.begin2D();
    layout();
    hud.end2D();
    if (dev.state != 0) {
      hud.begin2D();
      drawControls();
      if (dev.state == 2) {
        float s = hud.u(), w = 220 * s;
        noStroke();
        fill(255, 50);
        rect(width / 2 - w / 2, fr[1] + fr[3] / 2, w, 4 * s);
        fill(ACCENT);
        rect(width / 2 - w / 2, fr[1] + fr[3] / 2, w * dev.progress(), 4 * s);
      }
      hud.end2D();
      return;
    }
    dev.renderLive();
    hud.begin2D();
    boolean review = dev.reviewT > 0 && dev.lastPhoto() != null;
    image(review ? dev.lastPhoto() : dev.liveImg, fr[0], fr[1], fr[2], fr[3]);
    if (!review) drawOverlay();
    drawControls();
    hud.end2D();
    afFlash = max(0, afFlash - dt * 2);
  }

  void drawControls() {
    ui.draw();
    drawMeter();
    // シャッターボタン：白い輪と中の丸
    float s = hud.u();
    float cx = bShutter.x + bShutter.w / 2, cy = bShutter.y + bShutter.h / 2, r = bShutter.w / 2;
    noFill();
    stroke(255);
    strokeWeight(5 * s);
    ellipse(cx, cy, r * 2 - 6 * s, r * 2 - 6 * s);
    noStroke();
    fill(bShutter.hover() ? color(255) : color(232));
    ellipse(cx, cy, r * 1.55, r * 1.55);
    if (dev.state != 0) { fill(0, 90); ellipse(cx, cy, r * 1.55, r * 1.55); }
  }

  void drawMeter() {
    float s = hud.u();
    noStroke();
    fill(18, 165);
    rect(meterX, meterY, meterW, meterH, 12 * s);
    float y = meterY + meterH * 0.58, x0 = meterX + meterW * 0.12, x1 = meterX + meterW * 0.88;
    stroke(255, 170);
    strokeWeight(1.5 * s);
    line(x0, y, x1, y);
    for (int i = -3; i <= 3; i++) {
      float tx = lerp(x0, x1, (i + 3) / 6.0);
      line(tx, y - (i == 0 ? 11 : 6) * s, tx, y);
    }
    noStroke();
    float ev = constrain(dev.meter, -3.3, 3.3);
    float tx = lerp(x0, x1, (ev + 3) / 6.0);
    boolean ok = abs(dev.meter) < 0.34;
    fill(ok ? color(255) : ACCENT);
    triangle(tx - 8 * s, y + 16 * s, tx + 8 * s, y + 16 * s, tx, y + 4 * s);
    String t = (dev.meter >= 0 ? "+" : "") + nf(constrain(dev.meter, -9.9, 9.9), 0, 1);
    hud.label("露出  " + t, (x0 + x1) / 2, meterY + 16 * s, 13, ok ? color(255, 170) : ACCENT, CENTER);
  }

  void drawOverlay() {
    float s = hud.u();
    float x = fr[0], y = fr[1], w = fr[2], h = fr[3];
    if (grid) {
      stroke(255, 60);
      strokeWeight(1);
      for (int i = 1; i < 3; i++) {
        line(x + w * i / 3, y, x + w * i / 3, y + h);
        line(x, y + h * i / 3, x + w, y + h * i / 3);
      }
    }
    // ピントの枠（クリックした所）
    float cx = x + w * afX, cy = y + h * afY, a = 32 * s, b = 11 * s;
    stroke(afFlash > 0 ? color(120, 255, 140) : color(255, 220));
    strokeWeight(2 * s);
    for (int sx = -1; sx <= 1; sx += 2)
      for (int sy = -1; sy <= 1; sy += 2) {
        line(cx + sx * a, cy + sy * a * 0.7, cx + sx * (a - b), cy + sy * a * 0.7);
        line(cx + sx * a, cy + sy * a * 0.7, cx + sx * a, cy + sy * (a * 0.7 - b));
      }
    // 水準器（上下の傾き）
    float mx = x + w / 2, my = y + h / 2;
    float py = constrain(-walker.pitch * 400 * s, -60 * s, 60 * s);
    stroke(abs(walker.pitch) < 0.015 ? color(120, 255, 140) : color(255, 150));
    line(mx - 120 * s, my, mx - 70 * s, my);
    line(mx + 70 * s, my, mx + 120 * s, my);
    line(mx - 56 * s, my + py, mx - 40 * s, my + py);
    line(mx + 40 * s, my + py, mx + 56 * s, my + py);
    noStroke();
    // ヒストグラム（右上）
    float hw = 170 * s, hh = 66 * s, hx = x + w - hw - 18 * s, hy = y + 18 * s;
    fill(0, 100);
    rect(hx, hy, hw, hh, 6 * s);
    fill(255, 200);
    for (int i = 0; i < 64; i++) {
      float v = dev.hist[i] * (hh - 8 * s);
      rect(hx + 4 * s + i * (hw - 8 * s) / 64, hy + hh - 4 * s - v, (hw - 8 * s) / 64 + 0.5, v);
    }
  }
}
