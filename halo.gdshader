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
uniform vec4 rim_tint : source_color = vec4(1.0);
uniform float rim = 0.0;    // outline that keeps the ball visible on anything

float frame(vec2 p, vec4 box, float r, float w) {
	vec2 q = abs(p - box.xy) - box.zw + r;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	return clamp(w * 0.5 - abs(d + w * 0.5) + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = origin + UV * extent;
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	float outer = 0.0;
	vec4 more = vec4(0.0, 0.0, rim, rim);
	for (int i = 0; i < 24; i++) {
		float k = (float(i) + grain) / 24.0;
		vec4 box = mix(a_box, b_box, k);
		float r = mix(radius.x, radius.y, k);
		sum += frame(p, box, r, width);
		if (rim > 0.0) {
			outer += frame(p, box + more, r + rim, width + rim);
		}
	}
	outer = max(outer, sum);
	COLOR = vec4(mix(rim_tint.rgb, tint.rgb, outer > 0.0 ? sum / outer : 1.0), outer / 24.0);
}
