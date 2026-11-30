#!/usr/bin/env python3
"""Après wrap.py : enlève les `const` qui englobent un tr(...), ou retire le tr(...) quand il est
dans une déclaration constante (liste de données, valeur par défaut). Affiche ces derniers cas.

Usage (depuis app/) : python3 ../tool/i18n/fixconst.py   (relance dart analyze jusqu'à 0 erreur const)
"""
import collections
import re
import subprocess

from dartlex import string_tokens

CONST_CODES = {
    'CONST_EVAL_METHOD_INVOCATION', 'CONST_WITH_NON_CONSTANT_ARGUMENT', 'INVALID_CONSTANT',
    'CONST_INITIALIZED_WITH_NON_CONSTANT_VALUE', 'NON_CONSTANT_DEFAULT_VALUE', 'NON_CONSTANT_LIST_ELEMENT',
    'NON_CONSTANT_MAP_VALUE', 'NON_CONSTANT_MAP_KEY', 'NON_CONSTANT_SET_ELEMENT', 'CONST_CONSTRUCTOR_PARAM_TYPE_MISMATCH',
    'CONST_EVAL_TYPE_BOOL_NUM_STRING', 'NON_CONSTANT_CASE_EXPRESSION', 'CONST_FIELD_INITIALIZER_NOT_ASSIGNABLE',
    'CONST_CONSTRUCTOR_WITH_FIELD_INITIALIZED_BY_NON_CONST', 'NON_CONSTANT_ANNOTATION_CONSTRUCTOR_ARGUMENT',
}
CONST_BEFORE = re.compile(r'\bconst\s*(?:[A-Za-z_][\w.]*\s*)?(?:<[^()\[\]{};]*>)?\s*$')


def masked(src):
    chars = list(src)
    for s, e in string_tokens(src):
        for i in range(s, e):
            if chars[i] != '\n':
                chars[i] = ' '
    out = ''.join(chars)
    out = re.sub(r'//[^\n]*', lambda m: ' ' * len(m.group()), out)
    out = re.sub(r'/\*.*?\*/', lambda m: re.sub(r'[^\n]', ' ', m.group()), out, flags=re.S)
    return out


def pairs(m):
    st, res = [], []
    for i, c in enumerate(m):
        if c in '([{':
            st.append(i)
        elif c in ')]}' and st:
            res.append((st.pop(), i))
    return res


def offset(src, line, col):
    lines = src.split('\n')
    return sum(len(l) + 1 for l in lines[:line - 1]) + col - 1


def tr_call_at(src, m, p):
    """Position de `tr(` qui contient ou commence en p (dans le code masqué)."""
    for (o, c) in sorted(pairs(m), key=lambda x: x[1] - x[0]):
        if o - 2 >= 0 and src[o - 2:o] == 'tr' and (o - 3 < 0 or not (src[o - 3].isalnum() or src[o - 3] in '_.')) and o - 2 <= p <= c:
            return o - 2, c
    return None


def run():
    r = subprocess.run(['dart', 'analyze', '--format=machine', 'lib'], capture_output=True, text=True)
    out = r.stderr + r.stdout
    errs = collections.defaultdict(list)
    for line in out.splitlines():
        f = line.split('|')
        if len(f) < 8 or f[0] != 'ERROR' or f[2] not in CONST_CODES:
            continue
        errs[f[3]].append((int(f[4]), int(f[5])))
    return errs


def fix_file(path, locs, manual):
    src = open(path, encoding='utf-8').read()
    m = masked(src)
    ps = pairs(m)
    remove_const, unwrap = set(), set()
    for line, col in locs:
        p = offset(src, line, col)
        found = False
        for o, c in sorted([x for x in ps if x[0] < p <= x[1]], key=lambda x: x[1] - x[0]):
            mm = CONST_BEFORE.search(m[:o])
            if mm and m[o] in '([{':
                remove_const.add(mm.start())
                found = True
                break
        if not found:
            call = tr_call_at(src, m, p)
            if call:
                unwrap.add(call)
                manual.append(f'{path}:{line}: {src[call[0]:call[1]+1][:90]}')
    edits = [(s, s + len('const'), '') for s in remove_const]
    for s, e in unwrap:
        edits.append((s, s + 3, ''))
        edits.append((e, e + 1, ''))
    for s, e, r in sorted(edits, reverse=True):
        # enlève aussi l'espace après « const »
        if src[s:e] == 'const' and src[e:e + 1] == ' ':
            e += 1
        src = src[:s] + r + src[e:]
    open(path, 'w', encoding='utf-8').write(src)
    return bool(edits)


def main():
    manual = []
    for it in range(30):
        errs = run()
        if not errs:
            break
        changed = False
        for path, locs in errs.items():
            changed |= fix_file(path, locs, manual)
        print(f'passe {it}: {sum(len(v) for v in errs.values())} erreurs')
        if not changed:
            for p, l in errs.items():
                print('NON CORRIGÉ', p, l)
            break
    print('\n'.join(manual))


if __name__ == '__main__':
    main()
