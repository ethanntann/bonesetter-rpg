"""Makes assets/fonts/Symbols.ttf: the dots and diamonds the game writes (hurts, shifts still to go), which none
of its other fonts have. A browser has no fonts of its own to borrow them from.

    python tools/make_symbols_font.py        (needs fontTools)
"""
import math, os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

EM, MIDDLE, WIDE = 1000, 350, 700
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'fonts', 'Symbols.ttf')


def circle(pen, r, way):
    n = 12                                            # (quadratic curves, a point on the circle each step)
    out = r / math.cos(math.pi / n)
    at = lambda k, d: (WIDE / 2 + d * math.cos(way * k * math.pi / n), MIDDLE + d * math.sin(way * k * math.pi / n))
    pen.moveTo(at(0, r))
    for i in range(n):
        pen.qCurveTo(at(2 * i + 1, out), at(2 * i + 2, r))
    pen.closePath()


def diamond(pen, r, way):
    pts = [(r, 0), (0, r), (-r, 0), (0, -r)]
    pts = pts if way > 0 else [pts[0]] + pts[:0:-1]
    pen.moveTo((WIDE / 2 + pts[0][0], MIDDLE + pts[0][1]))
    for x, y in pts[1:]:
        pen.lineTo((WIDE / 2 + x, MIDDLE + y))
    pen.closePath()


def glyph(*shapes):
    pen = TTGlyphPen(None)
    for f, r, way in shapes:
        f(pen, r, way)
    return pen.glyph()


glyphs = {
    '.notdef': glyph(), 'space': glyph(),
    'disc': glyph((circle, 290, -1)), 'ring': glyph((circle, 290, -1), (circle, 215, 1)),
    'gem': glyph((diamond, 340, -1)), 'hollow': glyph((diamond, 340, -1), (diamond, 235, 1)),
}
fb = FontBuilder(EM, isTTF=True)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap({0x20: 'space', 0x25CF: 'disc', 0x25CB: 'ring', 0x25C6: 'gem', 0x25C7: 'hollow'})
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics({g: (WIDE if g not in ('space',) else 300, 0) for g in glyphs})
fb.setupHorizontalHeader(ascent=900, descent=-250)
fb.setupNameTable({'familyName': 'Bonesetter Symbols', 'styleName': 'Regular'})
fb.setupOS2(sTypoAscender=900, sTypoDescender=-250, usWinAscent=900, usWinDescent=250)
fb.setupPost()
fb.save(OUT)
