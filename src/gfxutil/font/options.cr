require "./resolve"

# The font setting types of `Config`.
module GfxUtil::Font
  # Logical pixels per inch (Wayland's convention), for point sizes.
  private DPI = 96.0

  # :nodoc:
  def self.pixels(points : Float64) : Float64
    points * DPI / 72
  end

  # :nodoc:
  def self.points(pixels : Float64) : Float64
    pixels * 72 / DPI
  end

  # :nodoc:
  # The default family, which also stands in for a regular font that does
  # not open.
  MONOSPACE = "monospace"

  # How strongly outlines are fitted to the pixel grid.
  enum Hinting
    # Design outlines, independent of the size.
    None
    # Fitted vertically (FreeType's light target).
    Light
    # Fitted on both axes (FreeType's normal target).
    Full
  end

  # :nodoc:
  # The file and face index of a font *spec*: a fontconfig name or pattern,
  # `file` or `file:index`, with `~` expanded; nil when no installed font
  # has the named family.
  def self.file_of(spec : String) : {String, Int32}?
    return match(spec) if name?(spec)
    path, colon, text = spec.rpartition(':')
    index = text.to_i?
    file = colon.empty? || index.nil? ? spec : path
    {::Path[file].expand(home: true).to_s, index || 0}
  end

  # :nodoc:
  ASCII_PRINTABLE = " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"

  # The styles made from the regular outlines when the font lacks them.
  @[Flags]
  enum Synthetic : UInt8
    Bold
    Italic
    BoldItalic
  end

  # :nodoc:
  # The bold, italic or bold-italic font value that takes the regular face
  # as it is.
  REGULAR = "regular"

  # :nodoc:
  enum Style : UInt8
    Regular
    Italic
    Bold
    BoldItalic

    def self.of(bold : Bool, italic : Bool) : Style
      if bold
        italic ? BoldItalic : Bold
      else
        italic ? Italic : Regular
      end
    end

    # Whether text in the style is bold.
    def heavy? : Bool
      bold? || bold_italic?
    end

    # Whether text in the style is slanted.
    def slanted? : Bool
      italic? || bold_italic?
    end

    # The fontconfig pattern suffix asking for the style.
    def pattern_suffix : String
      {"", ":italic", ":bold", ":bold:italic"}[value]
    end

    # The `Synthetic` flag allowing the style to be synthesized.
    def synthetic : Synthetic
      {Synthetic::None, Synthetic::Italic, Synthetic::Bold, Synthetic::BoldItalic}[value]
    end
  end

  # A metrics adjustment: logical pixels added, or a percentage.
  struct Adjust
    getter amount : Float64
    getter? percent : Bool

    def initialize(@amount : Float64 = 0.0, @percent : Bool = false)
    end

    # Returns the adjustment of *s*: a number of logical pixels (`1`,
    # `-0.5`) or a percentage (`10%`).
    #
    # Raises `ArgumentError` for anything else.
    def self.parse(s : String) : Adjust
      s = s.strip
      if s.ends_with?('%')
        new(s[0...-1].to_f64, true)
      else
        new(s.to_f64)
      end
    end

    # :nodoc:
    def apply(value : Number, scale : Float64) : Int32
      v = @percent ? value * (1 + @amount / 100) : value + @amount * scale
      v.round.to_i32
    end

    def to_s(io : IO) : Nil
      io << (@amount == @amount.to_i ? @amount.to_i : @amount)
      io << '%' if @percent
    end
  end

  # Named code point ranges for the narrow and wide symbol settings.
  private SYMBOL_SETS = {
    "powerline" => [{0xE0A0_u32, 0xE0A3_u32}, {0xE0B0_u32, 0xE0D7_u32}],
    "nerd"      => [{0x23FB_u32, 0x23FE_u32}, {0x2665_u32, 0x2665_u32}, {0x26A1_u32, 0x26A1_u32},
               {0x2B58_u32, 0x2B58_u32}, {0xE000_u32, 0xE00A_u32}, {0xE0A0_u32, 0xE0A3_u32},
               {0xE0B0_u32, 0xE0D7_u32}, {0xE200_u32, 0xE2A9_u32}, {0xE300_u32, 0xE3E3_u32},
               {0xE5FA_u32, 0xE6BB_u32}, {0xE700_u32, 0xE958_u32}, {0xEA60_u32, 0xEC84_u32},
               {0xED00_u32, 0xF2FF_u32}, {0xF300_u32, 0xF381_u32}, {0xF400_u32, 0xF533_u32},
               {0xF0001_u32, 0xF1AF0_u32}],
    "pua"     => [{0xE000_u32, 0xF8FF_u32}, {0xF0000_u32, 0xFFFFD_u32}, {0x100000_u32, 0x10FFFD_u32}],
    "box"     => [{0x2500_u32, 0x259F_u32}],
    "braille" => [{0x2800_u32, 0x28FF_u32}],
    "emoji"   => [{0x1F300_u32, 0x1F64F_u32}, {0x1F680_u32, 0x1F6FF_u32}, {0x1F900_u32, 0x1F9FF_u32},
                {0x1FA70_u32, 0x1FAFF_u32}],
  }

  # Code point *ranges* drawn with the font *spec* (nil: the usual fonts).
  record CodepointMap, ranges : Array({UInt32, UInt32}), spec : String? do
    # Parses a comma separated list of ranges (`E000-F8FF`, `U+2665`) and
    # the names `powerline`, `nerd`, `pua`, `box`, `braille` and `emoji`;
    # *spec* `none` or empty keeps the usual fonts.
    #
    # Raises `ArgumentError` for a bad range or an unknown set.
    def self.parse(ranges : String, spec : String) : CodepointMap
      list = ranges.split(',').flat_map do |r|
        r = r.strip
        next set if set = SYMBOL_SETS[r.downcase]?
        a, dash, b = r.partition('-')
        first = code_point(a, r)
        last = dash.empty? ? first : code_point(b, r)
        raise ArgumentError.new("bad range #{r}") if last < first
        [{first, last}]
      end
      spec = spec.strip
      new(list, spec.empty? || spec == "none" ? nil : spec)
    end

    private def self.code_point(s : String, range : String) : UInt32
      hex = s.strip.lchop("U+").lchop("u+")
      v = hex.to_u32?(16) || raise ArgumentError.new("bad code point or set #{range}")
      raise ArgumentError.new("bad code point #{range}") if v > 0x10ffff
      v
    end

    # :nodoc:
    def includes?(cp : UInt32) : Bool
      @ranges.any? { |(a, b)| a <= cp <= b }
    end

    # Writes the map as `ranges=spec`, with `none` for the usual fonts:
    # the two strings `.parse` reads back.
    #
    # ```
    # map = CodepointMap.parse("U+2665", "none")
    # map.spec # => nil
    # map.to_s # => "U+2665=none"
    # ```
    def to_s(io : IO) : Nil
      @ranges.each_with_index do |(a, b), i|
        io << ',' if i > 0
        io << "U+" << a.to_s(16).upcase.rjust(4, '0')
        io << "-U+" << b.to_s(16).upcase.rjust(4, '0') if b != a
      end
      io << '=' << (@spec || "none")
    end
  end

  # :nodoc:
  record Options,
    regular : String,
    size : Float64 = 12.0,
    antialias : Bool = true,
    autohint : Bool = true,
    hinting : Hinting = Hinting::Light,
    bold : String? = nil,
    italic : String? = nil,
    bold_italic : String? = nil,
    fallback : Array(String) = [] of String,
    system_fallback : Bool = true,
    codepoint_map : Array(CodepointMap) = [] of CodepointMap,
    features : Array(String) = [] of String,
    variations : Array(String) = [] of String,
    variations_bold : Array(String) = [] of String,
    variations_italic : Array(String) = [] of String,
    variations_bold_italic : Array(String) = [] of String,
    synthetic_style : Synthetic = Synthetic::All,
    thicken : Float64 = 0.0,
    adjust_cell_width : Adjust = Adjust.new,
    adjust_cell_height : Adjust = Adjust.new,
    adjust_baseline : Adjust = Adjust.new,
    adjust_underline_position : Adjust = Adjust.new,
    adjust_underline_thickness : Adjust = Adjust.new,
    adjust_strikethrough_position : Adjust = Adjust.new,
    adjust_strikethrough_thickness : Adjust = Adjust.new,
    adjust_overline_position : Adjust = Adjust.new,
    adjust_overline_thickness : Adjust = Adjust.new,
    adjust_cursor_thickness : Adjust = Adjust.new,
    adjust_cursor_height : Adjust = Adjust.new,
    adjust_box_thickness : Adjust = Adjust.new,
    ascii_printable : String = ASCII_PRINTABLE do
    # Whether the `synthetic` setting lets *style* be made from the outlines.
    def synthesizes?(style : Style) : Bool
      @synthetic_style.includes?(style.synthetic) && !style.regular?
    end

    # The font *style* opens and whether the style is synthesized on it.
    def style_font(style : Style) : {String, Bool}
      spec, _ = own(style)
      return {@regular, false} if style.regular? || spec == REGULAR
      return {spec, synthesizes?(style)} if spec
      {Font.name?(@regular) ? @regular + style.pattern_suffix : @regular, synthesizes?(style)}
    end

    # The variable font axes of *style*: `variations`, then the style's own.
    def style_variations(style : Style) : Array(String)
      _, extra = own(style)
      extra.empty? ? @variations : @variations + extra
    end

    private def own(style : Style) : {String?, Array(String)}
      case style
      in .regular?     then {nil, [] of String}
      in .italic?      then {@italic, @variations_italic}
      in .bold?        then {@bold, @variations_bold}
      in .bold_italic? then {@bold_italic, @variations_bold_italic}
      end
    end
  end
end
