require "./collection"
require "./sprite/canvas"
require "./sprite/glyphs"

module GfxUtil::Font
  # :nodoc:
  enum Sprite : UInt32
    Underline
    DoubleUnderline
    CurlyUnderline
    DottedUnderline
    DashedUnderline
    Strike
    Overline
    CursorHollow
    CursorBar
    CursorUnderline
  end
end
