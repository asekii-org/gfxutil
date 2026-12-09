require "./face"
require "./options"

module GfxUtil::Font
  # :nodoc:
  record Metrics, cell_width : Int32, cell_height : Int32, ascent : Int32,
    underline_top : Int32, underline_thickness : Int32,
    strike_top : Int32, strike_thickness : Int32,
    overline_top : Int32, overline_thickness : Int32,
    cursor_thickness : Int32, cursor_height : Int32, box_thickness : Int32

  # :nodoc:
  # Raised when a font does not open and nothing stands in for it.
  class Error < Exception
    # Creates the error of *spec*, a font that did not open.
    def initialize(spec : String)
      super("can't open font #{spec}")
    end
  end

  # :nodoc:
  class Collection
    getter faces = [] of Face
    getter metrics : Metrics
    getter size : Float64
    getter logical_size : Float64
    getter features : Slice(LibHB::Feature)

    CURSOR_THICKNESS = 2.0

    getter library : LibFT::Library*
    # Whether the regular font did not open and `MONOSPACE` stands in.
    getter? substituted = false
    @lookup = {} of {UInt32, Style, Bool} => Int32
    # `face_for` of ASCII by {style, emoji, code point}, -1 until looked up:
    # the renderer asks per cell.
    @ascii_faces = StaticArray(Int32, 1024).new(-1)
    # Faces by {spec, keeps its size, style}; nil when the spec does not open.
    @by_file = {} of {String, Bool, Style} => Int32?
    @fallbacks = {} of {Bool, Style} => Array(Int32)
    # The faces fontconfig found for code points, by {keeps its size, style}.
    @system = {} of {Bool, Style} => Array(Int32)
    @mapped = {} of {Int32, Bool} => Int32?

    # Code points whose glyphs fill the cell (box drawing, blocks,
    # braille, legacy computing, Powerline): fallback faces drawing them
    # keep their size.
    CELL_FILLING = {0x2500_u32..0x259F_u32, 0x2800_u32..0x28FF_u32, 0x1FB00_u32..0x1FBFF_u32,
                    0xE0B0_u32..0xE0D7_u32}

    # Opens the fonts of *options* at *size* pixels (0: the options' size)
    # and *scale*. `MONOSPACE` stands in for a regular font that does not
    # open, unless *stand_in* is false.
    #
    # Raises `Error` when no font opens, or when the regular font does not
    # and *stand_in* is false.
    def initialize(@library : LibFT::Library*, @options : Options, size : Float64, @scale : Float64, @stand_in : Bool = true)
      @logical_size = size > 1 ? size : Font.pixels(@options.size)
      @size = @logical_size * @scale
      Style.each { |style| load(style) }
      @features = parse_features
      @metrics = measure(@faces[0])
    end

    private def thicken : Float64
      @options.thicken * @scale
    end

    # Whether the `synthetic` setting lets *style* be made from the outlines.
    delegate synthesizes?, to: @options

    # Whether the variations of *style* set one of the axes *tags*.
    private def sets_axis?(style : Style, tags : Enumerable(String)) : Bool
      @options.style_variations(style).any? { |v| tags.includes?(v.partition('=')[0].strip) }
    end

    # Opens the face of *style*: its font, else the regular one (else
    # `MONOSPACE` for the regular style when it may stand in), with
    # warnings; raises `Error` when none opens.
    private def load(style : Style) : Nil
      file, synthesize = @options.style_font(style)
      unless face = Face.open(@library, file, @size, @options, thicken)
        failed(file) if style.regular? && !@stand_in
        Log.warn { "can't open font #{file}" }
        if style.regular?
          # `MONOSPACE` stands in for the family the other styles derive from.
          @substituted = true
          @options = @options.copy_with(regular: MONOSPACE)
          file = MONOSPACE
        else
          file = @faces[0].spec
          synthesize = synthesizes?(style)
        end
        face = Face.open(@library, file, @size, @options, thicken) || failed(file)
      end
      if synthesize
        bold = style.heavy? && !face.bold? && !sets_axis?(style, {"wght"})
        italic = style.slanted? && !face.italic? && !sets_axis?(style, {"slnt", "ital"})
        face.synthesize(bold, italic)
      end
      face.vary(@options.style_variations(style))
      @faces << face
      {true, false}.each { |keep| @by_file[{file, keep, style}] ||= style.value.to_i32 }
    end

    private def parse_features : Slice(LibHB::Feature)
      list = @options.features.compact_map do |text|
        f = LibHB::Feature.new
        next f if LibHB.hb_feature_from_string(text, text.bytesize, pointerof(f)) != 0
        Log.warn { "bad font feature #{text}" }
        nil
      end
      Slice.new(list.size) { |i| list[i] }
    end

    private def measure(face : Face) : Metrics
      o = @options
      ascii = o.ascii_printable.presence || ASCII_PRINTABLE
      advance = ascii.each_char.max_of { |c| face.advance(face.glyph_index(c.ord.to_u32)) }
      m = face.ft.value.size.value.metrics
      ascent = ((m.ascender + 63) >> 6).to_i32
      descent = ((-m.descender + 63) >> 6).to_i32
      gap = Math.max(0, ((m.height + 63) >> 6).to_i32 - ascent - descent)
      natural_h = ascent + descent + gap
      cw = Math.max(1, o.adjust_cell_width.apply(advance.ceil, @scale))
      ch = Math.max(1, o.adjust_cell_height.apply(natural_h, @scale))
      ascent += gap // 2 + (ch - natural_h) // 2
      ascent = ch - o.adjust_baseline.apply(ch - ascent, @scale)

      upem = face.ft.value.units_per_em
      px = upem > 0 ? @size / upem : 0.0
      thick = Math.max(1, (face.ft.value.underline_thickness * px).round.to_i32)
      pos = upem > 0 ? -(face.ft.value.underline_position * px).round.to_i32 : 1
      ul_thick = o.adjust_underline_thickness.apply(thick, @scale).clamp(1, ch)
      ul_top = o.adjust_underline_position.apply(ascent + pos - thick // 2, @scale).clamp(0, ch - ul_thick)

      if (so = face.strikeout) && upem > 0
        st_thick0 = Math.max(1, (so[0] * px).round.to_i32)
        st_top0 = ascent - (so[1] * px).round.to_i32
      else
        xh = face.ex_height
        xh = ascent / 2.0 if xh <= 0
        st_thick0 = thick
        st_top0 = ascent - (xh / 2).round.to_i32 - thick // 2
      end
      st_thick = o.adjust_strikethrough_thickness.apply(st_thick0, @scale).clamp(1, ch)
      st_top = o.adjust_strikethrough_position.apply(st_top0, @scale).clamp(0, ch - st_thick)

      ol_thick = o.adjust_overline_thickness.apply(thick, @scale).clamp(1, ch)
      ol_top = o.adjust_overline_position.apply(0, @scale).clamp(0, ch - ol_thick)

      cursor = Math.max(1, (CURSOR_THICKNESS * @scale).round.to_i32)
      cursor = o.adjust_cursor_thickness.apply(cursor, @scale).clamp(1, Math.min(cw, ch))
      cursor_h = o.adjust_cursor_height.apply(Math.min(natural_h, ch), @scale).clamp(1, ch)
      box = o.adjust_box_thickness.apply(Math.max(1, (Math.min(cw, ch) + 4) // 8), @scale).clamp(1, Math.min(cw, ch))

      Metrics.new(cw, ch, ascent, ul_top, ul_thick, st_top, st_thick, ol_top, ol_thick, cursor, cursor_h, box)
    end

    # Whether a face, the fallback files included, has a glyph for *cp*.
    def covers?(cp : UInt32) : Bool
      @faces[face_for(cp, Style::Regular)].has?(cp)
    end

    def face_for(cp : UInt32, style : Style, emoji : Bool = false) : Int32
      if cp < 0x80
        i = (style.value.to_i32 * 2 + (emoji ? 1 : 0)) * 128 + cp.to_i32
        id = @ascii_faces.to_unsafe[i]
        return id if id >= 0
        return @ascii_faces.to_unsafe[i] = face_lookup(cp, style, emoji)
      end
      face_lookup(cp, style, emoji)
    end

    private def face_lookup(cp : UInt32, style : Style, emoji : Bool) : Int32
      key = {cp, style, emoji}
      if id = @lookup[key]?
        return id
      end
      keep = CELL_FILLING.any?(&.includes?(cp))
      @lookup[key] = mapped(cp, keep) || (emoji ? color_face(cp, style, keep) : text_face(cp, style, keep))
    end

    # The style's face, the regular font in the style, the fallback files,
    # then fontconfig's fonts; the style's face (drawing tofu) when none
    # has *cp*.
    private def text_face(cp : UInt32, style : Style, keep : Bool) : Int32
      own = style.value.to_i32
      return own if @faces[own].has?(cp)
      if !style.regular? && @faces[0].has?(cp)
        return open_spec(@faces[0].spec, true, style) || 0
      end
      configured_fallback(cp, style, keep, false) || system_fallback(cp, style, keep, false) || own
    end

    # The first color font of the fallback files, then fontconfig's;
    # `#text_face` when none has *cp*.
    private def color_face(cp : UInt32, style : Style, keep : Bool) : Int32
      configured_fallback(cp, Style::Regular, keep, true) ||
        system_fallback(cp, Style::Regular, keep, true) || face_for(cp, style)
    end

    private def mapped(cp : UInt32, keep : Bool) : Int32?
      return nil if @options.codepoint_map.empty?
      return nil unless i = @options.codepoint_map.index(&.includes?(cp))
      key = {i, keep}
      id = @mapped.fetch(key) { @mapped[key] = @options.codepoint_map[i].spec.try { |spec| open_spec(spec, keep, Style::Regular) } }
      id && @faces[id].has?(cp) ? id : nil
    end

    private def configured_fallback(cp : UInt32, style : Style, keep : Bool, color : Bool) : Int32?
      return nil if @options.fallback.empty?
      ids = @fallbacks[{keep, style}] ||= @options.fallback.compact_map { |spec| open_spec(spec, keep, style) }
      ids.find { |id| draws?(id, cp, color) }
    end

    # The fontconfig font having *cp*, preferring the ones found before.
    private def system_fallback(cp : UInt32, style : Style, keep : Bool, color : Bool) : Int32?
      return nil unless @options.system_fallback
      ids = @system[{keep, style}] ||= [] of Int32
      if id = ids.find { |i| draws?(i, cp, color) }
        return id
      end
      return nil unless found = Font.covering(system_base(color), cp, color)
      file, index = found
      return nil unless (id = open_spec("#{file}:#{index}", keep, style)) && draws?(id, cp, color)
      ids << id
      id
    end

    # The pattern fontconfig's fallbacks should resemble.
    private def system_base(color : Bool) : String
      return "emoji" if color
      Font.name?(@options.regular) ? @options.regular : MONOSPACE
    end

    private def draws?(id : Int32, cp : UInt32, color : Bool) : Bool
      @faces[id].has?(cp) && (!color || @faces[id].color?)
    end

    # The face of *spec* in *style*, scaled to the regular face unless
    # *keep*; opened once, nil when it does not open.
    private def open_spec(spec : String, keep : Bool, style : Style) : Int32?
      key = {spec, keep, style}
      @by_file.fetch(key) { @by_file[key] = open_face(spec, keep, style) }
    end

    private def open_face(spec : String, keep : Bool, style : Style) : Int32?
      unless face = Face.open(@library, spec, @size, @options, thicken)
        Log.warn { "can't open font #{spec}" }
        return nil
      end
      ratio = keep ? 1.0 : size_ratio(face)
      if ratio != 1.0
        face.close
        return nil unless face = Face.open(@library, spec, @size * ratio, @options, thicken)
      end
      if !face.color? && synthesizes?(style)
        face.synthesize(style.heavy? && !face.bold?, style.slanted? && !face.italic?)
      end
      @faces << face
      @faces.size - 1
    end

    # Scale shrinking fallback *face* to the regular face: its x-height
    # (else cap height) at most the regular one's, CJK ideographs at
    # most two cells wide. Faces are never enlarged (their glyphs would
    # leave the cell); 1.0 for color and bitmap faces and small changes.
    private def size_ratio(face : Face) : Float64
      return 1.0 if face.color? || !face.scalable?
      primary = @faces[0]
      r = 1.0
      if (pe = primary.ex_height) > 0 && (fe = face.ex_height) > 0
        r = pe / fe
      elsif (pc = primary.cap_height) > 0 && (fc = face.cap_height) > 0
        r = pc / fc
      end
      if (ic = face.ic_width) > 0
        r = Math.min(r, 2 * @metrics.cell_width / ic)
      end
      r = r.clamp(0.5, 1.0)
      r > 0.95 ? 1.0 : r
    end

    def close : Nil
      @faces.each(&.close)
      @faces.clear
    end

    # Closes the faces opened so far and raises `Error` for *file*.
    private def failed(file : String) : NoReturn
      close
      raise Error.new(file)
    end
  end
end
