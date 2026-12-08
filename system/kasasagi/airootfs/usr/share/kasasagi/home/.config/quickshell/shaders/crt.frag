#version 440
// The alternate backdrops' logo (Backdrop.qml) as a phosphor tube draws it: the glow of lit shapes (the picture's
// colours are the phosphor, black is unlit glass), the beam's softness along a row, three-pixel scanlines, the red and
// blue guns a little off at the edges, a halo round everything bright and a faint flicker (it redraws 10 times a second). `pwr` is the tube's
// warm-up (0.004 a line .. 1 on), which brightens the line as it opens. The item is `pad` times the logo, so the halo
// has room; the logo is the middle 1 / pad of it.
// Rebuild: qsb --qt6 -o crt.frag.qsb crt.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // the item, in pixels
    float pad;
    float t;        // seconds, wrapped hourly
    float pwr;
    float row0;     // the item's first row, on the screen, mod 3, so the scanlines sit with the backdrop's own
};
layout(binding = 1) uniform sampler2D source;

float hash(float n) {
    return fract(sin(n * 91.345) * 47453.5453);
}

// the logo's light at an item uv, premultiplied; nothing outside the picture
vec3 lit(vec2 uv) {
    vec2 lu = (uv - 0.5) * pad + 0.5;
    if (lu.x < 0.0 || lu.x > 1.0 || lu.y < 0.0 || lu.y > 1.0)
        return vec3(0.0);
    return texture(source, lu).rgb;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 px = uv * size;
    vec2 one = 1.0 / size;
    // the guns, converging worse towards the edge
    float edge = length((uv - 0.5) * 2.0);
    float conv = (0.35 + 0.7 * edge * edge) * one.x;
    // the beam spreads along the row
    vec3 c = vec3(0.0);
    for (int i = -1; i <= 1; i++) {
        float w = i == 0 ? 0.5 : 0.25;
        float o = float(i) * 0.9 * one.x;
        c += vec3(lit(uv + vec2(o - conv, 0.0)).r, lit(uv + vec2(o, 0.0)).g, lit(uv + vec2(o + conv, 0.0)).b) * w;
    }

    // scanlines: the beam's centre bright, the gap between rows dim (every third row)
    float row = mod(floor(px.y) + row0, 3.0);
    c *= row < 1.0 ? 0.62 : 1.0;

    // the halo: the glow of the phosphor and the glass, two rings, wider along the row
    vec3 halo = vec3(0.0);
    // the ring turned a different way on every pixel, so the halo is smooth, not rippled
    float turn = fract(sin(dot(floor(px), vec2(12.9898, 78.233))) * 43758.5453) * 0.7854;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.7854 + turn;
        vec2 d = vec2(cos(a) * 1.7, sin(a));
        halo += lit(uv + d * 7.0 * one) * 0.5 + lit(uv + d * 19.0 * one) * 0.35 + lit(uv + d * 42.0 * one) * 0.15;
    }
    halo /= 8.0;
    // the glow spills into the dark, and adds little to what is already lit, so the colours stay the phosphor's own
    c += halo * 0.4 * (1.0 - 0.8 * max(c.r, max(c.g, c.b)));

    // the mains' flicker, and a hum band crawling through it
    float fl = 1.0 + 0.010 * sin(t * 4.3) + 0.008 * sin(t * 1.9 + 2.0) + 0.02 * (hash(floor(t * 5.0)) > 0.93 ? -1.0 : 0.0);
    fl *= 1.0 + 0.012 * sin(px.y * 0.012 - t * 1.3);
    c *= fl;

    // warming up: the line is a hot white, the picture opens out of it
    float hot = 1.0 - smoothstep(0.004, 0.6, pwr);
    c = mix(c, vec3(max(c.r, max(c.g, c.b))) * vec3(1.0, 0.97, 0.9) * 2.5, hot);

    float a = clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0);
    fragColor = vec4(c, a) * qt_Opacity;
}
