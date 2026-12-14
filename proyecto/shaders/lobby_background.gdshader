shader_type canvas_item;
render_mode unshaded;

// Fondo del lobby: cielo de caramelo. Degradado de azul a celeste, nubes de
// crema, colinas de menta al pie, confeti de cuatro tonos y un foco dorado
// detrás de la peana. El protagonista sigue siendo el corredor.

uniform vec4 sky_top : source_color = vec4(0.310, 0.765, 1.0, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.788, 0.957, 1.0, 1.0);
uniform vec4 cream : source_color = vec4(1.0, 0.969, 0.902, 1.0);
uniform vec4 sun : source_color = vec4(1.0, 0.784, 0.239, 1.0);
uniform vec4 pink : source_color = vec4(1.0, 0.302, 0.616, 1.0);
uniform vec4 aqua : source_color = vec4(0.184, 0.851, 0.941, 1.0);
uniform vec4 mint : source_color = vec4(0.357, 0.890, 0.651, 1.0);
uniform vec4 plum : source_color = vec4(0.290, 0.118, 0.478, 1.0);
uniform vec2 burst_center = vec2(0.5, 0.58);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Mancha elíptica suave; sirve para nubes y para el halo de la peana.
float blob(vec2 uv, vec2 center, vec2 radius, float edge) {
	vec2 d = (uv - center) / radius;
	return 1.0 - smoothstep(1.0 - edge, 1.0, length(d));
}

void fragment() {
	vec2 uv = UV;

	// Cielo: azul arriba, celeste abajo.
	vec3 col = mix(sky_top.rgb, sky_bottom.rgb, smoothstep(0.0, 1.0, uv.y));

	// Sol de caramelo tras la peana: un halo corto, sin rayos dibujados.
	float halo = blob(uv, burst_center, vec2(0.40, 0.34), 1.0);
	col = mix(col, sun.rgb, halo * 0.16);

	// Nubes: manchas de crema bien asentadas, no niebla a ras de suelo.
	float clouds = 0.0;
	clouds = max(clouds, blob(uv, vec2(0.22, 0.25), vec2(0.15, 0.075), 0.55));
	clouds = max(clouds, blob(uv, vec2(0.31, 0.21), vec2(0.09, 0.055), 0.55));
	clouds = max(clouds, blob(uv, vec2(0.70, 0.23), vec2(0.16, 0.07), 0.55));
	clouds = max(clouds, blob(uv, vec2(0.80, 0.19), vec2(0.10, 0.055), 0.55));
	clouds = max(clouds, blob(uv, vec2(0.56, 0.37), vec2(0.09, 0.04), 0.6));
	col = mix(col, cream.rgb, clouds * 0.85);

	// Colinas al pie: primero la lejana, más pálida, y luego la de menta.
	float far_hills = 0.830 + 0.022 * sin(uv.x * 4.0 + 2.1);
	float far_band = smoothstep(far_hills - 0.004, far_hills + 0.004, uv.y);
	col = mix(col, mix(mint.rgb, cream.rgb, 0.45), far_band * 0.55);
	float near_hills = 0.890 + 0.028 * sin(uv.x * 6.5 + 0.8) + 0.012 * sin(uv.x * 15.0);
	float near_band = smoothstep(near_hills - 0.004, near_hills + 0.004, uv.y);
	col = mix(col, mint.rgb, near_band * 0.95);

	// Confeti: diamantes de chicle, turquesa, sol y crema, separados y escasos.
	vec2 cells = vec2(30.0, 17.0);
	vec2 cell = floor(uv * cells);
	vec2 local = fract(uv * cells) - 0.5;
	float h = hash(cell);
	float diamond = 1.0 - smoothstep(0.09, 0.15, abs(local.x) + abs(local.y));
	float pieces = step(0.975, h) * diamond;
	vec3 confetti = h < 0.30 ? pink.rgb : (h < 0.55 ? aqua.rgb : (h < 0.80 ? sun.rgb : cream.rgb));
	col = mix(col, confetti, pieces * 0.9);

	// Viñeta apenas insinuada: el cielo no debe apagarse por los bordes.
	float vignette = smoothstep(0.72, 1.25, length((uv - 0.5) * vec2(1.1, 1.0)));
	col = mix(col, plum.rgb, vignette * 0.08);

	COLOR = vec4(col, 1.0);
}
