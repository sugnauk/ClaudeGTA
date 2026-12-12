shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;
global uniform float night_factor;
uniform vec4 deep : source_color = vec4(0.07, 0.11, 0.1, 1.0);
uniform vec4 shallow : source_color = vec4(0.16, 0.2, 0.17, 1.0);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 0.15 + TIME * 1.1) * 0.06 + cos(wpos.z * 0.21 + TIME * 0.8) * 0.06;
}
void fragment() {
	vec2 q = floor(wpos.xz * 1.5) / 1.5;
	float n = sin(q.x * 0.35 + TIME * 1.2) * cos(q.y * 0.27 - TIME * 0.9);
	float n2 = sin(q.x * 1.3 - q.y * 0.8 + TIME * 2.0);
	ALBEDO = mix(deep.rgb, shallow.rgb, 0.5 + 0.25 * n + 0.1 * n2) * (1.0 - night_factor * 0.6);
	ROUGHNESS = 0.12;
	METALLIC = 0.1;
	SPECULAR = 0.6;
	NORMAL_MAP = vec3(0.5 + n * 0.08, 0.5 + n2 * 0.05, 1.0);
}
