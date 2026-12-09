require "atomic"

module GfxUtil
  # Pixels to draw: *width* x *height* straight RGBA8 pixels, rows top
  # to bottom.
  #
  # Raises `ArgumentError` when *pixels* holds fewer than
  # `width * height * 4` bytes or a side is not positive.
  class Image
    @@serials = Atomic(UInt64).new(0_u64)

    getter width : Int32
    getter height : Int32
    # Returns the pixels; empty while the image shows a dma-buf.
    getter pixels : Bytes
    # :nodoc:
    # Tells textures of different images apart.
    getter serial : UInt64

    # Returns how many times the pixels changed since the image was made.
    getter version = 0_u64
    # Returns true when the image's textures sample the nearest pixel
    # instead of blending neighbours.
    getter? pixelated : Bool

    # The rectangles of the last changes, newest last: version, x, y, w, h.
    @changes = Deque({UInt64, Int32, Int32, Int32, Int32}).new
    @lock = Mutex.new
    @wakers = {} of UInt64 => Proc(Nil)
    @dmabuf : Fds?
    @painter : Painter?
    # Why the last dma-buf could not be shown or the last painting failed.
    property error : String?

    # Draws a painted image with GL: framebuffer, width, height.
    alias Painter = Proc(UInt32, Int32, Int32, Nil)

    def initialize(@width : Int32, @height : Int32, @pixels : Bytes, @pixelated : Bool = false)
      raise ArgumentError.new("image size #{width}x#{height}") unless width > 0 && height > 0
      raise ArgumentError.new("image needs #{width * height * 4} bytes") if pixels.size < width * height * 4
      @serial = @@serials.add(1_u64) + 1
    end

    # Makes an image of *width* x *height* pixels that shows *dmabuf*,
    # keeping copies of its descriptors.
    def initialize(@width : Int32, @height : Int32, dmabuf : Dmabuf, @pixelated : Bool = false)
      raise ArgumentError.new("image size #{width}x#{height}") unless width > 0 && height > 0
      @pixels = Bytes.empty
      @serial = @@serials.add(1_u64) + 1
      @dmabuf = Fds.new(dmabuf.dup_fds)
      @version = 1_u64
    end

    # Makes an image of *width* x *height* pixels that *painter* draws
    # with GL into a framebuffer the renderer binds, before a frame shows
    # it and again after each `#repaint`.
    def initialize(@width : Int32, @height : Int32, painter : Painter, @pixelated : Bool = false)
      raise ArgumentError.new("image size #{width}x#{height}") unless width > 0 && height > 0
      @pixels = Bytes.empty
      @serial = @@serials.add(1_u64) + 1
      @painter = painter
      @version = 1_u64
    end

    # Returns true when GL draws the image.
    def painted? : Bool
      !@painter.nil?
    end

    # Asks for the painter to draw again before the next frame shows the
    # image.
    def repaint : Nil
      @lock.synchronize { @version += 1 }
      @wakers.each_value(&.call)
    end

    # Gives a painted image a new size; it is drawn again at that size.
    # Raises `ArgumentError` for other images or a side that is not positive.
    def resize(width : Int32, height : Int32) : Nil
      raise ArgumentError.new("only painted images resize") unless painted?
      raise ArgumentError.new("image size #{width}x#{height}") unless width > 0 && height > 0
      return if {width, height} == {@width, @height}
      @lock.synchronize do
        @width, @height = width, height
        @version += 1
      end
      @wakers.each_value(&.call)
    end

    # :nodoc:
    # Calls the painter with *framebuffer* bound; returns the version it
    # drew. A painter's exception lands in `#error`.
    def paint(framebuffer : UInt32) : UInt64
      version = @version
      return version unless painter = @painter
      begin
        painter.call(framebuffer, @width, @height)
        @error = nil
      rescue ex
        @error = ex.message || ex.class.name
      end
      version
    end

    # Closes the descriptors of a dma-buf once nothing uses it; holds no
    # other objects, so a cycle through the image never keeps it alive.
    private class Fds
      getter buffer : Dmabuf
      @closed = false

      def initialize(@buffer : Dmabuf)
      end

      def close : Nil
        return if @closed
        @closed = true
        @buffer.close
      end

      def finalize
        close
      end
    end

    # Returns true while the image shows a dma-buf.
    def dmabuf? : Bool
      !@dmabuf.nil?
    end

    # Shows *dmabuf* from now on, keeping copies of its descriptors, and
    # wakes the surfaces showing the image.
    def import(dmabuf : Dmabuf) : Nil
      fresh = dmabuf.dup_fds
      @lock.synchronize do
        @dmabuf.try &.close
        @dmabuf = Fds.new(fresh)
        @pixels = Bytes.empty
        @error = nil
        @version += 1
        @changes.clear
      end
      @wakers.each_value(&.call)
    end

    # Yields the dma-buf and the version, with imports held off.
    def read_dmabuf(& : Dmabuf, UInt64 ->) : Nil
      @lock.synchronize do
        if d = @dmabuf
          yield d.buffer, @version
        end
      end
    end

    # Copies *src* (rows of *stride* bytes) into the *w* x *h* pixels at
    # *x*, *y*, clipped to the image, and wakes the surfaces showing it.
    #
    # Raises `ArgumentError` when *src* holds fewer than the rows need.
    def write(x : Int32, y : Int32, w : Int32, h : Int32, src : Bytes, stride : Int32 = w * 4) : Nil
      return if w <= 0 || h <= 0
      raise ArgumentError.new("#{w}x#{h} pixels need #{(h - 1) * stride + w * 4} bytes") if src.size < (h - 1) * stride + w * 4
      x0 = x.clamp(0, @width)
      y0 = y.clamp(0, @height)
      x1 = (x + w).clamp(0, @width)
      y1 = (y + h).clamp(0, @height)
      return if x0 >= x1 || y0 >= y1
      row = (x1 - x0) * 4
      @lock.synchronize do
        if @pixels.empty?
          @pixels = Bytes.new(@width * @height * 4)
          @dmabuf.try &.close
          @dmabuf = nil
          @changes.clear
        end
        (y0...y1).each do |yy|
          from = (yy - y) * stride + (x0 - x) * 4
          src[from, row].copy_to(@pixels[(yy * @width + x0) * 4, row])
        end
        @version += 1
        @changes << {@version, x0, y0, x1 - x0, y1 - y0}
        @changes.shift if @changes.size > CHANGES
      end
      @wakers.each_value(&.call)
    end

    # Yields all pixels to change in place, with imports and reads held
    # off, then wakes the surfaces showing the image.
    def update(& : Bytes ->) : Nil
      @lock.synchronize do
        if @pixels.empty?
          @pixels = Bytes.new(@width * @height * 4)
          @dmabuf.try &.close
          @dmabuf = nil
        end
        yield @pixels
        @version += 1
        @changes.clear
      end
      @wakers.each_value(&.call)
    end

    # Sets whether textures sample the nearest pixel.
    def pixelated=(pixelated : Bool) : Bool
      @lock.synchronize do
        @pixelated = pixelated
        @version += 1
        @changes.clear
      end
      @wakers.each_value(&.call)
      pixelated
    end

    # :nodoc:
    # Calls *block* after each change while *key* (a surface) shows the
    # image; the block replaces the one *key* gave before.
    def wake(key : UInt64, &block : ->) : Nil
      @wakers[key] = block
    end

    # :nodoc:
    # Yields the pixels, the version and the rectangle changed since
    # *version* (nil: unknown, upload all), with writes held off.
    def read(version : UInt64, & : Bytes, UInt64, {Int32, Int32, Int32, Int32}? ->) : Nil
      @lock.synchronize do
        rect = nil
        known = version > 0 && @changes.first?.try { |c| c[0] <= version + 1 }
        if known
          x0 = y0 = Int32::MAX
          x1 = y1 = 0
          @changes.each do |(v, cx, cy, cw, ch)|
            next if v <= version
            x0 = Math.min(x0, cx)
            y0 = Math.min(y0, cy)
            x1 = Math.max(x1, cx + cw)
            y1 = Math.max(y1, cy + ch)
          end
          rect = {x0, y0, x1 - x0, y1 - y0} if x0 < x1
        end
        yield @pixels, @version, rect
      end
    end

    private CHANGES = 16
  end
end
