import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/remote_health_repository.dart';
import '../models.dart';
import '../models/vehicle_health.dart';
import 'vehicle_diagnostic_history_screen.dart';
import '../widgets/app_motion.dart';
import '../theme/app_colors.dart';

/// Reads server data for the vehicle that was selected when the page opened.
class VehicleHealthRecordScreen extends StatefulWidget {
  const VehicleHealthRecordScreen({
    super.key,
    required this.vehicle,
    required this.repository,
  });

  final VehicleDetailsRecord vehicle;
  final RemoteHealthRecordRepository repository;

  @override
  State<VehicleHealthRecordScreen> createState() =>
      _VehicleHealthRecordScreenState();
}

class _VehicleHealthRecordScreenState extends State<VehicleHealthRecordScreen> {
  late Future<_SectionResult<VehicleHealthProfile?>> _profile;
  late Future<_SectionResult<List<DtcRecord>>> _dtcs;
  late Future<_SectionResult<List<SensorReading>>> _readings;
  late Future<_SectionResult<List<MaintenanceRecord>>> _maintenance;
  late Future<_SectionResult<List<Map<String, dynamic>>>> _scans;

  String get _vehicleId => 'vehicle:${widget.vehicle.id.trim()}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _profile = _capture(widget.repository.getProfile(_vehicleId, strict: true));
    _dtcs = _capture(widget.repository.getDtcRecords(_vehicleId, strict: true));
    _readings = _capture(
        widget.repository.getReadings(_vehicleId, limit: 2000, strict: true));
    _maintenance =
        _capture(widget.repository.getMaintenance(_vehicleId, strict: true));
    _scans = _capture(widget.repository.getScanPage(_vehicleId));
  }

  Future<_SectionResult<T>> _capture<T>(Future<T> request) async {
    try {
      return _SectionResult(value: await request);
    } catch (error) {
      return _SectionResult(error: error);
    }
  }

  void _refresh() => setState(_load);

  String _date(DateTime date) =>
      DateFormat.yMd().add_Hm().format(date.toLocal());

  Widget _section<T>({
    required String title,
    required Future<_SectionResult<T>> future,
    required Widget Function(T value) content,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
              header: true,
              child:
                  Text(title, style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: 8),
          FutureBuilder<_SectionResult<T>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const MotionSkeleton(height: 56);
              }
              final result = snapshot.data!;
              if (result.error != null) {
                // النص الكامل محفوظ (يُختبر ويُفيد الاستكشاف) مع أيقونة الحالة.
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded,
                        size: 18, color: Theme.of(context).colorScheme.error),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text('تعذر تحميل هذا القسم: ${result.error}',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
                  ],
                );
              }
              return MotionSwitcher(child: content(result.value as T));
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = widget.vehicle;
    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل صحة المركبة'),
        actions: [
          IconButton(
              tooltip: 'تحديث',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh))
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(vehicle.name, style: Theme.of(context).textTheme.titleLarge),
        Text([
          vehicle.make,
          vehicle.model,
          vehicle.year?.toString(),
          vehicle.vin
        ].whereType<String>().join(' • ')),
        const SizedBox(height: 8),
        const Text(
            'بيانات الخادم عامة حالياً ولا توفر خصوصية الحساب. تُعرض البيانات المحفوظة فقط.'),
        const SizedBox(height: 12),
        _section<VehicleHealthProfile?>(
          title: 'ملف الصحة',
          future: _profile,
          content: (profile) => profile == null
              ? const Text('لا يوجد ملف صحة محفوظ على الخادم.')
              : profile.id != _vehicleId
                  ? const Text('هوية ملف الصحة لا تطابق المركبة المختارة.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          Text(profile.displayName),
                          if (profile.firstScanAt != null)
                            Text('أول فحص: ${_date(profile.firstScanAt!)}'),
                          if (profile.lastScanAt != null)
                            Text('آخر فحص: ${_date(profile.lastScanAt!)}'),
                          if (profile.notes.isNotEmpty) Text(profile.notes),
                        ]),
        ),
        _section<List<DtcRecord>>(
          title: 'سجل أكواد الأعطال',
          future: _dtcs,
          content: (records) => records.isEmpty
              ? const Text(
                  'لا توجد ملاحظات أكواد منفصلة محفوظة على الخادم؛ قد تتوفر أكواد داخل جلسات التشخيص.')
              : Column(
                  children: records
                      .map((record) => ListTile(
                            title: Text(record.code),
                            subtitle: Text(
                                '${record.status.label} • آخر مشاهدة ${_date(record.lastSeenAt)}${record.description.isEmpty ? '' : '\n${record.description}'}'),
                            trailing: Text(record.activeInLatestScan
                                ? 'آخر فحص'
                                : 'تاريخي'),
                          ))
                      .toList()),
        ),
        _section<List<SensorReading>>(
          title: 'قراءات الحساسات',
          future: _readings,
          content: (records) => records.isEmpty
              ? const Text('لا توجد قراءات حساسات منفصلة محفوظة على الخادم.')
              : records.any((reading) => reading.vehicleId != _vehicleId)
                  ? const Text(
                      'تحتوي استجابة الحساسات على هوية مركبة غير مطابقة.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          const Text(
                              'حتى 2000 قراءة؛ قد تحتوي جلسات الفحص على لقطات إضافية.'),
                          ...records.map((reading) => ListTile(
                                title: Text(
                                    '${reading.label}: ${reading.value} ${reading.unit}'),
                                subtitle: Text(
                                    '${_date(reading.recordedAt)} • ${reading.source.label}'),
                              )),
                        ]),
        ),
        _section<List<MaintenanceRecord>>(
          title: 'سجل الصيانة',
          future: _maintenance,
          content: (records) => records.isEmpty
              ? const Text('لا توجد سجلات صيانة محفوظة على الخادم.')
              : records.any((record) => record.vehicleId != _vehicleId)
                  ? const Text(
                      'تحتوي استجابة الصيانة على هوية مركبة غير مطابقة.')
                  : Column(
                      children: records
                          .map((record) => ListTile(
                                title: Text(record.title),
                                subtitle: Text(
                                    '${record.type.label} • ${_date(record.performedAt)}${record.notes.isEmpty ? '' : '\n${record.notes}'}'),
                              ))
                          .toList()),
        ),
        _section<List<Map<String, dynamic>>>(
          title: 'جلسات الفحص المحفوظة',
          future: _scans,
          content: (records) => records.isEmpty
              ? const Text('لا توجد جلسات فحص محفوظة على الخادم.')
              : records.any((record) => record['vehicleId'] != _vehicleId)
                  ? const Text('تحتوي استجابة الفحص على هوية مركبة غير مطابقة.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          const Text(
                              'أحدث 20 جلسة؛ افتح سجل التشخيص لعرض التفاصيل والمزيد.'),
                          ...records.map((record) => ListTile(
                                title: Text(
                                    '${record['mode'] ?? 'فحص'} • ${record['status'] ?? 'غير متاح'}'),
                                subtitle: Text(
                                    '${record['startedAt'] ?? 'الوقت غير متاح'}'),
                              )),
                        ]),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => VehicleDiagnosticHistoryScreen(
                vehicle: vehicle, repository: widget.repository),
          )),
          icon: const Icon(Icons.history),
          label: const Text('عرض جلسات التشخيص المحفوظة'),
        ),
      ]),
    );
  }
}

class _SectionResult<T> {
  const _SectionResult({this.value, this.error});
  final T? value;
  final Object? error;
}
