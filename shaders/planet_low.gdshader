// A planet on Low quality: its land, seas and clouds come from a picture that was painted once by
// planet.gdshader (see scripts/drawing/low_paint.gd). Only the light, damage and glow are worked out here.
shader_type canvas_item;

uniform sampler2D paint : filter_linear_mipmap, repeat_disable; // left half: colors. right half: r burns first, g shines, b city lights
uniform vec3 atmo_col = vec3(0.5, 0.8, 1.0);
uniform vec2 light_dir = vec2(1.0, 0.0);
uniform float damage = 0.0;
uniform float flash = 0.0;
uniform float planet_r = 260.0;
uniform float halo_r = 1.35;
uniform int mode = 0;             // 0 = the surface, 1 = atmosphere glow
uniform float dead = 0.0;

varying vec2 lp;

void vertex() {
	lp = VERTEX / planet_r;
}

void fragment() {
	float r = length(lp);
	vec2 ld = normalize(light_dir);
	if (mode == 1) {
		if (r <= 0.96 || r >= halo_r) {
			discard;
		}
		float t = max(r - 1.0, 0.0) / (halo_r - 1.0);
		float a = exp(-t * 6.0) * (0.18 + 0.82 * smoothstep(-0.7, 0.8, dot(lp / r, ld)));
		a *= smoothstep(1.0, 0.85, t);
		COLOR = vec4(atmo_col * 1.15 + vec3(flash * 0.4, 0.0, 0.0), a * 0.9 * (1.0 - dead));
	} else {
		vec2 p = lp / max(1.0, r / 0.995);
		float z = sqrt(max(1.0 - dot(p, p), 0.0));
		vec2 uv = p * 0.49 + 0.5;
		vec3 c = texture(paint, vec2(uv.x * 0.5, uv.y)).rgb;
		vec3 x = texture(paint, vec2(uv.x * 0.5 + 0.5, uv.y)).rgb;
		float diff = dot(vec3(p, z), vec3(ld, 0.42)) * 0.922;
		float lit = smoothstep(-0.15, 0.4, diff);
		float scorch = smoothstep(1.0 - damage * 1.1, 1.05, x.r) * clamp(damage * 1.6, 0.0, 1.0);
		c = mix(c, vec3(0.10, 0.07, 0.05), scorch * 0.85);
		vec3 col = mix(c * (0.06 + lit), c * 1.3, x.g);
		col += vec3(1.0, 0.78, 0.40) * x.b * (1.0 - scorch) * (1.0 - lit) * 1.1;
		col += vec3(1.0, 0.38, 0.06) * scorch * smoothstep(0.3, 0.9, damage) * 0.5;
		col += atmo_col * pow(1.0 - z, 2.6) * (0.2 + 0.9 * lit);
		col = mix(col, vec3(1.0, 0.35, 0.25), flash * 0.35);
		COLOR = vec4(mix(col, vec3(0.05), dead), 1.0);
	}
}
