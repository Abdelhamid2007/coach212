"""Mini-lexer Dart : repère les chaînes de premier niveau (hors interpolations) et leur modèle."""
import re

IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')


def _scan_string(src, i):
    """i pointe sur le préfixe r ou le guillemet. Renvoie la fin (exclue)."""
    raw = False
    if src[i] in 'rR':
        raw = True
        i += 1
    q = src[i]
    triple = src[i:i + 3] == q * 3
    term = q * 3 if triple else q
    i += len(term)
    n = len(src)
    while i < n:
        if src.startswith(term, i):
            return i + len(term)
        c = src[i]
        if c == '\\' and not raw:
            i += 2
            continue
        if c == '$' and not raw:
            if i + 1 < n and src[i + 1] == '{':
                i = _scan_code(src, i + 2, None, inside=True)
                continue
            i += 1
            continue
        if c == '\n' and not triple:
            return i
        i += 1
    return i


def _scan_code(src, i, out, inside=False):
    depth = 0
    n = len(src)
    while i < n:
        c = src[i]
        if src.startswith('//', i):
            j = src.find('\n', i)
            i = n if j < 0 else j
            continue
        if src.startswith('/*', i):
            j = src.find('*/', i + 2)
            i = n if j < 0 else j + 2
            continue
        if c in '\'"' or (c in 'rR' and i + 1 < n and src[i + 1] in '\'"' and not (i > 0 and (src[i - 1].isalnum() or src[i - 1] == '_'))):
            e = _scan_string(src, i)
            if out is not None:
                out.append((i, e))
            i = e
            continue
        if inside:
            if c == '{':
                depth += 1
            elif c == '}':
                if depth == 0:
                    return i + 1
                depth -= 1
        i += 1
    return i


def string_tokens(src, **_):
    out = []
    _scan_code(src, 0, out)
    return out


ESC = {'n': '\n', 't': '\t', "'": "'", '"': '"', '\\': '\\', '$': '$', 'r': '\r'}


def template_of(tok):
    """Contenu de la chaîne avec {} à la place de chaque valeur."""
    i = 0
    raw = False
    if tok[0] in 'rR':
        raw = True
        i = 1
    q = tok[i]
    term = q * 3 if tok[i:i + 3] == q * 3 else q
    body_start = i + len(term)
    body_end = len(tok) - len(term) if tok.endswith(term) and len(tok) >= body_start + len(term) else len(tok)
    s = tok[body_start:body_end]
    if raw:
        return s
    res = []
    j = 0
    n = len(s)
    while j < n:
        c = s[j]
        if c == '\\' and j + 1 < n:
            res.append(ESC.get(s[j + 1], s[j + 1]))
            j += 2
            continue
        if c == '$' and j + 1 < n and s[j + 1] == '{':
            j = _scan_code(s, j + 2, None, inside=True)
            res.append('{}')
            continue
        if c == '$':
            m = IDENT.match(s, j + 1)
            if m:
                res.append('{}')
                j = m.end()
                continue
        res.append(c)
        j += 1
    return ''.join(res)
