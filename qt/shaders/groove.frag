#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// Shade along the upper left edge, light along the lower right, each blending into the floor.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 extent;
    vec4 floor_c;
    vec4 shade;
    vec4 light;
};

float dist(vec2 p, vec2 half_size, float r) {
    vec2 q = abs(p) - half_size + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * extent, h = extent * 0.5;
    float px = max(fwidth(p.x), 0.0001);
    float r = min(radius, min(h.x, h.y));
    float d = dist(p, h, r);
    // The inner shapes: 7 in from the upper left, 5 in from the lower right.
    float a = dist(p - vec2(3.5), h - vec2(3.5), max(r - 3.5, 0.0));
    float b = dist(p + vec2(2.5), h - vec2(2.5), max(r - 2.5, 0.0));
    float ka = a > 0.0 ? clamp(a / max(a - d, 0.001), 0.0, 1.0) : 0.0;
    float kb = b > 0.0 ? clamp(b / max(b - d, 0.001), 0.0, 1.0) : 0.0;
    vec3 c = mix(floor_c.rgb, shade.rgb, ka);
    c = mix(c, light.rgb, kb * 0.8);
    fragColor = vec4(c, 1.0) * clamp(0.5 - d / px, 0.0, 1.0) * qt_Opacity;
}
