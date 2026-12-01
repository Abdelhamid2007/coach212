"""Télécharge les animations Brick choisies par brick_match.py (brick_report.json).

Usage autorisé par l'équipe Brick (mail du 1er décembre 2026). Seuls les exercices de
Coach212 sont téléchargés, une requête par seconde.
Sortie : app/assets/exercises_brick/<id>.mp4 (+ <id>.webp, image d'attente).
Usage : python3 tool/exercise_anim/fetch_brick.py
"""
import json, os, re, subprocess, time

SITE = 'https://brickgym.app'
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'app', 'assets', 'exercises_brick')


def get(url):
    time.sleep(1)
    return subprocess.run(['curl', '-sSf', '-m', '60', url], check=True, capture_output=True).stdout


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    report = json.load(open(os.path.join(HERE, 'brick_report.json')))
    for ours, v in report.items():
        if not v:
            continue
        if os.path.exists(os.path.join(OUT, f'{ours}.mp4')) and v.get('video'):
            continue  # déjà téléchargée
        page = get(f"{SITE}/en/exercises/{v['slug']}/").decode('utf-8', 'replace')
        mp4 = re.search(r'/media/ex/[A-Za-z0-9_.-]+\.mp4', page)
        if not mp4:
            print('pas de vidéo', ours, v['slug'])
            v['video'] = None
            continue
        open(os.path.join(OUT, f'{ours}.mp4'), 'wb').write(get(SITE + mp4.group(0)))
        webp = mp4.group(0)[:-4] + '.webp'
        if webp in page:
            open(os.path.join(OUT, f'{ours}.webp'), 'wb').write(get(SITE + webp))
        v['video'] = mp4.group(0)
        print('ok', ours, mp4.group(0))
    json.dump(report, open(os.path.join(HERE, 'brick_report.json'), 'w'), indent=1, ensure_ascii=False)
