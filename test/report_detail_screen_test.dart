import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/features/reports/presentation/report_detail_screen.dart';
import 'package:wm_app/features/reports/providers/report_providers.dart';
import 'package:wm_app/services/report_service.dart';

void main() {
  testWidgets('report detail displays provider data instead of sample rows',
      (tester) async {
    final now = DateTime.now();
    final query = ReportQuery(
      type: ReportType.dailySales,
      start: DateTime(now.year, now.month),
      end: DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
    );
    final data = ReportDetailData(
      title: 'Daily Sales',
      metrics: const [ReportMetric(label: 'Total sales', value: 125)],
      rows: [
        ReportDetailRow(
          date: DateTime(now.year, now.month, now.day, 11),
          description: 'INV-REAL-1 · Paid · Cash',
          amount: 125,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportDetailProvider(query).overrideWith((ref) async => data),
        ],
        child: const MaterialApp(
          home: ReportDetailScreen(reportType: 'sales'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Daily Sales'), findsWidgets);
    expect(find.text('PKR 125.00'), findsWidgets);
    expect(find.text('INV-REAL-1 · Paid · Cash'), findsOneWidget);
    expect(find.text('Item 0'), findsNothing);
    expect(find.byKey(const ValueKey('report-date-range')), findsOneWidget);
  });
}
