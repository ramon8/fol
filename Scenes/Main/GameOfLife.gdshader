shader_type canvas_item;
render_mode unshaded;

uniform sampler2D state_tex;           // Textura con el estado anterior
uniform bool paused = false;           // true => no avanza (pero permite pintar)
uniform vec2 brush_uv = vec2(-1.0);    // UV del ratón [0..1] o (-1,-1) si fuera
uniform bool brush_down = false;       // ¿ratón pulsado?
uniform bool erase = false;            // false=pintar (vivo), true=borrar (muerto)
uniform int grid = 500;                // tamaño del tablero (500)
uniform bool randomize = false;
uniform float rand_seed = 0.0;

float sample_cell(vec2 uv) {
    float g = float(grid);
    vec2 texel = 1.0 / vec2(g);
    // muestreamos en el centro de la celda más cercana (evita filtros)
    vec2 snapped = (floor(uv * g) + 0.5) * texel;
    return step(0.5, texture(state_tex, snapped).r);
}

void fragment() {
	if (randomize) {
	    // hash-based pseudo-random generator
	    vec2 pos = floor(UV * float(grid));
	    float rnd = fract(sin(dot(pos, vec2(12.9898, 78.233)) + rand_seed) * 43758.5453);
	    float state = step(0.5, rnd); // 0 or 1
	    COLOR = vec4(state, state, state, 1.0);
	} else {
        float g = float(grid);
        vec2 texel = 1.0 / vec2(g);

        vec2 cell = floor(UV * g);
        float s = sample_cell(UV); // estado actual 0/1

        float out_state = s;

        if (!paused) {
            // cuenta vecinas (con wrapping)
            float n = 0.0;
            for (int j = -1; j <= 1; j++) {
                for (int i = -1; i <= 1; i++) {
                    if (i == 0 && j == 0) continue;
                    vec2 uvn = fract(UV + vec2(float(i), float(j)) * texel);
                    n += sample_cell(uvn);
                }
            }

            // reglas de Conway
            if (s > 0.5) {
                out_state = (n == 2.0 || n == 3.0) ? 1.0 : 0.0;
            } else {
                out_state = (n == 3.0) ? 1.0 : 0.0;
            }
        }

        // pincel (añadir/quitar célula exactamente en la celda del ratón)
        if (brush_down && brush_uv.x >= 0.0) {
            vec2 bcell = floor(brush_uv * g);
            if (all(equal(bcell, cell))) {
                out_state = erase ? 0.0 : 1.0;
            }
        }
        COLOR = vec4(out_state, out_state, out_state, 1.0);
    }
}
