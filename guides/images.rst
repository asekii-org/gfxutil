..
   ---
   title: Images and dma-bufs
   description: Hold a picture as pixels, a dma-buf or a block that paints it, and change it from any thread.
   tags: [images, dma-buf, pixels]
   ---

Images and dma-bufs
===================

``GfxUtil::Image`` is a picture for a renderer to draw. It holds its
content in one of three ways: pixels in memory, a dma-buf that another
process or device filled, or a block that paints it with GL. Code that
makes images changes them from any thread; a renderer that shows them
uploads what changed before its next frame.

.. code-block:: crystal

   require "gfxutil/gl"

   # A 2x2 image, opaque red, from straight RGBA bytes.
   red = Bytes.new(2 * 2 * 4) { |i| i % 4 == 0 || i % 4 == 3 ? 255_u8 : 0_u8 }
   image = GfxUtil::Image.new(2, 2, red)
   image.version # => 0

gfxutil has no call that draws an image: the host's renderer does. This guide covers making and
changing images, and handing dma-bufs to GL.

Pixels
------

``Image.new(width, height, pixels, pixelated = false)`` takes straight
(not premultiplied) RGBA8 pixels, rows top to bottom, at least
``width * height * 4`` bytes. It raises ``ArgumentError`` when there are
fewer bytes or a side is not positive:

.. code-block:: crystal

   begin
     GfxUtil::Image.new(2, 2, Bytes.new(4))
   rescue ex : ArgumentError
     ex.message # => "image needs 16 bytes"
   end

``#width``, ``#height`` and ``#pixels`` read it back. ``#pixelated?``
says whether textures sample the nearest pixel instead of blending
neighbours, for pixel art and enlarged icons; ``#pixelated=`` changes it.

Changing pixels
---------------

Change the pixels only through these two methods, never by writing into
``#pixels``: they lock out a renderer that is reading, count the change
and wake the surfaces that show the image.

- ``#write(x, y, w, h, src, stride = w * 4)`` copies a rectangle of
  pixels in, clipped to the image. It raises ``ArgumentError`` when *src*
  is too short for the rows.
- ``#update { |pixels| ... }`` yields all pixels to change in place.

``#version`` counts the changes since the image was made.

.. code-block:: crystal

   # One green pixel at (1, 0).
   image.write(1, 0, 1, 1, Bytes[0, 255, 0, 255])
   image.pixels[4, 4] # => Bytes[0, 255, 0, 255]
   image.version      # => 1

   # Every pixel in place: halve the alpha.
   image.update do |px|
     (3...px.size).step(4) { |i| px[i] //= 2 }
   end
   image.pixels[0, 4] # => Bytes[255, 0, 0, 127]
   image.version      # => 2

Dma-bufs
--------

A ``GfxUtil::Dmabuf`` describes GPU memory shared through file
descriptors, as video decoders, cameras, screen capture and other GL
contexts give it:

- ``fourcc`` and ``modifier``: the DRM format and its layout modifier
  (``Dmabuf::INVALID_MODIFIER`` when none is given).
- ``planes``: one to four ``DmabufPlane(fd, offset, stride)``, offset and
  stride in bytes.
- ``matrix`` and ``full_range``: for YUV formats such as NV12 and P010,
  the coefficients (0 BT.601, 1 BT.709, the default, 2 BT.2020) and
  whether values use the full range.

``#close`` closes the descriptors of the planes; ``#dup_fds`` returns a
copy with descriptors of its own.

``Image.new(width, height, dmabuf)`` shows a dma-buf, and
``#import(dmabuf)`` switches an existing image to a new one, for each
frame of a video. Both keep copies of the descriptors, so the caller
closes its own whenever it likes; the image closes its copies once
nothing uses them. While an image shows a dma-buf, ``#dmabuf?`` is true
and ``#pixels`` is empty. A ``#write`` or ``#update`` drops the dma-buf
and goes back to pixels in memory.

.. code-block:: crystal

   image = GfxUtil::Image.new(4, 4, dmabuf)
   image.dmabuf?     # => true
   image.pixels.size # => 0
   image.version     # => 1

   image.write(0, 0, 1, 1, Bytes[1, 2, 3, 4])
   image.dmabuf?     # => false
   image.pixels.size # => 64

   image.import(dmabuf)
   image.dmabuf?     # => true
   image.version     # => 3

``#read_dmabuf { |dmabuf, version| ... }`` yields the current dma-buf and
version and holds off imports until the block returns; it yields
nothing when the image holds pixels. ``#error`` says why the last
dma-buf could not be shown, when the renderer failed to import it.

To draw a dma-buf with your own GL code, bind a texture and call
``EGL.attach``. The texture then shows the dma-buf's memory, without a
copy:

.. code-block:: crystal

   alias GL = GfxUtil::GL

   # Makes a new texture that shows *dmabuf*, sharing its memory.
   def texture_of(dmabuf : GfxUtil::Dmabuf, width : Int32, height : Int32) : UInt32
     texture = 0_u32
     GL.gen_textures(1, pointerof(texture))
     GL.bind_texture(GL::TEXTURE_2D, texture)
     GfxUtil::EGL.attach(dmabuf, width, height)
     texture
   end

``EGL.attach`` needs a current EGL context with the
``EGL_EXT_image_dma_buf_import`` extension, and
``EGL_EXT_image_dma_buf_import_modifiers`` when the dma-buf gives a
modifier. It raises ``EGL::Error`` when one is missing, for zero or
more than four planes (``"EGL: dma-buf with 5 planes"``) or when
the driver refuses the buffer (``"EGL: dma-buf import failed (0x…)"``)
or cannot show it as a 2D texture (``"EGL: dma-buf attach failed
(0x502)"``, on NVIDIA for linear buffers). It clears GL errors recorded
before the call.

Painted images
--------------

``Image.new(width, height, painter)`` makes an image that GL draws. The
painter is a ``GfxUtil::Image::Painter``, a
``Proc(UInt32, Int32, Int32, Nil)`` that gets a framebuffer the renderer
has bound and the size to draw at. It runs on the renderer's thread
with its context current, before the first frame that shows the image,
and again after each ``#repaint``.

.. code-block:: crystal

   painted = GfxUtil::Image.new(64, 32, ->(fb : UInt32, w : Int32, h : Int32) {
     GfxUtil::GL.clear_color(0.0, 0.0, 1.0, 1.0)
     GfxUtil::GL.clear(GfxUtil::GL::COLOR_BUFFER_BIT)
   })
   painted.painted? # => true

   painted.resize(128, 64)
   painted.width # => 128

``#resize(width, height)`` gives a painted image a new size and draws it
again; for any other image it raises ``ArgumentError`` (``"only painted
images resize"``). An exception the painter raises does not reach the
caller: its message lands in ``#error``.
