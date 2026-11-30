#!/usr/bin/env bash
# Vérifie que chaque vidéo par défaut des exercices (vidéos et Shorts anatomiques) est en ligne et intégrable (oEmbed YouTube).
# oEmbed renvoie 200 si la vidéo existe et peut être intégrée, 401 si l'intégration est désactivée, 404 si elle n'existe plus.
set -u
core="$(dirname "$0")/../app/lib/core"
fail=0
while read -r ex id; do
  code=$(curl -s -o /tmp/oembed.json -w '%{http_code}' "https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=$id")
  if [ "$code" = 200 ]; then
    title=$(python3 -c 'import json;print(json.load(open("/tmp/oembed.json"))["title"])' 2>/dev/null)
    echo "OK    $ex  $id  $title"
  else
    echo "ÉCHEC $ex  $id  (HTTP $code)"
    fail=1
  fi
done < <(
  {
    sed -n '/^const exerciseVideos/,/^};/p' "$core/training.dart"
    sed -n '/^const exerciseShorts/,/^};/p' "$core/exercise_shorts.dart"
  } | sed -nE "s/^  '([a-z_]+)': '([A-Za-z0-9_-]{11})',$/\1 \2/p"
)
exit $fail
