// Builds assets/vehicle_catalog/catalog.json from tool/vehicle_catalog/source/*.vdsl.
//
// Usage (from the project root):
//   dart run tool/vehicle_catalog/build_catalog.dart            # validate all + write the asset
//   dart run tool/vehicle_catalog/build_catalog.dart --check F  # validate one or more files only
//
// The format is documented in tool/vehicle_catalog/README.md.
// Pure Dart (dart:io / dart:convert only) so it runs without Flutter.

import 'dart:convert';
import 'dart:io';

const String sourceDir = 'tool/vehicle_catalog/source';
const String logoIndex = 'tool/vehicle_catalog/logo_slugs_v2.8.0.txt';
const String outputPath = 'assets/vehicle_catalog/catalog.json';
const int schemaVersion = 1;

const Set<String> bodyCodes = {
  'sedan', 'hatchback', 'liftback', 'wagon', 'coupe', 'convertible', //
  'roadster', 'suv', 'crossover', 'pickup', 'van', 'minivan', 'truck', 'bus',
};
const Set<String> fuelCodes = {
  'petrol', 'diesel', 'hybrid', 'mhev', 'phev', 'erev', 'ev', 'lpg', //
  'cng', 'fcev', 'flex',
};
const Set<String> transCodes = {'MT', 'AT', 'CVT', 'DCT', 'AMT', 'SINGLE'};
const Set<String> driveCodes = {'FWD', 'RWD', 'AWD', '4WD'};
const Set<String> regionCodes = {
  'ly', 'mena', 'gcc', 'na', 'latam', 'eu', 'uk', 'ru', 'cn', 'jp', 'kr', //
  'in', 'asean', 'au', 'af', 'global',
};

const Map<String, Set<String>> allowedKeys = {
  'make': {
    'country', 'ar', 'logo', 'regions', 'years', 'aliases', 'id', //
    'parent', 'rank',
  },
  'model': {'body', 'years', 'aliases', 'markets'},
  'gen': {'years', 'label', 'body', 'markets', 'trims'},
  'eng': {
    'fuel',
    'code',
    'cyl',
    'kw',
    'hp',
    'trans',
    'drive',
    'turbo',
    'markets',
  },
  'wmi': {'make', 'country', 'note'},
};

final int maxYear = DateTime.now().year + 2;

class Issue {
  Issue(this.file, this.line, this.message, {this.error = true});
  final String file;
  final int line;
  final String message;
  final bool error;
  @override
  String toString() => '${error ? 'ERROR' : 'warn '} $file:$line: $message';
}

class Years {
  Years(this.from, this.to);
  final int from;
  final int? to;
  List<int?> toJson() => [from, to];
  bool contains(Years other, {int slack = 1}) {
    final end = to ?? maxYear;
    final otherEnd = other.to ?? maxYear;
    return other.from >= from - slack && otherEnd <= end + slack;
  }
}

class Engine {
  Engine(this.line);
  final int line;
  late String id;
  double? litres;
  late String fuel;
  String? code;
  int? cyl, kw, hp;
  List<String> trans = [], drive = [], markets = [];
  bool turbo = false;

  Map<String, Object?> toJson() => {
        'id': id,
        if (litres != null) 'l': litres,
        'fuel': fuel,
        if (code != null) 'code': code,
        if (cyl != null) 'cyl': cyl,
        if (kw != null) 'kw': kw,
        if (hp != null) 'hp': hp,
        if (trans.isNotEmpty) 'trans': trans,
        if (drive.isNotEmpty) 'drive': drive,
        if (turbo) 'turbo': true,
        if (markets.isNotEmpty) 'markets': markets,
      };
}

class Generation {
  Generation(this.name, this.line);
  final String name;
  final int line;
  late String id;
  late Years years;
  String? label;
  List<String> body = [], markets = [], trims = [];
  final List<Engine> engines = [];

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (label != null) 'label': label,
        'years': years.toJson(),
        if (body.isNotEmpty) 'body': body,
        if (markets.isNotEmpty) 'markets': markets,
        if (trims.isNotEmpty) 'trims': trims,
        if (engines.isNotEmpty)
          'engines': [for (final e in engines) e.toJson()],
      };
}

class Model {
  Model(this.name, this.line);
  final String name;
  final int line;
  late String id;
  late Years years;
  List<String> body = [], aliases = [], markets = [];
  final List<Engine> engines = [];
  final List<Generation> gens = [];

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (aliases.isNotEmpty) 'aliases': aliases,
        'body': body,
        'years': years.toJson(),
        if (markets.isNotEmpty) 'markets': markets,
        if (engines.isNotEmpty)
          'engines': [for (final e in engines) e.toJson()],
        if (gens.isNotEmpty) 'gens': [for (final g in gens) g.toJson()],
      };
}

class Make {
  Make(this.name, this.file, this.line);
  final String name;
  final String file;
  final int line;
  late String id;
  late String country;
  late String ar;
  String? logo;
  List<String> regions = [], aliases = [];
  Years? years;
  String? parent;
  int? rank;
  final List<Model> models = [];

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'nameAr': ar,
        'country': country,
        if (logo != null) 'logo': logo,
        'regions': regions,
        if (aliases.isNotEmpty) 'aliases': aliases,
        if (years != null) 'years': years!.toJson(),
        if (parent != null) 'parent': parent,
        if (rank != null) 'rank': rank,
        'models': [for (final m in models) m.toJson()],
      };
}

class Wmi {
  Wmi(this.code, this.makes, this.country, this.note, this.file, this.line);
  final String code;

  /// One id, or several when the WMI is shared by a group's brands
  /// (e.g. FCA `1C4` = Chrysler / Dodge / Jeep).
  final List<String> makes;
  final String? country;
  final String? note;
  final String file;
  final int line;
  Map<String, Object?> toJson() => {
        'code': code,
        'makes': makes,
        if (country != null) 'country': country,
        if (note != null) 'note': note,
      };
}

/// Same normalisation idea as the app's search key: case/diacritics/punctuation
/// insensitive, Arabic letters kept.
String key(String value) {
  const folds = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', //
    'č': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ě': 'e', 'í': 'i',
    'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o',
    'ö': 'o', 'õ': 'o', 'ø': 'o', 'ř': 'r', 'š': 's', 'ú': 'u', 'ù': 'u',
    'û': 'u', 'ü': 'u', 'ý': 'y', 'ž': 'z', 'أ': 'ا', 'إ': 'ا', 'آ': 'ا',
    'ة': 'ه', 'ى': 'ي', 'ؤ': 'و', 'ئ': 'ي',
  };
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(folds[char] ?? char);
  }
  return buffer
      .toString()
      .replaceAll('&', 'and')
      .replaceAll(RegExp(r'[ً-ْـ]'), '')
      .replaceAll(RegExp(r'[^a-z0-9ء-ي]+'), '');
}

/// Latin letters with diacritics → ASCII (shared by [key] and [slug]).
const Map<String, String> latinFolds = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', //
  'č': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ě': 'e', 'í': 'i',
  'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o',
  'ö': 'o', 'õ': 'o', 'ø': 'o', 'ř': 'r', 'š': 's', 'ú': 'u', 'ù': 'u',
  'û': 'u', 'ü': 'u', 'ý': 'y', 'ž': 'z',
};

String slug(String value) {
  final folded = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final c = String.fromCharCode(rune);
    folded.write(latinFolds[c] ?? c);
  }
  return folded
      .toString()
      .replaceAll('&', ' and ')
      .replaceAll('+', ' plus ')
      .replaceAll(RegExp(r'[^a-z0-9.]+'), '-')
      .replaceAll('.', '_')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

class Parser {
  Parser(this.logos);
  final Set<String> logos;
  final List<Issue> issues = [];
  final List<Make> makes = [];
  final List<Wmi> wmis = [];

  void error(String file, int line, String message) =>
      issues.add(Issue(file, line, message));
  void warn(String file, int line, String message) =>
      issues.add(Issue(file, line, message, error: false));

  Years? parseYears(String? raw, String file, int line,
      {bool required = true}) {
    if (raw == null || raw.isEmpty) {
      if (required) error(file, line, 'missing years=');
      return null;
    }
    final match = RegExp(r'^(\d{4})(?:(-)(\d{4})?)?$').firstMatch(raw);
    if (match == null) {
      error(file, line, 'bad years "$raw" (use 2013-2019, 2013- or 2013)');
      return null;
    }
    final from = int.parse(match.group(1)!);
    final to = match.group(2) == null
        ? from
        : (match.group(3) == null ? null : int.parse(match.group(3)!));
    if (from < 1886 || from > maxYear) {
      error(file, line, 'year $from out of range');
    }
    if (to != null && (to < from || to > maxYear)) {
      error(file, line, 'bad year range $raw');
    }
    return Years(from, to);
  }

  List<String> list(String? raw) => raw == null || raw.trim().isEmpty
      ? <String>[]
      : raw.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList();

  List<String> codes(
      String? raw, Set<String> allowed, String what, String file, int line,
      {bool upper = false}) {
    final values = <String>[];
    for (var v in list(raw)) {
      v = upper ? v.toUpperCase() : v.toLowerCase();
      if (!allowed.contains(v)) {
        error(file, line, 'unknown $what code "$v"');
      } else if (!values.contains(v)) {
        values.add(v);
      }
    }
    return values;
  }

  int? integer(String? raw, String what, String file, int line,
      {int min = 0, int max = 100000}) {
    if (raw == null) return null;
    final value = int.tryParse(raw);
    if (value == null || value < min || value > max) {
      error(file, line, 'bad $what "$raw"');
      return null;
    }
    return value;
  }

  void parseFile(File source) {
    final file = source.path;
    Make? make;
    Model? model;
    Generation? gen;
    final lines = source.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final lineNo = i + 1;
      final text = lines[i].trim();
      if (text.isEmpty || text.startsWith('#')) continue;
      final parts = text.split('|').map((p) => p.trim()).toList();
      final head = parts.first;
      final space = head.indexOf(' ');
      final keyword = space < 0 ? head : head.substring(0, space);
      final name = space < 0 ? '' : head.substring(space + 1).trim();
      if (!allowedKeys.containsKey(keyword)) {
        error(file, lineNo, 'unknown record "$keyword"');
        continue;
      }
      if (name.isEmpty) {
        error(file, lineNo, '$keyword without a name');
        continue;
      }
      final fields = <String, String>{};
      for (final part in parts.skip(1)) {
        if (part.isEmpty) continue;
        final eq = part.indexOf('=');
        if (eq <= 0) {
          error(file, lineNo, 'field "$part" is not key=value');
          continue;
        }
        final k = part.substring(0, eq).trim();
        final v = part.substring(eq + 1).trim();
        if (!allowedKeys[keyword]!.contains(k)) {
          error(file, lineNo, 'unknown key "$k" for $keyword');
          continue;
        }
        if (fields.containsKey(k)) error(file, lineNo, 'duplicate key "$k"');
        fields[k] = v;
      }

      switch (keyword) {
        case 'make':
          make = Make(name, file, lineNo);
          model = null;
          gen = null;
          makes.add(make);
          make.id = fields['id'] ?? slug(name);
          final country = fields['country'];
          if (country == null || !RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
            error(file, lineNo, 'make needs country=XX (ISO alpha-2)');
          }
          make.country = country ?? 'ZZ';
          final ar = fields['ar'];
          if (ar == null || !RegExp(r'[ء-ي]').hasMatch(ar)) {
            error(file, lineNo, 'make needs ar=<Arabic name>');
          }
          make.ar = ar ?? name;
          final logo = fields['logo'];
          if (logo == null) {
            error(file, lineNo, 'make needs logo=<slug|none>');
          } else if (logo != 'none') {
            if (!logos.contains(logo)) {
              error(file, lineNo, 'logo "$logo" is not in $logoIndex');
            }
            make.logo = logo;
          }
          make.regions =
              codes(fields['regions'], regionCodes, 'region', file, lineNo);
          if (make.regions.isEmpty) error(file, lineNo, 'make needs regions=');
          make.aliases = list(fields['aliases']);
          make.years =
              parseYears(fields['years'], file, lineNo, required: false);
          make.parent = fields['parent'];
          make.rank =
              integer(fields['rank'], 'rank', file, lineNo, min: 1, max: 999);
          break;
        case 'model':
          if (make == null) {
            error(file, lineNo, 'model before any make');
            continue;
          }
          model = Model(name, lineNo);
          gen = null;
          make.models.add(model);
          model.body = codes(fields['body'], bodyCodes, 'body', file, lineNo);
          if (model.body.isEmpty) error(file, lineNo, 'model needs body=');
          model.years =
              parseYears(fields['years'], file, lineNo) ?? Years(1900, null);
          model.aliases = list(fields['aliases']);
          model.markets =
              codes(fields['markets'], regionCodes, 'market', file, lineNo);
          if (make.years != null && !make.years!.contains(model.years)) {
            warn(file, lineNo,
                '${make.name} ${model.name} years outside the brand years');
          }
          break;
        case 'gen':
          if (model == null) {
            error(file, lineNo, 'gen before any model');
            continue;
          }
          gen = Generation(name, lineNo);
          model.gens.add(gen);
          gen.years =
              parseYears(fields['years'], file, lineNo) ?? Years(1900, null);
          gen.label = fields['label'];
          gen.body = codes(fields['body'], bodyCodes, 'body', file, lineNo);
          gen.markets =
              codes(fields['markets'], regionCodes, 'market', file, lineNo);
          gen.trims = list(fields['trims']);
          if (!model.years.contains(gen.years)) {
            warn(file, lineNo,
                '${model.name} $name years outside the model years');
          }
          break;
        case 'eng':
          if (model == null) {
            error(file, lineNo, 'eng before any model');
            continue;
          }
          final engine = Engine(lineNo);
          if (name.toLowerCase() != 'ev') {
            final litres = double.tryParse(name);
            if (litres == null || litres < 0.5 || litres > 16) {
              error(file, lineNo, 'bad displacement "$name"');
            } else {
              engine.litres = (litres * 10).round() / 10;
            }
          }
          final fuel = fields['fuel']?.toLowerCase();
          if (fuel == null || !fuelCodes.contains(fuel)) {
            error(file, lineNo, 'eng needs a valid fuel=');
          }
          engine.fuel = fuel ?? 'petrol';
          if (engine.litres == null && fuel != 'ev' && fuel != 'fcev') {
            error(file, lineNo, 'only fuel=ev/fcev may omit displacement');
          }
          if (engine.litres != null && fuel == 'ev') {
            error(file, lineNo, 'fuel=ev must use "eng ev"');
          }
          engine.code = fields['code'];
          engine.cyl =
              integer(fields['cyl'], 'cyl', file, lineNo, min: 1, max: 16);
          engine.kw =
              integer(fields['kw'], 'kw', file, lineNo, min: 10, max: 1500);
          engine.hp =
              integer(fields['hp'], 'hp', file, lineNo, min: 10, max: 2000);
          engine.trans = codes(
              fields['trans'], transCodes, 'trans', file, lineNo,
              upper: true);
          engine.drive = codes(
              fields['drive'], driveCodes, 'drive', file, lineNo,
              upper: true);
          engine.turbo = fields['turbo'] == '1';
          engine.markets =
              codes(fields['markets'], regionCodes, 'market', file, lineNo);
          (gen?.engines ?? model.engines).add(engine);
          break;
        case 'wmi':
          final code = name.toUpperCase();
          if (!RegExp(r'^[A-HJ-NPR-Z0-9]{2,3}$').hasMatch(code)) {
            error(file, lineNo, 'bad WMI "$name"');
          }
          final targets = list(fields['make']);
          if (targets.isEmpty) error(file, lineNo, 'wmi needs make=');
          final country = fields['country'];
          if (country != null && !RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
            error(file, lineNo, 'bad country "$country"');
          }
          wmis.add(Wmi(code, targets, country, fields['note'], file, lineNo));
          break;
      }
    }
  }

  /// Cross-record checks and id assignment.
  void finish({bool requireWmiTargets = true}) {
    final makeIds = <String, Make>{};
    final makeKeys = <String, Make>{};
    for (final make in makes) {
      final previous = makeIds[make.id];
      if (previous != null) {
        error(make.file, make.line,
            'duplicate make id "${make.id}" (first at ${previous.file}:${previous.line})');
      }
      makeIds[make.id] = make;
      for (final term in [make.name, ...make.aliases]) {
        final k = key(term);
        if (k.isEmpty) continue;
        final other = makeKeys[k];
        if (other != null && other != make) {
          error(make.file, make.line,
              '"$term" collides with make ${other.name} (${other.file}:${other.line})');
        }
        makeKeys[k] = make;
      }

      final modelKeys = <String, Model>{};
      final modelIds = <String>{};
      for (final model in make.models) {
        var id = '${make.id}/${slug(model.name)}';
        if (!modelIds.add(id)) {
          error(make.file, model.line,
              'duplicate model "${model.name}" in ${make.name}');
          id = '$id-${model.line}';
        }
        model.id = id;
        for (final term in [model.name, ...model.aliases]) {
          final k = key(term);
          if (k.isEmpty) continue;
          final other = modelKeys[k];
          if (other != null && other != model) {
            error(make.file, model.line,
                '${make.name}: "$term" collides with model ${other.name} (line ${other.line})');
          }
          modelKeys[k] = model;
        }
        final genIds = <String>{};
        for (final gen in model.gens) {
          var gid = '$id/${slug(gen.name)}';
          if (!genIds.add(gid)) {
            error(make.file, gen.line,
                'duplicate generation "${gen.name}" in ${model.name}');
            gid = '$gid-${gen.line}';
          }
          gen.id = gid;
          assignEngineIds(gid, gen.engines, make.file);
        }
        assignEngineIds(id, model.engines, make.file);
        if (model.gens.isNotEmpty) {
          final sorted = [...model.gens]
            ..sort((a, b) => a.years.from.compareTo(b.years.from));
          for (var i = 1; i < sorted.length; i++) {
            final prevEnd = sorted[i - 1].years.to ?? maxYear;
            final markets = sorted[i].markets.isNotEmpty ||
                sorted[i - 1].markets.isNotEmpty;
            if (!markets && sorted[i].years.from < prevEnd - 1) {
              warn(make.file, sorted[i].line,
                  '${make.name} ${model.name}: ${sorted[i].name} overlaps ${sorted[i - 1].name}');
            }
          }
        }
      }
    }
    for (final make in makes) {
      if (make.parent != null && !makeIds.containsKey(make.parent)) {
        // A single-file --check cannot see parents defined in other files.
        (requireWmiTargets ? error : warn)(
            make.file, make.line, 'unknown parent "${make.parent}"');
      }
    }
    final wmiCodes = <String, Wmi>{};
    for (final wmi in wmis) {
      final previous = wmiCodes[wmi.code];
      if (previous != null) {
        error(wmi.file, wmi.line,
            'duplicate WMI ${wmi.code} (first at line ${previous.line})');
      }
      wmiCodes[wmi.code] = wmi;
      for (final target in wmi.makes) {
        if (requireWmiTargets && !makeIds.containsKey(target)) {
          error(wmi.file, wmi.line, 'WMI ${wmi.code}: unknown make "$target"');
        }
      }
    }
  }

  void assignEngineIds(String base, List<Engine> engines, String file) {
    final ids = <String>{};
    for (final e in engines) {
      final parts = [
        e.litres?.toStringAsFixed(1) ?? 'ev',
        e.fuel,
        if (e.code != null) e.code!,
        if (e.kw != null) '${e.kw}kw' else if (e.hp != null) '${e.hp}hp',
      ];
      var id = '$base/${slug(parts.join(' '))}';
      if (!ids.add(id)) {
        warn(file, e.line, 'duplicate engine entry $id');
        var n = 2;
        while (!ids.add('$id-$n')) {
          n++;
        }
        id = '$id-$n';
      }
      e.id = id;
    }
  }
}

void main(List<String> args) {
  final checkOnly = args.contains('--check');
  final files = args.where((a) => !a.startsWith('--')).toList();
  final logos = File(logoIndex)
      .readAsLinesSync()
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toSet();

  final parser = Parser(logos);
  final sources = files.isNotEmpty
      ? files.map(File.new).toList()
      : (Directory(sourceDir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.vdsl'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path)));
  if (sources.isEmpty) {
    stderr.writeln('no .vdsl sources found');
    exit(1);
  }
  for (final file in sources) {
    if (!file.existsSync()) {
      stderr.writeln('missing file ${file.path}');
      exit(1);
    }
    parser.parseFile(file);
  }
  // Checking a single file cannot resolve WMI targets defined elsewhere.
  parser.finish(requireWmiTargets: !checkOnly || files.isEmpty);

  final errors = parser.issues.where((i) => i.error).toList();
  final warnings = parser.issues.where((i) => !i.error).toList();
  for (final issue in [...errors, ...warnings]) {
    stdout.writeln(issue);
  }

  var models = 0, gens = 0, engines = 0;
  for (final make in parser.makes) {
    models += make.models.length;
    for (final model in make.models) {
      gens += model.gens.length;
      engines += model.engines.length;
      for (final gen in model.gens) {
        engines += gen.engines.length;
      }
    }
  }
  stdout.writeln('makes=${parser.makes.length} models=$models '
      'generations=$gens engines=$engines wmi=${parser.wmis.length} '
      'errors=${errors.length} warnings=${warnings.length}');

  if (errors.isNotEmpty) exit(1);
  if (checkOnly) return;

  final makes = [...parser.makes]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  for (final make in makes) {
    make.models
        .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final model in make.models) {
      model.gens.sort((a, b) => a.years.from.compareTo(b.years.from));
    }
  }
  final now = DateTime.now().toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final output = <String, Object?>{
    'schema': schemaVersion,
    'version': '${now.year}.${two(now.month)}.${two(now.day)}',
    'logoDataset': 'filippofilip95/car-logos-dataset@v2.8.0',
    'stats': {
      'makes': makes.length,
      'models': models,
      'generations': gens,
      'engines': engines,
      'wmi': parser.wmis.length,
    },
    'manufacturers': [for (final m in makes) m.toJson()],
    'wmi': [
      for (final w in [
        ...parser.wmis
      ]..sort((a, b) => a.code.compareTo(b.code)))
        w.toJson()
    ],
  };
  File(outputPath)
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(output));
  stdout.writeln('wrote $outputPath (${File(outputPath).lengthSync()} bytes)');
}
