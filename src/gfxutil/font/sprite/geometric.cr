require "./canvas"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Corner triangles of Geometric Shapes, U+25E2–U+25E5, U+25F8–U+25FA and
  # U+25FF.
  module Geometric
    enum Corner
      TopLeft
      TopRight
      BottomLeft
      BottomRight
    end

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      case cp
      when 0x25E2 then c.fill_path(triangle(c, :bottom_right))
      when 0x25E3 then c.fill_path(triangle(c, :bottom_left))
      when 0x25E4 then c.fill_path(triangle(c, :top_left))
      when 0x25E5 then c.fill_path(triangle(c, :top_right))
      when 0x25F8 then c.inner_stroke(triangle(c, :top_left), c.light)
      when 0x25F9 then c.inner_stroke(triangle(c, :top_right), c.light)
      when 0x25FA then c.inner_stroke(triangle(c, :bottom_left), c.light)
      when 0x25FF then c.inner_stroke(triangle(c, :bottom_right), c.light)
      end
    end

    # The half of the cell cut by a diagonal, with its right angle at
    # *corner*.
    def self.triangle(c : SpriteCanvas, corner : Corner) : SpritePath
      w = c.width
      h = c.height
      case corner
      in .top_left?     then SpritePath.polygon({0, 0}, {0, h}, {w, 0})
      in .top_right?    then SpritePath.polygon({0, 0}, {w, h}, {w, 0})
      in .bottom_left?  then SpritePath.polygon({0, 0}, {0, h}, {w, h})
      in .bottom_right? then SpritePath.polygon({0, h}, {w, h}, {w, 0})
      end
    end
  end
end
