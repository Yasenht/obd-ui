import 'dart:convert';

/// Frontend integration boundary. A backend adapter must be supplied after the
/// endpoint, authentication and response contract have been confirmed.
abstract class RecordAiAnalysisService {
  const RecordAiAnalysisService();

  /// Extract a previously saved analysis only from a verified response shape.
  RecordAiAnalysis? savedAnalysis(Map<String, dynamic> record);

  Future<RecordAiAnalysis> analyze(RecordAiAnalysisRequest request);
}

class RecordAiAnalysisRequest {
  RecordAiAnalysisRequest({
    required this.vehicleId,
    required this.recordId,
    required this.language,
    required Map<String, dynamic> record,
  }) : record = Map<String, dynamic>.unmodifiable(
            Map<String, dynamic>.from(jsonDecode(jsonEncode(record)) as Map)) {
    if (vehicleId.isEmpty ||
        recordId.isEmpty ||
        this.record['vehicleId'] != vehicleId ||
        this.record['id'] != recordId) {
      throw ArgumentError(
          'Diagnostic record does not match the selected vehicle and record.');
    }
  }

  final String vehicleId;
  final String recordId;
  final String language;

  /// A detached snapshot of the record retrieved from the details endpoint.
  final Map<String, dynamic> record;
}

/// Normalized presentation model, not a claim about a backend JSON schema.
class RecordAiAnalysis {
  const RecordAiAnalysis(
      {required this.vehicleId,
      required this.recordId,
      required this.sections});
  final String vehicleId;
  final String recordId;
  final List<RecordAiSection> sections;
}

class RecordAiSection {
  const RecordAiSection({required this.title, required this.content});
  final String title;
  final List<String> content;
}

class UnavailableRecordAiAnalysisService extends RecordAiAnalysisService {
  const UnavailableRecordAiAnalysisService();

  @override
  RecordAiAnalysis? savedAnalysis(Map<String, dynamic> record) => null;

  @override
  Future<RecordAiAnalysis> analyze(RecordAiAnalysisRequest request) async {
    throw const RecordAiUnavailableException();
  }
}

class RecordAiUnavailableException implements Exception {
  const RecordAiUnavailableException();
}
