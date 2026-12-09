module GfxUtil::GL
  # Returns the *width* x *height* pixels at the bottom left of
  # *framebuffer* (0: the window's) as RGBA rows, top row first.
  #
  # *unpremultiply* divides the color channels by alpha, for frames drawn
  # with premultiplied alpha. Binds *framebuffer*.
  def self.read_rgba(width : Int32, height : Int32, framebuffer : UInt32 = 0_u32, unpremultiply : Bool = false) : Bytes
    stride = width * 4
    pixels = Bytes.new(stride * height)
    bind_framebuffer(FRAMEBUFFER, framebuffer)
    pixel_storei(PACK_ALIGNMENT, 1)
    read_pixels(0, 0, width, height, RGBA, UNSIGNED_BYTE, pixels.to_unsafe)
    row = Bytes.new(stride)
    (height // 2).times do |y|
      top = pixels[y * stride, stride]
      bottom = pixels[(height - 1 - y) * stride, stride]
      row.copy_from(top)
      top.copy_from(bottom)
      bottom.copy_from(row)
    end
    unpremultiply(pixels) if unpremultiply
    pixels
  end

  private def self.unpremultiply(pixels : Bytes) : Nil
    (0...pixels.size).step(4) do |i|
      a = pixels[i + 3].to_u32
      next if a == 0 || a == 255
      3.times { |c| pixels[i + c] = Math.min((pixels[i + c].to_u32 * 255 + a // 2) // a, 255_u32).to_u8 }
    end
  end

  # An offscreen RGBA8 target: a framebuffer object with a color texture,
  # for surfaceless drawing and screenshots. Needs the context current that
  # made it.
  #
  # ```
  # target = GL::Framebuffer.new(640, 480)
  # target.bind
  # # ... draw ...
  # pixels = target.read_rgba
  # ```
  class Framebuffer
    # The framebuffer object name.
    getter id : UInt32 = 0_u32
    # The color texture name.
    getter texture : UInt32 = 0_u32
    # The size in pixels.
    getter width : Int32
    # :ditto:
    getter height : Int32

    # Makes a *width* x *height* target whose texture samples with *filter*
    # (`LINEAR` or `NEAREST`). Raises `Error` when GL cannot complete
    # it.
    def initialize(@width : Int32, @height : Int32, @filter : UInt32 = LINEAR)
      GL.gen_framebuffers(1, pointerof(@id))
      GL.gen_textures(1, pointerof(@texture))
      allocate
    end

    # Draws into the target from now on, with the viewport covering it.
    def bind : Nil
      GL.bind_framebuffer(FRAMEBUFFER, @id)
      GL.viewport(0, 0, @width, @height)
    end

    # Gives the target a new size; its content is undefined. Does nothing
    # when the size is unchanged.
    def resize(width : Int32, height : Int32) : Nil
      return if {width, height} == {@width, @height}
      @width, @height = width, height
      allocate
    end

    # Returns the pixels as RGBA rows, top row first; *unpremultiply* as in
    # `GL.read_rgba`.
    def read_rgba(unpremultiply : Bool = false) : Bytes
      GL.read_rgba(@width, @height, @id, unpremultiply)
    end

    # Deletes the framebuffer object and its texture.
    def delete : Nil
      GL.delete_framebuffers(1, pointerof(@id))
      GL.delete_textures(1, pointerof(@texture))
      @id = @texture = 0_u32
    end

    private def allocate : Nil
      GL.bind_texture(TEXTURE_2D, @texture)
      GL.tex_image2d(TEXTURE_2D, 0, RGBA8, Math.max(@width, 1), Math.max(@height, 1), 0, RGBA, UNSIGNED_BYTE, nil)
      GL.tex_parameteri(TEXTURE_2D, TEXTURE_MIN_FILTER, @filter)
      GL.tex_parameteri(TEXTURE_2D, TEXTURE_MAG_FILTER, @filter)
      GL.bind_framebuffer(FRAMEBUFFER, @id)
      GL.framebuffer_texture2d(FRAMEBUFFER, COLOR_ATTACHMENT0, TEXTURE_2D, @texture, 0)
      status = GL.check_framebuffer_status(FRAMEBUFFER)
      raise Error.new("GL: framebuffer incomplete (0x#{status.to_s(16)})") unless status == FRAMEBUFFER_COMPLETE
    end
  end
end
