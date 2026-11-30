// ============================================================
// A. 花畑と風車の丘（夏の昼下がり）
//   手前：ルピナス・マーガレット・草むら（板）／中間：草をはむ羊（動く）／奥：回る風車と森
//   光：太陽＝平行光源（directionalLight）＋空の明るさ＝環境光（ambientLight）
// ============================================================

class FieldMeadow extends Field {
  final float WX = 600, WZ = -2600;          // 風車の位置
  float wy;                                  // 風車の足もとの高さ（y）
  Model windmill, sails, sheepBody, sheepHead, sheepLeg;
  Sheep[] sheep;

  FieldMeadow() {
    title = "花畑の丘";
    ev = 14;
    start.set(0, 0, 900);
    startYaw = 0;
    minX = -1800; maxX = 2000; minZ = -1900; maxZ = 1600;
    defaults = new int[] {8, 4, 0};          // F8・1/250・ISO100
  }

  float groundAt(float x, float z) {
    float slope = 0.05 * constrain(-(z + 200), 0, 2800);
    float d = dist(x, z, WX, WZ);
    float mound = 260 * smooth01(1 - d / 1300);
    float wave = 35 * sin(x / 900.0 + 1) * cos(z / 1150.0);
    float r = dist(x, z, 0, -1000);
    float edge = 320 * smooth01((r - 3800) / 1800);
    return slope + mound + wave + edge;
  }

  float smooth01(float v) {
    v = constrain(v, 0, 1);
    return v * v * (3 - 2 * v);
  }

  void build() {
    randomSeed(7);
    sky = skyMesh(new Mesh("a_sky"), 40000, 0.5);

    // 遠くの森：地面の高さに沿わせた円筒の帯
    far.add(groundBand(new Mesh("a_treeline"), 0, -1000, 5300, 1700, 6, 260));   // 下を地面に埋めて、すき間が見えないように

    // 丘の地面
    HeightFn hf = new HeightFn() { public float at(float x, float z) { return groundAt(x, z); } };
    solid.add(terrainMesh(new Mesh("a_grass").material(10, 4), -7000, -7000, 7000, 7000, 70, 70, 260, hf));

    // 風車（Blender で作った形）。足もとを地面に合わせる
    wy = -groundAt(WX, WZ) + 15;
    windmill = new Model("windmill");
    sails = new Model("windmill_sails");

    // 羊（胴・頭・脚。頭は首の付け根、脚は付け根を関節にして動かす）
    sheepBody = new Model("sheep_body");
    sheepHead = new Model("sheep_head");
    sheepLeg = new Model("sheep_leg");
    sheep = new Sheep[] {
      new Sheep(-150, -1250, 260, 0.09, 0),
      new Sheep(420, -1550, 200, -0.07, 2),
      new Sheep(-750, -820, 230, 0.06, 4)
    };

    // 木（板）
    tree(-1500, -350, 1300);
    tree(-2700, -3300, 1500);
    tree(2400, -3700, 1400);
    tree(3300, -1600, 1200);
    tree(-3400, -1500, 1300);
    tree(1600, 2600, 1300);
    tree(-1900, 2900, 1400);

    // 草花：群れで植える。手前（足もと〜10m）は密に、奥はまばらに
    scatter("a_tuft", 240, -1900, -1500, 2100, 1700, 50, 105, 5);
    cluster("a_lupine", 30, 7, -1700, -400, 1900, 1500, 300, 55, 150, 4);     // ルピナスの群れ（高さをばらつかせる）
    cluster("a_lupine", 8, 14, -900, 300, 900, 1500, 260, 80, 140, 4);        // 足もとの近くに多め
    cluster("a_daisy", 26, 12, -1700, -600, 1900, 1600, 200, 36, 66, 3);      // マーガレットの群れ
    cluster("a_lupine", 18, 5, -1800, -2100, 2000, -500, 380, 55, 135, 4);    // 奥（羊のまわり）
    cluster("a_daisy", 14, 8, -1800, -2100, 2000, -500, 260, 40, 60, 3);
  }

  void tree(float x, float z, float h) {
    PImage img = tex("a_tree");
    sprites.add(new Sprite(img, x, -groundAt(x, z) + 30, z, h * img.width / img.height, h, 6));
  }

  Mesh groundBand(Mesh m, float cx, float cz, float r, float h, float repeat, float sink) {
    int seg = 96;
    for (int i = 0; i <= seg; i++) {
      float a = TWO_PI * i / seg;
      float x = cx + r * sin(a), z = cz - r * cos(a);
      float yb = -groundAt(x, z) + sink;
      m.v(x, yb - h, z, repeat * i / seg, 0, -sin(a), 0, cos(a));
      m.v(x, yb, z, repeat * i / seg, 1, -sin(a), 0, cos(a));
    }
    for (int i = 0; i < seg; i++) m.quad(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1);
    return m;
  }

  // 太陽は見ている人の左うしろの上。光は右・下・奥へ進む
  void lights(PGraphics g) {
    g.lightSpecular(90, 88, 80);
    g.directionalLight(255, 242, 220, 0.35, 0.78, -0.52);
    g.ambientLight(78, 90, 110);
  }

  void drawMoving(PGraphics g, float t) {
    // 風車：塔は動かないが、羽根といっしょに置く（羽根は軸＝(0, -1275, 280) を中心に時間で回す）
    g.pushMatrix();
    g.translate(WX, wy, WZ);
    windmill.draw(g);
    g.translate(0, -1275, 280);
    g.rotateZ(t * TWO_PI * 0.3);
    sails.draw(g);
    g.popMatrix();

    for (Sheep s : sheep) s.draw(g, t);
  }

  // ---- 羊 1 頭：円を描いてゆっくり歩き、ときどき頭を下げて草をはむ ----
  class Sheep {
    float cx, cz, r, w, ph;
    Sheep(float cx, float cz, float r, float w, float ph) { this.cx = cx; this.cz = cz; this.r = r; this.w = w; this.ph = ph; }

    void draw(PGraphics g, float t) {
      // 歩く速さは「歩く → 止まって食べる」をくり返す
      float walk = t * w + 0.6 * sin(t * 0.21 + ph) * abs(w) / 0.08;
      float speed = w + 0.6 * 0.21 * cos(t * 0.21 + ph) * abs(w) / 0.08;
      float a = walk + ph;
      float x = cx + r * cos(a), z = cz + r * sin(a);
      float dx = -sin(a) * speed, dz = cos(a) * speed;
      float heading = atan2(dx, dz);
      float gait = abs(speed) > 0.02 ? 1 : 0;
      float graze = constrain(1 - abs(speed) * 25, 0, 1);

      g.pushMatrix();
      g.translate(x, -groundAt(x, z) + 2, z);
      g.rotateY(heading);
      g.translate(0, -sin(t * 7) * 1.2 * gait, 0);
      sheepBody.draw(g);
      // 頭：首の付け根（0, -88, 55）を関節にして、草を食べるときに下げる
      g.pushMatrix();
      g.translate(0, -88, 55);
      g.rotateX(-lerp(-0.05, 0.75, graze) - 0.06 * sin(t * 2 + ph));   // rotateX が負 = 鼻先が下がる
      sheepHead.draw(g);
      g.popMatrix();
      // 脚：付け根を関節に、前後に振る（OBJ は左前の脚の付け根が原点）
      float[][] hip = { {14, 30}, {-14, 30}, {14, -34}, {-14, -34} };
      for (int i = 0; i < 4; i++) {
        g.pushMatrix();
        g.translate(hip[i][0], -56, hip[i][1]);
        g.rotateX(0.32 * sin(t * 7 + (i == 0 || i == 3 ? 0 : PI)) * gait);
        sheepLeg.draw(g);
        g.popMatrix();
      }
      g.popMatrix();
    }
  }
}
