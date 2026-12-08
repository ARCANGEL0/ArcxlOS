#version 440
// Station rain behind windows and the bar (NIGHTBUS, Backdrop.qml): three layers of slanted streaks.
// time (s), size (px), color (alpha = strength), scale (smaller drops for a small surface),
// heavy 0..1 (downpour: a fourth layer, fewer dry columns).
// Rebuild: qsb --qt6 -o rain.frag.qsb rain.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;
    vec4 color;
    vec4 color2;    // unused here; every weather shader takes the same properties
    float slant;    // x per y: the wind
    float scale;
    float heavy;    // 0 light rain, 1 a downpour
};

float hash(float n) {
    return fract(sin(n * 127.1) * 43758.5453);
}

// one layer: columns `gap` px apart, drops `period` px apart along each column, falling `speed` px/s
float layer(vec2 p, float gap, float period, float speed, float len, float width, float seed) {
    p.x += p.y * slant;
    float col = floor(p.x / gap);
    float r = hash(col + seed);
    float r2 = hash(col * 1.7 + seed + 11.0);
    if (r2 < mix(0.45, 0.1, heavy))
        return 0.0;                                   // this column is dry for now
    float dx = abs(fract(p.x / gap) - 0.5) * gap;     // px from the column's centre
    float y = fract((p.y + r * period) / period - time * speed * (0.8 + 0.4 * r) / period);
    float l = len * (0.7 + 0.6 * r2) * (1.0 + 0.4 * heavy) / period;   // the streak, as a share of the period
    if (y > l)
        return 0.0;
    float along = y / l;                              // 0 at the tail (top), 1 at the head (bottom)
    float across = 1.0 - smoothstep(0.0, width * (1.0 + 0.6 * heavy), dx);
    return across * along * along;
}

void main() {
    vec2 p = qt_TexCoord0 * size / scale;
    // streak widths stay in real pixels whatever the scale (else a small scale thins them below a pixel)
    float a = layer(p, 23.0, 520.0, 260.0, 26.0, 0.8 / scale, 3.0) * 0.45
            + layer(p, 17.0, 640.0, 520.0, 46.0, 1.0 / scale, 17.0) * 0.7
            + layer(p, 29.0, 820.0, 900.0, 90.0, 1.3 / scale, 41.0)
            + heavy * layer(p, 13.0, 560.0, 1150.0, 110.0, 1.4 / scale, 73.0) * 0.85;
    a = clamp(a * (1.0 + 0.35 * heavy), 0.0, 1.0) * mix(color.a, min(1.0, color.a * 1.5), heavy);
    fragColor = vec4(color.rgb * a, a) * qt_Opacity;
}
