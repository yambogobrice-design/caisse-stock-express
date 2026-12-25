import '../../../core/utils/date_ranges.dart';
import 'entities.dart';

abstract class DashboardRepository {
  Future<DashboardStats> getStats(String shopId, DatePeriod period);
}
