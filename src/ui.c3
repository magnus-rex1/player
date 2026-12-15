module player;
import std::math;
import std::gfx;

const String SHADER_PREFIX @feat(EMSCRIPTEN | WASM)   = "#version 300 es\nprecision highp float;\n";
const String SHADER_PREFIX @feat(!EMSCRIPTEN & !WASM) = "#version 330 core\n";

const ZString FLAT_VS = SHADER_PREFIX +++
`
layout (location = 0) in vec2 vertexPosition;
void main() {
    gl_Position = vec4(vertexPosition, 0.0, 1.0);
}
`;

const ZString FLAT_FS = SHADER_PREFIX +++
`
uniform vec4 color;
out vec4 finalColor;
void main() {
    finalColor = color;
}
`;

fn float dist_to_arc(float px, float py, float cx, float cy, float r, float a_min, float a_max)
{
    float dx    = px - cx;
    float dy    = py - cy;
    float angle = math::atan2(dy, dx);
    if (angle >= a_min && angle <= a_max)
    {
        return math::abs(math::hypot(dx, dy) - r);
    }
    float p0x = cx + r * math::cos(a_min);
    float p0y = cy + r * math::sin(a_min);
    float p1x = cx + r * math::cos(a_max);
    float p1y = cy + r * math::sin(a_max);
    return math::min(math::hypot(px - p0x, py - p0y), math::hypot(px - p1x, py - p1y));
}

fn uint create_shader_prog(ZString vs_src, ZString fs_src)
{
    uint vs = gl_create_shader(GL_VERTEX_SHADER);
    gl_shader_source(vs, 1, (char**)&vs_src, null);
    gl_compile_shader(vs);

    uint fs = gl_create_shader(GL_FRAGMENT_SHADER);
    gl_shader_source(fs, 1, (char**)&fs_src, null);
    gl_compile_shader(fs);

    uint prog = gl_create_program();
    gl_attach_shader(prog, vs);
    gl_attach_shader(prog, fs);
    gl_link_program(prog);

    gl_delete_shader(vs);
    gl_delete_shader(fs);
    return prog;
}

fn void draw_ui(GfxSize win_sz, GfxPoint cur_m, void* )
{
    draw_rect(win_sz, { 30, 30, 30, 30 }, { 0.25f, 0.7f, 0.95f, 1.0f });
    draw_rect(win_sz, { 100, 30, 100, 100 }, { 0.25f, 0.7f, 0.95f, 1.0f });
}

fn void draw_rect(GfxSize win_sz, IntRect r, Vec4 color) => draw_rect_px(win_sz, r.x, r.y, r.width, r.height, color);

fn void draw_rect_px(GfxSize win_sz, int x, int y, int w, int h, Vec4 color)
{
	float x0 = (float)x / (float)win_sz.x * 2.0f - 1.0f;
	float y0 = 1.0f - (float)y / (float)win_sz.y * 2.0f;
	float x1 = (float)(x + w) / (float)win_sz.x * 2.0f - 1.0f;
	float y1 = 1.0f - (float)(y + h) / (float)win_sz.y * 2.0f;

	Vec2[6] quad = {
		{ x0, y0 }, { x0, y1 }, { x1, y0 },
		{ x1, y0 }, { x0, y1 }, { x1, y1 }
	};
	draw_lines(quad[..], color, GL_TRIANGLES);
}

fn void draw_lines(Vec2[] pts, Vec4 color, GLenum mode)
{
    if (pts.len == 0) return;

    gl_enable(GL_BLEND);
    gl_blend_func(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);

    gl_use_program(state.flat_shader);
    gl_uniform_4fv(state.loc_flat_col, 1, (float*)&color);

    gl_bind_vertex_array(state.dyn_vao);
    gl_bind_buffer(GL_ARRAY_BUFFER, state.dyn_vbo);
    gl_buffer_data(GL_ARRAY_BUFFER, (usz)(pts.len * Vec2::size), pts.ptr, GL_DYNAMIC_DRAW);
    gl_draw_arrays(mode, 0, (int)pts.len);
    gl_bind_vertex_array(0);
}
