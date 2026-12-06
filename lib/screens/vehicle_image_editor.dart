import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/vehicle_image.dart';
import '../services/vehicle_image_processing.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';

/// مصدر اختيار الصورة — مجرد حتى يُختبر المسار دون إضافة الكاميرا.
typedef VehicleImagePickFn = Future<Uint8List?> Function(ImageSource source);

/// الاختيار الافتراضي عبر `image_picker`. الأذونات تُطلب من النظام عند
/// النقر فقط (لا شيء عند الإقلاع). الأبعاد/الجودة محددة سلفاً لتقليل
/// الذاكرة، وبيانات الصورة الوصفية لا تُطلب.
Future<Uint8List?> pickVehicleImage(ImageSource source) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 3000,
    maxHeight: 3000,
    imageQuality: 92,
    requestFullMetadata: false,
    preferredCameraDevice: CameraDevice.rear,
  );
  if (file == null) return null;
  final length = await file.length();
  if (length > VehicleImageLimits.maxInputBytes) {
    throw const VehicleImageException(
        'حجم الصورة كبير جداً (الحد 20 ميغابايت).');
  }
  return file.readAsBytes();
}

/// ورقة "تعديل صورة المركبة": المعرض، الكاميرا، استعادة الافتراضية.
Future<void> showVehicleImageOptions(
  BuildContext context, {
  required String vehicleKey,
  required String vehicleName,
  VehicleImagePickFn pick = pickVehicleImage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final controller = sheetContext.controller;
      final meta = controller.vehicleImages.customMeta(vehicleKey);
      final palette = Palette.of(sheetContext);
      Future<void> choose(ImageSource source) async {
        Navigator.of(sheetContext).pop();
        await _pickAndEdit(context, controller, source, pick);
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'صورة المركبة',
                subtitle: vehicleName,
                icon: Icons.photo_camera_back_outlined,
              ),
              if (meta != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      meta.syncState == VehicleImageSyncState.synced
                          ? Icons.cloud_done_outlined
                          : meta.syncState == VehicleImageSyncState.failed
                              ? Icons.cloud_off_outlined
                              : Icons.cloud_upload_outlined,
                      size: 16,
                      color: palette.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'صورة مخصصة — ${meta.syncState.label}'
                        '${meta.syncError == null ? '' : ' (${meta.syncError})'}',
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('اختيار من المعرض'),
                onTap: () => unawaited(choose(ImageSource.gallery)),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('التقاط صورة بالكاميرا'),
                onTap: () => unawaited(choose(ImageSource.camera)),
              ),
              ListTile(
                enabled: meta != null,
                leading: const Icon(Icons.restore_rounded),
                title: const Text('استعادة الصورة الافتراضية'),
                subtitle:
                    const Text('تُحذف صورتك المخصصة وتعود الصورة التلقائية.'),
                onTap: meta == null
                    ? null
                    : () async {
                        Navigator.of(sheetContext).pop();
                        await controller.restoreDefaultVehicleImage();
                        if (!context.mounted) return;
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            const SnackBar(
                                content: Text('أُعيدت الصورة الافتراضية')));
                      },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _pickAndEdit(
  BuildContext context,
  AppController controller,
  ImageSource source,
  VehicleImagePickFn pick,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  void fail(String message) {
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  try {
    final bytes = await pick(source);
    if (bytes == null || !context.mounted) return;
    // فحص سريع للرأس قبل أي عمل ثقيل (نوع، حجم، أبعاد).
    inspectVehicleImage(bytes);
    final result = await Navigator.of(context).push<ProcessedVehicleImage>(
      MaterialPageRoute<ProcessedVehicleImage>(
        builder: (_) => VehicleImageCropScreen(source: bytes),
        fullscreenDialog: true,
      ),
    );
    if (result == null) return;
    await controller.saveCustomVehicleImage(result);
    messenger
        ?.showSnackBar(const SnackBar(content: Text('حُفظت صورة المركبة')));
  } on VehicleImageException catch (error) {
    fail(error.message);
  } on PlatformException catch (error) {
    final denied = error.code.contains('access_denied') ||
        error.code.contains('permission');
    fail(denied
        ? (source == ImageSource.camera
            ? 'لا يوجد إذن لاستخدام الكاميرا. فعّله من إعدادات الجهاز.'
            : 'لا يوجد إذن للوصول إلى الصور. فعّله من إعدادات الجهاز.')
        : 'تعذر فتح ${source == ImageSource.camera ? 'الكاميرا' : 'المعرض'}: '
            '${error.message ?? error.code}');
  } catch (error) {
    fail('تعذر حفظ الصورة: $error');
  }
}

/// شاشة القص والتعديل: إطار بنسبة بطاقة المركبة (16:9)، تكبير وتحريك
/// بالإصبعين، تدوير بأرباع، ثم معاينة الناتج قبل الحفظ.
class VehicleImageCropScreen extends StatefulWidget {
  const VehicleImageCropScreen({super.key, required this.source});

  final Uint8List source;

  @override
  State<VehicleImageCropScreen> createState() => _VehicleImageCropScreenState();
}

class _VehicleImageCropScreenState extends State<VehicleImageCropScreen> {
  TransformationController _transform = TransformationController();
  NormalizedVehicleImage? _image;
  ProcessedVehicleImage? _preview;
  String? _error;
  bool _working = false;
  int _turns = 0;
  Size _frame = Size.zero;
  Size _child = Size.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_normalize());
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _normalize() async {
    try {
      final normalized = await normalizeVehicleImageAsync(widget.source);
      if (!mounted) return;
      setState(() => _image = normalized);
    } on VehicleImageException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذرت قراءة الصورة: $error');
    }
  }

  Size get _rotatedSize {
    final image = _image!;
    return _turns.isOdd
        ? Size(image.height.toDouble(), image.width.toDouble())
        : Size(image.width.toDouble(), image.height.toDouble());
  }

  /// حجم الصورة المعروضة بحيث تغطي الإطار كاملاً، وتوسيطها.
  void _layout(Size frame) {
    if (frame == _frame && _child != Size.zero) return;
    _frame = frame;
    final size = _rotatedSize;
    final scale =
        math.max(frame.width / size.width, frame.height / size.height);
    _child = Size(size.width * scale, size.height * scale);
    // يُستدعى أثناء البناء: لا يُعدَّل متحكم مُستمَع إليه (يطلق setState
    // أثناء البناء)، بل يُستبدل بمتحكم جديد ويُحرَّر القديم بعد الإطار.
    final previous = _transform;
    _transform = TransformationController(Matrix4.identity()
      ..translateByDouble((frame.width - _child.width) / 2,
          (frame.height - _child.height) / 2, 0, 1));
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  void _rotate() {
    setState(() {
      _turns = (_turns + 1) % 4;
      _child = Size.zero;
      _preview = null;
    });
  }

  /// المنطقة الظاهرة في الإطار كنِسَب من الصورة المعروضة.
  NormalizedCrop _currentCrop() {
    final m = _transform.value;
    final scale = m.getMaxScaleOnAxis();
    final tx = m.storage[12];
    final ty = m.storage[13];
    final left = (-tx / scale) / _child.width;
    final top = (-ty / scale) / _child.height;
    final width = (_frame.width / scale) / _child.width;
    final height = (_frame.height / scale) / _child.height;
    return NormalizedCrop(
      left.clamp(0.0, 1.0),
      top.clamp(0.0, 1.0),
      width.clamp(0.0, 1.0),
      height.clamp(0.0, 1.0),
    );
  }

  Future<void> _process() async {
    final image = _image;
    if (image == null || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final processed = await processVehicleImageAsync(VehicleImageRequest(
        bytes: image.bytes,
        crop: _currentCrop(),
        quarterTurns: _turns,
      ));
      if (!mounted) return;
      setState(() => _preview = processed);
    } on VehicleImageException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذرت معالجة الصورة: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final image = _image;
    final preview = _preview;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(preview == null ? 'قص صورة المركبة' : 'معاينة'),
        actions: [
          if (preview == null && image != null)
            IconButton(
              tooltip: 'تدوير',
              onPressed: _working ? null : _rotate,
              icon: const Icon(Icons.rotate_90_degrees_ccw_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: kScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                preview == null
                    ? 'حرّك الصورة وكبّرها بإصبعين حتى تظهر المركبة داخل الإطار.'
                    : 'هكذا ستظهر في بطاقة المركبة. حُذفت بيانات الموقع '
                        'والكاميرا من الصورة.',
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    height: 1.5,
                    color: palette.textMuted),
              ),
              const SizedBox(height: AppSpace.md),
              // الإطار يتقلص ليتسع للمساحة المتاحة (شاشات قصيرة/أفقية) بدل
              // التمرير — التمرير العمودي يتعارض مع تحريك الصورة.
              Flexible(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: VehicleImageLimits.aspectRatio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: palette.surface),
                        child: _error != null && image == null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(_error!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: AppColors.error)),
                                ),
                              )
                            : image == null
                                ? const MotionSkeleton(height: double.infinity)
                                : preview != null
                                    ? Image.memory(preview.jpeg,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true)
                                    : LayoutBuilder(builder: (context, box) {
                                        _layout(box.biggest);
                                        return InteractiveViewer(
                                          transformationController: _transform,
                                          constrained: false,
                                          minScale: 1,
                                          maxScale: 5,
                                          boundaryMargin: EdgeInsets.zero,
                                          child: SizedBox(
                                            width: _child.width,
                                            height: _child.height,
                                            child: RotatedBox(
                                              quarterTurns: _turns,
                                              child: Image.memory(image.bytes,
                                                  fit: BoxFit.fill,
                                                  gaplessPlayback: true),
                                            ),
                                          ),
                                        );
                                      }),
                      ),
                    ),
                  ),
                ),
              ),
              if (_error != null && image != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!, style: const TextStyle(color: AppColors.error)),
              ],
              if (preview != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  '${preview.width}×${preview.height} بكسل • '
                  '${(preview.jpeg.length / 1024).toStringAsFixed(0)} ك.ب',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted),
                ),
              ],
              const SizedBox(height: AppSpace.lg),
              if (preview == null)
                FilledButton.icon(
                  onPressed: image == null || _working
                      ? null
                      : () => unawaited(_process()),
                  icon: _working
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.crop_rounded),
                  label: const Text('قص ومعاينة'),
                )
              else ...[
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(preview),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('استخدام هذه الصورة'),
                ),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _preview = null),
                  icon: const Icon(Icons.crop_rotate_rounded),
                  label: const Text('تعديل القص'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
