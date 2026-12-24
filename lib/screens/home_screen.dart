import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/account.dart';
import '../models/odometer.dart';
import '../models/vehicle_management.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import '../widgets/fleet/fleet_vehicle_switcher.dart';
import '../widgets/auth/vehicle_claim_notice.dart';
import '../widgets/fleet/fleet_widgets.dart' show ViewOnlyNotice;
import '../widgets/app_motion.dart';
import 'device_management_screen.dart';
import 'diagnostic_common.dart';
import '../ble_obd_service.dart';
import 'home_widgets/home_connection.dart';
import 'home_widgets/home_quick_tools.dart';
import 'home_widgets/quick_ai_bar.dart';
import 'home_widgets/smart_welcome_back_card.dart';
import 'home_widgets/vehicle_card.dart';
import 'home_widgets/vehicle_overview.dart';
import 'home_widgets/vehicle_overview_carousel.dart';
import '../models/vehicle_catalog_data.dart';
import '../models/vehicle_specs.dart';
import '../services/vehicle_catalog.dart';
import '../services/vehicle_management_api.dart';
import '../services/vin_decoder.dart';
import '../widgets/vehicle_brand_logo.dart';
import '../widgets/vehicle_deletion.dart';
import '../widgets/vehicle_picker.dart';
import '../widgets/vehicle_spec_form.dart';

/// الشاشة الرئيسية: بطاقة ترحيب للاتصال (عند عدم الاتصال)، بطاقة المركبة،
/// ملخص حالتها، والأدوات.
///
/// أقسام الاتصال والبيانات الحية والفحص السريع لم تعد في الرئيسية، لكن
/// وظائفها باقية في شاشاتها: «إدارة الجهاز» (زر «إدارة الأجهزة» في بطاقة
/// الترحيب وشارة الحالة في الشريط وأداة «إدارة الجهاز»)، و«البيانات الحية»
/// و«الفحص الشامل» في الأدوات، وقراءة الأكواد في تبويب «الأعطال».
///
/// عند نجاح الاتصال الفعلي تنطوي بطاقة الترحيب نحو شارة الحالة في الشريط
/// (~350 مللي ثانية) وتصعد بطاقة المركبة تحت الشريط مباشرة، في حركة واحدة
/// يقودها متحكم واحد هنا. الانقطاع يعيد البطاقة بحركة دخول عكسية.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  /// 0 = بطاقة الترحيب ظاهرة، 1 = مطويّة.
  late final AnimationController _welcome =
      AnimationController(vsync: this, duration: kWelcomeCollapseDuration)
        ..addStatusListener(_onWelcomeStatus);
  late final BadgeReceivePulse _badgePulse =
      BadgeReceivePulse(_welcome, active: () => _flight != null);

  final GlobalKey _badgeKey = GlobalKey(debugLabel: 'home-connection-badge');
  final GlobalKey _welcomeCardKey = GlobalKey(debugLabel: 'home-welcome-card');

  AppController? _controller;

  /// الهدف الحالي للبطاقة (null قبل أول مزامنة: تُعرض الحالة دون حركة).
  bool? _collapsedTarget;
  bool _reducedRun = false;
  OverlayEntry? _flight;

  /// محاولة اتصال أطلقها زر البطاقة (تمنع الطلبات المكررة).
  bool _attempting = false;
  bool _attemptFailed = false;

  /// آخر مرحلة غير «متصل» — ما تعرضه البطاقة أثناء انطوائها.
  HomeConnectionPhase _cardPhase = HomeConnectionPhase.disconnected;
  ObdConnectionStatus _cardStatus = ObdConnectionStatus.disconnected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.controller;
    if (!identical(controller, _controller)) {
      _controller?.removeListener(_onControllerChanged);
      _controller = controller..addListener(_onControllerChanged);
      _syncWelcome(animate: false);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerChanged);
    _removeFlight();
    _welcome.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncWelcome(animate: true);
  }

  /// يقارن الهدف بالحالة الفعلية؛ إشعارات المتحكم المتكررة (بيانات حية،
  /// أحداث اتصال مكررة) لا تعيد تشغيل الحركة لأن الهدف لم يتغير.
  void _syncWelcome({required bool animate}) {
    final controller = _controller;
    if (controller == null) return;
    final collapse = controller.connected;
    if (collapse && _attemptFailed) _attemptFailed = false;
    if (_collapsedTarget == collapse) return;
    final first = _collapsedTarget == null;
    _collapsedTarget = collapse;
    if (first || !animate) {
      _removeFlight();
      _welcome.value = collapse ? 1 : 0;
      return;
    }
    _runWelcome(collapse);
  }

  void _runWelcome(bool collapse) {
    final target = collapse ? 1.0 : 0.0;
    // الرئيسية غير معروضة (تبويب آخر، أو شاشة/ورقة فوقها مثل إدارة الجهاز):
    // لا حركة لا يراها أحد، ولا طبقة طيران فوق شاشة أخرى — الحالة النهائية
    // مباشرة.
    final onScreen = TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (!onScreen) {
      _removeFlight();
      _welcome.value = target;
      return;
    }
    final reduced = AppMotion.reduced(context);
    _reducedRun = reduced;
    _welcome.duration =
        reduced ? kWelcomeReducedDuration : kWelcomeCollapseDuration;
    if (collapse && !reduced && _welcome.value == 0) {
      _startFlight();
    } else if (!collapse) {
      // انقطاع أثناء الطيران: تعود البطاقة من موضعها في القائمة.
      _removeFlight();
    }
    // من القيمة الحالية (قابلة للمقاطعة؛ المدة تتناسب مع المتبقي).
    _welcome.animateTo(target, curve: Curves.linear);
  }

  void _onWelcomeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _removeFlight();
    }
  }

  /// يضع طبقة البطاقة المرئية في الـ Overlay من مستطيلها الحالي إلى شارة
  /// الحالة الفعلية. إن تعذّر القياس (البطاقة خارج الشاشة مثلاً) تُطوى
  /// البطاقة في مكانها دون طيران.
  void _startFlight() {
    _removeFlight();
    final overlay = Overlay.maybeOf(context);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    final cardBox =
        _welcomeCardKey.currentContext?.findRenderObject() as RenderBox?;
    final badgeBox = _badgeKey.currentContext?.findRenderObject() as RenderBox?;
    if (overlay == null ||
        overlayBox == null ||
        cardBox == null ||
        badgeBox == null ||
        !cardBox.attached ||
        !badgeBox.attached ||
        !cardBox.hasSize ||
        !badgeBox.hasSize) {
      return;
    }
    Rect rectOf(RenderBox box) =>
        overlayBox.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
    final from = rectOf(cardBox);
    final to = rectOf(badgeBox);
    final visible = Offset.zero & overlayBox.size;
    if (from.isEmpty || !visible.overlaps(from)) return;
    final phase = _cardPhase;
    final status = _cardStatus;
    final entry = OverlayEntry(
      builder: (context) => WelcomeFlightLayer(
        progress: _welcome,
        from: from,
        to: to,
        child: Material(
          type: MaterialType.transparency,
          child: _DashboardHero(
            phase: phase,
            status: status,
            onConnect: null,
            onManageDevices: null,
          ),
        ),
      ),
    );
    _flight = entry;
    overlay.insert(entry);
  }

  void _removeFlight() {
    final entry = _flight;
    if (entry == null) return;
    _flight = null;
    entry.remove();
    entry.dispose();
  }

  void _openDeviceManagement() {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const DeviceManagementScreen()));
  }

  /// زر «الاتصال بالجهاز»: سير الاتصال الحالي نفسه — إعادة الاتصال بآخر
  /// جهاز معروف، أو شاشة إدارة الجهاز للاقتران إن لم يُعرف جهاز بعد.
  Future<void> _connect() async {
    final controller = context.controller;
    final phase = homeConnectionPhase(controller.status,
        attempting: _attempting, attemptFailed: _attemptFailed);
    if (_attempting ||
        controller.busy ||
        phase == HomeConnectionPhase.connecting ||
        phase == HomeConnectionPhase.connected) {
      return;
    }
    if (controller.lastDeviceId == null) {
      _openDeviceManagement();
      return;
    }
    setState(() {
      _attempting = true;
      _attemptFailed = false;
    });
    var ok = false;
    try {
      ok = await controller.reconnectLastDevice();
    } catch (error) {
      controller.log('HOME: تعذر الاتصال من بطاقة الترحيب: $error');
    }
    if (!mounted) return;
    setState(() {
      _attempting = false;
      _attemptFailed = !ok && !controller.connected;
    });
    if (_attemptFailed) AppHaptics.warning(context);
  }

  /// عضو في أسطول يختار من سياراته المسموحة. البحث العام في المركبات المسجّلة
  /// للحساب الشخصي فقط.
  Future<void> _openVehicleSelection(BuildContext context) async {
    final app = context.controller;
    final fleet = app.fleet;
    if (fleet?.membership != null &&
        !await showFleetVehicleSwitcher(context, app, fleet!)) {
      return;
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (sheetContext) => const _VehicleSelectionSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final phase = homeConnectionPhase(controller.status,
        attempting: _attempting, attemptFailed: _attemptFailed);
    if (phase != HomeConnectionPhase.connected) {
      _cardPhase = phase;
      _cardStatus = controller.status;
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('DriveScope'),
        actions: [
          _HomeStatusIndicator(
            badgeKey: _badgeKey,
            phase: phase,
            pulse: _badgePulse,
          ),
          // HeaderHistoryButton بجوار الجرس (HeaderNotificationsButton =
          // HomeNotificationBell): مساحتا لمس مستقلتان 48.
          const HeaderHistoryButton(),
          const HomeNotificationBell(),
          const SizedBox(width: AppSpace.xs),
        ],
      ),
      // QuickAIConversationBar ثابت فوق شريط التنقل: جسم الصفحة يتقلص بقدره
      // فلا يغطي المحتوى ولا يتعارض مع سحب الدوّار. لا حقل كتابة هنا، فلا
      // حاجة لإعادة التحجيم مع لوحة المفاتيح (الأوراق فوقها تديرها بنفسها).
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: const QuickAIConversationBar(),
      body: RefreshIndicator(
        onRefresh: controller.refreshHome,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: kScreenPadding,
          children: [
            MotionEntrance(
              index: 0,
              child: WelcomeCollapseSlot(
                progress: _welcome,
                flying: _flight != null,
                reduced: _reducedRun,
                collapsed: _collapsedTarget ?? false,
                cardKey: _welcomeCardKey,
                gap: AppSpace.md,
                child: _DashboardHero(
                  phase: _cardPhase,
                  status: _cardStatus,
                  onConnect: _connect,
                  onManageDevices: _openDeviceManagement,
                ),
              ),
            ),
            if (controller.vehicleUnsupported) ...[
              // اختيار الماركة/السنة المحلي المحفوظ يحجب الفحص إن كانت
              // السنة قبل 1996 (OBD-I)؛ يبقى مسحه متاحاً من هنا.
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
              const SizedBox(height: AppSpace.md),
            ],
            if (controller.viewOnly) ...[
              const ViewOnlyNotice(),
              const VehicleClaimNotice(),
              const SignInNotice(),
              const SizedBox(height: AppSpace.md),
            ],
            // SmartWelcomeBackCard: بعد غياب 48 ساعة فقط؛ وإلا بلا مساحة.
            const SmartWelcomeBackCard(),
            MotionEntrance(
              index: 1,
              child: HomeVehicleCard(
                onSelectVehicle: () => _openVehicleSelection(context),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            // VehicleOverviewCarousel: المفضلة • حالة المركبة • الصيانة.
            const MotionEntrance(index: 2, child: VehicleOverviewCarousel()),
            const SizedBox(height: AppSpace.xl),
            // HomeQuickToolsSection: الفحص الشامل • الصيانة • الرحلات + «عرض
            // المزيد» (كل الأدوات في تبويب «الأدوات»).
            const MotionEntrance(index: 3, child: HomeQuickToolsSection()),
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

/// يختار مركبة مسجّلة (أو يسجّل جديدة) ويعيدها دون أن يجعلها المركبة الحالية.
/// لإضافة مركبة إلى الأسطول بلا نموذج ثانٍ.
Future<Vehicle?> pickRegisteredVehicle(BuildContext context) =>
    showModalBottomSheet<Vehicle>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) => const _VehicleSelectionSheet(pickOnly: true),
    );

class _VehicleSelectionSheet extends StatefulWidget {
  const _VehicleSelectionSheet({this.pickOnly = false});

  final bool pickOnly;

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

  /// سيارات الحساب نفسه. null = لم تُحمّل، أو خادم أقدم لا يعرضها.
  List<Vehicle>? _owned;
  int _ownedTotal = 0;
  bool _ownedLoading = false;
  bool _ownedFailed = false;
  String? _deletedName;

  /// ترك النموذج ليحذف سيارة: يبقى ما كتبه حتى يعود.
  bool _formKept = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadOwned());
    });
  }

  Future<void> _loadOwned({bool more = false}) async {
    if (_ownedLoading) return;
    setState(() {
      _ownedLoading = true;
      _ownedFailed = false;
    });
    try {
      final previous = more ? _owned ?? const <Vehicle>[] : const <Vehicle>[];
      final page = await context.controller.vehicleDetailsRepository
          .owned(offset: previous.length);
      if (!mounted) return;
      final known = {for (final vehicle in previous) vehicle.id};
      setState(() {
        _owned = [
          ...previous,
          ...page.results.where((vehicle) => !known.contains(vehicle.id)),
        ];
        _ownedTotal = page.results.isEmpty
            ? _owned!.length
            : page.totalCount ?? _owned!.length;
      });
    } on VehicleApiException catch (error) {
      if (!mounted) return;
      // خادم أقدم لا يعرف هذه القائمة: يبقى البحث وحده كما كان.
      final unsupported = const {400, 404, 405, 501}.contains(error.statusCode);
      setState(() => _ownedFailed = !unsupported);
    } finally {
      if (mounted) setState(() => _ownedLoading = false);
    }
  }

  Future<void> _delete(Vehicle vehicle) async {
    setState(() => _deletedName = null);
    final deleted =
        await confirmVehicleDeletion(context, context.controller, vehicle);
    if (!deleted || !mounted) return;
    setState(() {
      _owned = _owned?.where((item) => item.id != vehicle.id).toList();
      _results = _results.where((item) => item.id != vehicle.id).toList();
      if (_ownedTotal > 0) _ownedTotal--;
      _deletedName = vehicle.vehicleName;
    });
  }

  Widget _row(Vehicle vehicle) {
    final controller = context.controller;
    return MotionEntrance(
      key: ValueKey(vehicle.id),
      child: VehicleRow(
        vehicle: vehicle,
        current: controller.vehicleDetails?.id == vehicle.id,
        onDelete: (_owned?.any((item) => item.id == vehicle.id) ?? false)
            ? () => unawaited(_delete(vehicle))
            : null,
        onTap: () {
          if (widget.pickOnly) {
            Navigator.pop(context, vehicle);
            return;
          }
          controller.selectVehicle(vehicle);
          Navigator.pop(context);
        },
      ),
    );
  }

  /// ما يظهر قبل كتابة أي بحث.
  List<Widget> _ownedSection() {
    final owned = _owned;
    if (owned == null || owned.isEmpty) {
      return [
        if (_ownedLoading)
          const Center(child: CircularProgressIndicator())
        else if (_ownedFailed) ...[
          const Text('تعذر تحميل سياراتك. تحقق من الإنترنت، أو ابحث بالاسم.'),
          TextButton(
              onPressed: () => unawaited(_loadOwned()),
              child: const Text('إعادة المحاولة')),
        ] else
          Text(owned == null
              ? 'أدخل اسماً أو رقم هيكل للبحث عن المركبات.'
              : 'لا توجد سيارات في حسابك.'),
      ];
    }
    return [
      Text('سياراتي', style: Theme.of(context).textTheme.titleMedium),
      ...owned.map(_row),
      if (owned.length < _ownedTotal)
        TextButton(
            onPressed:
                _ownedLoading ? null : () => unawaited(_loadOwned(more: true)),
            child: Text(_ownedLoading ? 'جارٍ التحميل...' : 'عرض المزيد')),
      if (_ownedFailed)
        Text('تعذر تحميل البقية. أعد المحاولة.',
            style: TextStyle(color: Palette.of(context).error)),
    ];
  }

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
                            : () => setState(() {
                                  _registering = false;
                                  _formKept = false;
                                }),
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
                if (_registering || _formKept)
                  Visibility(
                      key: const ValueKey('registration'),
                      visible: _registering,
                      maintainState: true,
                      child: MotionEntrance(
                          child: _VehicleRegistrationForm(onShowMine: () {
                        _search.clear();
                        _searchChanged('');
                        setState(() {
                          _registering = false;
                          _formKept = true;
                        });
                        if (_owned == null) unawaited(_loadOwned());
                      }, onSaved: (vin) {
                        setState(() {
                          _registering = false;
                          _formKept = false;
                          _search.text = vin;
                        });
                        _searchChanged(vin);
                        unawaited(_loadOwned());
                      }))),
                if (!_registering) ...[
                  TextField(
                      controller: _search,
                      onChanged: _searchChanged,
                      decoration: const InputDecoration(
                          hintText: 'ابحث برقم الهيكل أو اسم المركبة',
                          prefixIcon: Icon(Icons.search))),
                  const SizedBox(height: 12),
                  if (_deletedName case final name?) ...[
                    Semantics(
                        liveRegion: true,
                        child: Text('حُذفت $name.',
                            style:
                                TextStyle(color: Palette.of(context).success))),
                    const SizedBox(height: 12),
                  ],
                  if (_search.text.trim().isEmpty)
                    ..._ownedSection()
                  else if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_error != null)
                    Text(_error!,
                        style: TextStyle(color: Palette.of(context).error))
                  else if (_results.isEmpty)
                    const Text('لا توجد مركبات مطابقة.')
                  else
                    ..._results.map(_row),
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
                      label: Text(_formKept
                          ? 'متابعة إضافة المركبة'
                          : 'إضافة مركبة جديدة')),
                ],
              ],
            )),
      ),
    ));
  }
}

/// نموذج إضافة مركبة جديدة داخل ورقة الاختيار، بخطوات مرقّمة:
/// 1–7 الشركة، الموديل، السنة، الجيل/الفئة، المحرك، الوقود، ناقل الحركة
/// ([VehicleSpecForm]) ← 8 رقم الهيكل (يُقرأ من الجهاز أو يُدخل يدوياً، ويُفك
/// ترميزه لملء الخطوات السابقة) مع الاسم وعداد المسافة ← 9 التأكيد والحفظ في
/// قاعدة بيانات الباك إند. كل خطوة تقبل الإدخال اليدوي، وفشل فك الترميز أو
/// غياب المركبة عن الكتالوج لا يمنع التسجيل.
class _VehicleRegistrationForm extends StatefulWidget {
  const _VehicleRegistrationForm({this.onSaved, this.onShowMine});
  final void Function(String vin)? onSaved;

  /// بلغ الحساب حد السيارات ويريد حذف واحدة.
  final VoidCallback? onShowMine;

  @override
  State<_VehicleRegistrationForm> createState() =>
      _VehicleRegistrationFormState();
}

class _VehicleRegistrationFormState extends State<_VehicleRegistrationForm> {
  final TextEditingController _vinController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _odometerController = TextEditingController();
  VehicleSpecDraft? _draftOrNull;
  VehicleSpecDraft get _draft => _draftOrNull!;
  final GlobalKey _vinSectionKey = GlobalKey();
  final FocusNode _vinFocus = FocusNode();

  /// هل رقم الهيكل في الحقل مقروء من الجهاز (وليس إدخالاً يدوياً)؟
  bool _vinFromDevice = false;
  bool _vinReading = false;

  /// نتيجة فك ترميز VIN الحالي (محلية ثم مدمجة مع NHTSA إن طُلبت).
  VinDecodeResult? _decode;
  bool _decodingOnline = false;
  bool _onlineDone = false;
  int _decodeGeneration = 0;

  /// مصدر القيمة في حقل العداد: ecu بعد القراءة من السيارة، ويصبح manual
  /// عند أي تعديل يدوي. null = لم يُدخل شيء بعد.
  OdometerSource? _odometerSource;
  bool _odometerReading = false;

  /// أقصى قراءة عداد مقبولة في الإدخال (للتحقق من الأخطاء المطبعية فقط).
  static const double _maxOdometerKm = 2000000;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // الكتالوج من المتحكم (المشترك في التطبيق، بديل وهمي في الاختبارات).
    _draftOrNull ??=
        VehicleSpecDraft(catalog: context.controller.vehicleCatalog)
          ..addListener(_changed);
  }

  @override
  void dispose() {
    _decodeGeneration++;
    _draftOrNull?.removeListener(_changed);
    _draftOrNull?.dispose();
    _vinFocus.dispose();
    _vinController.dispose();
    _nameController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _showHint(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// الاسم المقترح عند ترك حقل الاسم فارغاً.
  String? get _suggestedName {
    final parts = <String>[
      if (_draft.makeName != null) _draft.makeName!,
      if (_draft.modelName != null) _draft.modelName!,
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  // ---- رقم الهيكل وفك ترميزه -----------------------------------------------

  void _vinChanged(String text) {
    // أي تعديل يدوي بعد القراءة يغيّر مصدر VIN إلى "manual".
    if (_vinFromDevice) setState(() => _vinFromDevice = false);
    _decodeIfComplete();
  }

  /// فك ترميز فوري بلا إنترنت عند اكتمال 17 محرفاً صالحاً، ثم NHTSA تلقائياً
  /// لأرقام أمريكا الشمالية فقط (لغيرها بطلب صريح من المستخدم).
  void _decodeIfComplete() {
    final vin = VehicleVin.normalize(_vinController.text);
    if (!VehicleVin.isValid(vin)) {
      if (_decode != null) {
        _decodeGeneration++;
        setState(() {
          _decode = null;
          _decodingOnline = false;
          _onlineDone = false;
        });
      }
      return;
    }
    if (_decode?.vin == vin) return;
    final offline = context.controller.vinDecoder.decodeOffline(vin);
    _decodeGeneration++;
    setState(() {
      _decode = offline;
      _onlineDone = false;
      _decodingOnline = false;
    });
    if (offline != null) _draft.applyVin(offline);
    if (VinDecoder.prefersOnlineLookup(vin)) unawaited(_decodeOnline());
  }

  Future<void> _decodeOnline() async {
    final vin = _decode?.vin;
    if (vin == null || _decodingOnline) return;
    final generation = ++_decodeGeneration;
    setState(() => _decodingOnline = true);
    final result = await context.controller.vinDecoder.decode(vin);
    if (!mounted || generation != _decodeGeneration) return;
    setState(() {
      _decodingOnline = false;
      _onlineDone = true;
      if (result != null) _decode = result;
    });
    if (result != null) _draft.applyVin(result);
  }

  void _applyDecode() {
    final result = _decode;
    if (result == null) return;
    final applied = _draft.applyVin(result, overwrite: true);
    _showHint(applied.isEmpty
        ? 'لا توجد بيانات قابلة للتطبيق من رقم الهيكل.'
        : 'طُبّقت بيانات رقم الهيكل — راجعها وصحّح ما يلزم.');
  }

  Future<void> _scrollToVin() async {
    final target = _vinSectionKey.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(target,
        alignment: 0.1, duration: AppMotion.duration(context, AppMotion.card));
    if (mounted) _vinFocus.requestFocus();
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
      _decodeIfComplete();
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
    final vin = VehicleVin.normalize(_vinController.text);
    final make = _draft.makeName;
    final model = _draft.modelName;
    final year = _draft.year;

    if (make == null || model == null || year == null) {
      _showHint('اختر الماركة والموديل وسنة الصنع من القوائم '
          '(أو أدخلها يدوياً إن لم تجدها).');
      return;
    }

    final name = _nameController.text.trim().isEmpty
        ? (_suggestedName ?? '')
        : _nameController.text.trim();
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
    final manufacturerId = _draft.manufacturer?.id;

    final saved = await controller.saveVehicleDetails(
      name: name,
      vin: vin,
      vinSource: _vinFromDevice ? 'device' : 'manual',
      make: make,
      model: model,
      year: year,
      specs: _draft.toSpecs(),
      selectAfterSave: false,
    );
    if (!mounted) return;
    if (saved != null) {
      if (manufacturerId != null) {
        unawaited(controller.vehicleCatalog
            .recordManufacturerSelection(manufacturerId));
      }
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
    final vinValid = VehicleVin.isValid(_vinController.text);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // اختصار: رقم الهيكل يملأ الخطوات 1–7 تلقائياً.
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('registration-vin-shortcut'),
                onPressed: _scrollToVin,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: const Text('لديك رقم الهيكل؟ املأ البيانات تلقائياً'),
              ),
            ),
            const SizedBox(height: 4),

            // 1–7) الشركة ← ناقل الحركة.
            VehicleSpecForm(draft: _draft),

            // 8) رقم الهيكل (VIN) — يُقرأ من الجهاز أو يُدخل يدوياً.
            VehicleStep(
              key: _vinSectionKey,
              number: 8,
              done: vinValid,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('رقم الهيكل (VIN)',
                      style: TextStyle(
                          color: palette.textMuted,
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _vinController,
                    focusNode: _vinFocus,
                    maxLength: 17,
                    textCapitalization: TextCapitalization.characters,
                    textDirection: TextDirection.ltr,
                    onChanged: _vinChanged,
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
                  OutlinedButton.icon(
                    onPressed:
                        !_vinReading && !_odometerReading && !controller.busy
                            ? _readVinFromDevice
                            : null,
                    icon: _vinReading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.travel_explore_rounded, size: 18),
                    label: Text(_vinReading
                        ? 'جارٍ قراءة VIN...'
                        : 'قراءة VIN من الجهاز'),
                  ),
                  AnimatedSize(
                    duration: AppMotion.sizeDuration(context, AppMotion.card),
                    curve: AppMotion.standard,
                    alignment: AlignmentDirectional.topStart,
                    child: _decode == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: _VinDecodeCard(
                              key: ValueKey('vin-decode:${_decode!.vin}'),
                              result: _decode!,
                              draft: _draft,
                              loading: _decodingOnline,
                              onlineDone: _onlineDone,
                              onApply: _applyDecode,
                              onLookupOnline: _decodeOnline,
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),

                  // اسم المركبة — إدخال حر (يُقترح من الشركة والموديل).
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                        fontSize: AppFontSize.body, color: palette.text),
                    decoration: InputDecoration(
                      hintText: _suggestedName == null
                          ? 'مثال: سيارة العائلة / كامري 2019'
                          : 'اسم المركبة (افتراضياً: $_suggestedName)',
                      prefixIcon: const Icon(Icons.directions_car_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // عداد المسافة — اختياري: يُقرأ من السيارة أو يُدخل يدوياً.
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
                      final next =
                          text.trim().isEmpty ? null : OdometerSource.manual;
                      if (_odometerSource != next) {
                        setState(() => _odometerSource = next);
                      }
                    },
                    style: TextStyle(
                        fontSize: AppFontSize.body, color: palette.text),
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
                  OutlinedButton.icon(
                    key: const ValueKey('registration-read-odometer'),
                    onPressed:
                        !_odometerReading && !_vinReading && !controller.busy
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
                  const SizedBox(height: 6),
                  Text(
                      'إن لم تدعم سيارتك قراءة العداد، أدخله يدوياً كما يظهر في '
                      'لوحة العدادات.',
                      style: TextStyle(
                          color: palette.textMuted,
                          fontSize: AppFontSize.micro)),
                ],
              ),
            ),

            // 9) التأكيد والحفظ.
            VehicleStep(
              number: 9,
              done: false,
              child: _RegistrationSummary(
                draft: _draft,
                vin: VehicleVin.normalize(_vinController.text),
                name: _nameController.text.trim().isEmpty
                    ? _suggestedName
                    : _nameController.text.trim(),
              ),
            ),

            // التسجيل — يرسل التفاصيل إلى قاعدة بيانات الباك إند.
            ElevatedButton.icon(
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

            if (controller.vehicleLimitReached) ...[
              const SizedBox(height: 8),
              // سيارات حساب الأسطول يملكها مالكه، فلا يحذفها غيره.
              if (controller.auth?.account?.type == AccountType.fleetManaged)
                DiagNotice(
                  icon: Icons.warning_amber_rounded,
                  color: palette.warning,
                  message: 'بلغ الأسطول الحد الأقصى لعدد السيارات. '
                      'تواصل مع مالك الأسطول.',
                )
              else
                DiagNotice(
                  icon: Icons.warning_amber_rounded,
                  color: palette.warning,
                  message: 'بلغت الحد الأقصى لعدد السيارات. احذف سيارة لا '
                      'تحتاجها، ثم أضف الجديدة. ما كتبته هنا يبقى كما هو.',
                  action: OutlinedButton(
                      onPressed: widget.onShowMine,
                      child: const Text('عرض سياراتي')),
                ),
            ] else if (controller.vehicleDetailsError != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.vehicleDetailsError!,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// نتيجة فك ترميز VIN: ما استُنتج ومن أين، مع التطبيق على الحقول والبحث
/// المفصّل عبر NHTSA عند الطلب. كل قيمة اقتراح قابل للتصحيح.
class _VinDecodeCard extends StatelessWidget {
  const _VinDecodeCard({
    super.key,
    required this.result,
    required this.draft,
    required this.loading,
    required this.onlineDone,
    required this.onApply,
    required this.onLookupOnline,
  });

  final VinDecodeResult result;
  final VehicleSpecDraft draft;
  final bool loading;
  final bool onlineDone;
  final VoidCallback onApply;
  final VoidCallback onLookupOnline;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final catalog = draft.catalog;
    final candidates = result.manufacturerIds
        .map(catalog.manufacturerById)
        .whereType<CatalogManufacturer>()
        .toList();
    final engine = VehicleSpecs(
      displacementL: result.displacementL,
      cylinders: result.cylinders,
      engineCode: result.engineCode,
      powerKw: result.powerKw,
    ).engineLabel();
    final rows = <(String, String)>[
      if (result.make != null) ('الشركة', result.make!),
      if (result.model != null) ('الموديل', result.model!),
      if (result.trim != null) ('الفئة', result.trim!),
      if (result.modelYear != null)
        (
          'سنة الموديل',
          result.modelYearReliable
              ? '${result.modelYear}'
              : '${result.modelYear} (تقديرية — تحقق منها)'
        ),
      if (engine != null) ('المحرك', engine),
      if (result.fuelType != null) ('الوقود', result.fuelType!.labelAr),
      if (result.transmission != null)
        ('ناقل الحركة', result.transmission!.labelAr),
      if (result.driveType != null) ('الدفع', result.driveType!.labelAr),
      if (result.bodyType != null) ('الهيكل', result.bodyType!.labelAr),
      if (result.plantCountry != null) ('بلد المصنع', result.plantCountry!),
    ];
    final nhtsa = result.sources.contains(VinDecodeSource.nhtsa);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.onPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.onPrimary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.qr_code_scanner_rounded,
                  size: 18, color: palette.onPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: Text('ما استُنتج من رقم الهيكل',
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w800,
                        color: palette.text)),
              ),
              if (loading)
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 6),
              PickerBadge(label: nhtsa ? 'محلي + NHTSA' : 'محلي'),
            ],
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty && candidates.length < 2)
            Text('لم يُتعرّف على الشركة من هذا الرقم — اختر البيانات يدوياً.',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted)),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(row.$1,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted)),
                  ),
                  Expanded(
                    child: Text(row.$2,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: palette.text)),
                  ),
                ],
              ),
            ),
          if (candidates.length > 1) ...[
            const SizedBox(height: 6),
            Text('الرمز مشترك بين عدة علامات — اختر علامتك:',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final make in candidates)
                ChoiceChip(
                  avatar: VehicleBrandLogo(
                      make: make.name, slug: make.logo, size: 22),
                  label: Text(make.name),
                  selected: draft.manufacturer?.id == make.id,
                  onSelected: (_) => draft.selectManufacturer(make),
                ),
            ]),
          ],
          for (final note in result.notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• $note',
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted)),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (rows.isNotEmpty)
                FilledButton.tonalIcon(
                  key: const ValueKey('vin-decode-apply'),
                  onPressed: onApply,
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: const Text('تطبيق على الحقول'),
                ),
              if (!nhtsa && !onlineDone)
                OutlinedButton.icon(
                  key: const ValueKey('vin-decode-online'),
                  onPressed: loading ? null : onLookupOnline,
                  icon: const Icon(Icons.public_rounded, size: 18),
                  label: const Text('بحث مفصّل عبر NHTSA'),
                ),
            ],
          ),
          if (!nhtsa && !onlineDone)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'يُرسل رقم الهيكل وحده إلى خدمة NHTSA الأمريكية العامة؛ '
                  'بياناتها أدق للسيارات المصنوعة لسوق أمريكا الشمالية.',
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted)),
            ),
        ],
      ),
    );
  }
}

/// ملخص التأكيد قبل الحفظ (الخطوة 9) مع تنبيهات صادقة عن دعم التشخيص.
class _RegistrationSummary extends StatelessWidget {
  const _RegistrationSummary({
    required this.draft,
    required this.vin,
    required this.name,
  });

  final VehicleSpecDraft draft;
  final String vin;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final specs = draft.toSpecs();
    final title = <String>[
      if (draft.makeName != null) draft.makeName!,
      if (draft.modelName != null) draft.modelName!,
      if (draft.year != null) '${draft.year}',
    ].join(' ');
    final summary = specs.summary();
    final notices = <(IconData, String)>[
      (
        Icons.memory_rounded,
        'الأنظمة المدعومة (المحرك، ABS، الوسائد...) تُكتشف من السيارة عند '
            'الاتصال بجهاز Freematics ONE+ — اختيار الطراز لا يعني دعمها.'
      ),
      if (draft.year != null && !VehicleCatalog.isYearSupported(draft.year!))
        (
          Icons.history_toggle_off_rounded,
          'سنة الصنع أقدم من ${VehicleCatalog.minSupportedYear}: قد لا تدعم '
              'المركبة OBD-II القياسي. يُسجَّل الطراز، والدعم يُحدَّد عند الاتصال.'
        ),
      if (draft.fuel?.isBatteryElectric ?? false)
        (
          Icons.electric_car_rounded,
          'المركبات الكهربائية لا تلتزم بقراءات OBD-II القياسية للمحرك؛ قد '
              'تكون البيانات الحية والفحص محدودة.'
        ),
      if (specs.customManufacturer || specs.customModel)
        (
          Icons.edit_note_rounded,
          'الشركة أو الموديل غير موجودين في الكتالوج — سيُحفظان كما أدخلتهما.'
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('تأكيد معلومات المركبة',
            style: TextStyle(
                color: palette.textMuted,
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  VehicleBrandLogo(
                      make: draft.makeName,
                      slug: draft.manufacturer?.logo,
                      size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty ? 'لم تُحدَّد المركبة بعد' : title,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: AppFontSize.body,
                              fontWeight: FontWeight.w800,
                              color: palette.text),
                        ),
                        if (summary.isNotEmpty)
                          Text(summary,
                              style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.textMuted)),
                        if (name != null && name!.isNotEmpty)
                          Text('الاسم: $name',
                              style: TextStyle(
                                  fontSize: AppFontSize.micro,
                                  color: palette.textMuted)),
                        if (VehicleVin.isValid(vin))
                          Text(vin,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: AppFontSize.micro,
                                  color: palette.textMuted)),
                      ],
                    ),
                  ),
                ],
              ),
              for (final notice in notices)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(notice.$1, size: 16, color: palette.textMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(notice.$2,
                            style: TextStyle(
                                fontSize: AppFontSize.micro,
                                height: 1.4,
                                color: palette.textMuted)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// مؤشر حالة مصغّر في شريط التطبيق — يفتح إدارة الجهاز عند الضغط.
///
/// [badgeKey] على الشارة نفسها: وجهة طيران بطاقة الترحيب عند الاتصال.
class _HomeStatusIndicator extends StatelessWidget {
  const _HomeStatusIndicator({
    required this.badgeKey,
    required this.phase,
    required this.pulse,
  });

  final GlobalKey badgeKey;
  final HomeConnectionPhase phase;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    // شريحة الحالة تفتح إدارة الجهاز (مساحة لمس ≥ 48، وتسمية مقروءة).
    return Semantics(
      button: true,
      hint: HomeConnectionStrings.of(context).badgeHint,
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
            child: KeyedSubtree(
              key: badgeKey,
              child: HomeConnectionBadge(
                phase: phase,
                status: controller.status,
                vehicleLink: controller.vehicleLink,
                pulse: pulse,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// بطاقة الترحيب المدمجة أعلى الرئيسية عند عدم الاتصال بجهاز التشخيص:
/// عنوان + شرح قصير + زر «الاتصال بالجهاز» يتحول إلى «جارٍ الاتصال…» ثم
/// «إعادة المحاولة» مع رسالة واضحة عند الفشل. تبقى ظاهرة حتى ينجح الاتصال
/// فعلاً، ثم تنطوي نحو شارة الحالة ([HomeScreen]).
///
/// [onConnect] = null: نسخة عرض فقط (طبقة الطيران في الـ Overlay).
class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.phase,
    required this.status,
    required this.onConnect,
    required this.onManageDevices,
  });

  final HomeConnectionPhase phase;
  final ObdConnectionStatus status;
  final VoidCallback? onConnect;
  final VoidCallback? onManageDevices;

  @override
  Widget build(BuildContext context) {
    final s = HomeConnectionStrings.of(context);
    final busy = phase == HomeConnectionPhase.connecting;
    final failed = phase == HomeConnectionPhase.failed;
    // البطاقة: #EEEEEE في الفاتح و#222831 في الداكن، بحافة #FFD369 في
    // الوضعين. النص بلون نص الوضع (#222831 على الفاتح 12.78:1، و#EEEEEE على
    // الداكن 12.78:1). زر الاتصال بلون الإبراز #FFD369 ونصه داكن (10.43:1).
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final heroFill = palette.surface;
    final onHero = palette.text;
    final heroButton = accent.accentColor;
    final onHeroButton = accent.onAccentColor;
    final heroError = palette.error;
    final leadIcon = failed
        ? Icons.bluetooth_disabled_rounded
        : busy
            ? Icons.bluetooth_searching_rounded
            : Icons.bluetooth_rounded;
    final actionLabel = busy
        ? s.busyAction(status)
        : failed
            ? s.retry
            : s.connect;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.md),
      decoration: BoxDecoration(
        color: heroFill,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: accent.accentColor, width: 1.5),
        boxShadow: AppElevation.level2(palette.isDark),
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
                  color: onHero.withValues(alpha: 0.10),
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: onHero.withValues(alpha: 0.14)),
                ),
                child: MotionSwitcher(
                  alignment: Alignment.center,
                  child: Icon(leadIcon,
                      key: ValueKey(leadIcon), color: onHero, size: 22),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.welcomeTitle,
                      style: TextStyle(
                        color: onHero,
                        fontWeight: FontWeight.w800,
                        fontSize: AppFontSize.title,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xxs),
                    Text(
                      s.welcomeBody,
                      style: TextStyle(
                        color: onHero.withValues(alpha: 0.86),
                        fontSize: AppFontSize.bodySmall,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // رسالة الفشل تظهر وتختفي بحجم متحرك (صفر عند تقليل الحركة).
          AnimatedSize(
            duration: AppMotion.sizeDuration(context, AppMotion.card),
            curve: AppMotion.emphasized,
            alignment: AlignmentDirectional.topStart,
            child: failed
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.md),
                    child: Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.md, vertical: AppSpace.sm),
                        decoration: BoxDecoration(
                          color: heroError.withValues(alpha: 0.12),
                          borderRadius: AppRadius.mdAll,
                          border: Border.all(
                              color: heroError.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(Icons.error_outline_rounded,
                                  color: onHero, size: AppSizes.iconSm),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text(
                                s.failedMessage,
                                style: TextStyle(
                                  color: onHero,
                                  fontSize: AppFontSize.caption,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: AppSpace.md),
          // عرض ضيق جداً (≈320): الرابط الثانوي تحت الزر بدل جانبه.
          LayoutBuilder(builder: (context, constraints) {
            final connectButton = MotionPress(
              child: FilledButton.icon(
                key: const ValueKey('home-connect-button'),
                // الإجراء الأساسي للبطاقة بلون الإبراز #FFD369 لتوضيحه؛ أثناء
                // الاتصال يبقى بلونه (عملية جارية، لا «معطّل»).
                style: FilledButton.styleFrom(
                  backgroundColor: heroButton,
                  foregroundColor: onHeroButton,
                  disabledBackgroundColor: heroButton.withValues(alpha: 0.88),
                  disabledForegroundColor: onHeroButton,
                  minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
                  shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.mdAll),
                  textStyle: const TextStyle(
                      fontSize: AppFontSize.body, fontWeight: FontWeight.w800),
                ),
                // أثناء الاتصال: معطّل (يمنع الطلبات المكررة). نسخة
                // الطيران بلا مستمع لكنها بنفس المظهر (IgnorePointer).
                onPressed: busy
                    ? null
                    : () {
                        AppHaptics.selection(context);
                        onConnect?.call();
                      },
                icon: busy
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: onHeroButton),
                      )
                    : Icon(
                        failed
                            ? Icons.refresh_rounded
                            : Icons.bluetooth_searching_rounded,
                        size: AppSizes.iconMd),
                label: MotionSwitcher(
                  duration: AppMotion.short,
                  alignment: Alignment.center,
                  child: Text(actionLabel,
                      key: ValueKey(actionLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
              ),
            );
            final manageButton = TextButton(
              style: TextButton.styleFrom(
                foregroundColor: onHero,
                minimumSize: const Size(0, AppSizes.minTouchTarget),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                textStyle: const TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700),
              ),
              onPressed: onManageDevices == null
                  ? null
                  : () {
                      AppHaptics.selection(context);
                      onManageDevices!();
                    },
              child: Text(s.manageDevices),
            );
            if (constraints.maxWidth < 300) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [connectButton, manageButton],
              );
            }
            return Row(
              children: [
                Expanded(child: connectButton),
                const SizedBox(width: AppSpace.xs),
                manageButton,
              ],
            );
          }),
        ],
      ),
    );
  }
}
