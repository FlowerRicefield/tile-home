shader_type canvas_item;
render_mode unshaded;
// Vertical motion blur over a gliding list. amount and span are parts of the screen height;
// samples stay inside the list, so the headings around it never bleed in.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;
uniform float span = 1.0;

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		float d = amount * ((float(i) + grain) / 16.0 - 0.5);
		d = clamp(d, -UV.y * span, (1.0 - UV.y) * span);
		sum += textureLod(screen_texture, SCREEN_UV + vec2(0.0, d), 0.0).rgb;
	}
	COLOR = vec4(sum / 16.0, 1.0);
}
