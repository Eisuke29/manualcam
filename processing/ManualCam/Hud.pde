// ============================================================
// Hud：画面に重ねる 2D の表示と、散策モードの操作部品
//   2D は camera(0,0,1, 0,0,0, 0,1,0) ＋ ortho(0, width, −height, 0) で、画面の画素と同じ座標にして描く（第3回C）
//   散策モード：左上＝場所のカード、右上＝アルバム（最後の写真）、右下＝カメラを構えるボタン
// ============================================================

class Hud {
  PFont font;
  UiLayer ui = new UiLayer();
  Button[] places = new Button[2];
  Button albumBtn, camBtn;

  Hud() {
    String[] names = {"Yu Gothic UI Semibold", "Yu Gothic UI", "Meiryo UI", "Meiryo", "SansSerif"};
    for (String n : names) {
      font = createFont(n, 48, true);
      if (font != null) break;
    }
  }

  void build() {
    for (int i = 0; i < 2; i++) {
      final int k = i;
      places[i] = new Button(null, fields[i].title, new Action() { public void run() { switchField(k); } });
      places[i].img = loadImage("ui/place_" + (i == 0 ? "a" : "b") + ".jpg");
      ui.list.add(places[i]);
    }
    albumBtn = new Button("album", null, new Action() { public void run() { openAlbum(); } });
    ui.list.add(albumBtn);
    camBtn = new Button("camera", null, new Action() { public void run() { raiseTarget = true; } });
    camBtn.round = true;
    ui.list.add(camBtn);
  }

  void loading(String s) { }

  void begin2D() {
    hint(DISABLE_DEPTH_TEST);
    noLights();
    camera(0, 0, 1, 0, 0, 0, 0, 1, 0);
    ortho(0, width, -height, 0);
    textFont(font);
  }

  void end2D() {
    hint(ENABLE_DEPTH_TEST);
  }

  float u() { return height / 1080.0; }   // 画面の大きさに合わせる単位

  void label(String s, float x, float y, float size, int col, int align) {
    if (s == null) return;
    textSize(size * u());
    textAlign(align, CENTER);
    fill(0, 110);
    text(s, x + 1.2 * u(), y + 1.2 * u());
    fill(col);
    text(s, x, y);
  }

  void layout() {
    float s = u(), m = 28 * s;
    for (int i = 0; i < 2; i++) {
      places[i].place(m + i * 196 * s, m, 180 * s, 112 * s);
      places[i].on = i == fieldIndex;
    }
    PImage last = dev.lastPhoto();
    albumBtn.img = last;
    albumBtn.icon = last == null ? "album" : null;
    albumBtn.text = null;
    if (last != null) albumBtn.place(width - m - 168 * s, m, 168 * s, 112 * s);
    else albumBtn.place(width - m - 64 * s, m, 64 * s, 64 * s);
    float cb = 104 * s;
    camBtn.place(width - m - cb, height - m - cb, cb, cb);
  }

  // ---- 散策モードの表示 ----
  void drawWalk() {
    begin2D();
    layout();
    ui.draw();
    if (!dev.shots.isEmpty() && albumBtn.img != null) {
      float s = u();
      fill(0, 170);
      noStroke();
      ellipse(albumBtn.x + albumBtn.w - 6 * s, albumBtn.y + 6 * s, 30 * s, 30 * s);
      label(str(dev.shots.size()), albumBtn.x + albumBtn.w - 6 * s, albumBtn.y + 5 * s, 15, color(255), CENTER);
    }
    drawKeys();
    end2D();
  }

  // 左下：歩くキーの形だけを小さく（押しているキーは明るく）
  void drawKeys() {
    float s = u(), k = 34 * s, g = 5 * s, x0 = 30 * s, y0 = height - 30 * s - 2 * k - g;
    String[] ks = {"W", "A", "S", "D"};
    float[][] pos = { {1, 0}, {0, 1}, {1, 1}, {2, 1} };
    boolean[] on = {walker.fw, walker.lf, walker.bk, walker.rt};
    for (int i = 0; i < 4; i++) {
      float x = x0 + pos[i][0] * (k + g), y = y0 + pos[i][1] * (k + g);
      noStroke();
      fill(on[i] ? color(255, 220) : color(18, 140));
      rect(x, y, k, k, 7 * s);
      label(ks[i], x + k / 2, y + k / 2 - 1 * s, 15, on[i] ? color(20) : color(255, 200), CENTER);
    }
  }
}
