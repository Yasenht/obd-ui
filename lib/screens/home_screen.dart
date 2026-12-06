import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/odometer.dart';
import '../models/vehicle_management.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import '../widgets/app_motion.dart';
import 'device_management_screen.dart';
import 'diagnostic_common.dart';
import 'diagnostic_scanner_screen.dart';
import 'home_widgets/vehicle_card.dart';
import 'home_widgets/vehicle_overview.dart';
import 'main_shell.dart';
import '../services/vehicle_catalog.dart';
import '../widgets/vehicle_picker.dart';

/// الشاشة الرئيسية: ترحيب مختصر، بطاقة المركبة، ملخص حالتها، والأدوات.
///
/// أقسام الاتصال والبيانات الحية والفحص السريع لم تعد في الرئيسية، لكن
/// وظائفها باقية في شاشاتها: «إدارة الجهاز» (زر «إدارة الاتصال» في بطاقة
/// الترحيب ومؤشر الحالة في الشريط وأداة «إدارة الجهاز»)، و«البيانات الحية»
/// و«الفحص الشامل» في الأدوات، وقراءة الأكواد في تبويب «الأعطال».
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _openVehicleSelection(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (sheetContext) => const _VehicleSelectionSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('DriveScope'),
        actions: const [
          _HomeStatusIndicator(),
          HomeNotificationBell(),
          SizedBox(width: AppSpace.xs),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: controller.scan,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: kScreenPadding,
          children: [
            MotionEntrance(
                index: 0, child: _DashboardHero(controller: controller)),
            if (controller.vehicleUnsupported) ...[
              const SizedBox(height: AppSpace.md),
              // اختيار الماركة/السنة المحلي المحفوظ يحجب الفحص إن كانت
              // السنة قبل 2006؛ يبقى مسحه متاحاً من هنا.
              DiagNotice(
                title: 'المركبة المختارة غير مدعومة للفحص',
                icon: Icons.block_rounded,
                color: AppColors.warning,
                message: 'سنة الصنع ${controller.vehicleYear} أقدم من دعم '
                    'OBD-II (${AppController.minObdYear}). امسح الاختيار '
                    'لتفعيل الفحص.',
                action: TextButton.icon(
                  onPressed: controller.clearVehicle,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('مسح الاختيار'),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            MotionEntrance(
              index: 1,
              child: HomeVehicleCard(
                onSelectVehicle: () => _openVehicleSelection(context),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            const MotionEntrance(index: 2, child: VehicleOverviewCard()),
            const SizedBox(height: AppSpace.xl),
            const SectionHeader(
                title: 'الأدوات',
                subtitle: 'الأكثر استخداماً أولاً — والبقية في «المزيد»',
                icon: Icons.apps_rounded),
            const SizedBox(height: AppSpace.sm + 2),
            const MotionEntrance(index: 3, child: ToolsHub()),
            const SizedBox(height: AppSpace.lg),
          ],
        ),
      ),
    );
  }
}

// ============================================================
/// ورقة اختيار المركبة: بحث في المركبات المسجّلة برقم الهيكل أو الاسم،
/// أو إضافة مركبة جديدة عبر [_VehicleRegistrationForm].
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
                      child: _VehicleRegistrationForm(onSaved: (vin) {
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

/// نموذج إضافة مركبة جديدة داخل ورقة الاختيار: رقم الهيكل (يُقرأ من الجهاز
/// أو يُدخل يدوياً)، اسم المركبة، الماركة/الموديل/السنة، عداد المسافة
/// (اختياري: يُقرأ من السيارة إن دعمته أو يُدخل يدوياً)، ثم الحفظ في
/// قاعدة بيانات الباك إند.
class _VehicleRegistrationForm extends StatefulWidget {
  const _VehicleRegistrationForm({this.onSaved});
  final void Function(String vin)? onSaved;

  @override
  State<_VehicleRegistrationForm> createState() =>
      _VehicleRegistrationFormState();
}

class _VehicleRegistrationFormState extends State<_VehicleRegistrationForm> {
  final TextEditingController _vinController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _odometerController = TextEditingController();
  String? _make;
  String? _model;
  int? _year;

  /// هل رقم الهيكل في الحقل مقروء من الجهاز (وليس إدخالاً يدوياً)؟
  bool _vinFromDevice = false;
  bool _vinReading = false;

  /// مصدر القيمة في حقل العداد: ecu بعد القراءة من السيارة، ويصبح manual
  /// عند أي تعديل يدوي. null = لم يُدخل شيء بعد.
  OdometerSource? _odometerSource;
  bool _odometerReading = false;

  /// أقصى قراءة عداد مقبولة في الإدخال (للتحقق من الأخطاء المطبعية فقط).
  static const double _maxOdometerKm = 2000000;

  @override
  void dispose() {
    _vinController.dispose();
    _nameController.dispose();
    _odometerController.dispose();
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
    final vin = await controller.readVinForRegistration();
    if (!mounted) return;
    setState(() => _vinReading = false);
    if (vin != null && VehicleVin.isValid(vin)) {
      if (_vinController.text != before) return;
      setState(() {
        _vinController.text = vin;
        _vinFromDevice = true;
      });
    } else {
      _showHint(vehicleReadFailureMessage(
          controller.lastVehicleReadError, VehicleReadTarget.vin));
    }
  }

  /// قراءة عداد المسافة من السيارة (PID 01A6). عند النجاح يُعبّأ الحقل
  /// ويُعلَّم المصدر "ecu"؛ وعند الفشل يبقى الحقل للإدخال اليدوي مع سبب
  /// واضح (كثير من السيارات لا توفر العداد عبر OBD).
  Future<void> _readOdometerFromVehicle() async {
    if (_odometerReading) return;
    final controller = context.controller;
    final before = _odometerController.text;
    setState(() => _odometerReading = true);
    final km = await controller.readOdometerFromVehicle();
    if (!mounted) return;
    setState(() => _odometerReading = false);
    if (km != null) {
      if (_odometerController.text != before) return;
      setState(() {
        _odometerController.text =
            km.toStringAsFixed(km == km.roundToDouble() ? 0 : 1);
        _odometerSource = OdometerSource.ecu;
      });
    } else {
      _showHint(vehicleReadFailureMessage(
          controller.lastVehicleReadError, VehicleReadTarget.odometer));
    }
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

    // العداد اختياري؛ إن أُدخل يجب أن يكون رقماً صحيحاً قبل أي حفظ.
    final odometerText = _odometerController.text.trim();
    double? odometerKm;
    if (odometerText.isNotEmpty) {
      odometerKm = parseLocalizedNumber(odometerText);
      if (odometerKm == null || odometerKm < 0 || odometerKm > _maxOdometerKm) {
        _showHint('أدخل قراءة عداد صحيحة بالكيلومتر (رقم موجب)، '
            'أو اترك الحقل فارغاً.');
        return;
      }
    }
    final odometerSource = _odometerSource ?? OdometerSource.manual;

    final saved = await controller.saveVehicleDetails(
      name: name,
      vin: vin,
      vinSource: _vinFromDevice ? 'device' : 'manual',
      make: make,
      model: model,
      year: year,
      selectAfterSave: false,
    );
    if (!mounted) return;
    if (saved != null) {
      var odometerSaved = true;
      if (odometerKm != null) {
        odometerSaved = await controller.recordVehicleOdometer(
          saved.id,
          OdometerReading(
            km: odometerKm,
            source: odometerSource,
            recordedAt: DateTime.now().toUtc(),
            note: odometerSource == OdometerSource.ecu ? 'PID 01A6' : '',
          ),
        );
        if (!mounted) return;
      }
      _showHint(odometerSaved
          ? 'تم تسجيل المركبة "$name" في قاعدة البيانات.'
          : 'تم تسجيل المركبة "$name"، لكن تعذّر حفظ قراءة العداد. '
              'أضفها لاحقاً من مركز الصيانة.');
      widget.onSaved?.call(vin);
    } else {
      _showHint(controller.vehicleDetailsError ??
          'فشل تسجيل المركبة — تحقق من البيانات وحاول مجدداً.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                onPressed: !_vinReading && !_odometerReading && !controller.busy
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

            // 4) عداد المسافة — اختياري: يُقرأ من السيارة أو يُدخل يدوياً.
            Text('عداد المسافة (اختياري)',
                style: TextStyle(
                    color: palette.textMuted,
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('registration-odometer'),
              controller: _odometerController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              onChanged: (text) {
                // أي تعديل يدوي بعد القراءة يغيّر المصدر إلى "manual".
                final next = text.trim().isEmpty ? null : OdometerSource.manual;
                if (_odometerSource != next) {
                  setState(() => _odometerSource = next);
                }
              },
              style: TextStyle(fontSize: AppFontSize.body, color: palette.text),
              decoration: InputDecoration(
                hintText: 'مثال: 185000',
                suffixText: 'كم',
                prefixIcon: const Icon(Icons.speed_rounded),
                suffixIcon: _odometerSource == OdometerSource.ecu
                    ? Tooltip(
                        message: 'مقروء من السيارة',
                        child: Icon(Icons.verified_rounded,
                            size: 20, color: palette.onPrimary),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                key: const ValueKey('registration-read-odometer'),
                onPressed: !_odometerReading && !_vinReading && !controller.busy
                    ? _readOdometerFromVehicle
                    : null,
                icon: _odometerReading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.speed_rounded, size: 18),
                label: Text(_odometerReading
                    ? 'جارٍ قراءة العداد...'
                    : 'قراءة العداد من السيارة'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
                'إن لم تدعم سيارتك قراءة العداد، أدخله يدوياً كما يظهر في '
                'لوحة العدادات.',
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
                    : 'حفظ المركبة'),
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
          ],
        ),
      ),
    );
  }
}

/// مؤشر حالة مصغّر في شريط التطبيق — يفتح إدارة الجهاز عند الضغط.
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
    // نسخة مدمجة: التحية والحالة في عمود واحد بجوار الأيقونة، وزر
    // الإجراء (ومنه «إدارة الاتصال») بنفس تصميمه وموضعه أسفل البطاقة.
    return Container(
      padding: const EdgeInsets.all(AppSpace.md + 2),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: onHero.withValues(alpha: 0.14),
                  borderRadius: AppRadius.mdAll,
                ),
                child: const Icon(Icons.engineering_rounded,
                    color: onHero, size: 22),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مرحباً بك في مركز تشخيص سيارتك',
                      style: TextStyle(
                        color: onHero,
                        fontWeight: FontWeight.w800,
                        fontSize: AppFontSize.body,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xxs + 1),
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(statusIcon,
                                color: onHero.withValues(alpha: 0.9),
                                size: AppSizes.iconXs + 1),
                          ),
                          const SizedBox(width: AppSpace.xs + 2),
                          Expanded(
                            child: MotionSwitcher(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                status,
                                key: ValueKey(status),
                                style: TextStyle(
                                  color: onHero.withValues(alpha: 0.92),
                                  fontSize: AppFontSize.caption,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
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
