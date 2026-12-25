import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/synchronization/domain/entities.dart';
import '../providers.dart';
import '../theme/app_colors.dart';

/// Indicateur visuel permanent de l'état réseau / synchronisation.
/// Un appui ouvre l'écran de synchronisation détaillé.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(syncStatusProvider);
    final status = async.value ?? SyncStatus.initial;
    final Color color;
    final Color background;
    final IconData icon;
    final String label;

    if (status.isLocalOnly) {
      color = AppColors.textSecondary;
      background = AppColors.surfaceGrey;
      icon = Icons.smartphone;
      label = 'Mode local';
    } else if (!status.online) {
      color = AppColors.warning;
      background = AppColors.accentSoft;
      icon = Icons.cloud_off;
      final count = status.pendingCount + status.failedCount;
      label = count > 0 ? 'Hors ligne • $count' : 'Hors ligne';
    } else if (status.isSyncing) {
      color = AppColors.info;
      background = const Color(0xFFDBEAFE);
      icon = Icons.sync;
      label = 'Sync…';
    } else if (status.failedCount > 0) {
      color = AppColors.danger;
      background = AppColors.dangerSoft;
      icon = Icons.error_outline;
      label = '${status.failedCount} erreur(s)';
    } else if (status.pendingCount > 0) {
      color = AppColors.warning;
      background = AppColors.accentSoft;
      icon = Icons.cloud_upload_outlined;
      label = '${status.pendingCount} en attente';
    } else {
      color = AppColors.success;
      background = AppColors.primaryLight;
      icon = Icons.cloud_done_outlined;
      label = 'À jour';
    }

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        label: 'Synchronisation : $label',
        child: InkWell(
          onTap: () => context.push('/sync'),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
