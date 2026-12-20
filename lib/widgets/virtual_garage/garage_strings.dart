import 'package:flutter/widgets.dart';

import '../../data/garage_model_library.dart';
import '../../data/garage_store.dart';
import '../../models/body_signals.dart';
import '../../models/garage_model.dart';
import '../../services/body_signal_service.dart' show BodySignalIssue;
import '../../services/garage_health_map.dart';
import '../../services/vehicle_motion_tracker.dart';

class GarageStrings {
  const GarageStrings._(this.en);

  final bool en;

  static GarageStrings of(BuildContext context) => GarageStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('وضع القيادة', 'Driving mode');
  String get preparing => _t('جارٍ تجهيز المعرض…', 'Preparing the garage…');
  String get downloading => _t('جارٍ تنزيل المجسّم…', 'Downloading the model…');
  String get retry => _t('إعادة المحاولة', 'Try again');
  String get showPhoto => _t('عرض صورة سيارتي', 'Show my car photo');
  String get close => _t('إغلاق', 'Close');
  String get done => _t('تم', 'Done');
  String get noVehicle => _t('اختر مركبتك من الرئيسية لتظهر هنا.',
      'Choose your vehicle on Home to see it here.');
  String get chooseVehicle => _t('اختيار مركبة', 'Choose a vehicle');

  // ---- المطابقة ----
  String matchTitle(GarageMatchKind kind) => switch (kind) {
        GarageMatchKind.exact => _t('تطابق تام', 'Exact match'),
        GarageMatchKind.generation => _t('تطابق الجيل', 'Generation match'),
        GarageMatchKind.approximate => _t('شكل تقريبي', 'Approximate shape'),
        GarageMatchKind.underReview => _t('مجسّم قيد المراجعة', 'Under review'),
        GarageMatchKind.unavailable => _t('لا مجسّم متاح', 'No model'),
      };
  String matchExplain(GarageMatchKind kind) => switch (kind) {
        GarageMatchKind.exact => _t('المجسّم يطابق مواصفات سيارتك المسجّلة.',
            'The model matches your registered vehicle.'),
        GarageMatchKind.generation => _t(
            'المجسّم لجيل سيارتك نفسه، مع الفروق أدناه.',
            'The model is the same generation as your car, with the '
                'differences below.'),
        GarageMatchKind.approximate => _t(
            'لا يوجد مجسّم لسيارتك نفسها. هذا أقرب شكل متاح، وليس نسخة منها.',
            'There is no model of your exact car. This is the closest shape '
                'available, not a copy of it.'),
        GarageMatchKind.underReview => _t(
            'مجسّم سيارتك لم يُعتمد بعد. يمكنك عرض شكل عام حتى ذلك الحين.',
            'The model of your car is not approved yet. You can use a generic '
                'shape until then.'),
        GarageMatchKind.unavailable => _t('لا يوجد مجسّم مناسب لسيارتك الآن.',
            'There is no suitable model for your car yet.'),
      };
  String difference(GarageDifference value) => switch (value) {
        GarageDifference.genericShape => _t(
            'يمثل نوع الهيكل فقط، لا الشركة ولا الموديل',
            'Shows the body type only, not the make or model'),
        GarageDifference.bodyTypeUnknown =>
          _t('نوع هيكل سيارتك غير محدد', 'Your car’s body type is not set'),
        GarageDifference.bodyTypeDiffers =>
          _t('نوع الهيكل مختلف', 'Different body type'),
        GarageDifference.trimUnknown =>
          _t('الفئة غير مؤكدة', 'Trim not confirmed'),
        GarageDifference.trimDiffers => _t(
            'فئة مختلفة: قد تختلف الجنوط والزوائد',
            'Different trim: wheels and details may differ'),
        GarageDifference.yearUnknown =>
          _t('سنة الصنع غير محددة', 'Model year not set'),
        GarageDifference.yearOutside =>
          _t('سنة صنع مختلفة', 'Different model year'),
        GarageDifference.generationUnknown =>
          _t('الجيل غير مؤكد', 'Generation not confirmed'),
        GarageDifference.generationDiffers =>
          _t('جيل مختلف', 'Different generation'),
        GarageDifference.marketDiffers =>
          _t('نسخة سوق أخرى', 'Different market version'),
        GarageDifference.generatedFromPhoto => _t(
            'شكل أُعيد بناؤه من صورة: قريب من سيارتك وليس نسخة المصنع',
            'Shape rebuilt from a photo: close to your car, not a factory '
                'model'),
      };

  // ---- المزوّد الخارجي ----
  String providerName(String id) => id == 'carimagesapi' ? 'CarImagesAPI' : id;
  String get watermarkNote => _t(
      'علامة المزوّد جزء من المجسّم في الخطة المجانية.',
      'The provider’s watermark is part of the model on the free plan.');
  String get rigidNote => _t(
      'هذا المجسّم قطعة واحدة: العجلات لا تدور، والطريق يتحرك بسرعتك.',
      'This model is one piece: the wheels don’t turn; the road moves at '
          'your speed.');
  String get substituteNote => _t(
      'أثناء القيادة: نموذج نوع الهيكل بعجلات تدور.',
      'While driving: the body-type model with turning wheels.');
  String paintName(String name) => switch (name) {
        'silver' => _t('فضي', 'silver'),
        'black' => _t('أسود', 'black'),
        'grey' => _t('رمادي', 'grey'),
        'blue' => _t('أزرق', 'blue'),
        'red' => _t('أحمر', 'red'),
        'white' => _t('أبيض', 'white'),
        _ => name,
      };
  String nearestPaint(String name) => _t(
      'عرض الصورة باللون الأقرب لسيارتك: ${paintName(name)} (تقريبي)',
      'Show the photo in the colour closest to your car: ${paintName(name)} '
          '(approximate)');
  String get originalPaint =>
      _t('عرض الصورة بلونها الأصلي', 'Show the photo in its original colour');
  String get paintPhotoOnly => _t(
      'ألوان الصور فقط: مجسّم المزوّد يبقى بلونه الأصلي، ولون سيارتك المسجّل '
          'لا يتغير.',
      'Photo colours only: the provider’s 3D model keeps its original paint, '
          'and your registered car colour does not change.');
  String get previewNote =>
      _t('صورة من المزوّد، ليست مجسّماً.', 'Provider photo, not a 3D model.');
  String catalogIssue(GarageCatalogIssue value) => switch (value) {
        GarageCatalogIssue.offline => _t(
            'فهرس المجسّمات غير متاح بلا إنترنت. يظهر ما على الهاتف.',
            'The model catalog needs the internet. Showing what is on this '
                'phone.'),
        GarageCatalogIssue.rateLimited => _t(
            'بلغ فهرس المجسّمات حد الطلبات مؤقتاً. يظهر ما على الهاتف.',
            'The model catalog reached its request limit for now. Showing '
                'what is on this phone.'),
        GarageCatalogIssue.unauthorized => _t(
            'فهرس المجسّمات يرفض الوصول (إعداد الخادم). يظهر ما على الهاتف.',
            'The model catalog refused access (server setup). Showing what '
                'is on this phone.'),
        GarageCatalogIssue.unavailable => _t(
            'فهرس المجسّمات لا يجيب الآن. يظهر ما على الهاتف.',
            'The model catalog is not answering. Showing what is on this '
                'phone.'),
      };
  String get approve => _t('عرض الشكل التقريبي', 'Show the approximate shape');
  String get completeSpecs => _t('إكمال المواصفات', 'Complete specifications');
  String get requestModel => _t('طلب مجسّم سيارتي', 'Request my car’s model');
  String get requestSent => _t('أُرسل الطلب', 'Request sent');
  String get requestFailed =>
      _t('تعذّر إرسال الطلب. حاول لاحقاً.', 'Could not send the request.');
  String get source => _t('مصدر المجسّم', 'Model source');
  String get credits => _t('مصادر السيارات والأماكن', 'Car and place credits');
  String get license => _t('الترخيص', 'License');
  String get ownWork => _t('عمل أصلي لـDriveScope', 'DriveScope original work');

  // ---- الأعطال في التحميل ----
  String failure(GarageModelFailure value) => switch (value) {
        GarageModelFailure.offline => _t(
            'تعذّر تنزيل المجسّم. تحقق من الإنترنت ثم أعد المحاولة.',
            'Could not download the model. Check your connection and try '
                'again.'),
        GarageModelFailure.server => _t(
            'الخادم لم يقدّم المجسّم الآن. أعد المحاولة لاحقاً.',
            'The server did not provide the model. Try again later.'),
        GarageModelFailure.corrupted => _t('ملف المجسّم غير سليم ولم يُعرض.',
            'The model file is damaged and was not shown.'),
        GarageModelFailure.expired => _t(
            'انتهت صلاحية رابط المجسّم. أعد المحاولة لطلب رابط جديد.',
            'The model link expired. Try again to get a new one.'),
        GarageModelFailure.rateLimited => _t(
            'بلغ المزوّد حد الطلبات. أعد المحاولة بعد قليل.',
            'The provider reached its request limit. Try again shortly.'),
        GarageModelFailure.unauthorized => _t(
            'رُفض تنزيل المجسّم (إعداد الخادم أو الاشتراك).',
            'The model download was refused (server or plan setup).'),
        GarageModelFailure.cancelled => '',
      };

  // ---- الشريط ----
  String get views => _t('الزوايا', 'Views');
  String get customize => _t('التخصيص', 'Customize');
  String get environment => _t('المكان', 'Scene');
  String get interact => _t('التفاعل', 'Interact');
  String get health => _t('الصحة', 'Health');
  String get fullscreen => _t('ملء الشاشة', 'Full screen');
  String get exitFullscreen => _t('الخروج من ملء الشاشة', 'Exit full screen');
  String get resetCamera => _t('إعادة الزاوية', 'Reset view');
  String get autoRotate => _t('دوران تلقائي', 'Auto-rotate');
  String get freeOrbit => _t('كاميرا حرة', 'Free orbit');
  String get quality => _t('جودة العرض', 'Display quality');
  String qualityName(GarageQuality value) => switch (value) {
        GarageQuality.auto => _t('تلقائية', 'Automatic'),
        GarageQuality.high => _t('عالية', 'High'),
        GarageQuality.medium => _t('متوسطة', 'Medium'),
        GarageQuality.low => _t('موفّرة', 'Low'),
        GarageQuality.basic => _t('أساسية', 'Basic'),
      };
  String qualityNote(GarageQuality value) => switch (value) {
        GarageQuality.auto => _t('حسب قدرة الهاتف', 'Adapts to this phone'),
        GarageQuality.high =>
          _t('ظلال أدق وانعكاس على الأرض', 'Sharper shadows, floor reflection'),
        GarageQuality.medium => _t('توازن', 'Balanced'),
        GarageQuality.low =>
          _t('للهواتف الأضعف والبطارية', 'For weaker phones and battery'),
        GarageQuality.basic => _t('شكل مبسّط بلا مؤثرات ولا تفاعل',
            'Simple shape, no effects or interaction'),
      };
  String get basicNotice => _t('عرض مبسّط: هذا الهاتف لا يدعم العرض المتقدم.',
      'Simple view: this phone does not support the advanced one.');

  String view(GarageView value) => switch (value) {
        GarageView.frontThreeQuarter => _t('أمامية مائلة', 'Front ¾'),
        GarageView.front => _t('الأمام', 'Front'),
        GarageView.right => _t('اليمين', 'Right'),
        GarageView.left => _t('اليسار', 'Left'),
        GarageView.rear => _t('الخلف', 'Rear'),
        GarageView.rearThreeQuarter => _t('خلفية مائلة', 'Rear ¾'),
        GarageView.top => _t('الأعلى', 'Top'),
        GarageView.interior => _t('المقصورة', 'Interior'),
      };

  // ---- التخصيص ----
  String get paint => _t('الطلاء', 'Paint');
  String get wheels => _t('العجلات', 'Wheels');
  String get glass => _t('الزجاج', 'Glass');
  String get interior => _t('المقصورة', 'Interior');
  String get finish => _t('اللمسة', 'Finish');
  String paintFinish(GaragePaintFinish value) => switch (value) {
        GaragePaintFinish.gloss => _t('لامع', 'Gloss'),
        GaragePaintFinish.metallic => _t('معدني', 'Metallic'),
        GaragePaintFinish.pearl => _t('لؤلؤي', 'Pearl'),
        GaragePaintFinish.satin => _t('ساتان', 'Satin'),
        GaragePaintFinish.matte => _t('مطفأ', 'Matte'),
      };
  String rimFinish(GarageRimFinish value) => switch (value) {
        GarageRimFinish.gloss => _t('لامع', 'Gloss'),
        GarageRimFinish.brushed => _t('معدن مصقول', 'Brushed'),
        GarageRimFinish.chrome => _t('كروم', 'Chrome'),
        GarageRimFinish.matte => _t('مطفأ', 'Matte'),
      };
  String seatMaterial(GarageSeatMaterial value) => switch (value) {
        GarageSeatMaterial.leather => _t('جلد', 'Leather'),
        GarageSeatMaterial.fabric => _t('قماش', 'Fabric'),
        GarageSeatMaterial.suede => _t('شمواه', 'Suede'),
      };
  String get design => _t('تصميم الجنط', 'Rim design');
  String designName(int value) => _t('تصميم $value', 'Design $value');
  String get wheelSize => _t('مقاس الجنط', 'Rim size');
  String inches(int value) => _t('$value بوصة', '$value in');
  String get tint => _t('تعتيم الزجاج', 'Window tint');
  String get seats => _t('المقاعد', 'Seats');
  String get cabinColor => _t('لون المقصورة', 'Cabin color');
  String get original => _t('الأصلي', 'Original');
  String get otherColor => _t('لون آخر', 'Other color');
  String get undo => _t('تراجع', 'Undo');
  String get restore => _t('استعادة الأصل', 'Restore original');
  String get compare => _t('مقارنة بالأصل', 'Compare with original');
  String get save => _t('حفظ المظهر', 'Save look');
  String get saved => _t('حُفظ المظهر', 'Look saved');
  String get visualOnly => _t(
      'مظهر افتراضي فقط: لا يغيّر مواصفات سيارتك، ولا يعني أن القطعة تناسبها.',
      'Visual only: it does not change your car’s details or mean a part '
          'fits it.');
  String get actual => _t('ألوان سيارتي الحقيقية', 'My car’s real colors');
  String get actualNote => _t(
      'تُستخدم كأصل للمقارنة، وتُحفظ على هذا الهاتف فقط.',
      'Used as the original to compare with. Saved on this phone only.');
  String get exterior => _t('اللون الخارجي', 'Exterior color');
  String get leaveTitle =>
      _t('الخروج دون حفظ المظهر؟', 'Leave without saving?');
  String get leaveMessage => _t('تغييرات المظهر الأخيرة لن تُحفظ.',
      'Your latest look changes will not be saved.');
  String get leave => _t('خروج دون حفظ', 'Leave');
  String get stay => _t('متابعة', 'Keep editing');

  static const _sceneNames = {
    'black_studio': ('استوديو أسود', 'Black studio'),
    'white_studio': ('استوديو أبيض', 'White studio'),
    'minimal': ('بسيط', 'Minimal'),
    'showroom': ('ورشة حديثة', 'Modern workshop'),
    'industrial': ('موقف سيارات', 'Parking garage'),
    'home_garage': ('حظيرة واسعة', 'Open hangar'),
    'coast_sunset': ('ساحل الغروب', 'Coast at sunset'),
    'night_city': ('مدينة ليلاً', 'Night city'),
    'desert': ('صحراء', 'Desert'),
    'drive_coast': ('طريق ساحلي', 'Coastal road'),
    'drive_highway': ('طريق سريع', 'Highway'),
    'drive_night_city': ('مدينة ليلاً', 'Night city'),
    'drive_desert': ('طريق صحراوي', 'Desert road'),
    'drive_mountain': ('طريق جبلي', 'Mountain road'),
    'drive_minimal': ('طريق بسيط', 'Minimal road'),
  };
  String scene(String id) {
    final name = _sceneNames[id];
    return name == null ? id : _t(name.$1, name.$2);
  }

  // ---- التفاعل ----
  String part(GaragePart value) => switch (value) {
        GaragePart.doorFrontLeft => _t('باب أمامي يسار', 'Front left door'),
        GaragePart.doorFrontRight => _t('باب أمامي يمين', 'Front right door'),
        GaragePart.doorRearLeft => _t('باب خلفي يسار', 'Rear left door'),
        GaragePart.doorRearRight => _t('باب خلفي يمين', 'Rear right door'),
        GaragePart.hood => _t('غطاء المحرك', 'Hood'),
        GaragePart.trunk => _t('الصندوق', 'Trunk'),
        GaragePart.tailgate => _t('الباب الخلفي', 'Tailgate'),
        GaragePart.sunroof => _t('فتحة السقف', 'Sunroof'),
      };
  String get opening => _t('الفتح والإغلاق', 'Open and close');
  String get lights => _t('الأضواء', 'Lights');
  String lamp(String value) => switch (value) {
        'head' => _t('أمامية', 'Headlights'),
        'tail' => _t('خلفية', 'Taillights'),
        'left' => _t('إشارة يسار', 'Left signal'),
        'right' => _t('إشارة يمين', 'Right signal'),
        _ => _t('رباعي', 'Hazard'),
      };
  String get motion => _t('الحركة', 'Motion');
  String get spin => _t('دوران العجلات', 'Spin wheels');
  String get steering => _t('المقود', 'Steering');
  String get virtualOnly => _t('داخل المجسّم فقط: لا يُرسل أي أمر إلى سيارتك.',
      'Inside the model only: nothing is sent to your car.');
  String get locked => _t('السيارة تتحرك. التخصيص متاح بعد التوقف.',
      'The car is moving. Customizing is available once you stop.');

  // ---- الحركة الحية ----
  String get settings => _t('إعدادات وضع القيادة', 'Driving mode settings');
  String motionMode(MotionMode value) => switch (value) {
        MotionMode.driving => _t('تتحرك الآن', 'Moving now'),
        MotionMode.idle => _t('المحرك يعمل', 'Engine running'),
        MotionMode.parked => _t('متوقفة', 'Parked'),
        MotionMode.speedUnavailable =>
          _t('السرعة غير متاحة', 'Speed unavailable'),
        MotionMode.disconnected => _t('لا بيانات حية', 'No live data'),
      };
  String get speed => _t('السرعة', 'Speed');
  String get kmh => _t('كم/س', 'km/h');
  String get engineSpeed => _t('دوران المحرك', 'Engine speed');
  String get passenger =>
      _t('أنا راكب: افتح الكاميرات', 'I’m a passenger: open cameras');
  String driveCamera(GarageDriveCamera value) => switch (value) {
        GarageDriveCamera.rearThreeQuarter => _t('خلفية مائلة', 'Rear ¾'),
        GarageDriveCamera.frontThreeQuarter => _t('أمامية مائلة', 'Front ¾'),
        GarageDriveCamera.side => _t('الجانب الأيسر', 'Left side'),
        GarageDriveCamera.chase => _t('متابعة', 'Chase'),
        GarageDriveCamera.wheel => _t('العجلة', 'Wheel'),
        GarageDriveCamera.rightSide => _t('الجانب الأيمن', 'Right side'),
        GarageDriveCamera.front => _t('أمامية', 'Front'),
        GarageDriveCamera.rear => _t('خلفية', 'Rear'),
        GarageDriveCamera.low => _t('زاوية منخفضة', 'Low angle'),
        GarageDriveCamera.top => _t('من الأعلى', 'Top'),
      };
  String get passengerShort => _t('أنا راكب', 'I’m a passenger');
  String get cameras => _t('كاميرا القيادة', 'Driving camera');
  String get cameraNote => _t(
      'تتبدل الزاوية دون إعادة تحميل المجسّم. متاحة للراكب أثناء الحركة.',
      'The angle changes without reloading the model. For passengers while '
          'moving.');
  String get coolant => _t('الحرارة', 'Coolant');
  String get battery => _t('البطارية', 'Battery');
  String get fuel => _t('الوقود', 'Fuel');
  String get tripDistance => _t('الرحلة', 'Trip');
  String get tripTime => _t('المدة', 'Time');
  String get km => _t('كم', 'km');
  String get minutes => _t('د', 'min');
  String get hours => _t('س', 'h');
  String get notReported => _t('لا تصل', 'not reported');
  String get attention => _t('تحتاج انتباهاً', 'needs attention');
  String get linkLive => _t('بيانات حية', 'Live data');
  String get linkStale => _t('القراءات متأخرة', 'Readings delayed');
  String get linkLost =>
      _t('البيانات الحية غير متاحة', 'Live data unavailable');
  String get drivingModel => _t('المجسّم أثناء القيادة', 'Model while driving');
  String drivingModelName(GarageDrivingModel value) => switch (value) {
        GarageDrivingModel.matched => _t('مجسّم سيارتي', 'My car’s model'),
        GarageDrivingModel.animated =>
          _t('نوع الهيكل بعجلات تدور', 'Body type with turning wheels'),
      };
  String get drivingModelNote => _t(
      'لبعض السيارات مجسّم قطعة واحدة لا تدور عجلاته. الخيار الثاني يبدّله '
          'بنموذج نوع الهيكل عند بدء الحركة، ويعيده عند الوقوف.',
      'Some cars have a one-piece model whose wheels don’t turn. The second '
          'option swaps in the body-type model when you start moving, and back '
          'when you stop.');
  String get cinematic => _t('لقطات سينمائية', 'Cinematic shots');
  String get cinematicNote => _t('تتبدل الكاميرا وحدها. للراكب فقط.',
      'The camera changes by itself. For passengers only.');
  String get simulationNote => _t(
      'الأرقام من سيارتك. الطريق والمشهد محاكاة، وليسا مسارك الحقيقي.',
      'The numbers are from your car. The road and scene are a simulation, '
          'not your real route.');
  String get demo =>
      _t('رحلة تجريبية (نسخة التطوير)', 'Demo drive (development build)');
  String get demoNote =>
      _t('بيانات تجريبية، وليست من سيارتك.', 'Demo data, not from your car.');
  String get dataLost => _t('انقطعت البيانات الحية. توقفت الحركة حتى تعود.',
      'Live data was lost. Motion has stopped until it returns.');
  String get liveMotion => _t('الحركة الحية', 'Live motion');
  String get liveMotionNote => _t(
      'المجسّم يتحرك حين تتحرك سيارتك', 'The model moves when your car moves');
  String get syncMotion => _t('مزامنة حركة سيارتي', 'Follow my car’s motion');
  String get animatedMode => _t('متحرك', 'Animated');
  String get stillMode => _t('ثابت مع الأرقام', 'Still, numbers only');
  String get motionNeedsQuality => _t('الحركة تحتاج جودة أعلى من «أساسية».',
      'Motion needs a quality above Basic.');
  String get motionReduced => _t('«تقليل الحركة» مفعّل، فيبقى المشهد ثابتاً.',
      'Reduce motion is on, so the scene stays still.');
  String get roadScene => _t('مشهد القيادة', 'Driving scene');
  String get roadSceneNote => _t('يظهر حين تتحرك السيارة. ليس مكانك الحقيقي.',
      'Appears when the car moves. It is not your real location.');
  String get defaultCamera =>
      _t('الكاميرا عند القيادة', 'Camera while driving');
  String get effects => _t('مؤثرات بصرية', 'Visual effects');
  String get effectsNote => _t(
      'ميل الهيكل واهتزاز المحرك وضبابية العجلات. زينة وليست قياساً.',
      'Body tilt, engine shake and wheel blur. Decoration, not measurements.');
  String get fromYourCar => _t('ما يصل من سيارتك', 'What your car sends');
  String signal(MotionSignal value) => switch (value) {
        MotionSignal.speed => speed,
        MotionSignal.rpm => engineSpeed,
        MotionSignal.acceleration =>
          _t('التسارع والتباطؤ', 'Acceleration and braking rate'),
        MotionSignal.steering => _t('زاوية المقود', 'Steering angle'),
        MotionSignal.gear => _t('الغيار', 'Gear'),
        MotionSignal.brake => _t('دواسة الفرامل', 'Brake pedal'),
        MotionSignal.lights => _t('الأضواء والإشارات', 'Lights and signals'),
      };
  String signalState(MotionSignalState value) => switch (value) {
        MotionSignalState.live => _t('يصل الآن', 'Live'),
        MotionSignalState.calculated =>
          _t('محسوب من السرعة', 'Calculated from speed'),
        MotionSignalState.waiting => _t('بانتظار قراءة', 'Waiting'),
        MotionSignalState.unavailable => _t('غير متاح', 'Not available'),
      };

  // ---- الأبواب والأضواء من السيارة ----
  String get bodyTitle =>
      _t('أبواب سيارتي وأضواؤها', 'My car’s doors and lights');
  String get bodyNote => _t('استقبال فقط: لا يُرسل أي أمر إلى سيارتك.',
      'Receive only: no command is sent to your car.');
  String get bodySetup =>
      _t('إعداد الأبواب والأضواء', 'Set up doors and lights');
  String get bodyIntro => _t(
      'لكل شركة رموزها، فيتعلمها التطبيق من سيارتك مرة واحدة. اضغط «تعريف» '
          'بجانب كل باب أو ضوء واتبع الخطوات والسيارة واقفة والكونتاكت مفتوح. '
          'عرّف كل الأبواب ليميّز التطبيق بينها.',
      'Every maker uses its own codes, so the app learns them from your car '
          'once. Tap Set up next to a door or light and follow the steps, with '
          'the car parked and the ignition on. Set up every door so the app '
          'can tell them apart.');
  String bodyGroup(BodySignalGroup value) => switch (value) {
        BodySignalGroup.openings => _t('الأبواب', 'Doors'),
        BodySignalGroup.lights => lights,
        BodySignalGroup.other => _t('أخرى', 'Other'),
      };
  String bodySignal(BodySignal value) => switch (value) {
        BodySignal.doorFrontLeft => part(GaragePart.doorFrontLeft),
        BodySignal.doorFrontRight => part(GaragePart.doorFrontRight),
        BodySignal.doorRearLeft => part(GaragePart.doorRearLeft),
        BodySignal.doorRearRight => part(GaragePart.doorRearRight),
        BodySignal.trunk => part(GaragePart.trunk),
        BodySignal.hood => part(GaragePart.hood),
        BodySignal.headlights => _t('الأضواء الأمامية', 'Headlights'),
        BodySignal.highBeam => _t('الضوء العالي', 'High beam'),
        BodySignal.leftIndicator => lamp('left'),
        BodySignal.rightIndicator => lamp('right'),
        BodySignal.brakeLight => _t('ضوء الفرامل', 'Brake light'),
        BodySignal.parkingBrake => _t('فرامل اليد', 'Parking brake'),
        BodySignal.driverBelt => _t('حزام السائق', 'Driver seat belt'),
      };
  String bodyState(BodySignal value, bool on) => switch (value.group) {
        BodySignalGroup.openings =>
          on ? _t('مفتوح', 'Open') : _t('مغلق', 'Closed'),
        BodySignalGroup.lights => on ? _t('يعمل', 'On') : _t('مطفأ', 'Off'),
        BodySignalGroup.other => value == BodySignal.driverBelt
            ? on
                ? _t('غير مربوط', 'Unfastened')
                : _t('مربوط', 'Fastened')
            : on
                ? _t('مرفوعة', 'On')
                : _t('محرّرة', 'Released'),
      };

  /// شارة فوق المشهد لإشارة فعّالة الآن.
  String bodyActive(BodySignal value) => switch (value.group) {
        BodySignalGroup.lights => bodySignal(value),
        _ => _t('${bodySignal(value)}: ${bodyState(value, true)}',
            '${bodySignal(value)}: ${bodyState(value, true).toLowerCase()}'),
      };
  String get openWhileMoving => _t(
      'السيارة تتحرك وفيها باب مفتوح.', 'The car is moving with a door open.');
  String get bodyUnknown => _t('غير معرّف', 'Not set up');
  String get bodyWaiting => _t('بانتظار السيارة', 'Waiting for the car');
  String get bodyAmbiguous => _t(
      'لا يمكن تمييزه عن إشارة أخرى', 'Cannot be told apart from another one');
  String get bodyDefine => _t('تعريف', 'Set up');
  String get bodyRedefine => _t('إعادة التعريف', 'Set up again');
  String get bodyForget => _t('حذف التعريف', 'Remove');
  String bodyIssue(BodySignalIssue value) => switch (value) {
        BodySignalIssue.disconnected => _t(
            'لا اتصال بسيارتك الآن. وصّل الجهاز وافتح الكونتاكت.',
            'No connection to your car. Plug in the device and turn the '
                'ignition on.'),
        BodySignalIssue.firmware => _t(
            'تحتاج هذه الميزة إلى برنامج الجهاز 5.3.0 أو أحدث. حدّث الجهاز '
                'أولاً.',
            'This needs device firmware 5.3.0 or later. Update the device '
                'first.'),
        BodySignalIssue.notCan => _t(
            'سيارتك لا ترسل حالة الأبواب والأضواء إلى منفذ OBD. الميزة غير '
                'متاحة لها.',
            'Your car does not send door and light states to the OBD port. '
                'This is not available for it.'),
        BodySignalIssue.silent => _t(
            'لم تصل أي رسالة من سيارتك. بعض السيارات، والحديثة خصوصاً، تحجبها '
                'عن منفذ OBD.',
            'Nothing was received from your car. Some cars, mostly newer '
                'ones, block this on the OBD port.'),
        BodySignalIssue.format => _t(
            'وصلت رسائل لم يتمكن التطبيق من قراءتها. انسخها لفحص السبب.',
            'Messages arrived that the app could not read. Copy them to find '
                'out why.'),
        BodySignalIssue.stopped => _t(
            'أوقف الجهاز الاستقبال حتى لا تتأثر القراءات الأساسية.',
            'The device stopped receiving to protect the main readings.'),
        BodySignalIssue.moving => _t('أوقف السيارة أولاً ثم أعد المحاولة.',
            'Stop the car first, then try again.'),
        BodySignalIssue.failed => _t(
            'لم يكتمل الاستماع. ابقَ قريباً من السيارة وأعد المحاولة.',
            'Listening did not finish. Stay near the car and try again.'),
      };
  String get bodyCheck => _t('إعادة الفحص', 'Check again');
  String get bodyCopyRaw => _t('نسخ الرسائل', 'Copy messages');
  String get bodyCopied => _t('نُسخت الرسائل', 'Messages copied');
  String learnStep(int step) => _t('الخطوة $step من 3', 'Step $step of 3');
  String learnAction(BodySignal value, {required bool on}) {
    final name = bodySignal(value);
    final english = name.toLowerCase();
    return switch (value) {
      BodySignal.brakeLight => on
          ? _t('اضغط دواسة الفرامل وابقَ ضاغطاً',
              'Press the brake pedal and hold it')
          : _t('ارفع قدمك عن دواسة الفرامل', 'Release the brake pedal'),
      BodySignal.parkingBrake => on
          ? _t('ارفع فرامل اليد', 'Apply the parking brake')
          : _t('حرّر فرامل اليد وقدمك على الفرامل',
              'Release the parking brake with your foot on the brake'),
      BodySignal.driverBelt => on
          ? _t('فك حزام السائق', 'Unfasten the driver belt')
          : _t('اربط حزام السائق', 'Fasten the driver belt'),
      _ when value.group == BodySignalGroup.openings => on
          ? _t('افتح: $name', 'Open the $english')
          : _t('أغلق: $name', 'Close the $english'),
      _ => on
          ? _t('شغّل: $name', 'Turn on the $english')
          : _t('أطفئ: $name', 'Turn off the $english'),
    };
  }

  String get learnHint => _t(
      'ثم اضغط «استمع» ولا تغيّر شيئاً آخر في السيارة لثوانٍ.',
      'Then tap Listen and change nothing else in the car for a few seconds.');
  String get listen => _t('استمع', 'Listen');
  String get listening => _t('جارٍ الاستماع…', 'Listening…');
  String get learnDone => _t('تم التعريف. جرّبه الآن وراقب الحالة في القائمة.',
      'Set up. Try it now and watch its state in the list.');
  String get learnNothing => _t(
      'لم يتغير شيء يمكن الاعتماد عليه. قد لا ترسل سيارتك هذه الإشارة. يمكنك '
          'المحاولة مرة أخرى.',
      'Nothing reliable changed. Your car may not send this one. You can try '
          'again.');
  String get learnAgain => _t('من البداية', 'Start over');

  // ---- الصحة ----
  String system(GarageSystem value) => en ? value.labelEn : value.labelAr;
  String state(GarageSystemState value) => switch (value) {
        GarageSystemState.fault => _t('عطل حالي', 'Current fault'),
        GarageSystemState.pending => _t('عطل معلّق', 'Pending fault'),
        GarageSystemState.maintenance => _t('صيانة مستحقة', 'Maintenance due'),
        GarageSystemState.clear =>
          _t('لا أعطال في آخر فحص', 'No faults in the last scan'),
        GarageSystemState.outdated => _t('آخر فحص قديم', 'Last scan is old'),
        GarageSystemState.unavailable => _t('لم يُفحص', 'Not scanned'),
      };
  String faultPhase(GarageFaultPhase value) => switch (value) {
        GarageFaultPhase.current => _t('حالي', 'Current'),
        GarageFaultPhase.pending => _t('معلّق', 'Pending'),
        GarageFaultPhase.resolved => _t('اختفى مؤخراً', 'Recently cleared'),
        GarageFaultPhase.historical => _t('سابق', 'Past'),
      };
  String get faults => _t('الأعطال', 'Faults');
  String get noFaults =>
      _t('لا أكواد مسجّلة لهذا النظام.', 'No codes recorded for this system.');
  String get notScanned => _t('لا بيانات فحص لهذا النظام، فلا يمكن الحكم عليه.',
      'There is no scan data for this system, so it cannot be judged.');
  String get codeCaveat => _t(
      'الكود يشير إلى نظام يحتاج فحصاً، ولا يثبت تلف قطعة بعينها.',
      'A code points to a system to check. It does not prove a part is bad.');
  String get maintenance => _t('الصيانة', 'Maintenance');
  String get liveNow => _t('القراءة الآن', 'Reading now');
  String get stale => _t('قديمة', 'old');
  String lastScan(String when) => _t('آخر فحص: $when', 'Last scan: $when');
  String get neverScanned =>
      _t('لم تُفحص هذه السيارة بعد', 'This car has not been scanned yet');
  String get scan => _t('فحص الآن', 'Scan now');
  String get faultDetails => _t('تفاصيل العطل', 'Fault details');
  String get maintenanceCenter => _t('مركز الصيانة', 'Maintenance center');
  String get healthSpots => _t('حالة أنظمة السيارة', 'Vehicle system status');
  String ask(GarageSystem value) => _t(
      'ما حالة نظام ${value.labelAr} في مركبتي؟ وهل يحتاج إلى إجراء؟',
      'What is the state of my vehicle’s ${value.labelEn.toLowerCase()} '
          'system, and does it need action?');
}
