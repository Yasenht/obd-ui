import 'package:drive_scope/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('entrance does not replay when its contents rebuild',
      (tester) async {
    Widget view(String text) =>
        MaterialApp(home: MotionEntrance(child: Text(text)));
    await tester.pumpWidget(view('first'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(
        tester
            .widget<Opacity>(find.descendant(
                of: find.byType(MotionEntrance),
                matching: find.byType(Opacity)))
            .opacity,
        1);
    await tester.pumpWidget(view('updated'));
    expect(
        tester
            .widget<Opacity>(find.descendant(
                of: find.byType(MotionEntrance),
                matching: find.byType(Opacity)))
            .opacity,
        1);
  });

  testWidgets(
      'reduced motion displays entrance immediately and skeleton is static',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: Column(
          children: [MotionEntrance(child: Text('ready')), MotionSkeleton()]),
    )));
    await tester.pump();
    expect(
        tester
            .widget<Opacity>(find.descendant(
                of: find.byType(MotionEntrance),
                matching: find.byType(Opacity)))
            .opacity,
        1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
