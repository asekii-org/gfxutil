require "./face"

module GfxUtil::Font
  # :nodoc:
  record ShapedGlyph, gid : UInt32, cluster : Int32, x_offset : Float64, y_offset : Float64,
    x_advance : Float64

  # :nodoc:
  class Shaper
    @buf : LibHB::Buffer*
    @out = [] of ShapedGlyph

    def initialize
      @buf = LibHB.hb_buffer_create
    end

    def shape(face : Face, cps : Array(UInt32), clusters : Array(Int32),
              features : Slice(LibHB::Feature) = Slice(LibHB::Feature).empty) : Array(ShapedGlyph)
      @out.clear
      LibHB.hb_buffer_clear_contents(@buf)
      LibHB.hb_buffer_set_content_type(@buf, LibHB::BUFFER_CONTENT_TYPE_UNICODE)
      cps.each_with_index { |cp, i| LibHB.hb_buffer_add(@buf, cp, clusters[i].to_u32) }
      LibHB.hb_buffer_guess_segment_properties(@buf)
      LibHB.hb_shape(face.hb, @buf, features.to_unsafe, features.size.to_u32)
      n = 0_u32
      infos = LibHB.hb_buffer_get_glyph_infos(@buf, pointerof(n))
      pos = LibHB.hb_buffer_get_glyph_positions(@buf, nil)
      s = face.scale / 64.0
      n.times do |i|
        @out << ShapedGlyph.new(infos[i].codepoint, infos[i].cluster.to_i32,
          pos[i].x_offset * s, pos[i].y_offset * s, pos[i].x_advance * s)
      end
      @out
    end

    def close : Nil
      LibHB.hb_buffer_destroy(@buf)
    end
  end
end
