import '../models/maintenance_plan.dart' show formatMaintenanceKm;
import '../models/odometer.dart';
import 'user_last_active_tracker.dart' show WelcomeBackPolicy;

/// ما يعرفه التطبيق فعلاً لحظة العودة. الغائب يبقى null ولا يُذكر.
class WelcomeBackContext {
  const WelcomeBackContext({
    required this.inactiveFor,
    this.variation = 0,
    this.userName,
    this.vehicleName,
    this.odometer,
    this.automaticOdometer = false,
    this.recordedTripKm = 0,
    this.pendingTripKm = 0,
    this.overdueMaintenance = 0,
    this.upcomingMaintenance = 0,
    this.vehicleSpecsMissing = false,
  });

  final Duration inactiveFor;
  final int variation;

  /// اسم المستخدم إن وُجد (لا يحفظ التطبيق اسماً للمستخدم حالياً).
  final String? userName;

  /// null = لا مركبة مختارة.
  final String? vehicleName;
  final OdometerReading? odometer;

  /// العداد يتحدّث تلقائياً بموثوقية (ECU أو رحلات حديثة): لا يُطلب إدخاله.
  final bool automaticOdometer;

  /// مسافة الرحلات المسجّلة منذ آخر نشاط.
  final double recordedTripKm;

  /// مسافة رحلات تنتظر أول قراءة للعداد.
  final double pendingTripKm;
  final int overdueMaintenance;
  final int upcomingMaintenance;
  final bool vehicleSpecsMissing;
}

enum WelcomeBackScenario {
  noVehicle,
  overdueMaintenance,
  upcomingMaintenance,
  missingOdometer,
  automaticOdometer,
  longAbsence,
  missingSpecs,
  general,
}

class WelcomeBackMessage {
  const WelcomeBackMessage({
    required this.scenario,
    required this.title,
    required this.body,
    required this.asksForOdometer,
  });

  final WelcomeBackScenario scenario;
  final String title;
  final String body;

  /// تحديث العداد هو الإجراء المقترح (زر بارز).
  final bool asksForOdometer;
}

/// رسائل العودة من قوالب جاهزة (بلا طلبات ذكاء اصطناعي) بحسب حالة المركبة.
class WelcomeBackMessageService {
  const WelcomeBackMessageService();

  WelcomeBackScenario scenarioOf(WelcomeBackContext c) {
    if (c.vehicleName == null) return WelcomeBackScenario.noVehicle;
    if (c.overdueMaintenance > 0) return WelcomeBackScenario.overdueMaintenance;
    if (c.upcomingMaintenance > 0) {
      return WelcomeBackScenario.upcomingMaintenance;
    }
    if (c.odometer == null) return WelcomeBackScenario.missingOdometer;
    if (c.automaticOdometer) return WelcomeBackScenario.automaticOdometer;
    if (c.inactiveFor >= WelcomeBackPolicy.longAbsence) {
      return WelcomeBackScenario.longAbsence;
    }
    if (c.vehicleSpecsMissing) return WelcomeBackScenario.missingSpecs;
    return WelcomeBackScenario.general;
  }

  WelcomeBackMessage compose(WelcomeBackContext c, {required bool english}) {
    final scenario = scenarioOf(c);
    final titles = english ? _titlesEn(c) : _titlesAr(c);
    final bodies = english ? _bodiesEn(scenario, c) : _bodiesAr(scenario, c);
    final i = c.variation.abs();
    return WelcomeBackMessage(
      scenario: scenario,
      title: titles[i % titles.length],
      body: bodies[i % bodies.length],
      asksForOdometer: !c.automaticOdometer &&
          scenario != WelcomeBackScenario.noVehicle &&
          scenario != WelcomeBackScenario.missingSpecs,
    );
  }

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  // ---- العربية ----

  List<String> _titlesAr(WelcomeBackContext c) {
    final name = _clean(c.userName);
    return name == null
        ? const [
            'خيرك غايب؟ اشتقنالك!',
            'مرحبتين بيك من جديد',
            'نوّرت DriveScope',
          ]
        : ['خيرك غايب يا $name؟ اشتقنالك!', 'مرحبتين بيك يا $name'];
  }

  List<String> _bodiesAr(WelcomeBackScenario scenario, WelcomeBackContext c) {
    final car = _clean(c.vehicleName) ?? 'سيارتك';
    final odometer = c.automaticOdometer
        ? 'عدادها محدّث تلقائياً.'
        : 'حدّث عداد المشي باش تكون المواعيد دقيقة.';
    switch (scenario) {
      case WelcomeBackScenario.noVehicle:
        return const [
          'اختر سيارتك باش نقدروا نتابعوا حالتها ومواعيد صيانتها.',
        ];
      case WelcomeBackScenario.overdueMaintenance:
        final items = _itemsAr(c.overdueMaintenance);
        return [
          'على $car $items فات موعدها. $odometer',
          'صيانة $car تستنى فيك: $items فات موعدها. $odometer',
        ];
      case WelcomeBackScenario.upcomingMaintenance:
        final items = _itemsAr(c.upcomingMaintenance);
        return [
          'على $car $items قرّب موعدها. $odometer',
          'قبل ما تطلع بـ$car: $items قرّب موعدها. $odometer',
        ];
      case WelcomeBackScenario.missingOdometer:
        final pending = c.pendingTripKm >= 1
            ? ' عندنا ${_km(c.pendingTripKm)} كم من رحلاتك تستنى فيها.'
            : '';
        return [
          'ما عندناش قراءة لعداد $car. سجّلها مرة وحدة، وبعدها نزيدوا '
              'رحلاتك تلقائياً.$pending',
        ];
      case WelcomeBackScenario.automaticOdometer:
        return [
          if (c.recordedTripKm >= 1)
            'سجّلنا ${_km(c.recordedTripKm)} كم من رحلات $car، والعداد '
                'محدّث تلقائياً.',
          'عداد $car محدّث تلقائياً. لو تغيّرت أي بيانات ثانية، حدّثها '
              'من هنا.',
        ];
      case WelcomeBackScenario.longAbsence:
        return [
          'فرحنا برجوعك. خلّينا نتأكدوا إن بيانات $car وسجل صيانتها محدّثة.',
          'لنا مدة ما شفناكش. شن آخر قراءة لعداد $car؟ حدّثها باش '
              'نتابعوا صيانتها بدقة.',
        ];
      case WelcomeBackScenario.missingSpecs:
        return [
          'كمّل مواصفات $car (المحرك والوقود) باش تكون نتائج الفحص أوضح.',
        ];
      case WelcomeBackScenario.general:
        return [
          'لو عندك أي تحديثات جديدة على $car، حدّث بياناتها، وخاصة عداد '
              'المشي، باش نقدروا نتابعوا حالتها ومواعيد صيانتها بدقة.',
          'سقت $car في الأيام هذي؟ لو عندك قراءة جديدة للعداد، حدّثها.',
        ];
    }
  }

  static String _itemsAr(int n) => n == 1
      ? 'صيانة وحدة'
      : n == 2
          ? 'صيانتين'
          : n <= 10
              ? '$n صيانات'
              : '$n صيانة';

  // ---- English ----

  List<String> _titlesEn(WelcomeBackContext c) {
    final name = _clean(c.userName);
    return name == null
        ? const [
            "Welcome back! We've missed you.",
            'Good to see you again',
            'Welcome back',
          ]
        : ["Welcome back, $name! We've missed you.", 'Good to see you, $name'];
  }

  List<String> _bodiesEn(WelcomeBackScenario scenario, WelcomeBackContext c) {
    final car = _clean(c.vehicleName) ?? 'your vehicle';
    final odometer = c.automaticOdometer
        ? 'Its odometer is up to date.'
        : 'Update the odometer to keep reminders accurate.';
    String items(int n) => n == 1 ? '1 service' : '$n services';
    switch (scenario) {
      case WelcomeBackScenario.noVehicle:
        return const [
          'Choose your vehicle so we can follow its condition and maintenance.',
        ];
      case WelcomeBackScenario.overdueMaintenance:
        return [
          '$car has ${items(c.overdueMaintenance)} overdue. $odometer',
        ];
      case WelcomeBackScenario.upcomingMaintenance:
        return [
          '$car has ${items(c.upcomingMaintenance)} coming up. $odometer',
        ];
      case WelcomeBackScenario.missingOdometer:
        final pending = c.pendingTripKm >= 1
            ? ' ${_km(c.pendingTripKm)} km of recorded trips are waiting.'
            : '';
        return [
          'We have no odometer reading for $car. Enter it once and we add '
              'your trips automatically.$pending',
        ];
      case WelcomeBackScenario.automaticOdometer:
        return [
          if (c.recordedTripKm >= 1)
            'We recorded ${_km(c.recordedTripKm)} km of trips for $car, and '
                'the odometer is up to date.',
          'The odometer of $car is up to date. If anything else changed, '
              'update it here.',
        ];
      case WelcomeBackScenario.longAbsence:
        return [
          "Let's make sure the information and maintenance records of $car "
              'are up to date.',
        ];
      case WelcomeBackScenario.missingSpecs:
        return [
          'Complete the specs of $car (engine and fuel) for clearer results.',
        ];
      case WelcomeBackScenario.general:
        return [
          'Has anything changed with $car? Keep its details and odometer up '
              'to date for accurate monitoring and reminders.',
          'Have you driven $car recently? Update the odometer if you have a '
              'new reading.',
        ];
    }
  }

  static String _km(double km) => formatMaintenanceKm(km);
}
