require "./box"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Branch drawing (Kitty's git graph symbols, private use), U+F5D0–U+F60D.
  module Branch
    @[Flags]
    enum Arms
      Up
      Right
      Down
      Left
    end

    # Arms of the circle nodes U+F5F0–U+F60D, a filled and a hollow node
    # each.
    private NODE_ARMS = {
      Arms::Right, Arms::Left, Arms::Left | Arms::Right, Arms::Down, Arms::Up, Arms::Up | Arms::Down,
      Arms::Right | Arms::Down, Arms::Left | Arms::Down, Arms::Up | Arms::Right, Arms::Up | Arms::Left,
      Arms::Up | Arms::Down | Arms::Right, Arms::Up | Arms::Down | Arms::Left,
      Arms::Down | Arms::Left | Arms::Right, Arms::Up | Arms::Left | Arms::Right, Arms::All,
    }

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      case cp
      when 0xF5D0 then c.hline_middle(c.light)
      when 0xF5D1 then c.vline_middle(c.light)
      when 0xF5D2 then fading(c, :right)
      when 0xF5D3 then fading(c, :left)
      when 0xF5D4 then fading(c, :down)
      when 0xF5D5 then fading(c, :up)
      when 0xF5D6 then arcs(c, br: true)
      when 0xF5D7 then arcs(c, bl: true)
      when 0xF5D8 then arcs(c, tr: true)
      when 0xF5D9 then arcs(c, tl: true)
      when 0xF5DA then arcs(c, v: true, tr: true)
      when 0xF5DB then arcs(c, v: true, br: true)
      when 0xF5DC then arcs(c, tr: true, br: true)
      when 0xF5DD then arcs(c, v: true, tl: true)
      when 0xF5DE then arcs(c, v: true, bl: true)
      when 0xF5DF then arcs(c, tl: true, bl: true)
      when 0xF5E0 then arcs(c, h: true, bl: true)
      when 0xF5E1 then arcs(c, h: true, br: true)
      when 0xF5E2 then arcs(c, br: true, bl: true)
      when 0xF5E3 then arcs(c, h: true, tl: true)
      when 0xF5E4 then arcs(c, h: true, tr: true)
      when 0xF5E5 then arcs(c, tr: true, tl: true)
      when 0xF5E6 then arcs(c, v: true, tl: true, tr: true)
      when 0xF5E7 then arcs(c, v: true, bl: true, br: true)
      when 0xF5E8 then arcs(c, h: true, bl: true, tl: true)
      when 0xF5E9 then arcs(c, h: true, tr: true, br: true)
      when 0xF5EA then arcs(c, v: true, tl: true, br: true)
      when 0xF5EB then arcs(c, v: true, tr: true, bl: true)
      when 0xF5EC then arcs(c, h: true, tl: true, br: true)
      when 0xF5ED then arcs(c, h: true, tr: true, bl: true)
      when 0xF5EE then node(c, Arms::None, true)
      when 0xF5EF then node(c, Arms::None, false)
      else
        i = (cp - 0xF5F0).to_i32
        node(c, NODE_ARMS[i // 2], i.even?)
      end
    end

    # Middle lines (*v* vertical, *h* horizontal) and rounded corners.
    private def self.arcs(c : SpriteCanvas, v = false, h = false, tl = false, tr = false, bl = false,
                          br = false) : Nil
      c.vline_middle(c.light) if v
      c.hline_middle(c.light) if h
      Box.arc(c, true, true) if tl
      Box.arc(c, true, false) if tr
      Box.arc(c, false, true) if bl
      Box.arc(c, false, false) if br
    end

    # A middle line fading out towards *towards*.
    private def self.fading(c : SpriteCanvas, towards : Arms) : Nil
      t = c.light
      vertical = towards.up? || towards.down?
      len = vertical ? c.height : c.width
      start = Math.max(0, (vertical ? c.width : c.height) - t) // 2
      fade_end = towards.up? || towards.left?
      len.times do |i|
        k = fade_end ? i : len - i
        v = (255.0 * k / len).round.to_u8
        if vertical
          c.box(start, i, start + t, i + 1, v)
        else
          c.box(i, start, i + 1, start + t, v)
        end
      end
    end

    # A circle filling the cell (*filled* or an outline) with middle lines
    # from it to the edges of *arms*.
    private def self.node(c : SpriteCanvas, arms : Arms, filled : Bool) : Nil
      t = c.light
      w = c.width
      h = c.height
      h_top = Math.max(0, h - t) // 2
      h_bottom = h_top + t
      v_left = Math.max(0, w - t) // 2
      v_right = v_left + t
      cx = v_left + t / 2
      cy = h_top + t / 2
      r = {cx, cy, w - cx, h - cy}.min
      c.box(v_left, 0, v_right, (cy - r + t / 2).ceil.to_i32) if arms.up?
      c.box((cx + r - t / 2).floor.to_i32, h_top, w, h_bottom) if arms.right?
      c.box(v_left, (cy + r - t / 2).floor.to_i32, v_right, h) if arms.down?
      c.box(0, h_top, (cx - r + t / 2).ceil.to_i32, h_bottom) if arms.left?
      if filled
        c.fill_path(SpritePath.new.circle(cx, cy, r))
      else
        c.stroke(SpritePath.new.circle(cx, cy, r - t / 2), t)
      end
    end
  end
end
