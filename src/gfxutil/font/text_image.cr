require "./collection"

# :nodoc:
# Draws a line of text into an RGBA image, as the image of a text drag.
module GfxUtil::Font::TextImage
  # The image of *text* (line breaks become spaces) in the regular faces
  # of *coll*, *fg* over *bg* at *opacity* (out of 1024), at most *max*
  # pixels wide and high: width, height and pixels; nil when it is empty.
  def self.render(coll : Collection, text : String, max : Int32,
                  fg : {UInt8, UInt8, UInt8}, bg : {UInt8, UInt8, UInt8}, opacity : Int32) : {Int32, Int32, Bytes}?
    text = text.gsub(/[\r\n]+/, " ")
    return nil if text.empty?
    m = coll.metrics
    glyphs = [] of {Face, UInt32, Int32}
    pen = 0.0
    text.each_char do |ch|
      cp = ch.ord.to_u32
      face = coll.faces[coll.face_for(cp, Style::Regular)]
      gid = face.glyph_index(cp)
      glyphs << {face, gid, pen.round.to_i32}
      pen += face.advance(gid)
    end
    w = Math.min(pen.ceil.to_i32, max)
    h = Math.min(m.ascent + (m.cell_height - m.ascent), max)
    return nil if w < 1 || h < 1
    cov = Bytes.new(w * h)
    glyphs.each { |(face, gid, x)| blit(cov, w, h, face, gid, x, m.ascent) }
    op = opacity / 1024.0
    rgba = Bytes.new(w * h * 4)
    cov.each_with_index do |c8, i|
      c = c8 / 255.0
      a = c + (1.0 - c) * op
      o = i * 4
      3.times do |k|
        v = a > 0 ? (fg[k] * c + bg[k] * (1.0 - c) * op) / a : 0.0
        rgba[o + k] = v.round.clamp(0, 255).to_u8
      end
      rgba[o + 3] = (a * 255).round.clamp(0, 255).to_u8
    end
    {w, h, rgba}
  end

  # Adds the coverage of glyph *gid* of *face*, its origin at *x* and
  # *ascent*, to *cov* (*w* by *h*), keeping the larger value.
  private def self.blit(cov : Bytes, w : Int32, h : Int32, face : Face, gid : UInt32, x : Int32, ascent : Int32) : Nil
    return unless slot = face.render(gid)
    bm = slot.value.bitmap
    pitch = bm.pitch.abs
    x0 = x + slot.value.bitmap_left
    y0 = ascent - slot.value.bitmap_top
    bm.rows.to_i32.times do |gy|
      y = y0 + gy
      next unless 0 <= y < h
      row = bm.buffer + gy * pitch
      bm.width.to_i32.times do |gx|
        px = x0 + gx
        next unless 0 <= px < w
        v = case bm.pixel_mode
            when LibFT::PIXEL_MODE_GRAY then row[gx]
            when LibFT::PIXEL_MODE_MONO then (row[gx >> 3] >> (7 - (gx & 7))) & 1 != 0 ? 255_u8 : 0_u8
            when LibFT::PIXEL_MODE_BGRA then row[gx * 4 + 3]
            else                             0_u8
            end
        i = y * w + px
        cov[i] = v if v > cov[i]
      end
    end
  end
end
