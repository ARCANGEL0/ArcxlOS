#version 440
// Station fog behind windows (TOLUCA, Backdrop.qml): four-octave value noise drifting sideways.
// color alpha = thickest.
// Rebuild: qsb --qt6 -o fog.frag.qsb fog.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;
    vec4 color;
    vec4 color2;
    float slant;
    float scale;
};

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(13.1, 7.7);
        a *= 0.5;
    }
    return v;
}

void main() {
    vec2 p = qt_TexCoord0 * size / (420.0 * scale);
    float f = fbm(p + vec2(time * 0.035, time * 0.012)) * 0.6 + fbm(p * 1.7 - vec2(time * 0.02, 0.0)) * 0.4;
    float a = smoothstep(0.38, 0.78, f) * color.a;
    fragColor = vec4(color.rgb * a, a) * qt_Opacity;
}
