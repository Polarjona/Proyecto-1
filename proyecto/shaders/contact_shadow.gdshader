shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Sombra de contacto falsa para el escaparate: el modelo no proyecta sombra
// (para no sombrear su propia cara), así que una mancha suave bajo los pies lo
// vuelve a asentar en la peana.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float dist = length(p);
	float alpha = 1.0 - smoothstep(0.45, 1.0, dist);
	ALBEDO = vec3(0.16, 0.02, 0.1);
	ALPHA = alpha * 0.36;
}
