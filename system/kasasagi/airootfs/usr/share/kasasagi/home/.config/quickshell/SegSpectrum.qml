import QtQuick

// Signalis receiver spectrum, drawn by shaders/segspectrum.frag; QML only packs the levels, four per vec4.
// Up to 36 bands.
ShaderEffect {
    id: root
    property var levels: []
    property real maxLevel: 16
    property int rows: 14
    // drawn share of each column slot
    property real colFill: 0
    property int rowGap: 2
    property color lit: Theme.fg
    property color unlit: Theme.border
    property real unlitAlpha: 0.45

    fragmentShader: Qt.resolvedUrl("shaders/segspectrum.frag.qsb")
    visible: count > 0

    // levels i*4 .. i*4+3, 0..1
    function quad(i) {
        const l = levels ?? [], m = maxLevel > 0 ? maxLevel : 1;
        return Qt.vector4d((l[i * 4] ?? 0) / m, (l[i * 4 + 1] ?? 0) / m, (l[i * 4 + 2] ?? 0) / m, (l[i * 4 + 3] ?? 0) / m);
    }

    property point size: Qt.point(width, height)
    property real count: Math.min(36, levels?.length ?? 0)
    // floats on purpose: int properties arrive in float uniforms as 0
    property real rowCount: rows
    property real gap: rowGap
    property vector4d l0: quad(0)
    property vector4d l1: quad(1)
    property vector4d l2: quad(2)
    property vector4d l3: quad(3)
    property vector4d l4: quad(4)
    property vector4d l5: quad(5)
    property vector4d l6: quad(6)
    property vector4d l7: quad(7)
    property vector4d l8: quad(8)
    property color cLit: lit
    property color cUnlit: unlit
}
