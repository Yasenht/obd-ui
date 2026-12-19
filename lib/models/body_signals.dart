/// أبواب السيارة وأضواؤها كما تبثها على شبكتها (فيرموير 5.3.0، أوامر MON).
///
/// منطق صِرف: فك ردود الجهاز، وتحديد أي بت يتغير مع كل باب أو ضوء. لا معنى
/// ثابت لأي بت: لكل شركة رموزها، فيتعلمها التطبيق من سيارة المستخدم نفسها.
library;

import 'package:flutter/foundation.dart';

enum BodySignalGroup { openings, lights, other }

enum BodySignal {
  doorFrontLeft(BodySignalGroup.openings),
  doorFrontRight(BodySignalGroup.openings),
  doorRearLeft(BodySignalGroup.openings),
  doorRearRight(BodySignalGroup.openings),
  trunk(BodySignalGroup.openings),
  hood(BodySignalGroup.openings),
  headlights(BodySignalGroup.lights),
  highBeam(BodySignalGroup.lights),
  leftIndicator(BodySignalGroup.lights, blinks: true),
  rightIndicator(BodySignalGroup.lights, blinks: true),
  brakeLight(BodySignalGroup.lights),
  parkingBrake(BodySignalGroup.other),
  driverBelt(BodySignalGroup.other);

  const BodySignal(this.group, {this.blinks = false});

  final BodySignalGroup group;

  /// يومض وهو يعمل: البت يتبدل، والتبدل نفسه يعني «يعمل».
  final bool blinks;

  static BodySignal? byName(Object? name) =>
      values.where((signal) => signal.name == name).firstOrNull;
}

/// بت واحد في رسالة واحدة، وقيمته حين يكون الباب مفتوحاً أو الضوء مضاءً.
@immutable
class CanBit {
  const CanBit(this.id, this.byte, this.bit, {this.onHigh = true});

  final int id;
  final int byte;
  final int bit;
  final bool onHigh;

  String encode() => '${id.toRadixString(16)}:$byte:$bit:${onHigh ? 1 : 0}';

  static CanBit? decode(Object? raw) {
    if (raw is! String) return null;
    final parts = raw.split(':');
    if (parts.length != 4) return null;
    final id = int.tryParse(parts[0], radix: 16);
    final byte = int.tryParse(parts[1]);
    final bit = int.tryParse(parts[2]);
    if (id == null || byte == null || bit == null) return null;
    if (id < 0 || id > 0x1FFFFFFF || byte < 0 || byte > 7) return null;
    if (bit < 0 || bit > 7) return null;
    return CanBit(id, byte, bit, onHigh: parts[3] == '1');
  }

  /// المكان نفسه بغض النظر عن القيمة.
  bool sameBit(CanBit other) =>
      id == other.id && byte == other.byte && bit == other.bit;

  @override
  bool operator ==(Object other) =>
      other is CanBit && sameBit(other) && onHigh == other.onHigh;

  @override
  int get hashCode => Object.hash(id, byte, bit, onHigh);
}

/// رسالة رآها الجهاز خلال نافذة استماع: [all] بتات بقيت 1 طوال النافذة،
/// و[any] بتات كانت 1 مرة على الأقل.
@immutable
class CanFrame {
  const CanFrame(this.id, this.count, this.all, this.any);

  final int id;
  final int count;
  final List<int> all;
  final List<int> any;

  bool get seen => count > 0;

  /// `680:3:8:010000:01F000`، أو `5A0:0:0:-:-` حين لم تُرَ.
  static CanFrame? parse(String text) {
    final parts = text.split(':');
    if (parts.length != 5) return null;
    final id = int.tryParse(parts[0], radix: 16);
    final length = int.tryParse(parts[1]);
    final count = int.tryParse(parts[2]);
    if (id == null || length == null || count == null) return null;
    if (count == 0) return CanFrame(id, 0, const [], const []);
    final all = _bytes(parts[3], length);
    final any = _bytes(parts[4], length);
    if (all == null || any == null) return null;
    return CanFrame(id, count, all, any);
  }

  static List<int>? _bytes(String hex, int length) {
    if (length < 1 || length > 8 || hex.length != length * 2) return null;
    final bytes = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      final value = int.tryParse(hex.substring(i, i + 2), radix: 16);
      if (value == null) return null;
      bytes.add(value);
    }
    return bytes;
  }

  /// true/false إن ثبت البت طوال النافذة، وnull إن تبدّل أو لم يُرَ.
  bool? steady(CanBit bit) {
    if (!seen || bit.byte >= all.length) return null;
    final mask = 1 << bit.bit;
    if (all[bit.byte] & mask != 0) return true;
    if (any[bit.byte] & mask == 0) return false;
    return null;
  }

  /// كان البت بقيمة «يعمل» مرة على الأقل.
  bool touched(CanBit bit) {
    if (!seen || bit.byte >= all.length) return false;
    final mask = 1 << bit.bit;
    return bit.onHigh ? any[bit.byte] & mask != 0 : all[bit.byte] & mask == 0;
  }
}

/// رد `MONV?` أو `MONP=`: حقول `A=1` ورسائل `id:…` مفصولة بـ`;`.
@immutable
class MonitorReply {
  const MonitorReply(this.fields, this.frames);

  final Map<String, String> fields;
  final List<CanFrame> frames;

  int? number(String key) => int.tryParse(fields[key] ?? '');

  static MonitorReply parse(String response) {
    final fields = <String, String>{};
    final frames = <CanFrame>[];
    for (final part in response.trim().split(';')) {
      final equals = part.indexOf('=');
      if (equals > 0) {
        fields[part.substring(0, equals).trim().toUpperCase()] =
            part.substring(equals + 1).trim();
      } else if (CanFrame.parse(part.trim()) case final frame?) {
        frames.add(frame);
      }
    }
    return MonitorReply(fields, frames);
  }
}

/// يقارن ثلاث نوافذ استماع: قبل الفتح، ومفتوح، وبعد الإغلاق.
abstract final class BodySignalLearning {
  static const int maxCandidates = 24;

  /// رسالة رُئيت مرة واحدة لا تكفي للتفريق بين باب وعدّاد.
  static const int minFrames = 2;

  /// بايت تتغير فيه بتات كثيرة معاً: رقم أو مجموع تحقق، لا باب.
  static const int maxFlipsPerByte = 2;

  /// البتات التي ثبتت على قيمة قبل الفتح وبعد الإغلاق، وتغيّرت بينهما. الأرجح
  /// أولاً.
  static List<CanBit> candidates({
    required List<CanFrame> before,
    required List<CanFrame> during,
    required List<CanFrame> after,
    required bool blinks,
  }) {
    Map<int, CanFrame> index(List<CanFrame> frames) => {
          for (final frame in frames)
            if (frame.count >= minFrames) frame.id: frame,
        };
    final first = index(before), middle = index(during), last = index(after);
    final found = <(CanBit, int, bool)>[];
    for (final MapEntry(key: id, value: off) in first.entries) {
      final on = middle[id], back = last[id];
      if (on == null || back == null) continue;
      final length = off.all.length;
      if (on.all.length != length || back.all.length != length) continue;
      for (var byte = 0; byte < length; byte++) {
        final flips = <CanBit>[];
        for (var bit = 0; bit < 8; bit++) {
          final probe = CanBit(id, byte, bit);
          final rest = off.steady(probe);
          if (rest == null || back.steady(probe) != rest) continue;
          final active = on.steady(probe);
          if (active == rest || (active == null && !blinks)) continue;
          flips.add(CanBit(id, byte, bit, onHigh: !rest));
        }
        if (flips.length > maxFlipsPerByte) continue;
        for (final bit in flips) {
          found.add((bit, flips.length, byte == length - 1));
        }
      }
    }
    found.sort((a, b) {
      final flips = a.$2.compareTo(b.$2);
      if (flips != 0) return flips;
      // البايت الأخير غالباً مجموع تحقق يتغير مع أي بت آخر.
      if (a.$3 != b.$3) return a.$3 ? 1 : -1;
      final id = a.$1.id.compareTo(b.$1.id);
      if (id != 0) return id;
      final byte = a.$1.byte.compareTo(b.$1.byte);
      return byte != 0 ? byte : a.$1.bit.compareTo(b.$1.bit);
    });
    return [for (final item in found.take(maxCandidates)) item.$1];
  }

  /// البت المعتمد لكل إشارة: أول مرشح لا يشترك فيه باب آخر. «أي باب مفتوح»
  /// يتغير مع كل الأبواب، فلا يدل على باب بعينه. null = لا يمكن التمييز.
  static Map<BodySignal, CanBit?> resolve(
      Map<BodySignal, List<CanBit>> learned) {
    return {
      for (final MapEntry(key: signal, value: bits) in learned.entries)
        signal: bits
            .where((bit) => !learned.entries.any(
                (other) => other.key != signal && other.value.any(bit.sameBit)))
            .firstOrNull,
    };
  }
}
