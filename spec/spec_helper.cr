require "spec"
require "../src/gfxutil"

# A context and loaded GL, or nil on a machine without EGL rendering.
def gl_context : GfxUtil::EGL?
  egl = GfxUtil::EGL.new
  egl.make_current
  GfxUtil::GL.load { |name| GfxUtil::EGL.proc_address(name) }
  egl
rescue GfxUtil::EGL::Error
  nil
end

# The regular face of the system's monospace font, as Fontconfig finds it.
def monospace_path : String
  GfxUtil::Font.file_of("monospace").not_nil![0]
end

# Binds a new texture to `TEXTURE_2D` and returns it.
def bind_new_texture : UInt32
  texture = 0_u32
  GfxUtil::GL.gen_textures(1, pointerof(texture))
  GfxUtil::GL.bind_texture(GfxUtil::GL::TEXTURE_2D, texture)
  texture
end

# Yields a dma-buf of 16 x 16 RGBA pixels, every byte 0x7f; yields nothing when
# the driver exports none.
def with_dmabuf(egl : GfxUtil::EGL, & : GfxUtil::Dmabuf ->) : Nil
  texture = bind_new_texture
  pixels = Bytes.new(16 * 16 * 4, 0x7f_u8)
  GfxUtil::GL.tex_image2d(GfxUtil::GL::TEXTURE_2D, 0, GfxUtil::GL::RGBA8.to_i32, 16, 16, 0,
    GfxUtil::GL::RGBA, GfxUtil::GL::UNSIGNED_BYTE, pixels.to_unsafe.as(Void*))
  begin
    image, dmabuf = egl.export(texture)
  rescue GfxUtil::EGL::Error
    return
  end
  GfxUtil::GL.finish
  begin
    yield dmabuf
  ensure
    dmabuf.close
    egl.destroy(image)
  end
end
