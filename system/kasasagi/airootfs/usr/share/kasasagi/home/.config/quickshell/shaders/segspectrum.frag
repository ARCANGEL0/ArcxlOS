#version 440
// SIGNAL receiver spectrum (SegSpectrum.qml): columns of stacked segments lit from the floor, rounded to whole
// pixels. Up to 36 bands in vec4s.
// Rebuild: qsb --qt6 -o segspectrum.frag.qsb segspectrum.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;          // the item's size in px
    float count;        // bands (columns), 1..36
    float rowCount;     // rows (fed as reals: an int QML property arrives as 0 in a float uniform)
    float colFill;      // share of a column slot drawn (0: the slot minus 2 px)
    float gap;          // px between segments
    float unlitAlpha;
    vec4 l0; vec4 l1; vec4 l2; vec4 l3; vec4 l4; vec4 l5; vec4 l6; vec4 l7; vec4 l8;
    vec4 cLit;
    vec4 cUnlit;
};

void main() {
    vec4 L[9] = vec4[9](l0, l1, l2, l3, l4, l5, l6, l7, l8);
    vec2 p = floor(qt_TexCoord0 * size);     // this pixel, from the top left

    // the column: its slot, and the drawn part of it
    float cw = size.x / count;
    float i = min(floor(p.x / cw), count - 1.0);
    float w = colFill > 0.0 ? max(1.0, floor(cw * colFill + 0.5)) : max(1.0, floor(cw + 0.5) - 2.0);
    float x0 = floor(i * cw + (colFill > 0.0 ? (cw - w) * 0.5 : 0.0) + 0.5);
    if (p.x < x0 || p.x >= x0 + w) {
        fragColor = vec4(0.0);
        return;
    }

    // the row, counted from the floor, and whether this pixel is on its segment or in the gap above it
    float rh = size.y / rowCount;
    float r = floor((size.y - p.y - 0.5) / rh);
    float top = floor(size.y - (r + 1.0) * rh + 0.5);
    float hh = max(1.0, floor(rh + 0.5) - gap);
    if (r < 0.0 || r >= rowCount || p.y < top || p.y >= top + hh) {
        fragColor = vec4(0.0);
        return;
    }

    int k = int(i);
    int q = k / 4;
    float lv = clamp(L[q][k - q * 4], 0.0, 1.0);   // no %: GLSL 1.20 (old GL contexts) lacks it
    float on = floor(lv * rowCount + 0.5);
    vec4 c = r < on ? cLit : vec4(cUnlit.rgb, cUnlit.a * unlitAlpha);
    fragColor = vec4(c.rgb * c.a, c.a) * qt_Opacity;
}
