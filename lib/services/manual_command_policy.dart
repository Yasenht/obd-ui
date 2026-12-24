/// ما يُسمح بإرساله من المنفذ اليدوي في الإعدادات (تقرير التدقيق: DS-05).
///
/// القاعدة: قراءة فقط، وكل ما ليس في القائمة ممنوع. أوامر المسح والضبط
/// (`DTCCLR`، `RESET`، `OFF`، `WPWD?`، `APN=`، `PROTO=`...) لا تمر من هنا
/// لأي حساب: لكل منها إن لزم مسار محروس في التطبيق.
library;

import '../models/fleet.dart';

abstract final class ManualCommandPolicy {
  static const Map<FleetPermission, Set<String>> _readOnly = {
    // حالة الجهاز نفسه.
    FleetPermission.runDiagnostics: {
      'UPTIME', 'TICK', 'ON?', 'FS', 'RSSI', 'NET_OP', 'NET_IP', //
      'NET_PACKET', 'NET_DATA', 'NET_RATE', 'VER?', 'CAP?', 'STAT?',
      'PROTO?', 'PROTOS?', 'DET?', 'DETLOG?', 'VIN',
    },
    FleetPermission.viewLiveData: {'BATT', 'TEMP', 'ACC', 'GYRO', 'GF', 'SPD'},
    // موقع السيارة صلاحية حساسة مستقلة.
    FleetPermission.viewRoutes: {'LAT', 'LNG', 'ALT', 'SAT', 'CRS'},
    FleetPermission.readDtc: {
      '02', '2', '03', '3', 'DTC?', 'DTCS?', 'DTCS>', //
    },
  };

  static final RegExp _livePid = RegExp(r'^01[0-9A-F]{2}$');

  /// الصلاحية اللازمة لأمر مُطبَّع (أحرف كبيرة بلا فراغات)، أو null إن كان
  /// الأمر ممنوعاً من المنفذ اليدوي.
  static FleetPermission? permissionFor(String command) {
    if (_livePid.hasMatch(command)) return FleetPermission.viewLiveData;
    for (final entry in _readOnly.entries) {
      if (entry.value.contains(command)) return entry.key;
    }
    return null;
  }

  /// سبب المنع، مع المسار الصحيح للأمر إن وُجد.
  static String deniedMessage(String command) => command == 'DTCCLR'
      ? 'مسح الأكواد غير متاح من المنفذ اليدوي. استخدم زر المسح في «الفحص '
          'الشامل»: يتحقق من الصلاحية ومن توقف المركبة.'
      : 'هذا الأمر غير مسموح من المنفذ اليدوي. المنفذ للقراءة فقط (مثال: '
          '010C أو BATT)، ولا يغيّر إعدادات الجهاز ولا يعرض كلمات المرور.';
}
