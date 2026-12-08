#version 440
// Dot-grid spectrum (ScopeViz.qml): a mirrored ribbon round a centre line with peak dots. 36 bands + 36 peaks
// in vec4s, interpolated across the dot columns here.
// Rebuild: qsb --qt6 -o scope.frag.qsb scope.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 grid;          // dot columns, dot rows (rows even)
    vec4 l0; vec4 l1; vec4 l2; vec4 l3; vec4 l4; vec4 l5; vec4 l6; vec4 l7; vec4 l8;
    vec4 p0; vec4 p1; vec4 p2; vec4 p3; vec4 p4; vec4 p5; vec4 p6; vec4 p7; vec4 p8;
    vec4 cLine; vec4 cEdge; vec4 cCore; vec4 cPeak;
};

const int N = 36;

float sampleBands(vec4 b[9], float t) {
    float x = t * float(N - 1);
    int i = int(floor(x));
    int j = min(i + 1, N - 1);
    float f = x - float(i);
    float m = (1.0 - cos(f * 3.14159265)) * 0.5;
    return mix(b[i / 4][i % 4], b[j / 4][j % 4], m);
}

void main() {
    vec4 L[9] = vec4[9](l0, l1, l2, l3, l4, l5, l6, l7, l8);
    vec4 P[9] = vec4[9](p0, p1, p2, p3, p4, p5, p6, p7, p8);

    vec2 cell = qt_TexCoord0 * grid;
    vec2 idx = floor(cell);
    vec2 local = fract(cell) - 0.5;          // -0.5..0.5 inside the dot's cell

    float t = (idx.x + 0.5) / grid.x;
    float mid = grid.y * 0.5;
    float h = floor(sampleBands(L, t) * mid + 0.5);
    float ph = floor(sampleBands(P, t) * mid + 0.5);
    // distance from the center line in dots: rows mid-1 and mid are both 0
    float d = idx.y < mid ? mid - 1.0 - idx.y : idx.y - mid;

    vec4 col = vec4(0.0);
    if (d < h)
        col = d < mid * 0.5 ? cCore : cEdge;
    else if (ph > h + 1.0 && d == ph - 1.0)
        col = cPeak;
    else if (d == 0.0)
        col = cLine;

    // round, antialiased dot (cells are a bit taller than wide, so measure in pixels)
    vec2 px = local * vec2(1.0 / fwidth(cell.x), 1.0 / fwidth(cell.y));
    float r = 0.36 * min(1.0 / fwidth(cell.x), 1.0 / fwidth(cell.y));
    float a = 1.0 - smoothstep(r - 0.6, r + 0.6, length(px));
    fragColor = col * a * qt_Opacity;
}
