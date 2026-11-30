// 深度画像用の頂点シェーダー（第7回D）：カメラからの距離を、画素ごとに補間して渡す
uniform mat4 transformMatrix;
uniform mat4 modelviewMatrix;
uniform mat4 texMatrix;

attribute vec4 position;
attribute vec2 texCoord;

varying vec4 vertTexCoord;
varying float dist;

void main() {
  gl_Position = transformMatrix * position;
  vec4 ec = modelviewMatrix * position;   // 視点の座標系での位置
  dist = length(ec.xyz);                   // カメラからの距離（cm）
  vertTexCoord = texMatrix * vec4(texCoord, 1.0, 1.0);
}
