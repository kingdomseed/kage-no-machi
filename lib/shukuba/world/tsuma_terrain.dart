import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:kage_no_machi/shukuba/model/shukuba_types.dart'
    show ShukubaGraph, ShukubaMaterialResolver, ShukubaSurfaceRole;
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart'
    show markSubtreeShadowStatic;
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart'
    show TsumaCityPlan;
import 'package:vector_math/vector_math.dart';

/// Micro-slice verified map-to-world geography for Tsuma
/// (`Beginner_Game_Map_Tsuma.pdf`).
///
/// Every waterway, horseshoe moat, harbor basin, peninsula contour, terrace,
/// and mountain spire was traced directly from zoomed `0.01`-UV micro-slices
/// (`ms_01_harbor_confluence`..`ms_08_north_mountains`) and visually verified
/// 1:1 against `tsuma_map.png` (`4896 x 3168`).
///
/// Coordinate convention (viewing from South `-Z` looking North `+Z`):
/// - `-X` = West (left on map: Gate of Tsuma, Magistrate's Estate, Kakita
///   Estate)
/// - `+X` = East (right on map: Gate of Duels, Kakita Academy, Gate of
///   Horizons)
/// - `+Z` = North (up/back: Temple to Amaterasu, Shrine, Crane Mountains)
/// - `-Z` = South (down/front: Pagoda Peninsula, Central Harbor, South Docks)
///
/// Boat & human calibrated world scale (`~6.3 px/m` horizontally on
/// `4896 x 3168` PDF):
/// - Standing human (`1.75 m`) = `~11 px`
/// - Small river skiff (`8.0 m`) = `~50 px`
/// - Wooden dock pier width (`3.2 m`) = `~20 px`
/// - Single-sail merchant boat (`13.5 m`) = `~85 px`
/// - Two-story dockside warehouse (`22.0 m`) = `~140 px`
/// - Covered luxury river barge (`26–28 m`) = `~175 px`
/// - Active PDF map span (`u in [0, 1]`, `v in [0, 1]`): `760 m x 660 m`
///   (oblique vertical foreshortening corrected).
class TsumaTerrain {
  const new();

  static const double minX = -490;
  static const double maxX = 490;
  static const double minZ = -390;
  static const double maxZ = 430;
  static const double width = maxX - minX;
  static const double depth = maxZ - minZ;

  static const double mapSpanX = 760;
  static const double mapSpanZ = 660;

  static const int chunkGridX = 6;
  static const int chunkGridZ = 6;
  static const int chunkCount = chunkGridX * chunkGridZ;
  static const int chunkCellsX = 76;
  static const int chunkCellsZ = 70;

  static const double waterSurfaceY = 0;

  /// Converts normalized horizontal PDF map coordinate `u` (`0` = left,
  /// `1` = right) into world meters `X` (`-X` = West, `+X` = East).
  static double mapUToX(double u) => (u - 0.50) * mapSpanX;

  /// Converts normalized vertical PDF map coordinate `v` (`0` = top/north,
  /// `1` = bottom/south) into world meters `Z` (`+Z` = North, `-Z` = South).
  static double mapVToZ(double v) => (0.58 - v) * mapSpanZ;

  static double xToMapU(double x) => x / mapSpanX + 0.50;

  static double zToMapV(double z) => 0.58 - z / mapSpanZ;

  static double _quintic(double t) {
    final c = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double _hash2(double x, double z) {
    final s = math.sin(x * 127.1 + z * 311.7) * 43758.5453123;
    return s - s.floorToDouble();
  }

  static double _valueNoise(double x, double z) {
    final ix = x.floorToDouble();
    final iz = z.floorToDouble();
    final fx = x - ix;
    final fz = z - iz;
    final ux = fx * fx * (3.0 - 2.0 * fx);
    final uz = fz * fz * (3.0 - 2.0 * fz);
    final a = _hash2(ix, iz);
    final b = _hash2(ix + 1, iz);
    final c = _hash2(ix, iz + 1);
    final d = _hash2(ix + 1, iz + 1);
    return (a + (b - a) * ux) + ((c + (d - c) * ux) - (a + (b - a) * ux)) * uz;
  }

  static double _fbm(double x, double z) {
    var acc = 0.0;
    var amp = 0.55;
    var freq = 1.0;
    for (var i = 0; i < 4; i++) {
      acc += (_valueNoise(x * freq, z * freq) * 2.0 - 1.0) * amp;
      freq *= 2.04;
      amp *= 0.48;
    }
    return acc;
  }

  /// Ridged multifractal for sharp sumi-e limestone/granite mountain spires.
  static double _ridgedNoise(double x, double z) {
    var acc = 0.0;
    var amp = 0.58;
    var freq = 1.0;
    for (var i = 0; i < 4; i++) {
      final n = 1.0 - (_valueNoise(x * freq, z * freq) * 2.0 - 1.0).abs();
      acc += n * n * amp;
      freq *= 2.12;
      amp *= 0.50;
    }
    return acc;
  }

  // Micro-slice verified river polylines `(u, v, halfWidthMeters)` matched 1:1
  // against `trace_verify_v3/v3_01..v3_07.jpg` at `760 m x 660 m` scale.
  static const List<(double, double, double)> _riverWestUV = [
    (0.285, 0.335, 5.5), // Mountain waterfall behind Magistrate/Temple
    (0.245, 0.354, 6.8), // North wall of Magistrate's Estate
    (0.195, 0.368, 7.2),
    (0.150, 0.386, 7.5),
    (0.118, 0.418, 7.8), // Top of NW rapids
    (0.114, 0.456, 8.2), // Swirling rapids west of Magistrate's Estate
    (0.128, 0.496, 8.0),
    (0.136, 0.536, 8.0),
    (0.138, 0.570, 8.0), // Gate of Tsuma bridge (~16 m wide)
    (0.135, 0.612, 8.0),
    (0.123, 0.656, 8.0), // West bow
    (0.124, 0.692, 8.0),
    (0.142, 0.725, 8.2), // Upper twin bridge
    (0.168, 0.752, 8.2), // Lower twin bridge
    (0.200, 0.777, 8.0),
    (0.236, 0.793, 7.6), // North of SW granite crag
    (0.270, 0.798, 7.8), // Jason's 8 m skiff reference reach (~16 m wide)
    (0.296, 0.796, 9.2), // Enters harbor confluence
  ];

  static const List<(double, double, double)> _shrineMoatUV = [
    (0.626, 0.464, 6.2), // East tip of Shrine to the Fortunes horseshoe moat
    (0.630, 0.478, 7.6),
    (0.610, 0.489, 8.2), // South rim of Shrine moat
    (0.576, 0.492, 8.2),
    (0.544, 0.489, 8.0),
    (0.524, 0.477, 7.8), // West rim under upper Shrine bridge
    (0.526, 0.466, 6.8),
  ];

  static const List<(double, double, double)> _riverCentralCanalUV = [
    (0.528, 0.484, 7.2), // Exits SW corner of Shrine moat
    (0.519, 0.506, 7.6), // Lower moat bridge
    (0.511, 0.534, 7.8), // Bend 1: gentle east bow north of covered bridge
    (0.496, 0.558, 7.8),
    (0.466, 0.578, 7.6), // Covered bridge east of Laughing Carp
    (0.442, 0.602, 7.4),
    (0.422, 0.628, 7.6), // Bend 2: gentle east bow under Laughing Carp
    (0.405, 0.654, 7.6),
    (0.386, 0.678, 7.8), // Arched bridge
    (0.362, 0.706, 8.2), // Bows gently SE alongside Merchant House quay
    (0.342, 0.736, 8.2), // Bridge at Little Khanbulak east edge
    (0.320, 0.768, 8.5), // West of North Corner Pagoda
    (0.300, 0.794, 9.6), // Opens into Central Harbor
  ];

  static const List<(double, double, double)> _riverEastUV = [
    (0.742, 0.402, 6.2), // Mountain gorge behind Gate of Horizons
    (0.722, 0.432, 7.6),
    (0.704, 0.465, 9.4), // Gate of Horizons bridge
    (0.686, 0.498, 10.4),
    (0.676, 0.535, 11.0), // West of NE Docks
    (0.674, 0.578, 11.0), // Gate of Duels bridge
    (0.668, 0.625, 11.2),
    (0.658, 0.665, 11.5), // Tall covered arch bridge
    (0.636, 0.696, 12.2), // Upper East Inner Harbor Basin
    (0.608, 0.715, 11.4),
    (0.592, 0.726, 9.6), // Mid arched stone bridge pinch
    (0.568, 0.746, 13.6), // Middle East Inner Harbor Basin
    (0.538, 0.768, 14.2), // ~28–30 m wide inner wharf basin
    (0.504, 0.792, 13.4),
    (0.476, 0.816, 11.2), // Covered Waterwheel Bridge choke (~22 m)
  ];

  /// Single continuous polygon tracing the Broad Central Harbor Basin, the
  /// open navigable north channel between the Merchant House quay and the
  /// Pagoda Peninsula, and the SW harbor estuary exit.
  ///
  /// Wrapping the Pagoda Peninsula directly inside one shoreline loop prevents
  /// boolean subtraction pinches and matches `ms_01_harbor_confluence.jpg` 1:1.
  static const List<(double, double)> _harborBasinPolyUV = [
    (0.268, 0.791),
    (0.284, 0.787),
    (0.298, 0.776),
    (0.312, 0.758),
    (0.320, 0.768),
    (0.315, 0.787), // Base of Little Khanbulak corner 3-story pagoda
    (0.328, 0.795),
    (0.348, 0.799), // Waterfront shops quay
    (0.365, 0.805),
    (0.378, 0.813), // Waterfront Torii dock
    (0.396, 0.825), // Sailboat landing beach
    (0.415, 0.831),
    (0.438, 0.826), // East dogleg pier shore
    (0.458, 0.814),
    (0.467, 0.804), // Waterwheel Bridge north abutment
    (0.492, 0.822), // Smooth join into East Inner Basin south bank
    (0.476, 0.844), // Waterwheel Bridge south abutment
    (0.460, 0.861),
    (0.438, 0.876),
    (0.416, 0.886), // South Dockland wooden pier shore
    (0.388, 0.892),
    (0.358, 0.896), // South Willow-Lined Dockland shore
    (0.334, 0.908),
    (0.308, 0.930),
    (0.282, 0.952),
    (0.235, 1.020),
    (0.120, 1.240),
    (-0.180, 1.240),
    (-0.040, 0.990),
    (0.175, 0.922),
    (0.214, 0.892),
    (0.238, 0.872),
    // Wrap cleanly around Pagoda Peninsula south quay -> east tip -> north quay
    (0.254, 0.868),
    (0.284, 0.866), // Pagoda Peninsula south T-pier base
    (0.314, 0.860),
    (0.340, 0.852),
    (0.358, 0.844),
    (0.368, 0.834), // Eastern watchtower point
    (0.362, 0.825), // NE shoulder
    (0.344, 0.822), // North shore by hexagonal pavilion
    (0.320, 0.821), // North quay
    (0.296, 0.815), // Front of 3-story harbor pagoda
    (0.276, 0.808), // South bank of West River
    (0.264, 0.806),
  ];

  static List<Vector3> _toWorldSpline(List<(double, double, double)> uv) => [
    for (final p in uv) Vector3(mapUToX(p.$1), p.$3, mapVToZ(p.$2)),
  ];

  static List<Vector2> _toWorldPoly(List<(double, double)> uv) => [
    for (final p in uv) Vector2(mapUToX(p.$1), mapVToZ(p.$2)),
  ];

  static final List<Vector3> _riverWest = _toWorldSpline(_riverWestUV);
  static final List<Vector3> _shrineMoat = _toWorldSpline(_shrineMoatUV);
  static final List<Vector3> _riverCentralCanal = _toWorldSpline(
    _riverCentralCanalUV,
  );
  static final List<Vector3> _riverEast = _toWorldSpline(_riverEastUV);
  static final List<Vector2> _harborBasinPoly = _toWorldPoly(
    _harborBasinPolyUV,
  );

  /// Signed distance to a closed 2D polygon in world XZ meters:
  /// `< 0` inside polygon, `> 0` outside.
  static double _signedDistPolygon(double x, double z, List<Vector2> poly) {
    var inside = false;
    var minDistSq = double.infinity;
    final n = poly.length;
    for (var i = 0, j = n - 1; i < n; j = i++) {
      final a = poly[j];
      final b = poly[i];
      if (((a.y > z) != (b.y > z)) &&
          (x < (b.x - a.x) * (z - a.y) / (b.y - a.y + 1e-12) + a.x)) {
        inside = !inside;
      }
      final abx = b.x - a.x;
      final abz = b.y - a.y;
      final lenSq = abx * abx + abz * abz;
      final t = lenSq > 1e-6
          ? (((x - a.x) * abx + (z - a.y) * abz) / lenSq).clamp(0.0, 1.0)
          : 0.0;
      final dx = x - (a.x + abx * t);
      final dz = z - (a.y + abz * t);
      final dSq = dx * dx + dz * dz;
      if (dSq < minDistSq) {
        minDistSq = dSq;
      }
    }
    final dist = math.sqrt(minDistSq);
    return inside ? -dist : dist;
  }

  /// Signed distance to a variable-width river channel in world XZ meters:
  /// `< 0` inside water, `0` at shoreline, `> 0` on land.
  static double _signedDistChannel(double x, double z, List<Vector3> pts) {
    var bestSigned = double.infinity;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final abx = b.x - a.x;
      final abz = b.z - a.z;
      final lenSq = abx * abx + abz * abz;
      final t = lenSq > 1e-6
          ? (((x - a.x) * abx + (z - a.z) * abz) / lenSq).clamp(0.0, 1.0)
          : 0.0;
      final dx = x - (a.x + abx * t);
      final dz = z - (a.z + abz * t);
      final dist = math.sqrt(dx * dx + dz * dz);
      final hw = a.y + (b.y - a.y) * t;
      final signed = dist - hw;
      if (signed < bestSigned) {
        bestSigned = signed;
      }
    }
    return bestSigned;
  }

  /// Exact micro-slice verified signed water distance in meters (`< 0` = water,
  /// `0` = exact shoreline from PDF map, `> 0` = dry land) plus target bed
  /// depth.
  static ({double signedDist, double bedDepth}) sampleWaterField(
    double x,
    double z,
  ) {
    final microWobble =
        0.24 * math.sin(x * 0.048 + z * 0.038) +
        0.14 * math.cos(z * 0.075 - x * 0.055);

    final dw = _signedDistChannel(x, z, _riverWest) + microWobble;
    final dm = _signedDistChannel(x, z, _shrineMoat) + microWobble;
    final dc = _signedDistChannel(x, z, _riverCentralCanal) + microWobble;
    final de = _signedDistChannel(x, z, _riverEast) + microWobble;
    final db = _signedDistPolygon(x, z, _harborBasinPoly) + microWobble;

    var dWater = dw;
    var depth = 2.60;
    if (dm < dWater) {
      dWater = dm;
      depth = 2.35;
    }
    if (dc < dWater) {
      dWater = dc;
      depth = 2.40;
    }
    if (de < dWater) {
      dWater = de;
      depth = 3.00;
    }
    if (db < dWater) {
      dWater = db;
      depth = 3.85;
    }

    return (signedDist: dWater, bedDepth: depth);
  }

  // Mountain spires scaled for `760 m x 660 m` world (`ms_08_north_mountains`):
  // `(u, v, heightMeters, radiusX, radiusZ, sharpness)`
  static const List<(double, double, double, double, double, double)>
  _mountainSpiresUV = [
    // NW pale snowy mountain slope & crag ridge
    (0.242, 0.235, 92, 82, 66, 1.30),
    (0.195, 0.278, 58, 70, 58, 1.25),
    (0.278, 0.245, 84, 56, 50, 1.45),
    // Towering Central Triple Spires behind Temple to Amaterasu
    (0.360, 0.198, 122, 66, 54, 1.65),
    (0.418, 0.145, 154, 70, 62, 1.80), // Tallest grand spire on the map
    (0.466, 0.195, 114, 52, 48, 1.75),
    // Mid-East sheer vertical crags behind Shrine to the Fortunes
    (0.510, 0.215, 106, 48, 44, 1.90),
    (0.556, 0.258, 92, 44, 40, 1.90),
    (0.610, 0.278, 86, 44, 40, 1.85),
    (0.635, 0.345, 58, 36, 36, 1.70),
    // Far-East karst spires behind Gate of Horizons & NE Docks
    (0.768, 0.388, 68, 44, 36, 1.85),
    (0.798, 0.402, 54, 36, 32, 1.80),
    (0.880, 0.418, 52, 40, 36, 1.75),
    (0.925, 0.425, 44, 40, 36, 1.70),
    // Soft rolling outer alpine skyline framing far NW, North, and NE horizon
    (0.060, 0.200, 54, 140, 110, 1.05),
    (0.280, 0.050, 108, 145, 112, 1.15),
    (0.520, 0.055, 98, 145, 112, 1.15),
    (0.740, 0.180, 62, 150, 112, 1.10),
    (0.950, 0.240, 54, 145, 110, 1.05),
  ];

  static final List<(double, double, double, double, double, double)>
  _mountainSpires = [
    for (final s in _mountainSpiresUV)
      (mapUToX(s.$1), mapVToZ(s.$2), s.$3, s.$4, s.$5, s.$6),
  ];

  // Terraced urban & sacred plateaus `(u, v, targetY, rx, rz)` scaled for
  // `760 m x 660 m` world.
  static const List<(double, double, double, double, double)> _plateausUV = [
    (0.185, 0.415, 5.2, 54, 36), // Town Magistrate's Estate terrace
    (0.290, 0.495, 3.6, 46, 30), // Kakita Estate bench
    (0.392, 0.382, 14.2, 54, 38), // Temple to Amaterasu upper acropolis
    (0.405, 0.438, 8.2, 58, 34), // Temple lower forecourt plaza
    (0.442, 0.500, 5.4, 28, 24), // Central 3-tier Pagoda knoll
    (0.578, 0.432, 10.8, 32, 26), // Shrine to the Fortunes rocky knoll
    (0.812, 0.625, 3.4, 88, 58), // Kakita Dueling Academy raised terrace
  ];

  static final List<(double, double, double, double, double)> _plateaus = [
    for (final p in _plateausUV)
      (mapUToX(p.$1), mapVToZ(p.$2), p.$3, p.$4, p.$5),
  ];

  // Elevated Temple to Amaterasu retaining terrace perimeter bounded by
  // wall_amaterasu_south_bastion (#065) and wall_amaterasu_west_bastion (#066).
  static const List<(double, double)> _amaterasuTerracePolyUV = [
    (0.344, 0.442),
    (0.376, 0.500),
    (0.456, 0.468),
    (0.480, 0.450),
    (0.450, 0.416),
    (0.468, 0.360),
    (0.318, 0.342),
    (0.304, 0.368),
    (0.324, 0.402),
  ];

  static final List<Vector2> _amaterasuTerracePoly = _toWorldPoly(
    _amaterasuTerracePolyUV,
  );

  static double _distToSegmentXZ(double x, double z, Vector2 a, Vector2 b) {
    final abx = b.x - a.x;
    final abz = b.y - a.y;
    final lenSq = abx * abx + abz * abz;
    final t = lenSq > 1e-6
        ? (((x - a.x) * abx + (z - a.y) * abz) / lenSq).clamp(0.0, 1.0)
        : 0.0;
    final dx = x - (a.x + abx * t);
    final dz = z - (a.y + abz * t);
    return math.sqrt(dx * dx + dz * dz);
  }

  /// Computes snow/mist factor (`[0..1]`) for vertex alpha (NW snowy shoulder +
  /// high upper peak mist crests).
  static double _sampleSnowAndMistFactor(double x, double z, double y) {
    final u = xToMapU(x);
    final v = zToMapV(z);
    final sdx = (u - 0.222) / 0.068;
    final sdz = (v - 0.268) / 0.068;
    final nwSnow =
        math.exp(-(sdx * sdx + sdz * sdz) * 1.45) *
        _quintic(((y - 10.0) / 22.0).clamp(0.0, 1.0));
    final peakMist = _quintic(((y - 84.0) / 52.0).clamp(0.0, 1.0)) * 0.55;
    return math.max(nwSnow, peakMist).clamp(0.0, 1.0);
  }

  /// Computes Tsuma's bare playable ground height at world `(x, z)` in meters.
  /// Water surface sits cleanly at `y = 0.0`.
  double sampleRawTerrain(double x, double z) {
    // 1. Gentle valley baseline rising subtly from south docks toward north
    final northSlopeT = _quintic(((z + 180.0) / 420.0).clamp(0.0, 1.0));
    final microRoll = _fbm(x * 0.012 + 3.1, z * 0.012 - 1.7) * 0.46;
    var landY = 1.45 + northSlopeT * 2.25 + microRoll;

    // 2. Smoothly terraced urban & sacred plateaus
    for (final p in _plateaus) {
      final dx = (x - p.$1) / p.$4;
      final dz = (z - p.$2) / p.$5;
      final r = math.sqrt(dx * dx + dz * dz);
      if (r < 1.85) {
        final w = 1.0 - _quintic(((r - 0.62) / 1.18).clamp(0.0, 1.0));
        final target = p.$3 + microRoll * 0.22;
        if (target > landY) {
          landY = landY + (target - landY) * w;
        }
      }
    }

    // 2b. Elevated Temple to Amaterasu retaining terrace: flush upper
    // sanctuary courtyard meeting a steep ashlar cliff outside, with a smooth
    // walkable stone ramp through the SW Torii colonnade gap.
    if (x > -195.0 && x < 25.0 && z > 20.0 && z < 195.0) {
      final sdTerrace = _signedDistPolygon(x, z, _amaterasuTerracePoly);
      final dTorii = _distToSegmentXZ(
        x,
        z,
        Vector2(mapUToX(0.304), mapVToZ(0.448)),
        Vector2(mapUToX(0.354), mapVToZ(0.404)),
      );
      final toriiBlend =
          1.0 - _quintic(((dTorii - 6.0) / 14.0).clamp(0.0, 1.0));
      final sdShifted = sdTerrace + 2.4;
      final halfTrans = 1.6 + 14.4 * toriiBlend;
      final terraceW = _quintic(
        ((halfTrans - sdShifted) / (2.0 * halfTrans)).clamp(0.0, 1.0),
      );
      if (terraceW > 0.0) {
        final terraceTargetY =
            10.5 +
            4.2 * _quintic(((z - 58.0) / 76.0).clamp(0.0, 1.0)) +
            microRoll * 0.16;
        if (terraceTargetY > landY) {
          landY = landY + (terraceTargetY - landY) * terraceW;
        }
      }
    }

    // 3. Dramatic northern jagged granite spires & karst mountain range
    final ridgeStrata = _ridgedNoise(x * 0.015 + 1.4, z * 0.015 + 2.7);
    final fineCrag = _ridgedNoise(x * 0.046 - 4.2, z * 0.046 + 0.9);
    var mountainH = 0.0;
    for (final sp in _mountainSpires) {
      final dx = (x - sp.$1) / sp.$4;
      final dz = (z - sp.$2) / sp.$5;
      final r2 = dx * dx + dz * dz;
      if (r2 < 4.4) {
        final falloff = math.exp(-r2 * sp.$6);
        final cragFactor = 0.70 + 0.44 * ridgeStrata + 0.16 * fineCrag;
        final peakY = sp.$3 * falloff * cragFactor;
        if (peakY > mountainH) {
          mountainH = peakY;
        }
      }
    }
    // Seamless misty rolling mountain backdrop far north (`z > 250 m`)
    final farNorthT = _quintic(((z - 250.0) / 160.0).clamp(0.0, 1.0));
    if (farNorthT > 0) {
      final backCurtain =
          farNorthT * (30.0 + 26.0 * ridgeStrata + 9.0 * math.sin(x * 0.012));
      if (backCurtain > mountainH) {
        mountainH = backCurtain;
      }
    }
    // Gentle outer west/east hillside framing beyond active town (`|x| > 340m`)
    final farSideT = _quintic(((x.abs() - 340.0) / 160.0).clamp(0.0, 1.0));
    if (farSideT > 0 && z > -140.0) {
      final sideMask = _quintic(((z + 140.0) / 210.0).clamp(0.0, 1.0));
      final sideHill = farSideT * sideMask * (16.0 + 14.0 * ridgeStrata);
      if (sideHill > mountainH) {
        mountainH = sideHill;
      }
    }
    landY += mountainH;

    // Distinct SW coastal granite crag mound (`ms_03_sw_river_crag`:
    // u=0.205, v=0.830)
    final cragDx = (x - mapUToX(0.205)) / 16.0;
    final cragDz = (z - mapVToZ(0.830)) / 12.0;
    final cragR2 = cragDx * cragDx + cragDz * cragDz;
    if (cragR2 < 2.2) {
      landY += 7.5 * math.exp(-cragR2 * 1.6) * (0.75 + 0.45 * fineCrag);
    }

    // Marshy reed-flat north of Kakita Dueling Academy (`ms_06_east_gorge`)
    final marshDx = (x - mapUToX(0.795)) / 66.0;
    final marshDz = (z - mapVToZ(0.515)) / 34.0;
    final marshR2 = marshDx * marshDx + marshDz * marshDz;
    if (marshR2 < 1.8) {
      final marshW = 1.0 - _quintic((marshR2 / 1.8).clamp(0.0, 1.0));
      final marshY = 0.95 + 0.18 * _fbm(x * 0.032, z * 0.032);
      landY = landY + (marshY - landY) * (marshW * 0.72);
    }

    // Outer south marsh swale strictly outside the Academy piling boardwalk
    final southMarshV = zToMapV(z);
    if (southMarshV > 0.708 && x > mapUToX(0.705) && x < mapUToX(0.960)) {
      final sDx = (x - mapUToX(0.835)) / 78.0;
      final sDz = (z - mapVToZ(0.742)) / 24.0;
      final sR2 = sDx * sDx + sDz * sDz;
      if (sR2 < 1.8) {
        final vMask = _quintic(((southMarshV - 0.708) / 0.025).clamp(0.0, 1.0));
        final sW = (1.0 - _quintic((sR2 / 1.8).clamp(0.0, 1.0))) * vMask;
        final sTarget = math.max(
          1.35,
          1.65 + 0.15 * _fbm(x * 0.032, z * 0.032),
        );
        landY = landY + (sTarget - landY) * (sW * 0.68);
      }
    }

    // 4. Carve the exact micro-slice verified water network with smooth banks
    final wf = sampleWaterField(x, z);
    final d = wf.signedDist;
    final bedNoise = 0.22 * _fbm(x * 0.048, z * 0.048);
    const bankSlopeWidth = 3.6;
    const shoalWidth = 3.8;

    if (d <= -shoalWidth) {
      final headwaterLift = (z > 130.0 && x < -80.0)
          ? _quintic(((z - 130.0) / 90.0).clamp(0.0, 1.0)) * 1.8
          : 0.0;
      return -wf.bedDepth + bedNoise + headwaterLift;
    }
    if (d < 0.0) {
      final t = _quintic((d + shoalWidth) / shoalWidth);
      final deepY = -wf.bedDepth + bedNoise;
      return deepY + (0.0 - deepY) * t;
    }
    if (d < bankSlopeWidth) {
      final t = _quintic(d / bankSlopeWidth);
      final bankCrown = math.min(landY, 1.30 + t * (landY - 1.30));
      return bankCrown * t;
    }

    return landY;
  }

  /// Builds all `6 x 6` terrain chunks covering Tsuma and its outer valley.
  Node buildTerrainRootNode(ShukubaMaterialResolver resolveMaterial) {
    final root = Node(name: 'tsuma_terrain_root');
    final terrainMat = resolveMaterial(ShukubaSurfaceRole.tsumaTerrain);
    const chunkSpanX = width / chunkGridX;
    const chunkSpanZ = depth / chunkGridZ;
    const stepX = chunkSpanX / chunkCellsX;
    const stepZ = chunkSpanZ / chunkCellsZ;
    const cols = chunkCellsX + 1;

    for (var cz = 0; cz < chunkGridZ; cz++) {
      final z0 = minZ + cz * chunkSpanZ;
      for (var cx = 0; cx < chunkGridX; cx++) {
        final x0 = minX + cx * chunkSpanX;
        final builder = GeometryBuilder();

        for (var iz = 0; iz <= chunkCellsZ; iz++) {
          final z = z0 + iz * stepZ;
          for (var ix = 0; ix <= chunkCellsX; ix++) {
            final x = x0 + ix * stepX;
            final y = sampleRawTerrain(x, z);
            const eps = 1.65;
            final yL = sampleRawTerrain(x - eps, z);
            final yR = sampleRawTerrain(x + eps, z);
            final yD = sampleRawTerrain(x, z - eps);
            final yU = sampleRawTerrain(x, z + eps);
            final normal = Vector3(yL - yR, 2.0 * eps, yD - yU).normalized();

            final snowA = _sampleSnowAndMistFactor(x, z, y);
            final inTown =
                1.0 -
                _quintic(
                  ((math.max((x / 345.0).abs(), (z / 260.0).abs()) - 0.72) /
                          0.45)
                      .clamp(0.0, 1.0),
                );
            final roadSample = TsumaCityPlan.sampleRoadAndPlazaMask(x, z);

            builder
              ..normal(normal)
              ..color(
                Vector4(
                  roadSample.roadFactor,
                  roadSample.stoneFactor,
                  inTown,
                  snowA,
                ),
              )
              ..texCoord(Vector2(x * 0.025, z * 0.025))
              ..addVertex(Vector3(x, y, z));
          }
        }

        for (var iz = 0; iz < chunkCellsZ; iz++) {
          final r0 = iz * cols;
          final r1 = (iz + 1) * cols;
          for (var ix = 0; ix < chunkCellsX; ix++) {
            builder
              ..addTriangle(r0 + ix, r1 + ix, r0 + ix + 1)
              ..addTriangle(r0 + ix + 1, r1 + ix, r1 + ix + 1);
          }
        }

        root.add(
          Node(
            name: 'tsuma_terrain_${cz}_$cx',
            mesh: Mesh(builder.build(), terrainMat),
          ),
        );
      }
    }
    return markSubtreeShadowStatic(root);
  }

  /// Builds Tsuma's delta & harbor water sheet at `y = 0.0` covering all
  /// carved channels, Shrine moat, harbor basin, and SW estuary exit.
  Node buildWaterNode(ShukubaMaterialResolver resolveMaterial) {
    final waterMat = resolveMaterial(ShukubaSurfaceRole.tsumaWater);
    final builder = GeometryBuilder();
    const segsX = 64;
    const segsZ = 56;
    const wMinX = -490.0;
    const wMaxX = 490.0;
    const wMinZ = -390.0;
    const wMaxZ = 360.0;
    const stepX = (wMaxX - wMinX) / segsX;
    const stepZ = (wMaxZ - wMinZ) / segsZ;
    const cols = segsX + 1;
    final upN = Vector3(0, 1, 0);

    for (var iz = 0; iz <= segsZ; iz++) {
      final z = wMinZ + iz * stepZ;
      for (var ix = 0; ix <= segsX; ix++) {
        final x = wMinX + ix * stepX;
        builder
          ..normal(upN)
          ..color(Vector4(1, 1, 1, 1))
          ..texCoord(Vector2(x * 0.025, z * 0.025))
          ..addVertex(Vector3(x, waterSurfaceY, z));
      }
    }

    for (var iz = 0; iz < segsZ; iz++) {
      final r0 = iz * cols;
      final r1 = (iz + 1) * cols;
      for (var ix = 0; ix < segsX; ix++) {
        builder
          ..addTriangle(r0 + ix, r1 + ix, r0 + ix + 1)
          ..addTriangle(r0 + ix + 1, r1 + ix, r1 + ix + 1);
      }
    }

    return Node(
      name: 'tsuma_delta_water',
      mesh: Mesh(builder.build(), waterMat),
    )..shadowCastingMode = ShadowCastingMode.off;
  }

  /// Natural Tripo-generated landscape placements (rocks, pines, blossoms,
  /// willows) at true real-world boat/human scale (`7.5–14 m` trees matching
  /// the `45–55 px` map trees on `scale_ruler_harbor.jpg`), anchored to the
  /// exact natural clusters seen in `ms_01`..`ms_08` with zero buildings.
  static List<TsumaNaturalPlacement> buildBareLandNaturalPlacements(
    double Function(double x, double z) sampleGroundY,
  ) {
    final placements = <TsumaNaturalPlacement>[];
    final rng = math.Random(16030709);

    void addIfValid({
      required String kind,
      required String assetPath,
      required double x,
      required double z,
      required double minY,
      required double maxY,
      required double scale,
      double maxSlope = 0.55,
      double minWaterDist = 3.2,
      double sink = 0.25,
    }) {
      if (x < -390 || x > 390 || z < -300 || z > 340) return;
      final wf = sampleWaterField(x, z);
      if (wf.signedDist < minWaterDist) return;
      if (TsumaCityPlan.isBlockedForFlora(x, z)) return;
      final y = sampleGroundY(x, z);
      if (y < minY || y > maxY) return;
      final gx = sampleGroundY(x + 1.5, z) - y;
      final gz = sampleGroundY(x, z + 1.5) - y;
      final slope = math.sqrt(gx * gx + gz * gz) / 1.5;
      if (slope > maxSlope) return;
      placements.add((
        name: '${kind}_${placements.length}',
        assetPath: assetPath,
        x: x,
        y: y - sink,
        z: z,
        yaw: rng.nextDouble() * math.pi * 2,
        scale: scale,
      ));
    }

    // 1. Hero Tripo Granite Crags at exact rock landmarks from micro-slices
    const heroCragsUV = <(double, double, double, double)>[
      (0.205, 0.830, 22.0, 0.4), // Iconic SW dark crag (`ms_03_sw_river_crag`)
      (0.214, 0.838, 14.0, 2.2),
      (0.558, 0.412, 18.0, 1.1), // Shrine to the Fortunes NW rocky knoll
      (0.614, 0.420, 14.5, 2.7), // Shrine to the Fortunes NE rocky knoll
      (0.732, 0.432, 25.0, 0.8), // Gate of Horizons gorge wall
      (0.688, 0.408, 23.0, 2.1),
      (0.752, 0.775, 18.0, 1.5), // SE dark rocky outcrop below Academy
      (0.950, 0.580, 18.5, 0.6), // Lone eastern standing boulder
      (0.300, 0.335, 24.0, 2.9), // NW waterfall gorge rock
      (0.665, 0.855, 16.5, 1.3), // South-east dockland granite rock
    ];
    for (final c in heroCragsUV) {
      final cx = mapUToX(c.$1);
      final cz = mapVToZ(c.$2);
      final cy = sampleGroundY(cx, cz);
      placements.add((
        name: 'tsuma_crag_${placements.length}',
        assetPath: 'assets/models/tsuma_granite_crag.glb',
        x: cx,
        y: cy - 0.85,
        z: cz,
        yaw: c.$4,
        scale: c.$3,
      ));
    }

    // 2. Sculpted Japanese Black Pines (`tsuma_crag_pine.glb`) —
    // true real-world height `9.5–14.5 m` (matches ~50-65 px trees on PDF).
    const pineGrovesUV = <(double, double, int, double)>[
      (0.165, 0.345, 7, 30.0), // NW snowy foothills behind Magistrate's Estate
      (0.245, 0.315, 6, 30.0),
      (0.455, 0.355, 6, 28.0), // Upper Temple to Amaterasu pine shoulders
      (0.568, 0.420, 6, 24.0), // Shrine to the Fortunes pine crown
      (0.765, 0.485, 6, 28.0), // NE Docks mountain skirt
      (0.865, 0.495, 5, 30.0), // Far-east karst foothills
      (0.088, 0.565, 5, 26.0), // West approach woodland outside Gate of Tsuma
      (0.168, 0.835, 5, 26.0), // SW reeds & crag grove (`ms_03`)
      (0.615, 0.895, 6, 34.0), // South-east pine flats
    ];
    for (final g in pineGrovesUV) {
      final gx = mapUToX(g.$1);
      final gz = mapVToZ(g.$2);
      for (var i = 0; i < g.$3; i++) {
        final ang = rng.nextDouble() * math.pi * 2;
        final rad = math.sqrt(rng.nextDouble()) * g.$4;
        addIfValid(
          kind: 'tsuma_pine',
          assetPath: 'assets/models/tsuma_crag_pine.glb',
          x: gx + math.cos(ang) * rad,
          z: gz + math.sin(ang) * rad,
          minY: 1,
          maxY: 56,
          scale: 9.5 + rng.nextDouble() * 4.8,
          maxSlope: 0.65,
        );
      }
    }

    // Exact open-ground pines on Pagoda Peninsula matching `ms_01`
    const peninsulaPinesUV = <(double, double, double)>[
      (0.324, 0.831, 9.2),
      (0.346, 0.840, 8.6),
      (0.236, 0.854, 10.2),
    ];
    for (final p in peninsulaPinesUV) {
      addIfValid(
        kind: 'tsuma_pine',
        assetPath: 'assets/models/tsuma_crag_pine.glb',
        x: mapUToX(p.$1),
        z: mapVToZ(p.$2),
        minY: 0.6,
        maxY: 10,
        scale: p.$3,
        minWaterDist: 2.2,
      );
    }

    // 3. Red-Blossom Trees (`tsuma_blossom_tree.glb`) matching map blossom
    // zones (`8.0–11.5 m` true scale).
    const blossomGrovesUV = <(double, double, int, double)>[
      (0.095, 0.455, 5, 20.0), // NW rapids red-blossom bank (`ms_02`)
      (0.568, 0.506, 4, 16.0), // Shrine moat south rim pink-blossom cluster
      (0.865, 0.745, 7, 40.0), // Iconic SE cherry grove below Academy
      (0.448, 0.502, 3, 18.0), // Central pagoda garden blossoms
      (0.108, 0.625, 3, 20.0), // West approach south of Gate of Tsuma
    ];
    for (final b in blossomGrovesUV) {
      final bx = mapUToX(b.$1);
      final bz = mapVToZ(b.$2);
      for (var i = 0; i < b.$3; i++) {
        final ang = rng.nextDouble() * math.pi * 2;
        final rad = math.sqrt(rng.nextDouble()) * b.$4;
        addIfValid(
          kind: 'tsuma_blossom',
          assetPath: 'assets/models/tsuma_blossom_tree.glb',
          x: bx + math.cos(ang) * rad,
          z: bz + math.sin(ang) * rad,
          minY: 0.8,
          maxY: 24,
          scale: 8.0 + rng.nextDouble() * 3.4,
          maxSlope: 0.48,
          sink: 0.22,
        );
      }
    }

    // 4. Weeping Willows (`tsuma_river_willow.glb`) at exact willow banks
    // (`7.5–10.0 m` true height matching `45–55 px` on `scale_ruler_harbor`).
    const willowSpotsUV = <(double, double)>[
      (0.352, 0.908), // South Willow-Lined Dockland (`ms_01`!)
      (0.365, 0.902),
      (0.388, 0.928),
      (0.412, 0.916),
      (0.612, 0.680), // East Inner Basin north bank (`ms_07`!)
      (0.628, 0.676),
      (0.146, 0.592), // West River south of Gate of Tsuma bridge
      (0.148, 0.668),
      (0.455, 0.580), // Central Stream banks
      (0.388, 0.648),
      (0.695, 0.520), // East Gorge bank
    ];
    for (final w in willowSpotsUV) {
      addIfValid(
        kind: 'tsuma_willow',
        assetPath: 'assets/models/tsuma_river_willow.glb',
        x: mapUToX(w.$1),
        z: mapVToZ(w.$2),
        minY: 0.5,
        maxY: 6.5,
        scale: 7.5 + rng.nextDouble() * 2.4,
        maxSlope: 0.48,
        minWaterDist: 2,
        sink: w.$1 > 0.55 ? 0.42 : 0.20,
      );
    }

    return placements;
  }

  /// Empty bare-land graph for Phase 1 (blank playable geography).
  static ShukubaGraph buildBareLandGraph() => ShukubaGraph.empty;
}

typedef TsumaNaturalPlacement = ({
  String name,
  String assetPath,
  double x,
  double y,
  double z,
  double yaw,
  double scale,
});
