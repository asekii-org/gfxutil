require "./spec_helper"

describe GfxUtil do
  it "has a version" do
    GfxUtil::VERSION.should_not be_empty
  end
end

describe GfxUtil::Image do
  it "holds straight RGBA8 pixels" do
    image = GfxUtil::Image.new(2, 1, Bytes.new(8, 255_u8))
    image.width.should eq 2
    image.height.should eq 1
  end

  it "rejects too few pixels" do
    expect_raises(ArgumentError) { GfxUtil::Image.new(2, 2, Bytes.new(8)) }
  end
end

describe GfxUtil::Font do
  it "picks the style of bold and italic" do
    GfxUtil::Font::Style.of(false, false).should eq GfxUtil::Font::Style::Regular
    GfxUtil::Font::Style.of(true, false).should eq GfxUtil::Font::Style::Bold
    GfxUtil::Font::Style.of(false, true).should eq GfxUtil::Font::Style::Italic
    GfxUtil::Font::Style.of(true, true).should eq GfxUtil::Font::Style::BoldItalic
  end

  it "parses adjustments" do
    GfxUtil::Font::Adjust.parse("10%").percent?.should be_true
    GfxUtil::Font::Adjust.parse("-0.5").amount.should eq -0.5
    expect_raises(ArgumentError) { GfxUtil::Font::Adjust.parse("wide") }
  end

  it "writes a code point map as parse reads it" do
    map = GfxUtil::Font::CodepointMap.parse("U+2665,E000-E0FF", "none")
    map.spec.should be_nil
    map.to_s.should eq "U+2665,U+E000-U+E0FF=none"
    ranges, spec = map.to_s.split('=')
    GfxUtil::Font::CodepointMap.parse(ranges, spec).should eq map
  end
end

describe GfxUtil::Font::Cache do
  it "gives threads that ask at once the same collection" do
    library = Pointer(GfxUtil::LibFT::Library).null
    GfxUtil::LibFT.FT_Init_FreeType(pointerof(library)).should eq 0
    options = GfxUtil::Font::Options.new("monospace")
    threads = 4
    16.times do |round|
      ready = Atomic(Int32).new(0)
      found = Array(GfxUtil::Font::Collection?).new(threads, nil)
      Array.new(threads) do |i|
        Fiber::ExecutionContext::Isolated.new("fonts #{i}") do
          ready.add(1)
          until ready.get == threads
            Intrinsics.pause
          end
          found[i] = GfxUtil::Font::Cache.acquire(library, options, 10.0 + round, 1.0)
        end
      end.each(&.wait)
      colls = found.compact
      colls.size.should eq threads
      colls.uniq(&.object_id).size.should eq 1
      colls.each { |coll| GfxUtil::Font::Cache.release(coll) }
    end
  end
end

describe GfxUtil::CurveAtlas do
  it "takes the default for a zero field and rejects too many bands" do
    GfxUtil::CurveAtlas.new(GfxUtil::CurveAtlasDesc.new(initial_rows: 0, max_bands: 0))
    expect_raises(GfxUtil::Error) { GfxUtil::CurveAtlas.new(GfxUtil::CurveAtlasDesc.new(max_bands: 257)) }
  end
end

describe GfxUtil::EGL do
  it "leaves the other contexts working when one closes" do
    next unless first = gl_context
    second = GfxUtil::EGL.new
    second.close
    first.make_current
    GfxUtil::GL.get_string(GfxUtil::GL::VERSION).null?.should be_false
    GfxUtil::GL.get_error.should eq GfxUtil::GL::NO_ERROR
    first.close
  end

  it "leaves the context of another current when it closes" do
    next unless first = gl_context
    second = GfxUtil::EGL.new
    first.make_current
    current = GfxUtil::LibEGL.eglGetCurrentContext
    second.close
    GfxUtil::LibEGL.eglGetCurrentContext.should eq current
    first.close
    GfxUtil::LibEGL.eglGetCurrentContext.null?.should be_true
  end

  it "closes once and cannot be made current after" do
    next unless egl = gl_context
    egl.close
    egl.close
    expect_raises(GfxUtil::EGL::Error, "EGL: closed") { egl.make_current }
  end

  it "attaches a dma-buf, whatever GL error came before" do
    next unless egl = gl_context
    with_dmabuf(egl) do |dmabuf|
      bind_new_texture
      GfxUtil::GL.enable(0xffff_u32)
      GfxUtil::EGL.attach(dmabuf, 16, 16)
      GfxUtil::GL.get_error.should eq GfxUtil::GL::NO_ERROR
      pixels = Bytes.new(16 * 16 * 4)
      GfxUtil::GL.get_tex_image(GfxUtil::GL::TEXTURE_2D, 0, GfxUtil::GL::RGBA, GfxUtil::GL::UNSIGNED_BYTE, pixels.to_unsafe.as(Void*))
      pixels.all?(&.==(0x7f)).should be_true
    end
    egl.close
  end

  it "raises when GL refuses to show a dma-buf, and leaves no GL error" do
    next unless egl = gl_context
    with_dmabuf(egl) do |dmabuf|
      # An immutable texture takes no image, on any driver.
      bind_new_texture
      GfxUtil::GL.tex_storage2d(GfxUtil::GL::TEXTURE_2D, 1, GfxUtil::GL::RGBA8, 16, 16)
      expect_raises(GfxUtil::EGL::Error, "EGL: dma-buf attach failed (0x502)") do
        GfxUtil::EGL.attach(dmabuf, 16, 16)
      end
      GfxUtil::GL.get_error.should eq GfxUtil::GL::NO_ERROR
    end
    egl.close
  end
end

describe GfxUtil::GL do
  it "raises for a function the driver lacks" do
    next unless egl = gl_context
    GfxUtil::GL.load { |name| String.new(name) == "glFinish" ? Pointer(Void).null : GfxUtil::EGL.proc_address(name) }
    GfxUtil::GL.loaded?(:finish).should be_false
    expect_raises(GfxUtil::GL::Error, "GL: glFinish: the driver lacks it") { GfxUtil::GL.finish }
    GfxUtil::GL.load { |name| GfxUtil::EGL.proc_address(name) }
    GfxUtil::GL.finish
    egl.close
  end
end

describe GfxUtil::OutlineFont do
  it "measures text" do
    font = GfxUtil::OutlineFont.open(monospace_path)
    atlas = GfxUtil::CurveAtlas.new
    one = GfxUtil.measure_text(atlas, font, "m")
    two = GfxUtil.measure_text(atlas, font, "mm")
    two.advance.should be_close(one.advance * 2, 0.001)
    font.close
  end

  it "emits an instance per drawn glyph" do
    font = GfxUtil::OutlineFont.open(monospace_path)
    atlas = GfxUtil::CurveAtlas.new
    GfxUtil.emit_text(atlas, font, GfxUtil::Style.new, "a b").size.should eq 2
    font.close
  end
end

describe GfxUtil::TextRenderer do
  it "draws text into a framebuffer" do
    next unless egl = gl_context
    font = GfxUtil::OutlineFont.open(monospace_path)
    atlas = GfxUtil::CurveAtlas.new
    style = GfxUtil::Style.new(transform: StaticArray[32.0_f32, 0.0_f32, 0.0_f32, -32.0_f32, 4.0_f32, 24.0_f32])
    instances = GfxUtil.emit_text(atlas, font, style, "H")
    target = GfxUtil::GL::Framebuffer.new(32, 32)
    target.bind
    GfxUtil::GL.clear_color(0.0, 0.0, 0.0, 0.0)
    GfxUtil::GL.clear(GfxUtil::GL::COLOR_BUFFER_BIT)
    renderer = GfxUtil::TextRenderer.new { |name| GfxUtil::EGL.proc_address(name) }
    renderer.sync(atlas)
    # Pixels to clip space, y down.
    mvp = StaticArray[2.0_f32 / 32, 0.0_f32, 0.0_f32, 0.0_f32,
      0.0_f32, -2.0_f32 / 32, 0.0_f32, 0.0_f32,
      0.0_f32, 0.0_f32, 1.0_f32, 0.0_f32,
      -1.0_f32, 1.0_f32, 0.0_f32, 1.0_f32]
    renderer.draw(instances, mvp, 32.0_f32, 32.0_f32)
    GfxUtil::GL.check("draw")
    target.read_rgba.any? { |b| b != 0 }.should be_true
    target.delete
    font.close
    egl.close
  end
end
