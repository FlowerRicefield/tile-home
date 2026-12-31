#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
// The same as motion.gdshader: blur along the way of a card that flies while it grows. `middle` stands still.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float amount;
    vec2 middle;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 path = (qt_TexCoord0 - middle) * amount;
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 16; i++)
        sum += textureLod(source, qt_TexCoord0 + path * ((float(i) + grain) / 16.0 - 0.5), 0.0);
    fragColor = sum / 16.0 * qt_Opacity;
}
