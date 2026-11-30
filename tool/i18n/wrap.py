#!/usr/bin/env python3
"""Codemod : entoure de tr(...) les textes français des fichiers Dart de l'app.

Usage : python3 tool/i18n/wrap.py app/lib/ui/xxx.dart ...      (modifie les fichiers)
        python3 tool/i18n/wrap.py --list app/lib/...            (affiche les modèles à traduire)
"""
import re
import sys

from dartlex import string_tokens, template_of

SKIP_PREV = re.compile(r'(\bimport|\bexport|\bpart|\bcase|==|!=|\btr\(|RegExp\(|fontFamily:|Uri\.parse\(|\bKey\(|ValueKey\(|getString\(|setString\(|\[)\s*$')
WORDY = re.compile(r'[A-Za-zÀ-ÿ]')


# Données (clés envoyées au serveur ou comparées), jamais traduites dans le code.
DATA = {'Casablanca', 'Rabat', 'Marrakech', 'Fès', 'Tanger', 'Agadir', 'Meknès', 'Oujda', 'Kénitra', 'Tétouan',
        'El Jadida', 'Safi', 'Béni Mellal', 'Nador', 'Laâyoune', 'Dakhla', 'Errachidia', 'Ouarzazate', 'Anton'}


def is_text(tpl: str) -> bool:
    if tpl in DATA:
        return False
    t = tpl.replace('{}', '').strip()
    if not WORDY.search(t):
        return False
    if '://' in t or t.startswith('/') or t.startswith('www.') or t.startswith('#'):
        return False
    if re.fullmatch(r'[a-z0-9_.\-]+', t):  # identifiant, clé, unité courte
        return False
    if re.fullmatch(r'[A-Za-z0-9_\-]+/[A-Za-z0-9_.\-+]+', t):  # type MIME
        return False
    if t.startswith('Bearer '):
        return False
    if ' ' not in t:
        # Un seul mot : seulement un mot capitalisé (« Coach », « Espèces »), pas une clé (RUNNING, avgHr, from=…).
        if re.search(r'[0-9]', t) and re.search(r'[A-Za-z]', t) and not re.search(r'[À-ÿ]', t) and not re.fullmatch(r'[0-9]+[a-z]{1,3}', t):
            return False
        if re.fullmatch(r'[A-Z0-9_]+', t) or re.search(r'[a-z][A-Z]', t) or re.search(r'[=&?_]', t):
            return False
    return True


def groups(src):
    """Chaînes adjacentes ('a' 'b') regroupées."""
    toks = string_tokens(src)
    out = []
    for s, e in toks:
        if out and src[out[-1][1]:s].strip() == '':
            out[-1] = (out[-1][0], e)
        else:
            out.append((s, e))
    return out


def wanted(src, s, e):
    prev = src[max(0, s - 40):s]
    nxt = src[e:e + 3].lstrip()
    if SKIP_PREV.search(prev):
        return False
    before = prev.rstrip()[-1:] if prev.rstrip() else ''
    if nxt.startswith(':') and before in ('{', ',', ')'):
        return False  # clé de map
    if nxt.startswith(']'):
        return False
    if nxt.startswith('==') or nxt.startswith('!='):
        return False
    return True


def templates(src):
    res = []
    for s, e in groups(src):
        tpl = ''.join(template_of(src[a:b]) for a, b in sub_tokens(src, s, e))
        if is_text(tpl) and wanted(src, s, e):
            res.append((s, e, tpl))
    return res


def sub_tokens(src, s, e):
    return [(a, b) for a, b in string_tokens(src) if a >= s and b <= e]


def main():
    args = sys.argv[1:]
    listing = args and args[0] == '--list'
    if listing:
        args = args[1:]
    for path in args:
        src = open(path, encoding='utf-8').read()
        found = templates(src)
        if listing:
            for _, _, t in found:
                print(t.replace('\n', '\\n'))
            continue
        if not found:
            continue
        out = src
        for s, e, _ in reversed(found):
            out = out[:s] + 'tr(' + out[s:e] + ')' + out[e:]
        if "package:coach212/l10n/l10n.dart" not in out:
            m = list(re.finditer(r"^import [^\n]*;\n", out, re.M))
            pos = m[0].start() if m else 0
            out = out[:pos] + "import 'package:coach212/l10n/l10n.dart';\n" + out[pos:]
        open(path, 'w', encoding='utf-8').write(out)


if __name__ == '__main__':
    main()
