// ============================================================
// Walker：散策する人（一人称の視点）
//   camera(視点, 注視点, 上向き) と perspective(視野角, 縦横比, near, far) で見え方を決める（第3回）
// ============================================================

class Walker {
  PVector pos = new PVector();   // 足もと
  float yaw, pitch;              // 向き（yaw：左右、pitch：上下。上を見ると正）
  float eyeH = 158;
  float bob = 0;
  boolean fw, bk, lf, rt, run;
  PVector target;                // クリックした地面（そこまで歩く）
  float markT = 0;

  void placeAt(Field f) {
    pos.set(f.start.x, -f.groundAt(f.start.x, f.start.z), f.start.z);
    yaw = f.startYaw;
    pitch = 0.02;
  }

  PVector eye() {
    return new PVector(pos.x, pos.y - eyeH + sin(bob) * 1.6, pos.z);
  }

  PVector forward() {
    return new PVector(sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch));
  }

  PVector right() {
    return new PVector(cos(yaw), 0, sin(yaw));
  }

  void look(int dx, int dy, float focal) {
    float k = 0.0022 * 50 / max(focal, 24);   // 望遠ほどゆっくり
    yaw += dx * k;
    pitch = constrain(pitch - dy * k, -1.2, 1.2);
  }

  void update(float dt, Field f) {
    float sp = (run ? 420 : 190) * dt;
    PVector mv = new PVector();
    PVector fw2 = new PVector(sin(yaw), 0, -cos(yaw));
    if (fw) mv.add(fw2);
    if (bk) mv.sub(fw2);
    if (rt) mv.add(right());
    if (lf) mv.sub(right());
    if (fw || bk || lf || rt) target = null;
    if (target != null) {
      PVector d = new PVector(target.x - pos.x, 0, target.z - pos.z);
      if (d.mag() < 15) target = null;
      else {
        mv = d;
        // 歩く向きへ少しずつ向く
        float want = atan2(d.x, -d.z);
        float diff = atan2(sin(want - yaw), cos(want - yaw));
        yaw += diff * min(1, dt * 2.5);
      }
    }
    markT += dt;
    if (mv.mag() > 0) {
      mv.normalize().mult(sp);
      PVector prev = pos.copy();
      PVector next = PVector.add(pos, mv);
      f.clampWalk(next, prev);
      if (target != null && PVector.dist(next, prev) < sp * 0.3) target = null;   // 柵などで進めない
      pos.set(next.x, -f.groundAt(next.x, next.z), next.z);
      bob += dt * (run ? 13 : 8.5);
    }
  }

  // 画面の (mx, my) から視線を伸ばし、地面と交わる点を探す（50° の視野角の散策画面）
  PVector pickGround(float mx, float my, Field f) {
    float fv = radians(50) / 2, asp = (float) width / height;
    float nx = (mx - width / 2.0) / (width / 2.0), ny = (height / 2.0 - my) / (height / 2.0);
    PVector fwd = forward(), r = right(), up = fwd.cross(r).normalize();
    PVector d = PVector.add(fwd, PVector.mult(r, nx * tan(fv) * asp)).add(PVector.mult(up, ny * tan(fv))).normalize();
    PVector e = eye();
    for (float t = 30; t < 6000; t += 15) {
      PVector p = PVector.add(e, PVector.mult(d, t));
      if (p.y >= -f.groundAt(p.x, p.z)) return p;
    }
    return null;
  }

  void walkTo(PVector p, Field f) {
    if (p == null) return;
    PVector q = p.copy();
    f.clampWalk(q, q.copy());
    target = new PVector(q.x, -f.groundAt(q.x, q.z), q.z);
    markT = 0;
  }

  // 行き先の印（地面に広がる輪）
  void drawTarget(PGraphics g) {
    if (target == null) return;
    g.pushStyle();
    g.noLights();
    g.noFill();
    float a = 1 - (markT % 1.2) / 1.2;
    g.stroke(255, 255 * a);
    g.strokeWeight(3);
    g.pushMatrix();
    g.translate(target.x, target.y - 3, target.z);
    g.rotateX(HALF_PI);
    g.ellipse(0, 0, 40 + 50 * (1 - a), 40 + 50 * (1 - a));
    g.popMatrix();
    g.popStyle();
  }

  void applyCamera(PGraphics pg, float fovYdeg, float aspect) {
    PVector e = eye(), c = PVector.add(e, forward());
    pg.camera(e.x, e.y, e.z, c.x, c.y, c.z, 0, 1, 0);
    pg.perspective(radians(fovYdeg), aspect, 4, 90000);
  }

  void keyPressed() { setKey(true); }
  void keyReleased() { setKey(false); }

  void setKey(boolean on) {
    char k = Character.toLowerCase(key);
    if (k == 'w' || keyCode == UP && mode == WALK) fw = on;
    if (k == 's' || keyCode == DOWN && mode == WALK) bk = on;
    if (k == 'a' || keyCode == LEFT && mode == WALK) lf = on;
    if (k == 'd' || keyCode == RIGHT && mode == WALK) rt = on;
    if (keyCode == SHIFT) run = on;
  }
}
