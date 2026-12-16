module player;
import std::io;
import std::gfx;
import std::math;

const String WINDOW_TITLE   = "Change title!!!";
const int WINDOW_WIDTH      = 760;
const int WINDOW_HEIGHT     = 600;
const int WINDOW_MIN_WIDTH  = 480;
const int WINDOW_MIN_HEIGHT = 320;

macro lerp(x, y, amount) => x + (y - x) * amount;

AppState state;
struct AppState
{
	GfxWindow* win;

	uint flat_shader;
	int loc_flat_col;
	uint dyn_vao;
	uint dyn_vbo;
}
Shader flat_shader;

fn int main(String[] args)
{
	init_app();

	while (!state.win.should_close()) {
		bool visible = !state.win.is_minimized() && !state.win.is_hidden() && state.win.width > 0 && state.win.height > 0;
		
		@pool() {
			switch {
				case visible:
					while(try ev = gfx::poll()) {
						dispatch_event(&ev);
					}

					on_repaint(state.win, state.win.bounds);
			}
		};
	}
	cleanup_app();
	
	return 0;
}

fn void init_app()
{
	GfxInitOption opts = { .init_opengl, .enable_x11_resize_sync };
	gfx::init(WINDOW_TITLE, opts)!!;

	GfxRect wa = get_active_workarea();

	GfxWindowFlags wflags = { .focus, .open_gl, .allow_dnd, .transparent };
	state.win = gfx::create_window(WINDOW_TITLE, wa.width/3, wa.y, WINDOW_WIDTH, wa.height, wflags)!!;
	state.win.set_min_size({ WINDOW_MIN_WIDTH, WINDOW_MIN_HEIGHT });
	state.win.set_repaint_callback(&on_repaint);

	init_app_icon();

	load_gl();

	GfxSize initial_px = state.win.get_size_in_pixels();
	gl_viewport(0, 0, initial_px.x, initial_px.y);

	// state.flat_shader = create_shader_prog(FLAT_VS, FLAT_FS);
	Shader flat_shader = load_shader_from_memory(FLAT_VS, FLAT_FS);
	state.flat_shader = flat_shader.id;
	state.loc_flat_col = gl_get_uniform_location(state.flat_shader, "color");

	
	gl_gen_vertex_arrays(1, &state.dyn_vao);
	gl_gen_buffers(1, &state.dyn_vbo);
	gl_bind_vertex_array(state.dyn_vao);
	gl_bind_buffer(GL_ARRAY_BUFFER, state.dyn_vbo);
	// gl_enable_vertex_attrib_array(0);
	// gl_vertex_attrib_pointer(0, 2, GL_FLOAT, GL_FALSE, (int)(2 * float::size), null);
	// gl_bind_vertex_array(0);
}

fn void cleanup_app()
{
	state.win.destroy();
	gfx::finalize();
}

fn void dispatch_event(GfxEvent* e)
{
	switch (e.type) {
		case WINDOW_RESIZED:
		case SCALE_UPDATED:
			GfxSize px_sz = state.win.get_size_in_pixels();
			gl_viewport(0, 0, px_sz.x, px_sz.y);
		case KEY_PRESSED:
			// NOTE: remove this case
			if (e.key.value == ESCAPE) state.win.set_should_close(true);
		default:
			break;
	}
}

fn void on_repaint(GfxWindow* w, GfxRect rect) => @pool()
{
	(void)rect;
	GfxSize win_sz = w.fetch_size();
	GfxSize px_sz = w.get_size_in_pixels();
	gl_viewport(0, 0, px_sz.x, px_sz.y);

	gl_clear_color(0.5f, 0.09f, 0.11f, 0.996f);
	gl_color_mask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
	gl_clear(GL_COLOR_BUFFER_BIT);
	gl_color_mask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);

	draw_ui(win_sz, w.get_mouse(), null);
	
	w.swap_opengl_buffers();
}

struct CGRect @feat(MACOS, DARWIN)
{
	double x;
	double y;
	double w;
	double h;
}

extern fn uint cg_main_display_id() @cname("CGMainDisplayID") @feat(MACOS, DARWIN);
extern fn CGRect cg_display_bounds(uint display) @cname("CGDisplayBounds") @feat(MACOS, DARWIN);

fn GfxRect get_active_workarea()
{
	$if $feat(MACOS, DARWIN):
		uint main_disp = cg_main_display_id();
		CGRect bounds = cg_display_bounds(main_disp);
		int menu_bar_h = 25;
		int h = math::max(WINDOW_HEIGHT, (int)bounds.h - menu_bar_h);
		return { (int)bounds.x, (int)bounds.y + menu_bar_h, (int)bounds.w, h };
	$else
		GfxPoint mouse = gfx::get_global_mouse();
		foreach (mon : gfx::get_monitors())
		{
			GfxRect wa = mon.get_workarea();
			if (mouse.x >= wa.x && mouse.x < wa.x + wa.width &&
			    mouse.y >= wa.y && mouse.y < wa.y + wa.height)
			{
				return wa;
			}
		}
		if (try prim = gfx::get_primary_monitor())
		{
			return prim.get_workarea();
		}
		return { 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT };
	$endif
}

fn void init_app_icon()
{
	const int ICON_SZ = 64;
	char[] buf = mem::new_array(char, ICON_SZ * ICON_SZ * 4);
	defer free(buf);

	float[4] sub_offsets = { 0.25f, 0.75f, 0.25f, 0.75f };

	for (int y = 0; y < ICON_SZ; y++)
	{
		for (int x = 0; x < ICON_SZ; x++)
		{
			float accum_r = 0.0f;
			float accum_g = 0.0f;
			float accum_b = 0.0f;
			float accum_a = 0.0f;

			for (int s = 0; s < 4; s++)
			{
				float fx = (float)x + sub_offsets[s];
				float fy = (float)y + sub_offsets[(s + 1) % 4];

				float d_circ = math::hypot(fx - 32.0f, fy - 32.0f);
				float bg_alpha = math::clamp(0.5f + (30.0f - d_circ), 0.0f, 1.0f);
				if (bg_alpha <= 0.0f) continue;

				float d1 = dist_to_arc(fx, fy, 32.0f, 75.0f, 52.0f, -1.92f, -1.22f);
				float d2 = dist_to_arc(fx, fy, 32.0f, 75.0f, 43.0f, -1.86f, -1.28f);
				float d3 = dist_to_arc(fx, fy, 32.0f, 75.0f, 34.0f, -1.79f, -1.35f);

				float a1 = math::clamp(0.5f + (2.4f - d1), 0.0f, 1.0f);
				float a2 = math::clamp(0.5f + (2.4f - d2), 0.0f, 1.0f);
				float a3 = math::clamp(0.5f + (2.2f - d3), 0.0f, 1.0f);
				float wave_alpha = math::max(a1, math::max(a2, a3));

				float r = lerp(41.0f, 18.0f, wave_alpha);
				float g = lerp(242.0f, 18.0f, wave_alpha);
				float b = lerp(11.0f, 18.0f, wave_alpha);

				accum_r += r * bg_alpha;
				accum_g += g * bg_alpha;
				accum_b += b * bg_alpha;
				accum_a += bg_alpha;
			}

			int p = (y * ICON_SZ + x) * 4;
			buf[p + 0] = (char)(accum_r * 0.25f + 0.5f);
			buf[p + 1] = (char)(accum_g * 0.25f + 0.5f);
			buf[p + 2] = (char)(accum_b * 0.25f + 0.5f);
			buf[p + 3] = (char)(accum_a * 0.25f * 255.0f + 0.5f);
		}
	}

	state.win.set_icon(buf.ptr, ICON_SZ, ICON_SZ, RGBA8);
	// tray::init(buf, ICON_SZ, ICON_SZ);
}

//====================================================
// 				OGL;
//====================================================

alias GLenum     = uint;
alias GLboolean  = char;
alias GLbitfield = uint;
alias GLchar 	 = ichar;
alias GLint 	 = int;
alias GLfloat	 = float;
alias GLsizei 	 = int;
alias GLuint 	 = uint;
alias GLubyte 	 = char;

const GLenum GL_COLOR_BUFFER_BIT    = 0x00004000;
const GLboolean GL_FALSE            = 0;
const GLboolean GL_TRUE             = 1;
const GLenum GL_LINES               = 0x0001;
const GLenum GL_LINE_STRIP          = 0x0003;
const GLenum GL_TRIANGLES           = 0x0004;
const GLenum GL_SRC_ALPHA           = 0x0302;
const GLenum GL_ONE_MINUS_SRC_ALPHA = 0x0303;
const GLenum GL_BLEND               = 0x0BE2;
const GLenum GL_TEXTURE_2D          = 0x0DE1;
const GLenum GL_UNSIGNED_BYTE       = 0x1401;
const GLenum GL_FLOAT               = 0x1406;
const GLenum GL_RGBA                = 0x1908;
const GLenum GL_NEAREST             = 0x2600;
const GLenum GL_LINEAR              = 0x2601;
const GLenum GL_TEXTURE_MAG_FILTER  = 0x2800;
const GLenum GL_TEXTURE_MIN_FILTER  = 0x2801;
const GLenum GL_TEXTURE0            = 0x84C0;
const GLenum GL_ARRAY_BUFFER        = 0x8892;
const GLenum GL_DYNAMIC_DRAW        = 0x88E8;
const GLenum GL_FRAGMENT_SHADER     = 0x8B30;
const GLenum GL_VERTEX_SHADER       = 0x8B31;
const GLenum GL_COMPILE_STATUS 		= 0x8B81;
const GLenum GL_LINK_STATUS 		= 0x8B82;

alias PfnVoid_Int4         = fn void(int, int, int, int);
alias PfnVoid_Enum         = fn void(GLenum);
alias PfnVoid_Float4       = fn void(float, float, float, float);
alias PfnVoid_Bitfield     = fn void(GLbitfield);
alias PfnVoid_Bool4        = fn void(GLboolean, GLboolean, GLboolean, GLboolean);
alias PfnVoid_Enum2        = fn void(GLenum, GLenum);
alias PfnVoid_Int_UintPtr  = fn void(int, uint*);
alias PfnVoid_Enum_Uint    = fn void(GLenum, uint);
alias PfnVoid_TexImage2D   = fn void(GLenum, int, int, int, int, int, GLenum, GLenum, void*);
alias PfnVoid_Enum2_Int    = fn void(GLenum, GLenum, int);
alias PfnUint_Enum         = fn uint(GLenum);
alias PfnVoid_ShaderSource = fn void(uint, int, ichar**, int*);
alias PfnUint_Void         = fn uint();
alias PfnVoid_Uint2        = fn void(uint, uint);
alias PfnVoid_Uint         = fn void(uint);
alias PfnInt_Uint_CharPtr  = fn int(uint, char*);
alias PfnVoid_Uniform4fv   = fn void(int, int, float*);
alias PfnVoid_BufferData   = fn void(GLenum, sz, void*, GLenum);
alias PfnVoid_VertexAttrib = fn void(uint, int, GLenum, GLboolean, int, void*);
alias PfnVoid_Enum_Int2    = fn void(GLenum, int, int);
alias PfnVoid_UniformMatrix4fv = fn void(int, sz, GLboolean, float*);
alias PfnVoid_Uniform1f = fn void(GLint location, GLfloat v0);
alias PfnVoid_Uniform1i = fn void(GLint location, GLint v0);
alias PfnVoid_Uniform3fv = fn void(GLint location, GLsizei count, GLfloat* value);

alias PfnVoid_GetShaderiv = fn void(GLuint shader, GLenum pname, GLint* params);
alias PfnVoid_GetShaderInfoLog = fn void(GLuint shader, GLsizei maxLength, GLsizei* length, GLchar* infoLog);
alias PfnVoid_GetProgramiv = fn void(GLuint shader, GLenum pname, GLint* params);
alias PfnVoid_GetProgramInfoLog = fn void(GLuint shader, GLsizei maxLength, GLsizei* length, GLchar* infoLog);
alias PfnVoid_GetString = fn GLubyte*(GLenum name);

PfnVoid_Int4         gl_viewport;
PfnVoid_Enum         gl_enable;
PfnVoid_Enum         gl_disable;
PfnVoid_Float4       gl_clear_color;
PfnVoid_Bitfield     gl_clear;
PfnVoid_Bool4        gl_color_mask;
PfnVoid_Enum2        gl_blend_func;
PfnVoid_Int_UintPtr  gl_gen_textures;
PfnVoid_Int_UintPtr  gl_delete_textures;
PfnVoid_Enum_Uint    gl_bind_texture;
PfnVoid_TexImage2D   gl_tex_image_2d;
PfnVoid_Enum2_Int    gl_tex_parameter_i;
PfnUint_Enum         gl_create_shader;
PfnVoid_ShaderSource gl_shader_source;
PfnVoid_Uint         gl_compile_shader;
PfnUint_Void         gl_create_program;
PfnVoid_Uint2        gl_attach_shader;
PfnVoid_Uint         gl_link_program;
PfnVoid_Uint         gl_delete_shader;
PfnVoid_Uint         gl_delete_program;
PfnInt_Uint_CharPtr  gl_get_uniform_location;
PfnVoid_Uint         gl_use_program;
PfnVoid_Uniform4fv   gl_uniform4fv;
PfnVoid_Int_UintPtr  gl_gen_vertex_arrays;
PfnVoid_Int_UintPtr  gl_delete_vertex_arrays;
PfnVoid_Uint         gl_bind_vertex_array;
PfnVoid_Int_UintPtr  gl_gen_buffers;
PfnVoid_Int_UintPtr  gl_delete_buffers;
PfnVoid_Enum_Uint    gl_bind_buffer;
PfnVoid_BufferData   gl_buffer_data;
PfnVoid_Uint         gl_enable_vertex_attrib_array;
PfnVoid_VertexAttrib gl_vertex_attrib_pointer;
PfnVoid_Enum         gl_active_texture;
PfnVoid_Enum_Int2    gl_draw_arrays;
PfnVoid_UniformMatrix4fv gl_uniform_matrix4fv;
PfnVoid_Uniform1f  gl_uniform1f;
PfnVoid_Uniform1i  gl_uniform1i;
PfnVoid_Uniform3fv gl_uniform3fv;

PfnVoid_GetShaderiv 		gl_get_shaderiv;
PfnVoid_GetShaderInfoLog 	gl_get_shader_infolog;
PfnVoid_GetProgramiv 		gl_get_programiv;
PfnVoid_GetProgramInfoLog 	gl_get_program_infolog;
PfnVoid_GetString 			gl_get_string;
	
macro @gl_load(#fn_var, $name)
{
	#fn_var = ($Typeof(#fn_var))gfx::get_opengl_proc($name);
}

fn void load_gl()
{
	@gl_load(gl_viewport,                   "glViewport");
	@gl_load(gl_enable,                     "glEnable");
	@gl_load(gl_disable,                    "glDisable");
	@gl_load(gl_clear_color,                "glClearColor");
	@gl_load(gl_clear,                      "glClear");
	@gl_load(gl_color_mask,                 "glColorMask");
	@gl_load(gl_blend_func,                 "glBlendFunc");
	@gl_load(gl_gen_textures,               "glGenTextures");
	@gl_load(gl_delete_textures,            "glDeleteTextures");
	@gl_load(gl_bind_texture,               "glBindTexture");
	@gl_load(gl_tex_image_2d,               "glTexImage2D");
	@gl_load(gl_tex_parameter_i,            "glTexParameteri");
	@gl_load(gl_create_shader,              "glCreateShader");
	@gl_load(gl_shader_source,              "glShaderSource");
	@gl_load(gl_compile_shader,             "glCompileShader");
	@gl_load(gl_create_program,             "glCreateProgram");
	@gl_load(gl_attach_shader,              "glAttachShader");
	@gl_load(gl_link_program,               "glLinkProgram");
	@gl_load(gl_delete_shader,              "glDeleteShader");
	@gl_load(gl_delete_program,             "glDeleteProgram");
	@gl_load(gl_get_uniform_location,       "glGetUniformLocation");
	@gl_load(gl_use_program,                "glUseProgram");
	@gl_load(gl_uniform4fv,                	"glUniform4fv");
	@gl_load(gl_gen_vertex_arrays,          "glGenVertexArrays");
	@gl_load(gl_delete_vertex_arrays,       "glDeleteVertexArrays");
	@gl_load(gl_bind_vertex_array,          "glBindVertexArray");
	@gl_load(gl_gen_buffers,                "glGenBuffers");
	@gl_load(gl_delete_buffers,             "glDeleteBuffers");
	@gl_load(gl_bind_buffer,                "glBindBuffer");
	@gl_load(gl_buffer_data,                "glBufferData");
	@gl_load(gl_enable_vertex_attrib_array, "glEnableVertexAttribArray");
	@gl_load(gl_vertex_attrib_pointer,      "glVertexAttribPointer");
	@gl_load(gl_active_texture,             "glActiveTexture");
	@gl_load(gl_draw_arrays,                "glDrawArrays");
	@gl_load(gl_uniform_matrix4fv, 			"glUniformMatrix4fv");
	@gl_load(gl_uniform1f, 					"glUniform1f");
   	@gl_load(gl_uniform1i, 					"glUniform1i");
    @gl_load(gl_uniform3fv, 				"glUniform3fv");
    @gl_load(gl_get_shaderiv, 				"glGetShaderiv");
   	@gl_load(gl_get_shader_infolog, 		"glGetShaderInfoLog"); 
    @gl_load(gl_get_programiv, 				"glGetProgramiv"); 
    @gl_load(gl_get_program_infolog, 		"glGetProgramInfoLog");
    @gl_load(gl_get_string, 				"glGetString");
}
