require "./box"
require "./block"
require "./geometric"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Symbols for Legacy Computing, U+1FB00–U+1FBAF, U+1FBBD–U+1FBBF and
  # U+1FBCE–U+1FBEF.
  module Legacy
    MEDIUM = Block::MEDIUM

    # Smooth mosaics U+1FB3C–U+1FB67 on a 3 by 4 grid, rows split by `|` so
    # the index of a point matches its pattern position; `#` is filled.
    private MOSAICS = {
      "...|...|#..|##.", "...|...|#\\.|###", "...|#..|#\\.|##.", "...|#..|##.|###",
      "#..|#..|##.|##.", "/##|###|###|###", "./#|###|###|###", ".##|.##|###|###",
      "..#|.##|###|###", ".##|.##|.##|###", "...|./#|###|###", "...|...|..#|.##",
      "...|...|./#|###", "...|..#|./#|.##", "...|..#|.##|###", "..#|..#|.##|.##",
      "##\\|###|###|###", "#\\.|###|###|###", "##.|##.|###|###", "#..|##.|###|###",
      "##.|##.|##.|###", "...|#\\.|###|###", "###|###|###|\\##", "###|###|###|.\\#",
      "###|###|.##|.##", "###|###|.##|..#", "###|.##|.##|.##", "##.|#..|...|...",
      "###|#/.|...|...", "##.|#/.|#..|...", "###|##.|#..|...", "##.|##.|#..|#..",
      "###|###|#/.|...", "###|###|###|##/", "###|###|###|#/.", "###|###|##.|##.",
      "###|###|##.|#..", "###|##.|##.|##.", ".##|..#|...|...", "###|.\\#|...|...",
      ".##|.\\#|..#|...", "###|.##|..#|...", ".##|.##|..#|..#", "###|###|.\\#|...",
    }

    # Edges a triangle to the cell center stands on.
    enum Edge
      Left
      Top
      Right
      Bottom
    end

    # Corner diagonal sets U+1FBA0–U+1FBAE: 1 top left, 2 top right,
    # 4 bottom left, 8 bottom right.
    private CORNER_LINES = {1, 2, 4, 8, 5, 10, 12, 3, 9, 6, 14, 13, 11, 7, 15}

    # Lines U+1FBD0–U+1FBDF between fractions of the cell {x0, y0, x1, y1}.
    private DIAGONALS = {
      { {1.0, 0.5, 0.0, 1.0} }, { {1.0, 0.0, 0.0, 0.5} }, { {0.0, 0.0, 1.0, 0.5} }, { {0.0, 0.5, 1.0, 1.0} },
      { {0.0, 0.0, 0.5, 1.0} }, { {0.5, 0.0, 1.0, 1.0} }, { {1.0, 0.0, 0.5, 1.0} }, { {0.5, 0.0, 0.0, 1.0} },
      { {0.0, 0.0, 0.5, 0.5}, {0.5, 0.5, 1.0, 0.0} }, { {1.0, 0.0, 0.5, 0.5}, {0.5, 0.5, 1.0, 1.0} },
      { {0.0, 1.0, 0.5, 0.5}, {0.5, 0.5, 1.0, 1.0} }, { {0.0, 0.0, 0.5, 0.5}, {0.5, 0.5, 0.0, 1.0} },
      { {0.0, 0.0, 0.5, 1.0}, {0.5, 1.0, 1.0, 0.0} }, { {1.0, 0.0, 0.0, 0.5}, {0.0, 0.5, 1.0, 1.0} },
      { {0.0, 1.0, 0.5, 0.0}, {0.5, 0.0, 1.0, 1.0} }, { {0.0, 0.0, 1.0, 0.5}, {1.0, 0.5, 0.0, 1.0} },
    }

    # Circle centers of U+1FBE0–U+1FBE3 (hollow), U+1FBE8–U+1FBEF (filled)
    # as fractions of the cell.
    private CIRCLES        = { {0.5, 0.0}, {1.0, 0.5}, {0.5, 1.0}, {0.0, 0.5} }
    private CORNER_CIRCLES = { {1.0, 0.0}, {0.0, 1.0}, {1.0, 1.0}, {0.0, 0.0} }

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      case cp
      when 0x1FB00..0x1FB3B
        i = (cp - 0x1FB00).to_i32
        sextants(c, i + i // 0x14 + 1)
      when 0x1FB3C..0x1FB67 then mosaic(c, MOSAICS[cp - 0x1FB3C])
      when 0x1FB68..0x1FB6B
        edge_triangle(c, Edge.new((cp - 0x1FB68).to_i32))
        c.invert
        c.clip_to_cell
      when 0x1FB6C..0x1FB6F then edge_triangle(c, Edge.new((cp - 0x1FB6C).to_i32))
      when 0x1FB70..0x1FB75
        n = (cp + 1 - 0x1FB70).to_i32
        c.fill(n / 8, (n + 1) / 8, 0.0, 1.0)
      when 0x1FB76..0x1FB7B
        n = (cp + 1 - 0x1FB76).to_i32
        c.fill(0.0, 1.0, n / 8, (n + 1) / 8)
      when 0x1FB7C..0x1FB97 then blocks(c, cp)
      when 0x1FB98, 0x1FB99 then hatch(c, cp == 0x1FB99)
      when 0x1FB9A
        edge_triangle(c, :top)
        edge_triangle(c, :bottom)
      when 0x1FB9B
        edge_triangle(c, :left)
        edge_triangle(c, :right)
      when 0x1FB9C          then c.fill_path(Geometric.triangle(c, :top_left), MEDIUM)
      when 0x1FB9D          then c.fill_path(Geometric.triangle(c, :top_right), MEDIUM)
      when 0x1FB9E          then c.fill_path(Geometric.triangle(c, :bottom_right), MEDIUM)
      when 0x1FB9F          then c.fill_path(Geometric.triangle(c, :bottom_left), MEDIUM)
      when 0x1FBA0..0x1FBAE then corner_lines(c, CORNER_LINES[cp - 0x1FBA0])
      when 0x1FBAF          then Box.lines(c, Box::HEAVY, Box::LIGHT, Box::HEAVY, Box::LIGHT)
      when 0x1FBBD
        Box.diagonal(c, true)
        Box.diagonal(c, false)
        c.invert
        c.clip_to_cell
      when 0x1FBBE
        corner_lines(c, 8)
        c.invert
        c.clip_to_cell
      when 0x1FBBF
        corner_lines(c, 15)
        c.invert
        c.clip_to_cell
      when 0x1FBCE then Block.block(c, 2 / 3, 1.0)
      when 0x1FBCF then Block.block(c, 1 / 3, 1.0)
      when 0x1FBD0..0x1FBDF
        DIAGONALS[cp - 0x1FBD0].each do |(x0, y0, x1, y1)|
          c.line(x0 * c.width, y0 * c.height, x1 * c.width, y1 * c.height, c.light)
        end
      when 0x1FBE0..0x1FBE3 then circle(c, CIRCLES[cp - 0x1FBE0], false)
      when 0x1FBE4          then Block.block(c, 0.5, 0.5, x: 1)
      when 0x1FBE5          then Block.block(c, 0.5, 0.5, x: 1, y: 2)
      when 0x1FBE6          then Block.block(c, 0.5, 0.5, y: 1)
      when 0x1FBE7          then Block.block(c, 0.5, 0.5, x: 2, y: 1)
      when 0x1FBE8..0x1FBEB then circle(c, CIRCLES[cp - 0x1FBE8], true)
      when 0x1FBEC..0x1FBEF then circle(c, CORNER_CIRCLES[cp - 0x1FBEC], true)
      end
    end

    # Sextants by *bits*: 1 top left, 2 top right, 4 middle left, 8 middle
    # right, 16 bottom left, 32 bottom right.
    def self.sextants(c : SpriteCanvas, bits : Int32) : Nil
      6.times do |i|
        next if bits & (1 << i) == 0
        x = (i % 2) / 2
        y = (i // 2) / 3
        c.fill(x, x + 0.5, y, y + 1 / 3)
      end
    end

    private def self.mosaic(c : SpriteCanvas, p : String) : Nil
      on = ->(i : Int32) { p.byte_at(i) == '#'.ord }
      w = c.width
      h = c.height
      upper = h / 3
      lower = 2 * h / 3
      path = SpritePath.new
      corner = ->(x : Float64, y : Float64) { path.subs.empty? ? path.move_to(x, y) : path.line_to(x, y) }
      corner.call(0.0, 0.0) if on.call(0)
      corner.call(0.0, upper) if on.call(4) && !(on.call(0) && on.call(8))
      corner.call(0.0, lower) if on.call(8) && !(on.call(4) && on.call(12))
      corner.call(0.0, h.to_f) if on.call(12)
      corner.call(w / 2, h.to_f) if on.call(13) && !(on.call(12) && on.call(14))
      corner.call(w.to_f, h.to_f) if on.call(14)
      corner.call(w.to_f, lower) if on.call(10) && !(on.call(14) && on.call(6))
      corner.call(w.to_f, upper) if on.call(6) && !(on.call(10) && on.call(2))
      corner.call(w.to_f, 0.0) if on.call(2)
      corner.call(w / 2, 0.0) if on.call(1) && !(on.call(2) && on.call(0))
      return if path.subs.empty?
      c.fill_path(path.close)
    end

    # The triangle from *edge* to the cell center.
    def self.edge_triangle(c : SpriteCanvas, edge : Edge) : Nil
      w = c.width
      h = c.height
      x0, y0, x1, y1 = case edge
                       in .top?    then {w, 0, 0, 0}
                       in .left?   then {0, 0, 0, h}
                       in .bottom? then {0, h, w, h}
                       in .right?  then {w, h, w, 0}
                       end
      cx = (w / 2).round(:ties_away)
      cy = (h / 2).round(:ties_away)
      c.fill_path(SpritePath.polygon({cx, cy}, {x0, y0}, {x1, y1}))
    end

    private def self.blocks(c : SpriteCanvas, cp : UInt32) : Nil
      e = 0.125
      case cp
      when 0x1FB7C
        c.fill(0.0, e, 0.0, 1.0)
        c.fill(0.0, 1.0, 1 - e, 1.0)
      when 0x1FB7D
        c.fill(0.0, e, 0.0, 1.0)
        c.fill(0.0, 1.0, 0.0, e)
      when 0x1FB7E
        c.fill(1 - e, 1.0, 0.0, 1.0)
        c.fill(0.0, 1.0, 0.0, e)
      when 0x1FB7F
        c.fill(1 - e, 1.0, 0.0, 1.0)
        c.fill(0.0, 1.0, 1 - e, 1.0)
      when 0x1FB80
        c.fill(0.0, 1.0, 0.0, e)
        c.fill(0.0, 1.0, 1 - e, 1.0)
      when 0x1FB81
        {0, 2, 4, 7}.each { |n| c.fill(0.0, 1.0, n * e, (n + 1) * e) }
      when 0x1FB82..0x1FB86
        Block.block(c, 1.0, {0.25, 0.375, 0.625, 0.75, 0.875}[cp - 0x1FB82])
      when 0x1FB87..0x1FB8B
        Block.block(c, {0.25, 0.375, 0.625, 0.75, 0.875}[cp - 0x1FB87], 1.0, x: 2)
      when 0x1FB8C then Block.block(c, 0.5, 1.0, value: MEDIUM)
      when 0x1FB8D then Block.block(c, 0.5, 1.0, x: 2, value: MEDIUM)
      when 0x1FB8E then Block.block(c, 1.0, 0.5, value: MEDIUM)
      when 0x1FB8F then Block.block(c, 1.0, 0.5, y: 2, value: MEDIUM)
      when 0x1FB90 then c.fill(0.0, 1.0, 0.0, 1.0, MEDIUM)
      when 0x1FB91
        c.fill(0.0, 1.0, 0.0, 1.0, MEDIUM)
        Block.block(c, 1.0, 0.5)
      when 0x1FB92
        c.fill(0.0, 1.0, 0.0, 1.0, MEDIUM)
        Block.block(c, 1.0, 0.5, y: 2)
      when 0x1FB93
      when 0x1FB94
        c.fill(0.0, 1.0, 0.0, 1.0, MEDIUM)
        Block.block(c, 0.5, 1.0, x: 2)
      when 0x1FB95, 0x1FB96 then checker(c, cp == 0x1FB96 ? 1 : 0)
      when 0x1FB97
        w = c.width
        h = c.height
        c.box(0, h // 4, w, 2 * h // 4)
        c.box(0, 3 * h // 4, w, h)
      end
    end

    # A checkerboard 4 squares wide, its top left square filled unless
    # *parity* is 1.
    private def self.checker(c : SpriteCanvas, parity : Int32) : Nil
      w = c.width
      h = c.height
      rows = Math.max(1, (4.0 * h / w).round(:ties_away).to_i32)
      rows.times do |y|
        4.times do |x|
          next unless (x + y) % 2 == parity
          c.box(w * x // 4, h * y // rows, w * (x + 1) // 4, h * (y + 1) // rows)
        end
      end
    end

    # Diagonal hatching falling to the right, or rising (*rising*).
    private def self.hatch(c : SpriteCanvas, rising : Bool) : Nil
      c.clip_to_cell
      t = c.light
      w = c.width.to_f
      h = c.height.to_f
      n = Math.max(1, c.width // (2 * t))
      stride = (w / n).round(:ties_away)
      (-n..n).each do |i|
        a = i * stride
        if rising
          c.line(w + a, 0, a, h, t)
        else
          c.line(a, 0, w + a, h, t)
        end
      end
    end

    # Lines from the middle of the top or bottom edge to the middle of the
    # side, by *bits*: 1 top left, 2 top right, 4 bottom left, 8 bottom
    # right.
    def self.corner_lines(c : SpriteCanvas, bits : Int32) : Nil
      w = c.width
      h = c.height
      cx = w // 2 + w % 2
      cy = h // 2 + h % 2
      t = c.light
      c.line(cx, 0, 0, cy, t) if bits & 1 != 0
      c.line(cx, 0, w, cy, t) if bits & 2 != 0
      c.line(cx, h, 0, cy, t) if bits & 4 != 0
      c.line(cx, h, w, cy, t) if bits & 8 != 0
    end

    # A circle as big as the cell's smaller side around *at* (fractions of
    # the cell), cut to the cell.
    def self.circle(c : SpriteCanvas, at : {Float64, Float64}, filled : Bool) : Nil
      c.clip_to_cell
      x = at[0] * c.width
      y = at[1] * c.height
      r = 0.5 * Math.min(c.width, c.height)
      if filled
        c.fill_path(SpritePath.new.circle(x, y, r))
      else
        t = c.light
        c.stroke(SpritePath.new.circle(x, y, r - t / 2), t)
      end
    end
  end
end
