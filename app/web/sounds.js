// Sons du site Coach212 (page de vente) : mêmes motifs que l'app, joués avec WebAudio.
// Aucun fichier à charger. Bouton haut-parleur pour couper (choix gardé sur l'appareil).
(() => {
  const KEY = 'coach212_site_sounds';
  let on = true;
  try { on = localStorage.getItem(KEY) !== 'off'; } catch (_) {}
  let ctx = null;
  const ac = () => {
    if (!ctx) { const C = window.AudioContext || window.webkitAudioContext; if (!C) return null; ctx = new C(); }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  };
  // Une note : fréquence (ou glissé), début, durée, volume, forme d'onde.
  const tone = (c, f, start, dur, vol, type = 'sine', to = null) => {
    const o = c.createOscillator(), g = c.createGain(), t = c.currentTime + start;
    o.type = type;
    o.frequency.setValueAtTime(f, t);
    if (to) o.frequency.linearRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(vol, t + 0.005);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g).connect(c.destination);
    o.start(t); o.stop(t + dur + 0.02);
  };
  const C5 = 523.25, E5 = 659.25, G5 = 783.99, C6 = 1046.5, E6 = 1318.5;
  const SOUNDS = {
    tap: (c) => tone(c, 1400, 0, 0.04, 0.08),
    toggle: (c) => { tone(c, 900, 0, 0.03, 0.1); tone(c, 1300, 0.035, 0.03, 0.08); },
    open: (c) => tone(c, 520, 0, 0.08, 0.1, 'sine', 880),
    check: (c) => { tone(c, C6, 0, 0.12, 0.12); tone(c, E6, 0.07, 0.16, 0.12); },
    send: (c) => tone(c, 500, 0, 0.12, 0.1, 'sine', 1300),
    start: (c) => { tone(c, C5, 0, 0.15, 0.1); tone(c, E5, 0.08, 0.15, 0.1); tone(c, G5, 0.16, 0.15, 0.1); tone(c, C6, 0.24, 0.4, 0.13); },
  };
  const play = (name) => { if (!on) return; const c = ac(); if (c && SOUNDS[name]) try { SOUNDS[name](c); } catch (_) {} };
  window.coach212Sound = play;

  // Bouton haut-parleur dans l'en-tête.
  const btn = document.createElement('button');
  btn.className = 'sound-toggle';
  btn.type = 'button';
  const paint = () => {
    btn.setAttribute('aria-pressed', String(on));
    btn.setAttribute('aria-label', on ? 'Couper les sons' : 'Activer les sons');
    btn.innerHTML = on
      ? '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9v6h4l5 4V5L8 9H4Zm12.5 3a4.5 4.5 0 0 0-2.5-4v8a4.5 4.5 0 0 0 2.5-4Zm-2.5-9v2.1a7 7 0 0 1 0 13.8V21a9 9 0 0 0 0-18Z"/></svg>'
      : '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9v6h4l5 4V5L8 9H4Zm12.6 3 2.7-2.7-1.4-1.4-2.7 2.7-2.7-2.7-1.4 1.4 2.7 2.7-2.7 2.7 1.4 1.4 2.7-2.7 2.7 2.7 1.4-1.4-2.7-2.7Z"/></svg>';
  };
  paint();
  btn.addEventListener('click', () => {
    on = !on;
    try { localStorage.setItem(KEY, on ? 'on' : 'off'); } catch (_) {}
    paint();
    if (on) play('toggle');
  });
  const langs = document.querySelector('header .langs');
  if (langs) langs.after(btn);

  // Un son selon l'action.
  document.addEventListener('click', (e) => {
    const el = e.target.closest('a, button, summary');
    if (!el || el === btn) return;
    if (el.matches('.js-start')) {
      play('start');
      // On laisse le son finir avant d'ouvrir l'app.
      if (on && el.href && !e.ctrlKey && !e.metaKey) { e.preventDefault(); setTimeout(() => { location.href = el.href; }, 280); }
    }
    else if (el.matches('.js-wa')) play('send');
    else if (el.matches('[data-lang]')) play('toggle');
    else if (el.matches('summary')) play(el.parentElement.open ? 'tap' : 'open');
    else play('tap');
  }, true);
})();
