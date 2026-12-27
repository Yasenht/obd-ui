// تركيب فيلم الترحيب: التمريرة الواحدة تعطي صورة الطبقات نفسها، وترسم الفيديو
// مرة واحدة. يحتاج المظلل إلى Impeller:
//   flutter test --enable-impeller test/welcome_film_shader_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drive_scope/widgets/welcome/welcome_motion.dart';
import 'package:drive_scope/widgets/welcome/welcome_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('المظلل يطابق الطبقات، ويرسم المصدر مرة واحدة', (tester) async {
    // مقاس هاتف حقيقي: الخانة فيه بدقتها الأصلية.
    const size = Size(1080, 2340);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (shader, film) = (await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(WelcomeFilm.shader);
      final codec = await ui
          .instantiateImageCodec(File(WelcomeFilm.still).readAsBytesSync());
      return (program.fragmentShader(), (await codec.getNextFrame()).image);
    }))!;

    Future<Uint8List> draw(WelcomeMotion motion, bool onePass) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.rtl,
        child: RepaintBoundary(
          child: ColoredBox(
            color: Colors.black,
            child: WelcomeFilmView(
              motion: motion,
              frame: WelcomeFrame(
                  size: size, road: const Rect.fromLTWH(48, 2120, 984, 152)),
              source: RawImage(
                  image: film,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low),
              partColor: const Color(0xFF3D8BFF),
              bodyColor: const Color(0xFF8A93A3),
              shader: onePass ? shader : null,
            ),
          ),
        ),
      ));
      expect(find.byType(RawImage), findsNWidgets(onePass ? 1 : 4));
      final box = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first);
      return (await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        return bytes;
      }))!;
    }

    for (final drag in [0.0, 130.0, 400.0]) {
      final motion = WelcomeMotion()..travel = 720;
      if (drag > 0) {
        motion
          ..grab()
          ..drag(drag, 0);
      }
      for (var i = 0; i < 150; i++) {
        motion.advance(1 / 60, filmPlaying: true);
      }
      final layers = await draw(motion, false);
      final once = await draw(motion, true);
      var sum = 0, far = 0;
      var light = 0;
      // أسفل 77% يغطيه التظليل: الطبقات لا تكشف الداخل تحته.
      final end = 1080 * (2340 * .76).floor() * 4;
      for (var i = 0; i < end; i++) {
        if (i % 4 == 3) continue;
        final d = (layers[i] - once[i]).abs();
        sum += d;
        light += layers[i];
        if (d > 24) far++;
      }
      final count = end * 3 / 4;
      debugPrint('drag $drag: mean ${(sum / count).toStringAsFixed(2)} '
          'far ${(far / count * 100).toStringAsFixed(2)}% '
          'light ${(light / count).toStringAsFixed(1)}');
      expect(light / count, greaterThan(1));
      expect(sum / count, lessThan(2), reason: 'سحب $drag');
      expect(far / count, lessThan(.01), reason: 'سحب $drag');
      await tester.pumpWidget(const SizedBox());
      motion.dispose();
    }
    shader.dispose();
    film.dispose();
  }, skip: !ui.ImageFilter.isShaderFilterSupported);
}
