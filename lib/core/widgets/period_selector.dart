import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../utils/date_ranges.dart';
import '../utils/formatters.dart';

/// Sélecteur de période réutilisable : Aujourd'hui / Semaine / Mois / Personnalisé.
class PeriodSelector extends StatelessWidget {
  final DatePeriod period;
  final ValueChanged<PeriodPreset> onPresetSelected;
  final void Function(DateTime start, DateTime endInclusive) onCustomSelected;

  const PeriodSelector({
    super.key,
    required this.period,
    required this.onPresetSelected,
    required this.onCustomSelected,
  });

  Future<void> _pickCustom(BuildContext context) async {
    final now = DateTime.now();
    final initialStart = period.start;
    final initialEnd = period.end.subtract(const Duration(days: 1));
    final lastDate = DateTime(now.year, now.month, now.day);
    final firstDate = DateTime(2020, 1, 1);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate.isBefore(initialStart) ? initialStart : lastDate,
      initialDateRange: DateTimeRange(
        start: initialStart.isBefore(firstDate) ? firstDate : initialStart,
        end: initialEnd.isAfter(lastDate) && lastDate.isAfter(initialStart)
            ? lastDate
            : (initialEnd.isBefore(initialStart) ? initialStart : initialEnd),
      ),
      helpText: 'Choisir une période',
      saveText: 'Valider',
      cancelText: 'Annuler',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.primary,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      onCustomSelected(picked.start, picked.end);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(
                context,
                label: "Aujourd'hui",
                selected: period.preset == PeriodPreset.today,
                onTap: () => onPresetSelected(PeriodPreset.today),
              ),
              const SizedBox(width: 8),
              _chip(
                context,
                label: 'Cette semaine',
                selected: period.preset == PeriodPreset.week,
                onTap: () => onPresetSelected(PeriodPreset.week),
              ),
              const SizedBox(width: 8),
              _chip(
                context,
                label: 'Ce mois',
                selected: period.preset == PeriodPreset.month,
                onTap: () => onPresetSelected(PeriodPreset.month),
              ),
              const SizedBox(width: 8),
              _chip(
                context,
                label: period.preset == PeriodPreset.custom
                    ? '${formatDate(period.start)} → ${formatDate(period.end.subtract(const Duration(days: 1)))}'
                    : 'Personnalisé',
                selected: period.preset == PeriodPreset.custom,
                icon: Icons.date_range_outlined,
                onTap: () => _pickCustom(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return ChoiceChip(
      label: Text(label),
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 16,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
