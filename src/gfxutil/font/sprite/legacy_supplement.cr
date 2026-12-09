require "./box"
require "./geometric"
require "./legacy"

module GfxUtil::Font::SpriteGlyphs
  # :nodoc:
  # Symbols for Legacy Computing Supplement: U+1CC1B–U+1CC1E,
  # U+1CC21–U+1CC3F, octants U+1CD00–U+1CDE5, U+1CE00–U+1CE01,
  # U+1CE0B–U+1CE0C, U+1CE16–U+1CE19 and U+1CE51–U+1CEAF.
  module LegacySupplement
    # Octants U+1CD00–U+1CDE5 by bit: 1 top left, 2 top right, then a row
    # of two per bit pair down to 128 bottom right.
    private OCTANTS = StaticArray[
      0x04_u8, 0x06_u8, 0x07_u8, 0x08_u8, 0x09_u8, 0x0b_u8, 0x0c_u8, 0x0d_u8, 0x0e_u8, 0x10_u8, 0x11_u8,
      0x12_u8, 0x13_u8, 0x15_u8, 0x16_u8, 0x17_u8, 0x18_u8, 0x19_u8, 0x1a_u8, 0x1b_u8, 0x1c_u8, 0x1d_u8,
      0x1e_u8, 0x1f_u8, 0x20_u8, 0x21_u8, 0x22_u8, 0x23_u8, 0x24_u8, 0x25_u8, 0x26_u8, 0x27_u8, 0x29_u8,
      0x2a_u8, 0x2b_u8, 0x2c_u8, 0x2d_u8, 0x2e_u8, 0x2f_u8, 0x30_u8, 0x31_u8, 0x32_u8, 0x33_u8, 0x34_u8,
      0x35_u8, 0x36_u8, 0x37_u8, 0x38_u8, 0x39_u8, 0x3a_u8, 0x3b_u8, 0x3c_u8, 0x3d_u8, 0x3e_u8, 0x41_u8,
      0x42_u8, 0x43_u8, 0x44_u8, 0x45_u8, 0x46_u8, 0x47_u8, 0x48_u8, 0x49_u8, 0x4a_u8, 0x4b_u8, 0x4c_u8,
      0x4d_u8, 0x4e_u8, 0x4f_u8, 0x51_u8, 0x52_u8, 0x53_u8, 0x54_u8, 0x56_u8, 0x57_u8, 0x58_u8, 0x59_u8,
      0x5b_u8, 0x5c_u8, 0x5d_u8, 0x5e_u8, 0x60_u8, 0x61_u8, 0x62_u8, 0x63_u8, 0x64_u8, 0x65_u8, 0x66_u8,
      0x67_u8, 0x68_u8, 0x69_u8, 0x6a_u8, 0x6b_u8, 0x6c_u8, 0x6d_u8, 0x6e_u8, 0x6f_u8, 0x70_u8, 0x71_u8,
      0x72_u8, 0x73_u8, 0x74_u8, 0x75_u8, 0x76_u8, 0x77_u8, 0x78_u8, 0x79_u8, 0x7a_u8, 0x7b_u8, 0x7c_u8,
      0x7d_u8, 0x7e_u8, 0x7f_u8, 0x81_u8, 0x82_u8, 0x83_u8, 0x84_u8, 0x85_u8, 0x86_u8, 0x87_u8, 0x88_u8,
      0x89_u8, 0x8a_u8, 0x8b_u8, 0x8c_u8, 0x8d_u8, 0x8e_u8, 0x8f_u8, 0x90_u8, 0x91_u8, 0x92_u8, 0x93_u8,
      0x94_u8, 0x95_u8, 0x96_u8, 0x97_u8, 0x98_u8, 0x99_u8, 0x9a_u8, 0x9b_u8, 0x9c_u8, 0x9d_u8, 0x9e_u8,
      0x9f_u8, 0xa1_u8, 0xa2_u8, 0xa3_u8, 0xa4_u8, 0xa6_u8, 0xa7_u8, 0xa8_u8, 0xa9_u8, 0xab_u8, 0xac_u8,
      0xad_u8, 0xae_u8, 0xb0_u8, 0xb1_u8, 0xb2_u8, 0xb3_u8, 0xb4_u8, 0xb5_u8, 0xb6_u8, 0xb7_u8, 0xb8_u8,
      0xb9_u8, 0xba_u8, 0xbb_u8, 0xbc_u8, 0xbd_u8, 0xbe_u8, 0xbf_u8, 0xc1_u8, 0xc2_u8, 0xc3_u8, 0xc4_u8,
      0xc5_u8, 0xc6_u8, 0xc7_u8, 0xc8_u8, 0xc9_u8, 0xca_u8, 0xcb_u8, 0xcc_u8, 0xcd_u8, 0xce_u8, 0xcf_u8,
      0xd0_u8, 0xd1_u8, 0xd2_u8, 0xd3_u8, 0xd4_u8, 0xd5_u8, 0xd6_u8, 0xd7_u8, 0xd8_u8, 0xd9_u8, 0xda_u8,
      0xdb_u8, 0xdc_u8, 0xdd_u8, 0xde_u8, 0xdf_u8, 0xe0_u8, 0xe1_u8, 0xe2_u8, 0xe3_u8, 0xe4_u8, 0xe5_u8,
      0xe6_u8, 0xe7_u8, 0xe8_u8, 0xe9_u8, 0xea_u8, 0xeb_u8, 0xec_u8, 0xed_u8, 0xee_u8, 0xef_u8, 0xf1_u8,
      0xf2_u8, 0xf3_u8, 0xf4_u8, 0xf6_u8, 0xf7_u8, 0xf8_u8, 0xf9_u8, 0xfb_u8, 0xfd_u8, 0xfe_u8,
    ]

    # Circle pieces U+1CC30–U+1CC3F: {x, y, w, h, corner} of a quarter
    # ellipse w by h cells, seen from cell {x, y} of the piece grid.
    private PIECES = {
      {0.0, 0.0, 2.0, 2.0, Geometric::Corner::TopLeft}, {1.0, 0.0, 2.0, 2.0, Geometric::Corner::TopLeft},
      {2.0, 0.0, 2.0, 2.0, Geometric::Corner::TopRight}, {3.0, 0.0, 2.0, 2.0, Geometric::Corner::TopRight},
      {0.0, 1.0, 2.0, 2.0, Geometric::Corner::TopLeft}, {0.0, 0.0, 1.0, 1.0, Geometric::Corner::TopLeft},
      {1.0, 0.0, 1.0, 1.0, Geometric::Corner::TopRight}, {3.0, 1.0, 2.0, 2.0, Geometric::Corner::TopRight},
      {0.0, 2.0, 2.0, 2.0, Geometric::Corner::BottomLeft}, {0.0, 1.0, 1.0, 1.0, Geometric::Corner::BottomLeft},
      {1.0, 1.0, 1.0, 1.0, Geometric::Corner::BottomRight}, {3.0, 2.0, 2.0, 2.0, Geometric::Corner::BottomRight},
      {0.0, 3.0, 2.0, 2.0, Geometric::Corner::BottomLeft}, {1.0, 3.0, 2.0, 2.0, Geometric::Corner::BottomLeft},
      {2.0, 3.0, 2.0, 2.0, Geometric::Corner::BottomRight}, {3.0, 3.0, 2.0, 2.0, Geometric::Corner::BottomRight},
    }

    # Sixteenths and strips U+1CE90–U+1CEAF as quarter indexes
    # {x0, x1, y0, y1}.
    private QUARTERS = {
      {0, 1, 0, 1}, {1, 2, 0, 1}, {2, 3, 0, 1}, {3, 4, 0, 1},
      {0, 1, 1, 2}, {1, 2, 1, 2}, {2, 3, 1, 2}, {3, 4, 1, 2},
      {0, 1, 2, 3}, {1, 2, 2, 3}, {2, 3, 2, 3}, {3, 4, 2, 3},
      {0, 1, 3, 4}, {1, 2, 3, 4}, {2, 3, 3, 4}, {3, 4, 3, 4},
      {2, 4, 3, 4}, {1, 4, 3, 4}, {0, 3, 3, 4}, {0, 2, 3, 4},
      {0, 1, 2, 4}, {0, 1, 1, 4}, {0, 1, 0, 3}, {0, 1, 0, 2},
      {0, 2, 0, 1}, {0, 3, 0, 1}, {1, 4, 0, 1}, {2, 4, 0, 1},
      {3, 4, 0, 2}, {3, 4, 0, 3}, {3, 4, 1, 4}, {3, 4, 2, 4},
    }

    def self.draw(c : SpriteCanvas, cp : UInt32) : Nil
      w = c.width
      h = c.height
      t = c.metrics.box_thickness
      case cp
      when 0x1CC1B
        Box.lines(c, Box::NONE, Box::LIGHT, Box::NONE, Box::LIGHT)
        c.box(w - t, 0, w, h // 2)
      when 0x1CC1C
        Box.lines(c, Box::NONE, Box::LIGHT, Box::NONE, Box::LIGHT)
        c.box(w - t, h // 2, w, h)
      when 0x1CC1D
        c.box(0, 0, w, t)
        c.box(0, 0, t, h // 2)
      when 0x1CC1E
        c.box(0, h - t, w, h)
        c.box(0, h // 2, t, h)
      when 0x1CC21..0x1CC2F then separated_quadrants(c, (cp - 0x1CC20).to_i32)
      when 0x1CC30..0x1CC3F
        x, y, pw, ph, corner = PIECES[cp - 0x1CC30]
        circle_piece(c, x, y, pw, ph, corner)
      when 0x1CD00..0x1CDE5 then octants(c, OCTANTS[cp - 0x1CD00])
      when 0x1CE00
        Legacy.circle(c, {0.0, 0.5}, false)
        Legacy.circle(c, {1.0, 0.5}, false)
      when 0x1CE01
        Legacy.circle(c, {0.5, 0.0}, false)
        Legacy.circle(c, {0.5, 1.0}, false)
      when 0x1CE0B
        circle_piece(c, 0.0, 0.0, 1.0, 0.5, :top_left)
        circle_piece(c, 0.0, 0.0, 1.0, 0.5, :bottom_left)
      when 0x1CE0C
        circle_piece(c, 1.0, 0.0, 1.0, 0.5, :top_right)
        circle_piece(c, 1.0, 0.0, 1.0, 0.5, :bottom_right)
      when 0x1CE16..0x1CE19
        Box.lines(c, Box::LIGHT, Box::NONE, Box::LIGHT, Box::NONE)
        x0 = cp <= 0x1CE17 ? w // 2 : 0
        x1 = cp <= 0x1CE17 ? w : w // 2
        y0 = cp.odd? ? h - t : 0
        c.box(x0, y0, x1, y0 + t)
      when 0x1CE51..0x1CE8F then separated_sextants(c, (cp - 0x1CE50).to_i32)
      when 0x1CE90..0x1CEAF
        x0, x1, y0, y1 = QUARTERS[cp - 0x1CE90]
        c.fill(x0 / 4, x1 / 4, y0 / 4, y1 / 4)
      end
    end

    private def self.octants(c : SpriteCanvas, bits : UInt8) : Nil
      8.times do |i|
        next if bits.bit(i) == 0
        x = (i % 2) / 2
        y = (i // 2) / 4
        c.fill(x, x + 0.5, y, y + 0.25)
      end
    end

    # Quadrants by *bits* (1 top left, 2 top right, 4 bottom left, 8 bottom
    # right) with gaps around and between them.
    private def self.separated_quadrants(c : SpriteCanvas, bits : Int32) : Nil
      gap = Math.max(1, c.width // 12)
      mid_x = gap * 2 + c.width % 2
      mid_y = gap * 2 + c.height % 2
      w = (c.width - gap * 2 - mid_x) // 2
      h = (c.height - gap * 2 - mid_y) // 2
      4.times do |i|
        next if bits & (1 << i) == 0
        x = gap + (i % 2) * (w + mid_x)
        y = gap + (i // 2) * (h + mid_y)
        c.box(x, y, x + w, y + h)
      end
    end

    # Sextants by *bits* (as `Legacy.sextants`) with gaps around and
    # between them.
    private def self.separated_sextants(c : SpriteCanvas, bits : Int32) : Nil
      gap = Math.max(1, c.width // 12)
      mid_x = gap * 2 + c.width % 2
      mid_y = gap * 2 + (c.height % 3) // 2
      w = (c.width - gap * 2 - mid_x) // 2
      h = (c.height - gap * 2 - mid_y * 2) // 3
      h_m = c.height - gap * 2 - mid_y * 2 - h * 2
      tops = {gap, gap + h + mid_y, gap + h + mid_y + h_m + mid_y}
      heights = {h, h_m, h}
      6.times do |i|
        next if bits & (1 << i) == 0
        x = gap + (i % 2) * (w + mid_x)
        y = tops[i // 2]
        c.box(x, y, x + w, y + heights[i // 2])
      end
    end

    # The *corner* quarter of an ellipse *pw* by *ph* cells, offset by
    # {*x*, *y*} cells, cut to the cell.
    private def self.circle_piece(c : SpriteCanvas, x : Float64, y : Float64, pw : Float64, ph : Float64,
                                  corner : Geometric::Corner) : Nil
      c.clip_to_cell
      wd = c.width * pw
      hd = c.height * ph
      xp = c.width * x
      yp = c.height * y
      k = (Math.sqrt(2) - 1) * 4 / 3
      cw = k * wd
      ch = k * hd
      t = c.metrics.box_thickness.to_f
      ht = t / 2
      path = SpritePath.new
      case corner
      in .top_left?
        path.move_to(wd - xp, ht - yp)
          .curve_to(wd - cw - xp, ht - yp, ht - xp, hd - ch - yp, ht - xp, hd - yp)
      in .top_right?
        path.move_to(wd - xp, ht - yp)
          .curve_to(wd + cw - xp, ht - yp, wd * 2 - ht - xp, hd - ch - yp, wd * 2 - ht - xp, hd - yp)
      in .bottom_left?
        path.move_to(ht - xp, hd - yp)
          .curve_to(ht - xp, hd + ch - yp, wd - cw - xp, hd * 2 - ht - yp, wd - xp, hd * 2 - ht - yp)
      in .bottom_right?
        path.move_to(wd * 2 - ht - xp, hd - yp)
          .curve_to(wd * 2 - ht - xp, hd + ch - yp, wd + cw - xp, hd * 2 - ht - yp, wd - xp, hd * 2 - ht - yp)
      end
      c.stroke(path, t)
    end
  end
end
