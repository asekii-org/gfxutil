..
   ---
   title: GPU text
   description: Draw sharp text and paths at any size and angle from glyph outlines.
   tags: [text, glyphs, paths, atlas, opengl]
   ---

GPU text
========

gfxutil draws text on the GPU from glyph outlines, sharp at every size,
angle and scale, with no glyph bitmaps. Three parts work together:

- a ``CurveAtlas`` holds the outlines of the glyphs in use, as curves
  and bands of a grid, in two textures' worth of data;
- ``GfxUtil.emit_text`` and its siblings turn text into ``Instance``
  values, one quad per glyph;
- a ``TextRenderer`` uploads the atlas and draws the instances with GL.

.. code-block:: crystal

   require "gfxutil"

   alias GL = GfxUtil::GL

   egl = GfxUtil::EGL.new
   egl.make_current
   GL.load { |name| GfxUtil::EGL.proc_address(name) }

   WIDTH  = 160
   HEIGHT =  64

   font = GfxUtil::OutlineFont.open("/usr/share/fonts/google-noto/NotoSans-Regular.ttf")
   atlas = GfxUtil::CurveAtlas.new
   size = font.snap_size(32.0_f32)

   # Em units, y up, to pixels, y down: the baseline starts at (10, 40).
   style = GfxUtil::Style.new(
     transform: StaticArray[size, 0.0_f32, 0.0_f32, -size, 10.0_f32, 40.0_f32],
     color: StaticArray[1.0_f32, 1.0_f32, 1.0_f32, 1.0_f32])
   instances = GfxUtil.emit_text(atlas, font, style, "Hello")
   instances.size # => 5

   # Pixels, y down, to clip space; column-major.
   mvp = StaticArray[
     2.0_f32 / WIDTH, 0.0_f32, 0.0_f32, 0.0_f32,
     0.0_f32, -2.0_f32 / HEIGHT, 0.0_f32, 0.0_f32,
     0.0_f32, 0.0_f32, 1.0_f32, 0.0_f32,
     -1.0_f32, 1.0_f32, 0.0_f32, 1.0_f32,
   ]

   renderer = GfxUtil::TextRenderer.new { |name| GfxUtil::EGL.proc_address(name) }
   target = GL::Framebuffer.new(WIDTH, HEIGHT)
   target.bind
   GL.clear_color(0.0, 0.0, 0.0, 0.0)
   GL.clear(GL::COLOR_BUFFER_BIT)

   renderer.sync(atlas)
   renderer.draw(instances, mvp, WIDTH.to_f32, HEIGHT.to_f32)

``require "gfxutil/text"`` (or ``"gfxutil"``) gives these types. Its
shaders are Slang, compiled while your program builds, so the build
needs ``slangc``, which it downloads when there is none (see
``shaders.rst``). Fonts are in ``fonts.rst``.

Coordinates
-----------

Three spaces meet here:

- Outlines are in em, y up, the origin on the baseline at the pen.
- ``Style#transform`` maps em to object space: an affine
  ``{a, b, c, d, e, f}`` with ``x' = a*x + c*y + e`` and
  ``y' = b*x + d*y + f``. Object space is whatever your ``mvp`` takes,
  usually pixels.
- The ``mvp`` passed to ``draw`` maps object space to clip space, as a
  column-major 4x4 matrix.

In pixels with y down, as most windows count, text at size *s* with the
baseline at (*x*, *y*) has the transform ``{s, 0, 0, -s, x, y}``: the
negative *d* turns the y-up outlines upright. ``{s, 0, 0, s, x, y}``
draws them upside down below the baseline. Rotation and slant go in
the same matrix, and stay sharp.

The atlas
---------

``CurveAtlas.new(desc = CurveAtlasDesc.new)`` starts empty. Glyphs go in
the first time text uses them, and stay: the atlas only grows. One
atlas serves any number of fonts and sizes, since outlines have no
size.

- ``#glyph(font, id)`` returns the ``Glyph`` for a glyph index, adding
  it. A ``Glyph`` has ``advance`` and ``bounds`` in em, and ``empty?``
  for glyphs with no outline, such as a space.
- ``#add_text(font, text)`` adds the glyphs of a string, and
  ``#add_glyphs(font, ids, threads = 1)`` a list of indices, with
  *threads* threads.
- ``#curves`` and ``#bands`` are the two ``Plane`` values a renderer
  uploads; ``#id`` changes when they are replaced rather than grown.

``CurveAtlasDesc`` sets ``initial_rows``, ``max_bands`` (1 to 256, the
grid each glyph is cut into; 16 by default), ``cubic_tolerance`` and
``band_slack``. A zero field takes its default. The defaults suit text.

Emitting text
-------------

``GfxUtil.emit_text(atlas, font, style, text)`` returns an
``Array(Instance)``, adding the glyphs it needs to the atlas. A
monochrome glyph gives one instance and a color glyph one per layer;
spaces and other empty glyphs give none. ``'\n'`` starts the next line,
``line_height`` lower.

.. code-block:: crystal

   GfxUtil.emit_text(atlas, font, style, "a b\nc").size # => 3

It maps characters to glyphs one by one and applies the font's ``kern``
table: it does not shape. For ligatures, complex scripts and
OpenType features, shape with HarfBuzz yourself and pass the result to
``GfxUtil.emit_glyphs(atlas, font, style, glyphs)``: each
``Placement.new(glyph_id, x, y)`` is a glyph index (not a code point)
at a pen position in em, y up.

.. code-block:: crystal

   glyphs = [GfxUtil::Placement.new(36_u32, 0.0_f32, 0.0_f32),
             GfxUtil::Placement.new(37_u32, 0.6_f32, 0.0_f32)]
   GfxUtil.emit_glyphs(atlas, font, style, glyphs).size # => 2

``GfxUtil.measure_text(atlas, font, text)`` returns ``TextMetrics`` in em:
``advance`` (the widest line), ``lines``, ``line_height`` and
``bounds``, the inked box ``{x0, y0, x1, y1}`` with y up from the first
baseline. Multiply by the size for pixels.

.. code-block:: crystal

   metrics = GfxUtil.measure_text(atlas, font, "Hello\nworld")
   metrics.advance # => 2.677
   metrics.lines   # => 2
   metrics.bounds  # => StaticArray[0.011001587, -1.3720021, 2.5917852, 0.7597656]

The emit calls raise ``GfxUtil::Error`` when the transform is singular,
an effect is invalid, or a frozen atlas lacks a glyph.

Styles
------

``Style.new`` takes:

- ``transform``: em to object space, as above; the identity when nil.
- ``color``: straight RGBA, white when nil. Instances carry it
  premultiplied. Color glyphs use it for their foreground layers.
- ``optical_weight``: thickens light or small text a little, by
  boosting coverage.
- ``dilation``: moves every edge out (positive, a faux bold or an
  outline drawn under the regular text) or in (negative), in pixels,
  with round corners. It costs a slower shader for the draw that holds
  such instances; ``OutlineStyle#embolden`` is the cheaper fixed
  alternative (see ``fonts.rst``).
- ``monochrome``: draws color glyphs as their plain outline in
  ``color``.

.. code-block:: crystal

   bold = GfxUtil::Style.new(transform: style.transform, color: style.color, dilation: 1.0_f32)
   renderer.draw(GfxUtil.emit_text(atlas, font, bold, "Hello"), mvp, WIDTH.to_f32, HEIGHT.to_f32)

Drawing
-------

``TextRenderer.new { |name| ... }`` takes the same lookup as
``GL.load``, with a GL 4.3 core context current. It raises
``GfxUtil::Error`` with ``Result::Unsupported`` on an older context and
``Result::Backend`` when its shaders fail.

- ``#sync(atlas)`` uploads what the atlas gained since the last sync,
  or all of it when ``atlas.id`` changed. Call it after emitting and
  before drawing, every frame; drawing first raises ``Result::Backend``.
- ``#draw(instances, mvp, viewport_width, viewport_height)`` draws into
  the bound framebuffer. The viewport size, in pixels, sets how far a
  pixel reaches in object space, for antialiasing and ``dilation``.
- ``#close`` frees its GL objects, with the context current.

``draw`` changes GL state and leaves it so: it enables blending with
``ONE, ONE_MINUS_SRC_ALPHA`` (premultiplied alpha), binds textures to
units 0 and 1, uses its program and binds its uniform buffer. Set your
own state again after it.

Text that stays the same between frames can live on the GPU as a
``TextBatch``:

- ``#create_batch(instances)`` uploads instances once;
- ``#update_batch(batch, instances)`` replaces them;
- ``#draw_batch(batch, mvp, w, h)`` draws them all, and
  ``#draw_batch_range(batch, first, count, mvp, w, h)`` a slice;
- ``#destroy_batch(batch)`` frees it. ``#close`` does not free batches.

.. code-block:: crystal

   batch = renderer.create_batch(instances)
   renderer.draw_batch(batch, mvp, WIDTH.to_f32, HEIGHT.to_f32)
   renderer.draw_batch_range(batch, 0, 1, mvp, WIDTH.to_f32, HEIGHT.to_f32) # just "H"
   renderer.destroy_batch(batch)

   renderer.close
   font.close
   egl.close

Paths
-----

``GfxUtil::Path`` builds an outline of its own, drawn as text is: icons,
rounded boxes, cursors. ``move_to`` starts a contour; ``line_to``,
``quad_to(cx, cy, x, y)`` and ``cubic_to(c1x, c1y, c2x, c2y, x, y)``
extend it; contours close by themselves. Each call returns the path, so
calls chain. Coordinates have y up, in any unit.

``atlas.add_path(path, fill = :nonzero, embolden = 0)`` stores it and
returns a ``Shape``, scaled into a unit square; its ``origin`` and
``scale`` map that square back to the path's units.
``GfxUtil.emit_shape(style, shape)`` returns its ``Instance``, or nil
for an empty path.

.. code-block:: crystal

   square = GfxUtil::Path.new
   square.move_to(0, 0).line_to(1, 0).line_to(1, 1).line_to(0, 1)
   shape = atlas.add_path(square)
   shape.glyph.bounds # => StaticArray[0.0, 0.0, 1.0, 1.0]
   GfxUtil.emit_shape(style, shape) # an Instance

Gotchas:

- The atlas does not cache paths: each ``add_path`` stores a new copy.
  Keep the ``Shape`` and emit it every frame.
- ``line_to`` before ``move_to`` raises ``GfxUtil::Error`` ("no contour
  is open; call move_to first"); a NaN or infinite coordinate raises
  "coordinates must be finite".

Freezing and trimming
---------------------

An atlas that only grows suits most programs. Two calls bound it:

- ``#freeze(shrink = false)`` stops it growing, after warming it with
  ``add_text``/``add_glyphs``. A frozen atlas raises ``Result::Frozen``
  ("glyph missing from frozen atlas") for any glyph or path it lacks.
  ``frozen?`` says whether it is frozen.
- ``#tick`` marks a frame, once per frame. ``#trim(periods = 0)``
  rebuilds the atlas with only the glyphs used in the last *periods*
  ticks.
- ``#clear`` empties it and unfreezes it.

``trim`` and ``clear`` change ``atlas.id``: instances and ``Shape``
values made before are invalid. Emit again, add paths again, and
``sync`` before the next draw.
