shader_type canvas_item;

// Reads what the 3D camera has already drawn this frame.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 center = vec2(0.5);       // hit point on screen (0-1)
uniform float radius = 0.0;            // size of the pixelated circle (0 = off)
uniform float pixel_size = 14.0;       // chunkiness, in screen pixels
uniform float posterize_levels = 4.0;  // fewer colors = more "anime frame"
uniform float contrast = 1.35;         // punchier colors inside the circle

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	// Distance from the hit point, corrected for aspect ratio so the circle is round.
	vec2 d = (uv - center) * vec2(res.x / res.y, 1.0);

	if (length(d) < radius) {
		vec2 block = pixel_size * SCREEN_PIXEL_SIZE;
		vec2 puv = (floor(uv / block) + 0.5) * block;   // snap to big pixels
		vec3 c = texture(screen_tex, puv).rgb;
		c = (c - 0.5) * contrast + 0.5;                 // add contrast
		c = floor(clamp(c, 0.0, 1.0) * posterize_levels) / posterize_levels; // fewer colors
		COLOR = vec4(c, 1.0);
	} else {
		COLOR = texture(screen_tex, uv);
	}
}
