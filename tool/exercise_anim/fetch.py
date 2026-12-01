"""Télécharge les animations d'exercices (2 images : début / fin du mouvement) depuis
free-exercise-db (https://github.com/yuhonas/free-exercise-db), domaine public (Unlicense),
les réduit et les range dans app/assets/exercises/<id_coach212>_0.jpg / _1.jpg.

Brick (brickgym.app) n'est pas utilisé : ses conditions interdisent de copier ou
d'extraire ses animations (« copy or extract the exercise library, animations … in bulk »).

Usage : python3 tool/exercise_anim/fetch.py
"""
import io, os, sys, urllib.request

from PIL import Image

BASE = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/'
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'app', 'assets', 'exercises')

# id Coach212 -> id free-exercise-db (None = aucune animation correspondante).
MAPPING = {
    'pompes': 'Pushups',
    'pompes_inclinees': 'Incline_Push-Up',
    'dc_barre': 'Barbell_Bench_Press_-_Medium_Grip',
    'dc_halteres': 'Dumbbell_Bench_Press',
    'di_halteres': 'Incline_Dumbbell_Press',
    'ecarte_poulie': 'Cable_Crossover',
    'tractions': 'Pullups',
    'tirage_vertical': 'Wide-Grip_Lat_Pulldown',
    'rowing_halteres': 'One-Arm_Dumbbell_Row',
    'rowing_barre': 'Bent_Over_Barbell_Row',
    'tirage_elastique': None,
    'superman': 'Superman',
    'bird_dog': None,
    'rowing_serviette': 'Inverted_Row',
    'dm_halteres': 'Dumbbell_Shoulder_Press',
    'elevations_lat': 'Side_Lateral_Raise',
    'pike_pushup': None,
    'face_pull': 'Face_Pull',
    'pike_sureleve': None,
    'elevations_lat_poulie': 'Cable_Seated_Lateral_Raise',
    'oiseau': 'Reverse_Flyes',
    'curl_halteres': 'Dumbbell_Bicep_Curl',
    'curl_elastique': None,
    'curl_barre': 'Barbell_Curl',
    'curl_serviette': None,
    'dips_banc': 'Bench_Dips',
    'extension_triceps': 'Triceps_Pushdown',
    'pompes_serrees': 'Push-Ups_-_Close_Triceps_Position',
    'squat': 'Bodyweight_Squat',
    'squat_barre': 'Barbell_Full_Squat',
    'goblet_squat': 'Goblet_Squat',
    'presse': 'Leg_Press',
    'fentes': 'Bodyweight_Walking_Lunge',
    'bulgare': 'Split_Squat_with_Dumbbells',
    'sdt_roumain': 'Romanian_Deadlift',
    'leg_curl': 'Lying_Leg_Curls',
    'leg_curl_glisse': 'Ball_Leg_Curl',
    'sdt_une_jambe': 'Kettlebell_One-Legged_Deadlift',
    'pont_fessier': 'Barbell_Glute_Bridge',
    'pont_fessier_unilateral': 'Single_Leg_Glute_Bridge',
    'hip_thrust': 'Barbell_Hip_Thrust',
    'kb_swing': 'One-Arm_Kettlebell_Swings',
    'mollets': 'Standing_Calf_Raises',
    'mollets_unilateral': 'Calf_Raise_On_A_Dumbbell',
    'gainage': 'Plank',
    'crunch': 'Crunches',
    'releve_jambes': 'Flat_Bench_Lying_Leg_Raise',
    'dead_bug': 'Dead_Bug',
    'marche_rapide': 'Walking_Treadmill',
    'jumping_jacks': None,
    'burpees': None,
    'mountain_climbers': 'Mountain_Climbers',
    'velo': 'Bicycling_Stationary',
    'tapis': 'Walking_Treadmill',
}

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    missing = []
    for ours, theirs in MAPPING.items():
        if theirs is None:
            missing.append(ours)
            continue
        for i in (0, 1):
            data = urllib.request.urlopen(f'{BASE}{theirs}/{i}.jpg', timeout=30).read()
            img = Image.open(io.BytesIO(data)).convert('RGB')
            img.thumbnail((560, 560))
            img.save(os.path.join(OUT, f'{ours}_{i}.jpg'), 'JPEG', quality=78, optimize=True)
        print('ok', ours)
    print('sans animation :', ', '.join(missing), file=sys.stderr)
