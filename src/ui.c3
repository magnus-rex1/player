module player;
import std::math;
import std::gfx;
import std::collections::list;
import std::io;

struct Vertex {
    float[3] pos;
    float[2] uv;
    float[4] color;
}

struct RenderState {
    int width;
    int height;
    List{Vertex} vbuffer;
}

RenderState renderState;

const String SHADER_PREFIX @feat(EMSCRIPTEN | WASM)   = "#version 300 es\nprecision highp float;\n";
const String SHADER_PREFIX @feat(!EMSCRIPTEN & !WASM) = "#version 330 core\n";

const ZString FLAT_VS = SHADER_PREFIX +++
`
layout (location = 0) in vec3 vertexPosition;
layout (location = 1) in vec2 aTexCoords;

out vec2 TexCoords;

uniform mat4 proj;
uniform mat4 model;

void main() {
    TexCoords = aTexCoords;
    gl_Position = proj * model * vec4(vertexPosition, 1.0);
}
`;

const ZString FLAT_FS = SHADER_PREFIX +++
`
out vec4 finalColor;
in vec2 TexCoords;

uniform vec4 color;
uniform vec3      iResolution;           // viewport resolution (in pixels)
uniform float     iTime;                 // shader playback time (in seconds)
uniform float     iTimeDelta;            // render time (in seconds)
uniform int       iFrame;                // shader playback frame
uniform vec4      iMouse;                // mouse pixel coords. xy: current (if MLB down), zw: click
uniform vec4      iDate;                 // (year, month, day, time in seconds)
uniform sampler2D iChannel0;             // input channel (change to samplerCube if using a cubemap)
uniform sampler2D iChannel1;
uniform sampler2D iChannel2;
uniform sampler2D iChannel3;

float sdCircle(vec2 p, float r)
{
    return length(p) - r;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    // vec2 p = (2.0*fragCoord-iResolution.xy)/min(iResolution.x,iResolution.y);
    // vec2 p = (2.0*fragCoord-TexCoords.xy)/min(TexCoords.x, TexCoords.y);
    vec2 p = TexCoords - 0.5;
    vec2 m = (2.0*iMouse.xy-iResolution.xy)/min(iResolution.x,iResolution.y);

	float d = sdCircle(p,0.5);
    
	// coloring
    vec3 col = (d>0.0) ? vec3(0.9,0.6,0.3) : vec3(0.65,0.85,1.0);
    col *= 1.0 - exp(-6.0*abs(d));
	col *= 0.8 + 0.2*cos(150.0*d);
	col = mix( col, vec3(1.0), 1.0-smoothstep(0.0,0.01,abs(d)) );

    if( iMouse.z>0.001 )
    {
    d = sdCircle(m,0.5);
    col = mix(col, vec3(1.0,1.0,0.0), 1.0-smoothstep(0.0, 0.005, abs(length(p-m)-abs(d))-0.0025));
    col = mix(col, vec3(1.0,1.0,0.0), 1.0-smoothstep(0.0, 0.005, length(p-m)-0.015));
    }

	fragColor = vec4(col,1.0);
    // fragColor = color;
    // fragColor = vec4(TexCoords.x, TexCoords.y, 0.5, 1.0);
}

void main() {
    mainImage(finalColor, gl_FragCoord.xy);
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
    gl_shader_source(vs, 1, (ichar**)&vs_src, null);
    gl_compile_shader(vs);

    uint fs = gl_create_shader(GL_FRAGMENT_SHADER);
    gl_shader_source(fs, 1, (ichar**)&fs_src, null);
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
	draw_rect(10, 10, 300, 30);
	draw_rect(300, 100, 300, 300);

	end_frame(win_sz, cur_m);
}

fn void draw_rect(int x, int y, int w, int h)
{
	renderState.vbuffer.push({{ x, y, 0.0f}, {0.0f, 1.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
	renderState.vbuffer.push({{ (float)(x + w), y, 0.0f}, {1.0f, 1.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
	renderState.vbuffer.push({{ (float)(x + w),  (float)(y - h), 0.0f}, {1.0f, 0.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
	
	renderState.vbuffer.push({{ x,  y, 0.0f}, {0.0f, 1.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
	renderState.vbuffer.push({{ (float)(x + w),  (float)(y - h), 0.0f}, {1.0f, 0.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
	renderState.vbuffer.push({{ x,  (float)(y - h), 0.0f}, {0.0f, 0.0f}, {1.0f, 0.0f, 0.0f, 1.0f}});
}

// fn void draw_rect(GfxSize win_sz, IntRect r, Vec4 color) => draw_rect_px(win_sz, r.x, r.y, r.width, r.height, color);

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
    gl_uniform4fv(state.loc_flat_col, 1, (float*)&color);

    gl_bind_vertex_array(state.dyn_vao);
    gl_bind_buffer(GL_ARRAY_BUFFER, state.dyn_vbo);
    gl_buffer_data(GL_ARRAY_BUFFER, (usz)(pts.len * Vec2::size), pts.ptr, GL_DYNAMIC_DRAW);
    gl_draw_arrays(mode, 0, (int)pts.len);
    gl_bind_vertex_array(0);
}

fn void end_frame(GfxSize win_sz, GfxPoint cur_m)
{
    gl_enable(GL_BLEND);
    gl_blend_func(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);

    Vec4 color = { 0.0f, 1.0f, 1.0f, 1.0f };
    gl_use_program(state.flat_shader);
    gl_uniform4fv(state.loc_flat_col, 1, (float*)&color);
    
    gl_bind_vertex_array(state.dyn_vao);
    gl_bind_buffer(GL_ARRAY_BUFFER, state.dyn_vbo);
    gl_buffer_data(GL_ARRAY_BUFFER, (usz)(renderState.vbuffer.len() * 9 * float::size), renderState.vbuffer.entries, GL_DYNAMIC_DRAW);

    gl_enable_vertex_attrib_array(0);
	gl_vertex_attrib_pointer(0, 3, GL_FLOAT, GL_FALSE, (int)(9 * float::size), null);

	gl_enable_vertex_attrib_array(1);
	gl_vertex_attrib_pointer(1, 2, GL_FLOAT, GL_FALSE, (int)(9 * float::size), (void*)(3 * float::size));

    
    flat_shader.set_vec3(gl_get_uniform_location(flat_shader.id, "iResolution"), { 300, 300, 0.0f });
    flat_shader.set_vec4(gl_get_uniform_location(flat_shader.id, "iMouse"), { cur_m.x, cur_m.y, 0.2f, 1.0f });
    
    Mat4 proj_mat = matrix::ortho(0.0f, win_sz.x, win_sz.y, -300.0f, 0.0f, 1.0f);
    Mat4 model_mat = matrix::IDENTITY4;

    int proj_loc = gl_get_uniform_location(state.flat_shader, "proj");
    int model_loc = gl_get_uniform_location(state.flat_shader, "model");
    
    gl_uniform_matrix4fv(proj_loc, 1, GL_FALSE, proj_mat.m[..]);
    gl_uniform_matrix4fv(model_loc, 1, GL_FALSE, model_mat.m[..]);
    
    gl_draw_arrays(GL_TRIANGLES, 0, (int)renderState.vbuffer.len());
    gl_bind_vertex_array(0);

    renderState.vbuffer.clear();
}

struct Shader {
    uint id;
}

fn void Shader.destroy(&self)
{
    if (self.id != 0) {
        gl_delete_program(self.id);
        self.id = 0;
    }
}

fn void Shader.set_float(&self, int loc, float val)
{
    if (loc < 0) return;

    gl_use_program(self.id);
    gl_uniform1f(loc, val);
}

fn void Shader.set_vec3(&self, int loc, Vec3 val)
{
    if (loc < 0) return;

    gl_use_program(self.id);
    gl_uniform3fv(loc, 1, (float*)&val);
}

fn void Shader.set_vec4(&self, int loc, Vec4 val)
{
    if (loc < 0) return;

    gl_use_program(self.id);
    gl_uniform4fv(loc, 1, (float*)&val);
}

fn void Shader.set_int(&self, int loc, int val)
{
    if (loc < 0) return;

    gl_use_program(self.id);
    gl_uniform1i(loc, val);
}

fn Shader load_shader_from_memory(ZString vs_src, ZString fs_src)
{
	uint vs = gl_create_shader(GL_VERTEX_SHADER);
	gl_shader_source(vs, 1, (GLchar**)&vs_src, null);
	gl_compile_shader(vs);

	int success;
	ichar[512] infoLog;
	gl_get_shaderiv(vs, GL_COMPILE_STATUS, &success);
	if (!success) {
		gl_get_shader_infolog(vs, 512, null, &infoLog);
		io::printfn("VERTEX SHADER: %s", (ZString)&infoLog);
	}

	uint fs = gl_create_shader(GL_FRAGMENT_SHADER);
	gl_shader_source(fs, 1, (GLchar**)&fs_src, null);
	gl_compile_shader(fs);

	gl_get_shaderiv(fs, GL_COMPILE_STATUS, &success);
	if (!success) {
		gl_get_shader_infolog(fs, 512, null, &infoLog);
		io::printfn("FRAGMENT SHADER: %s", (ZString)&infoLog);
	}

	uint prog = gl_create_program();
	gl_attach_shader(prog, vs);
	gl_attach_shader(prog, fs);
	gl_link_program(prog);

	gl_get_programiv(prog, GL_LINK_STATUS, &success);
	if (!success) {
		gl_get_program_infolog(prog, 512, null, &infoLog);
		io::printfn("SHADER PROGRAM: %s", (ZString)&infoLog);
	}

	gl_delete_shader(vs);
	gl_delete_shader(fs);

	return { .id = prog };
}
