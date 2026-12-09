require "./box"
require "./block"
require "./geometric"
require "./braille"
require "./powerline"
require "./branch"
require "./legacy"
require "./legacy_supplement"
require "./rounded"

module GfxUtil::Font
  # :nodoc:
  # The code points drawn as sprites instead of font glyphs, aligned to the
  # cells (after Ghostty's sprite font). Each range names the module whose
  # `draw(canvas, cp)` draws it; ranges must not overlap.
  module SpriteGlyphs
    RANGES = {
      {0x2500, 0x257F, Box},
      {0x2580, 0x259F, Block},
      {0x25E2, 0x25E5, Geometric},
      {0x25F8, 0x25FA, Geometric},
      {0x25FF, 0x25FF, Geometric},
      {0x2800, 0x28FF, Braille},
      {0xE0B0, 0xE0BF, Powerline},
      {0xE0D2, 0xE0D2, Powerline},
      {0xE0D4, 0xE0D4, Powerline},
      {0xF5D0, 0xF60D, Branch},
      {0x1CC1B, 0x1CC1E, LegacySupplement},
      {0x1CC21, 0x1CC3F, LegacySupplement},
      {0x1CD00, 0x1CDE5, LegacySupplement},
      {0x1CE00, 0x1CE01, LegacySupplement},
      {0x1CE0B, 0x1CE0C, LegacySupplement},
      {0x1CE16, 0x1CE19, LegacySupplement},
      {0x1CE51, 0x1CEAF, LegacySupplement},
      {0x1FB00, 0x1FBAF, Legacy},
      {0x1FBBD, 0x1FBBF, Legacy},
      {0x1FBCE, 0x1FBEF, Legacy},
      {0x100000, 0x10000B, Rounded},
    }

    {% for a, i in RANGES %}
      {% raise "sprite range #{a[0]}..#{a[1]} is reversed" if a[0] > a[1] %}
      {% for b, j in RANGES %}
        {% if i < j && a[0] <= b[1] && b[0] <= a[1] %}
          {% raise "sprite ranges #{a[0]}..#{a[1]} and #{b[0]}..#{b[1]} overlap" %}
        {% end %}
      {% end %}
    {% end %}

    # Whether a sprite draws *cp*.
    def self.covers?(cp : UInt32) : Bool
      return false if cp < 0x2500
      {% for r in RANGES %}
        return true if {{r[0]}} <= cp <= {{r[1]}}
      {% end %}
      false
    end

    def self.braille?(cp : UInt32) : Bool
      cp & ~0xff_u32 == 0x2800
    end

    # Draws *cp* into *canvas*; false when no sprite draws it.
    def self.draw(canvas : SpriteCanvas, cp : UInt32) : Bool
      {% for r in RANGES %}
        if {{r[0]}} <= cp <= {{r[1]}}
          {{r[2]}}.draw(canvas, cp)
          return true
        end
      {% end %}
      false
    end
  end
end
