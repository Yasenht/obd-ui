import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/vehicle_management.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import '../widgets/app_motion.dart';
import 'device_management_screen.dart';
import 'diagnostic_common.dart';
import 'diagnostic_scanner_screen.dart';
import 'fault_details_screen.dart';
import 'home_widgets/home_sections.dart';
import 'home_widgets/vehicle_overview.dart';
import 'main_shell.dart';
import 'vehicle_diagnostic_history_screen.dart';
import 'vehicle_health_record_screen.dart';
import '../services/vehicle_catalog.dart';
import '../services/vehicle_image_service.dart';
import '../widgets/vehicle_picker.dart';

/// إجراءات الفحص السريع المتاحة في الشاشة الرئيسية.
enum QuickScanAction { dtc, engineStatus, liveData, emissions, vehicleInfo }

/// الشاشة الأولى: الترحيب، الاتصال بالجهاز، الفحص السريع،
/// البحث اليدوي عن كود عطل، وملخص نتيجة آخر فحص.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.temporary = false});

  final bool temporary;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _dtcCodeController = TextEditingController();
  final FocusNode _dtcCodeFocus = FocusNode();
  bool _showAllDevices = false;

  /// نمط كود العطل القياسي في حقل الإدخال (حرف ثم 4 خانات).
  static final RegExp _dtcPattern =
      RegExp(r'^[PCBU][0-3][0-9A-F]{3}$', caseSensitive: false);

  @override
  void dispose() {
    _dtcCodeController.dispose();
    _dtcCodeFocus.dispose();
    super.dispose();
  }

  // ============================================================
  // إجراءات الشاشة
  // ============================================================

  Future<void> _runQuickAction(QuickScanAction action) async {
    final controller = context.controller;

    // كل الإجراءات (عدا الانتقال إلى البيانات الحية) تتطلب اتصالاً فعلياً.
    // لا نختلق نتيجة ناجحة بلا جهاز.
    if (action != QuickScanAction.liveData && !controller.connected) {
      showResultSheet(
        context,
        title: 'يلزم الاتصال أولاً',
        success: false,
        summary: 'اتصل بجهاز التشخيص OBD-II من قسم «الاتصال بجهاز التشخيص» '
            'قبل تنفيذ هذا الفحص.',
      );
      return;
    }

    switch (action) {
      case QuickScanAction.dtc:
        final raw = await controller.readDtc();
        if (!mounted) return;
        if (raw != null) {
          final codes = controller.dtcCodes;
          showResultSheet(
            context,
            title: 'فحص أكواد الأعطال',
            success: true,
            summary: codes.isEmpty
                ? 'لا توجد أكواد أعطال مسجلة في وحدة التحكم حالياً (وفق رد الجهاز الفعلي).'
                : 'عُثر على ${codes.length} ${codes.length == 1 ? 'كود عطل' : 'أكواد أعطال'}: '
                    '${codes.join('، ')}',
            raw: raw,
            note: codes.isEmpty
                ? null
                : 'افتح تبويب «الأعطال» لعرض التفاصيل ونسخ الأكواد.',
          );
        } else {
          showResultSheet(
            context,
            title: 'فحص أكواد الأعطال',
            success: false,
            summary:
                controller.error ?? 'فشل الفحص — راجع رسالة الخطأ في الشاشة.',
          );
        }
        break;

      case QuickScanAction.engineStatus:
        final reading =
            await controller.readPid(0x05, 'فحص حالة المحرك (حرارة التبريد)');
        if (!mounted) return;
        if (reading != null) {
          // جهد البطارية ضمن فحص الحالة — يُقرأ من الجهاز فعلاً فقط.
          final battery = await controller.readBattery();
          if (!mounted) return;
          showResultSheet(
            context,
            title: 'حالة المحرك',
            success: true,
            summary: [
              '${reading.label}: ${reading.displayValue}',
              if (battery != null) 'جهد البطارية: $battery V',
            ].join('\n'),
            raw: reading.raw,
            note: 'الحرارة خارج النطاق الطبيعي (~80-105°م) أو جهد بطارية '
                'أقل من ~12 فولت قد يدل على مشكلة — التأكيد يتطلب فحصاً فعلياً.',
          );
        } else {
          showResultSheet(
            context,
            title: 'حالة المحرك',
            success: false,
            summary: controller.error ?? 'فشل قراءة حالة المحرك.',
          );
        }
        break;

      case QuickScanAction.liveData:
        // تفعيل البث الحي وتمرير الشاشة إلى قسم البيانات الحية.
        if (controller.connected && !controller.liveEnabled) {
          controller.toggleLive(true);
        }
        HomeSections.scrollToLiveSection(context);
        break;

      case QuickScanAction.emissions:
        // جهوزية الانبعاثات: Mode-01 PID 01 (حالة MIL + عدد الأكواد).
        // يُفك عبر الكتالوج المحلي: مصباح العطل مدار/مطفأ وعدد الأكواد.
        final reading = await controller.readPid(
          0x01,
          'فحص جهوزية الانبعاثات (MIL وأكواد الأعطال)',
        );
        if (!mounted) return;
        if (reading != null) {
          showResultSheet(
            context,
            title: 'جهوزية الانبعاثات',
            success: true,
            summary: '${reading.label}: ${reading.displayValue}',
            raw: reading.raw,
            note: 'MIL مضاء يعني أن وحدة التحكم تحتفظ بأكواد أعطال — '
                'افتح تبويب «الأعطال» لعرض تفصيلها عبر خدمة التحليل.',
          );
        } else {
          showResultSheet(
            context,
            title: 'جهوزية الانبعاثات',
            success: false,
            summary: controller.error ?? 'فشل فحص جهوزية الانبعاثات.',
          );
        }
        break;

      case QuickScanAction.vehicleInfo:
        final vin = await controller.readVin();
        if (!mounted) return;
        if (vin != null) {
          showResultSheet(
            context,
            title: 'معلومات المركبة (VIN)',
            success: true,
            summary: vin,
            note: 'رقم الهيكل مُقروء من الجهاز مباشرة.',
          );
        } else {
          showResultSheet(
            context,
            title: 'معلومات المركبة (VIN)',
            success: false,
            summary: controller.error ?? 'فشل قراءة رقم الهيكل.',
          );
        }
        break;
    }
  }

  void _submitManualCode() {
    final text = _dtcCodeController.text.trim().toUpperCase();
    if (text.isEmpty) {
      _showValidationHint('أدخل كود العطل أولاً');
      return;
    }
    if (!_dtcPattern.hasMatch(text)) {
      _showValidationHint(
          'كود غير صالح: "$text". الصيغة القياسية: حرف (P/C/B/U) '
          'ثم 4 خانات.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FaultDetailsScreen(code: text),
      ),
    );
  }

  void _showValidationHint(String message) {
    // استخدام معلومة تحقق محلية — لا رسالة نجاح مزيّفة.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ============================================================
  // البناء
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    if (!widget.temporary) return _buildDashboard(context, controller, palette);

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.directions_car_rounded,
                  color: palette.onPrimary, size: 22),
              const SizedBox(width: 8),
              Text('DriveScope',
                  style: Theme.of(context).appBarTheme.titleTextStyle),
            ],
          ),
          actions: const [
            _HomeStatusIndicator(),
            SizedBox(width: 12),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: controller.scan,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: kScreenPadding,
            key: HomeSections.scrollKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildWelcome(context, controller),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('رحلة التشخيص',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                            'اتصل بالجهاز، اختر مركبتك، ثم ابدأ الفحص وراجع النتائج.',
                            style: TextStyle(color: palette.textMuted)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                                onPressed: () =>
                                    HomeSections.scrollToConnection(context),
                                icon: const Icon(Icons.bluetooth_rounded),
                                label: Text(controller.connected
                                    ? 'الجهاز متصل'
                                    : 'الاتصال')),
                            OutlinedButton.icon(
                                onPressed: () =>
                                    HomeSections.scrollToLiveSection(context),
                                icon: const Icon(Icons.speed_rounded),
                                label: const Text('البيانات الحية')),
                            OutlinedButton.icon(
                                onPressed: () => openFaultsTab(context),
                                icon: const Icon(Icons.fact_check_outlined),
                                label: const Text('النتائج والفحص')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (controller.error != null) ...[
                  const SizedBox(height: 12),
                  ErrorBanner(
                    message: controller.error!,
                    onDismiss: controller.clearError,
                  ),
                ],
                const SizedBox(height: 12),

                // قسم الاتصال (عُنوانه في كارت الاتصال نفسه).
                HomeSections.connectionCard(
                  context,
                  showAllDevices: _showAllDevices,
                  onToggleShowAll: () =>
                      setState(() => _showAllDevices = !_showAllDevices),
                ),
                const SizedBox(height: 20),

                // قسم معلومات المركبة: الماركة ثم الموديل ثم سنة الصنع،
                // ومركبات 2005 وما قبلها محجوبة عن كل الأوامر.
                SectionHeader(
                  title: 'معلومات المركبة',
                  subtitle: 'ماركة وموديل وسنة الصنع — لتحديد دعم الفحص',
                  icon: Icons.directions_car_rounded,
                ),
                const SizedBox(height: 10),
                _buildVehicleCard(context, controller),
                const SizedBox(height: 20),

                // قسم تفاصيل المركبة: بحث برقم الهيكل أو الاسم، ورقم
                // الهيكل (يُقرأ من الجهاز أو يُدخل يدوياً)، واسم المركبة،
                // وزر التسجيل في قاعدة بيانات الباك إند.
                SectionHeader(
                  title: 'تفاصيل المركبة',
                  subtitle:
                      'اسم المركبة ورقم الهيكل (VIN) — تُسجَّل في قاعدة البيانات',
                  icon: Icons.badge_rounded,
                ),
                const SizedBox(height: 10),
                const _VehicleDetailsCard(),
                const SizedBox(height: 20),

                liveDataSection(
                  context,
                  key: HomeSections.liveSectionKey,
                ),
                const SizedBox(height: 20),

                SectionHeader(
                  title: 'الفحص السريع',
                  subtitle: 'تنفّذ عمليات فحص بنقرة واحدة',
                  icon: Icons.bolt_rounded,
                ),
                const SizedBox(height: 10),
                _buildQuickScanGrid(context, controller),
                const SizedBox(height: 20),

                SectionHeader(
                  title: 'البحث عن عطل يدوياً',
                  subtitle: 'أدخل كود عطل قياسي لعرض تفاصيله',
                  icon: Icons.search_rounded,
                ),
                const SizedBox(height: 10),
                _buildManualCodeCard(context, controller),
                const SizedBox(height: 20),

                SectionHeader(
                  title: 'نتيجة آخر فحص تشخيصي',
                  subtitle: 'ملخص حالة السيارة حسب آخر قراءة فعلية',
                  icon: Icons.assessment_rounded,
                ),
                const SizedBox(height: 10),
                _buildResultsSummary(context, controller),
                const SizedBox(height: 20),

                SectionHeader(
                  title: 'التحليل الذكي لآخر رد',
                  subtitle: 'تحليل رد الجهاز عبر خدمة التحليل (API)',
                  icon: Icons.psychology_alt_rounded,
                ),
                const SizedBox(height: 10),
                _buildAnalysisCard(context, controller),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboard(
      BuildContext context, AppController controller, Palette palette) {
    final vehicle = controller.vehicleDetails;
    final connection = MotionEntrance(
        index: 1,
        child: HomeSections.connectionCard(context,
            showAllDevices: _showAllDevices,
            onToggleShowAll: () =>
                setState(() => _showAllDevices = !_showAllDevices),
            useScrollKey: false));
    return Scaffold(
      appBar: AppBar(
        title: const Text('DriveScope'),
        actions: [
          const _HomeStatusIndicator(),
          const HomeNotificationBell(),
          IconButton(
            tooltip: 'مؤقت',
            icon: const Icon(Icons.dashboard_customize_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const HomeScreen(temporary: true),
            )),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: controller.scan,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: kScreenPadding,
          children: [
            MotionEntrance(index: 0, child: _buildWelcome(context, controller)),
            if (controller.vehicleUnsupported) ...[
              const SizedBox(height: AppSpace.md),
              DiagNotice(
                title: 'المركبة المختارة غير مدعومة للفحص',
                icon: Icons.block_rounded,
                color: AppColors.warning,
                message: 'سنة الصنع ${controller.vehicleYear} أقدم من دعم '
                    'OBD-II (${AppController.minObdYear}). غيّر الاختيار '
                    'لتفعيل الفحص.',
              ),
            ],
            const SizedBox(height: AppSpace.md),
            // غير متصل: الاتصال أولوية فيظهر مبكراً. متصل: ينزل للأسفل.
            if (!controller.connected) ...[
              connection,
              const SizedBox(height: AppSpace.md),
            ],
            MotionEntrance(
                index: 2,
                child: Card(
                    child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        VehicleImageCard(
                            vehicleId: vehicle?.id,
                            make: vehicle?.make,
                            model: vehicle?.model,
                            year: vehicle?.year),
                        const SizedBox(height: 16),
                        Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(vehicle?.name ?? 'لم يتم اختيار مركبة',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                            color: palette.text,
                                            fontWeight: FontWeight.w600)),
                                const SizedBox(height: 8),
                                if (vehicle?.make != null ||
                                    vehicle?.model != null)
                                  Text(
                                      [vehicle?.make, vehicle?.model]
                                          .whereType<String>()
                                          .join(' • '),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: palette.text,
                                              fontWeight: FontWeight.w500)),
                                if (vehicle?.year != null) ...[
                                  const SizedBox(height: 4),
                                  Text('سنة الصنع: ${vehicle!.year}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: palette.textMuted)),
                                ],
                                const SizedBox(height: 4),
                                Text(vehicle?.vin ?? 'اختر مركبة للبدء',
                                    style: TextStyle(color: palette.textMuted)),
                              ])),
                          MotionPress(
                              child: IconButton.filledTonal(
                                  tooltip: vehicle == null
                                      ? 'اختيار مركبة'
                                      : 'تغيير المركبة',
                                  onPressed: () => showModalBottomSheet<void>(
                                        context: context,
                                        isScrollControlled: true,
                                        sheetAnimationStyle:
                                            AppMotion.sheetStyle(context),
                                        builder: (sheetContext) =>
                                            const _VehicleSelectionSheet(),
                                      ),
                                  icon: Icon(Icons.swap_horiz_rounded,
                                      color: palette.onPrimary))),
                        ]),
                        if (vehicle != null) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context)
                                .push(MaterialPageRoute<void>(
                              builder: (_) => VehicleHealthRecordScreen(
                                  vehicle: vehicle,
                                  repository:
                                      controller.remoteHealthRepository),
                            )),
                            icon: const Icon(Icons.health_and_safety_outlined),
                            label: const Text('عرض سجل الصحة المحفوظ'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context)
                                .push(MaterialPageRoute<void>(
                              builder: (_) => VehicleDiagnosticHistoryScreen(
                                  vehicle: vehicle,
                                  repository:
                                      controller.remoteHealthRepository),
                            )),
                            icon: const Icon(Icons.history),
                            label: const Text('سجل التشخيص'),
                          ),
                        ],
                      ]),
                ))),
            const SizedBox(height: AppSpace.md),
            const MotionEntrance(index: 3, child: VehicleOverviewCard()),
            const SizedBox(height: AppSpace.md),
            MotionEntrance(
                index: 4,
                child: liveDataSection(context, showFuelTrims: false)),
            if (controller.connected) ...[
              const SizedBox(height: AppSpace.md),
              connection,
            ],
            const SizedBox(height: AppSpace.xl),
            const SectionHeader(
                title: 'الأدوات',
                subtitle: 'الأكثر استخداماً أولاً — والبقية في «المزيد»',
                icon: Icons.apps_rounded),
            const SizedBox(height: AppSpace.sm + 2),
            const MotionEntrance(index: 5, child: ToolsHub()),
            const SizedBox(height: AppSpace.lg),
            SectionHeader(
                title: 'الفحص السريع',
                subtitle: controller.canDiagnose
                    ? 'اختر فحصاً للبدء'
                    : (controller.diagnoseBlockReason ?? 'اختر فحصاً للبدء'),
                icon: Icons.bolt_rounded),
            const SizedBox(height: AppSpace.sm + 2),
            MotionEntrance(
                index: 6,
                child: _buildQuickScanGrid(context, controller, compact: true)),
          ],
        ),
      ),
    );
  }

  // ---- قسم الترحيب ----

  Widget _buildWelcome(BuildContext context, AppController controller) {
    return _DashboardHero(controller: controller);
  }

  // ---- قسم معلومات المركبة (الماركة/الموديل/سنة الصنع) ----

  Widget _buildVehicleCard(BuildContext context, AppController controller) {
    final palette = Palette.of(context);
    final make = controller.vehicleMake;
    final model = controller.vehicleModel;
    final year = controller.vehicleYear;
    final models =
        make == null ? const <String>[] : VehicleCatalog.modelsFor(make);
    final years = VehicleCatalog.years();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1) الماركة — منتقي قابل للبحث (ورقة سفلية بترشيح حي).
            VehiclePickerField(
              label: 'ماركة السيارة',
              hint: 'اضغط للاختيار والبحث',
              value: make,
              values: VehicleCatalog.makes,
              icon: Icons.directions_car_rounded,
              enabled: !controller.busy,
              onChanged: (value) => controller.setVehicle(make: value),
            ),
            const SizedBox(height: 10),

            // 2) الموديل — منتقي قابل للبحث، يتبع الماركة المختارة.
            VehiclePickerField(
              label: 'الموديل',
              hint: 'اختر موديلاً',
              value: model,
              values: models,
              icon: Icons.commute_rounded,
              enabled: make != null && !controller.busy,
              disabledHint: make == null ? 'اختر الماركة أولاً' : null,
              onChanged: (value) => controller.setVehicle(model: value),
            ),
            const SizedBox(height: 10),

            // 3) سنة الصنع — منتقي قابل للبحث (تنازلياً من السنة الحالية إلى 1960).
            VehicleYearPickerField(
              label: 'سنة الصنع',
              hint: 'اختر سنة الصنع',
              value: year,
              values: years,
              icon: Icons.event_available_rounded,
              enabled: make != null && !controller.busy,
              disabledHint: make == null ? 'اختر الماركة أولاً' : null,
              onChanged: (value) => controller.setVehicle(year: value),
            ),
            const SizedBox(height: 10),
            if (controller.hasVehicleSelection) ...[
              // حالة الاختيار الحالي: ملخّص + قرار الدعم.
              Row(
                children: [
                  Icon(
                    Icons.directions_car_rounded,
                    size: 15,
                    color: controller.vehicleUnsupported
                        ? AppColors.error
                        : palette.onPrimary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'المركبة المختارة: ${controller.vehicleLabel}',
                      style: TextStyle(
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'مسح الاختيار',
                    onPressed: () => controller.clearVehicle(),
                    icon: Icon(Icons.close_rounded,
                        size: 16, color: palette.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: controller.vehicleUnsupported
                      ? AppColors.error.withValues(alpha: 0.08)
                      : palette.onPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                  border: Border.all(
                    color: controller.vehicleUnsupported
                        ? AppColors.error.withValues(alpha: 0.3)
                        : palette.onPrimary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      controller.vehicleUnsupported
                          ? Icons.block_rounded
                          : Icons.verified_rounded,
                      size: 16,
                      color: controller.vehicleUnsupported
                          ? AppColors.error
                          : palette.onPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        controller.vehicleUnsupported
                            ? 'مركبات سنة 2005 وما قبلها لا تدعم بروتوكول '
                                'OBD-II — كل الأوامر والفحوصات ممنوعة. '
                                'اختر مركبة من سنة 2006 فأحدث.'
                            : 'المركبة مدعومة — الفحص والأوامر متاحة '
                                '(مسموح اعتباراً من سنة 2006).',
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          height: 1.5,
                          color: controller.vehicleUnsupported
                              ? AppColors.error
                              : palette.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---- شبكة الفحص السريع ----

  Widget _buildQuickScanGrid(BuildContext context, AppController controller,
      {bool compact = false}) {
    final items = [
      (
        QuickScanAction.dtc,
        Icons.error_outline_rounded,
        'فحص أكواد الأعطال',
        'قراءة الأكواد المسجلة'
      ),
      (
        QuickScanAction.engineStatus,
        Icons.car_repair_rounded,
        'حالة المحرك',
        'حرارة سائل التبريد'
      ),
      if (!compact)
        (
          QuickScanAction.liveData,
          Icons.monitor_heart_rounded,
          'بيانات حية',
          'RPM/سرعة/حرارة/جهد مباشر'
        ),
      (
        QuickScanAction.emissions,
        Icons.eco_rounded,
        'جهوزية الانبعاثات',
        'Mode 01 PID 01'
      ),
      if (!compact)
        (
          QuickScanAction.vehicleInfo,
          Icons.badge_rounded,
          'معلومات المركبة',
          'رقم الهيكل VIN'
        ),
    ];

    final enabled = controller.canDiagnose && !controller.busy;
    final reason = controller.busy
        ? 'جارٍ تنفيذ عملية أخرى…'
        : controller.diagnoseBlockReason;
    return AdaptiveTileGrid(
      minTileWidth: 150,
      maxColumns: 3,
      children: [
        for (final (action, icon, title, subtitle) in items)
          _QuickScanTile(
            icon: icon,
            title: title,
            subtitle: subtitle,
            enabled: enabled,
            disabledReason: reason,
            onTap: () => _runQuickAction(action),
          ),
      ],
    );
  }

  // ---- كارت البحث اليدوي ----

  Widget _buildManualCodeCard(BuildContext context, AppController controller) {
    final palette = Palette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dtcCodeController,
                    focusNode: _dtcCodeFocus,
                    textInputAction: TextInputAction.search,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 5,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: AppFontSize.title,
                      letterSpacing: 2,
                      color: palette.text,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'مثال: P0420',
                      counterText: '',
                      prefixIcon: Icon(Icons.tag_rounded),
                    ),
                    onSubmitted: (_) => _submitManualCode(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: _submitManualCode,
                icon: const Icon(Icons.travel_explore_rounded, size: 20),
                label: const Text('تحليل الكود'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- كارت ملخص النتائج ----

  Widget _buildResultsSummary(BuildContext context, AppController controller) {
    final palette = Palette.of(context);
    final hasScan = controller.hasReadDtc;
    final codes = controller.dtcCodes;

    final IconData icon;
    final String title;
    final String message;
    final Color accent;

    if (!hasScan) {
      icon = Icons.pending_actions_rounded;
      title = 'لم يكتمل الفحص بعد';
      message = 'لا توجد بيانات كافية — اتصل بالجهاز ونفّذ «فحص أكواد الأعطال» '
          'قبل الحكم على حالة السيارة.';
      accent = palette.textMuted;
    } else if (codes.isEmpty) {
      icon = Icons.verified_rounded;
      title = 'لا توجد أعطال مسجلة';
      message =
          'وفق رد الجهاز الفعلي في آخر فحص (${_formatTime(controller.lastDtcScanTime)}).';
      accent = palette.onPrimary;
    } else {
      icon = Icons.error_rounded;
      title =
          '${codes.length} ${codes.length == 1 ? 'عطل مكتشف' : 'أعطال مكتشفة'}';
      message = 'آخر فحص: ${_formatTime(controller.lastDtcScanTime)} — '
          '${codes.take(3).join('، ')}${codes.length > 3 ? ' ...' : ''}';
      accent = AppColors.error;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: AppFontSize.body,
                          color: accent == palette.textMuted
                              ? palette.text
                              : accent,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hasScan) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 44,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        codes.isEmpty ? palette.onPrimary : AppColors.error,
                  ),
                  onPressed:
                      codes.isEmpty ? null : () => openFaultsTab(context),
                  icon: const Icon(Icons.list_alt_rounded, size: 20),
                  label: Text(codes.isEmpty
                      ? 'لا شيء للعرض (فحص سليم)'
                      : 'عرض الأعطال والتفاصيل'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime? time) => time == null
      ? 'غير معروف'
      : DateFormat('d MMM • HH:mm', 'ar').format(time.toLocal());

  // ---- بطاقة التحليل الذكي (خدمة API) ----

  Widget _buildAnalysisCard(BuildContext context, AppController controller) {
    final palette = Palette.of(context);
    final analysis = controller.lastApiAnalysis;

    if (controller.apiLoading && analysis == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'جارٍ إرسال الرد إلى خدمة التحليل...',
                  style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      color: palette.textMuted),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (analysis == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: EmptyState(
            compact: true,
            icon: controller.apiError != null
                ? Icons.cloud_off_rounded
                : Icons.auto_awesome_rounded,
            title: controller.apiError != null
                ? 'تعذر تحليل الرد عبر API'
                : 'لا يوجد تحليل بعد',
            message: controller.apiError ??
                'نفّذ أي فحص أو أرسل أمراً بعد الاتصال بالجهاز، وسيظهر هنا '
                    'تحليل الخدمة عند توفره.',
          ),
        ),
      );
    }

    String label(String? value) {
      switch (value?.toLowerCase()) {
        case 'warning':
          return 'تحذير';
        case 'error':
          return 'خطأ';
        case 'critical':
          return 'حرج';
        case 'high':
          return 'مرتفع';
        case 'medium':
          return 'متوسط';
        case 'low':
          return 'منخفض';
        case 'info':
          return 'معلومات';
        case 'success':
          return 'سليم';
        default:
          return value ?? 'غير محدد';
      }
    }

    final values = analysis['values'] is Map
        ? Map<String, dynamic>.from(analysis['values'] as Map)
        : <String, dynamic>{};
    final dtcs = analysis['dtcs'] is List
        ? (analysis['dtcs'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final confidence = analysis['confidence'];
    final status = analysis['status']?.toString();
    final severity = analysis['severity']?.toString();

    Widget detail(String title, dynamic value, IconData icon) {
      if (value == null || value.toString().trim().isEmpty) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: palette.onPrimary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.caption,
                      color: palette.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value.toString(),
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: palette.text,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (controller.apiLoading) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Icon(Icons.analytics_rounded,
                    size: 18, color: palette.onPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    analysis['title']?.toString() ?? 'نتيجة التحليل',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.body,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Chip(label: Text('الحالة: ${label(status)}')),
                Chip(label: Text('الخطورة: ${label(severity)}')),
                if (confidence is num)
                  Chip(
                      label: Text(
                          'الثقة: ${(confidence * 100).toStringAsFixed(0)}%')),
              ],
            ),
            const Divider(height: 20),
            detail('شرح التحليل', analysis['explanation'],
                Icons.info_outline_rounded),
            detail('المشكلة المحتملة', analysis['problem'],
                Icons.warning_amber_rounded),
            detail('التوصية', analysis['recommendation'],
                Icons.build_circle_outlined),
            if (values.isNotEmpty)
              detail(
                'القيم المستخرجة',
                values.entries.map((e) => '${e.key}: ${e.value}').join(' | '),
                Icons.sensors_rounded,
              ),
            if (dtcs.isNotEmpty)
              detail('رموز الأعطال (DTC)', dtcs.join('، '),
                  Icons.error_outline_rounded),
            if (controller.apiError != null) ...[
              const SizedBox(height: 4),
              Text(
                controller.apiError!,
                style: const TextStyle(
                    fontSize: AppFontSize.micro,
                    color: AppColors.warning,
                    height: 1.4),
              ),
            ],
            if (controller.lastApiCommand.isNotEmpty) ...[
              const Divider(height: 18),
              Text(
                'الأمر: ${controller.lastApiCommand}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: AppFontSize.micro,
                  color: palette.textMuted,
                ),
                textDirection: TextDirection.ltr,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
/// قسم تفاصيل المركبة: بحث في الباك إند برقم الهيكل أو اسم المركبة،
/// حقل رقم الهيكل (VIN) مع قراءة تلقائية من الجهاز، حقل اسم المركبة،
/// وزر تسجيل يرسل التفاصيل إلى قاعدة البيانات.
// ============================================================

class _VehicleSelectionSheet extends StatefulWidget {
  const _VehicleSelectionSheet();

  @override
  State<_VehicleSelectionSheet> createState() => _VehicleSelectionSheetState();
}

class _VehicleSelectionSheetState extends State<_VehicleSelectionSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  bool _registering = false;
  bool _loading = false;
  String? _error;
  List<Vehicle> _results = [];

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    if (value.trim().isEmpty) {
      setState(() {
        _results = [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _results = [];
    });
    _debounce = Timer(
        const Duration(milliseconds: 350), () => _runSearch(value, generation));
  }

  Future<void> _runSearch(String value, int generation) async {
    try {
      final page =
          await context.controller.vehicleDetailsRepository.search(value);
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = page.results;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  if (_registering)
                    IconButton(
                        tooltip: 'العودة',
                        onPressed: controller.vehicleDetailsSaving
                            ? null
                            : () => setState(() => _registering = false),
                        icon: const Icon(Icons.arrow_back)),
                  Expanded(
                      child: Text(_registering ? 'إضافة مركبة' : 'اختيار مركبة',
                          style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(
                      tooltip: 'إغلاق',
                      onPressed: controller.vehicleDetailsSaving
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
                if (_registering)
                  MotionEntrance(
                      key: const ValueKey('registration'),
                      child: _VehicleDetailsCard(
                          registrationOnly: true,
                          onSaved: (vin) {
                            setState(() {
                              _registering = false;
                              _search.text = vin;
                            });
                            _searchChanged(vin);
                          }))
                else ...[
                  TextField(
                      controller: _search,
                      onChanged: _searchChanged,
                      decoration: const InputDecoration(
                          hintText: 'ابحث برقم الهيكل أو اسم المركبة',
                          prefixIcon: Icon(Icons.search))),
                  const SizedBox(height: 12),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_error != null)
                    Text(_error!,
                        style: const TextStyle(color: AppColors.error))
                  else if (_results.isEmpty)
                    Text(_search.text.trim().isEmpty
                        ? 'أدخل اسماً أو رقم هيكل للبحث عن المركبات.'
                        : 'لا توجد مركبات مطابقة.')
                  else
                    ..._results.map((vehicle) => MotionEntrance(
                        key: ValueKey(vehicle.id),
                        child: ListTile(
                          title: Text(vehicle.vehicleName),
                          subtitle: Text([
                            vehicle.make,
                            vehicle.model,
                            vehicle.year?.toString(),
                            vehicle.vin
                          ].whereType<String>().join(' • ')),
                          onTap: () {
                            controller.selectVehicle(vehicle);
                            Navigator.pop(context);
                          },
                        ))),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                      onPressed: () {
                        _debounce?.cancel();
                        _generation++;
                        setState(() {
                          _loading = false;
                          _registering = true;
                        });
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة مركبة جديدة')),
                ],
              ],
            )),
      ),
    ));
  }
}

class _VehicleDetailsCard extends StatefulWidget {
  const _VehicleDetailsCard({this.registrationOnly = false, this.onSaved});
  final bool registrationOnly;
  final void Function(String vin)? onSaved;

  @override
  State<_VehicleDetailsCard> createState() => _VehicleDetailsCardState();
}

class _VehicleDetailsCardState extends State<_VehicleDetailsCard> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _vinController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  String? _make;
  String? _model;
  int? _year;

  void _setCatalogSelection(String? make, String? model, int? year) {
    _make = VehicleCatalog.makes.contains(make) ? make : null;
    _model = _make != null && VehicleCatalog.modelsFor(_make!).contains(model)
        ? model
        : null;
    _year =
        _model != null && VehicleCatalog.years().contains(year) ? year : null;
  }

  /// هل رقم الهيكل في الحقل مقروء من الجهاز (وليس إدخالاً يدوياً)؟
  bool _vinFromDevice = false;
  bool _vinReading = false;

  /// هل عُبّئت الحقول من المركبة الحالية مرة واحدة — كي لا تُكتب
  /// فوق إدخال المستخدم أثناء إعادة البناء.
  bool _seeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // مركبة مسجّلة أو مختارة في هذه الجلسة: تُعبّأ الحقول عند أول
    // توفرها (مثلاً بعد اختيارها من نتائج البحث).
    final saved = context.controller.vehicleDetails;
    if (!widget.registrationOnly &&
        !_seeded &&
        saved != null &&
        _nameController.text.isEmpty) {
      _seeded = true;
      _nameController.text = saved.name;
      _vinController.text = saved.vin;
      _setCatalogSelection(saved.make, saved.model, saved.year);
      _vinFromDevice = saved.vinSource == 'device';
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _vinController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _showHint(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// قراءة رقم الهيكل من الجهاز. عند النجاح يُعبّأ الحقل تلقائياً
  /// ويُعلَّم المصدر "device"؛ وعند الفشل يبقى الحقل حراً للإدخال
  /// اليدوي مع رسالة توضح ذلك.
  Future<void> _readVinFromDevice() async {
    if (_vinReading) return;
    final controller = context.controller;
    final before = _vinController.text;
    setState(() => _vinReading = true);
    final vin = widget.registrationOnly
        ? await controller.readVinForRegistration()
        : await controller.readVin();
    if (!mounted) return;
    setState(() => _vinReading = false);
    if (vin != null && VehicleVin.isValid(vin)) {
      if (_vinController.text != before) return;
      setState(() {
        _vinController.text = vin;
        _vinFromDevice = true;
      });
    } else {
      _showHint(
          'تعذرت قراءة رقم الهيكل تلقائياً. أدخله يدوياً أو حاول مرة أخرى.');
    }
  }

  /// البحث في الباك إند برقم الهيكل أو اسم المركبة.
  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      _showHint('أدخل رقم الهيكل أو اسم المركبة للبحث.');
      return;
    }

    FocusScope.of(context).unfocus();
    await context.controller.searchVehicles(query);
    if (!mounted) return;

    final error = context.controller.vehicleSearchError;
    if (error != null) _showHint(error);
  }

  /// اختيار مركبة من نتائج البحث وتعبئة حقول التفاصيل بها.
  void _selectVehicle(Vehicle vehicle) {
    context.controller.selectVehicle(vehicle);
    setState(() {
      _nameController.text = vehicle.vehicleName;
      _vinController.text = vehicle.vin;
      _setCatalogSelection(vehicle.make, vehicle.model, vehicle.year);
      _vinFromDevice = false;
    });
    _showHint('تم اختيار المركبة "${vehicle.vehicleName}".');
  }

  Future<void> _save() async {
    final controller = context.controller;
    final name = _nameController.text.trim();
    final vin = VehicleVin.normalize(_vinController.text);
    final make = _make;
    final model = _model;
    final year = _year;

    if (make == null ||
        !VehicleCatalog.makes.contains(make) ||
        model == null ||
        !VehicleCatalog.modelsFor(make).contains(model) ||
        year == null ||
        !VehicleCatalog.years().contains(year)) {
      _showHint('اختر الماركة والموديل وسنة الصنع من القوائم.');
      return;
    }

    if (name.isEmpty) {
      _showHint('أدخل اسم المركبة أولاً.');
      return;
    }
    if (!VehicleVin.isValid(vin)) {
      _showHint('رقم الهيكل (VIN) يجب أن يكون 17 محرفاً صالحاً — '
          'حروف وأرقام دون I/O/Q.');
      return;
    }

    final saved = await controller.saveVehicleDetails(
      name: name,
      vin: vin,
      vinSource: _vinFromDevice ? 'device' : 'manual',
      make: make,
      model: model,
      year: year,
      selectAfterSave: !widget.registrationOnly,
    );
    if (!mounted) return;
    if (saved != null) {
      _showHint('تم تسجيل المركبة "$name" في قاعدة البيانات.');
      widget.onSaved?.call(vin);
    } else {
      _showHint(controller.vehicleDetailsError ??
          'فشل تسجيل المركبة — تحقق من البيانات وحاول مجدداً.');
    }
  }

  Widget _buildSearchResult(Vehicle vehicle, Palette palette) {
    final selected = context.controller.vehicleDetails?.id == vehicle.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected
            ? palette.onPrimary.withValues(alpha: 0.10)
            : palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSmall),
          onTap: () => _selectVehicle(vehicle),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.directions_car_rounded,
                  size: 18,
                  color: palette.onPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vehicle.vehicleName,
                        style: TextStyle(
                          fontSize: AppFontSize.bodySmall,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        vehicle.vin,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: AppFontSize.micro,
                          color: palette.textMuted,
                        ),
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: palette.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final saved = controller.vehicleDetails;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.registrationOnly) ...[
              // 0) البحث عن مركبة مسجّلة برقم الهيكل أو اسم المركبة.
              TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style:
                    TextStyle(fontSize: AppFontSize.body, color: palette.text),
                decoration: InputDecoration(
                  hintText: 'ابحث برقم الهيكل أو اسم المركبة',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: controller.vehicleSearchLoading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          tooltip: 'بحث',
                          onPressed: _search,
                          icon: const Icon(Icons.arrow_forward_rounded),
                        ),
                ),
              ),
              if (controller.vehicleSearchError != null) ...[
                const SizedBox(height: 6),
                Text(
                  controller.vehicleSearchError!,
                  style: const TextStyle(
                      fontSize: AppFontSize.caption, color: AppColors.error),
                ),
              ],
              if (controller.vehicleSearchPerformed &&
                  !controller.vehicleSearchLoading &&
                  controller.vehicleSearchError == null &&
                  controller.vehicleSearchResults.isEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'لا توجد مركبات مطابقة. جرّب جزءاً من رقم الهيكل أو الاسم.',
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted),
                ),
              ],
              if (controller.vehicleSearchResults.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'نتائج البحث '
                  '(${controller.vehicleSearchTotalCount ?? controller.vehicleSearchResults.length})',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    fontWeight: FontWeight.w700,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                for (final vehicle in controller.vehicleSearchResults)
                  _buildSearchResult(vehicle, palette),
              ],
              const SizedBox(height: 12),
            ],

            // 1) رقم الهيكل (VIN) — يُقرأ من الجهاز أو يُدخل يدوياً.
            TextField(
              controller: _vinController,
              maxLength: 17,
              textCapitalization: TextCapitalization.characters,
              textDirection: TextDirection.ltr,
              onChanged: (_) {
                // أي تعديل يدوي بعد القراءة يغيّر مصدر VIN إلى "manual".
                if (_vinFromDevice) setState(() => _vinFromDevice = false);
              },
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'[A-HJ-NPR-Za-hj-npr-z0-9]'),
                ),
              ],
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: AppFontSize.body,
                letterSpacing: 1.5,
                color: palette.text,
              ),
              decoration: InputDecoration(
                hintText: 'قراءة من الجهاز أو إدخال يدوي',
                counterText: '',
                prefixIcon: const Icon(Icons.pin_rounded),
                suffixIcon: _vinFromDevice
                    ? Tooltip(
                        message: 'مقروء من الجهاز',
                        child: Icon(Icons.verified_rounded,
                            size: 20, color: palette.onPrimary),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),

            // زر القراءة التلقائية من الجهاز — لا يتطلب حفظاً.
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                onPressed: !_vinReading && !controller.busy
                    ? _readVinFromDevice
                    : null,
                icon: _vinReading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.travel_explore_rounded, size: 18),
                label: Text(
                    _vinReading ? 'جارٍ قراءة VIN...' : 'قراءة VIN من الجهاز'),
              ),
            ),
            const SizedBox(height: 12),

            // 2) اسم المركبة — إدخال حر.
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              style: TextStyle(fontSize: AppFontSize.body, color: palette.text),
              decoration: const InputDecoration(
                hintText: 'مثال: سيارة العائلة / كامري 2019',
                prefixIcon: Icon(Icons.directions_car_rounded),
              ),
            ),
            const SizedBox(height: 12),

            VehiclePickerField(
                label: 'الماركة',
                hint: 'اختر الماركة',
                value: _make,
                values: VehicleCatalog.makes,
                onChanged: (value) => setState(() {
                      if (value != _make) {
                        _make = value;
                        _model = null;
                        _year = null;
                      }
                    })),
            const SizedBox(height: 8),
            VehiclePickerField(
                label: 'الموديل',
                hint: 'اختر الموديل',
                value: _model,
                values:
                    _make == null ? const [] : VehicleCatalog.modelsFor(_make!),
                enabled: _make != null,
                disabledHint: _make == null ? 'اختر الماركة أولاً' : null,
                onChanged: (value) => setState(() {
                      if (value != _model) {
                        _model = value;
                        _year = null;
                      }
                    })),
            const SizedBox(height: 8),
            VehicleYearPickerField(
                label: 'سنة الصنع',
                hint: 'اختر سنة الصنع',
                value: _year,
                values: VehicleCatalog.years(),
                enabled: _model != null,
                disabledHint: _model == null ? 'اختر الموديل أولاً' : null,
                onChanged: (value) => setState(() => _year = value)),
            const SizedBox(height: 6),
            Text('السنوات عامة؛ يرجى التحقق من سنة إنتاج هذا الموديل.',
                style: TextStyle(
                    color: palette.textMuted, fontSize: AppFontSize.micro)),
            const SizedBox(height: 12),

            // 3) التسجيل — يرسل التفاصيل إلى قاعدة بيانات الباك إند.
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: controller.vehicleDetailsSaving ? null : _save,
                icon: controller.vehicleDetailsSaving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded, size: 20),
                label: Text(controller.vehicleDetailsSaving
                    ? 'جارٍ التسجيل...'
                    : widget.registrationOnly
                        ? 'حفظ المركبة'
                        : 'تسجيل المركبة'),
              ),
            ),

            if (controller.vehicleDetailsError != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.vehicleDetailsError!,
                style: const TextStyle(
                    fontSize: AppFontSize.caption, color: AppColors.error),
              ),
            ],

            // حالة المركبة المسجّلة/المختارة (إن وُجدت).
            if (!widget.registrationOnly && saved != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.onPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                  border: Border.all(
                    color: palette.onPrimary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle_rounded,
                        size: 16, color: palette.onPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'مسجّلة في قاعدة البيانات: ${saved.name} • '
                        '${saved.vin} (VIN ${saved.vinSource == 'device' ? 'مقروء من الجهاز' : saved.vinSource == 'search' ? 'من نتيجة البحث' : 'مدخل يدوياً'}) — '
                        '${DateFormat('d MMM • HH:mm', 'ar').format(saved.createdAt.toLocal())}',
                        style: TextStyle(
                          fontSize: AppFontSize.micro,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: palette.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// مؤشر حالة مصغّر في شريط التطبيق — يفتح كارت الاتصال عند الضغط.
/// صورة المركبة من Wikimedia Commons (مع مصدرها وترخيصها) — تُستخدم في
/// الرئيسية ورأس شاشة المساعد الذكي.
class VehicleImageCard extends StatefulWidget {
  const VehicleImageCard(
      {super.key,
      this.vehicleId,
      this.make,
      this.model,
      this.year,
      this.height = 180});
  final String? vehicleId;
  final String? make;
  final String? model;
  final int? year;
  final double height;

  @override
  State<VehicleImageCard> createState() => _VehicleImageCardState();
}

class _VehicleImageCardState extends State<VehicleImageCard> {
  final _service = VehicleImageService();
  Future<VehicleImage?>? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant VehicleImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vehicleId != widget.vehicleId ||
        oldWidget.make != widget.make ||
        oldWidget.model != widget.model ||
        oldWidget.year != widget.year) {
      _load();
    }
  }

  void _load() {
    final make = widget.make;
    final model = widget.model;
    final year = widget.year;
    _image = widget.vehicleId == null ||
            make == null ||
            model == null ||
            year == null
        ? null
        : _service.find(make: make, model: model, year: year);
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final placeholder =
        Icon(Icons.directions_car_rounded, size: 42, color: palette.onPrimary);
    return Container(
      width: double.infinity,
      height: widget.height,
      decoration: BoxDecoration(
          color: palette.onPrimary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: _image == null
          ? placeholder
          : FutureBuilder<VehicleImage?>(
              key: ValueKey(
                  '${widget.vehicleId}|${widget.make}|${widget.model}|${widget.year}'),
              future: _image,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return MotionSkeleton(height: widget.height);
                }
                final image = snapshot.data;
                if (image == null) return placeholder;
                return Stack(fit: StackFit.expand, children: [
                  Image.network(image.thumbnail.toString(),
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: widget.height,
                      frameBuilder: (context, child, frame, synchronous) {
                        if (synchronous) return child;
                        if (frame == null) {
                          return MotionSkeleton(height: widget.height);
                        }
                        return MotionEntrance(child: child);
                      },
                      errorBuilder: (_, __, ___) => placeholder),
                  PositionedDirectional(
                      end: 4,
                      bottom: 4,
                      child: IconButton.filledTonal(
                        tooltip: 'مصدر الصورة وترخيصها',
                        icon: const Icon(Icons.info_outline),
                        onPressed: () => showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                                  title: const Text('مصدر الصورة وترخيصها'),
                                  content: SingleChildScrollView(
                                      child: SelectableText(
                                          '${image.title}\n${image.author}\n${image.license}\n${image.licenseUrl}\n${image.descriptionPage}')),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('إغلاق'))
                                  ],
                                )),
                      )),
                ]);
              },
            ),
    );
  }
}

class _HomeStatusIndicator extends StatelessWidget {
  const _HomeStatusIndicator();

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    // شريحة الحالة تفتح إدارة الجهاز (مساحة لمس ≥ 48، وتسمية مقروءة).
    return Semantics(
      button: true,
      hint: 'فتح إدارة الجهاز والاتصال',
      child: InkWell(
        borderRadius: AppRadius.pillAll,
        onTap: () {
          AppHaptics.selection(context);
          Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const DeviceManagementScreen()));
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          child: Center(
            child: StatusPill(status: controller.status, compact: true),
          ),
        ),
      ),
    );
  }
}

/// بطاقة الحالة البارزة أعلى الرئيسية: تحية + جملة حالة صادقة من البيانات
/// الفعلية + إجراء أساسي واحد مناسب للحالة الحالية.
class _DashboardHero extends StatelessWidget {
  const _DashboardHero({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final codes = controller.dtcCodes.length;
    final (String status, IconData statusIcon) =
        controller.vehicleDetails == null
            ? (
                'اختر مركبتك ثم اتصل بجهاز التشخيص للبدء.',
                Icons.directions_car_outlined
              )
            : !controller.connected
                ? (
                    'جهاز التشخيص غير متصل — اتصل لقراءة حالة المركبة.',
                    Icons.bluetooth_disabled_rounded
                  )
                : !controller.hasReadDtc
                    ? (
                        'متصل. اقرأ الأكواد أو ابدأ فحصاً شاملاً.',
                        Icons.bluetooth_connected_rounded
                      )
                    : codes == 0
                        ? (
                            'لا أكواد أعطال في آخر قراءة.',
                            Icons.check_circle_outline_rounded
                          )
                        : (
                            '$codes ${codes == 1 ? 'كود عطل يحتاج' : 'أكواد أعطال تحتاج'} مراجعة.',
                            Icons.warning_amber_rounded
                          );

    final (String label, IconData icon, VoidCallback onPressed) cta =
        !controller.connected
            ? (
                'إدارة الاتصال',
                Icons.bluetooth_searching_rounded,
                () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const DeviceManagementScreen()))
              )
            : codes > 0
                ? (
                    'عرض الأعطال',
                    Icons.error_outline_rounded,
                    () => openFaultsTab(context)
                  )
                : (
                    'فحص شامل',
                    Icons.manage_search_rounded,
                    () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const DiagnosticScannerScreen()))
                  );

    const onHero = Colors.white;
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg + 2),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [AppColors.primary, AppColors.oliveDark],
        ),
        borderRadius: AppRadius.lgAll,
        boxShadow: AppElevation.level2(Palette.of(context).isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: onHero.withValues(alpha: 0.14),
                  borderRadius: AppRadius.mdAll,
                ),
                child: const Icon(Icons.engineering_rounded,
                    color: onHero, size: 30),
              ),
              const SizedBox(width: AppSpace.md + 2),
              const Expanded(
                child: Text(
                  'مرحباً بك في مركز تشخيص سيارتك',
                  style: TextStyle(
                    color: onHero,
                    fontWeight: FontWeight.w800,
                    fontSize: AppFontSize.title,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(statusIcon,
                    color: onHero.withValues(alpha: 0.9), size: 18),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: MotionSwitcher(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      status,
                      key: ValueKey(status),
                      style: TextStyle(
                        color: onHero.withValues(alpha: 0.92),
                        fontSize: AppFontSize.bodySmall,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md + 2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: onHero,
                foregroundColor: AppColors.oliveDark,
              ),
              onPressed: () {
                AppHaptics.selection(context);
                cta.$3();
              },
              icon: Icon(cta.$2, size: 20),
              label: Text(cta.$1),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
/// بلاطة فحص سريع واحدة.
// ============================================================

class _QuickScanTile extends StatelessWidget {
  const _QuickScanTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
    this.disabledReason,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) => ActionTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        enabled: enabled,
        disabledReason: disabledReason,
        onTap: onTap,
      );
}
