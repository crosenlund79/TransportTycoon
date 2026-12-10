// Shared helpers: hashing, value noise, fbm and the drifting cloud shadows
// that every lit world material applies so they move across the land together.
global uniform float night;
global uniform float wind_time;
global uniform float cloud_amount;

float c_hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float c_noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(c_hash2(i), c_hash2(i + vec2(1, 0)), u.x), mix(c_hash2(i + vec2(0, 1)), c_hash2(i + vec2(1, 1)), u.x), u.y);
}
float c_fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * c_noise(p); p = p * 2.03 + vec2(17.3, 9.1); a *= 0.5; }
	return s;
}
// 1 in sunlight, down to ~0.72 under a passing cloud (fades out at night).
float cloud_shadow(vec3 wpos) {
	vec2 p = wpos.xz * 0.018 + vec2(wind_time * 0.010, wind_time * 0.006);
	float c = c_fbm(p);
	float sh = smoothstep(0.50, 0.68, c) * cloud_amount;
	return 1.0 - sh * 0.30 * (1.0 - night);
}
