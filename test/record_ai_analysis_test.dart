import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/screens/vehicle_diagnostic_history_screen.dart';
import 'package:drive_scope/services/record_ai_analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeAiService extends RecordAiAnalysisService {
  FakeAiService({this.saved});
  final RecordAiAnalysis? saved;
  final completer = Completer<RecordAiAnalysis>();
  RecordAiAnalysisRequest? request;
  int calls = 0;

  @override
  RecordAiAnalysis? savedAnalysis(Map<String, dynamic> record) => saved;

  @override
  Future<RecordAiAnalysis> analyze(RecordAiAnalysisRequest value) {
    request = value;
    calls++;
    return completer.future;
  }
}

void main() {
  final record = <String, dynamic>{
    'id': 'scan-1',
    'vehicleId': 'vehicle:1',
    'status': 'completed',
    'dtcCodes': ['P0300'],
    'sensorReadings': [
      {'key': 'rpm', 'value': 800}
    ],
  };

  test('request rejects a record from another vehicle', () {
    expect(
        () => RecordAiAnalysisRequest(
            vehicleId: 'vehicle:2',
            recordId: 'scan-1',
            language: 'en',
            record: record),
        throwsArgumentError);
  });

  testWidgets(
      'loads record, sends its snapshot only after tapping, prevents duplicates',
      (tester) async {
    final repository = RemoteHealthRecordRepository(
        client: MockClient((request) async =>
            http.Response(jsonEncode({'status': true, 'data': record}), 200)));
    final service = FakeAiService();
    await tester.pumpWidget(MaterialApp(
        home: DiagnosticRecordDetailsScreen(
            vehicleId: 'vehicle:1',
            scanId: 'scan-1',
            repository: repository,
            aiService: service)));
    await tester.pumpAndSettle();
    expect(service.calls, 0);
    final button = find.text('Analyze Record with AI');
    await tester.scrollUntilVisible(button, 250);
    await tester.tap(button);
    await tester.pump();
    expect(service.calls, 1);
    expect(service.request!.record['dtcCodes'], ['P0300']);
    expect(service.request!.record['sensorReadings'], record['sensorReadings']);
    expect(service.request!.language, 'en');
    expect(
        tester
            .widget<OutlinedButton>(find.ancestor(
                of: button, matching: find.byType(OutlinedButton)))
            .onPressed,
        isNull);
    service.completer.complete(const RecordAiAnalysis(
        vehicleId: 'vehicle:1',
        recordId: 'scan-1',
        sections: [
          RecordAiSection(title: 'Summary', content: ['Observed result'])
        ]));
    await tester.pumpAndSettle();
    expect(find.text('Observed result'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Regenerate Analysis'), 200);
    expect(find.text('Regenerate Analysis'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('الجلسة: scan-1'), -250);
    expect(find.text('الجلسة: scan-1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    repository.dispose();
  });

  testWidgets('default adapter reports unavailable without sending analysis',
      (tester) async {
    var calls = 0;
    final repository =
        RemoteHealthRecordRepository(client: MockClient((request) async {
      calls++;
      return http.Response(jsonEncode({'status': true, 'data': record}), 200);
    }));
    await tester.pumpWidget(MaterialApp(
        home: DiagnosticRecordDetailsScreen(
            vehicleId: 'vehicle:1', scanId: 'scan-1', repository: repository)));
    await tester.pumpAndSettle();
    final button = find.text('Analyze Record with AI');
    await tester.scrollUntilVisible(button, 250);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
        find.textContaining('unavailable until the backend'), findsOneWidget);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    repository.dispose();
  });
}
