// Suivi du cycle (facultatif, pour les femmes) : la phase du jour explique le poids qui monte
// avant les règles (eau), la faim et l'énergie, et adapte les conseils d'entraînement.
// Estimation à partir du premier jour des dernières règles et de la durée du cycle.
import 'package:coach212/l10n/l10n.dart';

enum CyclePhase {
  regles('Règles'),
  folliculaire('Phase folliculaire'),
  ovulation('Ovulation'),
  luteale('Phase lutéale'),
  premenstruelle('Avant les règles');

  const CyclePhase(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

class CycleDay {
  const CycleDay(this.day, this.length, this.phase);
  /// Jour du cycle (1 = premier jour des règles).
  final int day;
  final int length;
  final CyclePhase phase;
  int get daysToNext => length - day + 1;
}

/// Jour et phase du cycle à la date donnée, ou null sans date de règles.
CycleDay? cycleDay(String? lastPeriodStart, int length, DateTime date) {
  final start = lastPeriodStart == null ? null : DateTime.tryParse(lastPeriodStart);
  if (start == null) return null;
  final len = length.clamp(21, 40);
  final d0 = DateTime(start.year, start.month, start.day);
  final d = DateTime(date.year, date.month, date.day);
  final diff = d.difference(d0).inDays;
  if (diff < 0) return null;
  final day = diff % len + 1;
  // L'ovulation a lieu environ 14 jours avant les règles suivantes.
  final ovu = len - 14;
  final phase = day <= 5
      ? CyclePhase.regles
      : day < ovu - 1
          ? CyclePhase.folliculaire
          : day <= ovu + 1
              ? CyclePhase.ovulation
              : day > len - 5
                  ? CyclePhase.premenstruelle
                  : CyclePhase.luteale;
  return CycleDay(day, len, phase);
}

/// Conseil du jour selon la phase.
String cycleTip(CyclePhase p) => switch (p) {
      CyclePhase.regles => tr('Écoute ton corps : si tu as mal, allège la séance (charges -10 à -20 %) ou fais une marche. Pense au fer : lentilles, viande rouge, épinards.'),
      CyclePhase.folliculaire => tr('Énergie en hausse : c\'est le bon moment pour monter les charges et battre des records.'),
      CyclePhase.ovulation => tr('Pic d\'énergie. Échauffe-toi bien : les articulations sont un peu plus souples.'),
      CyclePhase.luteale => tr('La faim augmente un peu : mise sur les protéines et les fibres (légumes, légumineuses) pour tenir.'),
      CyclePhase.premenstruelle => tr('Rétention d\'eau normale : +0,5 à 2 kg sur la balance, ce n\'est pas du gras. Compare ton poids d\'un cycle à l\'autre.'),
    };
