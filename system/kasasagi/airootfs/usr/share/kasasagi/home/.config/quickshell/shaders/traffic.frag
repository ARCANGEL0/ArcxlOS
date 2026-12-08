#version 440
// bartmoss city traffic (Backdrop.qml). `roads`: the street map painted once (red = px along the road mod 256,
// green = road id). Lanes light up with `down` (headlights) and `up` (taillights), 0..1.
// Rebuild: qsb --qt6 -o traffic.frag.qsb traffic.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float speed;
    float down;
    float up;
    vec4 color;
    vec4 color2;
};
layout(binding = 1) uniform sampler2D roads;

float hash(float n) {
    return fract(sin(n * 127.1) * 43758.5453);
}

// a lane's light at s px along the road: cars `sp` px apart moving `v` px/s, each a 3 px dot
float lane(float s, float sp, float v, float phase) {
    float q = fract((v * time - s) / sp + phase) * sp;   // px behind the nearest car
    return q < 3.0 ? 1.0 : 0.0;
}

void main() {
    vec4 t = texture(roads, qt_TexCoord0);
    if (t.a < 0.45) {
        fragColor = vec4(0.0);
        return;
    }
    float s = t.r / t.a * 255.0;
    float id = floor(t.g / t.a * 255.0 + 0.5);
    // each road its own gaps (dividing 256, so the count wraps cleanly) and speeds, the two ways a little different
    float h1 = hash(id), h2 = hash(id + 7.0), h3 = hash(id + 13.0);
    float sp = h1 < 0.25 ? 32.0 : h1 < 0.75 ? 64.0 : 128.0;
    float v1 = (70.0 + 150.0 * h2) * speed, v2 = (70.0 + 150.0 * h3) * speed;
    // each way of each road runs once its value passes the lane's own threshold, fading in over a short band:
    // headlights in with the download, taillights out with the upload
    float on1 = smoothstep(hash(id + 21.0) - 0.08, hash(id + 21.0), down);
    float on2 = smoothstep(hash(id + 29.0) - 0.08, hash(id + 29.0), up);
    float head = lane(s, sp, v1, h1) * on1;
    float tail = lane(256.0 - s, sp, v2, h3) * on2;
    float a = max(head * color.a, tail * color2.a) * t.a;
    vec3 rgb = head * color.a >= tail * color2.a ? color.rgb : color2.rgb;
    fragColor = vec4(rgb * a, a) * qt_Opacity;
}
