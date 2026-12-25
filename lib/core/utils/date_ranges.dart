import 'package:material_ui/material_ui.dart' show DateTimeRange;

/// Canonicalise une date en ISO-8601 UTC (format fixe, comparable).
String toIsoUtc(DateTime date) => date.toUtc().toIso8601String();

DateTime? parseIsoOrNull(String? value) =>
    value == null ? null : DateTime.tryParse(value);

/// Période prédéfinie du tableau de bord et des rapports.
enum PeriodPreset { today, week, month, custom }

class DatePeriod {
  /// Début inclusif.
  final DateTime start;

  /// Fin exclusive.
  final DateTime end;
  final PeriodPreset preset;

  const DatePeriod({
    required this.start,
    required this.end,
    this.preset = PeriodPreset.today,
  });

  DateTime get startUtc => start.toUtc();
  DateTime get endUtc => end.toUtc();
  String get startIso => toIsoUtc(start);
  String get endIso => toIsoUtc(end);

  static DatePeriod today(DateTime now) {
    final local = now.toLocal();
    final start = DateTime(local.year, local.month, local.day);
    return DatePeriod(
      start: start,
      end: start.add(const Duration(days: 1)),
      preset: PeriodPreset.today,
    );
  }

  static DatePeriod week(DateTime now) {
    final local = now.toLocal();
    final dayStart = DateTime(local.year, local.month, local.day);
    final monday = dayStart.subtract(Duration(days: weekdayOffset(dayStart)));
    return DatePeriod(
      start: monday,
      end: monday.add(const Duration(days: 7)),
      preset: PeriodPreset.week,
    );
  }

  static DatePeriod month(DateTime now) {
    final local = now.toLocal();
    return DatePeriod(
      start: DateTime(local.year, local.month, 1),
      end: DateTime(local.year, local.month + 1, 1),
      preset: PeriodPreset.month,
    );
  }

  static DatePeriod custom(DateTimeRange range) {
    final start = range.start;
    final end = range.end;
    return DatePeriod(
      start: DateTime(start.year, start.month, start.day),
      end: DateTime(end.year, end.month, end.day).add(const Duration(days: 1)),
      preset: PeriodPreset.custom,
    );
  }

  /// Lundi = 1 ... dimanche = 7.
  static int weekdayOffset(DateTime date) => date.weekday - 1;

  /// Itère sur chaque jour de la période (borné pour éviter les abus).
  List<DateTime> get days {
    final result = <DateTime>[];
    var cursor = start;
    while (cursor.isBefore(end) && result.length < 366) {
      result.add(cursor);
      cursor = cursor.add(const Duration(days: 1));
    }
    return result;
  }

  String get label {
    switch (preset) {
      case PeriodPreset.today:
        return "Aujourd'hui";
      case PeriodPreset.week:
        return 'Cette semaine';
      case PeriodPreset.month:
        return 'Ce mois';
      case PeriodPreset.custom:
        return 'Période personnalisée';
    }
  }
}
