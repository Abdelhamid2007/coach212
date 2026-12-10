"""Allège les images des aliments (app/assets/foods) : palette de 128 couleurs, fond vraiment transparent.
Usage (depuis la racine, après node tool/foods/render.mjs) : python3 tool/foods/compress.py
"""
import glob
from PIL import Image

for f in glob.glob('app/assets/foods/*.png'):
    im = Image.open(f).convert('RGBA')
    # Ombre très légère (alpha < 12) : retirée, sinon un carré grisé apparaît après la palette.
    a = im.getchannel('A').point(lambda v: 0 if v < 12 else v)
    im.putalpha(a)
    q = im.quantize(colors=128, method=Image.Quantize.FASTOCTREE).convert('RGBA')
    # La palette arrondit l'alpha : les pixels du fond redeviennent totalement transparents.
    q.putalpha(q.getchannel('A').point(lambda v: 0 if v < 12 else v))
    q.save(f, optimize=True)
