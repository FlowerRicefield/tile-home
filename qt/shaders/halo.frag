#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// The same as halo.gdshader: the frame around the selected item, averaged over where it is while the "shutter" is open.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float thick;
    float rim;
    float a_r;
    float b_r;
    vec2 origin;
    vec2 extent;
    vec4 a_box;
    vec4 b_box;
    vec4 tint;
    vec4 rim_tint;
};

float frame(vec2 p, vec4 box, float r, float w) {
    vec2 q = abs(p - box.xy) - box.zw + r;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return clamp(w * 0.5 - abs(d + w * 0.5) + 0.5, 0.0, 1.0);
}

void main() {
    vec2 p = origin + qt_TexCoord0 * extent;
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float sum = 0.0;
    float outer = 0.0;
    vec4 more = vec4(0.0, 0.0, rim, rim);
    for (int i = 0; i < 24; i++) {
        float k = (float(i) + grain) / 24.0;
        vec4 box = mix(a_box, b_box, k);
        float r = mix(a_r, b_r, k);
        sum += frame(p, box, r, thick);
        if (rim > 0.0)
            outer += frame(p, box + more, r + rim, thick + rim);
    }
    outer = max(outer, sum);
    fragColor = vec4(mix(rim_tint.rgb, tint.rgb, outer > 0.0 ? sum / outer : 1.0), 1.0) * (outer / 24.0) * qt_Opacity;
}
