// ============================================================
// Album：撮った写真を見る画面。窓ぎわの木の机に、写真のプリントが散らばっている
//   プリントの表：現像した写真（畳み込みフィルタをかけた画像）を texture() で貼る。光沢紙なので specular・shininess
//   光：窓からの光＝平行光源、部屋の明るさ＝環境光。手に取って傾けると、光沢紙に窓の光が映る（鏡面反射）
//   プリントは少しずつ高さを変えて重ねる（同じ高さだと Z ファイティングでちらつく＝第7回B）
// ============================================================

class Album {
  int sel = -1;
  float pick = 0;              // 0 = 机の上、1 = 手に取った
  boolean holding = false;
  float tiltX = 0, tiltY = 0, flip = 0;
  boolean flipped = false;
  boolean dragging = false;
  int pressX, pressY;
  float tiltX0, tiltY0;
  String message = "";
  float messageT = 0;
  Mesh desk, room;
  UiLayer ui = new UiLayer();
  Button bBack, bPrev, bNext, bSave, bFlip, bDelete;

  void buildUi() {
    bBack = new Button("back", null, new Action() { public void run() { mode = WALK; } });
    bBack.round = true;
    bPrev = new Button("left", null, new Action() { public void run() { step(-1); } });
    bPrev.round = true;
    bNext = new Button("right", null, new Action() { public void run() { step(1); } });
    bNext.round = true;
    bSave = new Button("save", "保存", new Action() { public void run() { if (sel >= 0) save(dev.shots.get(sel)); } });
    bFlip = new Button("flip", "裏返す", new Action() { public void run() { if (!holding) holding = true; flipped = !flipped; } });
    bDelete = new Button("trash", "削除", new Action() { public void run() { deleteSel(); } });
    Widget[] all = {bBack, bPrev, bNext, bSave, bFlip, bDelete};
    for (Widget wd : all) ui.list.add(wd);
  }

  void step(int d) {
    int n = dev.shots.size();
    if (n == 0) return;
    sel = (sel + d + n) % n;
    flipped = false;
    holding = true;
    tiltX = tiltY = 0;
  }

  void deleteSel() {
    if (sel < 0 || sel >= dev.shots.size()) return;
    dev.shots.remove(sel);
    sel = min(sel, dev.shots.size() - 1);
    holding = false;
    flipped = false;
  }

  void layoutUi() {
    float s = hud.u(), m = 28 * s, b = 64 * s;
    bBack.place(m, m, b, b);
    boolean any = !dev.shots.isEmpty();
    bPrev.visible = bNext.visible = dev.shots.size() > 1;
    bPrev.place(width / 2 - 150 * s - b, height - m - b, b, b);
    bNext.place(width / 2 + 150 * s, height - m - b, b, b);
    float tb = 78 * s;
    bSave.visible = bFlip.visible = bDelete.visible = any && sel >= 0;
    bSave.place(width - m - tb, height / 2 - tb * 1.6, tb, tb);
    bFlip.place(width - m - tb, height / 2 - tb * 0.5, tb, tb);
    bDelete.place(width - m - tb, height / 2 + tb * 0.6, tb, tb);
  }

  void open() {
    if (sel < 0 || sel >= dev.shots.size()) sel = dev.shots.size() - 1;
    holding = false;
    pick = 0;
  }

  void added(Shot s) {
    int n = dev.shots.size();
    s.ax = random(-55, 55);
    s.az = random(-28, 22);
    s.ang = random(-0.5, 0.5);
    sel = n - 1;
  }

  void build() {
    desk = new Mesh("c_desk").material(40, 10);
    desk.flat(new PVector(-130, 0, -70), new PVector(130, 0, -70), new PVector(130, 0, 60), new PVector(-130, 0, 60), 0, 0, 4, 2);
    for (int i = 0; i < desk.count(); i++) { desk.data.set(i * 8 + 5, 0); desk.data.set(i * 8 + 6, -1); desk.data.set(i * 8 + 7, 0); }
    room = new Mesh("c_room").material(0, 1);
    room.flat(new PVector(-190, -150, -70), new PVector(190, -150, -70), new PVector(190, 0, -70), new PVector(-190, 0, -70), 0, 0, 1, 1);
  }

  void draw(float dt) {
    if (desk == null) build();
    pick = approach(pick, holding ? 1 : 0, dt * 4);
    flip = approach(flip, flipped ? 1 : 0, dt * 4);
    if (messageT > 0) messageT -= dt;

    background(30);
    camera(0, -92, 78, 0, 4, -8, 0, 1, 0);
    perspective(radians(48), (float) width / height, 2, 2000);
    noStroke();
    // 奥の部屋（光なし＝写真のまま）
    noLights();
    room.draw(g);
    // 窓の光（右奥の上から）＋部屋の明るさ
    lightSpecular(255, 250, 240);
    directionalLight(255, 246, 228, -0.55, 0.7, 0.45);
    lightSpecular(0, 0, 0);
    directionalLight(120, 116, 110, 0.15, 0.55, -0.82);   // 手前（部屋の側）からのやわらかい光
    ambientLight(80, 76, 72);
    desk.draw(g);

    ArrayList<Shot> shots = dev.shots;
    for (int i = 0; i < shots.size(); i++) {
      if (i == sel && pick > 0.01) continue;
      drawPrint(shots.get(i), i, 0);
    }
    if (sel >= 0 && sel < shots.size() && pick > 0.01) drawPrint(shots.get(sel), sel, pick);
    if (sel >= 0 && sel < shots.size()) markSelected(shots.get(sel), sel);
    overlay();
  }

  // 1 枚のプリント（白いふち＋写真）。p＝手に取っている度合い
  void drawPrint(Shot s, int order, float p) {
    float e = p * p * (3 - 2 * p);
    pushMatrix();
    // 机の上の位置 → 目の前（カメラの少し下）へ
    float x = lerp(s.ax, 0, e), y = lerp(-0.08 - order * 0.06, -62, e), z = lerp(s.az, 32, e);
    translate(x, y, z);
    rotateY(lerp(s.ang, 0, e));
    rotateX(lerp(0, -0.95 + tiltX, e));       // 手に取ると、こちらへ起こす
    rotateZ(lerp(0, tiltY, e));
    rotateY(flip * PI * e);
    float w = 18, h = 12, b = 0.7;
    // ふち（白い紙）
    fill(245);
    specular(60);
    shininess(10);
    emissive(0);
    quadTex(whiteTex(), w + 2 * b, h + 2 * b, -0.01, false);
    // 写真（光沢紙）
    fill(255);
    specular(150);
    shininess(40);
    quadTex(s.img, w, h, -0.03, false);
    // 裏
    fill(235);
    specular(10);
    quadTex(tex("c_photo_back"), w + 2 * b, h + 2 * b, 0.02, true);
    popMatrix();
  }

  // 中心が原点、xz 平面の四角形（上向き）。back=true なら下向き
  void quadTex(PImage img, float w, float h, float yy, boolean back) {
    beginShape(QUADS);
    texture(img);
    normal(0, back ? 1 : -1, 0);
    if (!back) {
      vertex(-w / 2, yy, -h / 2, 0, 0);
      vertex(w / 2, yy, -h / 2, 1, 0);
      vertex(w / 2, yy, h / 2, 1, 1);
      vertex(-w / 2, yy, h / 2, 0, 1);
    } else {
      vertex(-w / 2, yy, h / 2, 0, 0);
      vertex(w / 2, yy, h / 2, 1, 0);
      vertex(w / 2, yy, -h / 2, 1, 1);
      vertex(-w / 2, yy, -h / 2, 0, 1);
    }
    endShape();
  }

  float selSX, selSY;
  void markSelected(Shot s, int i) {
    selSX = screenX(s.ax, 0, s.az);
    selSY = screenY(s.ax, 0, s.az);
  }

  void overlay() {
    if (bBack == null) buildUi();
    hud.begin2D();
    layoutUi();
    float s = hud.u();
    ArrayList<Shot> shots = dev.shots;
    if (!shots.isEmpty() && sel >= 0 && sel < shots.size()) {
      Shot sh = shots.get(sel);
      String ev = sh.evOff() >= 0 ? "+" + nf(sh.evOff(), 0, 1) : nf(sh.evOff(), 0, 1);
      hud.label((sel + 1) + " / " + shots.size(), width / 2, height - 28 * s - 32 * s, 20, color(255), CENTER);
      hud.label(sh.place + "   " + sh.info() + "   露出 " + ev, width / 2, height - 28 * s - 64 * s - 26 * s, 16, color(255, 200), CENTER);
      if (!holding) {
        stroke(ACCENT);
        strokeWeight(3 * s);
        noFill();
        ellipse(selSX, selSY, 22 * s, 22 * s);
        noStroke();
      }
    }
    ui.draw();
    if (messageT > 0) hud.label(message, width / 2, 50 * s, 18, ACCENT, CENTER);
    hud.end2D();
  }

  void mousePressed() {
    pressX = mouseX;
    pressY = mouseY;
    tiltX0 = tiltX;
    tiltY0 = tiltY;
    dragging = false;
    if (mouseButton == RIGHT && holding) flipped = !flipped;
  }

  void mouseDragged() {
    if (!holding) return;
    if (abs(mouseX - pressX) + abs(mouseY - pressY) > 4) dragging = true;
    tiltX = constrain(tiltX0 + (mouseY - pressY) * 0.004, -0.6, 0.6);
    tiltY = constrain(tiltY0 + (mouseX - pressX) * 0.004, -0.6, 0.6);
  }

  void mouseReleased() {
    if (mouseButton != LEFT || dragging) return;
    // 机の上のプリントをクリック → 手に取る。手に持っているときに外をクリック → 置く
    int best = -1;
    float bd = 90 * hud.u();
    camera(0, -92, 78, 0, 4, -8, 0, 1, 0);
    perspective(radians(48), (float) width / height, 2, 2000);
    for (int i = dev.shots.size() - 1; i >= 0; i--) {
      if (holding && i == sel) continue;
      Shot s = dev.shots.get(i);
      float d = dist(mouseX, mouseY, screenX(s.ax, 0, s.az), screenY(s.ax, 0, s.az));
      if (d < bd) { bd = d; best = i; }
    }
    if (best >= 0) {
      sel = best;
      holding = true;
      flipped = false;
      tiltX = tiltY = 0;
    } else if (holding && dist(mouseX, mouseY, width / 2, height * 0.45) > height * 0.3) {
      holding = false;
      flipped = false;
    }
  }

  void wheel(float c) { step(c > 0 ? 1 : -1); }

  void keyPressed() {
    int n = dev.shots.size();
    if (n == 0) return;
    if (keyCode == LEFT) step(-1);
    if (keyCode == RIGHT) step(1);
    if (key == ' ' || key == ENTER) holding = !holding;
    if (Character.toLowerCase(key) == 's' && sel >= 0) save(dev.shots.get(sel));
  }

  void save(Shot s) {
    String name = "photos/ManualCam_" + nf(year(), 4) + nf(month(), 2) + nf(day(), 2) + "_" + nf(hour(), 2) + nf(minute(), 2) + nf(second(), 2)
      + "_" + s.fLabel() + "_" + s.ssLabel.replace("/", "-").replace("\"", "s") + "_ISO" + s.iso + ".png";
    s.img.save(sketchPath(name));
    message = "保存しました";
    messageT = 3;
  }
}
