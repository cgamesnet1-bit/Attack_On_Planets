// The sun on Low quality: one picture painted by sun.gdshader (see scripts/drawing/low_paint.gd), slowly turning.
shader_type canvas_item;
render_mode blend_premul_alpha;

uniform sampler2D paint : filter_linear_mipmap, repeat_disable;

varying flat vec2 turn;

void vertex() {
	turn = vec2(cos(TIME * 0.012), sin(TIME * 0.012));
}

void fragment() {
	vec2 p = UV - 0.5;
	if (dot(p, p) > 0.249) {
		discard;
	}
	COLOR = texture(paint, vec2(p.x * turn.x - p.y * turn.y, p.x * turn.y + p.y * turn.x) + 0.5);
}
