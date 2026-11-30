// Messages vocaux : limites et libellé (le Worker ne peut exporter que des gestionnaires depuis index.ts).
export const VOICE_MAX_BYTES = 1024 * 1024; // 1 Mo ≈ 4 min à 32 kbit/s
export const VOICE_MAX_MS = 3 * 60 * 1000; // 3 minutes
export const VOICE_TYPES = new Set(['audio/webm', 'audio/ogg', 'audio/mp4', 'audio/aac', 'audio/m4a', 'audio/x-m4a', 'audio/mpeg', 'audio/wav']);

export function voiceLabel(ms: number) {
  const s = Math.max(1, Math.round(ms / 1000));
  return `🎤 Message vocal (${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')})`;
}

