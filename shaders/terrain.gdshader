shader_type spatial;
render_mode cull_disabled;
// Zemin: tepe renkleri (sRGB) + yavaşça kayan bulut gölgeleri

uniform sampler2D cloud_tex : repeat_enable, filter_linear;
uniform float cloud_amount = 0.2;
varying vec3 wp;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz * 0.011 + vec2(TIME * 0.0045, TIME * 0.002);
	float c = texture(cloud_tex, uv).r;
	float sh = smoothstep(0.52, 0.72, c) * cloud_amount;
	ALBEDO = COLOR.rgb * (1.0 - sh);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
