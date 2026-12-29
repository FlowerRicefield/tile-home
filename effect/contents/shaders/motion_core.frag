#version 140
#include "colormanagement.glsl"
#include "saturation.glsl"

// Motion blur for a window that grows or shrinks: every point smears along the line
// through the one point that stays put (focus). amount is the length of the smear.
uniform sampler2D sampler;
uniform vec4 modulation;
uniform vec2 focus;
uniform float amount;

in vec2 texcoord0;
out vec4 fragColor;

void main()
{
    vec2 path = (texcoord0 - focus) * amount;
    // A little noise turns the steps between samples into fine grain.
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 16; ++i) {
        sum += texture(sampler, texcoord0 + path * ((float(i) + grain) / 16.0 - 0.5));
    }
    vec4 color = sourceEncodingToNitsInDestinationColorspace(sum / 16.0);
    color = adjustSaturation(color);
    color *= modulation;
    fragColor = nitsToDestinationEncoding(color);
}
