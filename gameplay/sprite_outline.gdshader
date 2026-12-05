shader_type canvas_item;
// Thin dark outline + optional flash tint for character sprites.
uniform vec4 outline_color : source_color = vec4(0.10, 0.05, 0.09, 0.85);
uniform float outline_width = 9.0; // in source-texture pixels (sprites are downscaled)
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);

// In fragment() COLOR already includes the texture, so keep the plain
// modulate/vertex color from vertex() to avoid darkening the sprite twice.
varying vec4 modulate;

void vertex() {
	modulate = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float edge = 0.0;
	vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		edge = max(edge, texture(TEXTURE, UV + vec2(cos(a), sin(a)) * step_uv).a);
	}
	vec4 outline = vec4(outline_color.rgb, outline_color.a * edge * (1.0 - base.a));
	vec4 col = mix(outline, base, base.a);
	col.rgb = mix(col.rgb, flash_color.rgb, flash_color.a * base.a);
	COLOR = col * modulate;
}
