// Painted metal (or concrete): flat-faced, a little sheen, faint grime and
// wear so it isn't a perfect plastic colour, and darker underneath (a cheap
// ambient occlusion) so the parts sit on each other.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base : source_color = vec3(0.7);
uniform float metal = 0.5;
uniform float rough = 0.5;
uniform float grime = 1.0;

varying vec3 wpos;
varying vec3 wnorm;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// flat faces: each face lit as one plane (no smoothing round the corners)
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(fn, -VERTEX) < 0.0) {
		fn = -fn;
	}
	NORMAL = fn;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(fn, 0.0)).xyz);
	float n = noise(wpos * 1.7) * 0.55 + noise(wpos * 7.0) * 0.3 + noise(wpos * 23.0) * 0.15;
	float ao = mix(0.62, 1.0, clamp(wn.y * 0.5 + 0.55, 0.0, 1.0));  // (facing down: darker)
	ALBEDO = base * mix(1.0, 0.86 + 0.18 * n, grime) * ao;
	METALLIC = metal;
	ROUGHNESS = clamp(rough + (n - 0.5) * 0.3 * grime, 0.05, 1.0);
	SPECULAR = 0.5;
}
