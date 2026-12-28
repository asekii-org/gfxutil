# gfxutil for agents

## Install and require

```yaml
dependencies:
  gfxutil:
    github: asekii-org/gfxutil
```

- `require "gfxutil/gl"`: `GfxUtil::GL` (OpenGL 4.6 core / ES 3.2, loaded
  at run time), `EGL` (surfaceless OpenGL 4.3 core context),
  `Dmabuf`/`DmabufPlane`, `Image` (RGBA8 pixels or a dma-buf).
- `require "gfxutil/text"`: adds `Font` (Fontconfig lookup, FreeType
  faces, HarfBuzz shaping), `OutlineFont`, `CurveAtlas`,
  `Path`, `TextRenderer` and the `GfxUtil.emit_*`/`measure_text` methods.
- `require "gfxutil"`: both.
- Links EGL, FreeType, HarfBuzz and Fontconfig; never a GL library.
  Linux.

The full API is in `README.md` ("API reference").

## Build requirement

- `gfxutil/text` compiles its Slug shaders with the `GL.slang` macro when
  your program builds. `GL::SlangCompiler` finds `slangc`: `SLANGC=/path`, beside
  the program, the downloaded copy, `PATH`. A build that finds none downloads
  the pinned release (`VERSION`, `ARCHIVE`); a running program never does.
- A new Slang version changes `VERSION` and both checksums in
  `src/gfxutil/gl/slang_compiler.cr`.
- Results are cached in `$XDG_CACHE_HOME/gfxutil/slang` (default
  `~/.cache/gfxutil/slang`), keyed by the compiler, the arguments and every
  `.slang` file in the module's directory.

## GL

- Call `GL.load { |name| EGL.proc_address(name) }` (or your window
  system's loader) with a context current before any GL call. Functions
  the driver lacks stay unloaded (`GL.loaded?(command)`); calling one, or
  any before `.load`, raises `GL::Error`.
- `GL.check(what)` raises `GL::Error` when GL recorded errors.
- `GL.slang(path, entry, *defines)` expands to GLSL 4.30 core for
  `GL::Program.new`; *path* is relative to the calling file.

## Text

- `OutlineFont.open(path, face_index = 0)`; `CurveAtlas.new`;
  `GfxUtil.emit_text(atlas, font, style, text)` returns `Instance`s;
  `TextRenderer.new { |name| EGL.proc_address(name) }` needs OpenGL 4.3
  core (else `Error` with `Result::Unsupported`); call `#sync(atlas)`
  after emitting and before `#draw(instances, mvp, width, height)`.
- `Style#transform` is em-to-pixels `{a, b, c, d, e, f}`: size *s* at
  origin (x, y) is `{s, 0, 0, -s, x, y}` in a y-down space such as
  pixels (outlines are y-up), `{s, 0, 0, s, x, y}` in a y-up one. Colors
  are straight-alpha RGBA.
- Errors raise `GfxUtil::Error` (`#result : Result`).
- Guides in `guides/` (reStructuredText): `gl.rst`, `shaders.rst`,
  `images.rst`, `fonts.rst`, `text.rst`; keep their examples running
  when the API changes. Every guide starts with a comment
  holding `title`, `description` and `tags` as YAML front matter.

## Internal API other shards reach (`:nodoc:`)

- `Font::Collection`, `Font::Face`, `Font::Cache.acquire(library,
  options, size, scale)`/`.release`, `Font::Options` (family, size,
  hinting, features, variations, `Style.of(bold, italic)`), `Font::Shaper`
  and `ShapedGlyph`, `Font::TextImage.render`: the cell-grid font stack a
  terminal renderer builds on.
- `LibEGL`, `LibFT`, `LibFC`, `LibHB`: the C bindings. `LibEGL` also has
  the Wayland window calls (`eglCreatePlatformWindowSurface`,
  `eglSwapBuffers`, `eglSwapInterval`, core `eglCreateImage`) that
  fenestra uses.
- `EGL#export(texture)`/`#destroy(image)`, `Image#serial`, `#paint`,
  `#wake`, `#read`.
- `GfxUtil::Log` is `Log.for("gfxutil")`: font open failures and bad
  feature or variation settings are logged there as warnings.
