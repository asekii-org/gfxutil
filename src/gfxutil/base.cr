require "log"

# GPU graphics for Crystal: OpenGL loaded at run time, surfaceless EGL
# contexts and dma-bufs, RGBA images, font faces shaped with HarfBuzz and
# text drawn from its outlines on the GPU (Slug).
#
# `require "gfxutil/gl"` gives `GL`, `EGL`, `Dmabuf` and `Image`;
# `require "gfxutil/text"` adds `Font`, `OutlineFont`, `CurveAtlas` and
# `TextRenderer`; `require "gfxutil"` gives both.
module GfxUtil
  VERSION = {{ `shards version #{__DIR__}`.chomp.stringify }}

  # :nodoc:
  Log = ::Log.for("gfxutil")
end
