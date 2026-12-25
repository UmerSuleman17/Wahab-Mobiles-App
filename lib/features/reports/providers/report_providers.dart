import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/services/report_service.dart';

class ReportQuery {
  const ReportQuery({
    required this.type,
    required this.start,
    required this.end,
  });

  final ReportType type;
  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is ReportQuery &&
      other.type == type &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(type, start, end);
}

final reportDetailProvider =
    FutureProvider.family<ReportDetailData, ReportQuery>((ref, query) {
  return ref
      .watch(reportServiceProvider)
      .getReportDetail(query.type, query.start, query.end);
});

final receivableSalesProvider = StreamProvider<List<ReceivableSaleData>>(
  (ref) => ref.watch(reportServiceProvider).watchReceivableSales(),
);
