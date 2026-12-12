"""Fait correspondre les exercices de Coach212 aux fiches de la bibliothèque Brick.

Usage autorisé par l'équipe Brick (mail du 1er décembre 2026). Lit la page publique de la
bibliothèque, choisit la fiche de chaque exercice et écrit brick_report.json ; fetch_brick.py
télécharge ensuite uniquement ces animations-là.
"""
import difflib, html, json, os, re, sys, urllib.request

SITE = 'https://brickgym.app'
HERE = os.path.dirname(os.path.abspath(__file__))

# id Coach212 -> noms anglais possibles, du plus précis au plus large.
WANTED = {
    'pompes': ['Push-up', 'Push Up'],
    'pompes_inclinees': ['Incline Push-up', 'Incline Push Up'],
    'dc_barre': ['Barbell Bench Press'],
    'dc_halteres': ['Dumbbell Bench Press'],
    'di_halteres': ['Dumbbell Incline Bench Press'],
    'ecarte_poulie': ['Cable Crossover', 'Cable Fly', 'Cable Chest Fly'],
    'tractions': ['Pull-up', 'Pull Up'],
    'tirage_vertical': ['Lat Pulldown', 'Cable Lat Pulldown', 'Wide Grip Lat Pulldown'],
    'rowing_halteres': ['Dumbbell Single-arm Row'],
    'rowing_barre': ['Barbell Bent Over Row', 'Bent Over Barbell Row', 'Barbell Row'],
    'tirage_elastique': ['Band Bent-over Row'],
    'superman': ['Superman'],
    'bird_dog': ['Bird Dog'],
    'rowing_serviette': ['Inverted Row'],
    'dm_halteres': ['Dumbbell Shoulder Press', 'Seated Dumbbell Shoulder Press', 'Dumbbell Overhead Press'],
    'elevations_lat': ['Dumbbell Lateral Raise', 'Lateral Raise'],
    'pike_pushup': ['Pike Push-up', 'Pike Push Up'],
    'face_pull': ['Face Pull', 'Cable Face Pull'],
    'elevations_lat_poulie': ['Cable Lateral Raise'],
    'oiseau': ['Dumbbell Rear Delt Fly', 'Bent Over Reverse Fly', 'Dumbbell Reverse Fly', 'Rear Delt Fly'],
    'curl_halteres': ['Dumbbell Curl', 'Dumbbell Bicep Curl'],
    'curl_elastique': ['Band Curl', 'Resistance Band Curl', 'Band Bicep Curl'],
    'curl_barre': ['Barbell Biceps Curl'],
    # Pas de curl à la serviette chez Brick : élastique sous le pied, même geste.
    'curl_serviette': ['Towel Curl', 'Band Biceps Curl'],
    'dips_banc': ['Bench Dip', 'Bench Dips'],
    'extension_triceps': ['Cable Triceps Pushdown', 'Triceps Pushdown', 'Cable Pushdown'],
    'pompes_serrees': ['Close Grip Push-up', 'Diamond Push-up'],
    'squat': ['Bodyweight Squat', 'Air Squat'],
    'squat_barre': ['Barbell Squat', 'Barbell Back Squat'],
    'goblet_squat': ['Goblet Squat', 'Dumbbell Goblet Squat'],
    'presse': ['Leg Press'],
    'fentes': ['Alternating Lunge', 'Lunge', 'Bodyweight Lunge'],
    'bulgare': ['Dumbbell Bulgarian Split Squat'],
    'sdt_roumain': ['Romanian Deadlift', 'Barbell Romanian Deadlift'],
    'leg_curl': ['Machine Lying Leg Curl'],
    'leg_curl_glisse': ['Hamstring Slide'],
    'sdt_une_jambe': ['Single Leg Romanian Deadlift', 'Dumbbell Single Leg Romanian Deadlift'],
    'pont_fessier': ['Glute Bridge'],
    'pont_fessier_unilateral': ['Single Leg Glute Bridge'],
    'hip_thrust': ['Barbell Hip Thrust', 'Hip Thrust'],
    'kb_swing': ['Kettlebell Swing'],
    'mollets': ['Standing Calf Raise', 'Calf Raise'],
    'mollets_unilateral': ['Single Leg Calf Raise'],
    'gainage': ['Plank', 'Front Plank'],
    'crunch': ['Crunch'],
    'releve_jambes': ['Lying Leg Raise', 'Leg Raise'],
    'dead_bug': ['Dead Bug'],
    'marche_rapide': ['Walking', 'Treadmill Walk', 'Brisk Walk'],
    'jumping_jacks': ['Jumping Jack', 'Jumping Jacks'],
    'burpees': ['Burpee', 'Burpees'],
    'mountain_climbers': ['Mountain Climber', 'Mountain Climbers'],
    'velo': ['Stationary Bike', 'Exercise Bike', 'Elliptical'],
    'tapis': ['Treadmill', 'Incline Treadmill Walk', 'Treadmill Walk'],
    # Posture
    'nuque_isometrique': ['Isometric Neck Hold Front and Back'],
    'chat_vache': ['Cat Stretch', 'Cat Cow'],
    'posture_enfant': ["Child's Pose", 'Childs Pose'],
    'etirement_psoas': ['Kneeling Hip Flexor Stretch'],
    'etirement_ischios': ['Hamstring Stretch'],
    'coquillage': ['Clamshell'],
    'gainage_lateral': ['Side Plank'],
    'cercles_bras': ['Arm Circles'],
    # Posture, mouvement proche (pas de fiche exacte chez Brick).
    'menton_rentre': ['Isometric Neck Hold Front and Back'],
    'etirement_trapezes': ['Isometric Neck Hold Sides'],
    'anges_mur': ['Cable Y Raise'],
    'ytw_sol': ['Dumbbell Chest Supported Y Raise'],
    'serrer_omoplates': ['Band Pull Apart'],
    'planche_inversee': ['Reverse Plank'],
    'chien_tete_bas': ['Yoga'],
    'livre_ouvert': ['Dumbbell Side Lying External Rotation'],
    'bascule_bassin': ['Glute Bridge'],
}


def norm(s):
    s = s.lower().replace('-', ' ').replace('/', ' ')
    s = re.sub(r'[^a-z0-9 ]', '', s)
    return ' '.join(w[:-1] if w.endswith('s') and len(w) > 3 else w for w in s.split())


def library(page):
    cards = re.findall(r'<a class="ex-card" href="/en/exercises/([a-z0-9-]+)/".*?<img src="/media/ex/([A-Za-z0-9_.-]+)-thumb\.webp".*?<h3[^>]*>(.*?)</h3>(?:<p class="meta"[^>]*>(.*?)</p>)?', page, re.S)
    lib = {slug: {'name': html.unescape(name), 'meta': html.unescape(meta or '')} for slug, media, name, meta in cards}
    # Index A-Z : toutes les fiches, avec leur nom.
    for slug, name in re.findall(r'<li[^>]*><a href="/en/exercises/([a-z0-9-]+)/"[^>]*>(.*?)</a>', page, re.S):
        lib.setdefault(slug, {'name': html.unescape(re.sub(r'<[^>]+>', '', name)).strip(), 'meta': ''})
    return lib


def match(lib):
    by_norm = {}
    for slug, c in lib.items():
        by_norm.setdefault(norm(c['name']), slug)
    keys = list(by_norm)
    out = {}
    for ours, names in WANTED.items():
        found = None
        for n in names:
            if norm(n) in by_norm:
                found = (by_norm[norm(n)], 'exact')
                break
        if not found:
            for n in names:
                close = difflib.get_close_matches(norm(n), keys, n=1, cutoff=0.88)
                if close:
                    found = (by_norm[close[0]], 'proche')
                    break
        out[ours] = None if not found else {'slug': found[0], 'match': found[1], **lib[found[0]]}
    return out


if __name__ == '__main__':
    src = sys.argv[1] if len(sys.argv) > 1 else None
    page = open(src).read() if src else urllib.request.urlopen(f'{SITE}/en/exercises/', timeout=60).read().decode()
    lib = library(page)
    print(len(lib), 'fiches', file=sys.stderr)
    report = match(lib)
    with open(os.path.join(HERE, 'brick_report.json'), 'w') as f:
        json.dump(report, f, indent=1, ensure_ascii=False)
    for k, v in report.items():
        print(k, '->', v and f"{v['name']} [{v['match']}] ({v['meta']})")
