// ============================================================
// Kernel：3×3 の畳み込みフィルタ（第5回D 29「畳み込みフィルタ」、E 40〜41 の演習と同じ書き方）
//   出力 b(x,y) ＝ Σ K[j+1][i+1] · a(x+i, y+j)（i, j ＝ −1, 0, 1 の 9 通りの和）
//   ・結果は別の配列 dst に書く（入力を書き換えながら計算すると、計算済みの値を使ってしまう）
//   ・constrain で 0〜255 に収める。ラプラシアンなどは offset（128）を足す
//   ・端の 1 画素は計算できないので、元の値をそのまま写す
//   画素は pixels[] と同じ「1 列に並んだ配列」で扱う：(x, y) は y × 幅 ＋ x 番目（第5回E 39）
// ============================================================

// ガウシアン（平滑化）：重みの合計 1
final float[][] K_GAUSS = {
  {1/16.0, 2/16.0, 1/16.0},
  {2/16.0, 4/16.0, 2/16.0},
  {1/16.0, 2/16.0, 1/16.0}
};

// 鮮鋭化（弱め）：中心を強く、上下左右を引く。重みの合計 1
final float[][] K_SHARPEN = {
  { 0,   -0.35, 0   },
  {-0.35, 2.4, -0.35},
  { 0,   -0.35, 0   }
};

// ラプラシアン（輪郭）：ピント合わせの補助（ピーキング）に使う
final float[][] K_LAPLACIAN = {
  {0,  1, 0},
  {1, -4, 1},
  {0,  1, 0}
};

// 畳み込み本体（カラー）
void convolve(int[] src, int[] dst, int w, int h, float[][] K, float offset) {
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      int idx = y * w + x;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) {   // 端はそのまま
        dst[idx] = src[idx];
        continue;
      }
      float r = 0, g = 0, b = 0;
      for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
          int c = src[idx + j * w + i];
          float wk = K[j + 1][i + 1];
          r += wk * ((c >> 16) & 0xFF);
          g += wk * ((c >> 8) & 0xFF);
          b += wk * (c & 0xFF);
        }
      }
      int ri = (int) constrain(r + offset, 0, 255);
      int gi = (int) constrain(g + offset, 0, 255);
      int bi = (int) constrain(b + offset, 0, 255);
      dst[idx] = 0xFF000000 | (ri << 16) | (gi << 8) | bi;
    }
  }
}

// 一方向の平滑化（第5回D 30「流れるようなぼけ」）：(dx, dy) の向きに並んだ 3 画素の平均。
//   カーネルで書くと、向きの線上だけ 1/3 の 3×3 行列。step 画素おきに取ると、同じ 3 つの重みで長い線のぼけになる
//   （step を 1, 2, 4, 8… と増やしながらくり返すと、長さ 2×step 程度の手ブレの線になる）
void convolveLine(int[] src, int[] dst, int w, int h, int dx, int dy, int step) {
  int ox = dx * step, oy = dy * step;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      int idx = y * w + x;
      int x0 = constrain(x - ox, 0, w - 1), y0 = constrain(y - oy, 0, h - 1);
      int x1 = constrain(x + ox, 0, w - 1), y1 = constrain(y + oy, 0, h - 1);
      int a = src[y0 * w + x0], c = src[idx], b = src[y1 * w + x1];
      int r = (((a >> 16) & 0xFF) + ((c >> 16) & 0xFF) + ((b >> 16) & 0xFF)) / 3;
      int g = (((a >> 8) & 0xFF) + ((c >> 8) & 0xFF) + ((b >> 8) & 0xFF)) / 3;
      int bl = ((a & 0xFF) + (c & 0xFF) + (b & 0xFF)) / 3;
      dst[idx] = 0xFF000000 | (r << 16) | (g << 8) | bl;
    }
  }
}

// メディアンフィルタ（第5回D 25）：周り 9 画素の中央値。ノイズの点を消し、輪郭は残しやすい
//   （重みを掛けて足す畳み込みではないが、同じ 3×3 の近傍を使うフィルタ）
void median3(int[] src, int[] dst, int w, int h) {
  int[] rr = new int[9], gg = new int[9], bb = new int[9];
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      int idx = y * w + x;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) {
        dst[idx] = src[idx];
        continue;
      }
      int n = 0;
      for (int j = -1; j <= 1; j++)
        for (int i = -1; i <= 1; i++) {
          int c = src[idx + j * w + i];
          rr[n] = (c >> 16) & 0xFF;
          gg[n] = (c >> 8) & 0xFF;
          bb[n] = c & 0xFF;
          n++;
        }
      dst[idx] = 0xFF000000 | (med9(rr) << 16) | (med9(gg) << 8) | med9(bb);
    }
  }
}

int med9(int[] a) {
  // 9 個を小さい順に並べて 5 番目（挿入ソート）
  for (int i = 1; i < 9; i++) {
    int v = a[i], j = i - 1;
    while (j >= 0 && a[j] > v) { a[j + 1] = a[j]; j--; }
    a[j + 1] = v;
  }
  return a[4];
}

// 明るさ（輝度）だけのラプラシアン：ピーキング用。結果は絶対値（0〜）
void laplacianLuma(int[] src, float[] dst, int w, int h) {
  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      float s = 0;
      for (int j = -1; j <= 1; j++)
        for (int i = -1; i <= 1; i++) {
          float k = K_LAPLACIAN[j + 1][i + 1];
          if (k != 0) s += k * luma(src[(y + j) * w + x + i]);
        }
      dst[y * w + x] = abs(s);
    }
  }
}

float luma(int c) {
  return 0.299 * ((c >> 16) & 0xFF) + 0.587 * ((c >> 8) & 0xFF) + 0.114 * (c & 0xFF);
}

// 縦横半分の画像にする（2×2 の平均）。ぼけの段階画像（ピラミッド）を作るのに使う
int[] half(int[] src, int w, int h) {
  int w2 = max(1, w / 2), h2 = max(1, h / 2);
  int[] dst = new int[w2 * h2];
  for (int y = 0; y < h2; y++)
    for (int x = 0; x < w2; x++) {
      int x0 = min(2 * x, w - 1), x1 = min(2 * x + 1, w - 1), y0 = min(2 * y, h - 1), y1 = min(2 * y + 1, h - 1);
      int a = src[y0 * w + x0], b = src[y0 * w + x1], c = src[y1 * w + x0], d = src[y1 * w + x1];
      int r = (((a >> 16) & 0xFF) + ((b >> 16) & 0xFF) + ((c >> 16) & 0xFF) + ((d >> 16) & 0xFF)) >> 2;
      int g = (((a >> 8) & 0xFF) + ((b >> 8) & 0xFF) + ((c >> 8) & 0xFF) + ((d >> 8) & 0xFF)) >> 2;
      int bl = ((a & 0xFF) + (b & 0xFF) + (c & 0xFF) + (d & 0xFF)) >> 2;
      dst[y * w2 + x] = 0xFF000000 | (r << 16) | (g << 8) | bl;
    }
  return dst;
}
