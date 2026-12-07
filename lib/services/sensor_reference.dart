/// "النطاق المتوقع" لقراءة حساس — مع مصدره دائماً، بلا اختلاق.
///
/// لا يوجد نطاق "طبيعي" واحد لكل المركبات؛ لذا تُجمع كل المصادر المتاحة
/// وتُعرض متمايزة:
/// - حدود التنبيه الفعّالة لهذه المركبة (ضبطك ← مواصفات المصنّع من الخادم ←
///   مقترح الذكاء الاصطناعي المُقيَّد ← حدود أمان عامة)؛
/// - نطاقات مقترحة بالذكاء الاصطناعي لكل حساس (من الخادم، موسومة بذلك)؛
/// - إرشادات عامة راسخة فقط (تعديلات الوقود ±10٪، جهد السكون والشحن)؛
/// - سلوك هذه المركبة نفسها (خط الأساس، المتوسط ± انحرافين معياريين).
library;

import '../models/baseline.dart' show PreliminaryComparisonItem;
import '../models/monitoring.dart';
import '../models/sensor_anomaly.dart';
import '../models/vehicle_health.dart';
import 'local_alert_rules.dart' show AlertThresholds;
import 'operating_condition.dart';

List<SensorReferenceRange> referenceRangesFor({
  required String sensorKey,
  required AlertThresholds thresholds,
  required ThresholdSource thresholdSource,
  List<SensorReferenceRange> aiRanges = const <SensorReferenceRange>[],
  PreliminaryComparisonItem? baseline,
}) {
  final out = <SensorReferenceRange>[];
  final source = thresholdSource.rangeSource;
  final unit = HealthSensorKeys.unit(sensorKey);
  final t = thresholds;
  switch (sensorKey) {
    case HealthSensorKeys.coolant:
      out.add(SensorReferenceRange(
        sensorKey: sensorKey,
        source: source,
        normalMax: t.coolantWarnC,
        unit: unit,
        condition: 'المحرك ساخن',
        note: 'تنبيه عند ${t.coolantWarnC.toStringAsFixed(0)} / '
            '${t.coolantHighC.toStringAsFixed(0)} / '
            '${t.coolantCriticalC.toStringAsFixed(0)}°م (فوق المعتاد / مرتفع / '
            'حرج).',
      ));
    case HealthSensorKeys.oilTemperature:
      out.add(SensorReferenceRange(
        sensorKey: sensorKey,
        source: source,
        normalMax: t.oilTempHighC,
        unit: unit,
        note: 'حرج عند ${t.oilTempCriticalC.toStringAsFixed(0)}°م.',
      ));
    case HealthSensorKeys.battery:
    case HealthSensorKeys.controlVoltage:
      out
        ..add(SensorReferenceRange(
          sensorKey: sensorKey,
          source: source,
          normalMin: t.chargingLowRunningV,
          normalMax: t.highVoltageV,
          unit: 'V',
          condition: 'المحرك يدور (شحن)',
        ))
        ..add(SensorReferenceRange(
          sensorKey: sensorKey,
          source: source,
          normalMin: t.lowBatteryRestingV,
          unit: 'V',
          condition: 'المحرك متوقف (سكون)',
          note: 'لا يُحكم على البطارية من قراءة واحدة.',
        ));
    case HealthSensorKeys.fuelLevel:
      out.add(SensorReferenceRange(
        sensorKey: sensorKey,
        source: source == 'generic' ? 'user' : source,
        normalMin: t.lowFuelPct,
        unit: '%',
        note: 'حد منخفض تضبطه أنت؛ حرج عند '
            '${t.criticalFuelPct.toStringAsFixed(0)}٪.',
      ));
    case HealthSensorKeys.stft:
    case HealthSensorKeys.ltft:
    case HealthSensorKeys.stft2:
    case HealthSensorKeys.ltft2:
      out.add(SensorReferenceRange(
        sensorKey: sensorKey,
        source: 'generic',
        normalMin: -10,
        normalMax: 10,
        unit: '%',
        condition: 'المحرك ساخن، خمول أو سير مستقر',
        note: 'تتجاوز ±10٪ لحظياً عند التسارع والتباطؤ دون أن يعني ذلك خللاً.',
      ));
    case HealthSensorKeys.rpm:
      out.add(SensorReferenceRange(
        sensorKey: sensorKey,
        source: source,
        normalMax: t.overRevRpm,
        unit: 'RPM',
        note: 'خمول الساخن عادةً أقل من ${t.highIdleRpm.toStringAsFixed(0)} '
            'د/د؛ الخمول الطبيعي يختلف بين المحركات.',
      ));
  }
  out.addAll(aiRanges.where((range) => range.sensorKey == sensorKey));
  final item = baseline;
  if (item != null &&
      item.sensorKey == sensorKey &&
      item.referenceStdDev != null &&
      item.sampleCount >= 30) {
    final sd = item.referenceStdDev!;
    out.add(SensorReferenceRange(
      sensorKey: sensorKey,
      source: 'baseline',
      normalMin: item.referenceMean - 2 * sd,
      normalMax: item.referenceMean + 2 * sd,
      unit: unit,
      condition: item.condition.label,
      note: 'من ${item.sampleCount} قراءة على ${item.distinctDays} أيام.',
    ));
  }
  return out;
}
