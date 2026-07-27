package platform.web;

import js.html.CanvasElement;
import js.html.webgl.GL2;
import js.html.webgl.Program;
import js.html.webgl.WebGL2RenderingContext as Ctx;
import js.lib.Float32Array;

/**
	The entire draw path: one program, one quad, one instanced call.

	There is no scene graph and no per-node object — `Scene` hands over a flat
	float buffer and this uploads it. Adding a visual primitive means adding a
	branch to the fragment shader and a `kind`, never a new draw path.
**/
class Gl {
	static inline final QUAD = "
	#version 300 es
	precision highp float;

	layout(location = 0) in vec2 a_corner;   // static unit quad
	layout(location = 1) in vec4 a_rect;     // x y w h, pixels
	layout(location = 2) in vec2 a_shape;    // corner radius, border width
	layout(location = 3) in vec4 a_fill;
	layout(location = 4) in vec4 a_border;
	layout(location = 5) in vec4 a_uv;       // atlas u v uw vh
	layout(location = 6) in float a_kind;

	uniform vec2 u_viewport;

	out vec2 v_local;
	out vec2 v_half;
	out vec2 v_shape;
	out vec4 v_fill;
	out vec4 v_border;
	out vec2 v_uv;
	flat out float v_kind;

	void main() {
		vec2 px = a_rect.xy + a_corner * a_rect.zw;
		// Kernel space is y-down from the top-left; clip space is y-up.
		gl_Position = vec4((px / u_viewport) * vec2(2.0, -2.0) + vec2(-1.0, 1.0), 0.0, 1.0);

		v_half  = a_rect.zw * 0.5;
		v_local = (a_corner - 0.5) * a_rect.zw;
		v_shape = a_shape;
		v_fill  = a_fill;
		v_border = a_border;
		v_uv    = a_uv.xy + a_corner * a_uv.zw;
		v_kind  = a_kind;
	}";

	static inline final PIXEL = "
	#version 300 es
	precision highp float;

	in vec2 v_local;
	in vec2 v_half;
	in vec2 v_shape;
	in vec4 v_fill;
	in vec4 v_border;
	in vec2 v_uv;
	flat in float v_kind;

	uniform sampler2D u_atlas;

	out vec4 fragColor;

	/** Signed distance to a rounded box: negative inside. **/
	float boxSdf(vec2 p, vec2 half_, float r) {
		vec2 q = abs(p) - (half_ - r);
		return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
	}

	float median(vec3 c) {
		return max(min(c.r, c.g), min(max(c.r, c.g), c.b));
	}

	void main() {
		if (v_kind < 0.5) {
			float r = clamp(v_shape.x, 0.0, min(v_half.x, v_half.y));
			float d = boxSdf(v_local, v_half, r);
			float aa = max(fwidth(d), 1e-4);

			float outer = 1.0 - smoothstep(-aa, aa, d);
			float inner = 1.0 - smoothstep(-aa, aa, d + v_shape.y);
			vec4 c = mix(v_border, v_fill, inner);
			fragColor = vec4(c.rgb, c.a * outer);
		} else {
			// MSDF: the median of the three channels is the true distance field.
			float sd = median(texture(u_atlas, v_uv).rgb) - 0.5;
			float aa = max(fwidth(sd), 1e-4);
			fragColor = vec4(v_fill.rgb, v_fill.a * smoothstep(-aa, aa, sd));
		}
	}";

	/** Per-instance attribute layout, mirroring `Scene.STRIDE`. **/
	static final LAYOUT = [
		{loc: 1, size: 4, offset: 0}, // rect
		{loc: 2, size: 2, offset: 4}, // radius, border
		{loc: 3, size: 4, offset: 6}, // fill rgba
		{loc: 4, size: 4, offset: 10}, // border rgba
		{loc: 5, size: 4, offset: 14}, // uv rect
		{loc: 6, size: 1, offset: 18} // kind
	];

	public final gl:Ctx;

	final program:Program;
	final instances:js.html.webgl.Buffer;
	final uViewport:js.html.webgl.UniformLocation;

	public static function attach(canvas:CanvasElement):Gl {
		final gl:Ctx = cast canvas.getContextWebGL2({alpha: false, antialias: false, premultipliedAlpha: false});
		if (gl == null)
			throw "WebGL2 is required";
		return new Gl(gl);
	}

	function new(gl:Ctx) {
		this.gl = gl;
		program = link(gl);
		uViewport = gl.getUniformLocation(program, "u_viewport");

		gl.bindVertexArray(gl.createVertexArray());

		final quad = gl.createBuffer();
		gl.bindBuffer(GL2.ARRAY_BUFFER, quad);
		gl.bufferData(GL2.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), GL2.STATIC_DRAW);
		gl.enableVertexAttribArray(0);
		gl.vertexAttribPointer(0, 2, GL2.FLOAT, false, 0, 0);

		instances = gl.createBuffer();
		gl.bindBuffer(GL2.ARRAY_BUFFER, instances);
		final stride = Scene.STRIDE * 4;
		for (a in LAYOUT) {
			gl.enableVertexAttribArray(a.loc);
			gl.vertexAttribPointer(a.loc, a.size, GL2.FLOAT, false, stride, a.offset * 4);
			gl.vertexAttribDivisor(a.loc, 1);
		}

		gl.enable(GL2.BLEND);
		gl.blendFunc(GL2.SRC_ALPHA, GL2.ONE_MINUS_SRC_ALPHA);
	}

	/** Upload the atlas page. One texture, one unit, bound for good. **/
	public function texture(image:js.html.ImageElement):Void {
		final t = gl.createTexture();
		gl.activeTexture(GL2.TEXTURE0);
		gl.bindTexture(GL2.TEXTURE_2D, t);
		gl.texImage2D(GL2.TEXTURE_2D, 0, GL2.RGBA, GL2.RGBA, GL2.UNSIGNED_BYTE, image);
		gl.texParameteri(GL2.TEXTURE_2D, GL2.TEXTURE_MIN_FILTER, GL2.LINEAR);
		gl.texParameteri(GL2.TEXTURE_2D, GL2.TEXTURE_MAG_FILTER, GL2.LINEAR);
		gl.texParameteri(GL2.TEXTURE_2D, GL2.TEXTURE_WRAP_S, GL2.CLAMP_TO_EDGE);
		gl.texParameteri(GL2.TEXTURE_2D, GL2.TEXTURE_WRAP_T, GL2.CLAMP_TO_EDGE);
		gl.useProgram(program);
		gl.uniform1i(gl.getUniformLocation(program, "u_atlas"), 0);
	}

	/**
		One frame. `buffer` is `Scene.pack`'s output — the renderer holds no
		state about what it drew last, exactly like the kernel above it.
	**/
	public function draw(buffer:Array<Float>, w:Float, h:Float, background:Int):Void {
		// The uniform is in CSS pixels — the kernel's coordinates — while the
		// scissor is in device pixels. DPR lives here and nowhere else.
		gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight);
		gl.clearColor(((background >> 16) & 0xFF) / 255, ((background >> 8) & 0xFF) / 255, (background & 0xFF) / 255, 1);
		gl.clear(GL2.COLOR_BUFFER_BIT);

		final count = Std.int(buffer.length / Scene.STRIDE);
		if (count == 0)
			return;

		gl.useProgram(program);
		gl.uniform2f(uViewport, w, h);
		gl.bindBuffer(GL2.ARRAY_BUFFER, instances);
		gl.bufferData(GL2.ARRAY_BUFFER, new Float32Array(buffer), GL2.DYNAMIC_DRAW);
		gl.drawArraysInstanced(GL2.TRIANGLE_STRIP, 0, 4, count);
	}

	// ── program ───────────────────────────────────────────────────────────

	static function link(gl:Ctx):Program {
		final p = gl.createProgram();
		gl.attachShader(p, compile(gl, GL2.VERTEX_SHADER, QUAD));
		gl.attachShader(p, compile(gl, GL2.FRAGMENT_SHADER, PIXEL));
		gl.linkProgram(p);
		if (!gl.getProgramParameter(p, GL2.LINK_STATUS))
			throw "link failed: " + gl.getProgramInfoLog(p);
		return p;
	}

	static function compile(gl:Ctx, type:Int, source:String):js.html.webgl.Shader {
		// `#version` must be the first line, so the indented literal is trimmed.
		final s = gl.createShader(type);
		gl.shaderSource(s, StringTools.ltrim(source.split("\n\t").join("\n")));
		gl.compileShader(s);
		if (!gl.getShaderParameter(s, GL2.COMPILE_STATUS))
			throw "compile failed: " + gl.getShaderInfoLog(s);
		return s;
	}
}
