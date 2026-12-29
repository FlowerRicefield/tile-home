shader_type canvas_item;
render_mode unshaded;
// The same motion blur as effect/contents/shaders/motion.frag, for our own cards.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 focus = vec2(0.5);
uniform float amount = 0.0;

void fragment() {
	vec2 path = (SCREEN_UV - focus) * amount;
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 16; i++) {
		sum += textureLod(screen_texture, SCREEN_UV + path * ((float(i) + grain) / 16.0 - 0.5), 0.0);
	}
	sum /= 16.0;
	if (sum.a > 0.0001) sum.rgb /= sum.a;
	COLOR *= sum;
}
