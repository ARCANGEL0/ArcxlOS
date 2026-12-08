#version 440
// SIGNAL cover art (MediaPanel.qml) as a low-res CRT readout: blocks of `cell` px, `levels` steps per channel,
// 4x4 Bayer dither. `reveal` 0..1 scans it in from the top.
// Rebuild: qsb --qt6 -o dither.frag.qsb dither.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // the item, in pixels
    float cell;     // a dither block, in pixels
    float levels;   // steps per channel
    float reveal;   // how far down it has been drawn, 0..1
};
layout(binding = 1) uniform sampler2D source;

float bayer(vec2 p) {
    int x = int(mod(p.x, 4.0)), y = int(mod(p.y, 4.0));
    int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
    return (float(m[y * 4 + x]) + 0.5) / 16.0;
}

void main() {
    vec2 block = floor(qt_TexCoord0 * size / cell);
    vec4 c = texture(source, (block + 0.5) * cell / size);
    vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
    float steps = max(1.0, levels - 1.0);
    rgb = floor(rgb * steps + bayer(block)) / steps;
    // the scan: whole block rows, so the line steps down like the picture's own pixels
    float row = (block.y + 0.5) * cell / size.y;
    if (row > reveal)
        discard;
    float edge = 1.0 - smoothstep(0.0, 0.035, reveal - row);
    rgb = mix(rgb, vec3(1.0), edge * step(reveal, 0.999) * 0.85);
    fragColor = vec4(clamp(rgb, 0.0, 1.0) * c.a, c.a) * qt_Opacity;
}
