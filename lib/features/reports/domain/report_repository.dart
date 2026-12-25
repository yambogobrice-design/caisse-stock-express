import '../../../core/utils/date_ranges.dart';
import '../../auth/domain/entities.dart';
import 'entities.dart';

abstract class ReportRepository {
  Future<ReportBundle> buildReport({
    required Shop shop,
    required DatePeriod period,
    DateTime? now,
  });
}
