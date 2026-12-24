import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../app_motion.dart';
import 'garage_strings.dart';

/// صورة المزوّد للسيارة المطابقة (CarImagesAPI مثلاً)، من رابط أعطاه خادمنا.
///
/// تُستعمل معاينةً أثناء تجهيز المجسّم، وبديلاً حين لا يُعرض مجسّم، قبل
/// صورة المستخدم المحفوظة. لا تُحفظ ولا تحل محل صورة المستخدم في أي شاشة
/// أخرى. إن تعذّر تحميلها يظهر [fallback].
class GarageProviderPhoto extends StatelessWidget {
  const GarageProviderPhoto({
    super.key,
    required this.url,
    required this.fallback,
    this.caption = true,
  });

  final Uri url;
  final Widget fallback;

  /// يقول تحت الصورة إنها صورة لا مجسّم.
  final bool caption;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final image = Image.network(
      '$url',
      key: ValueKey('garage-provider-photo-$url'),
      fit: BoxFit.contain,
      semanticLabel: s.previewNote,
      // لا ترويسات ولا مفاتيح: الرابط موقَّع أو عام من الخادم.
      frameBuilder: (context, child, frame, synchronous) => synchronous
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: AppMotion.duration(context, AppMotion.page),
              curve: AppMotion.standard,
              child: child,
            ),
      errorBuilder: (context, error, stack) => fallback,
    );
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 300),
            child: image,
          ),
          if (caption)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Text(
                s.previewNote,
                style: const TextStyle(
                    fontSize: AppFontSize.micro, color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }
}
