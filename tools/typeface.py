"""Build the bundled pixel typeface with fontTools. Each hex pair encodes one row."""
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
rows = """
0e11131519110e 040c040404040e 0e11010204081f 1e01010e01011e 02060a121f0202
1f10101e01011e 0e10101e11110e 1f010204080808 0e11110e11110e 0e11110f01010e
0e11111f111111 1e11111e11111e 0f10101010100f 1e11111111111e 1f10101e10101f
1f10101e101010 0f10101711110f 1111111f111111 0e04040404040e 0702020212120c
11121418141211 1010101010101f 111b1515111111 11191513111111 0e11111111110e
1e11111e101010 0e11111115120d 1e11111e141211 0f10100e01011e 1f040404040404
1111111111110e 11111111110a04 11111115151b11 11110a040a1111 11110a04040404
1f01020408101f 00010000000100 00000000000001 00000000000000 0000001f000000
""".split()
chars='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ:. -'
fb=FontBuilder(1000,isTTF=True)
names={ord(c):'uni%04X'%ord(c) for c in chars}
glyphs={'.notdef':TTGlyphPen(None).glyph()}
metrics={'.notdef':(600,0)}
for c,code in zip(chars,rows,strict=True):
    pen=TTGlyphPen(None)
    for j,row in enumerate(bytes.fromhex(code)):
        for i in range(5):
            if row & (1<<i):
                x,y=100*((0 if c in ':.' else 4)-i),100*(6-j)
                pen.moveTo((x,y));pen.lineTo((x,y+100));pen.lineTo((x+100,y+100));pen.lineTo((x+100,y));pen.closePath()
    key=names[ord(c)]
    glyphs[key]=pen.glyph()
    metrics[key]=(200 if c in ':.' else 400 if c==' ' else 600,100 if c=='I' else 0)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap(names)
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics(metrics)
fb.setupHorizontalHeader(ascent=800,descent=-200)
fb.setupNameTable(dict(familyName='Legion Pixel',styleName='Regular',fullName='Legion Pixel Regular',psName='LegionPixel-Regular'))
fb.setupOS2(sTypoAscender=800,sTypoDescender=-200,usWinAscent=800,usWinDescent=200)
fb.setupPost()
fb.save('assets/LegionPixel.ttf')
