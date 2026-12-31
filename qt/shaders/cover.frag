#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// The same as rounded.gdshader: a picture that fills a rounded tile.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 rect_size;
    vec2 tex_size;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 at = qt_TexCoord0;
    vec2 s = rect_size / tex_size;
    float k = max(s.x, s.y);
    vec2 uv = (at - 0.5) * rect_size / (tex_size * k) + 0.5;
    if (s.x > s.y) uv.y = at.y * rect_size.y / (tex_size.y * k);     // tall art: keep the title at the top
    vec2 q = abs((at - 0.5) * rect_size) - rect_size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    fragColor = texture(source, uv) * (1.0 - smoothstep(-0.75, 0.75, d)) * qt_Opacity;
}
