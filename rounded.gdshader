shader_type canvas_item;
uniform vec2 rect_size = vec2(100.0);
uniform vec2 tex_size = vec2(100.0);
uniform float radius = 24.0;
void fragment() {
	vec2 s = rect_size / tex_size;
	float k = max(s.x, s.y);
	vec2 uv = (UV - 0.5) * rect_size / (tex_size * k) + 0.5;
	if (s.x > s.y) { uv.y = UV.y * rect_size.y / (tex_size.y * k); } // tall art: keep the title at the top
	vec2 q = abs((UV - 0.5) * rect_size) - rect_size * 0.5 + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	COLOR = texture(TEXTURE, uv);
	COLOR.a *= 1.0 - smoothstep(-0.75, 0.75, d);
}
