shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.10, 0.36, 0.60);
uniform vec3 shallow : source_color = vec3(0.24, 0.66, 0.78);
uniform vec3 crest : source_color = vec3(0.80, 0.95, 0.98);
uniform float speed = 0.35;

varying vec3 world;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x);
	float high = mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x);
	return mix(low, high, f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float time = TIME * speed;
	vec2 p = world.xz;
	float swell = noise(p * 0.12 + time * 0.4);
	float ripple = noise(p * 0.55 + vec2(time, -time * 0.7)) * 0.6
			+ noise(p * 1.1 - vec2(time * 0.8, time)) * 0.4;
	float distance_fade = clamp(1.0 - length(VERTEX) / 70.0, 0.0, 1.0);
	// Thin lines where the ripples are close to a fixed height
	float line = smoothstep(0.035, 0.0, abs(ripple - 0.52)) * smoothstep(0.35, 0.7, swell);
	ALBEDO = mix(mix(deep, shallow, swell * 0.7 + ripple * 0.3), crest, line * distance_fade * 0.75);
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
}
