require "../slug"
require "../lib/harfbuzz"

# :nodoc:
class GfxUtil::Font::Face
  SLANT = 0.2
  # Em the outlines of synthetic bold grow by: FT_GlyphSlot_Embolden's.
  EMBOLDEN = 1.0 / 24

  getter ft : LibFT::Face*
  getter hb : LibHB::Font*
  getter load_flags : Int32
  getter render_mode : LibFT::RenderMode
  # Factor from the face's pixels to the requested size (bitmap strikes
  # such as color emoji only come in fixed sizes).
  getter scale : Float64
  getter? color : Bool
  getter? scalable : Bool
  # The font spec the face was opened from.
  getter spec : String
  # Pixels per em.
  getter size = 0.0
  getter? slanted = false
  @embolden = false
  @varied = false
  # Scaled sizes kept per face.
  private SIZES = 16
  # FreeType sizes of `#render` scales, by 26.6 width and height, oldest first.
  @sizes = {} of {Int64, Int64} => LibFT::SizeRec*
  @hinting : Hinting
  @antialias : Bool
  @autohint : Bool

  # FreeType lets one thread at a time open or close faces of a library, and
  # users on several threads share one.
  @@lock = Mutex.new

  # Opens the face *spec* names at *size* pixels; nil when it cannot be
  # read.
  def self.open(library : LibFT::Library*, spec : String, size : Float64, options : Options,
                thicken : Float64 = 0.0) : Face?
    return nil unless face = open_ft(library, spec)
    new(face, spec, size, options, thicken)
  end

  # The FreeType face *spec* names; nil when it cannot be read.
  def self.open_ft(library : LibFT::Library*, spec : String) : LibFT::Face*?
    file, index = Font.file_of(spec) || return nil
    face = Pointer(LibFT::FaceRec).null
    error = @@lock.synchronize { LibFT.FT_New_Face(library, file, index, pointerof(face).as(Void*)) }
    error == 0 ? face : nil
  end

  def initialize(@ft : LibFT::Face*, @spec : String, size : Float64, options : Options, @thicken : Float64 = 0.0)
    @hinting = options.hinting
    @antialias = options.antialias
    @autohint = options.autohint
    flags = @ft.value.face_flags.to_i64
    @scale = 1.0
    @scalable = flags & LibFT::FACE_FLAG_SCALABLE != 0
    @size = size
    if @scalable || @ft.value.num_fixed_sizes == 0
      LibFT.FT_Set_Char_Size(@ft.as(Void*), 0, (size * 64).round.to_i64, 72, 72)
    else
      best = 0
      best_ppem = 0.0
      @ft.value.num_fixed_sizes.times do |i|
        ppem = @ft.value.available_sizes[i].y_ppem / 64.0
        better = best_ppem == 0.0 ||
                 (best_ppem < size ? ppem > best_ppem : ppem >= size && ppem < best_ppem)
        if better
          best = i
          best_ppem = ppem
        end
      end
      LibFT.FT_Select_Size(@ft, best)
      @scale = best_ppem > 0 ? size / best_ppem : 1.0
    end
    @color = flags & LibFT::FACE_FLAG_COLOR != 0

    @load_flags, @render_mode =
      if !options.antialias
        {LibFT::LOAD_TARGET_MONO, LibFT::RenderMode::Mono}
      else
        case options.hinting
        in .none?  then {LibFT::LOAD_NO_HINTING, LibFT::RenderMode::Normal}
        in .light? then {LibFT::LOAD_TARGET_LIGHT, LibFT::RenderMode::Light}
        in .full?  then {LibFT::LOAD_TARGET_NORMAL, LibFT::RenderMode::Normal}
        end
      end
    @load_flags |= LibFT::LOAD_FORCE_AUTOHINT if options.autohint
    @load_flags |= LibFT::LOAD_COLOR if @color

    @hb = LibHB.hb_ft_font_create_referenced(@ft.as(Void*))
    LibHB.hb_ft_font_set_load_flags(@hb, @load_flags)
  end

  # Whether the GPU draws the face from its outlines, not a bitmap.
  def outlines? : Bool
    @scalable && @antialias
  end

  # How `Outlines` loads the face's outlines: hinted for its size
  # unless it has color layers, grown by what the face synthesizes.
  def outline_style : OutlineStyle
    hinting = @color ? Hinting::None : @hinting
    embolden = (@embolden ? EMBOLDEN : 0.0) + (@size > 0 ? @thicken / @size : 0.0)
    OutlineStyle.new(hinting: hinting,
      pixels_per_em: hinting.none? ? 0_f32 : @size.to_f32, autohint: @autohint, embolden: embolden.to_f32)
  end

  # The variation coordinates set on the face, one per axis; empty unless
  # the face varies.
  def coords : Array(Float32)
    return [] of Float32 unless @varied && @ft.value.face_flags.to_i64 & LibFT::FACE_FLAG_MULTIPLE_MASTERS != 0
    master = Pointer(LibFT::MMVar).null
    return [] of Float32 if LibFT.FT_Get_MM_Var(@ft.as(Void*), pointerof(master).as(Void*)) != 0
    count = master.value.num_axis
    library = @ft.value.glyph.value.library
    LibFT.FT_Done_MM_Var(library, master.as(Void*))
    fixed = Slice(LibFT::Fixed).new(count, 0)
    return [] of Float32 if LibFT.FT_Get_Var_Design_Coordinates(@ft.as(Void*), count, fixed.to_unsafe) != 0
    fixed.map { |v| (v / 65536.0).to_f32 }.to_a
  end

  # Whether the face itself is bold.
  def bold? : Bool
    @ft.value.style_flags.to_i64 & LibFT::STYLE_FLAG_BOLD != 0
  end

  # Whether the face itself is italic.
  def italic? : Bool
    @ft.value.style_flags.to_i64 & LibFT::STYLE_FLAG_ITALIC != 0
  end

  private def slant : Nil
    @slanted = true
    tm = LibFT::Matrix.new(xx: 0x10000, xy: (SLANT * 65536).round.to_i64, yx: 0, yy: 0x10000)
    LibFT.FT_Set_Transform(@ft, pointerof(tm), nil)
  end

  def synthesize(bold : Bool, italic : Bool) : Nil
    @embolden = true if bold
    slant if italic && @scalable
  end

  def vary(settings : Array(String)) : Nil
    return if settings.empty?
    @varied = true
    settings.each do |setting|
      tag, eq, text = setting.partition('=')
      tag = tag.strip
      value = text.strip.to_f32?
      if eq.empty? || tag.bytesize != 4 || value.nil?
        Log.warn { "bad font variation #{setting} (expected tag=value)" }
        next
      end
      LibHB.hb_font_set_variation(@hb, LibHB.hb_tag_from_string(tag, 4), value)
    end
    LibHB.hb_ft_hb_font_changed(@hb)
  end

  def glyph_index(cp : UInt32) : UInt32
    LibFT.FT_Get_Char_Index(@ft.as(Void*), cp.to_u64)
  end

  def has?(cp : UInt32) : Bool
    glyph_index(cp) != 0
  end

  # Renders *gid*, scaled by *sx* and *sy* (outline fonts; bitmap strikes
  # keep their size).
  #
  # The slot belongs to the face: it is valid until the face renders or
  # loads another glyph.
  def render(gid : UInt32, sx : Float64 = 1.0, sy : Float64 = 1.0) : LibFT::GlyphSlotRec*?
    return render_glyph(gid) unless @scalable && (sx != 1.0 || sy != 1.0)
    base = @ft.value.size
    return nil unless scaled = scaled_size((@size * sx * 64).round.to_i64, (@size * sy * 64).round.to_i64)
    LibFT.FT_Activate_Size(scaled)
    begin
      render_glyph(gid)
    ensure
      LibFT.FT_Activate_Size(base)
    end
  end

  # A FreeType size of *width* by *height* (26.6) for the face, made once:
  # activating it keeps the hinting programs FT_Set_Char_Size reruns.
  private def scaled_size(width : Int64, height : Int64) : LibFT::SizeRec*?
    key = {width, height}
    if found = @sizes[key]?
      return found
    end
    if @sizes.size >= SIZES
      oldest = @sizes.first_key
      LibFT.FT_Done_Size(@sizes.delete(oldest).not_nil!)
    end
    base = @ft.value.size
    size = Pointer(LibFT::SizeRec).null
    return nil if LibFT.FT_New_Size(@ft, pointerof(size)) != 0
    LibFT.FT_Activate_Size(size)
    LibFT.FT_Set_Char_Size(@ft.as(Void*), width, height, 72, 72)
    LibFT.FT_Activate_Size(base)
    @sizes[key] = size
  end

  private def render_glyph(gid : UInt32) : LibFT::GlyphSlotRec*?
    return nil if LibFT.FT_Load_Glyph(@ft.as(Void*), gid, @load_flags) != 0
    slot = @ft.value.glyph
    LibFT.FT_GlyphSlot_Embolden(slot) if @embolden
    if @thicken > 0 && slot.value.format == LibFT::GLYPH_FORMAT_OUTLINE
      s = (@thicken * 64).round.to_i64
      outline = (slot.as(UInt8*) + offsetof(LibFT::GlyphSlotRec, @outline)).as(LibFT::Outline*)
      LibFT.FT_Outline_EmboldenXY(outline.as(Void*), s, s)
    end
    if slot.value.format != LibFT::GLYPH_FORMAT_BITMAP
      return nil if LibFT.FT_Render_Glyph(slot.as(Void*), @render_mode.value) != 0
    end
    slot
  end

  def advance(gid : UInt32) : Float64
    return 0.0 if LibFT.FT_Load_Glyph(@ft.as(Void*), gid, @load_flags & ~LibFT::LOAD_COLOR) != 0
    @ft.value.glyph.value.advance.x / 64.0 * @scale
  end

  def glyph_top(cp : UInt32) : Float64
    gid = glyph_index(cp)
    return 0.0 if gid == 0
    return 0.0 if LibFT.FT_Load_Glyph(@ft, gid, @load_flags & ~LibFT::LOAD_COLOR) != 0
    @ft.value.glyph.value.metrics.hori_bearing_y / 64.0 * @scale
  end

  def ex_height : Float64
    glyph_top('x'.ord.to_u32)
  end

  def cap_height : Float64
    glyph_top('H'.ord.to_u32)
  end

  def ic_width : Float64
    (gid = glyph_index(0x6C34_u32)) == 0 ? 0.0 : advance(gid)
  end

  def strikeout : {Int32, Int32}?
    os2 = LibFT.FT_Get_Sfnt_Table(@ft.as(Void*), LibFT::SfntTag::OS2.value).as(LibFT::OS2*)
    return nil if os2.null? || os2.value.y_strikeout_size <= 0
    {os2.value.y_strikeout_size.to_i32, os2.value.y_strikeout_position.to_i32}
  end

  def close : Nil
    @@lock.synchronize do
      LibHB.hb_font_destroy(@hb)
      LibFT.FT_Done_Face(@ft.as(Void*))
    end
  end
end
