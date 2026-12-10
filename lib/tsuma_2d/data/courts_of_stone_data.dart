import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';

typedef CosMountainSpec = ({
  double fx,
  double fy,
  double heightM,
  double radXM,
  double radZM,
  double falloff,
  bool snowy,
});

typedef CosSettlement = ({
  String id,
  String name,
  String kind,
  double fx,
  double fy,
  bool isWaterLandmark,
  bool isPrimary,
});

typedef CosCalligraphyLabel = ({
  String text,
  double fx,
  double fy,
  bool isSea,
  double tiltRad,
});

typedef CosRoadWorld = ({
  bool paved,
  double minX,
  double maxX,
  double minZ,
  double maxZ,
  List<(double, double, double)> pts,
});

/// Loaded 576x748 bilinear signed-distance field & biome flags extracted 1:1
/// from `courts_of_stone_p69.png`.
class CourtsOfStoneSdf {
  new _(this.width, this.height, this._distMeters, this._flags);

  factory decodeBytes(Uint8List gzipped) {
    final raw = Uint8List.fromList(gzip.decode(gzipped));
    final bd = ByteData.sublistView(raw);
    final w = bd.getUint16(0, Endian.little);
    final h = bd.getUint16(2, Endian.little);
    final count = w * h;
    final dists = Float32List(count);
    var offset = 4;
    for (var i = 0; i < count; i++) {
      dists[i] = bd.getInt16(offset, Endian.little) * 0.1;
      offset += 2;
    }
    final flags = Uint8List.sublistView(raw, offset, offset + count);
    return CourtsOfStoneSdf._(w, h, dists, flags);
  }

  final int width;
  final int height;
  final Float32List _distMeters;
  final Uint8List _flags;

  static const String assetPath =
      'assets/tsuma_2d/region/courts_of_stone_sdf.bin.gz';
  static CourtsOfStoneSdf? _instance;
  static Future<CourtsOfStoneSdf?>? _pending;

  static CourtsOfStoneSdf? get maybeInstance => _instance;

  static Future<CourtsOfStoneSdf?> ensureInitialized() {
    if (_instance != null) return Future.value(_instance);
    return _pending ??= _loadAsync();
  }

  static Future<CourtsOfStoneSdf?> _loadAsync() async {
    try {
      final data = await rootBundle.load(assetPath);
      return _instance = CourtsOfStoneSdf.decodeBytes(
        data.buffer.asUint8List(),
      );
    } on Object {
      return ensureSyncLoadedForTest();
    }
  }

  static CourtsOfStoneSdf? ensureSyncLoadedForTest() {
    if (_instance != null) return _instance;
    try {
      final f = File(assetPath);
      if (!f.existsSync()) return null;
      return _instance = CourtsOfStoneSdf.decodeBytes(f.readAsBytesSync());
    } on Object {
      return null;
    }
  }

  double cellAt(int ix, int iy) => _distMeters[iy * width + ix];

  double sampleWaterDist(double wx, double wz) {
    final fx = CourtsOfStoneData.worldXToFx(wx);
    final fy = CourtsOfStoneData.worldZToFy(wz);
    if (fx < 0.0 && fy < 0.85) return 1500;
    if (fx > 1.0 || fy > 1.0) return -1800;
    if (fy < 0.0) return fx < 0.62 ? 1200 : -1500;

    final gx = (fx * (width - 1)).clamp(0.0, width - 1.0001);
    final gy = (fy * (height - 1)).clamp(0.0, height - 1.0001);
    final x0 = gx.floor();
    final y0 = gy.floor();
    final x1 = math.min(width - 1, x0 + 1);
    final y1 = math.min(height - 1, y0 + 1);
    final tx = gx - x0;
    final ty = gy - y0;

    final d00 = _distMeters[y0 * width + x0];
    final d10 = _distMeters[y0 * width + x1];
    final d01 = _distMeters[y1 * width + x0];
    final d11 = _distMeters[y1 * width + x1];
    final d0 = d00 + (d10 - d00) * tx;
    final d1 = d01 + (d11 - d01) * tx;
    return d0 + (d1 - d0) * ty;
  }

  /// Returns `0=sea`, `1=inlandWater`, `2=plain`, `3=forest`, `4=marsh`.
  int sampleFlag(double wx, double wz) {
    final fx = CourtsOfStoneData.worldXToFx(wx);
    final fy = CourtsOfStoneData.worldZToFy(wz);
    if (fx < 0.0 && fy < 0.85) return 2;
    if (fx > 1.0 || fy > 1.0) return 0;
    if (fy < 0.0) return fx < 0.62 ? 2 : 0;

    final ix = (fx * (width - 1)).round().clamp(0, width - 1);
    final iy = (fy * (height - 1)).round().clamp(0, height - 1);
    return _flags[iy * width + ix];
  }

  bool isOcean(double wx, double wz) => sampleFlag(wx, wz) == 0;
}

/// Canonical 1:1 Northern & Southern Crane Lands + Islands of the Mantis from
/// `Courts of Stone` p. 69, anchored cleanly around properly rotated Tsuma.
abstract final class CourtsOfStoneData {
  static const int srcPxW = 1843;
  static const int srcPxH = 2393;
  static const double cosMetersPerPx = 15;
  static const double cosSpanX = srcPxW * cosMetersPerPx; // 27645.0
  static const double cosSpanZ = srcPxH * cosMetersPerPx; // 35895.0

  static const double tsumaFx = 0.538;
  static const double tsumaFy = 0.138;

  static const double cosMinX = -tsumaFx * cosSpanX; // -14873.01
  static const double cosMaxX = (1.0 - tsumaFx) * cosSpanX; // 12771.99
  static const double cosMinZ = (tsumaFy - 1.0) * cosSpanZ; // -30941.49
  static const double cosMaxZ = tsumaFy * cosSpanZ; // 4953.51

  /// Tsuma local-to-world CCW yaw (+140 deg): Tsuma river docks face N 40 deg E
  /// onto the Tangu River while mountains sit S 40 deg W toward Shizuka Toshi.
  static const double tsumaWorldYaw = 140.0 * math.pi / 180.0;
  static final double _cosA = math.cos(tsumaWorldYaw);
  static final double _sinA = math.sin(tsumaWorldYaw);

  static double fxToWorldX(double fx) => (fx - tsumaFx) * cosSpanX;

  static double fyToWorldZ(double fy) => (tsumaFy - fy) * cosSpanZ;

  static double worldXToFx(double wx) => wx / cosSpanX + tsumaFx;

  static double worldZToFy(double wz) => tsumaFy - wz / cosSpanZ;

  static ({double x, double z}) fxFyToWorld(double fx, double fy) =>
      (x: fxToWorldX(fx), z: fyToWorldZ(fy));

  static ({double x, double z}) tsumaLocalToWorld(double tx, double tz) =>
      (x: tx * _cosA - tz * _sinA, z: tx * _sinA + tz * _cosA);

  static ({double x, double z}) worldToTsumaLocal(double wx, double wz) =>
      (x: wx * _cosA + wz * _sinA, z: -wx * _sinA + wz * _cosA);

  static ({double x, double z}) tsumaUvToWorld(double u, double v) =>
      tsumaLocalToWorld(TsumaMapData.mapUToX(u), TsumaMapData.mapVToZ(v));

  static double sampleRegionalWaterInTsumaLocal(double tx, double tz) {
    final sdf = CourtsOfStoneSdf.maybeInstance;
    if (sdf == null) return 500;
    final w = tsumaLocalToWorld(tx, tz);
    return sdf.sampleWaterDist(w.x, w.z);
  }

  /// Placeholder 1:1 settlements, citadels, shrines & major water landmarks
  /// across the full `Courts of Stone` map (`p. 69`).
  static const List<CosSettlement> cosSettlements = [
    (
      id: 'set_loyalty_castle',
      name: 'YŌJIN NO SHIRO\nLOYALTY CASTLE',
      kind: 'castle',
      fx: 0.518,
      fy: 0.030,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_kyuden_shika',
      name: 'KYŪDEN SHIKA',
      kind: 'castle',
      fx: 0.440,
      fy: 0.055,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_otosan_uchi',
      name: 'OTOSAN UCHI',
      kind: 'imperial',
      fx: 0.562,
      fy: 0.088,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_kyuden_kakita',
      name: 'KYŪDEN KAKITA',
      kind: 'castle',
      fx: 0.504,
      fy: 0.118,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_son_of_crane',
      name: 'SON OF THE CRANE',
      kind: 'castle',
      fx: 0.434,
      fy: 0.136,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_tsuma',
      name: 'TSUMA',
      kind: 'heroTown',
      fx: tsumaFx,
      fy: tsumaFy,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_shizuka_toshi',
      name: 'SHIZUKA TOSHI',
      kind: 'city',
      fx: 0.464,
      fy: 0.150,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_kyuden_doji',
      name: 'KYŪDEN DOJI\nESTEEMED PALACES OF THE CRANE',
      kind: 'palace',
      fx: 0.530,
      fy: 0.184,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_daughter_village',
      name: 'DAUGHTER VILLAGE',
      kind: 'village',
      fx: 0.558,
      fy: 0.244,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_castle_of_wasp',
      name: 'CASTLE OF THE WASP',
      kind: 'castle',
      fx: 0.415,
      fy: 0.268,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_benten_seido',
      name: 'BENTEN SEIDŌ',
      kind: 'shrine',
      fx: 0.480,
      fy: 0.280,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_tangled_path',
      name: 'TANGLED PATH VILLAGE',
      kind: 'village',
      fx: 0.142,
      fy: 0.390,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_stone_children',
      name: 'CAVE OF THE STONE CHILDREN',
      kind: 'shrine',
      fx: 0.508,
      fy: 0.388,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_kaori_tea_farm',
      name: 'KAORI TEA FARM',
      kind: 'village',
      fx: 0.142,
      fy: 0.434,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_wall_above_ocean',
      name: 'WALL ABOVE THE OCEAN VILLAGE',
      kind: 'village',
      fx: 0.482,
      fy: 0.478,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_summerlands',
      name: 'THE SUMMERLANDS',
      kind: 'village',
      fx: 0.184,
      fy: 0.546,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_castle_of_fox',
      name: 'CASTLE OF THE FOX',
      kind: 'castle',
      fx: 0.130,
      fy: 0.564,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_port_never_sleeps',
      name: 'THE PORT THAT NEVER SLEEPS',
      kind: 'port',
      fx: 0.248,
      fy: 0.652,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_heavens_wisdom',
      name: "HEAVEN'S WISDOM TEMPLE",
      kind: 'shrine',
      fx: 0.184,
      fy: 0.703,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'set_black_crane_estates',
      name: 'BLACK CRANE ESTATES',
      kind: 'estate',
      fx: 0.068,
      fy: 0.720,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_palace_of_mantis',
      name: 'PALACE OF THE MANTIS',
      kind: 'palace',
      fx: 0.628,
      fy: 0.718,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_city_of_lightning',
      name: 'CITY OF LIGHTNING',
      kind: 'city',
      fx: 0.482,
      fy: 0.798,
      isWaterLandmark: false,
      isPrimary: true,
    ),
    (
      id: 'set_temple_morning_sun',
      name: 'TEMPLE OF THE MORNING SUN',
      kind: 'shrine',
      fx: 0.184,
      fy: 0.818,
      isWaterLandmark: false,
      isPrimary: false,
    ),
    (
      id: 'water_lake_of_sorrows',
      name: 'LAKE OF\nSORROWS',
      kind: 'lake',
      fx: 0.394,
      fy: 0.174,
      isWaterLandmark: true,
      isPrimary: true,
    ),
    (
      id: 'water_blind_monk',
      name: 'RIVER OF THE\nBLIND MONK',
      kind: 'river',
      fx: 0.490,
      fy: 0.225,
      isWaterLandmark: true,
      isPrimary: true,
    ),
    (
      id: 'water_sea_spider_whirlpool',
      name: 'WHIRLPOOL OF THE\nGREAT SEA SPIDER',
      kind: 'whirlpool',
      fx: 0.398,
      fy: 0.670,
      isWaterLandmark: true,
      isPrimary: true,
    ),
  ];

  static const List<CosCalligraphyLabel> cosCalligraphyLabels = [
    (text: 'Aokami Forest', fx: 0.460, fy: 0.045, isSea: false, tiltRad: 0.15),
    (text: 'Kakita', fx: 0.595, fy: 0.132, isSea: false, tiltRad: 0.65),
    (
      text: 'Northern\nCrane\nLands',
      fx: 0.680,
      fy: 0.195,
      isSea: true,
      tiltRad: 0.05,
    ),
    (text: 'Uebe Marshes', fx: 0.190, fy: 0.355, isSea: false, tiltRad: 0.25),
    (text: 'Doji', fx: 0.415, fy: 0.382, isSea: false, tiltRad: -0.15),
    (text: 'Daidoji', fx: 0.285, fy: 0.585, isSea: false, tiltRad: 0.22),
    (
      text: 'Southern Crane Lands',
      fx: 0.440,
      fy: 0.640,
      isSea: true,
      tiltRad: -0.35,
    ),
    (text: 'Asahina', fx: 0.095, fy: 0.785, isSea: false, tiltRad: -0.18),
    (text: 'Mantis Lands', fx: 0.560, fy: 0.695, isSea: true, tiltRad: -0.25),
    (
      text: 'Islands of Silk and Spice',
      fx: 0.580,
      fy: 0.855,
      isSea: true,
      tiltRad: -0.12,
    ),
    (text: 'Tangu River', fx: 0.478, fy: 0.092, isSea: true, tiltRad: 0.22),
    (text: 'Sea of Amaterasu', fx: 0.720, fy: 0.480, isSea: true, tiltRad: 0.0),
  ];

  /// 1:1 Karst mountain chains faithfully positioned on dry ridge zones across
  /// Northern Crane, Daidoji coastal range, Uebe western hills & Mantis Isle.
  static const List<CosMountainSpec> cosMountains = [
    // Northern & Lake of Sorrows west ridge
    (
      fx: 0.345,
      fy: 0.088,
      heightM: 220,
      radXM: 260,
      radZM: 200,
      falloff: 1.35,
      snowy: true,
    ),
    (
      fx: 0.318,
      fy: 0.145,
      heightM: 240,
      radXM: 280,
      radZM: 210,
      falloff: 1.38,
      snowy: true,
    ),
    (
      fx: 0.352,
      fy: 0.148,
      heightM: 210,
      radXM: 240,
      radZM: 190,
      falloff: 1.35,
      snowy: true,
    ),
    (
      fx: 0.488,
      fy: 0.164,
      heightM: 145,
      radXM: 170,
      radZM: 135,
      falloff: 1.40,
      snowy: false,
    ),
    // Blind Monk / Castle of the Wasp / Benten Seido ridge
    (
      fx: 0.452,
      fy: 0.224,
      heightM: 165,
      radXM: 205,
      radZM: 160,
      falloff: 1.34,
      snowy: false,
    ),
    (
      fx: 0.462,
      fy: 0.250,
      heightM: 190,
      radXM: 220,
      radZM: 170,
      falloff: 1.36,
      snowy: false,
    ),
    (
      fx: 0.472,
      fy: 0.242,
      heightM: 175,
      radXM: 205,
      radZM: 160,
      falloff: 1.35,
      snowy: false,
    ),
    (
      fx: 0.448,
      fy: 0.318,
      heightM: 195,
      radXM: 230,
      radZM: 175,
      falloff: 1.34,
      snowy: false,
    ),
    (
      fx: 0.484,
      fy: 0.320,
      heightM: 180,
      radXM: 215,
      radZM: 165,
      falloff: 1.32,
      snowy: false,
    ),
    (
      fx: 0.514,
      fy: 0.324,
      heightM: 155,
      radXM: 190,
      radZM: 150,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.492,
      fy: 0.338,
      heightM: 160,
      radXM: 195,
      radZM: 155,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.365,
      fy: 0.275,
      heightM: 165,
      radXM: 205,
      radZM: 160,
      falloff: 1.28,
      snowy: false,
    ),
    (
      fx: 0.335,
      fy: 0.262,
      heightM: 175,
      radXM: 215,
      radZM: 165,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.378,
      fy: 0.320,
      heightM: 160,
      radXM: 195,
      radZM: 155,
      falloff: 1.28,
      snowy: false,
    ),
    // Northern Uebe foothills & Doji highland escarpment
    (
      fx: 0.265,
      fy: 0.245,
      heightM: 160,
      radXM: 210,
      radZM: 160,
      falloff: 1.26,
      snowy: false,
    ),
    (
      fx: 0.210,
      fy: 0.270,
      heightM: 155,
      radXM: 205,
      radZM: 155,
      falloff: 1.25,
      snowy: false,
    ),
    (
      fx: 0.155,
      fy: 0.295,
      heightM: 145,
      radXM: 195,
      radZM: 150,
      falloff: 1.24,
      snowy: false,
    ),
    (
      fx: 0.240,
      fy: 0.345,
      heightM: 170,
      radXM: 215,
      radZM: 165,
      falloff: 1.28,
      snowy: false,
    ),
    (
      fx: 0.285,
      fy: 0.355,
      heightM: 185,
      radXM: 225,
      radZM: 175,
      falloff: 1.32,
      snowy: false,
    ),
    (
      fx: 0.355,
      fy: 0.358,
      heightM: 195,
      radXM: 235,
      radZM: 180,
      falloff: 1.35,
      snowy: false,
    ),
    (
      fx: 0.388,
      fy: 0.366,
      heightM: 180,
      radXM: 215,
      radZM: 165,
      falloff: 1.32,
      snowy: false,
    ),
    (
      fx: 0.422,
      fy: 0.378,
      heightM: 165,
      radXM: 205,
      radZM: 160,
      falloff: 1.30,
      snowy: false,
    ),
    // Central Doji & Great Daidoji Coastal Range
    (
      fx: 0.315,
      fy: 0.455,
      heightM: 185,
      radXM: 225,
      radZM: 175,
      falloff: 1.34,
      snowy: false,
    ),
    (
      fx: 0.295,
      fy: 0.485,
      heightM: 170,
      radXM: 210,
      radZM: 160,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.345,
      fy: 0.516,
      heightM: 255,
      radXM: 270,
      radZM: 205,
      falloff: 1.42,
      snowy: true,
    ),
    (
      fx: 0.382,
      fy: 0.512,
      heightM: 285,
      radXM: 285,
      radZM: 215,
      falloff: 1.45,
      snowy: true,
    ),
    (
      fx: 0.415,
      fy: 0.526,
      heightM: 245,
      radXM: 255,
      radZM: 195,
      falloff: 1.40,
      snowy: true,
    ),
    (
      fx: 0.445,
      fy: 0.542,
      heightM: 215,
      radXM: 230,
      radZM: 180,
      falloff: 1.36,
      snowy: false,
    ),
    (
      fx: 0.365,
      fy: 0.531,
      heightM: 235,
      radXM: 250,
      radZM: 190,
      falloff: 1.38,
      snowy: true,
    ),
    (
      fx: 0.398,
      fy: 0.556,
      heightM: 210,
      radXM: 230,
      radZM: 175,
      falloff: 1.36,
      snowy: false,
    ),
    // Western Border Ridge west of Uebe River
    (
      fx: 0.052,
      fy: 0.375,
      heightM: 165,
      radXM: 205,
      radZM: 160,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.032,
      fy: 0.432,
      heightM: 175,
      radXM: 215,
      radZM: 165,
      falloff: 1.32,
      snowy: false,
    ),
    (
      fx: 0.055,
      fy: 0.495,
      heightM: 160,
      radXM: 200,
      radZM: 155,
      falloff: 1.30,
      snowy: false,
    ),
    // Southern Daidoji headland & Asahina hills
    (
      fx: 0.305,
      fy: 0.600,
      heightM: 175,
      radXM: 210,
      radZM: 160,
      falloff: 1.32,
      snowy: false,
    ),
    (
      fx: 0.328,
      fy: 0.592,
      heightM: 165,
      radXM: 195,
      radZM: 150,
      falloff: 1.30,
      snowy: false,
    ),
    (
      fx: 0.292,
      fy: 0.630,
      heightM: 145,
      radXM: 185,
      radZM: 145,
      falloff: 1.28,
      snowy: false,
    ),
    (
      fx: 0.105,
      fy: 0.785,
      heightM: 145,
      radXM: 190,
      radZM: 145,
      falloff: 1.26,
      snowy: false,
    ),
    (
      fx: 0.078,
      fy: 0.825,
      heightM: 160,
      radXM: 205,
      radZM: 155,
      falloff: 1.28,
      snowy: false,
    ),
    (
      fx: 0.140,
      fy: 0.865,
      heightM: 140,
      radXM: 185,
      radZM: 140,
      falloff: 1.25,
      snowy: false,
    ),
    (
      fx: 0.162,
      fy: 0.892,
      heightM: 130,
      radXM: 175,
      radZM: 135,
      falloff: 1.24,
      snowy: false,
    ),
    // Main Mantis Island interior karst peaks
    (
      fx: 0.652,
      fy: 0.700,
      heightM: 140,
      radXM: 165,
      radZM: 135,
      falloff: 1.34,
      snowy: false,
    ),
    (
      fx: 0.618,
      fy: 0.735,
      heightM: 130,
      radXM: 155,
      radZM: 130,
      falloff: 1.32,
      snowy: false,
    ),
  ];

  /// Pine woodland groves distributed 1:1 across forest regions on p. 69.
  static const List<(double fx, double fy, int count, double radM)>
  cosPineGroves = [
    (0.455, 0.072, 16, 420), // Aokami Forest
    (0.495, 0.055, 14, 420),
    (0.515, 0.088, 12, 360),
    (0.485, 0.132, 14, 340), // Kyuden Kakita / Shizuka woods
    (0.452, 0.160, 14, 340), // Osari Mori
    (0.585, 0.148, 12, 320), // Kakita woods
    (0.478, 0.258, 12, 360), // Benten Seido hills
    (0.320, 0.220, 14, 480),
    (0.375, 0.295, 14, 440),
    (0.465, 0.348, 14, 420), // North Doji pine belt
    (0.245, 0.295, 14, 450),
    (0.195, 0.440, 14, 440), // Uebe Marshes eastern woodland skirt
    (0.235, 0.495, 16, 480),
    (0.185, 0.515, 14, 420), // The Summerlands woods
    (0.335, 0.405, 14, 460), // Doji woodland
    (0.445, 0.452, 14, 440), // Wall Above Ocean northern groves
    (0.270, 0.548, 14, 460), // Daidoji valley woods
    (0.215, 0.680, 14, 440), // Heaven's Wisdom woods
    (0.115, 0.735, 14, 460), // Asahina pines
    (0.165, 0.805, 14, 420),
    (0.640, 0.138, 8, 220), // Kakita Barrier Island pines
    (0.662, 0.172, 8, 220),
    (0.635, 0.728, 12, 340), // Palace of the Mantis Island pines
    (0.492, 0.788, 10, 280), // City of Lightning Island pines
    (0.705, 0.765, 8, 240), // Outer Silk & Spice Isles pines
  ];

  /// Cherry blossom glades matching the pink orchards on p. 69 (especially
  /// central Doji orchard around fx=0.36, fy=0.44 & northern estates).
  static const List<(double fx, double fy, int count, double radM)>
  cosBlossomGroves = [
    (0.362, 0.442, 16, 360), // Central Doji cherry orchard on p. 69
    (0.518, 0.188, 10, 260), // Kyuden Doji gardens
    (0.502, 0.114, 8, 220), // Kyuden Kakita gardens
    (0.464, 0.146, 8, 220), // Shizuka Toshi blossoms
    (0.184, 0.542, 8, 240), // The Summerlands orchard
  ];

  /// Placeholder 2.5D silhouettes marking strongholds & settlements outside
  /// Tsuma.
  static const List<Tsuma2dBuilding> placeholderBuildings = [
    // Otosan Uchi (Imperial Capital)
    Tsuma2dBuilding(
      id: 'cos_otosan_uchi_keep',
      district: 'Otosan Uchi',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.562,
      v: 0.088,
      widthMeters: 95,
      depthMeters: 80,
      yawRadians: 0,
      wallHeightMeters: 42,
      roofHeightMeters: 28,
      tiers: 4,
      roofLitColor: 0xFFC59D44,
      roofShadeColor: 0xFF937126,
    ),
    Tsuma2dBuilding(
      id: 'cos_otosan_uchi_wing_w',
      district: 'Otosan Uchi',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.556,
      v: 0.089,
      widthMeters: 42,
      depthMeters: 42,
      yawRadians: 0,
      wallHeightMeters: 24,
      roofHeightMeters: 15,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_otosan_uchi_wing_e',
      district: 'Otosan Uchi',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.568,
      v: 0.089,
      widthMeters: 42,
      depthMeters: 42,
      yawRadians: 0,
      wallHeightMeters: 24,
      roofHeightMeters: 15,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    // Kyuden Doji (Esteemed Palaces of the Crane) coastal citadel
    Tsuma2dBuilding(
      id: 'cos_kyuden_doji_keep',
      district: 'Kyūden Doji',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.530,
      v: 0.184,
      widthMeters: 96,
      depthMeters: 82,
      yawRadians: 0.04,
      wallHeightMeters: 42,
      roofHeightMeters: 28,
      tiers: 4,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_kyuden_doji_north',
      district: 'Kyūden Doji',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.530,
      v: 0.180,
      widthMeters: 88,
      depthMeters: 34,
      yawRadians: 0.02,
      wallHeightMeters: 20,
      roofHeightMeters: 12,
      tiers: 2,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_kyuden_doji_west_tower',
      district: 'Kyūden Doji',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.522,
      v: 0.184,
      widthMeters: 36,
      depthMeters: 36,
      yawRadians: 0,
      wallHeightMeters: 28,
      roofHeightMeters: 16,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_kyuden_doji_east_tower',
      district: 'Kyūden Doji',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.538,
      v: 0.184,
      widthMeters: 36,
      depthMeters: 36,
      yawRadians: 0,
      wallHeightMeters: 28,
      roofHeightMeters: 16,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    // Kyuden Kakita
    Tsuma2dBuilding(
      id: 'cos_kyuden_kakita',
      district: 'Kyūden Kakita',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.504,
      v: 0.118,
      widthMeters: 74,
      depthMeters: 58,
      yawRadians: 0.1,
      wallHeightMeters: 30,
      roofHeightMeters: 19,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    // Kyuden Shika & Loyalty Castle & Son of the Crane
    Tsuma2dBuilding(
      id: 'cos_loyalty_castle',
      district: 'Yōjin no Shiro',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.518,
      v: 0.030,
      widthMeters: 76,
      depthMeters: 58,
      yawRadians: 0,
      wallHeightMeters: 30,
      roofHeightMeters: 19,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_kyuden_shika',
      district: 'Kyūden Shika',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.440,
      v: 0.055,
      widthMeters: 70,
      depthMeters: 54,
      yawRadians: 0,
      wallHeightMeters: 28,
      roofHeightMeters: 17,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_son_of_crane',
      district: 'Son of the Crane',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.434,
      v: 0.136,
      widthMeters: 70,
      depthMeters: 54,
      yawRadians: 0.05,
      wallHeightMeters: 28,
      roofHeightMeters: 17,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    // Shizuka Toshi & Daughter Village
    Tsuma2dBuilding(
      id: 'cos_shizuka_toshi',
      district: 'Shizuka Toshi',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.464,
      v: 0.150,
      widthMeters: 68,
      depthMeters: 52,
      yawRadians: -0.06,
      wallHeightMeters: 24,
      roofHeightMeters: 15,
      tiers: 2,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_daughter_village',
      district: 'Daughter Village',
      kind: Tsuma2dBuildingKind.house,
      u: 0.558,
      v: 0.244,
      widthMeters: 54,
      depthMeters: 34,
      yawRadians: -0.15,
      wallHeightMeters: 15,
      roofHeightMeters: 9,
      roofLitColor: 0xFF8C7960,
      roofShadeColor: 0xFF695842,
    ),
    // Castle of the Wasp & Benten Seido
    Tsuma2dBuilding(
      id: 'cos_castle_of_wasp',
      district: 'Castle of the Wasp',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.415,
      v: 0.268,
      widthMeters: 68,
      depthMeters: 52,
      yawRadians: 0,
      wallHeightMeters: 26,
      roofHeightMeters: 16,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_benten_seido',
      district: 'Benten Seidō',
      kind: Tsuma2dBuildingKind.sacred,
      u: 0.480,
      v: 0.280,
      widthMeters: 54,
      depthMeters: 54,
      yawRadians: 0,
      wallHeightMeters: 22,
      roofHeightMeters: 14,
      tiers: 2,
      circular: true,
      roofLitColor: 0xFF94363A,
      roofShadeColor: 0xFF682024,
    ),
    // Uebe & Mid-Coast Settlements
    Tsuma2dBuilding(
      id: 'cos_tangled_path',
      district: 'Tangled Path Village',
      kind: Tsuma2dBuildingKind.house,
      u: 0.142,
      v: 0.390,
      widthMeters: 54,
      depthMeters: 34,
      yawRadians: 0.1,
      wallHeightMeters: 15,
      roofHeightMeters: 9,
      roofLitColor: 0xFF8C7960,
      roofShadeColor: 0xFF695842,
    ),
    Tsuma2dBuilding(
      id: 'cos_stone_children',
      district: 'Cave of the Stone Children',
      kind: Tsuma2dBuildingKind.monument,
      u: 0.508,
      v: 0.388,
      widthMeters: 44,
      depthMeters: 44,
      yawRadians: 0,
      wallHeightMeters: 20,
      roofHeightMeters: 12,
      tiers: 2,
      circular: true,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_kaori_tea_farm',
      district: 'Kaori Tea Farm',
      kind: Tsuma2dBuildingKind.house,
      u: 0.142,
      v: 0.434,
      widthMeters: 52,
      depthMeters: 34,
      yawRadians: -0.1,
      wallHeightMeters: 14,
      roofHeightMeters: 9,
      roofLitColor: 0xFF8C7960,
      roofShadeColor: 0xFF695842,
    ),
    Tsuma2dBuilding(
      id: 'cos_wall_above_ocean',
      district: 'Wall Above the Ocean Village',
      kind: Tsuma2dBuildingKind.house,
      u: 0.482,
      v: 0.478,
      widthMeters: 58,
      depthMeters: 36,
      yawRadians: 0.08,
      wallHeightMeters: 16,
      roofHeightMeters: 10,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_summerlands',
      district: 'The Summerlands',
      kind: Tsuma2dBuildingKind.house,
      u: 0.184,
      v: 0.546,
      widthMeters: 54,
      depthMeters: 34,
      yawRadians: 0,
      wallHeightMeters: 15,
      roofHeightMeters: 9,
      roofLitColor: 0xFF8C7960,
      roofShadeColor: 0xFF695842,
    ),
    Tsuma2dBuilding(
      id: 'cos_castle_of_fox',
      district: 'Castle of the Fox',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.130,
      v: 0.564,
      widthMeters: 68,
      depthMeters: 52,
      yawRadians: -0.05,
      wallHeightMeters: 26,
      roofHeightMeters: 16,
      tiers: 3,
      roofLitColor: 0xFF94363A,
      roofShadeColor: 0xFF682024,
    ),
    Tsuma2dBuilding(
      id: 'cos_port_never_sleeps',
      district: 'The Port That Never Sleeps',
      kind: Tsuma2dBuildingKind.house,
      u: 0.248,
      v: 0.652,
      widthMeters: 62,
      depthMeters: 38,
      yawRadians: -0.25,
      wallHeightMeters: 17,
      roofHeightMeters: 10,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_heavens_wisdom',
      district: "Heaven's Wisdom Temple",
      kind: Tsuma2dBuildingKind.sacred,
      u: 0.184,
      v: 0.703,
      widthMeters: 60,
      depthMeters: 60,
      yawRadians: 0,
      wallHeightMeters: 32,
      roofHeightMeters: 20,
      tiers: 4,
      circular: true,
      roofLitColor: 0xFFC59D44,
      roofShadeColor: 0xFF937126,
    ),
    Tsuma2dBuilding(
      id: 'cos_black_crane_estates',
      district: 'Black Crane Estates',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.068,
      v: 0.720,
      widthMeters: 74,
      depthMeters: 56,
      yawRadians: 0.05,
      wallHeightMeters: 28,
      roofHeightMeters: 17,
      tiers: 3,
      roofLitColor: 0xFF4E6882,
      roofShadeColor: 0xFF32475D,
    ),
    Tsuma2dBuilding(
      id: 'cos_palace_of_mantis',
      district: 'Palace of the Mantis',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.628,
      v: 0.718,
      widthMeters: 78,
      depthMeters: 62,
      yawRadians: -0.18,
      wallHeightMeters: 34,
      roofHeightMeters: 22,
      tiers: 3,
      roofLitColor: 0xFF4F6B4E,
      roofShadeColor: 0xFF324732,
    ),
    Tsuma2dBuilding(
      id: 'cos_city_of_lightning',
      district: 'City of Lightning',
      kind: Tsuma2dBuildingKind.landmark,
      u: 0.482,
      v: 0.798,
      widthMeters: 66,
      depthMeters: 50,
      yawRadians: 0.12,
      wallHeightMeters: 26,
      roofHeightMeters: 16,
      tiers: 3,
      roofLitColor: 0xFF4F6B4E,
      roofShadeColor: 0xFF324732,
    ),
    Tsuma2dBuilding(
      id: 'cos_temple_morning_sun',
      district: 'Temple of the Morning Sun',
      kind: Tsuma2dBuildingKind.sacred,
      u: 0.184,
      v: 0.818,
      widthMeters: 58,
      depthMeters: 58,
      yawRadians: 0,
      wallHeightMeters: 32,
      roofHeightMeters: 20,
      tiers: 4,
      circular: true,
      roofLitColor: 0xFFC59D44,
      roofShadeColor: 0xFF937126,
    ),
  ];

  /// Fortress walls around Kyuden Doji and Otosan Uchi (`fx, fy` points).
  static const List<Tsuma2dWallRun> placeholderWalls = [
    (
      id: 'cos_wall_doji_n',
      heightMeters: 16,
      thicknessMeters: 7,
      isStoneSeawall: false,
      pointsUV: [(0.520, 0.178), (0.540, 0.178)],
    ),
    (
      id: 'cos_wall_doji_e',
      heightMeters: 16,
      thicknessMeters: 7,
      isStoneSeawall: false,
      pointsUV: [(0.540, 0.178), (0.540, 0.190)],
    ),
    (
      id: 'cos_wall_doji_s',
      heightMeters: 16,
      thicknessMeters: 7,
      isStoneSeawall: false,
      pointsUV: [(0.540, 0.190), (0.520, 0.190)],
    ),
    (
      id: 'cos_wall_doji_w',
      heightMeters: 16,
      thicknessMeters: 7,
      isStoneSeawall: false,
      pointsUV: [(0.520, 0.178), (0.520, 0.190)],
    ),
    (
      id: 'cos_wall_otosan',
      heightMeters: 18,
      thicknessMeters: 8,
      isStoneSeawall: false,
      pointsUV: [(0.552, 0.092), (0.572, 0.092)],
    ),
  ];

  /// Bridges and coastal piers (`fx, fy` coordinates).
  static const List<Tsuma2dSpan> placeholderSpans = [
    (
      id: 'cos_bridge_kakita',
      u0: 0.498,
      v0: 0.106,
      u1: 0.504,
      v1: 0.114,
      widthMeters: 22,
      deckY: 8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_bridge_blind_monk',
      u0: 0.480,
      v0: 0.219,
      u1: 0.482,
      v1: 0.228,
      widthMeters: 24,
      deckY: 9,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_bridge_wasp',
      u0: 0.391,
      v0: 0.244,
      u1: 0.401,
      v1: 0.248,
      widthMeters: 20,
      deckY: 8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_pier_daughter',
      u0: 0.568,
      v0: 0.244,
      u1: 0.580,
      v1: 0.245,
      widthMeters: 14,
      deckY: 3,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_pier_mantis',
      u0: 0.642,
      v0: 0.722,
      u1: 0.654,
      v1: 0.726,
      widthMeters: 16,
      deckY: 3,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_bridge_shika_headwater',
      u0: 0.440,
      v0: 0.074,
      u1: 0.448,
      v1: 0.080,
      widthMeters: 20,
      deckY: 8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_bridge_benten_south',
      u0: 0.474,
      v0: 0.298,
      u1: 0.476,
      v1: 0.308,
      widthMeters: 20,
      deckY: 8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'cos_bridge_doji_stream',
      u0: 0.495,
      v0: 0.419,
      u1: 0.497,
      v1: 0.429,
      widthMeters: 20,
      deckY: 8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
  ];

  /// Sailing ships across the Sea of Amaterasu & Mantis Waters (`fx, fy` pos).
  static const List<Tsuma2dBoat> seaVessels = [
    (
      id: 'cos_ship_north_bay',
      u: 0.618,
      v: 0.205,
      lengthMeters: 160,
      beamMeters: 38,
      yawRadians: -0.45,
      hasCabin: false,
      sailHeightMeters: 120,
    ),
    (
      id: 'cos_ship_daughter_bay',
      u: 0.618,
      v: 0.258,
      lengthMeters: 150,
      beamMeters: 36,
      yawRadians: -0.25,
      hasCabin: false,
      sailHeightMeters: 112,
    ),
    (
      id: 'cos_ship_mid_coast',
      u: 0.615,
      v: 0.492,
      lengthMeters: 190,
      beamMeters: 44,
      yawRadians: -0.18,
      hasCabin: false,
      sailHeightMeters: 145,
    ),
    (
      id: 'cos_ship_southern_bay',
      u: 0.340,
      v: 0.660,
      lengthMeters: 185,
      beamMeters: 42,
      yawRadians: 0.32,
      hasCabin: false,
      sailHeightMeters: 140,
    ),
    (
      id: 'cos_ship_galleon_sw',
      u: 0.335,
      v: 0.840,
      lengthMeters: 210,
      beamMeters: 48,
      yawRadians: -0.30,
      hasCabin: false,
      sailHeightMeters: 160,
    ),
    (
      id: 'cos_ship_mantis_east',
      u: 0.735,
      v: 0.640,
      lengthMeters: 175,
      beamMeters: 40,
      yawRadians: 0.55,
      hasCabin: false,
      sailHeightMeters: 130,
    ),
  ];

  /// Main regional Crane roads connecting rotated Tsuma gates across the land.
  static const List<({bool paved, List<(double fx, double fy, double w)> pts})>
  cosRoads = [
    // Tsuma SW Gate -> curves around SW foothills -> Kyuden Doji
    // -> Blind Monk Bridge -> Daughter Village
    (
      paved: true,
      pts: [
        (0.5500, 0.1458, 34),
        (0.5528, 0.1465, 34),
        (0.5563, 0.1479, 34),
        (0.5583, 0.1519, 36),
        (0.5563, 0.1584, 36),
        (0.551, 0.165, 36),
        (0.538, 0.178, 36),
        (0.525, 0.184, 38),
        (0.495, 0.205, 36),
        (0.481, 0.224, 34),
        (0.515, 0.240, 34),
        (0.552, 0.244, 32),
      ],
    ),
    // Gate of Horizons -> north of Academy clear of spires -> Kyuden Kakita
    // -> Kakita Bridge -> Otosan Uchi & Loyalty Castle
    (
      paved: true,
      pts: [
        (0.5285, 0.1359, 34),
        (0.5277, 0.1344, 34),
        (0.5256, 0.1327, 34),
        (0.5230, 0.1310, 34),
        (0.5199, 0.1287, 34),
        (0.514, 0.124, 36),
        (0.504, 0.116, 36),
        (0.501, 0.110, 36),
        (0.498, 0.104, 36),
        (0.525, 0.098, 38),
        (0.558, 0.092, 40),
        (0.542, 0.060, 36),
        (0.522, 0.036, 34),
      ],
    ),
    // Kyuden Doji -> south of mountain pass -> Shizuka Toshi
    // -> Son of the Crane -> Shika Bridge -> Kyuden Shika
    (
      paved: false,
      pts: [
        (0.525, 0.184, 30),
        (0.490, 0.184, 30),
        (0.464, 0.165, 30),
        (0.464, 0.150, 32),
        (0.436, 0.136, 30),
        (0.436, 0.095, 28),
        (0.444, 0.077, 28),
        (0.442, 0.056, 28),
      ],
    ),
    // Blind Monk -> east of mountain -> Benten Seido -> bridged crossings
    // -> Wall Above Ocean Village
    (
      paved: false,
      pts: [
        (0.481, 0.228, 30),
        (0.494, 0.252, 30),
        (0.480, 0.280, 30),
        (0.475, 0.303, 28),
        (0.465, 0.345, 28),
        (0.504, 0.388, 28),
        (0.496, 0.424, 28),
        (0.484, 0.478, 28),
      ],
    ),
    // Castle of the Wasp -> Wasp Bridge -> north of Uebe hills
    // -> Tangled Path -> Kaori Tea Farm -> Summerlands
    (
      paved: false,
      pts: [
        (0.415, 0.268, 28),
        (0.410, 0.252, 28),
        (0.396, 0.246, 28),
        (0.370, 0.236, 28),
        (0.332, 0.232, 28),
        (0.295, 0.275, 28),
        (0.245, 0.308, 28),
        (0.185, 0.352, 28),
        (0.145, 0.390, 28),
        (0.144, 0.434, 28),
        (0.144, 0.486, 28),
        (0.152, 0.528, 28),
        (0.184, 0.546, 30),
      ],
    ),
  ];

  static final List<CosRoadWorld> worldCosRoads = [
    for (final r in cosRoads)
      () {
        final pts = <(double, double, double)>[
          for (final p in r.pts) (fxToWorldX(p.$1), p.$3, fyToWorldZ(p.$2)),
        ];
        var xMin = double.infinity;
        var xMax = -double.infinity;
        var zMin = double.infinity;
        var zMax = -double.infinity;
        for (final pt in pts) {
          if (pt.$1 - pt.$2 < xMin) xMin = pt.$1 - pt.$2;
          if (pt.$1 + pt.$2 > xMax) xMax = pt.$1 + pt.$2;
          if (pt.$3 - pt.$2 < zMin) zMin = pt.$3 - pt.$2;
          if (pt.$3 + pt.$2 > zMax) zMax = pt.$3 + pt.$2;
        }
        return (
          paved: r.paved,
          minX: xMin - 30,
          maxX: xMax + 30,
          minZ: zMin - 30,
          maxZ: zMax + 30,
          pts: pts,
        );
      }(),
  ];
}
