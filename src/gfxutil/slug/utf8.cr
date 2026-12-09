# :nodoc:
# UTF-8 decoding of the text that `emit_text`, `measure_text` and
# `CurveAtlas#add_text` take as bytes.
module GfxUtil::UTF8
  INVALID = 0xFFFD_u32

  private MIN = StaticArray[0_u32, 0_u32, 0x80_u32, 0x800_u32, 0x10000_u32]

  # The code point at *index* of *bytes* and the index after it; a bad or
  # cut-short sequence is one `INVALID`.
  def self.next(bytes : Bytes, index : Int32) : {UInt32, Int32}
    rest = bytes.size - index
    return {INVALID, bytes.size} if rest <= 0
    c = bytes.to_unsafe + index
    b = c[0]
    return {b.to_u32, index + 1} if b < 0x80
    if b < 0xC0
      return {INVALID, index + 1}
    elsif b < 0xE0
      len, u = 2, (b & 0x1F).to_u32
    elsif b < 0xF0
      len, u = 3, (b & 0x0F).to_u32
    elsif b < 0xF8
      len, u = 4, (b & 0x07).to_u32
    else
      return {INVALID, index + 1}
    end
    j = 1
    while j < len
      return {INVALID, bytes.size} if j >= rest
      d = c[j]
      return {INVALID, index + j} if d & 0xC0 != 0x80
      u = (u << 6) | (d & 0x3F)
      j += 1
    end
    u = INVALID if u < MIN[len] || u > 0x10FFFF || (0xD800 <= u <= 0xDFFF)
    {u, index + len}
  end
end
