// node --test 'tool/shorts/*.test.mjs'
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isoDurationSeconds, nameMatch, isExcluded, isPreferredChannel, scoreVideo, queryTemplates } from './find_shorts.mjs';

const video = (over = {}) => ({
  id: 'abcdefghijk',
  snippet: { title: 'Bench Press 3D Muscle Anatomy Animation #shorts', description: '', channelTitle: 'Some Channel', tags: [], ...over.snippet },
  contentDetails: { duration: 'PT45S', ...over.contentDetails },
  status: { embeddable: true, privacyStatus: 'public', ...over.status },
  statistics: { viewCount: '1000' },
});
const bench = { name_en: 'Barbell Bench Press', aliases_en: ['Bench Press'] };

test('durée ISO 8601', () => {
  assert.equal(isoDurationSeconds('PT45S'), 45);
  assert.equal(isoDurationSeconds('PT1M'), 60);
  assert.equal(isoDurationSeconds('PT1M1S'), 61);
  assert.equal(isoDurationSeconds('PT1H2M3S'), 3723);
  assert.equal(isoDurationSeconds('P0D'), 0);
  assert.equal(isoDurationSeconds(undefined), Infinity);
});

test('requêtes dans l\'ordre de priorité', () => {
  assert.deepEqual(queryTemplates.map((t) => t('Squat')), [
    'Squat 3d muscle anatomy animation shorts',
    'Squat muscle activation 3d animation',
    'Squat anatomy in motion',
  ]);
});

test('correspondance du nom (tirets, pluriels, alias)', () => {
  assert.equal(nameMatch('PUSH UPS muscles worked', ['Push-Up']), 1);
  assert.equal(nameMatch('Pushup 3D', ['Push-Up']), 1);
  assert.equal(nameMatch('Lat Pull Down anatomy', ['Lat Pulldown']), 1);
  assert.equal(nameMatch('Dumbbell curl', ['Barbell Bench Press']), 0);
  assert.equal(nameMatch('Bench press', ['Barbell Bench Press', 'Bench Press']), 1);
});

test('chaînes prioritaires', () => {
  assert.ok(isPreferredChannel('Exercise Corrector'));
  assert.ok(isPreferredChannel('Muscle and Motion'));
  assert.ok(isPreferredChannel('MUSCLE & MOTION'));
  assert.ok(isPreferredChannel('FitToon Gym'));
  assert.ok(isPreferredChannel('Workout Express'));
  assert.ok(!isPreferredChannel('Random Gym Bro'));
});

test('compilations et vlogs écartés', () => {
  assert.ok(isExcluded('Top 10 Exercises for Chest'));
  assert.ok(isExcluded('5 best exercises for back'));
  assert.ok(isExcluded('My gym vlog'));
  assert.ok(isExcluded('Full body workout routine'));
  assert.ok(!isExcluded('Bench Press 3D Anatomy'));
});

test('filtres : durée, intégrable, exercice, animation', () => {
  assert.ok(scoreVideo(video(), bench) > 0);
  assert.equal(scoreVideo(video({ contentDetails: { duration: 'PT61S' } }), bench), null);
  assert.equal(scoreVideo(video({ status: { embeddable: false } }), bench), null);
  assert.equal(scoreVideo(video({ status: { privacyStatus: 'unlisted' } }), bench), null);
  assert.equal(scoreVideo(video({ snippet: { title: 'Squat 3D animation' } }), bench), null);
  assert.equal(scoreVideo(video({ snippet: { title: 'Bench press form check' } }), bench), null, 'pas d\'animation');
  assert.equal(scoreVideo(video({ snippet: { title: 'Top 5 bench press 3d tips' } }), bench), null);
});

test('chaîne prioritaire en tête, même sans mot-clé d\'animation', () => {
  const pref = scoreVideo(video({ snippet: { title: 'Bench Press', channelTitle: 'Exercise Corrector' } }), bench);
  const other = scoreVideo(video(), bench);
  assert.ok(pref > other);
});

test('requête principale préférée à score égal', () => {
  assert.ok(scoreVideo(video(), bench, 0) > scoreVideo(video(), bench, 2));
});

test('exercises.json couvre exactement les exercices de l\'app', () => {
  const list = JSON.parse(readFileSync(new URL('./exercises.json', import.meta.url), 'utf8'));
  const dart = readFileSync(new URL('../../app/lib/core/training.dart', import.meta.url), 'utf8');
  const ids = [...dart.matchAll(/^  Exercise\('([a-z_]+)', '([^']*(?:\\'[^']*)*)'/gm)].map((m) => m[1]);
  assert.equal(ids.length, 44);
  assert.deepEqual(list.map((e) => e.exercise_id).sort(), [...ids].sort());
  for (const e of list) assert.ok(e.name_en && e.exercise_name, e.exercise_id);
});

const squat = { name_en: 'Bodyweight Squat', aliases_en: ['Air Squat', 'Squat'], exclude_en: ['pistol', 'split'] };

test('nom complet obligatoire : un titre qui cite à moitié l\'exercice est écarté', () => {
  const band = { name_en: 'Resistance Band Row', aliases_en: ['Band Row'] };
  assert.equal(scoreVideo(video({ snippet: { title: 'Resistance Band Arm Exercises 3D animation' } }), band), null);
  assert.ok(scoreVideo(video({ snippet: { title: 'Band Row 3D animation' } }), band) > 0);
});

test('variantes écartées ou pénalisées, même sur une chaîne prioritaire', () => {
  const pref = { channelTitle: 'Muscle & Motion' };
  assert.equal(scoreVideo(video({ snippet: { ...pref, title: 'PISTOL SQUAT' } }), squat), null);
  assert.equal(scoreVideo(video({ snippet: { ...pref, title: 'Lateral Split Squat' } }), squat), null);
  const plain = scoreVideo(video({ snippet: { title: 'Squat 3D anatomy' } }), squat);
  const variant = scoreVideo(video({ snippet: { title: 'Jump Squat 3D anatomy' } }), squat);
  assert.ok(plain > variant + 30);
});

test('comparaisons, erreurs et extraits trop courts', () => {
  const plain = scoreVideo(video({ snippet: { title: 'Squat 3D anatomy' } }), squat);
  assert.ok(scoreVideo(video({ snippet: { title: 'Squat mistakes 3D anatomy' } }), squat) < plain - 20);
  assert.ok(scoreVideo(video({ snippet: { title: 'Squat vs. lunge 3D anatomy' } }), squat) < plain - 20);
  assert.equal(scoreVideo(video({ snippet: { title: 'Squat 3D anatomy' }, contentDetails: { duration: 'PT3S' } }), squat), null);
});
