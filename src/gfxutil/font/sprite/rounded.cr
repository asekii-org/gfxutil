module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # `Font::Sprite`: full blocks with the corners of one side, or one
  # corner, rounded, the radius half or a full cell width, so a run of them
  # caps a filled span.
  module Rounded
    # {right side?, top corner round?, bottom corner round?, radius in cell
    # widths} per code point from 0x100000.
    private CORNERS = {
      {false, true, true, 0.5}, {true, true, true, 0.5},
      {false, true, false, 0.5}, {false, false, true, 0.5},
      {true, true, false, 0.5}, {true, false, true, 0.5},
      {false, true, true, 1.0}, {true, true, true, 1.0},
      {false, true, false, 1.0}, {false, false, true, 1.0},
      {true, true, false, 1.0}, {true, false, true, 1.0},
    }

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      right, top, bottom, radius = CORNERS[cp - 0x100000]
      w = c.width.to_f
      h = c.height.to_f
      # Capped at half the height so top and bottom curves never overlap.
      r = Math.min(w * radius, h / 2)
      k = r * (Math.sqrt(2) - 1) * 4 / 3
      # Drawn as the left side; the right shapes mirror x.
      x = right ? ->(v : Float64) { w - v } : ->(v : Float64) { v }
      path = SpritePath.new.move_to(x.call(w), 0)
      if top
        path.line_to(x.call(r), 0).curve_to(x.call(r - k), 0, x.call(0.0), r - k, x.call(0.0), r)
      else
        path.line_to(x.call(0.0), 0)
      end
      if bottom
        path.line_to(x.call(0.0), h - r).curve_to(x.call(0.0), h - r + k, x.call(r - k), h, x.call(r), h)
      else
        path.line_to(x.call(0.0), h)
      end
      c.fill_path(path.line_to(x.call(w), h).close)
    end
  end
end
