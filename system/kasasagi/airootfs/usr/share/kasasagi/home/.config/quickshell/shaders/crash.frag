#version 440
// bartmoss transition macroblocks (BlackIceFx.qml): broken cells show the frozen frame from the wrong place or
// smeared. ms = time into the transition; step changes every 32 ms so the garbage jumps.
// Phases follow BlackIceFx: freeze (runs of garbage), dead (static), recover (the cover breaking up).
// Rebuild: qsb --qt6 -o crash.frag.qsb crash.frag  (nix-shell -p qt6.qtshadertools)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 grid;        // columns, rows
    float ms;
    float step;
    float seed;
    float freezeEnd;
    float staticFrom;
    float deadEnd;
    float recoverSpan;
    float end;        // the last garbage cells are gone by here
    float redrop;     // 1 while the cover is fully back up (the rectangle in QML draws it)
    float haveFrame;  // 0 if the screen capture never arrived
    vec4 cover;
    vec4 accent;
};
layout(binding = 1) uniform sampler2D source;  // the frozen frame

float hash(float a, float b, float c) {
    return fract(sin(a * 12.9898 + b * 78.233 + c * 37.719 + seed * 4.581) * 43758.5453);
}

float easeOut(float x) {
    x = clamp(x, 0.0, 1.0);
    return 1.0 - pow(1.0 - x, 3.0);
}

// a broken cell: a piece of the frame from somewhere it shouldn't be
vec3 corrupt(vec2 cell, vec2 local, float s) {
    float h = hash(cell.x, cell.y, s + 5.0);
    if (h < 0.035)
        return accent.rgb;
    if (haveFrame < 0.5)
        return mix(cover.rgb, accent.rgb, 0.15 + 0.25 * hash(cell.y, cell.x, s));
    // displaced by a few whole cells, mostly sideways
    vec2 shift = floor(vec2((hash(cell.y, 4.0, s) - 0.5) * 14.0, (hash(cell.x, 5.0, s) - 0.5) * 4.0));
    // half of them smear their top line down the block
    if (hash(cell.x, cell.y, s + 6.0) < 0.5)
        local.y = 0.0;
    vec3 c = texture(source, (cell + shift + local) / grid).rgb;
    // decoders that lose the chroma: some come out washed or with the channels swapped
    float k = hash(cell.y, cell.x, s + 7.0);
    if (k < 0.15)
        c = c.brg;
    else if (k < 0.30)
        c = vec3(dot(c, vec3(0.3, 0.59, 0.11)));
    return c;
}

void main() {
    vec2 g = qt_TexCoord0 * grid;
    vec2 cell = floor(g);
    vec2 local = g - cell;
    float x = cell.x, y = cell.y;
    vec4 c = vec4(0.0);

    if (ms < freezeEnd) {
        // the rows that break this step: a growing share through the freeze
        float density = 0.04 + 0.36 * (ms / freezeEnd);
        if (hash(y, 0.0, step) < density) {
            float len = 2.0 + floor(hash(y, 1.0, step) * 10.0);
            float run = floor((x + floor(hash(y, 2.0, step) * 40.0)) / len);
            if (hash(y, run + 7.0, step) < 0.5)
                c = vec4(corrupt(cell, local, step), 1.0);
        }
    } else if (ms < deadEnd) {
        if (ms >= staticFrom) {
            float v = hash(x, y, step) * 0.28;
            c = vec4(v, v, v, 0.18);
        }
    } else if (redrop < 0.5) {
        float p = easeOut((ms - deadEnd) / recoverSpan);
        float streak = hash(y, floor(x / 9.0), 11.0);
        float th = 0.08 + 0.92 * (0.65 * streak + 0.35 * hash(x, y, 13.0));
        if (p < th - 0.07)
            c = vec4(cover.rgb, 1.0);
        else if (p < th)
            c = vec4(corrupt(cell, local, step), 1.0);
        else if (ms < end && hash(y, 3.0, step) < 0.05 * (1.0 - p) && hash(x, y, step + 9.0) < 0.4)
            c = vec4(corrupt(cell, local, step + 1.0), 0.8);
    }
    fragColor = vec4(c.rgb * c.a, c.a) * qt_Opacity;
}
