require "./canvas"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Block Elements, U+2580–U+259F.
  module Block
    LIGHT  = 0x40_u8
    MEDIUM = 0x80_u8
    DARK   = 0xc0_u8

    # Quadrant bits: top left, top right, bottom left, bottom right.
    private QUADRANTS = {0b0100, 0b1000, 0b0001, 0b1101, 0b1001, 0b0111, 0b1011, 0b0010, 0b0110, 0b1110}

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      case cp
      when 0x2580         then block(c, 1.0, 0.5)
      when 0x2581..0x2587 then block(c, 1.0, (cp - 0x2580) / 8, y: 2)
      when 0x2588         then c.fill(0.0, 1.0, 0.0, 1.0)
      when 0x2589..0x258F then block(c, (0x2590 - cp) / 8, 1.0)
      when 0x2590         then block(c, 0.5, 1.0, x: 2)
      when 0x2591         then c.fill(0.0, 1.0, 0.0, 1.0, LIGHT)
      when 0x2592         then c.fill(0.0, 1.0, 0.0, 1.0, MEDIUM)
      when 0x2593         then c.fill(0.0, 1.0, 0.0, 1.0, DARK)
      when 0x2594         then block(c, 1.0, 0.125)
      when 0x2595         then block(c, 0.125, 1.0, x: 2)
      when 0x2596..0x259F then quadrants(c, QUADRANTS[cp - 0x2596])
      end
    end

    # A block *wf* by *hf* of the cell, rounded to whole pixels, placed at
    # the start (0), middle (1) or end (2) of each axis by *x* and *y*.
    def self.block(c : SpriteCanvas, wf : Float64, hf : Float64, x : Int32 = 0, y : Int32 = 0,
                   value : UInt8 = 255_u8) : Nil
      w = (c.width * wf).round(:ties_away).to_i32
      h = (c.height * hf).round(:ties_away).to_i32
      x0 = (c.width - w) * x // 2
      y0 = (c.height - h) * y // 2
      c.box(x0, y0, x0 + w, y0 + h, value)
    end

    # Quadrants by *bits*: 1 top left, 2 top right, 4 bottom left, 8 bottom
    # right.
    def self.quadrants(c : SpriteCanvas, bits : Int32) : Nil
      c.fill(0.0, 0.5, 0.0, 0.5) if bits & 1 != 0
      c.fill(0.5, 1.0, 0.0, 0.5) if bits & 2 != 0
      c.fill(0.0, 0.5, 0.5, 1.0) if bits & 4 != 0
      c.fill(0.5, 1.0, 0.5, 1.0) if bits & 8 != 0
    end
  end
end
