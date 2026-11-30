// 深度画像用のフラグメントシェーダー（第7回D）
//   色の代わりに「距離の逆数（1/m）」を書く。R に上位 8 ビット、G に下位 8 ビット（0〜4 /m を 16 ビットで）
//   テクスチャの透明な所（草花の板の外側）は捨てる → 形どおりの深度になる
#ifdef GL_ES
precision highp float;
#endif
#define PROCESSING_TEXTURE_SHADER

uniform sampler2D texture;
varying vec4 vertTexCoord;
varying float dist;

void main() {
  vec4 c = texture2D(texture, vertTexCoord.st);
  if (c.a < 0.45) discard;
  float inv = clamp(100.0 / dist / 4.0, 0.0, 1.0);
  float v = inv * 255.0;
  float hi = floor(v);
  gl_FragColor = vec4(hi / 255.0, fract(v), 0.0, 1.0);
}
