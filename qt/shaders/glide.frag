#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// The same as glide.gdshader: vertical motion blur over a gliding list. amount is a part of its height.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float amount;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 16; i++) {
        float d = clamp(amount * ((float(i) + grain) / 16.0 - 0.5), -qt_TexCoord0.y, 1.0 - qt_TexCoord0.y);
        sum += textureLod(source, qt_TexCoord0 + vec2(0.0, d), 0.0);
    }
    fragColor = sum / 16.0 * qt_Opacity;
}
