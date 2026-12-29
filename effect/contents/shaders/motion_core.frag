#version 140
#include "colormanagement.glsl"
#include "saturation.glsl"

// Motion blur for a window that moves, grows or shrinks. base + slope * position is how far
// each point travels in all; amount is the part of that travel to smear over.
uniform sampler2D sampler;
uniform vec4 modulation;
uniform vec2 base;
uniform vec2 slope;
uniform float amount;

in vec2 texcoord0;
out vec4 fragColor;

void main()
{
    vec2 path = (base + slope * texcoord0) * amount;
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
