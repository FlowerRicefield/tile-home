shader_type canvas_item;
render_mode unshaded;
// Sideways motion blur over the row of tiles while it scrolls. amount is a part of the screen width.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		sum += textureLod(screen_texture, SCREEN_UV + vec2(amount * ((float(i) + grain) / 16.0 - 0.5), 0.0), 0.0).rgb;
	}
	COLOR = vec4(sum / 16.0, 1.0);
}
