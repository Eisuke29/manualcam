// ============================================================
// Mesh：頂点（位置・テクスチャ座標 u,v・法線）と三角形のリストで形を持つ
//   描くときは beginShape(TRIANGLES) → texture(画像) → normal() → vertex(x, y, z, u, v)（第6回D・C）
//   最初の 1 回だけ createShape() の中で組み立てて保存し、以後は shape() で描き直す（速くするため）
//   材質（fill・specular・shininess・emissive）もここで決める（第6回C 27「材質の設定」）
// ============================================================

HashMap<String, PImage> texCache = new HashMap<String, PImage>();

// data/tex/ の画像を読み込む（同じ名前は 1 回だけ）
PImage tex(String name) {
  PImage im = texCache.get(name);
  if (im == null) {
    im = loadImage("tex/" + name + (name.startsWith("@") ? "" : (fileExists("tex/" + name + ".png") ? ".png" : ".jpg")));
    if (im == null) {
      println("テクスチャがない: " + name);
      im = createImage(4, 4, RGB);
      im.loadPixels();
      java.util.Arrays.fill(im.pixels, color(255, 0, 255));
      im.updatePixels();
    }
    texCache.put(name, im);
  }
  return im;
}

boolean fileExists(String rel) {
  return new java.io.File(dataPath(rel)).exists();
}

// 色を付けるだけの面にも texture() を使うため、白い 4×4 画像を用意しておく
PImage whiteTex() {
  PImage im = texCache.get("@white");
  if (im == null) {
    im = createImage(4, 4, ARGB);
    im.loadPixels();
    java.util.Arrays.fill(im.pixels, 0xFFFFFFFF);
    im.updatePixels();
    texCache.put("@white", im);
  }
  return im;
}

class Mesh {
  PImage img;
  FloatList data = new FloatList();   // 1 頂点 = x, y, z, u, v, nx, ny, nz
  IntList tris = new IntList();
  int tint = color(255);
  float spec = 0, shine = 1;
  int emis = color(0);
  PShape baked;

  Mesh(PImage img) { this.img = img; }
  Mesh(String texName) { this(tex(texName)); }

  Mesh tint(int c) { tint = c; return this; }
  Mesh material(float specular, float shininess) { spec = specular; shine = shininess; return this; }
  Mesh emissive(int c) { emis = c; return this; }

  int count() { return data.size() / 8; }

  int v(float x, float y, float z, float u, float vv, float nx, float ny, float nz) {
    data.append(new float[] {x, y, z, u, vv, nx, ny, nz});
    baked = null;
    return count() - 1;
  }

  void tri(int a, int b, int c) {
    tris.append(a); tris.append(b); tris.append(c);
  }

  // 四角形 a b c d（回り順どおり）を 2 枚の三角形に
  void quad(int a, int b, int c, int d) {
    tri(a, b, c);
    tri(a, c, d);
  }

  // 4 点で平らな四角形を足す。法線は (p1−p0)×(p3−p0)。u,v は p0 が (u0,v0)、p2 が (u1,v1)
  void flat(PVector p0, PVector p1, PVector p2, PVector p3, float u0, float v0, float u1, float v1) {
    PVector n = PVector.sub(p1, p0).cross(PVector.sub(p3, p0)).normalize();
    int a = v(p0.x, p0.y, p0.z, u0, v0, n.x, n.y, n.z);
    int b = v(p1.x, p1.y, p1.z, u1, v0, n.x, n.y, n.z);
    int c = v(p2.x, p2.y, p2.z, u1, v1, n.x, n.y, n.z);
    int d = v(p3.x, p3.y, p3.z, u0, v1, n.x, n.y, n.z);
    quad(a, b, c, d);
  }

  PShape bake() {
    PShape s = createShape();
    s.beginShape(TRIANGLES);
    s.noStroke();
    s.texture(img);
    s.fill(tint);
    s.tint(tint);   // テクスチャを貼った形の色は fill ではなく tint で決まる
    s.specular(spec, spec, spec);
    s.shininess(shine);
    s.emissive(emis);
    for (int i = 0; i < tris.size(); i++) {
      int k = tris.get(i) * 8;
      s.normal(data.get(k + 5), data.get(k + 6), data.get(k + 7));
      s.vertex(data.get(k), data.get(k + 1), data.get(k + 2), data.get(k + 3), data.get(k + 4));
    }
    s.endShape();
    return s;
  }

  void draw(PGraphics pg) {
    if (baked == null) baked = bake();
    pg.shape(baked);
  }
}

// ------------------------------------------------------------
// 形を作る関数
// ------------------------------------------------------------

// 直方体（中心 cx,cy,cz、大きさ w×h×d）。tile = テクスチャ 1 枚の大きさ（cm）。0 なら各面に 1 枚
Mesh boxMesh(Mesh m, float cx, float cy, float cz, float w, float h, float d, float tile) {
  float x0 = cx - w / 2, x1 = cx + w / 2, y0 = cy - h / 2, y1 = cy + h / 2, z0 = cz - d / 2, z1 = cz + d / 2;
  float tw = tile > 0 ? w / tile : 1, th = tile > 0 ? h / tile : 1, td = tile > 0 ? d / tile : 1;
  m.flat(new PVector(x0, y0, z1), new PVector(x1, y0, z1), new PVector(x1, y1, z1), new PVector(x0, y1, z1), 0, 0, tw, th); // +Z
  m.flat(new PVector(x1, y0, z0), new PVector(x0, y0, z0), new PVector(x0, y1, z0), new PVector(x1, y1, z0), 0, 0, tw, th); // -Z
  m.flat(new PVector(x1, y0, z1), new PVector(x1, y0, z0), new PVector(x1, y1, z0), new PVector(x1, y1, z1), 0, 0, td, th); // +X
  m.flat(new PVector(x0, y0, z0), new PVector(x0, y0, z1), new PVector(x0, y1, z1), new PVector(x0, y1, z0), 0, 0, td, th); // -X
  m.flat(new PVector(x0, y0, z0), new PVector(x1, y0, z0), new PVector(x1, y0, z1), new PVector(x0, y0, z1), 0, 0, tw, td); // 上（-Y）
  m.flat(new PVector(x0, y1, z1), new PVector(x1, y1, z1), new PVector(x1, y1, z0), new PVector(x0, y1, z0), 0, 0, tw, td); // 下
  return m;
}

// 角柱・角錐台（底の中心 cx,cy,cz、半径 r0→r1、高さ h は上向き）。側面だけ。頂点の法線は外向き＝なめらか（第6回C 31 normal()）
Mesh prismMesh(Mesh m, float cx, float cy, float cz, int sides, float r0, float r1, float h, float tileU, float tileV, boolean smooth) {
  float slope = (r0 - r1) / h;
  for (int i = 0; i < sides; i++) {
    float a0 = TWO_PI * i / sides, a1 = TWO_PI * (i + 1) / sides;
    float u0 = tileU * i / sides, u1 = tileU * (i + 1) / sides;
    PVector n0 = new PVector(cos(a0), -slope, sin(a0)).normalize();
    PVector n1 = new PVector(cos(a1), -slope, sin(a1)).normalize();
    if (!smooth) {
      float am = (a0 + a1) / 2;
      n0 = n1 = new PVector(cos(am), -slope, sin(am)).normalize();
    }
    int a = m.v(cx + r0 * cos(a0), cy, cz + r0 * sin(a0), u0, tileV, n0.x, n0.y, n0.z);
    int b = m.v(cx + r0 * cos(a1), cy, cz + r0 * sin(a1), u1, tileV, n1.x, n1.y, n1.z);
    int c = m.v(cx + r1 * cos(a1), cy - h, cz + r1 * sin(a1), u1, 0, n1.x, n1.y, n1.z);
    int d = m.v(cx + r1 * cos(a0), cy - h, cz + r1 * sin(a0), u0, 0, n0.x, n0.y, n0.z);
    m.quad(a, b, c, d);   // 外から見た回り順（表＝外向き）
  }
  return m;
}

// 楕円体（中心 0、半径 rx,ry,rz）。u,v は球面の経度・緯度。頂点の法線で、なめらかに見せる
Mesh ellipsoidMesh(Mesh m, float rx, float ry, float rz, int seg, float tileU, float tileV) {
  int rows = seg / 2;
  int base = m.count();
  for (int j = 0; j <= rows; j++) {
    float th = PI * j / rows;
    for (int i = 0; i <= seg; i++) {
      float ph = TWO_PI * i / seg;
      float x = sin(th) * cos(ph), y = -cos(th), z = sin(th) * sin(ph);
      PVector n = new PVector(x / rx, y / ry, z / rz).normalize();
      m.v(x * rx, y * ry, z * rz, tileU * i / seg, tileV * j / rows, n.x, n.y, n.z);
    }
  }
  for (int j = 0; j < rows; j++)
    for (int i = 0; i < seg; i++) {
      int a = base + j * (seg + 1) + i;
      int b = a + seg + 1;
      m.quad(a, a + 1, b + 1, b);
    }
  return m;
}

// 空のドーム：内側から見る球。正距円筒の画像の経度 u・緯度 v をそのまま貼る。uOffset で太陽の向きを合わせる
Mesh skyMesh(Mesh m, float r, float uOffset) {
  int seg = 48, rows = 24;
  for (int j = 0; j <= rows; j++) {
    float th = PI * j / rows;
    for (int i = 0; i <= seg; i++) {
      float ph = TWO_PI * i / seg;
      float x = sin(th) * sin(ph), y = -cos(th), z = -sin(th) * cos(ph);
      m.v(x * r, y * r, z * r, (float) i / seg + uOffset, (float) j / rows, -x, -y, -z);
    }
  }
  for (int j = 0; j < rows; j++)
    for (int i = 0; i < seg; i++) {
      int a = j * (seg + 1) + i, b = a + seg + 1;
      m.quad(a, b, b + 1, a + 1);
    }
  return m;
}

// 遠景の帯：中心 (cx,cz) まわりの円筒の内側に、切り抜き画像を並べる（a0〜a1 の角度に repeat 回）
Mesh bandMesh(Mesh m, float cx, float cz, float r, float yBottom, float h, float a0, float a1, float repeat) {
  int seg = 64;
  for (int i = 0; i <= seg; i++) {
    float a = lerp(a0, a1, (float) i / seg);
    float x = cx + r * sin(a), z = cz - r * cos(a);
    float u = repeat * i / seg;
    m.v(x, yBottom - h, z, u, 0, -sin(a), 0, cos(a));
    m.v(x, yBottom, z, u, 1, -sin(a), 0, cos(a));
  }
  for (int i = 0; i < seg; i++) m.quad(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1);
  return m;
}

// 高さのある地面：fn(x, z) が地面の高さ（上向き＝正の値）。頂点の法線は近くの高さの差から求める
interface HeightFn { float at(float x, float z); }

Mesh terrainMesh(Mesh m, float x0, float z0, float x1, float z1, int nx, int nz, float tile, HeightFn fn) {
  int base = m.count();
  float e = 20;
  for (int j = 0; j <= nz; j++)
    for (int i = 0; i <= nx; i++) {
      float x = lerp(x0, x1, (float) i / nx), z = lerp(z0, z1, (float) j / nz);
      float hgt = fn.at(x, z);
      PVector n = new PVector(fn.at(x - e, z) - fn.at(x + e, z), -2 * e, fn.at(x, z - e) - fn.at(x, z + e)).normalize();
      // y は下向きが正なので、高さ h は y = -h。法線も上向き（-Y）
      m.v(x, -hgt, z, x / tile, z / tile, n.x, n.y, n.z);
    }
  for (int j = 0; j < nz; j++)
    for (int i = 0; i < nx; i++) {
      int a = base + j * (nx + 1) + i, b = a + nx + 1;
      m.quad(a, a + 1, b + 1, b);   // 上から見た回り順（表＝上向き）
    }
  return m;
}

// ------------------------------------------------------------
// Model：Blender で作った形（OBJ）を自分で読み込む
//   OBJ の v（位置）・vt（u,v）・vn（法線）・f（三角形）・usemtl（材質＝テクスチャ名）を読み、
//   材質ごとの Mesh（頂点リスト）にして、beginShape(TRIANGLES)＋texture()＋normal()＋vertex() で描く
//   材質名："a_wool" → テクスチャ、"名前#rrggbb" → テクスチャに色を掛ける、"@c_rrggbb" → 色だけ、"@emit_rrggbb" → 自分で光る
// ------------------------------------------------------------
class Model {
  ArrayList<Mesh> parts = new ArrayList<Mesh>();

  Model(String name) {
    String[] lines = loadStrings("models/" + name + ".obj");
    ArrayList<float[]> vs = new ArrayList<float[]>(), vts = new ArrayList<float[]>(), vns = new ArrayList<float[]>();
    Mesh cur = null;
    for (String ln : lines) {
      String[] w = splitTokens(ln);
      if (w.length == 0) continue;
      if (w[0].equals("v")) vs.add(new float[] {float(w[1]), float(w[2]), float(w[3])});
      else if (w[0].equals("vt")) vts.add(new float[] {float(w[1]), float(w[2])});
      else if (w[0].equals("vn")) vns.add(new float[] {float(w[1]), float(w[2]), float(w[3])});
      else if (w[0].equals("usemtl")) { cur = materialMesh(w[1]); parts.add(cur); }
      else if (w[0].equals("f") && cur != null) {
        int[] ids = new int[3];
        for (int k = 0; k < 3; k++) {
          String[] t = split(w[k + 1], '/');
          float[] p = vs.get(int(t[0]) - 1), uv = vts.get(int(t[1]) - 1), n = vns.get(int(t[2]) - 1);
          ids[k] = cur.v(p[0], p[1], p[2], uv[0], uv[1], n[0], n[1], n[2]);
        }
        cur.tri(ids[0], ids[2], ids[1]);   // 座標の向きを変える（y・z を入れ替える）と回り順が逆になるので戻す
      }
    }
  }

  Mesh materialMesh(String m) {
    String base = m, tint = null;
    if (m.contains("#")) { base = m.substring(0, m.indexOf('#')); tint = m.substring(m.indexOf('#') + 1); }
    Mesh me;
    if (base.startsWith("@c_")) {
      me = new Mesh(whiteTex()).tint(hexColor(base.substring(3)));
      me.material(25, 6);
    } else if (base.startsWith("@emit_")) {
      int c = hexColor(base.substring(6));
      me = new Mesh(whiteTex()).tint(color(30)).emissive(c);
    } else {
      me = new Mesh(base);
      if (tint != null) me.tint(hexColor(tint));
      float[] sp = shine(base);
      me.material(sp[0], sp[1]);
    }
    return me;
  }

  // 材質ごとのツヤ（specular の強さ, shininess）
  float[] shine(String base) {
    if (base.startsWith("b_train")) return new float[] {70, 16};
    if (base.equals("b_vending")) return new float[] {90, 24};
    if (base.equals("b_pillar")) return new float[] {30, 8};
    if (base.equals("b_roof")) return new float[] {35, 8};
    if (base.equals("a_windmill_window")) return new float[] {25, 10};
    return new float[] {8, 3};
  }

  int hexColor(String h) { return 0xFF000000 | unhex(h); }

  void draw(PGraphics pg) {
    for (Mesh m : parts) m.draw(pg);
  }
}
