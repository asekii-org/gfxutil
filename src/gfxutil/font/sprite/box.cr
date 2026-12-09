require "./canvas"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Box Drawing, U+2500–U+257F.
  module Box
    NONE   = 0
    LIGHT  = 1
    HEAVY  = 2
    DOUBLE = 3

    # Arms by code point: up | right << 2 | down << 4 | left << 6; 0 for
    # dashes, arcs and diagonals.
    private LINES = StaticArray[
      0x44_u8, 0x88_u8, 0x11_u8, 0x22_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x14_u8, 0x18_u8, 0x24_u8, 0x28_u8,
      0x50_u8, 0x90_u8, 0x60_u8, 0xa0_u8, 0x05_u8, 0x09_u8, 0x06_u8, 0x0a_u8, 0x41_u8, 0x81_u8, 0x42_u8, 0x82_u8, 0x15_u8, 0x19_u8, 0x16_u8, 0x25_u8,
      0x26_u8, 0x1a_u8, 0x29_u8, 0x2a_u8, 0x51_u8, 0x91_u8, 0x52_u8, 0x61_u8, 0x62_u8, 0x92_u8, 0xa1_u8, 0xa2_u8, 0x54_u8, 0x94_u8, 0x58_u8, 0x98_u8,
      0x64_u8, 0xa4_u8, 0x68_u8, 0xa8_u8, 0x45_u8, 0x85_u8, 0x49_u8, 0x89_u8, 0x46_u8, 0x86_u8, 0x4a_u8, 0x8a_u8, 0x55_u8, 0x95_u8, 0x59_u8, 0x99_u8,
      0x56_u8, 0x65_u8, 0x66_u8, 0x96_u8, 0x5a_u8, 0xa5_u8, 0x69_u8, 0x9a_u8, 0xa9_u8, 0xa6_u8, 0x6a_u8, 0xaa_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8,
      0xcc_u8, 0x33_u8, 0x1c_u8, 0x34_u8, 0x3c_u8, 0xd0_u8, 0x70_u8, 0xf0_u8, 0x0d_u8, 0x07_u8, 0x0f_u8, 0xc1_u8, 0x43_u8, 0xc3_u8, 0x1d_u8, 0x37_u8,
      0x3f_u8, 0xd1_u8, 0x73_u8, 0xf3_u8, 0xdc_u8, 0x74_u8, 0xfc_u8, 0xcd_u8, 0x47_u8, 0xcf_u8, 0xdd_u8, 0x77_u8, 0xff_u8, 0x00_u8, 0x00_u8, 0x00_u8,
      0x00_u8, 0x00_u8, 0x00_u8, 0x00_u8, 0x40_u8, 0x01_u8, 0x04_u8, 0x10_u8, 0x80_u8, 0x02_u8, 0x08_u8, 0x20_u8, 0x48_u8, 0x21_u8, 0x84_u8, 0x12_u8,
    ]

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      v = LINES[cp - 0x2500].to_i32
      return lines(c, v & 3, (v >> 2) & 3, (v >> 4) & 3, v >> 6) if v != 0
      gap = Math.max(4, c.light)
      case cp
      when 0x2504 then dash_h(c, 3, c.light, gap)
      when 0x2505 then dash_h(c, 3, c.heavy, gap)
      when 0x2506 then dash_v(c, 3, c.light, gap)
      when 0x2507 then dash_v(c, 3, c.heavy, gap)
      when 0x2508 then dash_h(c, 4, c.light, gap)
      when 0x2509 then dash_h(c, 4, c.heavy, gap)
      when 0x250A then dash_v(c, 4, c.light, gap)
      when 0x250B then dash_v(c, 4, c.heavy, gap)
      when 0x254C then dash_h(c, 2, c.light, c.light)
      when 0x254D then dash_h(c, 2, c.heavy, c.heavy)
      when 0x254E then dash_v(c, 2, c.light, c.heavy)
      when 0x254F then dash_v(c, 2, c.heavy, c.heavy)
      when 0x256D then arc(c, false, false)
      when 0x256E then arc(c, false, true)
      when 0x256F then arc(c, true, true)
      when 0x2570 then arc(c, true, false)
      when 0x2571 then diagonal(c, true)
      when 0x2572 then diagonal(c, false)
      when 0x2573
        diagonal(c, true)
        diagonal(c, false)
      end
    end

    # Lines from the middle to the edges in styles *up*, *right*, *down* and
    # *left* (`NONE`, `LIGHT`, `HEAVY` or `DOUBLE`), joined where they meet.
    def self.lines(c : SpriteCanvas, up : Int32, right : Int32, down : Int32, left : Int32) : Nil
      w = c.width
      h = c.height
      light = c.light
      heavy = c.heavy
      h_light_top = Math.max(0, h - light) // 2
      h_light_bottom = h_light_top + light
      h_heavy_top = Math.max(0, h - heavy) // 2
      h_heavy_bottom = h_heavy_top + heavy
      h_double_top = Math.max(0, h_light_top - light)
      h_double_bottom = h_light_bottom + light
      v_light_left = Math.max(0, w - light) // 2
      v_light_right = v_light_left + light
      v_heavy_left = Math.max(0, w - heavy) // 2
      v_heavy_right = v_heavy_left + heavy
      v_double_left = Math.max(0, v_light_left - light)
      v_double_right = v_light_right + light

      up_bottom = if left == HEAVY || right == HEAVY
                    h_heavy_bottom
                  elsif left != right || down == up
                    left == DOUBLE || right == DOUBLE ? h_double_bottom : h_light_bottom
                  elsif left == NONE && right == NONE
                    h_light_bottom
                  else
                    h_light_top
                  end
      down_top = if left == HEAVY || right == HEAVY
                   h_heavy_top
                 elsif left != right || up == down
                   left == DOUBLE || right == DOUBLE ? h_double_top : h_light_top
                 elsif left == NONE && right == NONE
                   h_light_top
                 else
                   h_light_bottom
                 end
      left_right = if up == HEAVY || down == HEAVY
                     v_heavy_right
                   elsif up != down || left == right
                     up == DOUBLE || down == DOUBLE ? v_double_right : v_light_right
                   elsif up == NONE && down == NONE
                     v_light_right
                   else
                     v_light_left
                   end
      right_left = if up == HEAVY || down == HEAVY
                     v_heavy_left
                   elsif up != down || right == left
                     up == DOUBLE || down == DOUBLE ? v_double_left : v_light_left
                   elsif up == NONE && down == NONE
                     v_light_left
                   else
                     v_light_right
                   end

      case up
      when LIGHT then c.box(v_light_left, 0, v_light_right, up_bottom)
      when HEAVY then c.box(v_heavy_left, 0, v_heavy_right, up_bottom)
      when DOUBLE
        c.box(v_double_left, 0, v_light_left, left == DOUBLE ? h_light_top : up_bottom)
        c.box(v_light_right, 0, v_double_right, right == DOUBLE ? h_light_top : up_bottom)
      end
      case right
      when LIGHT then c.box(right_left, h_light_top, w, h_light_bottom)
      when HEAVY then c.box(right_left, h_heavy_top, w, h_heavy_bottom)
      when DOUBLE
        c.box(up == DOUBLE ? v_light_right : right_left, h_double_top, w, h_light_top)
        c.box(down == DOUBLE ? v_light_right : right_left, h_light_bottom, w, h_double_bottom)
      end
      case down
      when LIGHT then c.box(v_light_left, down_top, v_light_right, h)
      when HEAVY then c.box(v_heavy_left, down_top, v_heavy_right, h)
      when DOUBLE
        c.box(v_double_left, left == DOUBLE ? h_light_bottom : down_top, v_light_left, h)
        c.box(v_light_right, right == DOUBLE ? h_light_bottom : down_top, v_double_right, h)
      end
      case left
      when LIGHT then c.box(0, h_light_top, left_right, h_light_bottom)
      when HEAVY then c.box(0, h_heavy_top, left_right, h_heavy_bottom)
      when DOUBLE
        c.box(0, h_double_top, up == DOUBLE ? v_light_left : left_right, h_light_top)
        c.box(0, h_light_bottom, down == DOUBLE ? v_light_left : left_right, h_double_bottom)
      end
    end

    # *count* dashes *thick* high with gaps of up to *gap*, half a gap at
    # each end.
    private def self.dash_h(c : SpriteCanvas, count : Int32, thick : Int32, gap : Int32) : Nil
      w = c.width
      return c.hline_middle(c.light) if w < 2 * count
      gap_w = Math.min(gap, w // (2 * count))
      total = w - count * gap_w
      dash = total // count
      extra = total % count
      y = Math.max(0, c.height - thick) // 2
      x = gap_w // 2
      count.times do
        x1 = x + dash
        if extra > 0
          extra -= 1
          x1 += 1
        end
        c.box(x, y, x1, y + thick)
        x = x1 + gap_w
      end
    end

    # *count* dashes *thick* wide with gaps of up to *gap* below each.
    private def self.dash_v(c : SpriteCanvas, count : Int32, thick : Int32, gap : Int32) : Nil
      h = c.height
      return c.vline_middle(c.light) if h < 2 * count
      gap_h = Math.min(gap, h // (2 * count))
      total = h - count * gap_h
      dash = total // count
      extra = total % count
      x = Math.max(0, c.width - thick) // 2
      y = 0
      count.times do
        y1 = y + dash
        if extra > 0
          extra -= 1
          y1 += 1
        end
        c.box(x, y, x + thick, y1)
        y = y1 + gap_h
      end
    end

    # A rounded corner joining the edge above (*top*) or below with the one
    # left (*left*) or right.
    def self.arc(c : SpriteCanvas, top : Bool, left : Bool) : Nil
      t = c.light
      w = c.width.to_f
      h = c.height.to_f
      cx = (Math.max(0, c.width - t) // 2) + t / 2
      cy = (Math.max(0, c.height - t) // 2) + t / 2
      r = Math.min(w, h) / 2
      s = 0.25
      sy = top ? -1 : 1
      sx = left ? -1 : 1
      path = SpritePath.new
        .move_to(cx, top ? 0 : h)
        .line_to(cx, cy + sy * r)
        .curve_to(cx, cy + sy * s * r, cx + sx * s * r, cy, cx + sx * r, cy)
        .line_to(left ? 0 : w, cy)
      c.stroke(path, t)
    end

    # The diagonal from the upper right to the lower left (*rising*) or
    # from the upper left to the lower right, overshooting the corners so
    # neighbors join.
    def self.diagonal(c : SpriteCanvas, rising : Bool) : Nil
      w = c.width.to_f
      h = c.height.to_f
      sx = Math.min(1.0, w / h)
      sy = Math.min(1.0, h / w)
      if rising
        c.line(w + 0.5 * sx, -0.5 * sy, -0.5 * sx, h + 0.5 * sy, c.light)
      else
        c.line(-0.5 * sx, -0.5 * sy, w + 0.5 * sx, h + 0.5 * sy, c.light)
      end
    end
  end
end
