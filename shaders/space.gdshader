// Deep space background: drifting nebula clouds, dark dust lanes and three layers of twinkling stars
// that move at different speeds (parallax) as the camera travels.
shader_type canvas_item;

uniform vec2 cam_pos = vec2(0.0);
uniform float cam_rot = 0.0;
uniform float zoom = 1.0;
uniform vec2 screen_size = vec2(1280.0, 720.0);

uniform int quality = 2;           // 0 low, 1 medium, 2 high (Settings > Graphics)

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	int layers = quality == 2 ? 6 : (quality == 1 ? 4 : 2);
	for (int i = 0; i < layers; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	// the layers that were left out, at their average, so land and clouds stay in the same places
	return v + (a - 0.0078125);
}

vec3 stars(vec2 p, float density, float size, float seed) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float h = hash(cell + seed);
	if (h > density) {
		return vec3(0.0);
	}
	vec2 sp = vec2(hash(cell + 3.1 + seed), hash(cell + 7.7 + seed)) * 0.7 + 0.15;
	vec2 d2 = f - sp;
	float d = length(d2);
	float tw = 0.55 + 0.45 * sin(TIME * (0.7 + h * 5.0) + h * 60.0);
	float core = smoothstep(size, 0.0, d);
	float glow = smoothstep(size * 4.0, 0.0, d) * 0.25;
	// the brightest stars get little cross-shaped flares
	float flare = 0.0;
	if (h < density * 0.12) {
		flare = (smoothstep(size * 0.35, 0.0, abs(d2.x)) * smoothstep(size * 6.0, 0.0, abs(d2.y))
				+ smoothstep(size * 0.35, 0.0, abs(d2.y)) * smoothstep(size * 6.0, 0.0, abs(d2.x))) * 0.6;
	}
	float temp = hash(cell + 1.3 + seed);
	vec3 col = mix(vec3(0.65, 0.78, 1.0), vec3(1.0, 0.86, 0.62), temp);
	if (temp > 0.92) {
		col = vec3(1.0, 0.55, 0.45);
	}
	return col * (core + glow + flare) * tw;
}

void fragment() {
	vec2 sc = (UV - 0.5) * screen_size;
	float c = cos(cam_rot);
	float s = sin(cam_rot);
	vec2 r = vec2(sc.x * c - sc.y * s, sc.x * s + sc.y * c);

	vec3 col = vec3(0.008, 0.01, 0.028);

	if (quality > 0) {   // on low the sky is just stars
		// nebula
		vec2 np = (cam_pos * 0.025 + r * 0.9) / 900.0;
		float n1 = fbm(np + vec2(TIME * 0.002, 0.0));
		float n2 = fbm(np * 1.8 + 13.0);
		float n3 = fbm(np * 0.55 + 40.0);
		vec3 neb = mix(vec3(0.30, 0.06, 0.40), vec3(0.04, 0.22, 0.42), n2);
		neb = mix(neb, vec3(0.62, 0.22, 0.14), smoothstep(0.52, 0.78, n3));
		neb = mix(neb, vec3(0.10, 0.40, 0.38), smoothstep(0.6, 0.85, fbm(np * 2.4 + 70.0)) * 0.6);
		float density = pow(smoothstep(0.32, 0.92, n1), 1.5);
		col += neb * density * 0.6;
		// bright filaments
		col += neb * pow(smoothstep(0.6, 0.95, fbm(np * 4.0 + 5.0)), 3.0) * density * 0.9;
		// dark dust lanes
		col *= 0.6 + 0.4 * smoothstep(0.28, 0.68, fbm(np * 2.6 + 21.0));
	}

	// three star layers, far to near
	if (quality > 0) {
		col += stars((cam_pos * 0.03 + r) / 14.0, 0.09, 0.09, 0.0) * 0.45;
	}
	col += stars((cam_pos * 0.08 + r) / 26.0, 0.07, 0.07, 11.0) * 0.8;
	col += stars((cam_pos * 0.18 + r * (0.6 + 0.4 * zoom)) / 55.0, 0.05, 0.05, 29.0) * 1.2;

	COLOR = vec4(col, 1.0);
}
