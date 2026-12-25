// The sky on Low quality: two layers of stars from one repeating picture (made in scripts/drawing/low_paint.gd).
shader_type canvas_item;

uniform sampler2D stars : filter_linear, repeat_enable; // r far stars, g near stars, b how warm they are
uniform vec2 cam_pos = vec2(0.0);
uniform float cam_rot = 0.0;
uniform float zoom = 1.0;
uniform vec2 screen_size = vec2(1280.0, 720.0);

varying vec2 far_uv;
varying vec2 near_uv;

void vertex() {
	vec2 sc = (UV - 0.5) * screen_size;
	float c = cos(cam_rot);
	float s = sin(cam_rot);
	vec2 r = vec2(sc.x * c - sc.y * s, sc.x * s + sc.y * c);
	far_uv = (cam_pos * 0.08 + r) / 1024.0;
	near_uv = (cam_pos * 0.18 + r * (0.6 + 0.4 * zoom)) / 1024.0;
}

void fragment() {
	vec3 a = texture(stars, far_uv).rgb;
	vec3 b = texture(stars, near_uv).rgb;
	vec3 cold = vec3(0.65, 0.78, 1.0);
	vec3 warm = vec3(1.0, 0.86, 0.62);
	COLOR = vec4(vec3(0.008, 0.01, 0.028) + mix(cold, warm, a.b) * a.r * 0.75 + mix(cold, warm, b.b) * b.g, 1.0);
}
