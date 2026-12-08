shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 shallow_color : source_color = vec4(0.18, 0.58, 0.96, 1.0);
uniform vec4 deep_color : source_color = vec4(0.08, 0.34, 0.78, 1.0);
uniform vec4 foam_color : source_color = vec4(0.76, 0.92, 1.0, 1.0);
uniform float flow_speed : hint_range(0.0, 5.0) = 1.4;
uniform float wave_scale : hint_range(0.5, 10.0) = 3.5;
uniform float alpha_min : hint_range(0.1, 1.0) = 0.64;
uniform float alpha_max : hint_range(0.1, 1.0) = 0.80;

varying vec3 v_col;
varying float v_fill;
varying vec2 v_flow;
varying float v_is_top;
varying vec2 v_world_xy;

void vertex() {
	v_col = COLOR.rgb;
	v_fill = COLOR.a;
	v_flow = UV2;
	v_is_top = step(0.5, NORMAL.y);
	v_world_xy = VERTEX.xy;
}

void fragment() {
	vec2 flow_dir = v_flow;
	float is_falling = step(0.5, flow_dir.y);
	float t = TIME * flow_speed;

	float wave_phase;
	if (is_falling > 0.5) {
		wave_phase = (v_world_xy.y + t * 2.2) * wave_scale + sin(v_world_xy.x * 4.0) * 0.4;
	} else if (abs(flow_dir.x) > 0.1) {
		wave_phase = (v_world_xy.x * sign(flow_dir.x) - t * 1.6) * wave_scale + v_world_xy.y * 1.4;
	} else {
		wave_phase = (v_world_xy.x + v_world_xy.y) * (wave_scale * 0.55) + sin(t * 0.9 + v_world_xy.x * 2.1) * 0.7;
	}

	float band = 0.5 + 0.5 * sin(wave_phase * 2.4 + cos(v_world_xy.x * 3.1 - t * 0.8) * 0.6);
	float shimmer = smoothstep(0.72, 0.98, band);

	float dist_to_edge = 0.5 - max(abs(UV.x), abs(UV.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float edge_mask = 1.0 - smoothstep(0.03 - aa, 0.03 + aa, dist_to_edge);

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, clamp(v_fill, 0.0, 1.0));
	base = mix(base, v_col, 0.25);
	if (v_is_top > 0.5) {
		base = mix(base, foam_color.rgb, 0.18 + shimmer * 0.28);
	} else {
		base = mix(base, foam_color.rgb, shimmer * 0.16);
	}
	base = mix(base, foam_color.rgb, edge_mask * (v_is_top > 0.5 ? 0.30 : 0.12));

	ALBEDO = base;
	ALPHA = mix(alpha_min, alpha_max, clamp(v_fill, 0.0, 1.0));
	ROUGHNESS = 0.16;
	SPECULAR = 0.65;
}
