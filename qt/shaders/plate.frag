#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// Something to press, as look.gd draws it with StyleBoxFlat: in a soft theme with shade to the lower right and
// light from the upper left, each fading evenly over `reach`.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float reach;
    float shift;
    vec2 extent;        // of this item
    vec2 half_size;     // of the plate in its middle
    vec4 under;         // the card colour below the tint
    vec4 fill;
    vec4 low;
    vec4 high;
    float low_a;
    float high_a;
};

float dist(vec2 p) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * extent;
    float px = max(fwidth(p.x), 0.0001);
    float body = clamp(0.5 - dist(p) / px, 0.0, 1.0);
    vec4 c = vec4(0.0);
    if (low_a > 0.0) {
        float a = low_a * clamp(1.0 - dist(p - shift) / reach, 0.0, 1.0);
        c = vec4(low.rgb, 1.0) * a;
        c = mix(c, vec4(under.rgb, 1.0), body);
        a = high_a * clamp(1.0 - dist(p + shift) / reach, 0.0, 1.0);
        c = mix(c, vec4(high.rgb, 1.0), a);
        c = mix(c, vec4(under.rgb, 1.0), body);
    }
    fragColor = mix(c, vec4(fill.rgb, 1.0), body) * qt_Opacity;
}
