// ============================================================
// AudioFx：音（processing.sound で、その場で作る。音の素材ファイルは使わない）
//   シャッター音：幕が開く「カシャ」と閉じる「カシャ」の間が、設定したシャッタースピードの長さになる
//   環境音：花畑＝風と鳥、駅＝夕方の虫の声と、電車が通るときの走行音・踏切の音
//   音が出せない環境でも止まらないように、失敗したら音なしで動く
// ============================================================

import processing.sound.*;

class AudioFx {
  boolean ok = false;
  WhiteNoise click;
  Env env;
  PinkNoise wind;
  LowPass windLp;
  BrownNoise rumble;
  SinOsc bird, beepOsc, cricket;
  TriOsc bell;
  float secondClickAt = -1;
  float birdT = 0, birdNext = 2, beepT = 0;
  Field cur;
  float now = 0;

  AudioFx(PApplet p) {
    try {
      click = new WhiteNoise(p);
      env = new Env(p);
      wind = new PinkNoise(p);
      windLp = new LowPass(p);
      rumble = new BrownNoise(p);
      bird = new SinOsc(p);
      beepOsc = new SinOsc(p);
      cricket = new SinOsc(p);
      bell = new TriOsc(p);
      wind.play();
      wind.amp(0);
      windLp.process(wind, 600);
      rumble.play();
      rumble.amp(0);
      bird.play();
      bird.amp(0);
      cricket.play();
      cricket.amp(0);
      cricket.freq(4300);
      bell.play();
      bell.amp(0);
      beepOsc.play();
      beepOsc.amp(0);
      beepOsc.freq(2600);
      ok = true;
    } catch (Throwable e) {
      println("音が使えません: " + e);
      ok = false;
    }
  }

  void setField(Field f) { cur = f; }

  void shutter(float seconds) {
    if (!ok) return;
    clickOnce(0.5);
    secondClickAt = now + max(0.05, min(seconds, 1.2));
  }

  void clickOnce(float level) {
    try { env.play(click, 0.001, 0.012, level, 0.04); } catch (Throwable e) { }
  }

  void beep() {
    beepT = 0.12;
  }

  void update(Field f, float t, Walker w) {
    now += 1 / max(frameRate, 1);
    if (!ok) return;
    try {
      if (secondClickAt > 0 && now >= secondClickAt) {
        clickOnce(0.35);
        secondClickAt = -1;
      }
      beepT -= 1 / max(frameRate, 1);
      beepOsc.amp(beepT > 0 ? 0.08 : 0);

      boolean meadow = f instanceof FieldMeadow;
      // 風：ゆっくり強くなったり弱くなったり
      float gust = 0.5 + 0.5 * sin(t * 0.23) * sin(t * 0.61 + 1);
      wind.amp(meadow ? 0.05 + 0.07 * gust : 0.025 + 0.02 * gust);
      windLp.freq(meadow ? 350 + 500 * gust : 260);

      // 鳥（花畑）：ときどき高い音を上下させる
      if (meadow) {
        birdT += 1 / max(frameRate, 1);
        if (birdT > birdNext) { birdT = 0; birdNext = random(1.5, 5); }
        float b = birdT < 0.6 ? birdT : -1;
        if (b >= 0) {
          float ph = (b * 8) % 1;
          bird.freq(3200 + 1300 * ph + 400 * sin(b * 60));
          bird.amp(0.025 * sin(PI * ph) * (b < 0.55 ? 1 : 0));
        } else bird.amp(0);
        cricket.amp(0);
        rumble.amp(0);
        bell.amp(0);
      } else {
        bird.amp(0);
        // 夕方の虫の声：細かく震える高い音
        float pulse = (sin(t * 52) > 0.3 ? 1 : 0) * (0.5 + 0.5 * sin(t * 1.3));
        cricket.amp(0.008 * pulse);
        FieldStation st = (FieldStation) f;
        float tz = st.trainZ(t) - 1000;           // 電車の真ん中
        float d = dist(st.TX, tz, w.pos.x, w.pos.z);
        boolean coming = st.trainZ(t) > -9400 && st.trainZ(t) < 9800;
        rumble.amp(coming ? constrain(1.4 / (1 + sq(d / 1800)), 0, 0.9) * 0.5 : 0);
        // 踏切：電車が来る前後に「カン、カン」
        float p = (t + 14) % st.PERIOD;
        boolean ring = p < 9.5;
        if (ring) {
          float k = (t * 2.2) % 1;
          bell.freq(((int) (t * 2.2)) % 2 == 0 ? 760 : 640);
          bell.amp(0.035 * max(0, 1 - k * 3));
        } else bell.amp(0);
      }
    } catch (Throwable e) {
      ok = false;
    }
  }
}
