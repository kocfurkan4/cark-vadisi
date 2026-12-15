shader_type spatial;
render_mode cull_disabled, blend_mix;
// Su: hafif dalga, ışık pırıltısı; sis rengi tepe rengiyle gelir

uniform vec3 water_col : source_color = vec3(0.33, 0.52, 0.62);
uniform sampler2D ripple_tex : repeat_enable, filter_linear;
varying vec3 wp;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 1.1 + TIME * 1.1) * 0.018 + cos(wp.z * 0.9 + TIME * 0.8) * 0.018;
}

void fragment() {
	float r1 = texture(ripple_tex, wp.xz * 0.09 + vec2(TIME * 0.02, TIME * 0.013)).r;
	float r2 = texture(ripple_tex, wp.xz * 0.13 - vec2(TIME * 0.016, -TIME * 0.011)).r;
	float glint = smoothstep(0.74, 0.86, (r1 + r2) * 0.5);
	vec3 base = water_col * COLOR.rgb;
	ALBEDO = mix(base, base + vec3(0.35), glint * 0.5);
	ALPHA = 0.84;
	ROUGHNESS = 0.2;
	SPECULAR = 0.5;
}
