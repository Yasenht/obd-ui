import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';

/// تظهر مدة تحميل الحساب والإعدادات فقط، بلا انتظار ثابت.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.oliveDark,
      body: Stack(
        alignment: Alignment.center,
        children: [
          const Align(alignment: Alignment(0, 0.6), child: _SlowLoading()),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(
                begin: AppMotion.reduced(context) ? 1 : 0.85, end: 1),
            duration:
                AppMotion.duration(context, const Duration(milliseconds: 700)),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.scale(scale: value, child: child);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 28,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.directions_car_filled_rounded,
                    size: 52,
                    color: AppColors.lightBorder,
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'DriveScope',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppColors.darkText,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'مركز تشخيص المركبات عبر OBD-II',
                  style: TextStyle(
                    color: AppColors.lightBorder,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// مؤشر عمل لا يظهر إلا إن طال التحميل (سؤال الخادم بعد غياب طويل)، حتى لا
/// تبدو الشاشة متوقفة.
class _SlowLoading extends StatelessWidget {
  const _SlowLoading();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(seconds: 2),
        builder: (context, value, _) => value < 1
            ? const SizedBox.shrink()
            : const CircularProgressIndicator(color: AppColors.lightBorder),
      );
}
