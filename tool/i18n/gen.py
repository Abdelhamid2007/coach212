#!/usr/bin/env python3
"""Génère app/lib/l10n/ar.dart et en.dart depuis tool/i18n/strings/*.jsonl.

Chaque ligne : {"fr": "texte français (avec {} pour chaque valeur)", "ar": "...", "en": "..."}.
Dans ar / en, {0}, {1}… reprennent les valeurs dans l'ordre du texte français.
Usage (depuis la racine) : python3 tool/i18n/gen.py
"""
import glob
import json
import re
import sys

rows = {}
errors = []
for f in sorted(glob.glob('tool/i18n/strings/*.jsonl')):
    for n, line in enumerate(open(f, encoding='utf-8'), 1):
        if not line.strip():
            continue
        try:
            r = json.loads(line)
        except json.JSONDecodeError as e:
            errors.append(f'{f}:{n}: JSON invalide ({e})')
            continue
        k = r['fr']
        slots = k.count('{}')
        for lang in ('ar', 'en'):
            v = r.get(lang)
            if not v:
                continue
            for i in re.findall(r'\{(\d+)\}', v):
                if int(i) >= slots:
                    errors.append(f'{f}:{n}: {lang} utilise {{{i}}} mais le français n\'a que {slots} valeur(s) : {k}')
            if '{}' in v:
                errors.append(f'{f}:{n}: {lang} contient {{}} (utiliser {{0}}, {{1}}…) : {k}')
        rows[k] = {**rows.get(k, {}), **{l: r[l] for l in ('ar', 'en') if r.get(l)}}

if errors:
    print('\n'.join(errors))
    sys.exit(1)


def dart(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n') + "'"


for lang, name, label in (('ar', 'arStrings', 'arabe'), ('en', 'enStrings', 'anglais')):
    lines = [f'// Traductions en {label}, rangées par texte français (voir l10n.dart).',
             '// Fichier généré par tool/i18n/gen.py depuis tool/i18n/strings/*.jsonl : ne pas modifier à la main.',
             f'const {name} = <String, String>{{']
    for k in sorted(rows):
        if lang in rows[k]:
            lines.append(f'  {dart(k)}: {dart(rows[k][lang])},')
    lines.append('};\n')
    open(f'app/lib/l10n/{lang}.dart', 'w', encoding='utf-8').write('\n'.join(lines))
print(f'{len(rows)} textes')
