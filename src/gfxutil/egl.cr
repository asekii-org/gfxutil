require "./lib/egl"

module GfxUtil
  # One plane of a `Dmabuf`: its dma-buf descriptor, and the offset and
  # stride of the plane in it, in bytes.
  record DmabufPlane, fd : Int32, offset : UInt32, stride : UInt32

  # A dma-buf: its DRM format (*fourcc*, *modifier*) and planes. For YUV
  # formats (NV12, P010) *matrix* picks the coefficients (0 BT.601, 1
  # BT.709, 2 BT.2020) and *full_range* the value range.
  record Dmabuf, fourcc : UInt32, modifier : UInt64, planes : Array(DmabufPlane),
    matrix : Int32 = 1, full_range : Bool = false do
    # The modifier that says none is given.
    INVALID_MODIFIER = 0x00ffffffffffffff_u64

    # Closes the descriptors of the planes.
    def close : Nil
      planes.each { |plane| LibC.close(plane.fd) }
    end

    # Returns a copy with descriptors of its own.
    def dup_fds : Dmabuf
      Dmabuf.new(fourcc, modifier, planes.map { |p| DmabufPlane.new(LibC.fcntl(p.fd, 1030, 0), p.offset, p.stride) },
        matrix, full_range)
    end
  end

  # An OpenGL 4.3 core context on EGL without a window surface, and the
  # dma-bufs of textures drawn on it. Failures raise `EGL::Error`.
  class EGL
    # EGL failed or lacks an extension.
    class Error < Exception
    end

    private DUPFD_CLOEXEC = 1030

    @display : LibEGL::Display
    @context : LibEGL::Context
    @extensions : Set(String)
    @create : LibEGL::CreateImage? = nil
    @destroy : LibEGL::DestroyImage? = nil
    @query : LibEGL::ExportQuery? = nil
    @export : LibEGL::Export? = nil

    # Opens the surfaceless display (EGL_MESA_platform_surfaceless) and a
    # context on it. Raises `Error` when either fails.
    def initialize
      @display = LibEGL.eglGetPlatformDisplay(LibEGL::PLATFORM_SURFACELESS_MESA, Pointer(Void).null,
        Pointer(LibC::SSizeT).null)
      raise Error.new("EGL: no display") if @display.null?
      fail("initialize failed") if LibEGL.eglInitialize(@display, nil, nil) == 0
      names = LibEGL.eglQueryString(@display, LibEGL::EXTENSIONS)
      @extensions = names.null? ? Set(String).new : String.new(names).split.to_set
      @context = create_context
    end

    private def create_context : LibEGL::Context
      fail("no OpenGL API") if LibEGL.eglBindAPI(LibEGL::OPENGL_API) == 0
      config = Pointer(Void).null
      unless @extensions.includes?("EGL_KHR_no_config_context")
        attrs = [LibEGL::SURFACE_TYPE, 0, LibEGL::RENDERABLE_TYPE, LibEGL::OPENGL_BIT, LibEGL::RED_SIZE, 8,
                 LibEGL::GREEN_SIZE, 8, LibEGL::BLUE_SIZE, 8, LibEGL::ALPHA_SIZE, 0, LibEGL::NONE]
        count = 0
        if LibEGL.eglChooseConfig(@display, attrs, pointerof(config), 1, pointerof(count)) == 0 || count == 0
          fail("no matching config")
        end
      end
      attrs = [LibEGL::CONTEXT_MAJOR_VERSION, 4, LibEGL::CONTEXT_MINOR_VERSION, 3,
               LibEGL::CONTEXT_OPENGL_PROFILE_MASK, LibEGL::CONTEXT_OPENGL_CORE_PROFILE_BIT, LibEGL::NONE]
      context = LibEGL.eglCreateContext(@display, config, Pointer(Void).null, attrs)
      fail("no OpenGL 4.3 core context") if context.null?
      context
    end

    # Makes the context current on this thread, with no surface.
    def make_current : Nil
      raise Error.new("EGL: closed") if @context.null?
      null = Pointer(Void).null
      fail("make current failed") if LibEGL.eglMakeCurrent(@display, null, null, @context) == 0
    end

    # Returns the address of the GL or EGL function *name*, for `GL.load`
    # and `TextRenderer.new`; null when EGL has none.
    def self.proc_address(name : String | UInt8*) : Void*
      LibEGL.eglGetProcAddress(name.is_a?(String) ? name.to_unsafe : name)
    end

    # :nodoc:
    # The dma-buf of *texture* of the current context, and the image
    # that keeps it: give the image to `#destroy` with the texture.
    def export(texture : UInt32) : {LibEGL::Image, Dmabuf}
      need("EGL_KHR_gl_texture_2D_image")
      need("EGL_MESA_image_dma_buf_export")
      attrs = [LibEGL::GL_TEXTURE_LEVEL_KHR, 0, LibEGL::IMAGE_PRESERVED_KHR, LibEGL::TRUE, LibEGL::NONE]
      image = create.call(@display, @context, LibEGL::GL_TEXTURE_2D_KHR, Pointer(Void).new(texture.to_u64), attrs.to_unsafe)
      fail("image creation failed") if image.null?
      begin
        {image, buffer(image)}
      rescue ex
        destroy(image)
        raise ex
      end
    end

    private def buffer(image : LibEGL::Image) : Dmabuf
      fourcc = 0
      count = 0
      modifiers = uninitialized UInt64[4]
      if query.call(@display, image, pointerof(fourcc), pointerof(count), modifiers.to_unsafe) == 0
        fail("dma-buf export query failed")
      end
      raise Error.new("EGL: dma-buf export gave #{count} planes") unless count.in?(1..4)
      fds = StaticArray(Int32, 4).new(-1)
      strides = StaticArray(Int32, 4).new(0)
      offsets = StaticArray(Int32, 4).new(0)
      fail("dma-buf export failed") if exporter.call(@display, image, fds.to_unsafe, strides.to_unsafe, offsets.to_unsafe) == 0
      # Planes that share a buffer may come without a descriptor of their own.
      planes = Array(DmabufPlane).new(count) do |i|
        fd = fds[i] >= 0 ? fds[i] : LibC.fcntl(fds[0], DUPFD_CLOEXEC, 0)
        DmabufPlane.new(fd, offsets[i].to_u32!, strides[i].to_u32!)
      end
      (count...4).each { |i| LibC.close(fds[i]) if fds[i] >= 0 }
      Dmabuf.new(fourcc.to_u32!, modifiers[0], planes)
    end

    # Makes the texture bound to `GL::TEXTURE_2D` of the current context
    # show *dmabuf*, *width* x *height* pixels, sharing its memory. Raises
    # `Error` when the driver cannot, and clears earlier GL errors.
    def self.attach(dmabuf : Dmabuf, width : Int32, height : Int32) : Nil
      display = LibEGL.eglGetCurrentDisplay
      raise Error.new("EGL: no current display") if display.null?
      raise Error.new("EGL: dma-buf with #{dmabuf.planes.size} planes") unless dmabuf.planes.size.in?(1..4)
      names = LibEGL.eglQueryString(display, LibEGL::EXTENSIONS)
      exts = names.null? ? "" : String.new(names)
      raise Error.new("EGL: no EGL_EXT_image_dma_buf_import") unless exts.includes?("EGL_EXT_image_dma_buf_import")
      modifiers = dmabuf.modifier != Dmabuf::INVALID_MODIFIER
      if modifiers && !exts.includes?("EGL_EXT_image_dma_buf_import_modifiers")
        raise Error.new("EGL: no EGL_EXT_image_dma_buf_import_modifiers")
      end
      attrs = [LibEGL::WIDTH, width, LibEGL::HEIGHT, height, LibEGL::LINUX_DRM_FOURCC_EXT, dmabuf.fourcc.to_i32!]
      dmabuf.planes.each_with_index do |p, i|
        fd, offset, pitch = LibEGL::DMA_BUF_PLANES[i]
        attrs.concat({fd, p.fd, offset, p.offset.to_i32!, pitch, p.stride.to_i32!})
        if modifiers
          lo, hi = LibEGL::DMA_BUF_MODIFIERS[i]
          attrs.concat({lo, dmabuf.modifier.to_u32!.to_i32!, hi, (dmabuf.modifier >> 32).to_u32!.to_i32!})
        end
      end
      attrs << LibEGL::NONE
      create = @@create_image ||= LibEGL::CreateImage.new(proc_of("eglCreateImageKHR"), Pointer(Void).null)
      destroy = @@destroy_image ||= LibEGL::DestroyImage.new(proc_of("eglDestroyImageKHR"), Pointer(Void).null)
      image = create.call(display, Pointer(Void).null, LibEGL::LINUX_DMA_BUF_EXT, Pointer(Void).null, attrs.to_unsafe)
      raise Error.new("EGL: dma-buf import failed (0x#{LibEGL.eglGetError.to_s(16)})") if image.null?
      begin
        raise Error.new("GL: no glEGLImageTargetTexture2DOES") unless GL.loaded?(GL::Command::EGLImageTargetTexture2DOES)
        # A driver may import a buffer that it cannot sample as a 2D texture:
        # NVIDIA does with linear ones. Only the GL error tells.
        clear_gl_errors
        GL.egl_image_target_texture2d_oes(GL::TEXTURE_2D, image)
        code = clear_gl_errors
        raise Error.new("EGL: dma-buf attach failed (0x#{code.to_s(16)})") unless code == GL::NO_ERROR
      ensure
        destroy.call(display, image)
      end
    end

    # Returns the first GL error recorded, or `NO_ERROR`.
    private def self.clear_gl_errors : UInt32
      first = code = GL.get_error
      while code != GL::NO_ERROR
        code = GL.get_error
      end
      first
    end

    @@create_image : LibEGL::CreateImage?
    @@destroy_image : LibEGL::DestroyImage?

    private def self.proc_of(name : String) : Void*
      address = LibEGL.eglGetProcAddress(name)
      raise Error.new("EGL: no #{name}") if address.null?
      address
    end

    # :nodoc:
    # Releases an image `#export` returned.
    def destroy(image : LibEGL::Image) : Nil
      (@destroy ||= LibEGL::DestroyImage.new(proc("eglDestroyImageKHR"), Pointer(Void).null)).call(@display, image)
    end

    # Destroys the context. Other contexts go on working, and a second call does
    # nothing.
    def close : Nil
      return if @context.null?
      null = Pointer(Void).null
      # The display stays open: EGL has one per process, so ending it would end
      # it for every other user too, inside and outside this library.
      LibEGL.eglMakeCurrent(@display, null, null, null) if LibEGL.eglGetCurrentContext == @context
      LibEGL.eglDestroyContext(@display, @context)
      @context = null
    end

    private def create : LibEGL::CreateImage
      @create ||= LibEGL::CreateImage.new(proc("eglCreateImageKHR"), Pointer(Void).null)
    end

    private def query : LibEGL::ExportQuery
      @query ||= LibEGL::ExportQuery.new(proc("eglExportDMABUFImageQueryMESA"), Pointer(Void).null)
    end

    private def exporter : LibEGL::Export
      @export ||= LibEGL::Export.new(proc("eglExportDMABUFImageMESA"), Pointer(Void).null)
    end

    private def proc(name : String) : Void*
      address = LibEGL.eglGetProcAddress(name)
      raise Error.new("EGL: no #{name}") if address.null?
      address
    end

    private def need(extension : String) : Nil
      raise Error.new("EGL: no #{extension}") unless @extensions.includes?(extension)
    end

    private def fail(what : String) : NoReturn
      raise Error.new("EGL: #{what} (0x#{LibEGL.eglGetError.to_s(16)})")
    end
  end
end
