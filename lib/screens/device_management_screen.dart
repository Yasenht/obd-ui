import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../ble_obd_service.dart';
import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';
import 'vehicle_connection_card.dart';

/// شاشة إدارة الجهاز (§16.10): اتصال Bluetooth، الاتصال بالمركبة وكشف
/// البروتوكول وأدواته (فيرموير 5.2.0)، هوية الفيرموير وقدراته، تواصل الجهاز
/// مع المركبة، إحصاءات الرابط، وسجل الاتصال الأخير.
///
/// حالة Bluetooth منفصلة عن حالة التواصل مع المركبة: قد يكون الجهاز متصلاً
/// بالهاتف بينما ECU لا تستجيب (المفتاح مطفأ مثلاً).
class DeviceManagementScreen extends StatefulWidget {
  const DeviceManagementScreen({super.key});

  @override
  State<DeviceManagementScreen> createState() => _DeviceManagementScreenState();
}

class _DeviceManagementScreenState extends State<DeviceManagementScreen> {
  bool _refreshing = false;
  bool _reconnecting = false;

  void _snack(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refreshStatus() async {
    final c = context.controller;
    final before = c.deviceStatus?.receivedAt;
    setState(() => _refreshing = true);
    await c.refreshDeviceStatus();
    if (!mounted) return;
    setState(() => _refreshing = false);
    final after = c.deviceStatus?.receivedAt;
    _snack(after != null && after != before
        ? 'تم تحديث حالة الجهاز (STAT?).'
        : c.firmwareV2
            ? 'لم يصل رد صالح على STAT? — راجع سجل الاتصال.'
            : 'حالة الجهاز (STAT?) تتطلب فيرموير بروتوكول v2.');
  }

  Future<void> _reconnect() async {
    final c = context.controller;
    setState(() => _reconnecting = true);
    final ok = await c.reconnectLastDevice();
    if (!mounted) return;
    setState(() => _reconnecting = false);
    _snack(ok
        ? 'تم الاتصال بآخر جهاز معروف.'
        : (c.error ?? 'تعذر الاتصال بآخر جهاز معروف.'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final showLegacy = c.firmwareInfo != null && !c.firmwareV2;
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الجهاز'),
        actions: [
          IconButton(
            tooltip: 'تحديث حالة الجهاز',
            onPressed: c.connected && !_refreshing ? _refreshStatus : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: kScreenPadding,
        children: [
          if (c.error != null) ...[
            ErrorBanner(message: c.error!, onDismiss: c.clearError),
            const SizedBox(height: 12),
          ],
          if (showLegacy) ...[
            const LegacyFirmwareNotice(),
            const SizedBox(height: 12),
          ],
          _BluetoothCard(
            reconnecting: _reconnecting,
            onReconnect: _reconnect,
          ),
          const _DeviceScanCard(),
          const VehicleConnectionCard(),
          const _FirmwareCard(),
          _VehicleCommCard(
            refreshing: _refreshing,
            onRefresh: _refreshStatus,
          ),
          const _LinkStatsCard(),
          const _CommLogCard(),
        ],
      ),
    );
  }
}

// ============================================================
// Bluetooth: الحالة، الجهاز، آخر جهاز معروف
// ============================================================

class _BluetoothCard extends StatelessWidget {
  const _BluetoothCard({required this.reconnecting, required this.onReconnect});

  final bool reconnecting;
  final VoidCallback onReconnect;

  static String _adapterLabel(BluetoothAdapterState state) => switch (state) {
        BluetoothAdapterState.on => 'يعمل',
        BluetoothAdapterState.off => 'مطفأ',
        BluetoothAdapterState.turningOn => 'جارٍ التشغيل',
        BluetoothAdapterState.turningOff => 'جارٍ الإيقاف',
        BluetoothAdapterState.unauthorized => 'بلا إذن',
        BluetoothAdapterState.unavailable => 'غير متاح على هذا الجهاز',
        _ => 'غير معروف',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final ble = c.bleService;
    final adapter = ble.adapterState;
    final device = ble.connectedDevice;
    final connectedAt = ble.connectedAt;
    final lastId = ble.lastDeviceId;
    final transitioning = c.status == ObdConnectionStatus.connecting ||
        c.status == ObdConnectionStatus.reconnecting ||
        c.status == ObdConnectionStatus.scanning;
    final canReconnect =
        !c.connected && !c.busy && !transitioning && lastId != null;

    return DiagCard(
      title: 'اتصال Bluetooth',
      subtitle: c.statusLabel,
      icon: Icons.bluetooth_rounded,
      iconColor: StatusPill.colorOf(c.status, context),
      trailing: StatusPill(status: c.status, compact: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // حالة تتطلب إجراء من المستخدم: شرح واضح + زر استرداد.
          if (adapter == BluetoothAdapterState.off) ...[
            DiagNotice(
              title: 'Bluetooth مطفأ',
              icon: Icons.bluetooth_disabled_rounded,
              color: AppColors.warning,
              message: 'شغّل Bluetooth في هاتفك ثم ابحث عن جهاز التشخيص.',
              action: TextButton.icon(
                onPressed: c.busy ? null : c.scan,
                icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
                label: const Text('البحث بعد التشغيل'),
              ),
            ),
            const SizedBox(height: AppSpace.sm + 2),
          ] else if (adapter == BluetoothAdapterState.unauthorized) ...[
            DiagNotice(
              title: 'إذن Bluetooth مطلوب',
              icon: Icons.lock_outline_rounded,
              color: AppColors.warning,
              message: 'يحتاج التطبيق إذن الأجهزة القريبة للبحث عن جهاز '
                  'التشخيص والاتصال به. لا يُستخدم الإذن لأي غرض آخر.',
              action: TextButton.icon(
                onPressed: () async {
                  try {
                    await ble.requestPermissions();
                  } catch (_) {
                    // الرفض يظهر في حالة المحوّل والرسالة أعلاه.
                  }
                },
                icon: const Icon(Icons.verified_user_outlined, size: 18),
                label: const Text('منح الإذن'),
              ),
            ),
            const SizedBox(height: AppSpace.sm + 2),
          ] else if (adapter == BluetoothAdapterState.unavailable) ...[
            const DiagNotice(
              title: 'Bluetooth غير متاح',
              icon: Icons.block_rounded,
              message: 'هذا الجهاز لا يدعم Bluetooth منخفض الطاقة (BLE) '
                  'اللازم للاتصال بجهاز التشخيص.',
            ),
            const SizedBox(height: AppSpace.sm + 2),
          ],
          DiagInfoRow(
            label: 'محوّل Bluetooth',
            value: _adapterLabel(adapter),
            valueColor: adapter == BluetoothAdapterState.on
                ? null
                : adapter == BluetoothAdapterState.unknown
                    ? palette.textMuted
                    : AppColors.warning,
          ),
          if (c.connected && device != null) ...[
            DiagInfoRow(label: 'الجهاز المتصل', value: c.connectedDeviceName),
            DiagInfoRow(
              label: 'المعرّف',
              value: device.remoteId.toString(),
              ltr: true,
            ),
            if (connectedAt != null)
              DiagInfoRow(
                label: 'متصل منذ',
                value: formatRecordTime(connectedAt.toLocal()),
              ),
          ],
          DiagInfoRow(
            label: 'آخر جهاز معروف',
            value: c.lastKnownDeviceName?.isNotEmpty == true
                ? c.lastKnownDeviceName!
                : lastId ?? 'لا يوجد',
            valueColor: lastId == null ? palette.textMuted : null,
            note: lastId != null && c.lastKnownDeviceName?.isNotEmpty == true
                ? lastId
                : null,
          ),
          const SizedBox(height: 6),
          if (c.connected)
            SizedBox(
              height: AppSizes.minTouchTarget,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.error,
                  side: BorderSide(color: palette.error.withValues(alpha: 0.5)),
                ),
                onPressed: c.busy || c.comprehensiveScanning
                    ? null
                    : () async {
                        if (await confirmDisconnect(context)) c.disconnect();
                      },
                icon: const Icon(Icons.power_settings_new_rounded, size: 19),
                label: const Text('فصل الجهاز'),
              ),
            )
          else
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: canReconnect && !reconnecting ? onReconnect : null,
                icon: reconnecting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.settings_backup_restore_rounded,
                        size: 19),
                label: Text(lastId == null
                    ? 'لا يوجد جهاز سابق لإعادة الاتصال'
                    : 'إعادة الاتصال بآخر جهاز'),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// البحث عن الأجهزة والاتصال
// ============================================================

class _DeviceScanCard extends StatelessWidget {
  const _DeviceScanCard();

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final scanning = c.status == ObdConnectionStatus.scanning;
    // الأجهزة التي تعلن خدمة Freematics أولاً، ثم الأقوى إشارة.
    final devices = c.devices.toList()
      ..sort((a, b) {
        final fa = a.isLikelyFreematics ? 0 : 1;
        final fb = b.isLikelyFreematics ? 0 : 1;
        if (fa != fb) return fa.compareTo(fb);
        return b.rssi.compareTo(a.rssi);
      });

    return DiagCard(
      title: 'البحث عن جهاز والاتصال',
      subtitle: 'أجهزة BLE القريبة — أجهزة Freematics المحتملة تظهر أولاً.',
      icon: Icons.bluetooth_searching_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed:
                  c.busy || scanning || c.connected ? null : () => c.scan(),
              icon: scanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search_rounded, size: 19),
              label: Text(scanning ? 'جارٍ البحث...' : 'البحث عن الأجهزة'),
            ),
          ),
          if (c.connected) ...[
            const SizedBox(height: 8),
            Text(
              'افصل الجهاز الحالي للاتصال بجهاز آخر.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
          const SizedBox(height: 10),
          if (devices.isEmpty)
            scanning
                ? Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: AppSpace.sm + 2),
                    child: Center(
                      child: ScanPulse(
                        icon: Icons.bluetooth_searching_rounded,
                        color: palette.onPrimary,
                        size: 80,
                        semanticsLabel: 'جارٍ البحث عن أجهزة التشخيص القريبة',
                      ),
                    ),
                  )
                : const EmptyState(
                    compact: true,
                    icon: Icons.bluetooth_searching_rounded,
                    title: 'لا أجهزة مكتشفة',
                    message: 'اضغط «البحث عن الأجهزة» مع تشغيل جهاز '
                        'Freematics وBluetooth ومنح الأذونات.',
                  )
          else
            for (final device in devices)
              MotionEntrance(
                key: ValueKey('device-${device.id}'),
                child: _DeviceTile(
                  device: device,
                  enabled: !c.busy && !c.connected,
                  onConnect: () => c.connect(device),
                ),
              ),
        ],
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.enabled,
    required this.onConnect,
  });

  final DiscoveredObdDevice device;
  final bool enabled;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final likely = device.isLikelyFreematics;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(
            color: likely
                ? palette.onPrimary.withValues(alpha: 0.45)
                : palette.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              likely ? Icons.memory_rounded : Icons.bluetooth_rounded,
              size: 20,
              color: likely ? palette.onPrimary : palette.textMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  Text(
                    device.id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      fontFamily: 'monospace',
                      color: palette.textMuted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      DiagTag(
                        label: 'الإشارة ${device.rssi} dBm',
                        color: palette.textMuted,
                        icon: Icons.signal_cellular_alt_rounded,
                      ),
                      if (likely)
                        DiagTag(
                          label: 'Freematics محتمل',
                          color: palette.onPrimary,
                          icon: Icons.verified_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            TextButton(
              onPressed: enabled ? onConnect : null,
              child: const Text('اتصال'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// الفيرموير وقدراته
// ============================================================

class _FirmwareCard extends StatelessWidget {
  const _FirmwareCard();

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final info = c.firmwareInfo;

    String yesNo(bool value) => value ? 'مدعوم' : 'غير مدعوم';
    String joined(Set<String> values) {
      if (values.isEmpty) return '—';
      final list = values.toList()..sort();
      return list.join(', ');
    }

    if (info == null) {
      return DiagCard(
        title: 'الفيرموير',
        icon: Icons.memory_rounded,
        child: Text(
          c.connected
              ? 'لم يُتعرّف على الفيرموير بعد (VER?/CAP?).'
              : 'اتصل بالجهاز لقراءة إصدار الفيرموير وقدراته.',
          style: TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted),
        ),
      );
    }

    final capabilityKeys = info.capabilities.keys.toList()..sort();
    return DiagCard(
      title: 'الفيرموير',
      subtitle: info.displayVersion,
      icon: Icons.memory_rounded,
      iconColor: info.isLegacy ? AppColors.warning : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DiagInfoRow(
            label: 'الاسم',
            value: info.name ?? (info.isLegacy ? 'فيرموير v1' : '—'),
            ltr: info.name != null,
          ),
          DiagInfoRow(
            label: 'الإصدار',
            value: info.version ?? '—',
            ltr: info.version != null,
          ),
          DiagInfoRow(
            label: 'إصدار بروتوكول BLE',
            value: 'v${info.protocolVersion}',
            ltr: true,
          ),
          DiagInfoRow(
            label: 'البناء',
            value: info.build ?? '—',
            ltr: info.build != null,
          ),
          if (info.rawVersion.isNotEmpty)
            DiagInfoRow(label: 'رد VER?', value: info.rawVersion, ltr: true),
          const Divider(height: 18),
          Text(
            'القدرات',
            style: TextStyle(
              fontSize: AppFontSize.bodySmall,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 8),
          if (info.isLegacy)
            Text(
              'فيرموير v1 لا يجيب على VER?/CAP? — لا تمرير OBD ولا ترويسات '
              'ولا UDS.',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            )
          else ...[
            DiagInfoRow(
              label: 'تمرير OBD',
              value: yesNo(info.supportsObdPassthrough),
            ),
            DiagInfoRow(
              label: 'أوضاع OBD المدعومة',
              value: joined(info.obdModes),
              ltr: info.obdModes.isNotEmpty,
            ),
            DiagInfoRow(
              label: 'الترويسات (OBDH)',
              value: yesNo(info.supportsHeaders),
              note: 'لازمة لاكتشاف وحدات التحكم وربط الأكواد بها.',
            ),
            DiagInfoRow(
              label: 'UDS (قراءة فقط)',
              value: yesNo(info.supportsUds),
            ),
            if (info.udsServices.isNotEmpty)
              DiagInfoRow(
                label: 'خدمات UDS',
                value: joined(info.udsServices),
                ltr: true,
              ),
            DiagInfoRow(
              label: 'وسوم الأوامر (TAGS)',
              value: yesNo(info.supportsTags),
            ),
            DiagInfoRow(
              label: 'الأوامر',
              value: joined(info.commands),
              ltr: info.commands.isNotEmpty,
            ),
            if (capabilityKeys.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'رد CAP? كما ورد',
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  fontWeight: FontWeight.w700,
                  color: palette.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Table(
                columnWidths: const {
                  0: IntrinsicColumnWidth(),
                  1: FlexColumnWidth(),
                },
                children: [
                  for (final key in capabilityKeys)
                    TableRow(children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                            end: 12, bottom: 4),
                        child: Text(
                          key,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          info.capabilities[key] ?? '',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            fontFamily: 'monospace',
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ]),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ============================================================
// التواصل مع المركبة وحالة الجهاز (STAT?)
// ============================================================

class _VehicleCommCard extends StatelessWidget {
  const _VehicleCommCard({required this.refreshing, required this.onRefresh});

  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final status = c.deviceStatus;
    final scan = c.lastScanResult;
    final linkColor = switch (c.vehicleLink) {
      VehicleLinkState.active => palette.healthy,
      VehicleLinkState.noResponse ||
      VehicleLinkState.standby =>
        AppColors.warning,
      VehicleLinkState.unknown => palette.textMuted,
    };

    String count(int? value) => value == null ? 'غير معروف' : '$value';

    return DiagCard(
      title: 'التواصل مع المركبة',
      subtitle: 'منفصل عن اتصال Bluetooth: قد يتصل الجهاز بالهاتف بينما لا '
          'تستجيب وحدات التحكم.',
      icon: Icons.cable_rounded,
      iconColor: linkColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DiagTag(
              label: c.vehicleLink.label,
              color: linkColor,
              icon: Icons.directions_car_rounded,
            ),
          ),
          const SizedBox(height: 10),
          if (status == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                !c.connected
                    ? 'اتصل بالجهاز لقراءة حالته.'
                    : c.firmwareV2
                        ? 'لم تصل حالة الجهاز (STAT?) بعد.'
                        : 'حالة الجهاز (STAT?) متاحة فقط في فيرموير v2.',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            )
          else ...[
            DiagInfoRow(
              label: 'آخر تحديث',
              value: formatDiagAgo(status.receivedAt),
            ),
            DiagInfoRow(
              label: 'OBD جاهز',
              value: formatDiagFlag(status.obdReady),
            ),
            DiagInfoRow(
              label: 'وضع الاستعداد',
              value: formatDiagFlag(status.standby),
            ),
            DiagInfoRow(label: 'GPS', value: formatDiagFlag(status.gpsReady)),
            DiagInfoRow(
              label: 'حساس الحركة (MEMS)',
              value: formatDiagFlag(status.memsReady),
            ),
            DiagInfoRow(
              label: 'التخزين',
              value: formatDiagFlag(status.storageReady),
            ),
            DiagInfoRow(
              label: 'الجهد (مقاس بالجهاز)',
              value: status.voltage == null
                  ? 'غير معروف'
                  : '${status.voltage!.toStringAsFixed(2)} V',
              note: 'مقاس بالجهاز نفسه، وليس جهد وحدة التحكم (PID 42).',
            ),
            DiagInfoRow(
              label: 'مدة تشغيل الجهاز',
              value: status.uptimeMs == null
                  ? 'غير معروف'
                  : formatDiagUptime(status.uptimeMs!),
            ),
            DiagInfoRow(label: 'أخطاء OBD', value: count(status.obdErrors)),
            DiagInfoRow(label: 'مهلات OBD', value: count(status.obdTimeouts)),
            DiagInfoRow(
              label: 'VIN معروف للجهاز',
              value: formatDiagFlag(status.vinKnown),
            ),
          ],
          const Divider(height: 18),
          DiagInfoRow(
            label: 'بروتوكول المركبة',
            value: scan?.protocol?.isNotEmpty == true
                ? scan!.protocol!
                : 'غير محدد — أجرِ فحصاً شاملاً',
            ltr: scan?.protocol?.isNotEmpty == true,
          ),
          DiagInfoRow(
            label: 'وحدات التحكم',
            value: scan == null
                ? 'لا بيانات — أجرِ فحصاً شاملاً'
                : scan.ecus.isEmpty
                    ? 'لم تستجب وحدات في آخر فحص'
                    : '${scan.ecus.length} وحدة: '
                        '${scan.ecus.map((e) => e.id).join(', ')}',
            note: scan == null
                ? null
                : 'من فحص ${formatRecordTime(scan.completedAt.toLocal())}',
          ),
          DiagInfoRow(
            label: 'MTU',
            value: c.bleMtu == null ? 'غير معروف' : '${c.bleMtu} بايت',
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: c.connected && !refreshing ? onRefresh : null,
              icon: refreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded, size: 19),
              label: const Text('تحديث حالة الجهاز (STAT?)'),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// إحصاءات الرابط
// ============================================================

class _LinkStatsCard extends StatelessWidget {
  const _LinkStatsCard();

  // يتغيّر مع كل أمر، فيتابع السجل الفني مباشرة.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: context.controller.debugLogChanges,
        builder: (context, _) => _card(context),
      );

  Widget _card(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final stats = c.linkStats;
    final latency = stats.averageLatencyMs;
    return DiagCard(
      title: 'إحصاءات الرابط',
      subtitle: 'منذ تشغيل التطبيق.',
      icon: Icons.query_stats_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DiagInfoRow(label: 'أوامر مُرسلة', value: '${stats.commandsSent}'),
          DiagInfoRow(label: 'ردود', value: '${stats.responses}'),
          DiagInfoRow(
            label: 'مهلات',
            value: '${stats.timeouts}',
            valueColor: stats.timeouts > 0 ? AppColors.warning : null,
          ),
          DiagInfoRow(
            label: 'أخطاء',
            value: '${stats.errors}',
            valueColor: stats.errors > 0 ? AppColors.error : null,
          ),
          DiagInfoRow(
            label: 'ردود متأخرة مُهملة',
            value: '${stats.staleDiscarded}',
          ),
          DiagInfoRow(label: 'إعادات اتصال', value: '${stats.reconnects}'),
          DiagInfoRow(
            label: 'أوامر مرفوضة (انشغال)',
            value: '${stats.rejectedBusy}',
          ),
          DiagInfoRow(
            label: 'متوسط زمن الرد',
            value: latency == null
                ? 'لا ردود بعد'
                : '${latency.toStringAsFixed(0)} ms',
            ltr: latency != null,
          ),
          DiagInfoRow(
            label: 'آخر رد',
            value: stats.lastResponseAt == null
                ? 'لا ردود بعد'
                : formatDiagAgo(stats.lastResponseAt!),
          ),
          DiagInfoRow(
            label: 'آخر خطأ',
            value: stats.lastError ?? 'لا أخطاء',
            valueColor:
                stats.lastError == null ? palette.textMuted : AppColors.error,
            note: stats.lastErrorAt == null
                ? null
                : formatRecordTime(stats.lastErrorAt!.toLocal()),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// سجل الاتصال الأخير
// ============================================================

class _CommLogCard extends StatelessWidget {
  const _CommLogCard();

  static const int _limit = 30;

  // يتغيّر مع كل أمر، فيتابع السجل الفني مباشرة.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: context.controller.debugLogChanges,
        builder: (context, _) => _card(context),
      );

  Widget _card(BuildContext context) {
    final AppController c = context.controller;
    final palette = Palette.of(context);
    final all = c.debugLogs;
    final recent = all.length > _limit ? all.sublist(all.length - _limit) : all;
    final text = recent.reversed.join('\n');

    return DiagCard(
      title: 'سجل الاتصال الأخير',
      subtitle: 'آخر ${recent.length} رسالة (الأحدث أولاً).',
      icon: Icons.terminal_rounded,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'نسخ السجل',
            visualDensity: VisualDensity.compact,
            onPressed: recent.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                          const SnackBar(content: Text('تم نسخ السجل')));
                  },
            icon: const Icon(Icons.copy_rounded, size: 18),
          ),
          IconButton(
            tooltip: 'مسح السجل',
            visualDensity: VisualDensity.compact,
            onPressed: all.isEmpty ? null : c.clearDebugLogs,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
          ),
        ],
      ),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 260),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: recent.isEmpty
            ? Text(
                'لا رسائل بعد. ابحث عن جهاز واتصل به.',
                style: TextStyle(
                    color: palette.textMuted, fontSize: AppFontSize.caption),
              )
            : SingleChildScrollView(
                child: SelectableText(
                  text,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: AppFontSize.micro,
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
      ),
    );
  }
}
