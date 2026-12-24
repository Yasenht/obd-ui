/// كاتب GLB (glTF 2.0) صغير: يجمع الأسطح في عقد ومواد ويكتب ملفاً واحداً.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drive_scope/widgets/vehicle_3d/vehicle_shape.dart';

typedef V3 = ShapeVector;

V3 add(V3 a, V3 b) => (a.$1 + b.$1, a.$2 + b.$2, a.$3 + b.$3);
V3 sub(V3 a, V3 b) => (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
V3 scale(V3 a, double s) => (a.$1 * s, a.$2 * s, a.$3 * s);
V3 cross(V3 a, V3 b) => (
      a.$2 * b.$3 - a.$3 * b.$2,
      a.$3 * b.$1 - a.$1 * b.$3,
      a.$1 * b.$2 - a.$2 * b.$1,
    );
double dot(V3 a, V3 b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

/// مادة PBR. [name] من قائمة الأسماء في 3D_VEHICLE_ASSET_SPECIFICATIONS.md.
class GlbMaterial {
  const GlbMaterial(
    this.name,
    this.color, {
    this.metallic = 0,
    this.roughness = .5,
    this.alpha = 1,
    this.doubleSided = false,
    this.clearcoat = 0,
    this.emissive,
  });

  final String name;
  final V3 color;
  final double metallic;
  final double roughness;
  final double alpha;
  final bool doubleSided;
  final double clearcoat;
  final V3? emissive;

  Map<String, dynamic> toJson() => {
        'name': name,
        'pbrMetallicRoughness': {
          'baseColorFactor': [color.$1, color.$2, color.$3, alpha],
          'metallicFactor': metallic,
          'roughnessFactor': roughness,
        },
        if (doubleSided) 'doubleSided': true,
        if (alpha < 1) 'alphaMode': 'BLEND',
        if (emissive case final V3 e) 'emissiveFactor': [e.$1, e.$2, e.$3],
        if (clearcoat > 0)
          'extensions': {
            'KHR_materials_clearcoat': {
              'clearcoatFactor': clearcoat,
              'clearcoatRoughnessFactor': .04,
            },
          },
      };
}

class _Primitive {
  final List<double> positions = [];
  final List<double> normals = [];
  final List<int> indices = [];
}

/// مجموعة أسطح بإحداثيات glTF (Y للأعلى، +Z للأمام، +X يسار السيارة).
class GlbMesh {
  final Map<String, _Primitive> _primitives = {};

  bool get isEmpty => _primitives.values.every((p) => p.indices.isEmpty);

  int get triangleCount =>
      _primitives.values.fold(0, (sum, p) => sum + p.indices.length ~/ 3);

  int vertex(String material, V3 position, V3 normal) {
    final p = _primitives.putIfAbsent(material, _Primitive.new);
    final n = unitVector(normal);
    p.positions.addAll([position.$1, position.$2, position.$3]);
    p.normals.addAll([n.$1, n.$2, n.$3]);
    return p.positions.length ~/ 3 - 1;
  }

  /// مثلث يُرتَّب حتى يوافق وجهه اتجاه رؤوسه.
  void triangle(String material, int a, int b, int c) {
    final p = _primitives[material]!;
    V3 at(List<double> list, int i) =>
        (list[i * 3], list[i * 3 + 1], list[i * 3 + 2]);
    final pa = at(p.positions, a);
    final face =
        cross(sub(at(p.positions, b), pa), sub(at(p.positions, c), pa));
    if (dot(face, face) < 1e-14) return;
    final normal =
        add(add(at(p.normals, a), at(p.normals, b)), at(p.normals, c));
    p.indices.addAll(dot(face, normal) < 0 ? [a, c, b] : [a, b, c]);
  }

  /// شبكة مربعات. [cell] يعيد المادة، أو null لترك الخلية مفتوحة.
  void grid(
    int columns,
    int rows,
    (V3, V3) Function(int column, int row) point,
    String? Function(int column, int row) cell,
  ) {
    final ids = <(String, int, int), int>{};
    int id(String material, int c, int r) =>
        ids.putIfAbsent((material, c, r), () {
          final (position, normal) = point(c, r);
          return vertex(material, position, normal);
        });
    for (var c = 0; c < columns; c++) {
      for (var r = 0; r < rows; r++) {
        final material = cell(c, r);
        if (material == null) continue;
        final a = id(material, c, r), b = id(material, c + 1, r);
        final d = id(material, c + 1, r + 1), e = id(material, c, r + 1);
        triangle(material, a, b, d);
        triangle(material, a, d, e);
      }
    }
  }

  void quad(String material, V3 a, V3 b, V3 c, V3 d, V3 outward) {
    var normal = cross(sub(b, a), sub(d, a));
    if (dot(normal, outward) < 0) normal = scale(normal, -1);
    final ids = [
      for (final p in [a, b, c, d]) vertex(material, p, normal)
    ];
    triangle(material, ids[0], ids[1], ids[2]);
    triangle(material, ids[0], ids[2], ids[3]);
  }

  /// صندوق بحواف مدوّرة، مع دوران اختياري [tilt] حول محور X (المقاعد).
  void pad(
    String material,
    V3 center,
    V3 size, {
    double radius = .04,
    double tilt = 0,
    int detail = 2,
  }) {
    final half = scale(size, .5);
    final r =
        math.min(radius, math.min(half.$1, math.min(half.$2, half.$3)) * .98);
    final ct = math.cos(tilt), st = math.sin(tilt);
    V3 turn(V3 v) => (v.$1, v.$2 * ct - v.$3 * st, v.$2 * st + v.$3 * ct);
    // حدود الشبكة عند بداية الاستدارة، فالوجه المستوي لا يأخذ مثلثات زائدة.
    List<double> cuts(double h) => [
          for (var i = 0; i <= detail; i++)
            -h + r * (1 - math.cos(math.pi / 2 * i / detail)),
          for (var i = detail; i >= 0; i--)
            h - r * (1 - math.cos(math.pi / 2 * i / detail)),
        ];
    for (var axis = 0; axis < 3; axis++) {
      final h = [half.$1, half.$2, half.$3];
      final u = cuts(h[(axis + 1) % 3]), v = cuts(h[(axis + 2) % 3]);
      for (final sign in [-1.0, 1.0]) {
        (V3, V3) point(int i, int j) {
          final p = List<double>.filled(3, 0);
          p[axis] = sign * h[axis];
          p[(axis + 1) % 3] = u[i];
          p[(axis + 2) % 3] = v[j];
          final inner = [
            for (var k = 0; k < 3; k++) p[k].clamp(-h[k] + r, h[k] - r),
          ];
          final n =
              unitVector((p[0] - inner[0], p[1] - inner[1], p[2] - inner[2]));
          final on =
              (inner[0] + n.$1 * r, inner[1] + n.$2 * r, inner[2] + n.$3 * r);
          return (add(center, turn(on)), turn(n));
        }

        grid(u.length - 1, v.length - 1, point, (_, __) => material);
      }
    }
  }

  /// سطح دوراني حول محور X (العجلات): [profile] أزواج (x، نصف القطر).
  void lathe(String material, List<ShapePoint> profile, int segments) {
    grid(
      profile.length - 1,
      segments,
      (c, s) {
        final (x, r) = profile[c];
        final before = profile[math.max(0, c - 1)];
        final after = profile[math.min(profile.length - 1, c + 1)];
        final dx = after.$1 - before.$1, dr = after.$2 - before.$2;
        final a = 2 * math.pi * s / segments;
        return (
          (x, r * math.sin(a), r * math.cos(a)),
          (-dr, dx * math.sin(a), dx * math.cos(a)),
        );
      },
      (_, __) => material,
    );
  }

  /// أنبوب على مسار.
  void tube(String material, List<V3> path, double radius,
      {int sides = 8, bool closed = false}) {
    final n = path.length;
    V3 tangent(int i) => closed
        ? unitVector(sub(path[(i + 1) % n], path[(i - 1 + n) % n]))
        : unitVector(
            sub(path[math.min(n - 1, i + 1)], path[math.max(0, i - 1)]));
    grid(
      closed ? n : n - 1,
      sides,
      (c, s) {
        final i = c % n;
        final t = tangent(i);
        final ref = t.$2.abs() > .9 ? (1.0, 0.0, 0.0) : (0.0, 1.0, 0.0);
        final u = unitVector(cross(t, ref)), v = cross(u, t);
        final a = 2 * math.pi * s / sides;
        final normal = add(scale(u, math.cos(a)), scale(v, math.sin(a)));
        return (add(path[i], scale(normal, radius)), normal);
      },
      (_, __) => material,
    );
  }
}

class GlbNode {
  GlbNode(
    this.name, {
    this.mesh,
    this.translation,
    this.rotationY,
    this.extras,
    List<GlbNode>? children,
  }) : children = children ?? [];

  final String name;
  GlbMesh? mesh;
  V3? translation;
  double? rotationY;
  Map<String, dynamic>? extras;
  final List<GlbNode> children;
}

/// حركة فتح: دوران العقدة حول [axis] بمقدار [angle] راديان.
class GlbHinge {
  const GlbHinge(this.node, this.axis, this.angle, {this.seconds = .9});

  final GlbNode node;
  final V3 axis;
  final double angle;
  final double seconds;
}

Uint8List writeGlb({
  required GlbNode root,
  required List<GlbMaterial> materials,
  required List<GlbHinge> hinges,
  required String copyright,
}) {
  final bin = BytesBuilder();
  final views = <Map<String, dynamic>>[];
  final accessors = <Map<String, dynamic>>[];
  final meshes = <Map<String, dynamic>>[];
  final meshIndex = <GlbMesh, int>{};
  final nodes = <Map<String, dynamic>>[];
  final nodeIndex = <GlbNode, int>{};
  final used = <String>[];

  int view(Uint8List bytes, {int? stride, int? target}) {
    while (bin.length % 4 != 0) {
      bin.addByte(0);
    }
    views.add({
      'buffer': 0,
      'byteOffset': bin.length,
      'byteLength': bytes.length,
      if (stride != null) 'byteStride': stride,
      if (target != null) 'target': target,
    });
    bin.add(bytes);
    return views.length - 1;
  }

  int accessor(Map<String, dynamic> json) {
    accessors.add(json);
    return accessors.length - 1;
  }

  int writeMesh(GlbMesh mesh, String name) => meshIndex.putIfAbsent(mesh, () {
        final primitives = <Map<String, dynamic>>[];
        for (final MapEntry(key: material, value: p)
            in mesh._primitives.entries) {
          if (p.indices.isEmpty) continue;
          final count = p.positions.length ~/ 3;
          if (count > 65535) throw StateError('$name/$material: $count رأساً');
          var min = [for (var k = 0; k < 3; k++) double.infinity];
          var max = [for (var k = 0; k < 3; k++) -double.infinity];
          final positions = Float32List.fromList(p.positions);
          for (var i = 0; i < positions.length; i++) {
            min[i % 3] = math.min(min[i % 3], positions[i]);
            max[i % 3] = math.max(max[i % 3], positions[i]);
          }
          // اتجاهات 8 بت (KHR_mesh_quantization): ربع الحجم بلا فرق ظاهر.
          final normals = Int8List(count * 4);
          for (var i = 0; i < count; i++) {
            for (var k = 0; k < 3; k++) {
              normals[i * 4 + k] = (p.normals[i * 3 + k] * 127).round();
            }
          }
          if (!used.contains(material)) used.add(material);
          primitives.add({
            'attributes': {
              'POSITION': accessor({
                'bufferView':
                    view(positions.buffer.asUint8List(), target: 34962),
                'componentType': 5126,
                'count': count,
                'type': 'VEC3',
                'min': min,
                'max': max,
              }),
              'NORMAL': accessor({
                'bufferView': view(normals.buffer.asUint8List(),
                    stride: 4, target: 34962),
                'componentType': 5120,
                'normalized': true,
                'count': count,
                'type': 'VEC3',
              }),
            },
            'indices': accessor({
              'bufferView': view(
                  Uint16List.fromList(p.indices).buffer.asUint8List(),
                  target: 34963),
              'componentType': 5123,
              'count': p.indices.length,
              'type': 'SCALAR',
            }),
            'material': used.indexOf(material),
          });
        }
        meshes.add({'name': name, 'primitives': primitives});
        return meshes.length - 1;
      });

  int writeNode(GlbNode node) {
    final index = nodes.length;
    nodes.add({});
    nodeIndex[node] = index;
    final children = [for (final child in node.children) writeNode(child)];
    final mesh = node.mesh;
    nodes[index] = {
      'name': node.name,
      if (node.translation case final V3 t) 'translation': [t.$1, t.$2, t.$3],
      if (node.rotationY case final double a)
        'rotation': [0, math.sin(a / 2), 0, math.cos(a / 2)],
      if (mesh != null && !mesh.isEmpty) 'mesh': writeMesh(mesh, node.name),
      if (children.isNotEmpty) 'children': children,
      if (node.extras != null) 'extras': node.extras,
    };
    return index;
  }

  writeNode(root);

  final animations = [
    for (final hinge in hinges)
      () {
        const steps = 12;
        final times = Float32List.fromList(
            [for (var i = 0; i <= steps; i++) hinge.seconds * i / steps]);
        final rotations = Float32List.fromList([
          for (var i = 0; i <= steps; i++)
            ...() {
              // تسارع ثم تباطؤ، كمفصل حقيقي.
              final t = i / steps;
              final a = hinge.angle * t * t * (3 - 2 * t) / 2;
              return [
                hinge.axis.$1 * math.sin(a),
                hinge.axis.$2 * math.sin(a),
                hinge.axis.$3 * math.sin(a),
                math.cos(a),
              ];
            }(),
        ]);
        return {
          'name': '${hinge.node.name}_open',
          'samplers': [
            {
              'input': accessor({
                'bufferView': view(times.buffer.asUint8List()),
                'componentType': 5126,
                'count': steps + 1,
                'type': 'SCALAR',
                'min': [0],
                'max': [hinge.seconds],
              }),
              'output': accessor({
                'bufferView': view(rotations.buffer.asUint8List()),
                'componentType': 5126,
                'count': steps + 1,
                'type': 'VEC4',
              }),
              'interpolation': 'LINEAR',
            },
          ],
          'channels': [
            {
              'sampler': 0,
              'target': {'node': nodeIndex[hinge.node], 'path': 'rotation'},
            },
          ],
        };
      }(),
  ];

  while (bin.length % 4 != 0) {
    bin.addByte(0);
  }
  final binary = bin.toBytes();
  final table = {for (final m in materials) m.name: m};
  final json = {
    'asset': {
      'version': '2.0',
      'generator': 'DriveScope tool/virtual_garage/build_models.dart',
      'copyright': copyright,
    },
    'extensionsUsed': ['KHR_mesh_quantization', 'KHR_materials_clearcoat'],
    'extensionsRequired': ['KHR_mesh_quantization'],
    'scene': 0,
    'scenes': [
      {
        'nodes': [0],
      },
    ],
    'nodes': nodes,
    'meshes': meshes,
    'materials': [for (final name in used) table[name]!.toJson()],
    if (animations.isNotEmpty) 'animations': animations,
    'accessors': accessors,
    'bufferViews': views,
    'buffers': [
      {'byteLength': binary.length},
    ],
  };
  // أرقام قصيرة: ميليمتر واحد دقة كافية في JSON.
  Object? short(Object? value) => switch (value) {
        final double v => double.parse(v.toStringAsFixed(5)),
        final List<dynamic> v => [for (final item in v) short(item)],
        final Map<dynamic, dynamic> v => {
            for (final MapEntry(:key, :value) in v.entries)
              key as String: short(value),
          },
        _ => value,
      };
  // حدود المواضع تبقى بدقتها الكاملة (المدقّق يقارنها بالبيانات).
  final exact = [for (final a in accessors) (a['min'], a['max'])];
  final compact = short(json)! as Map<String, dynamic>;
  for (var i = 0; i < exact.length; i++) {
    if (exact[i].$1 != null) {
      (compact['accessors'] as List)[i]['min'] = exact[i].$1;
      (compact['accessors'] as List)[i]['max'] = exact[i].$2;
    }
  }
  final text = BytesBuilder()..add(utf8.encode(jsonEncode(compact)));
  while (text.length % 4 != 0) {
    text.addByte(0x20);
  }
  final jsonBytes = text.toBytes();
  final header = ByteData(12)
    ..setUint32(0, 0x46546C67, Endian.little)
    ..setUint32(4, 2, Endian.little)
    ..setUint32(
        8, 12 + 8 + jsonBytes.length + 8 + binary.length, Endian.little);
  Uint8List chunk(int length, int type) => (ByteData(8)
        ..setUint32(0, length, Endian.little)
        ..setUint32(4, type, Endian.little))
      .buffer
      .asUint8List();
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(chunk(jsonBytes.length, 0x4E4F534A))
        ..add(jsonBytes)
        ..add(chunk(binary.length, 0x004E4942))
        ..add(binary))
      .toBytes();
}
