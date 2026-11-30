// ============================================================
// B. 夕暮れの田舎の駅
//   手前：ベンチと光る自販機／中間：ときどき通過する電車（速い）／奥：夕日と山並み、街灯
//   光：夕日＝平行光源（低く、正面から＝逆光）、空＝環境光、屋根の蛍光灯・街灯＝点光源（距離で減衰）、
//       自販機＝点光源＋自分で光る面（emissive）
//   ホームの上面の高さ y = -PH。線路は x = TX に沿って z 方向
// ============================================================

class FieldStation extends Field {
  final float PH = 90;              // ホームの高さ
  final float TX = 470;             // 線路の中心
  final float PERIOD = 42;          // 電車が来る間隔（秒）
  final float SPEED = 2300;         // 電車の速さ（cm/秒）≒ 83km/h
  Model station, bench, vending, lamp, train;
  float[][] streetLamps = { {250, -1300}, {250, -2300}, {-250, 1500} };

  FieldStation() {
    title = "夕暮れの駅";
    ev = 10;
    start.set(-60, 0, 1700);
    startYaw = 0.12;
    minX = -230; maxX = 250; minZ = -2400; maxZ = 2400;
    defaults = new int[] {3, 5, 0};          // F2.8・1/125・ISO100
    blocks.add(new float[] {-235, 180, -150, 560});    // ベンチ
    blocks.add(new float[] {-300, -260, -150, -110});  // 自販機
    for (float[] p : pillarPos()) blocks.add(new float[] {p[0] - 20, p[1] - 20, p[0] + 20, p[1] + 20});
  }

  float[][] pillarPos() { return new float[][] { {120, -650}, {120, -220}, {120, 220}, {120, 650} }; }

  float groundAt(float x, float z) {
    if (x > -300 && x < 300 && z > -2600 && z < 2600) return PH;
    return 0;
  }

  void build() {
    randomSeed(11);
    sky = skyMesh(new Mesh("b_sky"), 40000, 0.47);
    // 遠景：山並み（遠い）→ 田園と民家（近い）
    far.add(bandMesh(new Mesh("b_mountains"), 0, 0, 24000, 300, 2600, -PI, PI, 3));
    far.add(bandMesh(new Mesh("b_village"), 0, 0, 7000, 120, 900, -PI, PI, 6));   // ぐるりと 1 周（端が切れて見えないように）

    // 地面：畑（線路の向こうと駅舎の裏）
    Mesh ground = new Mesh("b_field").material(6, 3);
    // 地面は全体に 1 枚（ホームの端の先や線路の下に穴が開かないように）。少し低くして、上の砂利・ホームと重ならないように
    ground.flat(new PVector(-9000, 1, -9000), new PVector(9000, 1, -9000), new PVector(9000, 1, 9000), new PVector(-9000, 1, 9000), 0, 0, 43, 43);
    flipUp(ground);
    solid.add(ground);
    // 線路：バラスト（砂利と枕木）とレール 2 本
    Mesh ballast = new Mesh("b_ballast").material(10, 4);
    ballast.flat(new PVector(300, -2, -9000), new PVector(650, -2, -9000), new PVector(650, -2, 9000), new PVector(300, -2, 9000), 0, 0, 1.75, 90);
    flipUp(ballast);
    solid.add(ballast);
    Mesh rails = new Mesh("b_rail").material(120, 30);
    boxMesh(rails, TX - 53, -10, 0, 7, 15, 18000, 0);
    boxMesh(rails, TX + 53, -10, 0, 7, 15, 18000, 0);
    railUV(rails);
    solid.add(rails);

    // ホーム：コンクリートの箱＋上面の点字ブロック
    Mesh plat = new Mesh("b_concrete").material(12, 4);
    boxMesh(plat, 0, -PH / 2, 0, 600, PH, 5200, 200);
    solid.add(plat);
    Mesh tactile = new Mesh("b_tactile").material(25, 6);
    tactile.flat(new PVector(190, -PH - 0.6, -2600), new PVector(220, -PH - 0.6, -2600), new PVector(220, -PH - 0.6, 2600), new PVector(190, -PH - 0.6, 2600), 0, 0, 1, 173);
    flipUp(tactile);
    solid.add(tactile);

    // 駅舎・ホームの屋根・ベンチ・自販機・街灯（Blender で作った形）
    station = new Model("station");
    bench = new Model("bench");
    vending = new Model("vending");
    lamp = new Model("streetlamp");

    // 柵（切り抜きの板）：ホームの裏側の端
    Mesh fence = new Mesh("b_fence").material(30, 8);
    float fh = 105, fw = fh * tex("b_fence").width / tex("b_fence").height;
    fenceRun(fence, -298, -2600, -760, fh, fw);
    fenceRun(fence, -298, 760, 2600, fh, fw);
    cutouts.add(fence);

    // 線路の向こうの草むら（板）
    scatter("a_tuft", 110, 660, -3000, 1200, 3000, 40, 90, 3);
    cluster("a_daisy", 14, 7, 680, -2800, 1150, 2800, 120, 30, 55, 2);       // 線路わきの白い花
    scatter("a_tuft", 70, -560, -2600, -320, -760, 45, 95, 3);              // 柵の外の草むら
    scatter("a_tuft", 70, -560, 760, -320, 2600, 45, 95, 3);
    cluster("a_daisy", 8, 6, -540, -2500, -340, -800, 100, 35, 60, 2);
    cluster("a_daisy", 8, 6, -540, 800, -340, 2500, 100, 35, 60, 2);

    // 電車（1 両。原点 = 先頭の下）
    train = new Model("train");
  }

  // 上向きの面にするため、法線を -Y にそろえる（flat の回り順によっては下向きになる）
  void flipUp(Mesh m) {
    for (int i = 0; i < m.count(); i++) {
      int k = i * 8;
      m.data.set(k + 5, 0); m.data.set(k + 6, -1); m.data.set(k + 7, 0);
    }
  }

  // レールの箱の u を、長さ方向にくり返す
  void railUV(Mesh m) {
    for (int i = 0; i < m.count(); i++) {
      int k = i * 8;
      float z = m.data.get(k + 2);
      m.data.set(k + 3, z / 300.0);
    }
  }

  void fenceRun(Mesh m, float x, float z0, float z1, float h, float w) {
    for (float z = z0; z < z1; z += w) {
      float ze = min(z1, z + w);
      m.flat(new PVector(x, -PH - h, ze), new PVector(x, -PH - h, z), new PVector(x, -PH, z), new PVector(x, -PH, ze), 0, 0, (ze - z) / w, 1);
    }
  }

  // 電車の先頭の位置（z）。来ていないときは画面の外
  float trainZ(float t) {
    float p = (t + 14) % PERIOD;
    return -9500 + SPEED * p;
  }

  void lights(PGraphics g) {
    g.lightSpecular(255, 200, 150);
    // 夕日：正面の低い位置から手前へ（逆光）
    g.directionalLight(255, 150, 85, -0.28, 0.22, 1);
    g.lightSpecular(0, 0, 0);
    g.ambientLight(62, 52, 82);
    // 屋根の蛍光灯・街灯・自販機：距離で暗くなる点光源（lightFalloff は光源を作る前に書く）
    g.lightFalloff(1, 0.0015, 0.0000018);
    g.lightSpecular(200, 200, 190);
    g.pointLight(255, 245, 225, 31, -PH - 285, 0);
    for (float[] s : streetLamps) g.pointLight(255, 190, 120, s[0] + (s[0] > 0 ? -95 : 95), -PH - 480, s[1]);
    g.lightFalloff(1, 0.004, 0.00002);
    g.pointLight(200, 215, 235, -150, -PH - 120, -185);
    g.lightFalloff(1, 0, 0);
  }

  // 動かない Model もここで描く（Field の solid は Mesh のリストなので）
  void drawMoving(PGraphics g, float t) {
    g.pushMatrix();
    g.translate(0, -PH, 0);
    station.draw(g);
    g.pushMatrix();
    g.translate(-205, 0, 370);
    bench.draw(g);
    g.popMatrix();
    g.pushMatrix();
    g.translate(-255, 0, -185);
    vending.draw(g);
    g.popMatrix();
    for (float[] s : streetLamps) {
      g.pushMatrix();
      g.translate(s[0], 0, s[1]);
      if (s[0] < 0) g.rotateY(PI);
      lamp.draw(g);
      g.popMatrix();
    }
    g.popMatrix();

    float z = trainZ(t);
    if (z < -9400 || z > 9800) return;
    g.pushMatrix();
    g.translate(TX, -17, z);
    train.draw(g);
    g.popMatrix();
  }
}
