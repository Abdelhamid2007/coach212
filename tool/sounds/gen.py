"""Génère les petits sons de l'app (WAV mono 22 kHz) dans app/assets/sounds/.

Sons synthétisés ici (pas de fichiers tiers) : courts, doux, à volume modéré.
Le site (app/web/sounds.js) joue les mêmes motifs avec WebAudio.
Usage : python3 tool/sounds/gen.py
"""
import math, os, struct, wave, random

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'app', 'assets', 'sounds')


def note(freq, dur, vol=0.5, attack=0.004, decay=None, wave_='sine', sweep_to=None):
    n = int(RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = freq if sweep_to is None else freq + (sweep_to - freq) * (i / n)
        phase += 2 * math.pi * f / RATE
        if wave_ == 'sine':
            s = math.sin(phase) + 0.18 * math.sin(2 * phase)
        elif wave_ == 'tri':
            s = 2 / math.pi * math.asin(math.sin(phase))
        else:
            s = math.sin(phase)
        env = min(1.0, t / attack) if attack else 1.0
        d = decay if decay is not None else dur
        env *= math.exp(-4.5 * t / d)
        out.append(s * env * vol)
    return out


def seq(*parts, gap=0.0):
    """Notes qui se chevauchent légèrement (début de chaque note décalé)."""
    total = []
    pos = 0
    for start, samples in parts:
        idx = int(start * RATE)
        if len(total) < idx + len(samples):
            total += [0.0] * (idx + len(samples) - len(total))
        for i, s in enumerate(samples):
            total[idx + i] += s
    return total


def noise(dur, vol=0.2):
    n = int(RATE * dur)
    random.seed(212)
    return [random.uniform(-1, 1) * vol * math.sin(math.pi * i / n) for i in range(n)]


def save(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    gain = min(1.0, 0.7 / peak)
    tail = [0.0] * int(RATE * 0.01)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, s * gain)) * 32767)) for s in samples + tail))


C5, E5, G5, A5, C6, E6, G6, C7 = 523.25, 659.25, 783.99, 880.0, 1046.5, 1318.5, 1568.0, 2093.0

SOUNDS = {
    # Toucher léger (boutons secondaires, onglets).
    'tap': note(1400, 0.035, 0.35, decay=0.02),
    # Changement d'onglet : petit « pop ».
    'tab': note(520, 0.07, 0.45, sweep_to=880, decay=0.05),
    # Interrupteur.
    'toggle': seq((0, note(900, 0.03, 0.4, decay=0.015)), (0.035, note(1300, 0.03, 0.3, decay=0.015))),
    # Case cochée (repas mangé, habitude faite, séance validée).
    'check': seq((0, note(C6, 0.12, 0.5)), (0.07, note(E6, 0.16, 0.5))),
    # Verre d'eau : « bloup ».
    'water': note(300, 0.13, 0.6, sweep_to=1100, decay=0.1),
    # Enregistré (poids, profil, réglages).
    'success': seq((0, note(C5, 0.15, 0.45)), (0.08, note(E5, 0.15, 0.45)), (0.16, note(G5, 0.25, 0.5))),
    # Objectif atteint, badge, série : petite fanfare.
    'celebrate': seq((0, note(C5, 0.14, 0.4)), (0.09, note(E5, 0.14, 0.4)), (0.18, note(G5, 0.14, 0.4)),
                     (0.27, note(C6, 0.45, 0.5)), (0.3, note(E6, 0.4, 0.25)), (0.36, note(C7, 0.3, 0.12, wave_='tri'))),
    # Objectif de pas atteint : vraie fanfare de victoire (~3 s), jouée une fois par jour.
    'victory': seq(
        # Appel de trompette : sol-sol-sol, do aigu tenu.
        (0.00, note(G5, 0.13, 0.42, wave_='tri')), (0.14, note(G5, 0.13, 0.42, wave_='tri')), (0.28, note(G5, 0.13, 0.42, wave_='tri')),
        (0.42, note(C6, 0.55, 0.5, wave_='tri', decay=0.9)), (0.42, note(E5, 0.55, 0.25, decay=0.9)), (0.42, note(G5, 0.55, 0.2, decay=0.9)),
        # Montée : la, si (≈ 987,8 Hz), do, ré.
        (1.00, note(A5, 0.16, 0.42, wave_='tri')), (1.16, note(987.77, 0.16, 0.42, wave_='tri')),
        (1.32, note(C6, 0.16, 0.45, wave_='tri')), (1.48, note(1174.66, 0.2, 0.45, wave_='tri')),
        # Accord final de do majeur, tenu, avec scintillement.
        (1.70, note(E6, 1.3, 0.45, wave_='tri', decay=2.2)), (1.70, note(C6, 1.3, 0.35, decay=2.2)),
        (1.70, note(G5, 1.3, 0.3, decay=2.2)), (1.70, note(C5, 1.3, 0.3, decay=2.2)), (1.70, note(261.63, 1.3, 0.25, decay=2.2)),
        (1.78, note(G6, 0.4, 0.1, decay=0.3)), (1.90, note(C7, 0.4, 0.08, decay=0.3)), (2.02, note(E6 * 2, 0.4, 0.06, decay=0.3)),
    ),
    # Message envoyé : glissé vers le haut.
    'send': seq((0, note(500, 0.12, 0.4, sweep_to=1300, decay=0.09)), (0, noise(0.08, 0.05))),
    # Réponse du coach IA : clochette douce.
    'receive': seq((0, note(G5, 0.2, 0.4, decay=0.15)), (0.09, note(C6, 0.3, 0.45, decay=0.22))),
    # Erreur : deux notes qui descendent, graves et courtes.
    'error': seq((0, note(440, 0.12, 0.45, wave_='tri')), (0.11, note(330, 0.2, 0.45, wave_='tri'))),
    # Minuteurs (repos, exercice en durée, fractionné) : bip des 3 dernières secondes.
    'tick': note(1000, 0.09, 0.55, decay=0.07),
    # Départ d'un effort : note haute et franche.
    'go': seq((0, note(C6, 0.1, 0.5, decay=0.08)), (0.1, note(G6, 0.32, 0.6, decay=0.25))),
    # Fin d'un minuteur : double clochette bien audible.
    'bell': seq((0, note(G6, 0.4, 0.6, decay=0.3)), (0, note(C6, 0.4, 0.25, decay=0.3)),
                (0.38, note(G6, 0.55, 0.6, decay=0.45)), (0.38, note(C6, 0.55, 0.25, decay=0.45))),
    # Respiration guidée : inspirer (note douce qui monte), bloquer (note tenue), expirer (qui descend).
    'breathIn': note(330, 0.7, 0.4, attack=0.12, decay=1.2, wave_='pure', sweep_to=495),
    'breathHold': note(440, 0.45, 0.3, attack=0.05, decay=0.6, wave_='pure'),
    'breathOut': note(495, 0.8, 0.4, attack=0.12, decay=1.3, wave_='pure', sweep_to=297),
    # Méditation : bol chantant (début, changement d'étape, fin).
    'bowl': seq((0, note(392, 3.0, 0.45, attack=0.005, decay=2.2, wave_='pure')), (0, note(392 * 2.76, 2.0, 0.15, attack=0.005, decay=1.0, wave_='pure')),
                (0, note(392 * 5.4, 1.0, 0.06, attack=0.005, decay=0.5, wave_='pure'))),
}

if __name__ == '__main__':
    import sys
    os.makedirs(OUT, exist_ok=True)
    # « python3 tool/sounds/gen.py victory » : ne régénère que les sons nommés.
    only = set(sys.argv[1:])
    for name, s in SOUNDS.items():
        if only and name not in only:
            continue
        save(name, s)
        print(name, len(s) / RATE, 's')
