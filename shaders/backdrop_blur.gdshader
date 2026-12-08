shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_lod : hint_range(0.0, 4.0, 0.05) = 1.3;
uniform float blur_radius : hint_range(0.0, 8.0, 0.1) = 2.5;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur_radius;

	vec3 col = textureLod(screen_texture, SCREEN_UV, blur_lod).rgb * 0.25;
	col += textureLod(screen_texture, SCREEN_UV + vec2(px.x, 0.0), blur_lod).rgb * 0.125;
	col += textureLod(screen_texture, SCREEN_UV - vec2(px.x, 0.0), blur_lod).rgb * 0.125;
	col += textureLod(screen_texture, SCREEN_UV + vec2(0.0, px.y), blur_lod).rgb * 0.125;
	col += textureLod(screen_texture, SCREEN_UV - vec2(0.0, px.y), blur_lod).rgb * 0.125;
	col += textureLod(screen_texture, SCREEN_UV + vec2(px.x, px.y), blur_lod).rgb * 0.0625;
	col += textureLod(screen_texture, SCREEN_UV + vec2(-px.x, px.y), blur_lod).rgb * 0.0625;
	col += textureLod(screen_texture, SCREEN_UV + vec2(px.x, -px.y), blur_lod).rgb * 0.0625;
	col += textureLod(screen_texture, SCREEN_UV + vec2(-px.x, -px.y), blur_lod).rgb * 0.0625;

	vec4 tint = COLOR;
	COLOR = vec4(mix(col, tint.rgb, tint.a), 1.0);
}
