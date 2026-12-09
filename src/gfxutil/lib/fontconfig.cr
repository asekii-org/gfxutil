module GfxUtil
  # :nodoc:
  # fontconfig bindings: font lookup by pattern and charset.
  @[::Link("fontconfig")]
  lib LibFC
    alias Config = Void*
    alias Pattern = Void*
    alias CharSet = Void*

    struct FontSet
      nfont : Int32
      sfont : Int32
      fonts : Pattern*
    end

    enum MatchKind
      Pattern = 0
      Font    = 1
      Scan    = 2
    end

    enum Result
      Match        = 0
      NoMatch      = 1
      TypeMismatch = 2
      NoId         = 3
      OutOfMemory  = 4
    end

    fun FcInitLoadConfigAndFonts : Config
    fun FcNameParse(name : UInt8*) : Pattern
    fun FcConfigSubstitute(config : Config, pattern : Pattern, kind : MatchKind) : Int32
    fun FcDefaultSubstitute(pattern : Pattern) : Void
    fun FcFontMatch(config : Config, pattern : Pattern, result : Result*) : Pattern
    fun FcPatternGetString(pattern : Pattern, object : UInt8*, n : Int32, s : UInt8**) : Result
    fun FcPatternGetInteger(pattern : Pattern, object : UInt8*, n : Int32, i : Int32*) : Result
    fun FcPatternCreate : Pattern
    fun FcPatternDestroy(pattern : Pattern) : Void
    fun FcPatternAddCharSet(pattern : Pattern, object : UInt8*, c : CharSet) : Int32
    fun FcPatternAddBool(pattern : Pattern, object : UInt8*, b : Int32) : Int32
    fun FcPatternGetCharSet(pattern : Pattern, object : UInt8*, n : Int32, c : CharSet*) : Result
    fun FcPatternGetBool(pattern : Pattern, object : UInt8*, n : Int32, b : Int32*) : Result
    fun FcCharSetCreate : CharSet
    fun FcCharSetAddChar(c : CharSet, ucs4 : UInt32) : Int32
    fun FcCharSetHasChar(c : CharSet, ucs4 : UInt32) : Int32
    fun FcCharSetDestroy(c : CharSet) : Void
    fun FcFontSort(config : Config, pattern : Pattern, trim : Int32, csp : CharSet*, result : Result*) : FontSet*
    fun FcFontSetDestroy(set : FontSet*) : Void
    fun FcConfigUptoDate(config : Config) : Int32
    fun FcConfigDestroy(config : Config) : Void
  end
end
