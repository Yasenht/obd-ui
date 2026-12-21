import 'package:flutter/widgets.dart';

import '../../controllers/garage_catalog_probe.dart';
import '../../models/garage_model.dart';

/// من يصلح السبب.
enum GarageProbeOwner { you, backend, provider }

/// نصوص نافذة «عرض سياراتي»: لكل سبب عنوان وشرح وحل والجهة المسؤولة.
class GarageProbeStrings {
  const GarageProbeStrings._(this.en);

  final bool en;

  static GarageProbeStrings of(BuildContext context) => GarageProbeStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  /// لنص التقرير والاختبارات، خارج شجرة الواجهة.
  factory GarageProbeStrings.forLanguage({required bool en}) =>
      GarageProbeStrings._(en);

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('عرض سياراتي', 'Show my cars');
  String get toolSubtitle =>
      _t('فحص مجسّم سيارتك من الخادم', 'Test your car model from the server');
  String get intro => _t(
      'يطلب مجسّم السيارة من فهرس الخادم الأحدث (CarImagesAPI) الآن، بلا '
          'المجسّمات المضمّنة في التطبيق ولا النسخ المخزّنة، ويشرح أين توقف '
          'إن لم تظهر السيارة.',
      'Asks the server’s latest catalog (CarImagesAPI) for the car’s model '
          'now, without the app’s built-in models or stored copies, and '
          'explains where it stopped if the car doesn’t appear.');
  String get myCars => _t('سياراتي', 'My cars');
  String get currentCar => _t('الحالية', 'Current');
  String get noCars => _t(
      'لا سيارة مسجّلة بعد. اختر مركبتك من الرئيسية أو أضفها في الأسطول.',
      'No car yet. Choose your vehicle on Home or add one in Fleet.');
  String get run => _t('تحقّق واعرض', 'Check and show');
  String get again => _t('أعد الفحص', 'Check again');
  String get running => _t('جارٍ الفحص…', 'Checking…');
  String get copy => _t('نسخ التقرير', 'Copy report');
  String get copied => _t('نُسخ التقرير. أرسله لفريق الخادم.',
      'Report copied. Send it to the server team.');
  String get viewerIdle => _t('اختر سيارة واضغط «تحقّق واعرض».',
      'Choose a car and tap “Check and show”.');
  String get viewerLoading =>
      _t('السيارة في الطريق إلى العارض…', 'Sending the car to the viewer…');
  String get viewerFailed =>
      _t('لم تظهر السيارة. السبب في الخطوات أدناه.',
          'The car didn’t appear. The reason is in the steps below.');
  String downloading(int percent) =>
      _t('تنزيل الملف $percent٪', 'Downloading the file $percent%');
  String get steps => _t('خطوات الفحص', 'Check steps');
  String get records => _t('سجلات الفهرس', 'Catalog records');
  String get whatToDo => _t('الحل', 'What to do');
  String get technical => _t('تفاصيل تقنية', 'Technical details');
  String get success => _t('ظهرت السيارة من الخادم.',
      'The car came from the server and is showing.');
  String get successApprox => _t(
      'ظهرت السيارة، لكنها شكل تقريبي وليست سيارتك تماماً.',
      'The car is showing, but it is an approximate shape, not exactly '
          'your car.');
  String get watermark => _t('علامة المزوّد جزء من المجسّم في الخطة المجانية.',
      'The provider’s watermark is part of the model on the free plan.');

  String stage(GarageProbeStage value) => switch (value) {
        GarageProbeStage.setup => _t('التجهيز', 'Setup'),
        GarageProbeStage.catalog =>
          _t('طلب الفهرس من الخادم', 'Catalog request'),
        GarageProbeStage.records => _t('فحص السجلات', 'Record checks'),
        GarageProbeStage.match =>
          _t('مطابقة سيارتك', 'Matching your car'),
        GarageProbeStage.download => _t('تنزيل الملف', 'File download'),
        GarageProbeStage.display => _t('العرض ثلاثي الأبعاد', '3D display'),
      };

  String state(GarageProbeState value) => switch (value) {
        GarageProbeState.waiting => _t('بالانتظار', 'Waiting'),
        GarageProbeState.running => _t('جارٍ', 'Running'),
        GarageProbeState.passed => _t('نجح', 'Passed'),
        GarageProbeState.warning => _t('نجح مع ملاحظة', 'Passed with a note'),
        GarageProbeState.failed => _t('فشل', 'Failed'),
        GarageProbeState.skipped => _t('لم يُنفَّذ', 'Not run'),
      };

  String owner(GarageProbeOwner value) => switch (value) {
        GarageProbeOwner.you => _t('عليك أنت', 'For you'),
        GarageProbeOwner.backend => _t('على فريق الخادم', 'For the server team'),
        GarageProbeOwner.provider =>
          _t('على مزوّد المجسّمات', 'For the model provider'),
      };

  static GarageProbeOwner ownerOf(GarageProbeIssue issue) => switch (issue) {
        GarageProbeIssue.signedOut ||
        GarageProbeIssue.noVehicle ||
        GarageProbeIssue.missingMakeModel ||
        GarageProbeIssue.offline ||
        GarageProbeIssue.fileOffline ||
        GarageProbeIssue.engineUnsupported =>
          GarageProbeOwner.you,
        GarageProbeIssue.approximate ||
        GarageProbeIssue.placeholderOnly =>
          GarageProbeOwner.provider,
        _ => GarageProbeOwner.backend,
      };

  String issueTitle(GarageProbeIssue issue) => switch (issue) {
        GarageProbeIssue.apiDisabled =>
          _t('الاتصال بالفهرس مطفأ', 'Catalog access is off'),
        GarageProbeIssue.signedOut =>
          _t('لست مسجّل الدخول', 'You are not signed in'),
        GarageProbeIssue.noVehicle =>
          _t('لم تُختر سيارة', 'No car chosen'),
        GarageProbeIssue.missingMakeModel =>
          _t('الشركة أو الموديل ناقص', 'Make or model missing'),
        GarageProbeIssue.offline =>
          _t('تعذّر الوصول إلى الخادم', 'Can’t reach the server'),
        GarageProbeIssue.timeout =>
          _t('الخادم لم يرد في الوقت', 'The server didn’t answer in time'),
        GarageProbeIssue.unauthorized =>
          _t('الخادم رفض جلستك (401)', 'The server rejected your session (401)'),
        GarageProbeIssue.forbidden =>
          _t('حسابك لا يملك الصلاحية (403)', 'Your account lacks access (403)'),
        GarageProbeIssue.routeMissing => _t(
            'مسار الفهرس غير موجود على الخادم',
            'The catalog route is not on the server'),
        GarageProbeIssue.rateLimited =>
          _t('طلبات كثيرة (429)', 'Too many requests (429)'),
        GarageProbeIssue.serverError =>
          _t('خطأ داخل الخادم', 'Server error'),
        GarageProbeIssue.unexpectedStatus =>
          _t('رد غير متوقع من الخادم', 'Unexpected server reply'),
        GarageProbeIssue.badReply =>
          _t('شكل الرد غير مفهوم', 'The reply’s shape is not understood'),
        GarageProbeIssue.emptyCatalog =>
          _t('الفهرس لا يعرف مجسّماً لسيارتك', 'No model for your car'),
        GarageProbeIssue.allRejected =>
          _t('رُفضت كل السجلات', 'Every record was rejected'),
        GarageProbeIssue.noMatch =>
          _t('السجلات لسيارة أخرى', 'The records are for another car'),
        GarageProbeIssue.placeholderOnly =>
          _t('المتاح شكل بديل عام فقط', 'Only a generic stand-in is available'),
        GarageProbeIssue.underReview =>
          _t('المجسّم قيد المراجعة', 'The model is under review'),
        GarageProbeIssue.approximate =>
          _t('شكل تقريبي', 'Approximate shape'),
        GarageProbeIssue.linkExpired =>
          _t('رابط الملف منتهٍ', 'The file link has expired'),
        GarageProbeIssue.fileUnauthorized =>
          _t('رُفض تنزيل الملف (401)', 'File download refused (401)'),
        GarageProbeIssue.fileForbidden =>
          _t('رُفض تنزيل الملف (403)', 'File download refused (403)'),
        GarageProbeIssue.fileRateLimited =>
          _t('حد التنزيل (429)', 'Download limit reached (429)'),
        GarageProbeIssue.fileHost =>
          _t('مضيف الملف غير مسموح', 'File host not allowed'),
        GarageProbeIssue.fileStatus =>
          _t('رابط الملف أعاد خطأ', 'The file link returned an error'),
        GarageProbeIssue.fileOffline =>
          _t('انقطع التنزيل', 'The download was cut off'),
        GarageProbeIssue.fileTooBig =>
          _t('الملف أكبر من الحد', 'The file is over the limit'),
        GarageProbeIssue.fileSize =>
          _t('حجم الملف لا يطابق السجل', 'File size doesn’t match the record'),
        GarageProbeIssue.fileChecksum =>
          _t('بصمة الملف لا تطابق السجل',
              'File checksum doesn’t match the record'),
        GarageProbeIssue.fileNotGlb =>
          _t('الملف ليس مجسّم GLB صالحاً', 'The file is not a usable GLB'),
        GarageProbeIssue.engineUnsupported => _t(
            'جهازك لا يدعم العرض ثلاثي الأبعاد',
            'This device can’t show 3D'),
        GarageProbeIssue.engineRejected =>
          _t('العارض لم يستطع قراءة الملف', 'The viewer couldn’t read the file'),
        GarageProbeIssue.engineTimeout =>
          _t('العارض لم ينتهِ في الوقت', 'The viewer didn’t finish in time'),
      };

  String issueExplain(GarageProbeIssue issue) => switch (issue) {
        GarageProbeIssue.apiDisabled => _t(
            'هذه النسخة بُنيت بـ GARAGE_MODEL_API=false، فلا تطلب شيئاً من '
                'الخادم.',
            'This build was made with GARAGE_MODEL_API=false, so it asks '
                'the server for nothing.'),
        GarageProbeIssue.signedOut => _t(
            'مسار المجسّمات على الخادم لا يجيب إلا لحساب مسجّل.',
            'The server’s model route answers signed-in accounts only.'),
        GarageProbeIssue.noVehicle => _t(
            'الفحص يحتاج سيارة لها شركة وموديل.',
            'The check needs a car with a make and a model.'),
        GarageProbeIssue.missingMakeModel => _t(
            'بلا الشركة والموديل معاً لا يستطيع الخادم البحث في CarImagesAPI.',
            'Without both make and model the server can’t search '
                'CarImagesAPI.'),
        GarageProbeIssue.offline => _t(
            'لا إنترنت على الهاتف، أو الخادم متوقف، أو تعذّر الاتصال الآمن.',
            'The phone has no internet, the server is down, or the secure '
                'connection failed.'),
        GarageProbeIssue.timeout => _t(
            'الخادم على خطة Render المجانية ينام بعد الخمول، وأول طلب قد '
                'يستغرق قرابة دقيقة. أو أن طلبه إلى CarImagesAPI بطيء.',
            'The server is on Render’s free plan and sleeps when idle; the '
                'first request can take about a minute. Or its call to '
                'CarImagesAPI is slow.'),
        GarageProbeIssue.unauthorized => _t(
            'رمز الدخول لم يصل أو انتهى أو لم يقبله مسار garage/models.',
            'The access token was missing, expired, or not accepted by the '
                'garage/models route.'),
        GarageProbeIssue.forbidden => _t(
            'الخادم عرف حسابك لكنه منعه من الفهرس (صلاحية أو اشتراك).',
            'The server knows your account but blocked it from the catalog '
                '(permission or subscription).'),
        GarageProbeIssue.routeMissing => _t(
            'الخادم أجاب 404/405: GET /api/garage/models/ غير منشور بهذا '
                'المسار في النسخة الحالية.',
            'The server answered 404/405: GET /api/garage/models/ is not '
                'deployed at this path in the current version.'),
        GarageProbeIssue.rateLimited => _t(
            'تجاوز الخادم حد طلباته، أو تجاوز حد CarImagesAPI (60 في الدقيقة، '
                '5000 في الشهر على المجانية).',
            'The server hit its rate limit, or CarImagesAPI’s (60 a minute, '
                '5,000 a month on the free plan).'),
        GarageProbeIssue.serverError => _t(
            'الخادم تعطل أثناء الطلب؛ غالباً عند الاتصال بـ CarImagesAPI أو '
                'بسبب مفتاح أو سر ناقص في إعداده.',
            'The server failed during the request, usually when calling '
                'CarImagesAPI or because a key or secret is missing in its '
                'settings.'),
        GarageProbeIssue.unexpectedStatus => _t(
            'رد الخادم برمز لا يخص هذا المسار.',
            'The server answered with a code this route doesn’t use.'),
        GarageProbeIssue.badReply => _t(
            'الرد ليس قائمة سجلات في data.models (ولا data نفسها قائمة).',
            'The reply is not a list of records in data.models (nor is data '
                'itself a list).'),
        GarageProbeIssue.emptyCatalog => _t(
            'الخادم أجاب بنجاح لكن بقائمة فارغة: لم يجد سيارتك في '
                'CarImagesAPI، أو لم يطابق اسم الشركة أو الموديل (مثل VW بدل '
                'volkswagen).',
            'The server answered OK with an empty list: it didn’t find your '
                'car in CarImagesAPI, or the make or model name didn’t match '
                '(such as VW instead of volkswagen).'),
        GarageProbeIssue.allRejected => _t(
            'وصلت سجلات لكن لا يصلح أي منها للعرض بأمان. سبب كل سجل مكتوب '
                'تحته.',
            'Records arrived but none is safe to show. Each record’s reason '
                'is written under it.'),
        GarageProbeIssue.noMatch => _t(
            'السجلات السليمة تغطي شركة أو موديلاً أو سنوات غير سيارتك.',
            'The valid records cover a different make, model or years than '
                'your car.'),
        GarageProbeIssue.placeholderOnly => _t(
            'كل ما أعاده الخادم مُعلَّم placeholder، والتطبيق لا يعرض البديل '
                'العام على أنه سيارتك.',
            'Everything the server returned is marked placeholder, and the '
                'app doesn’t present a generic stand-in as your car.'),
        GarageProbeIssue.underReview => _t(
            'السجل يحمل verification غير verified، فلا يُعرض حتى يُراجَع.',
            'The record’s verification is not verified, so it isn’t shown '
                'until reviewed.'),
        GarageProbeIssue.approximate => _t(
            'أقرب ما في الفهرس جيل أو هيكل آخر. في «وضع القيادة» يُعرض فقط '
                'بموافقتك.',
            'The closest catalog entry is another generation or body. In '
                'Driving mode it shows only with your approval.'),
        GarageProbeIssue.linkExpired => _t(
            'رابط CarImagesAPI الموقَّع صالح لدقائق فقط، وانتهى قبل التنزيل '
                '(410، أو urlExpiresAt مضى).',
            'CarImagesAPI’s signed link lasts minutes and expired before the '
                'download (410, or urlExpiresAt has passed).'),
        GarageProbeIssue.fileUnauthorized => _t(
            'مسار الملف لم يقبل رمز الدخول الذي أرسله التطبيق.',
            'The file route didn’t accept the access token the app sent.'),
        GarageProbeIssue.fileForbidden => _t(
            'مسار الملف رفض الطلب: الرمز لم يُقبل لهذا الملف، أو أن الرابط '
                'الموقَّع انتهى.',
            'The file route refused: the token wasn’t accepted for this file, '
                'or the signed link expired.'),
        GarageProbeIssue.fileRateLimited => _t(
            'حد التنزيل لدى الخادم أو CarImagesAPI.',
            'The server’s or CarImagesAPI’s download limit.'),
        GarageProbeIssue.fileHost => _t(
            'رابط الملف على مضيف ليس الخادم ولا شبكة توزيع معلنة، والتطبيق '
                'لا ينزّل من مضيف مجهول.',
            'The file link is on a host that is neither the server nor a '
                'declared CDN, and the app doesn’t download from unknown '
                'hosts.'),
        GarageProbeIssue.fileStatus => _t(
            'رابط الملف لم يُعد 200. التحويل (3xx) غير مقبول لأنه قد يخرج '
                'من المضيف المسموح.',
            'The file link didn’t return 200. Redirects (3xx) are refused '
                'because they may leave the allowed host.'),
        GarageProbeIssue.fileOffline => _t(
            'انقطع الاتصال أثناء التنزيل أو انتهت مهلته (25 ثانية بلا بيانات).',
            'The connection dropped during the download or timed out (25 s '
                'without data).'),
        GarageProbeIssue.fileTooBig => _t(
            'الحد 24 ميغابايت حتى لا يثقل الهاتف.',
            'The limit is 24 MB so the phone isn’t overloaded.'),
        GarageProbeIssue.fileSize => _t(
            'عدد البايتات التي وصلت يختلف عن sizeBytes في السجل.',
            'The number of bytes received differs from the record’s '
                'sizeBytes.'),
        GarageProbeIssue.fileChecksum => _t(
            'بصمة SHA-256 لما وصل تختلف عن sha256 في السجل: الملف تغيّر أو '
                'حُسبت البصمة على ملف آخر.',
            'The SHA-256 of what arrived differs from the record’s sha256: '
                'the file changed or the checksum was taken from another '
                'file.'),
        GarageProbeIssue.fileNotGlb => _t(
            'الملف ليس GLB، أو يستخدم ضغط Draco أو KTX2، أو تجاوز حدود '
                'المثلثات والصور.',
            'The file isn’t GLB, uses Draco or KTX2 compression, or exceeds '
                'the triangle or image limits.'),
        GarageProbeIssue.engineUnsupported => _t(
            'العارض يحتاج WebGL، وهو غير متاح على هذا الجهاز أو المحاكي.',
            'The viewer needs WebGL, which this device or emulator lacks.'),
        GarageProbeIssue.engineRejected => _t(
            'الملف سليم الشكل لكن Three.js لم يستطع بناءه.',
            'The file is well-formed but Three.js couldn’t build it.'),
        GarageProbeIssue.engineTimeout => _t(
            'وصل الملف إلى العارض ولم يرد بالنجاح أو الفشل خلال 40 ثانية.',
            'The file reached the viewer, which reported neither success nor '
                'failure within 40 seconds.'),
      };

  String issueFix(GarageProbeIssue issue) => switch (issue) {
        GarageProbeIssue.apiDisabled => _t(
            'أعد البناء بلا GARAGE_MODEL_API=false.',
            'Rebuild without GARAGE_MODEL_API=false.'),
        GarageProbeIssue.signedOut =>
          _t('سجّل الدخول ثم أعد الفحص.', 'Sign in, then check again.'),
        GarageProbeIssue.noVehicle => _t(
            'اختر مركبتك من الرئيسية.', 'Choose your vehicle on Home.'),
        GarageProbeIssue.missingMakeModel => _t(
            'أكمل الشركة والموديل في بيانات المركبة.',
            'Fill in the make and model in the vehicle details.'),
        GarageProbeIssue.offline => _t(
            'تحقق من الإنترنت ثم أعد الفحص. إن استمر، فالخادم متوقف.',
            'Check the internet and try again. If it persists, the server is '
                'down.'),
        GarageProbeIssue.timeout => _t(
            'أعد الفحص بعد دقيقة. إن تكرر، يراجع فريق الخادم زمن طلبه إلى '
                'CarImagesAPI.',
            'Check again in a minute. If it repeats, the server team checks '
                'how long its CarImagesAPI call takes.'),
        GarageProbeIssue.unauthorized => _t(
            'سجّل الخروج والدخول. إن استمر، يتأكد فريق الخادم أن المسار يقبل '
                'Authorization: Bearer.',
            'Sign out and in. If it persists, the server team confirms the '
                'route accepts Authorization: Bearer.'),
        GarageProbeIssue.forbidden => _t(
            'يفتح فريق الخادم المسار لكل حساب مسجّل، أو يحدد الصلاحية المطلوبة.',
            'The server team opens the route to every signed-in account, or '
                'names the permission needed.'),
        GarageProbeIssue.routeMissing => _t(
            'ينشر فريق الخادم المسار بالضبط: GET /api/garage/models/ (بالشرطة '
                'الأخيرة).',
            'The server team deploys exactly GET /api/garage/models/ (with the '
                'trailing slash).'),
        GarageProbeIssue.rateLimited => _t(
            'انتظر دقيقة. يخزّن الخادم ردود CarImagesAPI بدل طلبها كل مرة.',
            'Wait a minute. The server caches CarImagesAPI replies instead of '
                'asking every time.'),
        GarageProbeIssue.serverError => _t(
            'يراجع فريق الخادم سجله عند وقت الفحص، ويتأكد من CARIMAGES_API_KEY '
                'وCARIMAGES_API_SECRET.',
            'The server team checks its log at the time of the check, and '
                'confirms CARIMAGES_API_KEY and CARIMAGES_API_SECRET.'),
        GarageProbeIssue.unexpectedStatus => _t(
            'يرسل الخادم 200 مع القائمة، أو 4xx/5xx بسبب واضح.',
            'The server sends 200 with the list, or 4xx/5xx with a clear '
                'reason.'),
        GarageProbeIssue.badReply => _t(
            'يعيد الخادم {"data": {"models": [ … ]}} كما في الوثيقة.',
            'The server returns {"data": {"models": [ … ]}} as documented.'),
        GarageProbeIssue.emptyCatalog => _t(
            'يتحقق فريق الخادم من تحويل اسم الشركة والموديل إلى معرّفات '
                'CarImagesAPI، ومن أن السيارة موجودة لديه.',
            'The server team checks how it turns the make and model into '
                'CarImagesAPI ids, and that the car exists there.'),
        GarageProbeIssue.allRejected => _t(
            'يصحح فريق الخادم الحقل المذكور تحت كل سجل.',
            'The server team fixes the field named under each record.'),
        GarageProbeIssue.noMatch => _t(
            'يكتب الخادم في coverage شركة سيارتك وموديلها وسنواتها كما هي '
                'في التطبيق.',
            'The server writes your car’s make, model and years into coverage '
                'as the app has them.'),
        GarageProbeIssue.placeholderOnly => _t(
            'لا حل من التطبيق: CarImagesAPI لا يملك مجسّماً حقيقياً لهذه '
                'السيارة بعد.',
            'Nothing to do in the app: CarImagesAPI has no real model for this '
                'car yet.'),
        GarageProbeIssue.underReview => _t(
            'يضع الخادم verification: "verified" بعد مراجعة المجسّم.',
            'The server sets verification: "verified" after reviewing the '
                'model.'),
        GarageProbeIssue.approximate => _t(
            'لمجسّم أدق يضيف المزوّد جيل سيارتك أو هيكلها.',
            'For a closer model the provider adds your car’s generation or '
                'body.'),
        GarageProbeIssue.linkExpired => _t(
            'يُصدر الخادم رابطاً جديداً مع كل طلب للفهرس، ولا يخزّن الروابط.',
            'The server issues a fresh link with every catalog request and '
                'doesn’t store links.'),
        GarageProbeIssue.fileUnauthorized ||
        GarageProbeIssue.fileForbidden =>
          _t(
              'يتأكد فريق الخادم أن /api/garage/files/ يقبل Authorization: '
                  'Bearer من التطبيق.',
              'The server team confirms /api/garage/files/ accepts the app’s '
                  'Authorization: Bearer.'),
        GarageProbeIssue.fileRateLimited => _t(
            'انتظر قليلاً. يخزّن الخادم الملف بدل تنزيله من المزوّد كل مرة.',
            'Wait a little. The server caches the file instead of fetching it '
                'from the provider every time.'),
        GarageProbeIssue.fileHost => _t(
            'يقدّم الخادم الملف من /api/garage/files/، أو يُضاف المضيف إلى '
                'GARAGE_CDN_HOST عند البناء.',
            'The server serves the file from /api/garage/files/, or the host '
                'is added to GARAGE_CDN_HOST at build time.'),
        GarageProbeIssue.fileStatus => _t(
            'يعيد رابط الملف 200 مع البايتات مباشرة، بلا تحويل.',
            'The file link returns 200 with the bytes directly, without a '
                'redirect.'),
        GarageProbeIssue.fileOffline =>
          _t('تحقق من الإنترنت وأعد الفحص.', 'Check the internet and retry.'),
        GarageProbeIssue.fileTooBig => _t(
            'يختار الخادم نسخة أصغر من المجسّم.',
            'The server picks a smaller version of the model.'),
        GarageProbeIssue.fileSize ||
        GarageProbeIssue.fileChecksum =>
          _t(
              'يحسب الخادم sizeBytes وsha256 على البايتات نفسها التي يرسلها، '
                  'بعد أي ضغط أو تحويل.',
              'The server computes sizeBytes and sha256 on the exact bytes it '
                  'sends, after any compression or conversion.'),
        GarageProbeIssue.fileNotGlb => _t(
            'يرسل الخادم GLB بلا Draco ولا KTX2.',
            'The server sends a GLB without Draco or KTX2.'),
        GarageProbeIssue.engineUnsupported => _t(
            'جرّب على هاتف حقيقي. في «وضع القيادة» يُستخدم الرسّام المبسّط.',
            'Try on a real phone. Driving mode uses the basic renderer.'),
        GarageProbeIssue.engineRejected => _t(
            'أرسل التقرير لفريق الخادم مع معرّف المجسّم.',
            'Send the report to the server team with the model id.'),
        GarageProbeIssue.engineTimeout => _t(
            'أعد الفحص. إن تكرر، أرسل التقرير مع معرّف المجسّم.',
            'Check again. If it repeats, send the report with the model id.'),
      };

  /// سبب رفض السجل بلغة المستخدم، والحقل الذي يصلحه الخادم.
  String recordProblem(GarageRecordProblem problem) => switch (problem) {
        GarageRecordProblem.notObject =>
          _t('ليس كائن JSON', 'Not a JSON object'),
        GarageRecordProblem.format =>
          _t('format ليس "glb"', 'format is not "glb"'),
        GarageRecordProblem.id => _t('id ناقص أو بأحرف غير مسموحة',
            'id missing or has disallowed characters'),
        GarageRecordProblem.version =>
          _t('version ناقص أو غير صالح', 'version missing or invalid'),
        GarageRecordProblem.coverage => _t(
            'coverage ناقص: يلزم kind وmake وmodel',
            'coverage missing: needs kind, make and model'),
        GarageRecordProblem.size => _t('sizeBytes ناقص', 'sizeBytes missing'),
        GarageRecordProblem.sha256 => _t(
            'sha256 ناقص أو ليس 64 خانة ست عشرية',
            'sha256 missing or not 64 hex characters'),
        GarageRecordProblem.license =>
          _t('license.name ناقص', 'license.name missing'),
        GarageRecordProblem.source => _t('source ناقص', 'source missing'),
        GarageRecordProblem.url => _t('url ناقص أو ليس https://',
            'url missing or not https://'),
        GarageRecordProblem.provider => _t(
            'provider غير صالح (id بأحرف صغيرة)',
            'provider invalid (lower-case id)'),
      };

  String hostRejected(String host) => _t(
      'مضيف الملف $host غير مسموح', 'File host $host is not allowed');
  String get recordAccepted => _t('مقبول', 'Accepted');
  String covers(String value) => _t('يغطي: $value', 'Covers: $value');
}
