shader_type canvas_item;
render_mode unshaded;
// The frame around the selected item. Its shape is computed, so motion blur is simply the
// average of where the frame is while the "shutter" is open: a_* to b_*.
uniform vec2 origin;        // of this node, in the item's coordinates
uniform vec2 extent;
uniform vec4 a_box;         // centre, half size
uniform vec4 b_box;
uniform vec2 radius;        // a, b
uniform float width = 6.0;
uniform vec4 tint : source_color = vec4(1.0);

float frame(vec2 p, vec4 box, float r) {
	vec2 q = abs(p - box.xy) - box.zw + r;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	return clamp(width * 0.5 - abs(d + width * 0.5) + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = origin + UV * extent;
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	if (distance(a_box, b_box) < 0.5) {
		sum = 24.0 * frame(p, b_box, radius.y);
	} else {
		for (int i = 0; i < 24; i++) {
			float k = (float(i) + grain) / 24.0;
			sum += frame(p, mix(a_box, b_box, k), mix(radius.x, radius.y, k));
		}
	}
	COLOR = vec4(tint.rgb, tint.a * sum / 24.0);
}
