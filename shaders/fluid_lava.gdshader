shader_type spatial;
render_mode cull_back;

uniform vec4 crust_color : source_color = vec4(0.76, 0.14, 0.02, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.68, 0.10, 1.0);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.45;
uniform float emission_energy : hint_range(0.0, 4.0) = 1.25;

varying float v_fill;
varying vec2 v_flow;
varying float v_is_top;
varying vec2 v_world_xy;

void vertex() {
	v_fill = COLOR.a;
	v_flow = UV2;
	v_is_top = step(0.5, NORMAL.y);
	v_world_xy = VERTEX.xy;
}

void fragment() {
	float is_falling = step(0.5, v_flow.y);
	float t = TIME * flow_speed;

	vec2 uv_coord = v_world_xy;
	if (is_falling > 0.5) {
		uv_coord.y += t * 1.4;
	} else if (abs(v_flow.x) > 0.1) {
		uv_coord.x -= sign(v_flow.x) * t * 0.9;
	} else {
		uv_coord += vec2(sin(t * 0.6) * 0.25, cos(t * 0.5) * 0.25);
	}

	float vein_a = sin(uv_coord.x * 4.2 + sin(uv_coord.y * 3.1 + t) * 1.1);
	float vein_b = cos(uv_coord.y * 4.8 - cos(uv_coord.x * 2.7 - t * 0.8) * 1.2);
	float magma_t = smoothstep(-0.35, 0.75, 0.5 * (vein_a + vein_b));

	float dist_to_edge = 0.5 - max(abs(UV.x), abs(UV.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float edge_mask = 1.0 - smoothstep(0.035 - aa, 0.035 + aa, dist_to_edge);

	vec3 col = mix(crust_color.rgb, core_color.rgb, magma_t);
	if (v_is_top > 0.5) {
		col = mix(col, core_color.rgb, 0.22);
	}
	col = mix(col, crust_color.rgb * 0.72, edge_mask * 0.45);

	ALBEDO = col;
	EMISSION = col * emission_energy * (0.85 + 0.30 * v_fill);
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
}
