// A planet (drawn inside its dented outline) seen from above its pole: oceans with shallows and sun glint, beaches, land in the
// owner's color, mountains with snow, a polar ice cap in the middle, drifting clouds, a day/night
// side lit by the sun, city lights at night, an atmosphere glow, and scorched, lava-cracked ground
// as it takes damage.
shader_type canvas_item;

uniform vec3 land_col = vec3(0.3, 0.6, 0.3);
uniform vec3 ocean_col = vec3(0.05, 0.2, 0.45);
uniform vec3 atmo_col = vec3(0.5, 0.8, 1.0);
uniform float seed = 0.0;
uniform vec2 light_dir = vec2(1.0, 0.0);
uniform float cloud_rot = 0.0;
uniform float damage = 0.0;
uniform float flash = 0.0;
uniform float planet_r = 260.0;  // planet radius in world units
uniform float halo_r = 1.35;      // how far the atmosphere glow reaches (in planet radii)
uniform int mode = 0;             // 0 = the surface (drawn inside the dented outline), 1 = atmosphere glow
uniform float dead = 0.0;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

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
		p = p * 2.02 + vec2(3.1, 7.7);
		a *= 0.5;
	}
	// the layers that were left out, at their average, so land and clouds stay in the same places
	return v + (a - 0.0078125);
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void fragment() {
	vec2 p = lp / planet_r;
	float r = length(p);
	if (mode == 0 && r > 0.995) {
		p = p / r * 0.995;
		r = 0.995;
	}
	if (mode == 1 && r <= 0.96) {
		discard;
	}
	vec2 ld = normalize(light_dir);
	vec3 L = normalize(vec3(ld, 0.42));
	if (mode == 0) {
		float z = sqrt(max(1.0 - r * r, 0.0));
		vec3 n = vec3(p, z);
		vec2 sp = p / (0.32 + z * 0.68);
		vec2 q = sp * 2.0 + vec2(seed, seed * 0.37);
		float h = fbm(q) * 0.75 + fbm(q * 2.6 + 7.0) * 0.4 - 0.1;
		float mnt = fbm(q * 5.5 + 3.0);
		float sea = 0.5;
		vec3 c;
		bool water = h < sea;
		if (water) {
			float depth = clamp((sea - h) / 0.3, 0.0, 1.0);
			c = mix(ocean_col * 1.5 + vec3(0.04, 0.1, 0.1), ocean_col * 0.45, smoothstep(0.0, 0.7, depth));
			// wave texture
			c *= 0.92 + 0.12 * noise(q * 30.0 + TIME * 0.15);
			c = mix(c, vec3(0.55, 0.85, 0.80), smoothstep(0.04, 0.0, sea - h) * 0.45);
		} else {
			float e = h - sea;
			vec3 lowland = land_col * 1.05;
			vec3 forest = land_col * 0.62;
			c = mix(vec3(0.86, 0.78, 0.56), lowland, smoothstep(0.0, 0.025, e));
			c = mix(c, forest, smoothstep(0.04, 0.16, e) * (0.6 + 0.4 * noise(q * 14.0)));
			c = mix(c, vec3(0.46, 0.40, 0.34), smoothstep(0.14, 0.28, e + (mnt - 0.5) * 0.25));
			c = mix(c, vec3(0.96, 0.97, 1.0), smoothstep(0.27, 0.36, e + (mnt - 0.5) * 0.2));
			// rivers
			if (quality > 0) {
				float riv = smoothstep(0.015, 0.0, abs(fbm(q * 3.3 + 50.0) - 0.5)) * smoothstep(0.02, 0.06, e) * (1.0 - smoothstep(0.2, 0.3, e));
				c = mix(c, ocean_col * 1.3, riv * 0.7);
				c *= 0.85 + 0.3 * fbm(q * 16.0);
			}
		}
		// polar ice cap at the center (we are looking down at the pole)
		float cap = smoothstep(0.30, 0.16, r + (fbm(q * 3.5) - 0.5) * 0.18);
		c = mix(c, vec3(0.90, 0.95, 1.0) * (0.92 + 0.08 * noise(q * 20.0)), cap);

		// damage scorches the ground and opens glowing lava cracks
		float scorch = smoothstep(1.0 - damage * 1.1, 1.05, fbm(q * 3.0 + 11.0)) * clamp(damage * 1.6, 0.0, 1.0);
		c = mix(c, vec3(0.10, 0.07, 0.05), scorch * 0.85);
		float lava_lines = smoothstep(0.03, 0.0, abs(fbm(q * 4.5 + 90.0) - 0.5)) * smoothstep(0.35, 0.8, damage);

		// lighting
		float diff = dot(n, L);
		float lit = smoothstep(-0.15, 0.4, diff);
		vec3 col = c * (0.06 + 1.0 * lit);
		if (water) {
			vec3 hv = normalize(L + vec3(0.0, 0.0, 1.0));
			col += vec3(1.0, 0.95, 0.8) * pow(max(dot(n, hv), 0.0), 60.0) * 0.8 * lit;
		} else if (quality > 0) {
			float city = step(0.83, noise(q * 42.0)) * smoothstep(0.45, 0.7, fbm(q * 6.0 + 20.0));
			city *= (1.0 - cap) * (1.0 - scorch);
			col += vec3(1.0, 0.78, 0.40) * city * (1.0 - lit) * 1.1;
		}
		vec3 lava = vec3(1.0, 0.38, 0.06) * (0.6 + 0.4 * sin(TIME * 3.0 + q.x * 9.0));
		col += lava * (lava_lines + scorch * pow(fbm(q * 9.0 + TIME * 0.25), 3.0) * 1.4) * damage;

		// clouds and their shadows
		vec2 cq = rot2(sp, cloud_rot) * 1.7 + vec2(seed * 1.7, 2.0);
		float cl = smoothstep(0.48, 0.78, fbm(cq + vec2(TIME * 0.003, 0.0)));
		float cl_shadow = quality == 2 ? smoothstep(0.48, 0.78, fbm(cq + vec2(TIME * 0.003, 0.0) - ld * 0.06)) : 0.0;
		col *= 1.0 - cl_shadow * 0.35 * lit;
		col = mix(col, vec3(1.0) * (0.08 + 0.95 * lit), cl * 0.78);

		// atmosphere rim and twilight band
		col += atmo_col * pow(1.0 - z, 2.6) * (0.2 + 0.9 * lit);
		col += vec3(1.0, 0.45, 0.2) * smoothstep(0.2, 0.0, abs(diff)) * 0.12;
		col = mix(col, vec3(1.0, 0.35, 0.25), flash * 0.35);
		col = mix(col, vec3(0.05), dead);
		COLOR = vec4(col, 1.0);
	} else {
		float span = halo_r - 1.0;
		float t = max(r - 1.0, 0.0) / span;
		vec2 dirp = p / r;
		float lit = smoothstep(-0.7, 0.8, dot(dirp, ld));
		float a = exp(-t * 6.0) * (0.18 + 0.82 * lit);
		a *= smoothstep(1.0, 0.85, t);
		COLOR = vec4(atmo_col * 1.15 + vec3(flash * 0.4, 0.0, 0.0), a * 0.9 * (1.0 - dead));
	}
}
