shader_type canvas_item;
render_mode unshaded;

uniform sampler2D state_tex;           // Textura con el estado anterior
uniform bool paused = false;           // true => no avanza (pero permite pintar)
uniform vec2 brush_uv = vec2(-1.0);    // UV del ratón [0..1] o (-1,-1) si fuera
uniform bool brush_down = false;       // ¿ratón pulsado?
uniform bool erase = false;            // false=pintar (vivo), true=borrar (muerto)
uniform int grid = 500;                // tamaño del tablero (500)
uniform int brush_side = 1;            // lado del pincel en celdas (1 => 1x1)
uniform bool randomize = false;
uniform float rand_seed = 0.0;
uniform bool step = false;
// Forma arbitraria (matriz 0/1) para estampar como pincel
uniform sampler2D shape_tex;           // textura con la forma (R=0/1)
uniform ivec2 shape_size = ivec2(0);   // tamaño en celdas (ancho, alto)
uniform bool shape_use = false;        // si true, usa shape en lugar de brush_side cuadrado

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

        if (!paused || step) {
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

        // pincel / forma (estampa matriz 0/1 si shape_use=true; si no, usa bloque cuadrado)
        if (brush_down && brush_uv.x >= 0.0) {
            vec2 bcell = floor(brush_uv * g);
            if (shape_use && shape_size.x > 0 && shape_size.y > 0) {
                // límites de la forma
                float bx0 = bcell.x;
                float by0 = bcell.y;
                float bx1 = bx0 + float(shape_size.x);
                float by1 = by0 + float(shape_size.y);
                if (cell.x >= bx0 && cell.x < bx1 && cell.y >= by0 && cell.y < by1) {
                    vec2 local = cell - vec2(bx0, by0); // [0 .. shape_size)
                    vec2 suv = (floor(local) + 0.5) / vec2(float(max(1, shape_size.x)), float(max(1, shape_size.y)));
                    float sv = step(0.5, texture(shape_tex, suv).r);
                    if (sv > 0.5) {
                        out_state = erase ? 0.0 : 1.0; // solo afecta donde la forma tiene 1
                    }
                }
            } else {
                // bloque cuadrado brush_side x brush_side
                float bx0 = bcell.x;
                float by0 = bcell.y;
                float bx1 = bx0 + float(brush_side);
                float by1 = by0 + float(brush_side);
                if (cell.x >= bx0 && cell.x < bx1 && cell.y >= by0 && cell.y < by1) {
                    out_state = erase ? 0.0 : 1.0;
                }
            }
        }
        COLOR = vec4(out_state, out_state, out_state, 1.0);
    }
}
