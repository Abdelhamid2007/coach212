# Vectorise un texte en police Anton (chemins SVG) : python3 tool/brand/vectorize.py "COACH" 100 0 80
import sys
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

def vectorize(text, size, x, y, anchor='start'):
    f = TTFont(Path(__file__).parent / 'fonts' / 'Anton.ttf')
    gs, cmap = f.getGlyphSet(), f.getBestCmap()
    s = size / f['head'].unitsPerEm
    names = [cmap[ord(c)] for c in text]
    width = sum(f['hmtx'][n][0] for n in names) * s
    if anchor == 'middle': x -= width / 2
    pen = SVGPathPen(gs, ntos=lambda v: ('%.2f' % v).rstrip('0').rstrip('.'))
    for n in names:
        n_pen = TransformPen(pen, (s, 0, 0, -s, x, y)); gs[n].draw(n_pen); x += f['hmtx'][n][0] * s
    return pen.getCommands(), width

if __name__ == '__main__':
    d, w = vectorize(sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), *(sys.argv[5:6]))
    print(d); print(w, file=sys.stderr)
