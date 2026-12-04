shader_type canvas_item;

void fragment() {
	vec2 pixels = min(UV, vec2(1.0) - UV) / SCREEN_PIXEL_SIZE;
	float edge_distance = min(pixels.x, pixels.y);
	float opacity = 0.75 * (1.0 - smoothstep(0.0, 120.0, edge_distance));
	COLOR = vec4(0.75, 0.01, 0.025, opacity);
}
