shader_type canvas_item;

uniform vec4 base_color : source_color;
uniform vec2 node_resolution;

uniform float factor : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float width = 0.4;

group_uniforms gradient;
uniform sampler2D gradient_texture;
uniform bool gradient_fixed = false;

group_uniforms shape;
uniform sampler2D shape_texture;
uniform float shape_tiling = 20.0;
uniform float shape_rotation = 0.0;
uniform vec2 shape_scroll = vec2(0.0);
uniform float shape_feathering : hint_range(0.0, 1.0, 0.01) = 0.02;
uniform float shape_treshold : hint_range(0.0, 2.0, 0.01) = 1.0;

float sample_gradient(vec2 uv, vec2 fixed_uv, bool fixed) {
	if (fixed) {
		return texture(gradient_texture, fixed_uv).r;
	}
	return texture(gradient_texture, uv).r;
}

vec2 rotate_uv(vec2 uv, vec2 pivot, float angle) {
	mat2 rotation = mat2(
		vec2(sin(angle), -cos(angle)),
		vec2(cos(angle), sin(angle))
	);
	uv -= pivot;
	uv = uv * rotation;
	uv += pivot;
	return uv;
}

void fragment() {
	float safe_width = max(width, 0.001);
	float progress = mix(-safe_width, 1.0, factor);
	float safe_res_x = max(node_resolution.x, 1.0);
	float aspect = node_resolution.y / safe_res_x;

	vec2 aspect_uv = ((UV - vec2(0.0, 0.5)) * vec2(1.0, aspect)) + vec2(0.0, 0.5);

	float value = clamp((sample_gradient(UV, aspect_uv, gradient_fixed) - progress) / safe_width, 0.0, 1.0);

	vec2 tiled_uv = rotate_uv(
		mod((aspect_uv + vec2(TIME) * shape_scroll) * shape_tiling, 1.0),
		vec2(0.5),
		radians(shape_rotation)
	);
	float shape_value = 1.0 - texture(shape_texture, tiled_uv).r;

	float half_feather = max(shape_feathering * 0.5, 0.001);
	shape_value = mix(half_feather, 1.0 - half_feather, shape_value);
	float shaped_gradient = smoothstep(value - half_feather, value + half_feather, shape_treshold - shape_value);

	COLOR.rgb = base_color.rgb;
	COLOR.a = shaped_gradient;
}
