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
