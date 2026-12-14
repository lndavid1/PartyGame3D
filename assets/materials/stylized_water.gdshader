shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.10, 0.78, 0.84, 1.0);
uniform vec4 deep_color : source_color = vec4(0.03, 0.42, 0.72, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 1.0);

uniform vec4 blood_shallow_color : source_color = vec4(0.36, 0.08, 0.24, 1.0);
uniform vec4 blood_deep_color : source_color = vec4(0.10, 0.04, 0.18, 1.0);
uniform vec4 blood_foam_color : source_color = vec4(0.88, 0.24, 0.34, 1.0);

uniform float blood_moon_blend : hint_range(0.0, 1.0) = 0.0;
uniform bool low_quality_mode = false;
uniform float wave_speed = 1.1;
uniform float wave_scale = 0.22;

varying vec3 world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float h = sin(wp.x * wave_scale + t) * 0.08 + cos(wp.z * wave_scale * 1.15 - t * 0.85) * 0.07;
	if (!low_quality_mode) {
		h += sin((wp.x + wp.z) * wave_scale * 1.9 + t * 1.4) * 0.04;
	}
	VERTEX.y += h;
	world_pos = wp;
}

void fragment() {
	float dist = clamp(length(world_pos.xz - vec2(4.0, 0.0)) / 42.0, 0.0, 1.0);
	vec3 cur_shallow = mix(shallow_color.rgb, blood_shallow_color.rgb, blood_moon_blend);
	vec3 cur_deep = mix(deep_color.rgb, blood_deep_color.rgb, blood_moon_blend);
	vec3 cur_foam = mix(foam_color.rgb, blood_foam_color.rgb, blood_moon_blend);

	vec3 col = mix(cur_shallow, cur_deep, smoothstep(0.12, 0.88, dist));

	if (!low_quality_mode) {
		float t = TIME * wave_speed;
		float w1 = sin(world_pos.x * 0.55 + t * 1.3) * cos(world_pos.z * 0.52 - t * 1.1);
		float w2 = sin((world_pos.x - world_pos.z) * 0.38 + t * 0.9);
		float foam_mask = smoothstep(0.68, 0.92, w1 * 0.6 + w2 * 0.5);
		col = mix(col, cur_foam, foam_mask * 0.42);
	} else {
		float crest = sin(world_pos.x * 0.4 + TIME) * 0.5 + 0.5;
		col = mix(col, cur_foam, smoothstep(0.85, 0.98, crest) * 0.2);
	}

	ALBEDO = col;
	ROUGHNESS = low_quality_mode ? 0.35 : 0.18;
	METALLIC = 0.05;
	SPECULAR = 0.65;
	EMISSION = cur_foam * blood_moon_blend * 0.06;
}
