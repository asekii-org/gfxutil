..
   ---
   title: Shaders and uniform buffers
   description: Compile GLSL, turn Slang into GLSL at build time, and fill uniform blocks from structs.
   tags: [shaders, slang, glsl, uniforms]
   ---

Shaders and uniform buffers
===========================

``GL::Program`` compiles and links GLSL. ``GL.slang`` turns a Slang
shader into that GLSL while your program compiles, so the shader ships
inside the binary and needs no compiler at run time.
``GL::UniformBuffer(T)`` holds one Crystal struct for a uniform block.

.. code-block:: crystal

   require "gfxutil/gl"

   alias GL = GfxUtil::GL

   VERTEX   = GL.slang("shaders/fill.slang", "vertex_main")
   FRAGMENT = GL.slang("shaders/fill.slang", "fragment_main", "INVERT")

   program = GL::Program.new(vertex: VERTEX, fragment: FRAGMENT)

All three need a GL context current on the thread, the one that made
them (see ``gl.rst``).

Programs
--------

``GL::Program.new(vertex:, fragment:, compute:)`` takes GLSL sources for
the stages it uses; each is optional. It raises ``GL::Error`` with the
driver's log when a stage does not compile or the program does not link.
The message names the stage:

.. code-block:: crystal

   begin
     GL::Program.new(vertex: "#version 430 core\nvoid main() { oops }")
   rescue ex : GL::Error
     ex.message.not_nil!.lines.first
     # => "GL: vertex shader: 0:2(20): error: syntax error, unexpected '}', expecting ',' or ';'"
   end

The log text comes from the driver and differs between drivers.

- ``#use`` makes it the current program.
- ``#uniform(name)`` returns the location of a plain uniform, -1 when
  the program has none (the compiler drops unused ones).
- ``#id`` is the GL program name, for GL calls the class does not wrap.
- ``#delete`` frees it.

Slang shaders
-------------

``GL.slang(path, entry, *defines)`` is a macro. It expands to the GLSL
4.30 core source of one entry point of a Slang module, as a ``String``.

- *path* is relative to the file that calls the macro.
- *entry* names a function marked ``[shader("vertex")]``,
  ``[shader("fragment")]`` or ``[shader("compute")]``.
- *defines* are preprocessor macros, ``"NAME"`` or ``"NAME=VALUE"``. One
  module can give several variants of an entry point.

Bindings come from attributes in the shader: ``[[vk::binding(n)]]`` for
uniform blocks, samplers and storage buffers, ``[[vk::location(n)]]``
for vertex inputs. This shader draws one triangle over the whole target
in one color, or in its inverse with ``INVERT``:

.. code-block:: hlsl

   struct Params
   {
       float4 color;
   };

   [[vk::binding(0)]] ConstantBuffer<Params> params;

   struct VertexOut
   {
       float4 position : SV_Position;
   };

   [shader("vertex")]
   VertexOut vertex_main(uint id : SV_VertexID)
   {
       // One triangle that covers the whole target.
       float2 corner = float2((id << 1) & 2, id & 2);
       VertexOut o;
       o.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
       return o;
   }

   [shader("fragment")]
   float4 fragment_main() : SV_Target
   {
   #ifdef INVERT
       return float4(1.0 - params.color.rgb, params.color.a);
   #else
       return params.color;
   #endif
   }

Building a program that calls ``GL.slang`` needs the Slang compiler: the one
the ``SLANGC`` environment variable names, else the copy downloaded before,
else ``slangc`` on ``PATH``. When there is none, the build downloads a pinned
release from GitHub, about 30 MB, checks its SHA-256 and keeps it in
``$XDG_CACHE_HOME/gfxutil/slangc``. Crystal shows nothing meanwhile, so that
first build only looks slow. The download needs Linux with glibc on x86_64 or
aarch64, and ``curl``, ``tar`` and ``sha256sum``; elsewhere install Slang or set
``SLANGC``.

A program that compiles shaders while it runs finds the compiler with
``GL::SlangCompiler.path`` (``require "gfxutil/gl/slang_compiler"``), which also
looks beside the program and never downloads. To ship one with it::

    crystal run lib/gfxutil/tools/slangc.cr -- PREFIX

puts ``slangc`` in ``PREFIX/bin``, its libraries in ``PREFIX/lib`` and the
licenses in ``PREFIX/share/licenses/slang``.

Compiled shaders are cached in
``$XDG_CACHE_HOME/gfxutil/slang`` (else ``~/.cache``); a changed module
or a different compiler builds them again. ``require "gfxutil/text"``
compiles the shard's own text shaders this way, so it always needs
``slangc`` at build time.

Uniform buffers
---------------

``GL::UniformBuffer(T).new(binding)`` makes a buffer for the uniform
block at binding point *binding*. *T* is an ``@[Extern]`` struct laid
out as std140 lays out the block: ``Float32``, ``Int32`` and ``UInt32``
fields, ``StaticArray(Float32, 2)`` aligned to 8 bytes,
``StaticArray(Float32, 4)`` aligned to 16, and padding fields where
std140 puts padding.

- ``#update(value)`` stores *value* and binds the buffer to its binding
  point.
- ``#bind`` binds it again, after other code used the binding point.
- ``#id``, ``#binding`` and ``#delete`` as for programs.

The whole example, run in a headless context:

.. code-block:: crystal

   @[Extern]
   struct Params
     property color = StaticArray(Float32, 4).new(0_f32)
   end

   egl = GfxUtil::EGL.new
   egl.make_current
   GL.load { |name| GfxUtil::EGL.proc_address(name) }

   program = GL::Program.new(vertex: VERTEX, fragment: FRAGMENT)
   params = GL::UniformBuffer(Params).new(0)
   value = Params.new
   value.color = StaticArray[0.0_f32, 0.25_f32, 1.0_f32, 1.0_f32]
   params.update(value)

   target = GL::Framebuffer.new(2, 2)
   target.bind
   vao = 0_u32
   GL.gen_vertex_arrays(1, pointerof(vao))
   GL.bind_vertex_array(vao)
   program.use
   GL.draw_arrays(GL::TRIANGLES, 0, 3)
   GL.check("draw")
   target.read_rgba[0, 4] # => Bytes[255, 191, 0, 255]

A core context draws nothing without a bound vertex array, even when the
vertex shader reads no attributes.

Gotcha: a struct is a value. ``Params.new.tap { |p| p.color = ... }``
changes a copy and leaves the result unchanged; assign to a variable,
set it, then pass the variable.
