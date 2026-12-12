// The Big Smoke - shared voxel surface shader.
// Every voxel mesh uses vertex colours. Fine per-voxel colour grain and voxel
// edge lines are generated in object space so large merged meshes still read
// as voxels without needing per-voxel geometry.
// COLOR.a encodes emission:  1.0 = none, 0.6..0.99 = lit at night (windows),
// < 0.6 = always emissive (neon, lamps).
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

global uniform float night_factor;
global uniform float wetness;

uniform float cell_size = 4.0;          // voxels per metre
uniform float grain = 0.06;
uniform float edge_dark = 0.10;
uniform float base_rough = 0.85;
uniform float emission_boost = 1.0;
uniform bool receive_wet = true;

varying vec3 lpos;
varying vec3 lnorm;
varying vec3 wnorm;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 p = lpos * cell_size - lnorm * 0.01;
	vec3 cellp = floor(p);
	float h = hash13(cellp);
	c *= 1.0 + (h - 0.5) * grain * 2.0;
	vec3 f = abs(fract(p) - 0.5);
	vec3 an = abs(lnorm);
	float e;
	if (an.x > an.y && an.x > an.z) e = max(f.y, f.z);
	else if (an.y > an.z) e = max(f.x, f.z);
	else e = max(f.x, f.y);
	float edge = smoothstep(0.44, 0.5, e);
	c *= 1.0 - edge * edge_dark;

	float a = COLOR.a;
	float em = 0.0;
	float rough = base_rough;
	float metal = 0.0;
	if (a < 0.995) {
		if (a >= 0.6) {
			em = 0.0;
			// windows / street lamps: warm glow at night, some flats get a cool TV tint
			float lit = step(0.45, hash13(floor(lpos * 0.5)));
			if (a < 0.7) lit = 1.0;
			vec3 warm = mix(vec3(1.0, 0.76, 0.42), vec3(0.6, 0.75, 1.0), step(0.85, hash13(floor(lpos * 0.5) + 7.0)));
			EMISSION = warm * night_factor * 1.8 * lit;
			rough = 0.12;
			metal = 0.4;
		} else {
			em = 2.2 + night_factor * 1.5;
			rough = 0.3;
		}
	}
	float up = clamp(wnorm.y, 0.0, 1.0);
	if (receive_wet) {
		float puddle = smoothstep(0.35, 0.75, hash13(floor(lpos * 0.7)));
		float w = wetness * up * (0.55 + 0.45 * puddle);
		c *= 1.0 - w * 0.35;
		rough = mix(rough, 0.06, w);
		metal = mix(metal, 0.15, w);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	EMISSION += COLOR.rgb * em * emission_boost;
}
