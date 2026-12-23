import 'package:flutter/widgets.dart';

import '../../models/fleet.dart';
import '../../services/health_backend_api.dart';

/// نصوص الأسطول بالعربية والإنجليزية.
class FleetStrings {
  const FleetStrings._(this.en);

  final bool en;

  static FleetStrings of(BuildContext context) => FleetStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('إدارة الأسطول', 'Fleet Management');
  String get signInTitle =>
      _t('أسطولك في حسابك', 'Your fleet is in your account');
  String get signInMessage => _t(
      'سجّل الدخول لإدارة سياراتك وسائقيك، أو لفتح السيارات المسندة إليك.',
      'Sign in to manage your vehicles and drivers, or to open the vehicles '
          'assigned to you.');
  String get noFleetTitle => _t('لا أسطول بعد', 'No fleet yet');
  String get noFleetOwner => _t(
      'أنشئ أسطولاً لتجمع سياراتك، وتضيف سائقيك، وتتابع الصيانة والأعطال من مكان '
          'واحد.',
      'Create a fleet to group your vehicles, add drivers, and follow '
          'maintenance and faults in one place.');
  String get noFleetMember => _t(
      'لم تُضف إلى أي أسطول بعد. اطلب من مالك الأسطول إضافتك.',
      'You have not been added to a fleet yet. Ask the fleet owner to add you.');
  String get createFleet => _t('إنشاء أسطول', 'Create a fleet');
  String get editFleet => _t('بيانات الأسطول', 'Fleet details');
  String get switchFleet => _t('تبديل الأسطول', 'Switch fleet');

  // ---- الأقسام ----
  String get vehicles => _t('السيارات', 'Vehicles');
  String get myVehicles => _t('سياراتي', 'My vehicles');
  String get members => _t('المستخدمون والسائقون', 'Users and drivers');
  String get assignments => _t('إسناد السيارات', 'Vehicle assignments');
  String get map => _t('خريطة الأسطول', 'Fleet map');
  String get alerts => _t('تنبيهات الأسطول', 'Fleet alerts');
  String get reports => _t('تقارير الأسطول', 'Fleet reports');
  String get assistant => _t('اسأل عن الأسطول', 'Ask about the fleet');
  String get settings => _t('إعدادات الأسطول', 'Fleet settings');
  String get audit => _t('سجل الإدارة', 'Admin log');
  String get sections => _t('الإدارة', 'Manage');
  String get attention => _t('تحتاج انتباهك', 'Needs attention');
  String get nothingUrgent => _t(
      'لا أعطال حرجة ولا صيانة متأخرة في السيارات التي وصلت بياناتها.',
      'No critical faults or overdue maintenance in the vehicles that sent '
          'data.');

  // ---- النموذج ----
  String get fleetName => _t('اسم الأسطول', 'Fleet name');
  String get organization =>
      _t('الشركة أو الجهة (اختياري)', 'Company (optional)');
  String get description => _t('الوصف (اختياري)', 'Description (optional)');
  String get contactEmail =>
      _t('بريد التواصل (اختياري)', 'Contact email (optional)');
  String get contactPhone =>
      _t('هاتف التواصل (اختياري)', 'Contact phone (optional)');
  String get businessType => _t('نوع النشاط', 'Type of business');
  String business(String? value) => switch (value) {
        'personal' => _t('عائلي أو شخصي', 'Family or personal'),
        'transport' => _t('نقل بضائع', 'Freight'),
        'delivery' => _t('توصيل', 'Delivery'),
        'taxi' => _t('نقل ركاب', 'Passenger transport'),
        'rental' => _t('تأجير سيارات', 'Car rental'),
        'construction' => _t('مقاولات', 'Construction'),
        'services' => _t('خدمات وصيانة ميدانية', 'Field services'),
        'government' => _t('جهة حكومية', 'Government'),
        'other' => _t('نشاط آخر', 'Other'),
        _ => _t('غير محدد', 'Not set'),
      };
  String get save => _t('حفظ', 'Save');
  String get cancel => _t('إلغاء', 'Cancel');
  String get done => _t('تم', 'Done');
  String get saved => _t('حُفظت التغييرات', 'Changes saved');
  String get created => _t('أُنشئ الأسطول', 'Fleet created');
  String get required => _t('هذا الحقل مطلوب', 'Required');
  String get retry => _t('إعادة المحاولة', 'Try again');
  String get more => _t('عرض المزيد', 'Show more');
  String get search => _t('بحث', 'Search');
  String get all => _t('الكل', 'All');

  // ---- اللوحة ----
  String metric(FleetMetric value) => switch (value) {
        FleetMetric.totalVehicles => _t('السيارات', 'Vehicles'),
        FleetMetric.connectedVehicles => _t('متصلة الآن', 'Connected now'),
        FleetMetric.movingVehicles => _t('تتحرك', 'Moving'),
        FleetMetric.stationaryVehicles => _t('واقفة', 'Stationary'),
        FleetMetric.unavailableVehicles => _t('بلا بيانات', 'No data'),
        FleetMetric.criticalVehicles => _t('عطل حرج', 'Critical fault'),
        FleetMetric.maintenanceDueVehicles =>
          _t('صيانة قريبة', 'Maintenance due'),
        FleetMetric.maintenanceOverdueVehicles => _t('صيانة متأخرة', 'Overdue'),
        FleetMetric.totalDistanceKm => _t('المسافة', 'Distance'),
        FleetMetric.totalFuelLiters => _t('الوقود', 'Fuel'),
        FleetMetric.totalTrips => _t('الرحلات', 'Trips'),
        FleetMetric.totalDrivers => _t('السائقون', 'Drivers'),
        FleetMetric.averageHealthScore => _t('متوسط الصحة', 'Average health'),
      };
  String get healthScore => _t('متوسط صحة الأسطول', 'Average fleet health');
  String scoredFrom(int scored, int total) => _t(
      'من $scored سيارة مُقيَّمة من أصل $total',
      'From $scored assessed of $total vehicles');
  String get noScore =>
      _t('لا تقييم صحة كافٍ بعد', 'No health assessments yet');
  String updated(String when) => _t('آخر تحديث: $when', 'Updated: $when');
  String get offlineCopy =>
      _t('نسخة محفوظة على الهاتف', 'Saved copy on this phone');
  String get km => _t('كم', 'km');
  String get liters => _t('لتر', 'L');
  String get noData => _t('لا بيانات', 'No data');

  // ---- السيارة ----
  String state(FleetVehicleState value) => switch (value) {
        FleetVehicleState.critical => _t('عطل حرج', 'Critical fault'),
        FleetVehicleState.warning => _t('تحذير', 'Warning'),
        FleetVehicleState.maintenance =>
          _t('تحتاج صيانة', 'Maintenance required'),
        FleetVehicleState.healthy => _t('سليمة', 'Healthy'),
        FleetVehicleState.disconnected => _t('منقطعة', 'Disconnected'),
        FleetVehicleState.unavailable => _t('بلا بيانات', 'No data'),
      };
  String freshness(DataFreshness value) => switch (value) {
        DataFreshness.live => _t('مباشر', 'Live'),
        DataFreshness.recent => _t('حديث', 'Recent'),
        DataFreshness.historical => _t('خلال اليوم', 'Within a day'),
        DataFreshness.stale => _t('قديم', 'Stale'),
        DataFreshness.unavailable => _t('لم تصل بيانات', 'Never received'),
      };
  String motion(FleetMotion value) => switch (value) {
        FleetMotion.moving => _t('تتحرك', 'Moving'),
        FleetMotion.stationary => _t('واقفة', 'Stationary'),
        FleetMotion.unknown => _t('الحركة غير معروفة', 'Motion unknown'),
      };
  String get driver => _t('السائق', 'Driver');
  String get noDriver => _t('بلا سائق', 'No driver');
  String get odometer => _t('العداد', 'Odometer');
  String get fuel => _t('الوقود', 'Fuel');
  String get health => _t('الصحة', 'Health');
  String get faults => _t('الأعطال', 'Faults');
  String get nextService => _t('الصيانة القادمة', 'Next service');
  String get outOfService => _t('خارج الخدمة', 'Out of service');
  String get searchVehicles =>
      _t('الاسم أو اللوحة أو رقم الهيكل', 'Name, plate or VIN');
  String get noVehicles => _t('لا سيارات بعد', 'No vehicles yet');
  String get noVehiclesNote => _t('أضف سيارة مسجّلة، أو سجّل سيارة جديدة.',
      'Add a registered vehicle, or register a new one.');
  String get noAssigned => _t(
      'لم تُسند إليك سيارة بعد.', 'No vehicle has been assigned to you yet.');
  String get noMatch => _t('لا نتائج مطابقة', 'No matches');
  String get noMatchNote =>
      _t('غيّر البحث أو الفلتر.', 'Change the search or the filter.');
  String get addVehicle => _t('إضافة سيارة', 'Add a vehicle');
  String get editVehicle => _t('تعديل بيانات الأسطول', 'Edit fleet details');
  String get plate => _t('رقم اللوحة', 'License plate');
  String get color => _t('اللون', 'Color');
  String get notes => _t('ملاحظات', 'Notes');
  String get inService => _t('في الخدمة', 'In service');
  String get vehicleAdded => _t('أُضيفت السيارة إلى الأسطول', 'Vehicle added');
  String get removeVehicle => _t('إخراج من الأسطول', 'Remove from the fleet');
  String get removeVehicleNote => _t(
      'لن يراها السائقون بعد الآن. تبقى السيارة وكل سجلاتها لمالكها.',
      'Drivers will no longer see it. The vehicle and its records stay with '
          'its owner.');
  String get otherVehicle =>
      _t('مركبة خارج الأسطول', 'A vehicle outside the fleet');
  String get openVehicle => _t('فتح السيارة', 'Open the vehicle');
  String get current => _t('المعروضة الآن', 'Open now');
  String opened(String name) => _t('تعرض الآن: $name', 'Now viewing: $name');
  String get viewOnlyTitle => _t('عرض فقط', 'View only');
  String get viewOnly => _t(
      'تعرض هذه السيارة من الأسطول. قراءات الجهاز المتصل لا تُنسب إليها حتى تؤكد '
          'أنه موصول بها.',
      'You are viewing this vehicle from the fleet. Readings from a connected '
          'device are not recorded for it until you confirm it is plugged in '
          'there.');
  String get whichCarTitle =>
      _t('هل الجهاز في هذه السيارة؟', 'Is the device in this vehicle?');
  String get whichCar => _t(
      'كان الجهاز يقرأ رقم هيكل هذه السيارة، ولم يصله الرقم هذه المرة. إن نقلته '
          'إلى سيارة أخرى فاخترها، وإلا فأكّد لتبدأ القراءة.',
      'The device used to read this vehicle\'s VIN, but got none this time. '
          'If you moved it to another vehicle, select that one. Otherwise '
          'confirm to start reading.');
  String get deviceIsHere =>
      _t('الجهاز موصول بهذه السيارة', 'The device is in this vehicle');

  // ---- المستخدمون ----
  String role(FleetRole value) => switch (value) {
        FleetRole.owner => _t('مالك الأسطول', 'Fleet owner'),
        FleetRole.manager => _t('مدير أسطول', 'Fleet manager'),
        FleetRole.driver => _t('سائق', 'Driver'),
        FleetRole.viewer => _t('مشاهد', 'Viewer'),
      };
  String roleNote(FleetRole value) => switch (value) {
        FleetRole.owner => _t('كل الصلاحيات', 'Full access'),
        FleetRole.manager => _t('يدير السيارات والسائقين بحسب صلاحياته',
            'Manages vehicles and drivers within their permissions'),
        FleetRole.driver => _t('يقود السيارات المسندة إليه فقط',
            'Drives only the vehicles assigned to them'),
        FleetRole.viewer =>
          _t('يشاهد ولا يغيّر شيئاً', 'Can look but not change anything'),
      };
  String memberStatus(FleetMemberStatus value) => switch (value) {
        FleetMemberStatus.active => _t('نشط', 'Active'),
        FleetMemberStatus.pendingActivation =>
          _t('لم يدخل بعد', 'Has not signed in yet'),
        FleetMemberStatus.suspended => _t('موقوف', 'Suspended'),
        FleetMemberStatus.revoked => _t('أُلغي الوصول', 'Access revoked'),
      };
  String get searchMembers => _t('الاسم أو اسم المستخدم', 'Name or username');
  String get noMembers => _t('لا مستخدمين بعد', 'No users yet');
  String get noMembersNote => _t(
      'أنشئ حساباً لكل سائق ليدخل باسمه ويرى سياراته فقط.',
      'Create an account for each driver, so they sign in as themselves and '
          'see only their vehicles.');
  String get addMember => _t('إضافة سائق أو مستخدم', 'Add a driver or user');
  String get fullName => _t('الاسم', 'Name');
  String get emailOptional => _t('البريد (اختياري)', 'Email (optional)');
  String get emailNote => _t('يبقى غير مؤكد حتى يؤكده صاحبه بالرمز.',
      'It stays unconfirmed until its owner confirms it with a code.');
  String get roleLabel => _t('الدور', 'Role');
  String get vehicleAccess => _t('السيارات', 'Vehicles');
  String get allVehicles => _t('كل سيارات الأسطول', 'All fleet vehicles');
  String vehiclesCount(int count) =>
      _t('السيارات المحددة: $count', 'Selected vehicles: $count');
  String get chooseVehicles => _t('اختيار السيارات', 'Choose vehicles');
  String get createMember => _t('إنشاء الحساب', 'Create account');
  String get handOver => _t('سلّم الدعوة للسائق', 'Hand over the invitation');
  String get handOverPrivate => _t(
      'يختار السائق كلمة مروره بنفسه، ولا تراها أنت.',
      'The driver chooses their own password. You never see it.');
  String get invitationCode => _t('رمز الدعوة', 'Invitation code');
  String invitationUntil(String when) =>
      _t('صالح حتى $when', 'Valid until $when');
  String get invitationEmailed => _t('أُرسل الرمز أيضاً إلى بريد السائق.',
      'The code was also sent to the driver’s email.');
  String get handOverNote => _t(
      'يظهر الرمز هذه المرة فقط ويعمل مرة واحدة. سلّمه للسائق مباشرة، لا في '
          'مجموعة.',
      'This code is shown only now and works once. Give it to the driver '
          'directly, not in a group.');
  String invitationText(String username, String code) => _t(
      'دعوة DriveScope\nاسم المستخدم: $username\nرمز الدعوة: $code\n'
          'افتح التطبيق واختر «لدي دعوة من مدير الأسطول».',
      'DriveScope invitation\nUsername: $username\nInvitation code: $code\n'
          'Open the app and choose “I have an invitation from my fleet '
          'manager”.');
  String get copy => _t('نسخ الدعوة', 'Copy invitation');
  String get copied => _t('نُسخت الدعوة', 'Invitation copied');
  String get alreadyActive => _t('الحساب موجود ومفعّل، ولا يحتاج إلى دعوة.',
      'The account exists and is active. It needs no invitation.');
  String get noInvitation => _t(
      'لم يصدر رمز لأن الحساب موقوف. أعد تفعيله ثم أنشئ رمزاً.',
      'No code was issued because the account is suspended. Reactivate it, '
          'then create a code.');
  String get invitationsUnavailable => _t(
      'الدعوات غير متاحة على الخادم بعد. لم يتغير شيء.',
      'Invitations are not available on the server yet. Nothing was changed.');
  String get permissions => _t('الصلاحيات', 'Permissions');
  String get permissionsNote => _t(
      'تستطيع منح ما تملكه أنت فقط. الخادم يتحقق من كل صلاحية.',
      'You can only grant what you have yourself. The server checks every '
          'permission.');
  String get sensitive => _t('حساسة', 'Sensitive');
  String get confirmSensitive =>
      _t('منح صلاحيات حساسة؟', 'Grant sensitive permissions?');
  String get grant => _t('منح', 'Grant');
  String get suspend => _t('إيقاف الحساب', 'Suspend account');
  String get suspendNote => _t(
      'يخرج من كل أجهزته فوراً ولا يستطيع الدخول. يبقى سجله محفوظاً.',
      'They are signed out everywhere at once and cannot sign in. Their '
          'history is kept.');
  String get activate => _t('إعادة التفعيل', 'Reactivate');
  String get resetAccess => _t('رمز دعوة جديد', 'New invitation code');
  String get resetAccessNote => _t(
      'تُلغى كلمة مروره الحالية ويخرج من كل أجهزته، ثم يختار كلمة جديدة بالرمز.',
      'Their current password stops working and they are signed out '
          'everywhere. They choose a new one with the code.');
  String get memberUpdated => _t('حُدّث المستخدم', 'User updated');

  String group(FleetPermissionGroup value) => switch (value) {
        FleetPermissionGroup.vehicle => _t('المركبة', 'Vehicle'),
        FleetPermissionGroup.diagnostics => _t('التشخيص', 'Diagnostics'),
        FleetPermissionGroup.maintenance => _t('الصيانة', 'Maintenance'),
        FleetPermissionGroup.trips => _t('الرحلات', 'Trips'),
        FleetPermissionGroup.tools => _t('الأدوات', 'Tools'),
        FleetPermissionGroup.administration =>
          _t('إدارة الأسطول', 'Fleet administration'),
      };
  String permission(FleetPermission value) => switch (value) {
        FleetPermission.viewVehicle =>
          _t('عرض بيانات المركبة', 'View vehicle information'),
        FleetPermission.editVehicle =>
          _t('تعديل بيانات المركبة', 'Edit vehicle information'),
        FleetPermission.updateOdometer =>
          _t('تحديث العداد', 'Update the odometer'),
        FleetPermission.runDiagnostics =>
          _t('الفحص الشامل', 'Run comprehensive diagnostics'),
        FleetPermission.readDtc => _t('قراءة الأكواد', 'Read fault codes'),
        FleetPermission.clearDtc => _t('مسح الأكواد', 'Clear fault codes'),
        FleetPermission.viewLiveData => _t('البيانات الحية', 'View live data'),
        FleetPermission.viewDiagnosticHistory =>
          _t('سجل الفحوصات', 'View diagnostic history'),
        FleetPermission.viewHealthHistory =>
          _t('سجل الصحة', 'View health history'),
        FleetPermission.viewMaintenance =>
          _t('عرض الصيانة', 'View maintenance'),
        FleetPermission.createMaintenance =>
          _t('تسجيل صيانة', 'Add maintenance records'),
        FleetPermission.recordTrips => _t('تسجيل الرحلات', 'Record trips'),
        FleetPermission.viewRoutes =>
          _t('عرض مسارات GPS والمواقع', 'View GPS routes and locations'),
        FleetPermission.viewFuel =>
          _t('عرض استهلاك الوقود', 'View fuel consumption'),
        FleetPermission.useAssistant =>
          _t('المساعد الذكي', 'Use the AI assistant'),
        FleetPermission.generateReports =>
          _t('إنشاء تقارير PDF', 'Generate PDF reports'),
        FleetPermission.useGarage =>
          _t('وضع القيادة والمجسّم', 'Driving mode and 3D garage'),
        FleetPermission.manageUsers =>
          _t('إدارة المستخدمين', 'Manage fleet users'),
        FleetPermission.manageVehicles =>
          _t('إدارة سيارات الأسطول', 'Manage fleet vehicles'),
        FleetPermission.manageAssignments =>
          _t('إسناد السيارات', 'Manage vehicle assignments'),
        FleetPermission.viewStatistics =>
          _t('إحصاءات الأسطول', 'View fleet statistics'),
        FleetPermission.exportReports =>
          _t('تصدير تقارير الأسطول', 'Export fleet reports'),
        FleetPermission.viewAudit => _t('سجل الإدارة', 'View the admin log'),
      };
  String get lockedTitle => _t('غير متاح لك', 'Not available to you');
  String locked(FleetPermission value) => _t(
      'تحتاج صلاحية «${permission(value)}» على هذه المركبة. اطلبها من مالك '
          'الأسطول.',
      'You need the “${permission(value)}” permission on this vehicle. Ask the '
          'fleet owner.');
  String get lockedShort => _t('بلا صلاحية', 'No permission');

  // ---- الإسناد ----
  String get currentAssignments => _t('الحالية', 'Current');
  String get history => _t('السابقة', 'Past');
  String get assign => _t('إسناد سيارة', 'Assign a vehicle');
  String get chooseVehicle => _t('اختر السيارة', 'Choose the vehicle');
  String get chooseDriver => _t('اختر السائق', 'Choose the driver');
  String get from => _t('من', 'From');
  String get until => _t('حتى', 'Until');
  String get openEnded => _t('بلا نهاية', 'No end date');
  String get temporary => _t('إسناد مؤقت', 'Temporary assignment');
  String get upcoming => _t('يبدأ لاحقاً', 'Starts later');
  String get endAssignment => _t('إنهاء الإسناد', 'End assignment');
  String get endAssignmentNote => _t(
      'لن يصل السائق إلى السيارة بعد الآن. يبقى سجل السيارة كاملاً.',
      'The driver loses access to the vehicle. The vehicle’s history is kept.');
  String get assigned => _t('أُسندت السيارة', 'Vehicle assigned');
  String get ended => _t('انتهى الإسناد', 'Assignment ended');
  String get noAssignments => _t('لا إسناد هنا', 'No assignments here');
  String get noAssignmentsNote => _t('أسند سيارة إلى سائق ليستطيع فتحها.',
      'Assign a vehicle to a driver so they can open it.');

  // ---- الخريطة ----
  String location(DataFreshness value) => switch (value) {
        DataFreshness.live => _t('موقع مباشر', 'Live location'),
        DataFreshness.recent ||
        DataFreshness.historical =>
          _t('آخر موقع معروف', 'Last known location'),
        DataFreshness.stale => _t('موقع قديم', 'Stale location'),
        DataFreshness.unavailable =>
          _t('الموقع غير متاح', 'Location unavailable'),
      };
  String get noLocations => _t('لا مواقع لعرضها', 'No locations to show');
  String get noLocationsNote => _t(
      'يظهر موقع السيارة حين يوافق سائقها على مشاركته أثناء الرحلات.',
      'A vehicle appears when its driver agrees to share location during '
          'trips.');
  String withoutLocation(int count) =>
      _t('بلا موقع: $count', 'No location: $count');
  String get fitAll => _t('إظهار كل السيارات', 'Show all vehicles');
  String get streets => _t('خريطة الشوارع', 'Street map');
  String get streetsAsk => _t('إظهار خريطة الشوارع؟', 'Show the street map?');
  String get streetsNote => _t(
      'تُطلب صور الخريطة من OpenStreetMap، فيعرف المنطقة المعروضة. لا تُرسل '
          'أسماء السيارات ولا السائقين.',
      'Map images come from OpenStreetMap, which sees the area you are '
          'viewing. Vehicle and driver names are not sent.');
  String get show => _t('إظهار', 'Show');

  // ---- التنبيهات ----
  String get noAlerts => _t('لا تنبيهات', 'No alerts');
  String get noAlertsNote => _t(
      'تظهر هنا الأعطال الحرجة والصيانة المتأخرة وانقطاع البيانات لكل السيارات.',
      'Critical faults, overdue maintenance and lost data for all vehicles '
          'appear here.');
  String get unknownVehicle => _t('سيارة غير معروفة', 'Unknown vehicle');

  // ---- التقارير ----
  String period(FleetPeriod value) => switch (value) {
        FleetPeriod.today => _t('اليوم', 'Today'),
        FleetPeriod.week => _t('هذا الأسبوع', 'This week'),
        FleetPeriod.month => _t('هذا الشهر', 'This month'),
        FleetPeriod.year => _t('هذه السنة', 'This year'),
        FleetPeriod.custom => _t('فترة أخرى', 'Custom'),
      };
  String get compareBy => _t('المقارنة حسب', 'Compare by');
  String get distance => _t('المسافة', 'Distance');
  String get consumption => _t('الاستهلاك', 'Consumption');
  String get per100 => _t('لتر/100 كم', 'L/100 km');
  String get trips => _t('الرحلات', 'Trips');
  String get cost => _t('تكلفة الصيانة', 'Maintenance cost');
  String get repeatedFaults => _t('أعطال متكررة', 'Repeated faults');
  String get driverActivity => _t('نشاط السائقين', 'Driver activity');
  String get driverNote => _t(
      'الرحلات المرتبطة بسائق معروف فقط. ليست تقييماً للسائق.',
      'Only trips linked to a known driver. This is not a driver rating.');
  String get noReport =>
      _t('لا نشاط مسجّل في هذه الفترة', 'No recorded activity in this period');
  String get exportPdf => _t('تصدير PDF', 'Export PDF');
  String get reportTitle => _t('تقرير الأسطول', 'Fleet report');
  String missing(int count) =>
      _t('بلا هذا القياس: $count', 'Without this measurement: $count');

  // ---- الإعدادات ----
  String get shareLocation =>
      _t('مشاركة موقعي أثناء الرحلات', 'Share my location during trips');
  String get shareLocationNote => _t(
      'يراه من يملك صلاحية المواقع في الأسطول. يتوقف بانتهاء الرحلة، وتستطيع '
          'إيقافه في أي وقت.',
      'Visible to fleet users with the location permission. It stops when the '
          'trip ends, and you can turn it off at any time.');
  String get shareData => _t('ما يُرسل إلى الأسطول', 'What the fleet receives');
  String get shareDataNote => _t(
      'السرعة والوقود والبطارية والحرارة وعدد الأعطال، أثناء اتصال الجهاز بسيارة '
          'مسندة إليك.',
      'Speed, fuel, battery, temperature and number of faults, while the '
          'device is connected to a vehicle assigned to you.');
  String lastSent(String when) => _t('آخر إرسال: $when', 'Last sent: $when');
  String get nothingSent => _t('لم يُرسل شيء بعد', 'Nothing sent yet');
  String get noAudit => _t('لا عمليات مسجّلة', 'No recorded actions');
  String get auditFailed => _t('رُفضت', 'Denied');
  String get system => _t('النظام', 'System');
  String auditAction(String value) => switch (value) {
        'fleet.create' => _t('إنشاء الأسطول', 'Fleet created'),
        'fleet.update' => _t('تعديل بيانات الأسطول', 'Fleet updated'),
        'vehicle.add' => _t('إضافة سيارة', 'Vehicle added'),
        'vehicle.update' => _t('تعديل سيارة', 'Vehicle updated'),
        'vehicle.remove' => _t('إخراج سيارة', 'Vehicle removed'),
        'member.create' => _t('إنشاء حساب مستخدم', 'User created'),
        'member.role_change' => _t('تغيير دور', 'Role changed'),
        'member.permission_change' =>
          _t('تغيير صلاحيات', 'Permissions changed'),
        'member.suspend' => _t('إيقاف مستخدم', 'User suspended'),
        'member.activate' => _t('إعادة تفعيل مستخدم', 'User reactivated'),
        'member.reset_access' => _t('إعادة ضبط الدخول', 'Access reset'),
        'member.accept_invitation' => _t('قبول الدعوة', 'Invitation accepted'),
        'assignment.create' => _t('إسناد سيارة', 'Vehicle assigned'),
        'assignment.end' => _t('إنهاء إسناد', 'Assignment ended'),
        _ => value,
      };

  // ---- الأخطاء ----
  String get unavailableTitle =>
      _t('غير متاحة على الخادم بعد', 'Not available on the server yet');
  String error(HealthApiException error) => switch (error.code) {
        'USERNAME_TAKEN' => _t('اسم المستخدم مستخدم', 'Username is taken'),
        'EMAIL_TAKEN' =>
          _t('هذا البريد مستخدم لحساب آخر', 'This email is already used'),
        // خادم أقدم من الدعوات يطلب كلمة مرور مؤقتة لم يعد التطبيق يرسلها.
        _ when error.fieldErrors.containsKey('temporaryPassword') =>
          invitationsUnavailable,
        'VEHICLE_IN_OTHER_FLEET' =>
          _t('السيارة في أسطول آخر.', 'The vehicle is in another fleet.'),
        'VEHICLE_NOT_OWNED' || 'VEHICLE_NOT_FOUND' => _t(
            'هذه السيارة ليست مسجّلة باسمك.',
            'This vehicle is not registered to you.'),
        'ASSIGNMENT_OVERLAP' => _t(
            'السائق مسند إلى هذه السيارة في الفترة نفسها.',
            'The driver already has this vehicle in that period.'),
        'PERMISSION_EXCEEDS_OWN' => _t('لا تستطيع منح صلاحية لا تملكها.',
            'You can’t grant a permission you don’t have.'),
        'FLEET_LIMIT_REACHED' => _t('لحسابك أسطول واحد، وهذا الحد المتاح الآن.',
            'Your account already has a fleet. One is the limit for now.'),
        'VERSION_CONFLICT' => _t(
            'عدّلها شخص آخر للتو. حدّث الصفحة وأعد المحاولة.',
            'Someone else just changed this. Refresh and try again.'),
        _ when error.statusCode == 429 =>
          _t('طلبات كثيرة. انتظر قليلاً.', 'Too many requests. Wait a moment.'),
        _ => switch (error.kind) {
            HealthApiErrorKind.endpointUnavailable => error.isResourceNotFound
                ? _t('لم يعد هذا العنصر موجوداً.', 'This no longer exists.')
                : _t(
                    'إدارة الأسطول تحتاج تحديث الخادم. لا تُعرض أي أرقام حتى تصل '
                        'من الخادم فعلاً.',
                    'Fleet management needs a server update. No numbers are '
                        'shown until they really come from the server.'),
            HealthApiErrorKind.network || HealthApiErrorKind.timeout => _t(
                'تعذّر الاتصال بالخادم. تحقق من الإنترنت.',
                'Could not reach the server. Check your connection.'),
            HealthApiErrorKind.unauthorized => _t('لا تملك صلاحية هذه العملية.',
                'You don’t have permission to do this.'),
            _ => _t('لم تكتمل العملية. أعد المحاولة لاحقاً.',
                'That didn’t go through. Try again later.'),
          },
      };

  // ---- الوقت ----
  String ago(DateTime? at, DateTime now) {
    if (at == null) return '—';
    final age = now.toUtc().difference(at.toUtc());
    if (age.inSeconds < 60) return _t('الآن', 'just now');
    if (age.inMinutes < 60) {
      return _t('قبل ${age.inMinutes} دقيقة', '${age.inMinutes} min ago');
    }
    if (age.inHours < 24) {
      return _t('قبل ${age.inHours} ساعة', '${age.inHours} h ago');
    }
    return _t('قبل ${age.inDays} يوم', '${age.inDays} d ago');
  }
}
