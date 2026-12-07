import 'package:flutter/material.dart';

import '../services/vehicle_catalog.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

// ============================================================
// منتقي قابل للبحث للماركة/الموديل/السنة:
// حقل أنيق يفتح ورقة سفلية بمحرك بحث حي فوق القائمة.
// يحل محل DropdownButtonFormField الذي لا يناسب القوائم الطويلة.
//
// - [showVehiclePickerSheet]: قائمة نصوص بسيطة (الواجهة الأصلية).
// - [showVehicleItemPickerSheet]: عناصر غنية (شعار، وصف، أسماء بديلة للبحث
//   بالعربية) مقسّمة إلى أقسام (الأكثر اختياراً، الشائعة، أ–ي) مع خيار
//   الإدخال اليدوي عند غياب العنصر.
// ============================================================

/// حقل الاختيار: يظهر القيمة الحالية أو التلميح، ويفتح
/// [showVehiclePickerSheet] عند الضغط (ما لم يكون معطلاً).
class VehiclePickerField extends StatelessWidget {
  const VehiclePickerField({
    super.key,
    required this.label,
    required this.hint,
    required this.values,
    required this.onChanged,
    this.value,
    this.icon = Icons.directions_car_rounded,
    this.enabled = true,
    this.disabledHint,
    this.leading,
    this.onTap,
    this.badge,
    this.subtitle,
  });

  /// العنوان الظاهر أعلى الحقل (مثل "ماركة السيارة").
  final String label;

  /// التلميح عند عدم وجود قيمة مختارة.
  final String hint;

  /// القيمة المختارة حالياً (قد تكون null).
  final String? value;

  /// الخيارات المعروضة داخل الورقة القابلة للبحث.
  final List<String> values;

  /// استدعاء عند الاختيار من الورقة.
  final ValueChanged<String?> onChanged;

  /// أيقونة بادئة الحقل.
  final IconData icon;

  /// تعطيل الحقل (مثلاً: الموديل قبل اختيار الماركة).
  final bool enabled;

  /// نص يظهر بدل التلميح عندما يكون الحقل معطلاً.
  final String? disabledHint;

  /// بديل للأيقونة البادئة (مثل شعار الشركة).
  final Widget? leading;

  /// فتح منتقٍ مخصص بدل الورقة النصية الافتراضية.
  final VoidCallback? onTap;

  /// شارة صغيرة بجانب العنوان (مثل «من رقم الهيكل»).
  final String? badge;

  /// سطر ثانوي تحت القيمة (مثل سنوات الإنتاج).
  final String? subtitle;

  Future<void> _openPicker(BuildContext context) async {
    if (onTap != null) {
      onTap!();
      return;
    }
    final selected = await showVehiclePickerSheet(
      context,
      title: label,
      values: values,
      selected: value,
    );
    if (selected != null) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    return _PickerFieldFrame(
      label: label,
      badge: badge,
      enabled: enabled,
      hasValue: value != null && value!.isNotEmpty,
      text:
          value != null && value!.isNotEmpty ? value! : (disabledHint ?? hint),
      subtitle: subtitle,
      icon: icon,
      leading: leading,
      onTap: () => _openPicker(context),
    );
  }
}

/// حقل اختيار سنة الصنع — نفس لغة تصميم حقل النص مع قيم رقمية،
/// ويفتح ورقة الاختيار القابلة للبحث (البحث بالأرقام يعمل طبيعياً:
/// "198" يجد 1980-1989 مثلاً).
class VehicleYearPickerField extends StatelessWidget {
  const VehicleYearPickerField({
    super.key,
    required this.label,
    required this.hint,
    required this.values,
    required this.onChanged,
    this.value,
    this.icon = Icons.event_available_rounded,
    this.enabled = true,
    this.disabledHint,
    this.onTap,
    this.badge,
    this.subtitle,
  });

  final String label;
  final String hint;

  /// السنة المختارة حالياً (قد تكون null).
  final int? value;

  /// سنوات الصنع المتاحة (تنازلياً).
  final List<int> values;

  final ValueChanged<int?> onChanged;
  final IconData icon;
  final bool enabled;
  final String? disabledHint;

  /// فتح منتقٍ مخصص بدل الورقة الافتراضية.
  final VoidCallback? onTap;
  final String? badge;
  final String? subtitle;

  Future<void> _openPicker(BuildContext context) async {
    if (onTap != null) {
      onTap!();
      return;
    }
    final selected = await showVehicleYearPickerSheet(
      context,
      title: label,
      values: values,
      selected: value,
    );
    if (selected != null) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    return _PickerFieldFrame(
      label: label,
      badge: badge,
      enabled: enabled,
      hasValue: value != null,
      text: value != null ? '$value' : (disabledHint ?? hint),
      subtitle: subtitle,
      icon: icon,
      onTap: () => _openPicker(context),
    );
  }
}

/// الإطار المشترك لحقلي الاختيار (نفس التصميم السابق حرفياً).
class _PickerFieldFrame extends StatelessWidget {
  const _PickerFieldFrame({
    required this.label,
    required this.enabled,
    required this.hasValue,
    required this.text,
    required this.icon,
    required this.onTap,
    this.badge,
    this.subtitle,
    this.leading,
  });

  final String label;
  final bool enabled;
  final bool hasValue;
  final String text;
  final IconData icon;
  final VoidCallback onTap;
  final String? badge;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.textMuted,
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              PickerBadge(label: badge!),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Material(
          color: enabled
              ? palette.surface
              : palette.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: enabled ? onTap : null,
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: 14, vertical: leading == null ? 13 : 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: enabled
                      ? (hasValue
                          ? palette.onPrimary.withValues(alpha: 0.45)
                          : palette.border)
                      : palette.border.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  leading ??
                      Icon(
                        icon,
                        size: 19,
                        color: enabled
                            ? (hasValue ? palette.onPrimary : palette.textMuted)
                            : palette.textMuted.withValues(alpha: 0.6),
                      ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight:
                                hasValue ? FontWeight.w700 : FontWeight.w400,
                            color: hasValue
                                ? palette.text
                                : palette.textMuted
                                    .withValues(alpha: enabled ? 1 : 0.7),
                          ),
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                        ),
                        if (subtitle != null && hasValue)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppFontSize.micro,
                              color: palette.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: enabled
                        ? palette.textMuted
                        : palette.textMuted.withValues(alpha: 0.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// شارة مصدر صغيرة (مثل «من رقم الهيكل»).
class PickerBadge extends StatelessWidget {
  const PickerBadge({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tone = color ?? palette.onPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: AppRadius.pillAll,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontSize.micro,
          fontWeight: FontWeight.w700,
          color: tone,
        ),
      ),
    );
  }
}

/// ورقة سفلية أنيقة للاختيار مع بحث حي:
/// - حقل بحث يرشّح القائمة لحظياً (غير حساس لحالة الأحرف).
/// - العنصر المختار مميّز بلون العلامة مع أيقونة تأكيد.
/// - حالة فراغ عند عدم تطابق البحث، وعدّاد للنتائج.
Future<String?> showVehiclePickerSheet(
  BuildContext context, {
  required String title,
  required List<String> values,
  String? selected,
  IconData icon = Icons.directions_car_rounded,
}) async {
  final outcome = await showVehicleItemPickerSheet<String>(
    context,
    title: title,
    icon: icon,
    selected: selected,
    sections: <VehiclePickerSection<String>>[
      VehiclePickerSection<String>(items: <VehiclePickerItem<String>>[
        for (final value in values)
          VehiclePickerItem<String>(value: value, label: value),
      ]),
    ],
  );
  return outcome?.value;
}

/// ورقة اختيار سنة الصنع: نفس لغة التصميم مع قيم رقمية —
/// البحث بالأرقام يعمل طبيعياً ("198" يجد 1980-1989 مثلاً).
Future<int?> showVehicleYearPickerSheet(
  BuildContext context, {
  required String title,
  required List<int> values,
  int? selected,
}) async {
  final picked = await showVehiclePickerSheet(
    context,
    title: title,
    values: <String>[for (final year in values) '$year'],
    selected: selected == null ? null : '$selected',
    icon: Icons.event_available_rounded,
  );
  if (picked == null) return null;
  return int.tryParse(picked);
}

// ============================================================
// المنتقي الغني
// ============================================================

/// عنصر في المنتقي الغني.
class VehiclePickerItem<T> {
  const VehiclePickerItem({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
    this.searchTerms = const <String>[],
    this.badge,
  });

  final T value;

  /// النص الأساسي (لاتيني غالباً: اسم الشركة/الموديل).
  final String label;
  final String? subtitle;
  final Widget? leading;

  /// أسماء بديلة يُبحث فيها ولا تُعرض (الاسم العربي، الاختصارات...).
  final List<String> searchTerms;
  final String? badge;
}

/// قسم بعنوان (العنوان null = قائمة بلا ترويسة).
class VehiclePickerSection<T> {
  const VehiclePickerSection({
    required this.items,
    this.title,
    this.icon,
  });

  final String? title;
  final IconData? icon;
  final List<VehiclePickerItem<T>> items;
}

/// نتيجة المنتقي: عنصر مختار أو طلب إدخال يدوي (مع نص البحث إن وُجد).
class VehiclePickerOutcome<T> {
  const VehiclePickerOutcome.value(T this.value)
      : manualText = null,
        isManual = false;
  const VehiclePickerOutcome.manual(this.manualText)
      : value = null,
        isManual = true;

  final T? value;
  final String? manualText;
  final bool isManual;
}

/// ورقة اختيار غنية بأقسام وبحث في الأسماء البديلة.
///
/// عند البحث تُدمج الأقسام في قائمة واحدة بلا تكرار، والمطابقة من بداية
/// الاسم تظهر أولاً. [manualEntryLabel] يضيف خيار «إدخال يدوي» أسفل القائمة
/// وفي حالة عدم وجود نتائج.
Future<VehiclePickerOutcome<T>?> showVehicleItemPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<VehiclePickerSection<T>> sections,
  T? selected,
  IconData icon = Icons.directions_car_rounded,
  String? manualEntryLabel,
  String? footerNote,
}) {
  return showModalBottomSheet<VehiclePickerOutcome<T>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    backgroundColor: Palette.of(context).card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
    ),
    builder: (sheetContext) => _ItemPickerSheet<T>(
      title: title,
      sections: sections,
      selected: selected,
      icon: icon,
      manualEntryLabel: manualEntryLabel,
      footerNote: footerNote,
    ),
  );
}

/// صف في القائمة المسطحة: ترويسة قسم أو عنصر.
class _Row<T> {
  const _Row.header(this.title, this.icon) : item = null;
  const _Row.item(VehiclePickerItem<T> this.item)
      : title = null,
        icon = null;
  final String? title;
  final IconData? icon;
  final VehiclePickerItem<T>? item;
}

class _ItemPickerSheet<T> extends StatefulWidget {
  const _ItemPickerSheet({
    required this.title,
    required this.sections,
    required this.selected,
    required this.icon,
    this.manualEntryLabel,
    this.footerNote,
  });

  final String title;
  final List<VehiclePickerSection<T>> sections;
  final T? selected;
  final IconData icon;
  final String? manualEntryLabel;
  final String? footerNote;

  @override
  State<_ItemPickerSheet<T>> createState() => _ItemPickerSheetState<T>();
}

class _ItemPickerSheetState<T> extends State<_ItemPickerSheet<T>> {
  final TextEditingController _search = TextEditingController();
  late List<_Row<T>> _rows;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _rebuild();
    _search.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _search.removeListener(_applyFilter);
    _search.dispose();
    super.dispose();
  }

  void _applyFilter() => setState(_rebuild);

  void _rebuild() {
    final query = _search.text.trim();
    final rows = <_Row<T>>[];
    if (query.isEmpty) {
      final seen = <T>{};
      for (final section in widget.sections) {
        if (section.items.isEmpty) continue;
        if (section.title != null) {
          rows.add(_Row<T>.header(section.title, section.icon));
        }
        for (final item in section.items) {
          rows.add(_Row<T>.item(item));
          seen.add(item.value);
        }
      }
      _count = seen.length;
    } else {
      final seen = <T>{};
      final starts = <VehiclePickerItem<T>>[];
      final contains = <VehiclePickerItem<T>>[];
      final queryKey = query.toLowerCase();
      for (final section in widget.sections) {
        for (final item in section.items) {
          if (seen.contains(item.value)) continue;
          final terms = <String>[item.label, ...item.searchTerms];
          if (!VehicleCatalog.matchesQuery(query, terms)) continue;
          seen.add(item.value);
          final prefix = terms.any((t) => t.toLowerCase().startsWith(queryKey));
          (prefix ? starts : contains).add(item);
        }
      }
      for (final item in <VehiclePickerItem<T>>[...starts, ...contains]) {
        rows.add(_Row<T>.item(item));
      }
      _count = seen.length;
    }
    _rows = rows;
  }

  Widget _manualTile(BuildContext context) {
    final palette = Palette.of(context);
    final query = _search.text.trim();
    final label = query.isEmpty
        ? widget.manualEntryLabel!
        : '${widget.manualEntryLabel!} — «$query»';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: palette.onPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          key: const ValueKey('picker-manual-entry'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => Navigator.of(context).pop(
              VehiclePickerOutcome<T>.manual(query.isEmpty ? null : query)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.edit_note_rounded,
                    size: 20, color: palette.onPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w700,
                      color: palette.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.78;
    final manual = widget.manualEntryLabel != null;
    final itemRows = _rows.where((row) => row.item != null).length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
          18, 4, 18, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الترويسة: العنوان + العدّاد الحي.
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: palette.onPrimary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(widget.icon, size: 18, color: palette.onPrimary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                Text(
                  '$_count ${_count == 1 ? 'خيار' : 'خياراً'}',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // حقل البحث — ترشيح لحظي مع زر إزالة.
            TextField(
              controller: _search,
              // بلا فتح تلقائي للوحة المفاتيح حتى لا تغطي القائمة.
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'ابحث…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: () {
                          _search.clear();
                          setState(_rebuild);
                        },
                        icon: Icon(Icons.close_rounded,
                            size: 18, color: palette.textMuted),
                      ),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // القائمة: مرشّحة حياً، المختار مميّز.
            Flexible(
              child: itemRows == 0
                  ? SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _EmptyResults(query: _search.text.trim()),
                          if (manual) _manualTile(context),
                        ],
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _rows.length + (manual ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _rows.length) return _manualTile(context);
                        final row = _rows[index];
                        if (row.item == null) {
                          return _SectionHeader(
                              title: row.title!, icon: row.icon);
                        }
                        return _ItemTile<T>(
                          item: row.item!,
                          selected: row.item!.value == widget.selected,
                        );
                      },
                    ),
            ),
            if (widget.footerNote != null) ...[
              const SizedBox(height: 8),
              Text(
                widget.footerNote!,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.icon});

  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: palette.textMuted),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w800,
                color: palette.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemTile<T> extends StatelessWidget {
  const _ItemTile({required this.item, required this.selected});

  final VehiclePickerItem<T> item;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected
            ? palette.onPrimary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => Navigator.of(context)
              .pop(VehiclePickerOutcome<T>.value(item.value)),
          child: Container(
            padding: EdgeInsets.symmetric(
                horizontal: 14, vertical: item.leading == null ? 11 : 7),
            child: Row(
              children: [
                if (item.leading != null) ...[
                  item.leading!,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: AppFontSize.body,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w500,
                          color: selected ? palette.onPrimary : palette.text,
                        ),
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                      ),
                      if (item.subtitle != null)
                        Text(
                          item.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            color: palette.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (item.badge != null) ...[
                  const SizedBox(width: 6),
                  PickerBadge(label: item.badge!),
                ],
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check_circle_rounded,
                      size: 18, color: palette.onPrimary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// حالة عدم وجود نتائج مطابقة للبحث.
class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 34, color: palette.textMuted),
          const SizedBox(height: 10),
          Text(
            query.isEmpty ? 'لا توجد خيارات' : 'لا نتائج مطابقة لـ "$query"',
            style: TextStyle(
                fontSize: AppFontSize.bodySmall, color: palette.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
