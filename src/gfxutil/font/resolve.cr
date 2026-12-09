require "../lib/fontconfig"

module GfxUtil::Font
  # Generic families fontconfig substitutes; any matched family serves them.
  private GENERIC_FAMILIES = {"monospace", "mono", "sans-serif", "sans", "serif", "emoji", "math", "system-ui", "cursive", "fantasy"}

  # File extensions that make a spec without `/` or `~` a file.
  private FONT_FILE = /\.(ttf|otf|ttc|otc|woff2?|pcf(\.gz)?|pfb|bdf)(:\d+)?\z/i

  @@fc_config : LibFC::Config = Pointer(Void).null
  @@matches = {} of String => {String, Int32}?
  @@covering = {} of {String, UInt32, Bool} => {String, Int32}?
  # The font of each {base, color, code point >> 8} page: fontconfig's
  # match for the page's installed characters (nil: none).
  @@pages = {} of {String, Bool, UInt32} => LibFC::Pattern?
  # The characters some installed font has; null until asked.
  @@chars : LibFC::CharSet = Pointer(Void).null
  @@matches_lock = Mutex.new
  @@generation = 0

  # :nodoc:
  # Counts the changes of the installed fonts `.refresh` saw.
  def self.generation : Int32
    @@generation
  end

  # :nodoc:
  # Reads the installed fonts again when they or fontconfig's config
  # changed; returns whether they did.
  def self.refresh : Bool
    @@matches_lock.synchronize do
      config = @@fc_config
      return false if config.null? || LibFC.FcConfigUptoDate(config) != 0
      LibFC.FcConfigDestroy(config)
      @@fc_config = Pointer(Void).null
      @@matches.clear
      @@covering.clear
      @@pages.each_value { |font| font.try { |f| LibFC.FcPatternDestroy(f) } }
      @@pages.clear
      LibFC.FcCharSetDestroy(@@chars) unless @@chars.null?
      @@chars = Pointer(Void).null
      @@generation += 1
      true
    end
  end

  # :nodoc:
  # Looks up the fonts of *options*, and the characters of the installed
  # fonts when it falls back on them, in the background, so the first
  # collection and system fallback find them ready.
  def self.prefetch(options : Options) : Nil
    Fiber::ExecutionContext::Isolated.new("fonts") do
      Style.each { |style| file_of(options.style_font(style)[0]) }
      @@matches_lock.synchronize { fc_config.try { |config| installed?(config, 0_u32) } } if options.system_fallback
    end
  end

  # :nodoc:
  # Whether *spec* is a fontconfig name or pattern (`JetBrains Mono`,
  # `Iosevka:style=Medium`) rather than a file.
  def self.name?(spec : String) : Bool
    !(spec.includes?('/') || spec.starts_with?('~') || spec.matches?(FONT_FILE))
  end

  # The file and face index fontconfig matches to *name*, cached; nil
  # when no installed font has the family *name* asks for.
  private def self.match(name : String) : {String, Int32}?
    @@matches_lock.synchronize do
      @@matches.fetch(name) { @@matches[name] = fc_match(name) }
    end
  end

  # The file and face index of the installed font closest to the pattern
  # *base* that has a glyph for *cp*, a color one when *color*; cached,
  # nil when no font has it.
  protected def self.covering(base : String, cp : UInt32, color : Bool) : {String, Int32}?
    @@matches_lock.synchronize do
      key = {base, cp, color}
      @@covering.fetch(key) { @@covering[key] = fc_covering(base, cp, color) }
    end
  end

  # The font for *cp* with *base* (color when *color*): its page's font
  # when that has *cp*, so a script comes from one font whatever the order
  # its characters arrive in; else fontconfig's match for *cp*, else the
  # first font of its sort that has *cp* (a match can lack it).
  private def self.fc_covering(base : String, cp : UInt32, color : Bool) : {String, Int32}?
    return nil unless config = fc_config
    return nil unless installed?(config, cp)
    key = {base, color, cp >> 8}
    page = @@pages.fetch(key) { @@pages[key] = page_font(config, base, color, cp & ~0xff_u32) }
    return file_index(page) if page && covers?(page, cp, color)
    chars = LibFC.FcCharSetCreate
    LibFC.FcCharSetAddChar(chars, cp)
    pattern = fc_pattern(config, base, chars, color)
    LibFC.FcCharSetDestroy(chars)
    return nil unless pattern
    begin
      font = LibFC.FcFontMatch(config, pattern, out result)
      unless font.null?
        found = covers?(font, cp, color) ? file_index(font) : nil
        LibFC.FcPatternDestroy(font)
        return found if found
      end
      fc_sorted(config, pattern, cp, color)
    ensure
      LibFC.FcPatternDestroy(pattern)
    end
  end

  # fontconfig's match for the installed characters of the 256 code points
  # from *first*: the font having most of them.
  private def self.page_font(config : LibFC::Config, base : String, color : Bool, first : UInt32) : LibFC::Pattern?
    chars = LibFC.FcCharSetCreate
    256.times do |i|
      cp = first + i
      LibFC.FcCharSetAddChar(chars, cp) if @@chars.null? || LibFC.FcCharSetHasChar(@@chars, cp) != 0
    end
    pattern = fc_pattern(config, base, chars, color)
    LibFC.FcCharSetDestroy(chars)
    return nil unless pattern
    font = LibFC.FcFontMatch(config, pattern, out result)
    LibFC.FcPatternDestroy(pattern)
    font.null? ? nil : font
  end

  # The pattern of *base* asking for *chars* (and color when *color*), with
  # fontconfig's substitutions; nil when *base* does not parse.
  private def self.fc_pattern(config : LibFC::Config, base : String, chars : LibFC::CharSet, color : Bool) : LibFC::Pattern?
    pattern = LibFC.FcNameParse(base)
    return nil if pattern.null?
    LibFC.FcPatternAddCharSet(pattern, "charset", chars)
    LibFC.FcPatternAddBool(pattern, "color", 1) if color
    LibFC.FcConfigSubstitute(config, pattern, LibFC::MatchKind::Pattern)
    LibFC.FcDefaultSubstitute(pattern)
    pattern
  end

  # The first font of fontconfig's sort for *pattern* that has *cp*.
  private def self.fc_sorted(config : LibFC::Config, pattern : LibFC::Pattern, cp : UInt32, color : Bool) : {String, Int32}?
    set = LibFC.FcFontSort(config, pattern, 1, nil, out result)
    return nil if set.null?
    set.value.nfont.times do |i|
      font = set.value.fonts[i]
      return file_index(font) if covers?(font, cp, color)
    end
    nil
  ensure
    LibFC.FcFontSetDestroy(set) if set && !set.null?
  end

  private def self.covers?(font : LibFC::Pattern, cp : UInt32, color : Bool) : Bool
    return false unless LibFC.FcPatternGetCharSet(font, "charset", 0, out has).match? && LibFC.FcCharSetHasChar(has, cp) != 0
    !color || (LibFC.FcPatternGetBool(font, "color", 0, out c).match? && c != 0)
  end

  private def self.file_index(font : LibFC::Pattern) : {String, Int32}?
    return nil unless file = fc_string(font, "file", 0)
    {file, LibFC.FcPatternGetInteger(font, "index", 0, out index).match? ? index : 0}
  end

  # Whether an installed font has *cp*: sorting for a code point no font
  # has costs as much as one that finds it, milliseconds each.
  private def self.installed?(config : LibFC::Config, cp : UInt32) : Bool
    if @@chars.null?
      pattern = LibFC.FcPatternCreate
      chars = Pointer(Void).null.as(LibFC::CharSet)
      set = LibFC.FcFontSort(config, pattern, 0, pointerof(chars), out result)
      LibFC.FcFontSetDestroy(set) unless set.null?
      LibFC.FcPatternDestroy(pattern)
      return true if chars.null?
      @@chars = chars
    end
    LibFC.FcCharSetHasChar(@@chars, cp) != 0
  end

  private def self.fc_config : LibFC::Config?
    config = @@fc_config
    config = @@fc_config = LibFC.FcInitLoadConfigAndFonts if config.null?
    config.null? ? nil : config
  end

  private def self.fc_match(name : String) : {String, Int32}?
    return nil unless config = fc_config
    pattern = LibFC.FcNameParse(name)
    return nil if pattern.null?
    begin
      wanted = fc_string(pattern, "family", 0)
      LibFC.FcConfigSubstitute(config, pattern, LibFC::MatchKind::Pattern)
      LibFC.FcDefaultSubstitute(pattern)
      found = LibFC.FcFontMatch(config, pattern, out result)
      return nil if found.null?
      begin
        return nil unless file = fc_string(found, "file", 0)
        return nil if wanted && !GENERIC_FAMILIES.includes?(wanted.downcase) && !fc_family?(found, wanted)
        index = LibFC.FcPatternGetInteger(found, "index", 0, out i).match? ? i : 0
        {file, index}
      ensure
        LibFC.FcPatternDestroy(found)
      end
    ensure
      LibFC.FcPatternDestroy(pattern)
    end
  end

  # Whether one of the families of *found* is *family*, ignoring case and
  # spaces as fontconfig does.
  private def self.fc_family?(found : LibFC::Pattern, family : String) : Bool
    key = family.downcase.delete(' ')
    n = 0
    while name = fc_string(found, "family", n)
      return true if name.downcase.delete(' ') == key
      n += 1
    end
    false
  end

  private def self.fc_string(pattern : LibFC::Pattern, object : String, n : Int32) : String?
    LibFC.FcPatternGetString(pattern, object, n, out s).match? ? String.new(s) : nil
  end
end
