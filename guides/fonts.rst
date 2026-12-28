..
   ---
   title: Fonts
   description: Open font files for GPU text, read their metrics, and set variations, palettes and hinting.
   tags: [fonts, metrics, variable-fonts, color-fonts]
   ---

Fonts
=====

``GfxUtil::OutlineFont`` opens a font file for GPU text: its outlines go
into a ``CurveAtlas`` and are drawn at any size (see ``text.rst``). It
reads TrueType, OpenType and variable fonts, and color fonts drawn from
layered outlines (``COLR``).

.. code-block:: crystal

   require "gfxutil/text"

   font = GfxUtil::OutlineFont.open("/usr/share/fonts/google-noto/NotoSans-Regular.ttf")

``require "gfxutil/text"`` links FreeType, HarfBuzz and Fontconfig, and
needs ``slangc`` when the program is built (see ``shaders.rst``).

Opening and closing
-------------------

``OutlineFont.open(path, face_index = 0)`` opens one face of a file;
*face_index* picks a face of a collection (``.ttc``). It raises
``GfxUtil::Error`` when the file does not open, or holds only bitmaps,
as some emoji fonts do:

.. code-block:: crystal

   begin
     GfxUtil::OutlineFont.open("/x.ttf")
   rescue ex : GfxUtil::Error
     ex.message # => "cannot open /x.ttf"
   end

It takes a path, not a family name. To find the file of a family, ask
Fontconfig (``fc-match -f '%{file}' 'Noto Sans'``).

``#close`` frees the face. Call it when done: the garbage collector
frees it too, but late. Calling it twice does nothing, and ``#closed?``
says whether it ran.

Metrics
-------

``#metrics`` returns ``FontMetrics``. Sizes are in em, the font's design
size, with y up: multiply by the size in pixels.

.. code-block:: crystal

   metrics = font.metrics
   metrics.units_per_em  # => 1000
   metrics.ascender      # => 1.069
   metrics.descender     # => -0.293
   metrics.line_height   # => 1.362
   metrics.cap_height    # => 0.714
   metrics.color_format  # => GfxUtil::ColorFormat::None
   metrics.palette_count # => 0

``line_height`` is the distance between baselines. ``color_format`` is
``COLR0`` for a color font, and ``palette_count`` the number of color
palettes it has.

``#snap_size(size)`` returns the size near *size* pixels at which capital
letters are a whole number of pixels high, which makes their tops and
bottoms sharp. Pass the size in device pixels: multiply by the display's
scale first.

.. code-block:: crystal

   font.snap_size(32.0_f32) # => 32.212887

Variable fonts
--------------

``#variation=`` takes one value per axis, in the font's axis order and
units, for example a weight from 100 to 900. Leaving off trailing axes
keeps their defaults; an empty array returns to the default instance.
A font that is not variable raises ``GfxUtil::Error`` with
``Result::Unsupported``.

.. code-block:: crystal

   atlas = GfxUtil::CurveAtlas.new
   sans = GfxUtil::OutlineFont.open("/usr/share/fonts/google-noto-vf/NotoSans[wght].ttf")
   GfxUtil.measure_text(atlas, sans, "Bold").advance # => 2.1280003
   sans.variation = [700.0_f32]
   GfxUtil.measure_text(atlas, sans, "Bold").advance # => 2.22
   sans.variation = [] of Float32

Each variation keeps glyphs of its own in an atlas, so switching back
and forth costs no new outlines.

Color palettes
--------------

A color font draws each glyph as layers, each colored from a palette.

- ``#palette`` and ``#palette=`` pick the palette by index, 0 by
  default. An index past ``palette_count`` raises ``GfxUtil::Error``
  with ``Result::InvalidArgument``.
- ``#palette_info(index)`` returns ``PaletteInfo``:
  ``light_background?``, ``dark_background?`` (what the font says the
  palette suits), ``name_id`` (a name table entry, ``0xFFFF`` for none)
  and ``entry_count``.
- ``#palette_colors=`` replaces single entries, as CSS
  ``override-colors`` does. Each ``PaletteColor.new(index, color)`` gives
  an entry index and a straight sRGB RGBA color. An empty array restores
  the palette.

.. code-block:: crystal

   if font.metrics.palette_count > 0
     info = font.palette_info(0)
     font.palette = 1 if info.light_background?
     red = StaticArray[1.0_f32, 0.0_f32, 0.0_f32, 1.0_f32]
     font.palette_colors = [GfxUtil::PaletteColor.new(0_u16, red)]
   end

Hinting and emboldening
-----------------------

``#outline_style=`` changes the outlines the font puts in an atlas. An
``OutlineStyle`` has:

- ``hinting``: ``:none`` (the default) keeps the design outlines, right
  at every size. ``:light`` fits them to the pixel grid vertically,
  ``:full`` on both axes. Hinted outlines are right at one size only, so
  hinting needs ``pixels_per_em``, the size in device pixels the text is
  drawn at, and the pen placed on whole pixels.
- ``autohint``: use FreeType's autohinter instead of the font's own
  instructions.
- ``embolden``: thicken the outlines by this many em, stored in the
  atlas. This is cheaper to draw than ``Style#dilation`` (see
  ``text.rst``), but each value keeps glyphs of its own.

.. code-block:: crystal

   font.outline_style = GfxUtil::OutlineStyle.new(hinting: :full, pixels_per_em: 16.0_f32)

   begin
     font.outline_style = GfxUtil::OutlineStyle.new(hinting: :light)
   rescue ex : GfxUtil::Error
     ex.result # => GfxUtil::Result::InvalidArgument
   end

Leave hinting off for color fonts and for text that scales or moves
smoothly.

Font settings
-------------

``GfxUtil::Font`` holds value types for a host's font settings, such as
a terminal's configuration file. They parse and print text; drawing
does not take them.

- ``Font::Hinting``: ``None``, ``Light``, ``Full``, as above.
- ``Font::Synthetic``: flags ``Bold``, ``Italic``, ``BoldItalic``, the
  styles a host may make from the regular outlines when the font lacks
  them.
- ``Font::Adjust``: a change to a metric, in logical pixels or a
  percentage. ``Adjust.parse`` takes ``"1"``, ``"-0.5"`` or ``"10%"``
  and raises ``ArgumentError`` for anything else.
- ``Font::CodepointMap``: code point ranges drawn with one font.
  ``CodepointMap.parse(ranges, spec)`` takes a comma-separated list of
  ranges (``E000-F8FF``, ``U+2665``) and the sets ``powerline``,
  ``nerd``, ``pua``, ``box``, ``braille`` and ``emoji``. A *spec* of
  ``none`` or empty keeps the usual fonts (``spec`` is nil). It raises
  ``ArgumentError`` for a bad range or an unknown set. ``to_s`` writes
  ``ranges=spec``, ``none`` for nil, the two strings ``parse`` reads
  back.

.. code-block:: crystal

   GfxUtil::Font::Adjust.parse("10%").to_s # => "10%"
   GfxUtil::Font::Adjust.parse("-0.5").amount # => -0.5

   map = GfxUtil::Font::CodepointMap.parse("powerline", "Symbols Nerd Font")
   map.to_s # => "U+E0A0-U+E0A3,U+E0B0-U+E0D7=Symbols Nerd Font"
