..
   ---
   title: OpenGL and EGL
   description: Load OpenGL at run time, make a headless context with EGL, and read pixels back.
   tags: [opengl, egl, headless, framebuffers]
   ---

OpenGL and EGL
==============

gfxutil calls OpenGL through ``GfxUtil::GL``, a module of functions that
it loads at run time. It links no GL library: the host that owns the
context, such as a Wayland window or a headless EGL context, hands over
its function addresses once. ``GfxUtil::EGL`` makes such a context
without a window, for offscreen work, tests and tools.

.. code-block:: crystal

   require "gfxutil/gl"

   egl = GfxUtil::EGL.new
   egl.make_current
   GfxUtil::GL.load { |name| GfxUtil::EGL.proc_address(name) }

   p GfxUtil::GL.version # => {4, 6}

``require "gfxutil/gl"`` gives ``GL``, ``EGL``, ``Dmabuf`` and ``Image``.
It runs on Linux and links EGL; the text half of the shard needs more
(see ``text.rst``).

A headless context
------------------

``EGL.new`` opens the surfaceless display (``EGL_MESA_platform_surfaceless``)
and an OpenGL 4.3 core context on it. It has no default framebuffer:
draw into a ``GL::Framebuffer``. It raises ``EGL::Error`` when the
display or the context cannot be made, for example on a machine with no
GPU driver.

- ``#make_current`` makes the context current on the calling thread.
  GL calls on a thread with no current context fail or crash.
- ``EGL.proc_address(name)`` returns the address of a GL or EGL
  function, or a null pointer when there is none. It takes a ``String``
  or the ``UInt8*`` that ``GL.load`` passes.
- ``#close`` destroys the context; other contexts go on working.

Loading GL
----------

``GL.load { |name| ... }`` asks the block for the address of every
function the module knows. The block returns a null pointer for a
function the driver lacks. Calling such a function raises ``GL::Error``
(``GL: glFoo: the driver lacks it``), and so does any call before
``load`` (``GL: glFoo: GL.load has not run``). Check
``GL.loaded?(command)`` before calling one that is optional.
Load once, with a context current; in a window, pass the window's own
lookup. Calling ``load`` again loads every function again.

.. code-block:: crystal

   alias GL = GfxUtil::GL

   GL.loaded?                # => true
   GL.loaded?(:draw_arrays)  # => true
   GL.es?                    # => false
   GL.extension?("GL_KHR_debug") # => true
   GL.string(GL::VERSION)    # the driver's version string, nil without a context

``GL.loaded?`` says whether ``load`` ran. ``GL.loaded?(command)`` says
whether the driver gave one function; *command* is a ``GL::Command``,
or its symbol.

Names
-----

Functions drop the ``gl`` prefix and turn snake case:
``glClearColor`` is ``GL.clear_color``, ``glGenVertexArrays`` is
``GL.gen_vertex_arrays``. Digits stay with the word before them:
``glFramebufferTexture2D`` is ``GL.framebuffer_texture2d``. Constants
drop the ``GL_`` prefix: ``GL::COLOR_BUFFER_BIT``, ``GL::TEXTURE_2D``.
Out-parameters take pointers, as in C.

.. code-block:: crystal

   vao = 0_u32
   GL.gen_vertex_arrays(1, pointerof(vao))
   GL.bind_vertex_array(vao)

Errors
------

GL reports errors by setting a flag, not by raising.
``GL.check(what = "GL call")`` reads the flags, clears them and raises
``GL::Error`` naming *what* and every error it found. Call it after a group
of calls, not after each.

.. code-block:: crystal

   GL.enable(0x1234_u32)
   begin
     GL.check("enable")
   rescue ex : GL::Error
     ex.message # => "GL: enable: invalid enum"
   end

``GL.debug { |message| ... }`` turns on the driver's debug output
(``KHR_debug``, or core in GL 4.3) and calls the block for each message,
synchronously, on the thread that made the GL call. It returns false
when the context cannot log. A second call replaces the block. A ``GL::DebugMessage`` has ``source``, ``type``, ``id``,
``severity`` and ``text``. The block must not raise: it runs inside the
driver.

.. code-block:: crystal

   messages = [] of GL::DebugMessage
   GL.debug { |message| messages << message } # => true

Framebuffers and reading pixels
-------------------------------

``GL::Framebuffer.new(width, height, filter = GL::LINEAR)`` is a
framebuffer object with one RGBA8 color texture. ``#bind`` makes it the
draw target and sets the viewport to its size; ``#texture`` is the
texture to sample it from; ``#resize(width, height)`` replaces the
texture, whose content is then undefined; ``#delete`` frees both.

``#read_rgba`` returns its pixels as RGBA bytes, top row first, the
order an image file or ``GfxUtil::Image`` uses (GL counts rows from the
bottom). ``GL.read_rgba(width, height, framebuffer = 0)`` reads any
framebuffer the same way. With ``unpremultiply: true`` both divide the
color by alpha, for content drawn with premultiplied alpha.

.. code-block:: crystal

   target = GL::Framebuffer.new(4, 2)
   target.bind
   GL.clear_color(1.0, 0.5, 0.0, 1.0)
   GL.clear(GL::COLOR_BUFFER_BIT)
   GL.check("clear")

   pixels = target.read_rgba
   pixels.size  # => 32
   pixels[0, 4] # => Bytes[255, 128, 0, 255]

   target.delete
   egl.close

Shaders and uniform buffers are in ``shaders.rst``; images and dma-bufs
in ``images.rst``.
