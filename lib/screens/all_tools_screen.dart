import 'package:flutter/material.dart';

import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'home_widgets/vehicle_overview.dart' show ToolsHub;

/// AllToolsScreen — شاشة كل أدوات التطبيق (12) في شبكة متجاوبة ([ToolsHub]).
///
/// تُعرض كتبويب «الأدوات» (ToolsNavigationTab) في [MainShell]، وزر «عرض
/// المزيد» في الرئيسية ينتقل إلى التبويب نفسه — شاشة واحدة ومسار واحد.
class AllToolsScreen extends StatelessWidget {
  const AllToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final en = Localizations.maybeLocaleOf(context)?.languageCode == 'en';
    return Scaffold(
      appBar: AppBar(title: Text(en ? 'Tools' : 'الأدوات')),
      body: ListView(
        padding: kScreenPadding,
        children: [
          Text(
            en
                ? 'Every DriveScope tool, in one place.'
                : 'كل أدوات DriveScope في مكان واحد.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          const MotionEntrance(child: ToolsHub()),
        ],
      ),
    );
  }
}
