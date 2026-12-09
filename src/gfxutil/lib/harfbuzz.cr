module GfxUtil
  # :nodoc:
  # HarfBuzz bindings: text shaping with FreeType faces.
  @[::Link("harfbuzz")]
  lib LibHB
    type Buffer = Void
    type Font = Void

    struct GlyphInfo
      codepoint : UInt32 # glyph index after shaping
      mask : UInt32
      cluster : UInt32
      var1 : UInt32
      var2 : UInt32
    end

    # Positions in 26.6 fixed point for fonts made by `hb_ft_font_create`.
    struct GlyphPosition
      x_advance : Int32
      y_advance : Int32
      x_offset : Int32
      y_offset : Int32
      var : UInt32
    end

    # An OpenType feature setting over the cluster range *start* -
    # *stop* (C `end`).
    struct Feature
      tag : UInt32
      value : UInt32
      start : UInt32
      stop : UInt32
    end

    BUFFER_CONTENT_TYPE_UNICODE = 1

    fun hb_buffer_create : Buffer*
    fun hb_buffer_destroy(buf : Buffer*) : Void
    fun hb_buffer_set_content_type(buf : Buffer*, type : Int32) : Void
    fun hb_buffer_add(buf : Buffer*, codepoint : UInt32, cluster : UInt32) : Void
    fun hb_buffer_clear_contents(buf : Buffer*) : Void
    fun hb_buffer_add_utf8(buf : Buffer*, text : UInt8*, text_length : Int32, item_offset : UInt32, item_length : Int32) : Void
    fun hb_buffer_guess_segment_properties(buf : Buffer*) : Void
    fun hb_buffer_get_glyph_infos(buf : Buffer*, length : UInt32*) : GlyphInfo*
    fun hb_buffer_get_glyph_positions(buf : Buffer*, length : UInt32*) : GlyphPosition*
    fun hb_ft_font_create(ft_face : Void*, destroy : Void*) : Font*
    fun hb_ft_font_create_referenced(ft_face : Void*) : Font*
    fun hb_ft_font_set_load_flags(font : Font*, load_flags : Int32) : Void
    fun hb_font_destroy(font : Font*) : Void
    fun hb_shape(font : Font*, buf : Buffer*, features : Feature*, num_features : UInt32) : Void
    fun hb_feature_from_string(str : UInt8*, len : Int32, feature : Feature*) : Int32
    fun hb_tag_from_string(str : UInt8*, len : Int32) : UInt32
    fun hb_font_set_variation(font : Font*, tag : UInt32, value : Float32) : Void
    fun hb_ft_hb_font_changed(font : Font*) : Int32
  end
end
