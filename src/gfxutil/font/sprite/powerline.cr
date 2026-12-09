require "./box"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Powerline separators, U+E0B0–U+E0BF, U+E0D2 and U+E0D4.
  module Powerline
    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      w = c.width
      h = c.height
      case cp
      when 0xE0B0 then c.fill_path(SpritePath.polygon({0, 0}, {w, h / 2}, {0, h}))
      when 0xE0B1 then chevron(c)
      when 0xE0B2 then c.fill_path(SpritePath.polygon({w, 0}, {0, h / 2}, {w, h}))
      when 0xE0B3
        chevron(c)
        c.flip_horizontal
      when 0xE0B4 then c.fill_path(half_circle(c, false).close)
      when 0xE0B5 then c.inner_stroke(half_circle(c, true), c.light)
      when 0xE0B6
        c.fill_path(half_circle(c, false).close)
        c.flip_horizontal
      when 0xE0B7
        c.inner_stroke(half_circle(c, true), c.light)
        c.flip_horizontal
      when 0xE0B8         then c.fill_path(SpritePath.polygon({0, 0}, {w, h}, {0, h}))
      when 0xE0BA         then c.fill_path(SpritePath.polygon({w, 0}, {w, h}, {0, h}))
      when 0xE0BC         then c.fill_path(SpritePath.polygon({0, 0}, {w, 0}, {0, h}))
      when 0xE0BE         then c.fill_path(SpritePath.polygon({0, 0}, {w, 0}, {w, h}))
      when 0xE0B9, 0xE0BF then Box.diagonal(c, false)
      when 0xE0BB, 0xE0BD then Box.diagonal(c, true)
      when 0xE0D2         then trapezoids(c)
      when 0xE0D4
        trapezoids(c)
        c.flip_horizontal
      end
    end

    private def self.chevron(c : SpriteCanvas) : Nil
      c.stroke(SpritePath.new.move_to(0, 0).line_to(c.width, c.height / 2).line_to(0, c.height), c.light)
    end

    # The right half circle (squashed when the cell is too narrow); with
    # *rim*, an open path that skips the left edge.
    private def self.half_circle(c : SpriteCanvas, rim : Bool) : SpritePath
      w = c.width.to_f
      h = c.height.to_f
      k = (Math.sqrt(2) - 1) * 4 / 3
      r = Math.min(w, h / 2)
      path = SpritePath.new.move_to(0, 0)
      path.line_to(1, 0) if rim
      path.curve_to(r * k, 0, r, r - r * k, r, r)
        .line_to(r, h - r)
        .curve_to(r, h - r + r * k, r * k, h, rim ? 1 : 0, h)
      path.line_to(0, h) if rim
      path
    end

    private def self.trapezoids(c : SpriteCanvas) : Nil
      w = c.width.to_f
      h = c.height.to_f
      t = c.light
      c.fill_path(SpritePath.polygon({0, 0}, {w, 0}, {w / 2, h / 2 - t / 2}, {0, h / 2 - t / 2}))
      c.fill_path(SpritePath.polygon({0, h}, {w, h}, {w / 2, h / 2 + t / 2}, {0, h / 2 + t / 2}))
    end
  end
end
