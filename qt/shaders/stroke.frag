#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// A line through three points with flat ends; the corner in the middle is filled up.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float thick;
    vec2 extent;
    vec2 a;
    vec2 b;
    vec2 c;
    vec4 tint;
};

float box(vec2 p, vec2 from, vec2 to, float more) {
    vec2 d = to - from;
    float l = max(length(d), 0.0001);
    d /= l;
    vec2 q = p - from;
    float x = dot(q, d), y = abs(dot(q, vec2(-d.y, d.x)));
    return max(max(-x, x - l - more), y - thick * 0.5);
}

void main() {
    vec2 p = qt_TexCoord0 * extent;
    float px = max(fwidth(p.x), 0.0001);
    float more = b == c ? 0.0 : thick * 0.5;
    float d = box(p, a, b, more);
    if (b != c)
        d = min(d, box(p, c, b, more));
    fragColor = vec4(tint.rgb, 1.0) * tint.a * clamp(0.5 - d / px, 0.0, 1.0) * qt_Opacity;
}
