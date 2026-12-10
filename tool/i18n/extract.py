#!/usr/bin/env python3
"""Liste les textes français à traduire : modèles des tr(...) et textes des données (aliments, plats,
exercices, libellés). Usage (depuis la racine) : python3 tool/i18n/extract.py [--missing ar|en] > liste.txt"""
import glob
import json
import re
import sys

sys.path.insert(0, 'tool/i18n')
from dartlex import string_tokens, template_of  # noqa: E402
from wrap import groups, is_text  # noqa: E402

DATA_FILES = ['core/foods.dart', 'core/dishes.dart', 'core/training.dart', 'core/models.dart', 'core/templates.dart',
              'core/wellbeing.dart', 'core/weekly_review.dart', 'core/food_alternatives.dart', 'core/scan.dart',
              'core/challenges.dart', 'core/recipes.dart', 'core/share_progress.dart', 'core/cycle.dart', 'core/ai_coach.dart', 'core/risk.dart', 'services/health_sync_types.dart', 'ui/guides.dart', 'core/mind.dart', 'core/lifestyle.dart']


def texts():
    out = {}
    for path in sorted(glob.glob('app/lib/**/*.dart', recursive=True)):
        if '/l10n/' in path or path.endswith('exercise_shorts.dart'):
            continue
        rel = path[len('app/lib/'):]
        src = open(path, encoding='utf-8').read()
        toks = string_tokens(src)
        for s, e in groups(src):
            tok = src[s:e]
            tpl = ''.join(template_of(src[a:b]) for a, b in toks if a >= s and b <= e)
            wrapped = src[max(0, s - 3):s] == 'tr('
            if wrapped or (rel in DATA_FILES and is_text(tpl) and not re.search(r"\[\s*$", src[max(0, s - 5):s])):
                out.setdefault(tpl, (rel, tok, set()))[2].add(rel)
    return out


if __name__ == '__main__':
    t = texts()
    if len(sys.argv) > 2 and sys.argv[1] == '--missing':
        lang = sys.argv[2]
        done = set()
        for f in glob.glob('tool/i18n/strings/*.jsonl'):
            for line in open(f, encoding='utf-8'):
                if line.strip():
                    row = json.loads(line)
                    if row.get(lang):
                        done.add(row['fr'])
        t = {k: v for k, v in t.items() if k not in done}
    files = [a for a in sys.argv[1:] if a.endswith('.dart')]
    for k, (rel, tok, where) in sorted(t.items(), key=lambda x: (x[1][0], x[0])):
        if files and not (where & set(files)):
            continue
        ctx = f'   <- {tok[:160]}' if '{}' in k and '--ctx' in sys.argv else ''
        print(f'{rel}\t{json.dumps(k, ensure_ascii=False)}{ctx}')
