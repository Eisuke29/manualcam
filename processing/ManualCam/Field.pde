// ============================================================
// Field：撮影する場所の共通部分
//   描く順番（第7回B「半透明の描き方」）：
//     ① 空のドーム（光なし。Z バッファに書かない＝いちばん奥）
//     ② 遠景の帯（光なし。写真の光のまま）
//     ③ 光源を設定（第6回C：物体より前に、毎フレーム）
//     ④ 不透明な物 → ⑤ 動く物 → ⑥ 切り抜きの板（柵など）
//     ⑦ 草花の板（ビルボード）を「奥から手前の順」に並べ替えて描く（透明な縁が手前を消さないように）
// ============================================================

abstract class Field {
  String title;
  float ev;                 // この場所の明るさ（EV, ISO100）。晴れた昼 ≈ 14〜15、夕暮れ ≈ 10
  PVector start = new PVector();
  float startYaw = 0;
  float minX, maxX, minZ, maxZ;
  ArrayList<float[]> blocks = new ArrayList<float[]>();  // 歩けない四角 {x0, z0, x1, z1}
  int[] defaults = {5, 4, 0};                            // F・SS・ISO の初期値（表の番号）

  Mesh sky;
  ArrayList<Mesh> far = new ArrayList<Mesh>();
  ArrayList<Mesh> solid = new ArrayList<Mesh>();
  ArrayList<Mesh> cutouts = new ArrayList<Mesh>();
  ArrayList<Sprite> sprites = new ArrayList<Sprite>();

  abstract void build();
  abstract void lights(PGraphics g);
  abstract void drawMoving(PGraphics g, float t);
  abstract float groundAt(float x, float z);
  boolean hasMovers() { return true; }

  // 画面 or 別画面に、このフィールドを描く
  void render(PGraphics g, float t, PVector eye) {
    g.background(0);
    g.noLights();
    g.noStroke();
    // ① 空：視点を中心にして描く（どこまで歩いても空は同じ距離）
    g.hint(DISABLE_DEPTH_MASK);
    g.pushMatrix();
    g.translate(eye.x, eye.y, eye.z);
    sky.draw(g);
    g.popMatrix();
    g.hint(ENABLE_DEPTH_MASK);
    // ② 遠景
    for (Mesh m : far) m.draw(g);
    // ③ 光源
    lights(g);
    drawBody(g, t, eye);
  }

  // 深度画像用：空は描かない（いちばん奥＝距離∞）。光も不要
  void renderDepth(PGraphics g, float t, PVector eye) {
    g.background(0);
    g.noLights();
    g.noStroke();
    for (Mesh m : far) m.draw(g);
    drawBody(g, t, eye);
  }

  void drawBody(PGraphics g, float t, PVector eye) {
    for (Mesh m : solid) m.draw(g);
    drawMoving(g, t);
    for (Mesh m : cutouts) m.draw(g);
    drawSprites(g, t, eye);
  }

  void drawSprites(PGraphics g, float t, PVector eye) {
    for (Sprite s : sprites) s.dist = sq(s.x - eye.x) + sq(s.z - eye.z);
    java.util.Collections.sort(sprites);
    g.fill(255);
    g.specular(0);
    g.shininess(1);
    g.emissive(0);
    for (Sprite s : sprites) s.draw(g, t, eye);
  }

  // 歩ける範囲に収める
  PVector clampWalk(PVector p, PVector prev) {
    p.x = constrain(p.x, minX, maxX);
    p.z = constrain(p.z, minZ, maxZ);
    for (float[] b : blocks) {
      if (p.x > b[0] && p.x < b[2] && p.z > b[1] && p.z < b[3]) {
        // 入る前の位置に、軸ごとに戻す
        if (!(prev.x > b[0] && prev.x < b[2])) p.x = prev.x;
        else p.z = prev.z;
      }
    }
    return p;
  }

  // 草花を群れで植える：n 個の群れの中心を決め、そのまわりに each 本ずつ（中心ほど密に）
  void cluster(String texName, int n, int each, float x0, float z0, float x1, float z1, float rad, float hMin, float hMax, float sway) {
    PImage img = tex(texName);
    for (int c = 0; c < n; c++) {
      float cx = random(x0, x1), cz = random(z0, z1);
      for (int i = 0; i < each; i++) {
        float a = random(TWO_PI), r = rad * sqrt(random(1)) * random(0.4, 1);
        float x = cx + cos(a) * r, z = cz + sin(a) * r * 0.8;
        float h = random(hMin, hMax);
        sprites.add(new Sprite(img, x, -groundAt(x, z) + 4, z, h * img.width / img.height, h, sway));
      }
    }
  }

  // 草花などの板を、地面に沿ってばらまく
  void scatter(String texName, int n, float x0, float z0, float x1, float z1, float hMin, float hMax, float sway) {
    PImage img = tex(texName);
    for (int i = 0; i < n; i++) {
      float x = random(x0, x1), z = random(z0, z1);
      float h = random(hMin, hMax);
      sprites.add(new Sprite(img, x, -groundAt(x, z) + 4, z, h * img.width / img.height, h, sway));
    }
  }
}

// ------------------------------------------------------------
// Sprite：いつも視点のほうを向く板（縦の軸まわりだけ回る）。切り抜きの画像を貼る
// ------------------------------------------------------------
class Sprite implements Comparable<Sprite> {
  PImage img;
  float x, y, z, w, h, sway, phase;
  float dist;
  boolean flip;

  Sprite(PImage img, float x, float y, float z, float w, float h, float sway) {
    this.img = img;
    this.x = x; this.y = y; this.z = z;
    this.w = w; this.h = h; this.sway = sway;
    phase = random(TWO_PI);
    flip = random(1) < 0.5;
  }

  int compareTo(Sprite o) { return Float.compare(o.dist, dist); }  // 遠い順

  void draw(PGraphics g, float t, PVector eye) {
    float dx = eye.x - x, dz = eye.z - z;
    float len = max(1, sqrt(dx * dx + dz * dz));
    float rx = -dz / len * w / 2, rz = dx / len * w / 2;     // 板の右向き（視線に垂直）
    float sx = sway * sin(t * 1.7 + phase) + sway * 0.4 * sin(t * 3.1 + phase * 2);
    // 法線：上向きと視点向きを混ぜる（草花は空からの光で明るく見える）
    PVector n = new PVector(dx / len * 0.5, -1, dz / len * 0.5).normalize();
    float u0 = flip ? 1 : 0, u1 = flip ? 0 : 1;
    g.beginShape(QUADS);
    g.texture(img);
    g.normal(n.x, n.y, n.z);
    g.vertex(x - rx + sx, y - h, z - rz, u0, 0);
    g.vertex(x + rx + sx, y - h, z + rz, u1, 0);
    g.vertex(x + rx, y, z + rz, u1, 1);
    g.vertex(x - rx, y, z - rz, u0, 1);
    g.endShape();
  }
}
