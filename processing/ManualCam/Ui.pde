// ============================================================
// Ui：画面の上に重ねて、マウスで直接さわる部品（ボタン・ダイヤル・ものさし）
//   描くのは 2D（hud.begin2D の中）。押す・ドラッグ・ホイールは、上に重なった部品から順に調べる
// ============================================================

interface Action { void run(); }
interface IntProp { int get(); void set(int v); int count(); String label(int i); }
interface FloatProp { float get(); void set(float v); }

final int ACCENT = 0xFFFFD23C;

abstract class Widget {
  float x, y, w, h;
  boolean visible = true;
  boolean hit(float mx, float my) { return visible && mx >= x && mx <= x + w && my >= y && my <= y + h; }
  void place(float x, float y, float w, float h) { this.x = x; this.y = y; this.w = w; this.h = h; }
  abstract void draw();
  void press(float mx, float my) { }
  void drag(float mx, float my, float dx, float dy) { }
  void release(float mx, float my, boolean moved) { }
  void wheel(float c) { }
  boolean hover() { return hit(mouseX, mouseY); }
}

// まとめて扱う（上に描いたもの＝後から足したものを先に調べる）
class UiLayer {
  ArrayList<Widget> list = new ArrayList<Widget>();
  Widget active;
  float lastX, lastY;
  boolean moved;

  void draw() { for (Widget wd : list) if (wd.visible) wd.draw(); }

  Widget at(float mx, float my) {
    for (int i = list.size() - 1; i >= 0; i--) if (list.get(i).hit(mx, my)) return list.get(i);
    return null;
  }

  boolean press(float mx, float my) {
    active = at(mx, my);
    lastX = mx; lastY = my; moved = false;
    if (active != null) active.press(mx, my);
    return active != null;
  }

  boolean drag(float mx, float my) {
    if (active == null) return false;
    if (abs(mx - lastX) + abs(my - lastY) > 0) moved = true;
    active.drag(mx, my, mx - lastX, my - lastY);
    lastX = mx; lastY = my;
    return true;
  }

  boolean release(float mx, float my) {
    if (active == null) return false;
    active.release(mx, my, moved);
    active = null;
    return true;
  }

  boolean wheel(float c) {
    Widget wd = at(mouseX, mouseY);
    if (wd == null) return false;
    wd.wheel(c);
    return true;
  }
}

// ------------------------------------------------------------
// 丸い or 角丸のボタン（アイコン＋短い文字）
// ------------------------------------------------------------
class Button extends Widget {
  String icon, text;
  Action act;
  boolean round = false, on = false, big = false;
  PImage img;          // サムネイル（写真・場所）
  Button(String icon, String text, Action act) { this.icon = icon; this.text = text; this.act = act; }

  void draw() {
    float s = hud.u();
    boolean hv = hover();
    noStroke();
    if (img != null) {
      // 画像のカード（場所・アルバム）
      fill(0, 120);
      rect(x - 3 * s, y - 3 * s, w + 6 * s, h + 6 * s, 12 * s);
      imageFit(img, x, y, w, h);
      if (!on) { fill(0, hv ? 40 : 100); rect(x, y, w, h, 9 * s); }
      noFill();
      stroke(on ? ACCENT : color(255, hv ? 230 : 120));
      strokeWeight((on ? 3 : 1.5) * s);
      rect(x, y, w, h, 9 * s);
      noStroke();
      if (text != null) {
        fill(0, 140);
        rect(x, y + h - 30 * s, w, 30 * s, 0, 0, 9 * s, 9 * s);
        hud.label(text, x + w / 2, y + h - 15 * s, 16, color(255), CENTER);
      }
      return;
    }
    fill(on ? color(255, 235) : color(18, hv ? 215 : 170));
    if (round) ellipse(x + w / 2, y + h / 2, w, h);
    else rect(x, y, w, h, min(w, h) / 2);
    int fg = on ? color(20) : color(255);
    float cx = x + w / 2, cy = y + h / 2;
    if (text != null && icon != null) {
      drawIcon(icon, cx, cy - h * 0.12, h * 0.42, fg);
      hud.label(text, cx, y + h * 0.8, 13, fg, CENTER);
    } else if (icon != null) drawIcon(icon, cx, cy, min(w, h) * 0.5, fg);
    else if (text != null) hud.label(text, cx, cy - 1 * s, 16, fg, CENTER);
  }

  void release(float mx, float my, boolean moved) {
    if (hit(mx, my) && act != null) act.run();
  }
}

// 画像を枠いっぱいに（はみ出す分は切る）
void imageFit(PImage img, float x, float y, float w, float h) {
  float ir = (float) img.width / img.height, r = w / h;
  float u0 = 0, v0 = 0, u1 = 1, v1 = 1;
  if (ir > r) { float k = r / ir; u0 = (1 - k) / 2; u1 = 1 - u0; }
  else { float k = ir / r; v0 = (1 - k) / 2; v1 = 1 - v0; }
  noStroke();
  beginShape(QUADS);
  texture(img);
  vertex(x, y, u0, v0);
  vertex(x + w, y, u1, v0);
  vertex(x + w, y + h, u1, v1);
  vertex(x, y + h, u0, v1);
  endShape();
}

// ------------------------------------------------------------
// 値の帯（ダイヤル）：今の値を大きく、両どなりを小さく並べる。左右にドラッグ・ホイール・両端の矢印で変える
// ------------------------------------------------------------
class Strip extends Widget {
  String name;
  IntProp p;
  float acc = 0;
  Strip(String name, IntProp p) { this.name = name; this.p = p; }

  void draw() {
    float s = hud.u();
    boolean hv = hover() || ui().active == this;
    noStroke();
    fill(18, hv ? 210 : 165);
    rect(x, y, w, h, 12 * s);
    hud.label(name, x + 14 * s, y + 16 * s, 13, color(255, 150), LEFT);
    int i = p.get();
    float cx = x + w / 2, cy = y + h * 0.58;
    // 今の値（大きく）と、両どなりの値（小さく・うすく）。重ならない幅のときだけとなりを出す
    textSize(27 * s);
    float cw = textWidth(p.label(i));
    textSize(15 * s);
    for (int k = -1; k <= 1; k += 2) {
      int j = i + k;
      if (j < 0 || j >= p.count()) continue;
      float nw = textWidth(p.label(j));
      float nx = cx + k * (cw / 2 + 14 * s + nw / 2) + acc * 0.5;
      if (nx - nw / 2 < x + 26 * s || nx + nw / 2 > x + w - 26 * s) continue;
      hud.label(p.label(j), nx, cy + 2 * s, 15, color(255, 120), CENTER);
    }
    hud.label(p.label(i), cx, cy, 27, ACCENT, CENTER);
    // 矢印
    drawIcon("left", x + 14 * s, cy, 14 * s, color(255, i > 0 ? 200 : 40));
    drawIcon("right", x + w - 14 * s, cy, 14 * s, color(255, i < p.count() - 1 ? 200 : 40));
  }

  void press(float mx, float my) { acc = 0; }

  void drag(float mx, float my, float dx, float dy) {
    acc += dx;
    float st = 38 * hud.u();
    while (acc > st) { change(-1); acc -= st; }
    while (acc < -st) { change(1); acc += st; }
  }

  void release(float mx, float my, boolean moved) {
    acc = 0;
    if (moved) return;
    if (mx < x + w * 0.25) change(-1);
    else if (mx > x + w * 0.75) change(1);
  }

  void wheel(float c) { change(c > 0 ? 1 : -1); }

  void change(int d) { p.set(constrain(p.get() + d, 0, p.count() - 1)); }
}

// ------------------------------------------------------------
// たてのものさし（ピント・ズーム）：つまみを上下にドラッグ、ホイール
// ------------------------------------------------------------
class Ruler extends Widget {
  String name;
  FloatProp p;          // 0（上）〜 1（下）
  String[] marks;       // 目盛りの文字
  float[] markPos;      // 目盛りの位置（0 上〜1 下）
  Ruler(String name, FloatProp p, String[] marks, float[] markPos) { this.name = name; this.p = p; this.marks = marks; this.markPos = markPos; }

  String current() { return ""; }

  void draw() {
    float s = hud.u();
    boolean hv = hover() || ui().active == this;
    noStroke();
    fill(18, hv ? 210 : 165);
    rect(x, y, w, h, 12 * s);
    hud.label(name, x + w / 2, y + 18 * s, 13, color(255, 150), CENTER);
    float y0 = y + 42 * s, y1 = y + h - 24 * s, cx = x + w * 0.42;
    stroke(255, 120);
    strokeWeight(1.5 * s);
    line(cx, y0, cx, y1);
    for (int i = 0; i < marks.length; i++) {
      float ty = lerp(y0, y1, markPos[i]);
      line(cx - 6 * s, ty, cx + 6 * s, ty);
      noStroke();
      hud.label(marks[i], cx + 12 * s, ty, 11, color(255, 140), LEFT);
      stroke(255, 120);
    }
    noStroke();
    float ky = lerp(y0, y1, constrain(p.get(), 0, 1));
    fill(ACCENT);
    rect(cx - 16 * s, ky - 3 * s, 32 * s, 6 * s, 3 * s);
    String c = current();
    if (c.length() > 0) hud.label(c, x + w / 2, y + h - 10 * s, 13, ACCENT, CENTER);
  }

  void press(float mx, float my) { setFrom(my); }
  void drag(float mx, float my, float dx, float dy) { setFrom(my); }
  void setFrom(float my) {
    float s = hud.u();
    float y0 = y + 42 * s, y1 = y + h - 24 * s;
    p.set(constrain((my - y0) / (y1 - y0), 0, 1));
  }
  void wheel(float c) { p.set(constrain(p.get() + c * 0.03, 0, 1)); }
}

UiLayer ui() {
  if (mode == ALBUM) return album.ui;
  return mode == VIEW ? vf.ui : hud.ui;
}

// ------------------------------------------------------------
// アイコン（図形で描く）。c が中心、sz がおおよその大きさ
// ------------------------------------------------------------
void drawIcon(String name, float cx, float cy, float sz, int col) {
  pushStyle();
  stroke(col);
  noFill();
  strokeWeight(max(1.5, sz * 0.1));
  strokeJoin(ROUND);
  strokeCap(ROUND);
  float r = sz / 2;
  if (name.equals("camera")) {
    rect(cx - r, cy - r * 0.55, sz, r * 1.35, r * 0.18);
    rect(cx - r * 0.35, cy - r * 0.8, r * 0.7, r * 0.25);
    ellipse(cx, cy + r * 0.12, r * 0.8, r * 0.8);
  } else if (name.equals("album")) {
    rect(cx - r * 0.75, cy - r * 0.55, r * 1.5, r * 1.2, r * 0.1);
    rect(cx - r * 0.95, cy - r * 0.75, r * 1.5, r * 1.2, r * 0.1);
  } else if (name.equals("back")) {
    line(cx + r * 0.6, cy, cx - r * 0.6, cy);
    line(cx - r * 0.6, cy, cx - r * 0.1, cy - r * 0.5);
    line(cx - r * 0.6, cy, cx - r * 0.1, cy + r * 0.5);
  } else if (name.equals("left")) {
    line(cx + r * 0.25, cy - r * 0.5, cx - r * 0.25, cy);
    line(cx - r * 0.25, cy, cx + r * 0.25, cy + r * 0.5);
  } else if (name.equals("right")) {
    line(cx - r * 0.25, cy - r * 0.5, cx + r * 0.25, cy);
    line(cx + r * 0.25, cy, cx - r * 0.25, cy + r * 0.5);
  } else if (name.equals("down")) {
    line(cx, cy - r * 0.6, cx, cy + r * 0.6);
    line(cx, cy + r * 0.6, cx - r * 0.5, cy + r * 0.1);
    line(cx, cy + r * 0.6, cx + r * 0.5, cy + r * 0.1);
  } else if (name.equals("save")) {
    line(cx, cy - r * 0.7, cx, cy + r * 0.2);
    line(cx, cy + r * 0.2, cx - r * 0.4, cy - r * 0.2);
    line(cx, cy + r * 0.2, cx + r * 0.4, cy - r * 0.2);
    line(cx - r * 0.7, cy + r * 0.65, cx + r * 0.7, cy + r * 0.65);
  } else if (name.equals("flip")) {
    arc(cx, cy, r * 1.3, r * 1.3, -PI * 0.9, PI * 0.4);
    line(cx - r * 0.62, cy - r * 0.2, cx - r * 0.65, cy - r * 0.62);
    line(cx - r * 0.62, cy - r * 0.2, cx - r * 0.2, cy - r * 0.25);
  } else if (name.equals("trash")) {
    rect(cx - r * 0.5, cy - r * 0.4, r, r * 1.1, r * 0.1);
    line(cx - r * 0.7, cy - r * 0.45, cx + r * 0.7, cy - r * 0.45);
    line(cx - r * 0.2, cy - r * 0.65, cx + r * 0.2, cy - r * 0.65);
  } else if (name.equals("tripod")) {
    line(cx, cy - r * 0.4, cx - r * 0.6, cy + r * 0.7);
    line(cx, cy - r * 0.4, cx + r * 0.6, cy + r * 0.7);
    line(cx, cy - r * 0.4, cx, cy + r * 0.7);
    rect(cx - r * 0.4, cy - r * 0.8, r * 0.8, r * 0.4, r * 0.08);
  } else if (name.equals("peak")) {
    beginShape();
    vertex(cx - r * 0.7, cy + r * 0.5);
    vertex(cx - r * 0.3, cy - r * 0.2);
    vertex(cx, cy + r * 0.2);
    vertex(cx + r * 0.35, cy - r * 0.6);
    vertex(cx + r * 0.7, cy + r * 0.5);
    endShape();
  } else if (name.equals("grid")) {
    rect(cx - r * 0.7, cy - r * 0.5, r * 1.4, r);
    line(cx - r * 0.23, cy - r * 0.5, cx - r * 0.23, cy + r * 0.5);
    line(cx + r * 0.23, cy - r * 0.5, cx + r * 0.23, cy + r * 0.5);
    line(cx - r * 0.7, cy, cx + r * 0.7, cy);
  } else if (name.equals("close")) {
    line(cx - r * 0.5, cy - r * 0.5, cx + r * 0.5, cy + r * 0.5);
    line(cx + r * 0.5, cy - r * 0.5, cx - r * 0.5, cy + r * 0.5);
  }
  popStyle();
}
