# gfxutil

GPU graphics for Crystal: OpenGL loaded at run time, surfaceless EGL
contexts and dma-bufs, RGBA images, and text shaped with HarfBuzz and drawn
from its outlines on the GPU with Eric Lengyel's Slug algorithm, sharp at
any size and transform. Fonts come from Fontconfig and FreeType, color
glyphs from COLR/CPAL.

Linux; it links EGL, FreeType, HarfBuzz and Fontconfig, and no GL library.

## Installation

Add the dependency to your `shard.yml`:

```yaml
dependencies:
  gfxutil:
    github: asekii-org/gfxutil
```

Building code that requires `gfxutil/text` (or plain `gfxutil`) needs the
Slang compiler: the one named by `SLANGC`, else `slangc` on `PATH`. On Linux
with glibc (x86_64, aarch64) a build that finds neither downloads a pinned
release from GitHub, once: about 30 MB, checked by SHA-256, kept in
`$XDG_CACHE_HOME/gfxutil/slangc` and from then on used before `PATH`.
`crystal run lib/gfxutil/tools/slangc.cr -- PREFIX` puts the same compiler
beside a program that compiles shaders itself.
Compiled shaders are cached in `$XDG_CACHE_HOME/gfxutil/slang`.

## Usage

| Require         | Gives                                                                 |
|-----------------|-----------------------------------------------------------------------|
| `gfxutil/gl`    | `GfxUtil::GL`, `EGL`, `Dmabuf`, `DmabufPlane`, `Image`                |
| `gfxutil/text`  | the above plus `Font`, `OutlineFont`, `CurveAtlas`, `TextRenderer`, … |
| `gfxutil`       | both                                                                  |

```crystal
require "gfxutil"

egl = GfxUtil::EGL.new # an OpenGL 4.3 core context without a window
egl.make_current
GfxUtil::GL.load { |name| GfxUtil::EGL.proc_address(name) }

font = GfxUtil::OutlineFont.open("/usr/share/fonts/google-noto/NotoSans-Regular.ttf")
atlas = GfxUtil::CurveAtlas.new
# 32 px text, its baseline origin at (10, 40); -32 turns y-up outlines
# upright in y-down pixels
style = GfxUtil::Style.new(transform: StaticArray[32.0_f32, 0.0_f32, 0.0_f32, -32.0_f32, 10.0_f32, 40.0_f32])
instances = GfxUtil.emit_text(atlas, font, style, "Hello")

target = GfxUtil::GL::Framebuffer.new(320, 64)
target.bind
renderer = GfxUtil::TextRenderer.new { |name| GfxUtil::EGL.proc_address(name) }
renderer.sync(atlas)
# Pixels to clip space, y down, column-major.
mvp = StaticArray[2.0_f32 / 320, 0.0_f32, 0.0_f32, 0.0_f32,
  0.0_f32, -2.0_f32 / 64, 0.0_f32, 0.0_f32,
  0.0_f32, 0.0_f32, 1.0_f32, 0.0_f32,
  -1.0_f32, 1.0_f32, 0.0_f32, 1.0_f32]
renderer.draw(instances, mvp, 320.0_f32, 64.0_f32)
pixels = target.read_rgba # RGBA rows, top row first
```

`mvp` is your column-major 4x4 projection from object space (here pixels,
y down) to clip space.

Shaders of your own compile from Slang when your program builds:

```crystal
VERTEX   = GfxUtil::GL.slang("shaders/quad.slang", "vertex_main")
FRAGMENT = GfxUtil::GL.slang("shaders/quad.slang", "fragment_main", "COLOR=1")
program = GfxUtil::GL::Program.new(vertex: VERTEX, fragment: FRAGMENT)
```

The path is relative to the calling file; defines are `NAME` or
`NAME=VALUE`. Bindings come from `[[vk::binding(n)]]` and
`[[vk::location(n)]]`.

## Guides

- [OpenGL and EGL](guides/gl.rst): a headless EGL context, loading GL, command names, errors and the debug log, framebuffers and reading pixels
- [Shaders and uniform buffers](guides/shaders.rst): GLSL programs, Slang shaders compiled at build time with `GL.slang`, std140 uniform buffers
- [Images and dma-bufs](guides/images.rst): `Image` from pixels, dma-bufs or a GL painter; changing it; `Dmabuf` and `EGL.attach`
- [Fonts](guides/fonts.rst): `OutlineFont` metrics, size snapping, variations, color palettes, hinting and the `Font` setting types
- [GPU text](guides/text.rst): `CurveAtlas`, emitting and measuring text, styles, `TextRenderer` and batches, paths, freezing and trimming

## API reference

Drawn from the doc comments; `crystal docs` has the same in HTML.

```text
Images (image.cr)
  class Image: pixels to draw, *width* x *height* straight RGBA8, rows
    top to bottom; ArgumentError when *pixels* holds fewer than
    `width * height * 4` bytes or a side is not positive
    .new(width : Int32, height : Int32, pixels : Bytes,
      pixelated : Bool = false)
    .new(width, height, dmabuf : Dmabuf, pixelated = false)
                             shows *dmabuf*, keeping copies of its
                             descriptors
    .new(width, height, painter : Painter, pixelated = false)
                             *painter* draws it with GL into a
                             framebuffer the renderer binds, before a
                             frame shows it and again after each
                             `#repaint`
    alias Painter = Proc(UInt32, Int32, Int32, Nil)
                             draws a painted image: framebuffer, width,
                             height
    width, height : Int32
    pixels : Bytes           empty while it shows a dma-buf
    version : UInt64         times its pixels changed since made
    pixelated?, #pixelated=(pixelated : Bool) : Bool
                             textures sample the nearest pixel instead
                             of blending
    error : String?          why the last dma-buf could not be shown or
                             the last painting failed (property)
    #painted? : Bool         GL draws it
    #repaint                 its painter draws it again before the next
                             frame shows it
    #resize(width : Int32, height : Int32)
                             a painted image's new size, drawn again;
                             ArgumentError for other images or a side
                             not positive
    #dmabuf? : Bool          while it shows a dma-buf
    #import(dmabuf : Dmabuf) shows *dmabuf* from now on (copies its
                             descriptors) and wakes the surfaces
                             showing the image
    #read_dmabuf(& : Dmabuf, UInt64 ->)
                             yields the dma-buf and the version,
                             imports held off
    #write(x : Int32, y : Int32, w : Int32, h : Int32, src : Bytes,
      stride : Int32 = w * 4)
                             copies *src* (rows of *stride* bytes) into
                             its *w* x *h* pixels at *x*, *y*, clipped,
                             and wakes the surfaces; ArgumentError when
                             *src* holds fewer bytes than the rows need
    #update(& : Bytes ->)    yields all pixels to change in place,
                             imports and reads held off, then wakes the
                             surfaces
EGL and dma-bufs (egl.cr)
  record Dmabuf(fourcc : UInt32, modifier : UInt64,
    planes : Array(DmabufPlane), matrix : Int32 = 1,
    full_range : Bool = false): a dma-buf: its DRM format and planes;
    for YUV formats (NV12, P010) *matrix* picks the coefficients
    (0 BT.601, 1 BT.709, 2 BT.2020) and *full_range* the value range
    INVALID_MODIFIER = 0x00ffffffffffffff_u64   says none is given
    #close                   closes the planes' descriptors
    #dup_fds : Dmabuf        a copy with descriptors of its own
  record DmabufPlane(fd : Int32, offset : UInt32, stride : UInt32): one
    plane of a `Dmabuf`: descriptor, offset and stride in bytes
  class EGL: an OpenGL 4.3 core context on EGL without a window
    surface, and the dma-bufs of textures drawn on it
    .proc_address(name : String | UInt8*) : Void*
                             the address of a GL or EGL function, for
                             `GL.load` and `TextRenderer.new`
    .new                     opens the surfaceless display and a context
                             on it; raises `EGL::Error` when either fails
    #make_current : Nil      makes the context current on this thread
    .attach(dmabuf : Dmabuf, width : Int32, height : Int32) : Nil
                             makes the texture bound to `GL::TEXTURE_2D`
                             show *dmabuf*, sharing its memory
    #close : Nil             destroys the context, leaves others working
    class Error < Exception  EGL failed or lacks an extension

Slug (slug.cr, slug/error.cr, slug/result.cr): Eric Lengyel's GPU text
algorithm; font outlines and vector paths become curve and band
textures in a `CurveAtlas`, drawn as one instance per glyph or color
layer by `TextRenderer`
  class Error < Exception: an outline, atlas, text or GPU text
    operation failed
    .new(result : Result, detail : String? = nil)
    result : Result          the failing result code
    .check(result : Result) : Result
                             *result* when it is `Result::Ok`; raises
                             `Error` otherwise
  enum Result: result codes returned by every fallible function: Ok,
    OutOfMemory (allocation failed), InvalidArgument (a parameter was
    null or out of range), FreeType (FreeType reported an error),
    Unsupported (glyph format or GPU feature not supported), Frozen
    (glyph missing from a frozen atlas), Limit (a texture coordinate or
    band limit was exceeded), Capacity (output buffer too small; the
    required count was reported), Backend (GPU backend failure; see the
    backend's error string)
    #description : String    a static description ("ok", "out of
                             memory", ...)

Slug types (slug/types.cr)
  TEXTURE_WIDTH = 4096_u32: width in texels of every atlas texture
  enum ColorFormat: color glyph table found in a font: None (monochrome
    outlines only), COLR0 (COLR version 0: stacked solid layers)
  enum FillRule: fill rule of a path: Nonzero, EvenOdd
  struct FontMetrics: vertical font metrics in em units, plus color
    capabilities
    ascender : Float32       baseline to ascender, positive
    descender : Float32      baseline to descender, negative
    line_height : Float32    baseline-to-baseline distance
    cap_height : Float32     OS/2 sCapHeight, or the height of 'H'
    units_per_em : UInt32
    color_format : ColorFormat
                             highest COLR version present
    palette_count : UInt32   CPAL palettes, 0 without CPAL
  struct PaletteInfo: CPAL palette properties
    light_background?, dark_background? : Bool
    name_id : UInt16         `name` table ID; 0xFFFF without one
    entry_count : UInt32     colors per palette, the same for every
                             palette
  struct PaletteColor: replacement for one palette entry (see
    `OutlineFont#palette_colors=`)
    .new(index : UInt32, color : StaticArray(Float32, 4))
    index                    below `PaletteInfo#entry_count` (property)
    color                    straight-alpha sRGB RGBA (property)
  struct OutlineStyle: how a font's outlines are loaded (see
    `OutlineFont#outline_style=`); properties
    .new(hinting : Font::Hinting = :none,
      pixels_per_em : Float32 = 0.0, autohint : Bool = false,
      embolden : Float32 = 0.0)
    hinting                  grid fitting (default none)
    pixels_per_em            size fitted for; required unless hinting
                             is none
    autohint?                FreeType's autohinter instead of the
                             font's instructions
    embolden                 outline growth in em, stored in the atlas:
                             faster than `Style#dilation`
  struct CurveAtlasDesc: `CurveAtlas` creation parameters; every field
    takes the documented default, and so does a zero `initial_rows` or
    `max_bands` and a `cubic_tolerance` of zero or less; properties
    .new(initial_rows : UInt32 = 64, max_bands : UInt32 = 16,
      cubic_tolerance : Float32 = 1/2048, band_slack : Float32 = 0.0)
    initial_rows             rows reserved per texture
    max_bands                upper bound of bands per axis, 1..256
                             (0: the default)
    cubic_tolerance          largest em-space error when splitting
                             cubics
    band_slack               band count choice per glyph: the count
                             with the fewest curves per band (the
                             per-pixel loop length), or the smallest
                             count within this fraction above it; 0 is
                             fastest to render; e.g. 0.1 saves ~7% band
                             memory for ~5% more curves per pixel
  struct Plane: read-only view of one atlas texture; texels row-major,
    `TEXTURE_WIDTH` texels per row
    data : Bytes             `rows * width * texel_size` long; do not
                             modify
    width : UInt32           always `TEXTURE_WIDTH`
    rows : UInt32            allocated rows; the GPU texture height
    texel_size : UInt32      bytes per texel
    used : UInt64            texels written, counted linearly (row *
                             width + x); only grows
  struct Glyph: placement data of one outline inside the atlas
    advance : Float32        em
    bounds : StaticArray(Float32, 4)
                             em box: x min, y min, x max, y max
    band_scale, band_offset : StaticArray(Float32, 2)
                             band index scale and offset for x and y
    location : UInt32        band texture location x | y << 16
    band_info : UInt32       band max x | band max y << 16 | even-odd
                             flag << 28 | reversed orientation << 31;
                             the weight flag (bit 29) is set per style
    empty? : Bool            no outline (e.g. space)
  struct Shape: a path stored in the atlas, ready for
    `GfxUtil.emit_shape`
    glyph : Glyph            the outline normalized to the unit square
    origin : StaticArray(Float32, 2)
                             path coordinates of the normalized origin
                             (the path bounds' minimum)
    scale : Float32          path units per normalized unit (the
                             largest path extent)
  struct Instance: one drawn outline, an instance of a 4-vertex
    triangle strip whose corners the vertex shader derives (with
    dilation normals and inverse Jacobian) from these fields; a
    monochrome glyph is one instance, a color glyph one per layer; 84
    bytes
    rect : StaticArray(Float32, 4)
                             outline em bounds
    xform : StaticArray(Float32, 4)
                             em-to-object linear part a, b, c, d (see
                             `Style#transform`)
    origin : StaticArray(Float32, 4)
                             object translation xy with the pen folded
                             in, packed glyph location z, packed band
                             info w
    bnd : StaticArray(Float32, 4)
                             band scale xy, offset zw
    col : StaticArray(Float32, 4)
                             premultiplied color
    dilation : Float32       pixels
  struct Style: transform, color and effects applied to emitted glyphs
    and shapes
    .new(transform : StaticArray(Float32, 6)? = nil,
      color : StaticArray(Float32, 4)? = nil,
      optical_weight : Bool = false, dilation : Float32 = 0.0,
      monochrome : Bool = false)
                             nil transform: identity
                             {1, 0, 0, 1, 0, 0}; nil color: white
                             {1, 1, 1, 1}
    transform                affine em-to-object transform
                             {a, b, c, d, e, f}: x' = a*x + c*y + e,
                             y' = b*x + d*y + f; text at size s with
                             origin (x, y): {s, 0, 0, -s, x, y} in a
                             y-down space, {s, 0, 0, s, x, y} in a y-up
                             one
    color                    straight-alpha RGBA, premultiplied on
                             emission; the foreground color of color
                             glyphs
    optical_weight?          square-root coverage boost, thickening
                             light or small text optically (the
                             reference shader's SLUG_WEIGHT, per style)
    dilation                 outline offset in pixels, the same in
                             every direction: positive emboldens (faux
                             bold, or an outline drawn under the
                             regular text) with round corners, negative
                             thins; growth below 1 px moves edges along
                             the sampling rays (corners within a third
                             of a pixel); draws with dilated instances
                             use the effects shader variant
    monochrome?              draws color glyphs as their monochrome
                             fallback outline in the style color
  struct Placement: a glyph placed at an em-space pen position, e.g.
    from a shaper
    .new(glyph_id : UInt32, x : Float32 = 0.0, y : Float32 = 0.0)
    glyph_id                 glyph index, not a code point
    x, y                     pen position in em, y up
  struct TextMetrics: layout extent of a text, in em units (multiply by
    the size for object units)
    advance : Float32        pen advance of the widest line, kerning
                             included
    bounds : StaticArray(Float32, 4)
                             ink box of all glyphs, color layers
                             included; zero without ink
    lines : UInt32           newlines + 1, or 0 for empty text
    line_height : Float32    baseline distance used for line breaks

Paths (slug/path.cr)
  class Path: a vector path under construction, a contour builder in
    FreeType point/tag form (on-curve, conic and cubic control points);
    contours close implicitly: every `#move_to` starts a new contour,
    and a contour's last point connects back to its first; a contour
    holding only its `#move_to` point is replaced by the next
    `#move_to`; coordinates in arbitrary units (e.g. an icon's 24x24
    grid), y up
    .new
    #reset : Nil             removes all contours, keeping the storage
    #move_to(x : Float32, y : Float32) : Path
                             starts a new contour; returns self
    #line_to(x : Float32, y : Float32) : Path
                             a straight segment
    #quad_to(cx : Float32, cy : Float32, x : Float32,
      y : Float32) : Path    a quadratic Bézier through control point
                             (cx, cy)
    #cubic_to(c1x : Float32, c1y : Float32, c2x : Float32,
      c2y : Float32, x : Float32, y : Float32) : Path
                             a cubic Bézier
    Each raises `Error` when a coordinate is not finite; the `_to`
    segments also when no contour is open.

Outline fonts (slug/outline_font.cr)
  class OutlineFont: a scalable font face: em-space metrics, CPAL
    palette selection and variation coordinates; `.open` owns a
    FreeType library and face, `#close` releases them (the garbage
    collector closes the font eventually, but faces pin large tables,
    so close explicitly); every distinct combination of variation
    coordinates, palette, palette overrides and outline style caches
    its own glyphs in the atlas, so switching back to an earlier one is
    cheap
    .open(path : String, face_index : Int = 0) : OutlineFont
                             opens *path* with its own FreeType library
                             and wraps face *face_index*; `Error` on
                             failure
    #close : Nil             releases the face and (for `.open`) the
                             library; idempotent
    #closed? : Bool
    #metrics : FontMetrics   re-read by `#variation=`
    #snap_size(pixels_per_em : Float32) : Float32
                             the pixel size nearest *pixels_per_em* at
                             which the cap height spans a whole number
                             of pixels (at least one), so tops and
                             baselines of capitals land on the pixel
                             grid; account for the display scale before
    #palette : UInt32        the selected palette
    #palette=(palette : UInt32) : Nil
                             selects the CPAL palette of color glyphs
                             emitted afterwards (default 0), keeping
                             overrides; cached per palette; `Error` out
                             of range
    #palette_info(palette : UInt32) : PaletteInfo
                             `Error` out of range
    #palette_colors=(colors : Array(PaletteColor)) : Nil
                             replaces palette entries on top of the
                             selected palette (like CSS
                             `override-colors`) until the next call;
                             empty restores; a later entry with the
                             same index wins; each set caches its own
                             color glyphs; `Error` when an index is out
                             of range
    #outline_style=(style : OutlineStyle) : Nil
                             how the outlines of later glyphs load;
                             each style caches its own glyphs (hinted
                             ones per size); draw hinted glyphs at
                             `OutlineStyle#pixels_per_em` with the pen
                             on whole pixels; color glyph layers load
                             the same way, so leave hinting off for
                             color fonts; changes the FreeType face's
                             size; `Error` on invalid values
    #variation=(coords : Array(Float32)) : Nil
                             design coordinates, one per axis in the
                             face's axis order and units (e.g. 700 for
                             `wght`), as from FreeType's
                             `FT_Get_MM_Var`; missing trailing axes
                             take their defaults; empty selects the
                             default instance; changes the face and
                             re-reads the metrics; `Error`
                             (`Result::Unsupported`) for a face without
                             variations unless empty

Curve atlas (slug/curve_atlas.cr)
  class CurveAtlas: curve and band texture storage shared by any number
    of fonts and paths; it only appends: every glyph, color glyph layer
    and path is placed once, and the `#curves` and `#bands` plane views
    describe the atlas until its next mutation; `#clear` and `#trim`
    are the only resets, both assign a new `#id` so backends replace
    their textures; glyphs are cached per font variation and outline
    style, color glyphs per palette, so switching either is cheap after
    first use
    .new(desc : CurveAtlasDesc = CurveAtlasDesc.new)
                             fields at their defaults (or zero) take
                             the documented defaults; `Error`
                             (`Result::InvalidArgument`) out of range
    #glyph(font : OutlineFont, glyph_id : UInt32) : Glyph
                             looks a glyph up, adding it on first use;
                             for color glyphs the monochrome fallback
                             (layers are added on emission);
                             `Result::Frozen` for a missing glyph once
                             frozen
    #add_glyphs(font : OutlineFont, glyph_ids : Indexable(UInt32),
      threads : UInt32 = 1) : Nil
                             adds many, e.g. to warm up before
                             freezing; color glyphs of the selected
                             palette with all layers; outlines load on
                             the calling fiber (FreeType faces are not
                             thread-safe), band construction (the
                             larger part) on *threads* workers (<= 1:
                             the calling fiber only); placement is
                             deterministic, independent of the worker
                             count; present or repeated glyphs are
                             skipped; on error earlier glyphs may
                             already be added
    #add_text(font : OutlineFont, text : String | Bytes) : Nil
                             adds every glyph mapped by UTF-8 *text*;
                             newlines skipped
    #add_path(path : Path, fill : FillRule = :nonzero,
      embolden : Float32 = 0.0) : Shape
                             stores a path's fill grown by *embolden*
                             path units; not cached by identity: call
                             once and keep the shape; `Result::Frozen`
                             in a frozen atlas; an empty path gives an
                             empty shape
    #freeze(shrink : Bool = false) : Nil
                             no glyphs are added afterwards (static
                             mode); *shrink* trims the textures to the
                             rows in use
    #frozen? : Bool
    #clear : Nil             removes every glyph, color glyph and shape
                             and unfreezes, keeping capacity; new
                             `#id`; bounds memory, then re-emit the
                             visible text
    #tick : Nil              starts a new use period for `#trim`,
                             typically once per frame; glyphs record
                             the period of their last use (emission,
                             measurement, `#glyph`, `#add_glyphs`, ...)
    #trim(periods : UInt32 = 0) : Nil
                             removes glyphs and color glyphs not used
                             in the last *periods* periods (0 keeps
                             those used since the last `#tick`) and
                             compacts the textures, keeping capacity;
                             kept glyphs are moved, not rebuilt (their
                             fonts need not be alive); new `#id`:
                             earlier instances and every `Shape` are
                             invalid, re-emit and re-add paths;
                             `Result::Frozen` on a frozen atlas; on
                             other failures unchanged
    #curves : Plane          the curve texture (RGBA16F, 8 bytes per
                             texel), a snapshot valid until the next
                             mutation
    #bands : Plane           the band texture (RG16UI, 4 bytes per
                             texel), likewise
    #id : UInt64             unique in the process; changed by `#clear`
                             and `#trim`

Emitting (slug/emit.cr)
  GfxUtil.emit_text(atlas : CurveAtlas, font : OutlineFont,
    style : Style, text : String | Bytes) : Array(Instance)
    Emits one instance per visible outline in *text*, including each
    color layer; the style transform maps em to object coordinates.
    Raises `Error` when the transform is singular, an effect is
    invalid, or the atlas cannot supply a glyph.
  GfxUtil.emit_glyphs(atlas : CurveAtlas, font : OutlineFont,
    style : Style, glyphs : Indexable(Placement)) : Array(Instance)
    Emits placed glyph IDs, for example from a text shaper; placements
    are in em units before `Style#transform` applies.
  GfxUtil.emit_shape(style : Style, shape : Shape) : Instance?
    Emits *shape*, or nil for an empty shape.
  GfxUtil.measure_text(atlas : CurveAtlas, font : OutlineFont,
    text : String | Bytes) : TextMetrics
    Measures *text* in em units, including kerning, line breaks and
    color bounds.

Text renderer (slug/text_renderer.cr)
  alias GetProc = UInt8* -> Void*: returns the address of an OpenGL
    entry point
  class TextBatch: instances retained in a GPU buffer for repeated
    draws
  class TextRenderer: GPU renderer for one current OpenGL context and
    one synced atlas at a time
    .new(get_proc : GetProc) for the current context; `Error` with
                             `Result::Unsupported` below OpenGL 4.3
                             core, with `Result::Backend` when shader
                             compilation fails
    .new(&get_proc : GetProc) : TextRenderer
                             with a loader block receiving C
                             entry-point names
    error : String           the last backend diagnostic, or ""
    #persistent_streaming? : Bool
                             streamed draws use persistent coherent
                             buffer mapping
    #sync(atlas : CurveAtlas) : Nil
                             uploads the atlas texels written since the
                             previous sync; texture growth copies the
                             contents on the GPU when supported, else
                             re-uploads them; a changed atlas ID
                             replaces both textures
    #draw(instances : Indexable(Instance),
      mvp : StaticArray(Float32, 16), viewport_width : Float32,
      viewport_height : Float32) : Nil
                             draws with column-major object-to-clip
                             matrix *mvp*; the viewport, in pixels,
                             drives dynamic dilation; instances with
                             dilation select the effects shader
    #create_batch(instances : Indexable(Instance)) : TextBatch
                             a retained batch, *instances* uploaded
                             once
    #update_batch(batch : TextBatch,
      instances : Indexable(Instance)) : Nil
                             replaces a batch's instances
    #destroy_batch(batch : TextBatch) : Nil
                             destroys its GPU buffer; draw it no more
    #draw_batch(batch : TextBatch, mvp : StaticArray(Float32, 16),
      viewport_width : Float32, viewport_height : Float32) : Nil
                             draws every instance in *batch*
    #draw_batch_range(batch : TextBatch, first : Int32, count : Int32,
      mvp : StaticArray(Float32, 16), viewport_width : Float32,
      viewport_height : Float32) : Nil
                             draws *count* instances from *first*
    #close : Nil             releases the GL objects the renderer owns;
                             batches are released separately

Font settings (font/options.cr), module Font
  enum Hinting: how strongly outlines are fitted to the pixel grid
    None                     design outlines, independent of the size
    Light                    fitted vertically (FreeType's light
                             target)
    Full                     fitted on both axes (FreeType's normal
                             target)
  @[Flags] enum Synthetic : UInt8: Bold Italic BoldItalic; the styles
    made from the regular outlines when the font lacks them
  struct Adjust: a metrics adjustment: logical pixels added, or a
    percentage
    .new(amount : Float64 = 0.0, percent : Bool = false)
    amount : Float64, percent? : Bool
    .parse(s : String) : Adjust
                             the adjustment of *s*: a number of logical
                             pixels (`1`, `-0.5`) or a percentage
                             (`10%`); ArgumentError for anything else
    #to_s(io : IO) : Nil
  record CodepointMap(ranges : Array({UInt32, UInt32}),
    spec : String?): code point *ranges* drawn with the font *spec*
    (nil: the usual fonts)
    .parse(ranges : String, spec : String) : CodepointMap
                             parses a comma separated list of ranges
                             (`E000-F8FF`, `U+2665`) and the names
                             `powerline`, `nerd`, `pua`, `box`,
                             `braille` and `emoji`; *spec* `none` or
                             empty keeps the usual fonts; ArgumentError
                             for a bad range or an unknown set
    #to_s(io : IO) : Nil     `ranges=spec`, `none` for nil: the two
                             strings `.parse` reads back

OpenGL (gl.cr, gl/program.cr, gl/framebuffer.cr, gl/slang.cr,
  gl/uniform_buffer.cr), module GL: OpenGL 4.6 core and OpenGL ES 3.2
  functions loaded at run time; links no GL library. A method per GL
  function (`glClearColor` is `GL.clear_color`) and a constant per enum
  (`GL_COLOR_BUFFER_BIT` is `GL::COLOR_BUFFER_BIT`), generated in
  gl/api.cr by tools/gen_gl.cr.
  .load(& : UInt8* -> Void*) : Nil
                             loads every function, asking the block for
                             each address by C name; later calls reload
  .loaded? : Bool            whether `.load` ran; a function called
                             before it, or one the driver lacks, raises
                             `GL::Error` ("GL: glFoo: the driver lacks
                             it")
  .loaded?(command : Command) : Bool   whether the driver gave *command*
  .string(name : Int) : String?   a GL string of the current context
  .es? : Bool, .version : {Int32, Int32}
  .extension?(name : String) : Bool
  .check(what : String = "GL call") : Nil
                             raises `Error` naming *what* when GL
                             recorded errors, and clears them
  .debug(&block : DebugMessage ->) : Bool
                             calls the block with every driver message
                             (KHR_debug) on the calling thread; false
                             when the context cannot
  .read_rgba(width : Int32, height : Int32, framebuffer : UInt32 = 0_u32,
    unpremultiply : Bool = false) : Bytes   RGBA rows, top row first
  macro slang(path, entry, *defines, dir = __DIR__)
                             the GLSL 4.30 core source of entry point
                             *entry* of the Slang module at *path*
  class Error < Exception    a GL call, program build or framebuffer failed
  record DebugMessage(source : UInt32, type : UInt32, id : UInt32,
    severity : UInt32, text : String)
  class Program: a linked program from GLSL sources
    .new(vertex : String? = nil, fragment : String? = nil,
      compute : String? = nil)   raises `Error` with the GL log
    id : UInt32, #use : Nil, #uniform(name : String) : Int32 (-1: none),
      #delete : Nil
  class Framebuffer: an offscreen RGBA8 target with a color texture
    .new(width : Int32, height : Int32, filter : UInt32 = LINEAR)
    id, texture : UInt32, width, height : Int32
    #bind : Nil              draws into it, the viewport covering it
    #resize(width : Int32, height : Int32) : Nil   content undefined
    #read_rgba(unpremultiply : Bool = false) : Bytes, #delete : Nil
  class UniformBuffer(T): one *T* (std140 layout) for the uniform block
    at binding point *binding*
    .new(binding : Int), id : UInt32, binding : UInt32
    #update(value : T) : Nil, #bind : Nil, #delete : Nil
```
