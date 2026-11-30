// ============================================================
// ManualCam：マニュアル一眼レフ撮影シミュレータ（CG基礎 プチ作品制作課題2）
//   3D のフィールドを歩き、カメラを構えて F値・シャッタースピード・ISO感度・ピントを合わせて撮る。
//   撮った写真は「現像」（自作の畳み込みフィルタでピントのぼけ・手ブレ・ノイズ低減・鮮鋭化）されて、
//   背面液晶と机の上のプリントにテクスチャとして貼られる。
//
//   画面（モード）： WALK 構えない（散策） → VIEW 構える（ファインダー） → ALBUM アルバム
//   単位：1 = 1cm。Y は下向きが正（Processing のまま）。地面より上は y < 0
// ============================================================

import com.jogamp.newt.opengl.GLWindow;

final int WALK = 0, VIEW = 1, ALBUM = 2;
int mode = WALK;

Field[] fields;
int fieldIndex = 0;
Field field;

Walker walker;
CameraBody cam;
Develop dev;
Viewfinder vf;
Album album;
AudioFx audio;
Hud hud;

float worldTime = 0;       // フィールドの時刻（秒）。動く物はこの値だけで位置が決まる
float raise = 0;           // 0 = 構えていない、1 = 構えた（アニメーション用）
boolean raiseTarget = false;
float fade = 0;            // 場所の移動のときの暗転
int pendingField = -1;

GLWindow win;
boolean pointerLocked = false;

void settings() {
  fullScreen(P3D);
  pixelDensity(1);
  smooth(4);
}



void setup() {
  frameRate(60);
  textureMode(NORMAL);
  textureWrap(REPEAT);
  win = (GLWindow) surface.getNative();
  fitToScreen();
  hud = new Hud();
  hud.loading("読み込み中…");

}

// Windows の表示の拡大（125%・150% など）があると、Processing には画面が実際より小さく（例：1920×1200 → 1280×800）
// 伝わり、全画面のウィンドウが画面の左上の一部にしか出ない（中央からずれる）。
// 画面の本当の解像度（ディスプレイモード）を調べて、ウィンドウと描く大きさをそれに合わせる
void fitToScreen() {
  java.awt.DisplayMode dm = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getDefaultScreenDevice().getDisplayMode();
  int pw = dm.getWidth(), ph = dm.getHeight();
  if (pw > 0 && ph > 0 && (pw != width || ph != height)) {
    surface.setSize(pw, ph);
    win.setPosition(0, 0);
    win.setSize(pw, ph);
  }
}

// 重い準備（形・テクスチャの読み込み）は、最初の draw で「読み込み中」を見せてから行う
boolean ready = false;
void init() {
  fields = new Field[] { new FieldMeadow(), new FieldStation() };
  for (Field f : fields) f.build();
  field = fields[fieldIndex];

  walker = new Walker();
  walker.placeAt(field);
  cam = new CameraBody();
  cam.applyDefaults(field);
  dev = new Develop();
  vf = new Viewfinder();
  album = new Album();
  audio = new AudioFx(this);
  audio.setField(field);
  hud.build();
  vf.build();
  auto = new Autotest();
  ready = true;
}

void draw() {
  if (!ready) {
    background(0);
    hud.begin2D();
    hud.label("読み込み中…", width / 2, height / 2, 28, color(255, 200), CENTER);
    hud.end2D();
    if (frameCount >= 3) init();
    return;
  }
  float dt = min(1 / 20.0, 1 / max(frameRate, 1));
  worldTime += dt;
  auto.step(dt);

  // 構える／下ろすアニメーション
  raise = approach(raise, raiseTarget ? 1 : 0, dt * 4.5);
  if (raiseTarget && raise > 0.999 && mode == WALK) mode = VIEW;
  if (!raiseTarget && mode == VIEW) mode = WALK;

  // 場所の移動（暗転 → 切り替え → 明転）
  if (pendingField >= 0) {
    fade = approach(fade, 1, dt * 3);
    if (fade >= 1) {
      fieldIndex = pendingField;
      pendingField = -1;
      field = fields[fieldIndex];
      walker.placeAt(field);
      cam.applyDefaults(field);
      audio.setField(field);
    }
  } else fade = approach(fade, 0, dt * 2);

  audio.update(field, worldTime, walker);

  if (mode == ALBUM) {
    album.draw(dt);
  } else if (mode == VIEW) {
    vf.draw(dt);
  } else {
    walker.update(dt, field);
    drawWalk();
  }

  if (fade > 0.001) {
    hud.begin2D();
    noStroke();
    fill(0, 255 * fade);
    rect(0, 0, width, height);
    hud.end2D();
  }
  dev.tick();      // シャッターが切られていれば現像を進める
  auto.post();
}

// ---- 散策モード：画面に直接描く ----
void drawWalk() {
  background(0);
  walker.applyCamera(g, 50, (float) width / height);
  field.render(g, worldTime, walker.eye());
  walker.drawTarget(g);
  cam.drawInHand(g, walker, raise);
  hud.drawWalk();
}

float approach(float v, float target, float step) {
  if (v < target) return min(target, v + step);
  return max(target, v - step);
}

void switchField(int i) {
  if (i == fieldIndex || pendingField >= 0) return;
  raiseTarget = false;
  pendingField = i;
}

void openAlbum() {
  raiseTarget = false;
  raise = 0;
  mode = ALBUM;
  album.open();
}

// ---- 入力 ----
//   まず画面の部品（ボタン・ダイヤル・ものさし）に渡し、当たらなかったら景色の操作にする
//   散策：景色をドラッグ＝見回す、地面をクリック＝そこへ歩く、右クリック＝構える
//   構え：枠の中をドラッグ＝向きを変える、クリック＝そこにピント、ホイール＝ズーム、右クリック＝下ろす
boolean sceneDrag = false, sceneMoved = false;
int pressX, pressY;

void mousePressed() {
  if (!ready || auto.on) return;
  if (ui().press(mouseX, mouseY)) return;
  pressX = mouseX;
  pressY = mouseY;
  sceneMoved = false;
  sceneDrag = mode != VIEW || vf.inFrame(mouseX, mouseY);
  if (mode == ALBUM) album.mousePressed();
}

void mouseDragged() {
  if (!ready || auto.on) return;
  if (ui().drag(mouseX, mouseY)) return;
  if (!sceneDrag) return;
  if (abs(mouseX - pressX) + abs(mouseY - pressY) > 5) sceneMoved = true;
  float dx = mouseX - pmouseX, dy = mouseY - pmouseY;
  if (mode == ALBUM) album.mouseDragged();
  else if (mode == VIEW) vf.aim(dx, dy);
  else if (mouseButton == LEFT) {
    // 景色をつかんで回す（つかんだ所が指についてくる）
    float fv = radians(50), fh = 2 * atan(tan(fv / 2) * width / height);
    walker.yaw -= dx / width * fh;
    walker.pitch = constrain(walker.pitch + dy / height * fv, -1.2, 1.2);
  }
}

void mouseReleased() {
  if (!ready || auto.on) return;
  if (ui().release(mouseX, mouseY)) return;
  if (!sceneDrag) return;
  sceneDrag = false;
  if (mode == ALBUM) { album.mouseReleased(); return; }
  if (sceneMoved) return;
  if (mouseButton == RIGHT) { raiseTarget = mode == WALK; return; }
  if (mode == WALK) walker.walkTo(walker.pickGround(mouseX, mouseY, field), field);
  else if (mode == VIEW && vf.inFrame(mouseX, mouseY)) vf.focusAt(mouseX, mouseY);
}

void mouseWheel(MouseEvent e) {
  if (!ready || auto.on) return;
  float c = e.getCount();
  if (ui().wheel(c)) return;
  if (mode == VIEW) cam.zoom(c);
  else if (mode == ALBUM) album.wheel(c);
}

void keyPressed() {
  if (!ready) { if (key == ESC) key = 0; return; }
  if (key == ESC) {
    key = 0;                      // Processing が終了しないようにする
    if (mode == VIEW) raiseTarget = false;
    else if (mode == ALBUM) mode = WALK;
    else exit();
    return;
  }
  if (auto.on) return;
  if (key == TAB) {
    if (mode == ALBUM) mode = WALK;
    else openAlbum();
    return;
  }
  if (mode == ALBUM) { album.keyPressed(); return; }
  if (mode == WALK) {
    walker.keyPressed();
    if (key == ' ') raiseTarget = true;
  } else if (mode == VIEW) {
    if (key == ' ') dev.shutter();
  }
}

void keyReleased() {
  if (!ready) return;
  walker.keyReleased();
}
