// A small moon, drawn on a square from -1 to 1: craters, glowing cracks, little seas or a metal
// station, with a day and night side.
shader_type canvas_item;

uniform vec3 base_col = vec3(0.7, 0.72, 0.75);
uniform vec3 dark_col = vec3(0.4, 0.42, 0.46);
uniform vec3 glow_col = vec3(1.0, 0.5, 0.2);
uniform float glow_amt = 0.0;
uniform int style = 0;             // 0 craters, 1 cracks, 2 land and sea, 3 station
uniform float seed = 0.0;
uniform vec2 light_dir = vec2(1.0, 0.0);
uniform float turn = 0.0;          // how far it has spun

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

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
	return noise(p) * 0.5 + noise(p * 2.03 + 3.1) * 0.25 + noise(p * 4.1 + 7.7) * 0.15 + noise(p * 8.3 + 1.3) * 0.1;
}

// craters: x = how deep in a bowl, y = how lit its wall is
vec2 craters(vec2 q, vec2 l) {
	vec2 res = vec2(0.0);
	vec2 cell = floor(q);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = cell + vec2(float(x), float(y));
			vec2 d = q - (id + 0.2 + 0.6 * vec2(hash(id + 3.1), hash(id + 8.4)));
			float rad = 0.12 + 0.34 * hash(id + 5.7);
			float t = length(d) / rad;
			res.x = max(res.x, smoothstep(1.0, 0.6, t));
			res.y += dot(d / rad, l) * smoothstep(1.25, 0.9, t) * smoothstep(0.35, 0.85, t);
		}
	}
	return res;
}

void fragment() {
	float r = length(lp);
	if (r > 1.0) {
		discard;
	}
	float z = sqrt(max(1.0 - r * r, 0.0));
	vec2 l = normalize(light_dir);
	vec2 sp = lp / (0.4 + 0.6 * z) + vec2(turn + seed * 3.7, seed);
	float n = fbm(sp * 3.0);
	vec3 c = mix(dark_col, base_col, smoothstep(0.25, 0.65, n));
	vec3 glow = vec3(0.0);
	if (style == 0) {
		vec2 cr = craters(sp * 2.6, l) + craters(sp * 6.0 + 20.0, l) * 0.6;
		c = mix(c, dark_col * 0.75, clamp(cr.x, 0.0, 1.0) * 0.6);
		c *= 1.0 - clamp(cr.y, -1.0, 1.0) * 0.55;
	} else if (style == 1) {
		float crack = smoothstep(0.05, 0.0, abs(fbm(sp * 2.4 + 9.0) - 0.5));
		c = mix(c, dark_col * 0.7, crack * 0.8);
		glow = glow_col * crack * glow_amt * (0.75 + 0.25 * sin(TIME * 2.0 + sp.x * 5.0));
	} else if (style == 2) {
		c = n < 0.47 ? dark_col * (0.8 + 0.4 * n) : base_col * (0.65 + 0.6 * noise(sp * 9.0));
		c = mix(c, vec3(1.0), smoothstep(0.55, 0.75, fbm(sp * 2.2 + 30.0)) * 0.75);
	} else {
		// metal plates, a trench around the middle, a dish, and lit windows on the night side
		vec2 g = vec2(lp.x / max(sqrt(1.0 - lp.y * lp.y), 0.05) + turn, lp.y) * vec2(5.0, 6.0);
		vec2 f = abs(fract(g) - 0.5);
		c = mix(dark_col, base_col, 0.5 + 0.5 * hash(floor(g))) * (1.0 - 0.45 * smoothstep(0.44, 0.49, max(f.x, f.y)));
		c *= 1.0 - 0.7 * smoothstep(0.07, 0.04, abs(lp.y - 0.05));
		vec2 d = lp - vec2(-0.32, -0.42);
		c = mix(c, dark_col * (0.8 - 1.2 * dot(d, l)), smoothstep(0.3, 0.27, length(d)));
		vec2 w = floor(g * 4.0);
		glow = glow_col * glow_amt * step(0.86, hash(w)) * smoothstep(0.4, 0.2, max(abs(fract(g.x * 4.0) - 0.5), abs(fract(g.y * 4.0) - 0.5)));
	}
	float diff = dot(vec3(lp, z), normalize(vec3(l, 0.42)));
	float lit = smoothstep(-0.15, 0.45, diff);
	vec3 col = c * (0.07 + 1.05 * lit) + glow * (style == 3 ? 1.0 - lit : 1.0);
	COLOR = vec4(col, smoothstep(1.0, 1.0 - 1.5 * fwidth(r), r) * COLOR.a);
}
