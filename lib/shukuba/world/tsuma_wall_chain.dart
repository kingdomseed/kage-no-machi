import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart'
    show markSubtreeShadowStatic;
import 'package:vector_math/vector_math.dart';

/// Architectural style for a continuous mitered Edo perimeter wall.
enum TsumaWallStyle {
  /// Estate & Academy *tsujibei* compound wall (`~3.62 m` ridge):
  /// mossy granite plinth, cut coping, vertical *tate-ita* charred-cedar
  /// wainscotting, cream *shikkui* plaster, exposed rafters, and 3D tiles.
  estateTsujibei,

  /// Amaterasu *ishigaki* sanctuary bastion (`~4.54 m` ridge, `1.96 m` plinth):
  /// monumental battered mossy castle *ishigaki*, 6-course alternating
  /// *sangi-zumi* corner quoins, granite coping, recessed barred *renji-koshi*
  /// fortress windows, and heavy concave *kawara* eaves.
  sanctuaryIshigaki,
}

/// High-level polyline definition for a compound wall run (used for both static
/// Tsuma city walls and interactive drag-to-build wall placement).
class TsumaWallRunSpec {
  const new({
    required this.id,
    required this.pointsXZ,
    required this.style,
    this.heightScale = 1.0,
    this.widthScale = 1.0,
  });

  final String id;
  final List<Vector2> pointsXZ;
  final TsumaWallStyle style;
  final double heightScale;
  final double widthScale;
}

/// One level or gently rolling continuous mitered wall flight derived from a
/// [TsumaWallRunSpec], with explicit open-gable vs buried-step end handling.
class TsumaWallFlight {
  const new({
    required this.id,
    required this.style,
    required this.pointsXZ,
    required this.baseY,
    required this.startOpen,
    required this.endOpen,
    this.heightScale = 1.0,
    this.widthScale = 1.0,
    this.lateralOffsetMeters = 0.0,
  });

  final String id;
  final TsumaWallStyle style;
  final List<Vector2> pointsXZ;
  final double baseY;
  final bool startOpen;
  final bool endOpen;
  final double heightScale;
  final double widthScale;
  final double lateralOffsetMeters;
}

/// Accumulated geometry buckets matching the calibrated PBR material palette.
class TsumaWallMeshBuffers {
  new()
    : w1StonePlinth = GeometryBuilder(deduplicate: false),
      w1StoneCoping = GeometryBuilder(deduplicate: false),
      w2CastleIshigaki = GeometryBuilder(deduplicate: false),
      w2StoneQuoinCoping = GeometryBuilder(deduplicate: false),
      charredCedar = GeometryBuilder(deduplicate: false),
      shikkuiPlaster = GeometryBuilder(deduplicate: false),
      kawaraTile = GeometryBuilder(deduplicate: false),
      smoothSlate = GeometryBuilder(deduplicate: false),
      windowShadow = GeometryBuilder(deduplicate: false);

  final GeometryBuilder w1StonePlinth;
  final GeometryBuilder w1StoneCoping;
  final GeometryBuilder w2CastleIshigaki;
  final GeometryBuilder w2StoneQuoinCoping;
  final GeometryBuilder charredCedar;
  final GeometryBuilder shikkuiPlaster;
  final GeometryBuilder kawaraTile;
  final GeometryBuilder smoothSlate;
  final GeometryBuilder windowShadow;

  int get totalVertexCount =>
      w1StonePlinth.vertexCount +
      w1StoneCoping.vertexCount +
      w2CastleIshigaki.vertexCount +
      w2StoneQuoinCoping.vertexCount +
      charredCedar.vertexCount +
      shikkuiPlaster.vertexCount +
      kawaraTile.vertexCount +
      smoothSlate.vertexCount +
      windowShadow.vertexCount;

  int get totalTriangleCount =>
      w1StonePlinth.triangleCount +
      w1StoneCoping.triangleCount +
      w2CastleIshigaki.triangleCount +
      w2StoneQuoinCoping.triangleCount +
      charredCedar.triangleCount +
      shikkuiPlaster.triangleCount +
      kawaraTile.triangleCount +
      smoothSlate.triangleCount +
      windowShadow.triangleCount;
}

/// Calibrated PBR materials backing [TsumaWallMeshBuffers] using Tsuma's
/// seamless 2K hand-painted albedo and normal texture maps.
class TsumaWallMaterialPalette {
  const new({
    required this.w1StonePlinth,
    required this.w1StoneCoping,
    required this.w2CastleIshigaki,
    required this.w2StoneQuoinCoping,
    required this.charredCedar,
    required this.shikkuiPlaster,
    required this.kawaraTile,
    required this.smoothSlate,
    required this.windowShadow,
  });

  final PhysicallyBasedMaterial w1StonePlinth;
  final PhysicallyBasedMaterial w1StoneCoping;
  final PhysicallyBasedMaterial w2CastleIshigaki;
  final PhysicallyBasedMaterial w2StoneQuoinCoping;
  final PhysicallyBasedMaterial charredCedar;
  final PhysicallyBasedMaterial shikkuiPlaster;
  final PhysicallyBasedMaterial kawaraTile;
  final PhysicallyBasedMaterial smoothSlate;
  final PhysicallyBasedMaterial windowShadow;

  static Future<TsumaWallMaterialPalette>? _cachedFuture;

  static Future<TsumaWallMaterialPalette> loadShared() =>
      _cachedFuture ??= _createPalette();

  static Future<TextureSource?> _tryLoadTexture(String assetPath) async {
    try {
      return await loadTexture(assetPath);
    } on Object {
      return null;
    }
  }

  static PhysicallyBasedMaterial _makePbr({
    required TextureSource? albedo,
    required Vector4 baseColorFactor,
    required double roughness,
    TextureSource? normal,
    double normalScale = 1,
  }) {
    final mat =
        PhysicallyBasedMaterial(baseColorTexture: albedo, normalTexture: normal)
          ..baseColorFactor = baseColorFactor
          ..metallicFactor = 0
          ..roughnessFactor = roughness;
    if (normal != null) {
      mat.normalScale = normalScale;
    }
    return mat;
  }

  static Future<TsumaWallMaterialPalette> _createPalette() async {
    final results = await Future.wait([
      _tryLoadTexture('assets/textures/ishigaki_stone.png'),
      _tryLoadTexture('assets/textures/ishigaki_stone_normal.png'),
      _tryLoadTexture('assets/textures/castle_ishigaki.png'),
      _tryLoadTexture('assets/textures/castle_ishigaki_normal.png'),
      _tryLoadTexture('assets/textures/cedar_timber.png'),
      _tryLoadTexture('assets/textures/cedar_timber_normal.png'),
      _tryLoadTexture('assets/textures/shikkui_plaster.png'),
      _tryLoadTexture('assets/textures/shikkui_plaster_normal.png'),
      _tryLoadTexture('assets/textures/kawara_tile.png'),
      _tryLoadTexture('assets/textures/kawara_tile_normal.png'),
    ]);

    final ishigakiAlb = results[0];
    final ishigakiNrm = results[1];
    final castleAlb = results[2];
    final castleNrm = results[3];
    final cedarAlb = results[4];
    final cedarNrm = results[5];
    final shikkuiAlb = results[6];
    final shikkuiNrm = results[7];
    final kawaraAlb = results[8];
    final kawaraNrm = results[9];

    return TsumaWallMaterialPalette(
      w1StonePlinth: _makePbr(
        albedo: ishigakiAlb,
        normal: ishigakiNrm,
        baseColorFactor: Vector4(0.84, 0.79, 0.71, 1),
        roughness: 0.88,
        normalScale: 1.05,
      ),
      w1StoneCoping: _makePbr(
        albedo: castleAlb,
        normal: castleNrm,
        baseColorFactor: Vector4(0.86, 0.80, 0.70, 1),
        roughness: 0.84,
        normalScale: 0.75,
      ),
      w2CastleIshigaki: _makePbr(
        albedo: castleAlb,
        normal: castleNrm,
        baseColorFactor: Vector4(1, 0.89, 0.69, 1),
        roughness: 0.88,
        normalScale: 1.10,
      ),
      w2StoneQuoinCoping: _makePbr(
        albedo: castleAlb,
        normal: castleNrm,
        baseColorFactor: Vector4(0.80, 0.76, 0.68, 1),
        roughness: 0.84,
        normalScale: 0.90,
      ),
      charredCedar: _makePbr(
        albedo: cedarAlb,
        normal: cedarNrm,
        baseColorFactor: Vector4(0.22, 0.18, 0.16, 1),
        roughness: 0.78,
        normalScale: 0.90,
      ),
      shikkuiPlaster: _makePbr(
        albedo: shikkuiAlb,
        normal: shikkuiNrm,
        baseColorFactor: Vector4(0.94, 0.89, 0.78, 1),
        roughness: 0.86,
        normalScale: 0.55,
      ),
      kawaraTile: _makePbr(
        albedo: kawaraAlb,
        normal: kawaraNrm,
        baseColorFactor: Vector4(0.56, 0.68, 0.88, 1),
        roughness: 0.52,
        normalScale: 1.05,
      ),
      smoothSlate: _makePbr(
        albedo: shikkuiAlb,
        normal: shikkuiNrm,
        baseColorFactor: Vector4(0.052, 0.082, 0.138, 1),
        roughness: 0.44,
        normalScale: 0.28,
      ),
      windowShadow: _makePbr(
        albedo: null,
        baseColorFactor: Vector4(0.025, 0.022, 0.020, 1),
        roughness: 0.95,
      ),
    );
  }
}

/// Moss-free interior stone UV patches inside `castle_ishigaki.png`
/// in glTF top-down texture coordinates (`v = 0` top, `v = 1` bottom).
const List<(double, double, double, double)> _kGraniteQuoinPatches = [
  (0.73, 0.17, 0.91, 0.30),
  (0.27, 0.44, 0.45, 0.57),
  (0.73, 0.43, 0.90, 0.56),
  (0.45, 0.65, 0.62, 0.77),
  (0.46, 0.04, 0.65, 0.14),
];

/// Plans continuous mitered wall flights from a planar XZ polyline, splitting
/// into overlapping *dan-chigai* terrace steps only where terrain slope exceeds
/// threshold while keeping level corners continuously mitered.
List<TsumaWallFlight> planMiteredWallFlights({
  required TsumaWallRunSpec run,
  required double Function(double x, double z) sampleGroundY,
}) {
  if (run.pointsXZ.length < 2) {
    return const [];
  }

  final isW2 = run.style == TsumaWallStyle.sanctuaryIshigaki;
  final maxDelta = isW2 ? 0.90 : 0.55;
  final minStepLen = isW2 ? 9.0 : 7.0;

  // 1. Subdivide long sloping edges wherever terrain delta exceeds maxDelta.
  final subdivided = <Vector2>[Vector2.copy(run.pointsXZ.first)];
  for (var i = 0; i < run.pointsXZ.length - 1; i++) {
    final a = run.pointsXZ[i];
    final b = run.pointsXZ[i + 1];
    final d = b - a;
    final len = d.length;
    if (len < 1e-4) {
      continue;
    }
    var sStart = 0.0;
    var minY = sampleGroundY(a.x, a.y);
    var maxY = minY;
    const step = 2.0;
    for (var s = step; s < len - 0.5; s += step) {
      final t = s / len;
      final p = a + d * t;
      final y = sampleGroundY(p.x, p.y);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
      if (maxY - minY > maxDelta &&
          (s - sStart) >= minStepLen &&
          (len - s) >= minStepLen) {
        subdivided.add(p);
        sStart = s;
        minY = y;
        maxY = y;
      }
    }
    subdivided.add(Vector2.copy(b));
  }

  if (subdivided.length < 2) {
    return const [];
  }

  // Sample ground min/max along each edge.
  final edgeCount = subdivided.length - 1;
  final edgeMinY = List<double>.filled(edgeCount, 0);
  final edgeMaxY = List<double>.filled(edgeCount, 0);
  for (var e = 0; e < edgeCount; e++) {
    final a = subdivided[e];
    final b = subdivided[e + 1];
    var lo = double.infinity;
    var hi = -double.infinity;
    const samples = 6;
    for (var s = 0; s <= samples; s++) {
      final p = a + (b - a) * (s / samples);
      final y = sampleGroundY(p.x, p.y);
      lo = math.min(lo, y);
      hi = math.max(hi, y);
    }
    edgeMinY[e] = lo;
    edgeMaxY[e] = hi;
  }

  // 2. Group consecutive edges with combined terrain delta <= maxDelta into
  // continuous mitered flights.
  final rawFlights = <({List<Vector2> pts, double baseY})>[];
  var gStart = 0;
  var gMin = edgeMinY[0];
  var gMax = edgeMaxY[0];
  for (var e = 1; e < edgeCount; e++) {
    final nextMin = math.min(gMin, edgeMinY[e]);
    final nextMax = math.max(gMax, edgeMaxY[e]);
    if (nextMax - nextMin <= maxDelta) {
      gMin = nextMin;
      gMax = nextMax;
    } else {
      rawFlights.add((
        pts: [for (var k = gStart; k <= e; k++) Vector2.copy(subdivided[k])],
        baseY: gMax - 0.06,
      ));
      gStart = e;
      gMin = edgeMinY[e];
      gMax = edgeMaxY[e];
    }
  }
  rawFlights.add((
    pts: [
      for (var k = gStart; k <= edgeCount; k++) Vector2.copy(subdivided[k]),
    ],
    baseY: gMax - 0.06,
  ));

  // 3. Resolve dan-chigai stepped junctions cleanly at pStep with zero
  // overlapping tuck on straight runs (angled bends still wrap cornerCover).
  final nFlights = rawFlights.length;
  final ptsPerFlight = [
    for (final f in rawFlights) [for (final p in f.pts) Vector2.copy(p)],
  ];
  final startOpen = List<bool>.filled(nFlights, true);
  final endOpen = List<bool>.filled(nFlights, true);
  final cornerCover = (isW2 ? 0.78 : 0.55) * run.widthScale;

  for (var i = 0; i < nFlights - 1; i++) {
    final ptsA = ptsPerFlight[i];
    final ptsB = ptsPerFlight[i + 1];
    final tIn = (ptsA.last - ptsA[ptsA.length - 2]).normalized();
    final tOut = (ptsB[1] - ptsB.first).normalized();
    final dot = tIn.dot(tOut).clamp(-1.0, 1.0);
    final angleRad = math.acos(dot);
    final angledStep = angleRad > (15.0 * math.pi / 180.0);

    if (rawFlights[i + 1].baseY > rawFlights[i].baseY) {
      // Stepping UP: lower flight i abuts higher flight i+1 cleanly at pStep.
      endOpen[i] = false;
      startOpen[i + 1] = true;
      if (angledStep) {
        ptsB.first -= tOut * cornerCover;
      }
    } else {
      // Stepping DOWN: lower flight i+1 abuts higher flight i cleanly at pStep.
      endOpen[i] = true;
      if (angledStep) {
        ptsA.last += tIn * cornerCover;
      }
      startOpen[i + 1] = false;
    }
  }

  return [
    for (var i = 0; i < nFlights; i++)
      TsumaWallFlight(
        id: '${run.id}_f$i',
        style: run.style,
        pointsXZ: ptsPerFlight[i],
        baseY: rawFlights[i].baseY,
        startOpen: startOpen[i],
        endOpen: endOpen[i],
        heightScale: run.heightScale,
        widthScale: run.widthScale,
        lateralOffsetMeters: 0,
      ),
  ];
}

/// Generates continuous mitered geometry for all [runs]
/// mounted inside a shadow-static container [Node].
Future<Node> buildMiteredWallsNode({
  required List<TsumaWallRunSpec> runs,
  required double Function(double x, double z) sampleGroundY,
  TsumaWallMaterialPalette? palette,
}) async {
  final buffers = TsumaWallMeshBuffers();
  for (final run in runs) {
    final flights = planMiteredWallFlights(
      run: run,
      sampleGroundY: sampleGroundY,
    );
    for (final flight in flights) {
      appendMiteredWallFlight(buffers, flight);
    }
  }

  final mat = palette ?? await TsumaWallMaterialPalette.loadShared();
  final root = Node(name: 'tsuma_g07_mitered_walls');

  void addBucket(String name, GeometryBuilder builder, Material material) {
    if (builder.vertexCount == 0 || builder.triangleCount == 0) {
      return;
    }
    root.add(Node(name: name, mesh: Mesh(builder.build(), material)));
  }

  addBucket(
    'tsuma_g07_w1_stone_plinth',
    buffers.w1StonePlinth,
    mat.w1StonePlinth,
  );
  addBucket(
    'tsuma_g07_w1_stone_coping',
    buffers.w1StoneCoping,
    mat.w1StoneCoping,
  );
  addBucket(
    'tsuma_g07_w2_ishigaki',
    buffers.w2CastleIshigaki,
    mat.w2CastleIshigaki,
  );
  addBucket(
    'tsuma_g07_w2_quoins_coping',
    buffers.w2StoneQuoinCoping,
    mat.w2StoneQuoinCoping,
  );
  addBucket('tsuma_g07_charred_cedar', buffers.charredCedar, mat.charredCedar);
  addBucket(
    'tsuma_g07_shikkui_plaster',
    buffers.shikkuiPlaster,
    mat.shikkuiPlaster,
  );
  addBucket('tsuma_g07_kawara_tile', buffers.kawaraTile, mat.kawaraTile);
  addBucket('tsuma_g07_smooth_slate', buffers.smoothSlate, mat.smoothSlate);
  addBucket('tsuma_g07_window_shadow', buffers.windowShadow, mat.windowShadow);

  return markSubtreeShadowStatic(root);
}

/// Appends one continuous mitered [flight] directly into [buffers].
void appendMiteredWallFlight(
  TsumaWallMeshBuffers buffers,
  TsumaWallFlight flight,
) {
  if (flight.pointsXZ.length < 2) {
    return;
  }

  // Deduplicate accidental near-zero segments while keeping flight endpoints.
  final cleanPts = <Vector2>[Vector2.copy(flight.pointsXZ.first)];
  for (var i = 1; i < flight.pointsXZ.length; i++) {
    if ((flight.pointsXZ[i] - cleanPts.last).length > 0.05) {
      cleanPts.add(Vector2.copy(flight.pointsXZ[i]));
    }
  }
  if (cleanPts.length < 2) {
    return;
  }

  final rawGeom = _computePolylineMetrics(cleanPts);
  final pts = [
    for (var i = 0; i < cleanPts.length; i++)
      cleanPts[i] + rawGeom.miters[i] * flight.lateralOffsetMeters,
  ];
  final geom = _computePolylineMetrics(pts);

  if (flight.style == TsumaWallStyle.estateTsujibei) {
    _appendEstateTsujibeiFlight(buffers, flight, pts, geom);
  } else {
    _appendSanctuaryIshigakiFlight(buffers, flight, pts, geom);
  }
}

// ---------------------------------------------------------------------------
// KIT W1: ESTATE TSUJIBEI CONTINUOUS MITERED WALL
// ---------------------------------------------------------------------------
void _appendEstateTsujibeiFlight(
  TsumaWallMeshBuffers b,
  TsumaWallFlight flight,
  List<Vector2> pts,
  _PolylineMetrics geom,
) {
  final nPts = pts.length;
  final baseY = flight.baseY;
  final hs = flight.heightScale;
  final ws = flight.widthScale;
  double dy(double z) => baseY + (z > 0 ? z * hs : z);

  // 1. Full-depth battered mossy granite plinth (-2.80 .. +0.64 m)
  final stoneProf = <(double, double)>[
    (-0.56 * ws, dy(-2.80)),
    (0.56 * ws, dy(-2.80)),
    (0.48 * ws, dy(0.64)),
    (-0.48 * ws, dy(0.64)),
  ];
  _addSweptClosedStrip(
    b.w1StonePlinth,
    pts,
    geom,
    stoneProf,
    uScale: 0.45,
    vScale: 0.45,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 2. Cut granite water-table coping (+0.64 .. +0.74 m), subdivided per slab
  final copingProf = <(double, double)>[
    (-0.53 * ws, dy(0.64)),
    (0.53 * ws, dy(0.64)),
    (0.51 * ws, dy(0.71)),
    (0.46 * ws, dy(0.74)),
    (-0.46 * ws, dy(0.74)),
    (-0.51 * ws, dy(0.71)),
  ];
  _addSweptClosedStrip(
    b.w1StoneCoping,
    pts,
    geom,
    copingProf,
    slabPatches: _kGraniteQuoinPatches,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // Inset trim/wainscot sweeps by +0.025 m ONLY on open ends so they sit
  // inside corner/end hashira posts, while keeping closed abutting ends flush.
  final trimPts = _insetOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.025 : 0.0,
    flight.endOpen ? 0.025 : 0.0,
  );
  final trimGeom = _computePolylineMetrics(trimPts);

  // 3. Charred-cedar lower tate-ita wainscotting
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.44 * ws, dy(0.742)),
      (0.44 * ws, dy(0.742)),
      (0.44 * ws, dy(0.86)),
      (-0.44 * ws, dy(0.86)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.40 * ws, dy(0.86)),
      (0.40 * ws, dy(0.86)),
      (0.40 * ws, dy(1.44)),
      (-0.40 * ws, dy(1.44)),
    ],
    uScale: 0.80,
    vScale: 0.80,
    swapUv: true,
    capStart: false,
    capEnd: false,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.46 * ws, dy(1.43)),
      (0.46 * ws, dy(1.43)),
      (0.46 * ws, dy(1.49)),
      (0.42 * ws, dy(1.53)),
      (-0.42 * ws, dy(1.53)),
      (-0.46 * ws, dy(1.49)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  // 4. Shikkui plaster core + gable peak + mid tie beam + top plate
  _addSweptClosedStrip(
    b.shikkuiPlaster,
    pts,
    geom,
    [
      (-0.37 * ws, dy(1.535)),
      (0.37 * ws, dy(1.535)),
      (0.37 * ws, dy(2.74)),
      (0.00, dy(3.28)),
      (-0.37 * ws, dy(2.74)),
    ],
    uScale: 0.34,
    vScale: 0.34,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.41 * ws, dy(2.40)),
      (0.41 * ws, dy(2.40)),
      (0.41 * ws, dy(2.50)),
      (-0.41 * ws, dy(2.50)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.43 * ws, dy(2.66)),
      (0.43 * ws, dy(2.66)),
      (0.43 * ws, dy(2.78)),
      (-0.43 * ws, dy(2.78)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  // Corner & open-end hashira posts (vertical grain, angle-invariant corners)
  _emitCornerAndEndPosts(
    b.charredCedar,
    pts: pts,
    geom: geom,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    postCenterY: dy(1.74),
    postHeight: 1.98 * hs,
    postSize: 0.16,
    cornerPlasterHalfW: 0.37 * ws,
    lowerEndSealCenterY: dy(1.135),
    lowerEndSealHeight: 0.78 * hs,
    lowerEndSealWidth: 0.78 * ws,
  );

  // 5. Concave kawara roof + soffit fascia + stepped mune ridge
  final fasciaPts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.165 : 0.0,
    flight.endOpen ? 0.165 : 0.0,
  );
  final roofPts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.235 : 0.0,
    flight.endOpen ? 0.235 : 0.0,
  );
  final munePts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.270 : 0.0,
    flight.endOpen ? 0.270 : 0.0,
  );

  _addSweptClosedStrip(
    b.charredCedar,
    fasciaPts,
    _computePolylineMetrics(fasciaPts),
    [
      (-0.95 * ws, dy(2.73)),
      (-0.65 * ws, dy(2.87)),
      (-0.36 * ws, dy(3.04)),
      (0.00, dy(3.34)),
      (0.36 * ws, dy(3.04)),
      (0.65 * ws, dy(2.87)),
      (0.95 * ws, dy(2.73)),
      (0.96 * ws, dy(2.79)),
      (0.65 * ws, dy(2.94)),
      (0.34 * ws, dy(3.15)),
      (0.00, dy(3.39)),
      (-0.34 * ws, dy(3.15)),
      (-0.65 * ws, dy(2.94)),
      (-0.96 * ws, dy(2.79)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    concavePairs: 6,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  _addSweptClosedStrip(
    b.kawaraTile,
    roofPts,
    _computePolylineMetrics(roofPts),
    [
      (-0.98 * ws, dy(2.81)),
      (-0.66 * ws, dy(2.96)),
      (-0.34 * ws, dy(3.18)),
      (0.00, dy(3.43)),
      (0.34 * ws, dy(3.18)),
      (0.66 * ws, dy(2.96)),
      (0.98 * ws, dy(2.81)),
      (0.98 * ws, dy(2.86)),
      (0.66 * ws, dy(3.01)),
      (0.34 * ws, dy(3.23)),
      (0.00, dy(3.47)),
      (-0.34 * ws, dy(3.23)),
      (-0.66 * ws, dy(3.01)),
      (-0.98 * ws, dy(2.86)),
    ],
    uScale: 0.45,
    vScale: 0.75,
    concavePairs: 6,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  _addSweptClosedStrip(
    b.smoothSlate,
    munePts,
    _computePolylineMetrics(munePts),
    [
      (-0.115 * ws, dy(3.45)),
      (0.115 * ws, dy(3.45)),
      (0.108 * ws, dy(3.52)),
      (0.088 * ws, dy(3.535)),
      (0.078 * ws, dy(3.56)),
      (0.056 * ws, dy(3.60)),
      (0.00, dy(3.622)),
      (-0.056 * ws, dy(3.60)),
      (-0.078 * ws, dy(3.56)),
      (-0.088 * ws, dy(3.535)),
      (-0.108 * ws, dy(3.52)),
    ],
    uScale: 0.60,
    vScale: 0.60,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  double slopeZ(double w) =>
      _lerpPiecewise(w, const [
        (0.06, 3.458),
        (0.35, 3.230),
        (0.67, 3.015),
        (1.00, 2.852),
      ]) *
      hs;

  final ribProf = <(double, double)>[
    (-0.036 * ws, -0.005),
    (-0.020 * ws, 0.028 * hs),
    (0.020 * ws, 0.028 * hs),
    (0.036 * ws, -0.005),
  ];

  // 6. Segment bay posts, wainscot battens, exposed taruki rafters & 3D tiles
  for (var k = 0; k < nPts - 1; k++) {
    final p0 = pts[k];
    final tk = geom.tangents[k];
    final nk = geom.normals[k];
    final L = geom.segLengths[k];
    final t3 = Vector3(tk.x, 0, tk.y);
    final n3 = Vector3(nk.x, 0, nk.y);
    final up3 = Vector3(0, 1, 0);

    final (pLo, pHi) = _safeSBounds(pts, geom, k, 0.44 * ws, 0.35);
    if (pHi > pLo + 0.5) {
      final nBays = math.max(1, ((pHi - pLo) / 2.6).round());
      for (var bi = 1; bi < nBays; bi++) {
        final s = pLo + (pHi - pLo) * (bi / nBays);
        final pos = p0 + tk * s;
        _addOrientedBox(
          b.charredCedar,
          center: Vector3(pos.x, dy(2.10), pos.y),
          xAxis: t3,
          yAxis: up3,
          zAxis: n3,
          sx: 0.16,
          sy: 1.24 * hs,
          sz: 0.84 * ws,
          uvScale: 0.55,
          verticalGrain: true,
        );
      }
    }

    for (final side in const [-1.0, 1.0]) {
      final (bLo, bHi) = _safeSBounds(pts, geom, k, side * 0.42 * ws, 0.22);
      if (bHi > bLo + 0.3) {
        final cnt = math.max(2, ((bHi - bLo) / 0.48).floor());
        for (var ib = 0; ib <= cnt; ib++) {
          final s = bLo + (bHi - bLo) * (ib / cnt);
          final pos = p0 + tk * s + nk * (side * 0.412 * ws);
          _addOrientedBox(
            b.charredCedar,
            center: Vector3(pos.x, dy(1.15), pos.y),
            xAxis: t3,
            yAxis: up3,
            zAxis: n3,
            sx: 0.042,
            sy: 0.58 * hs,
            sz: 0.028,
            uvScale: 0.75,
            verticalGrain: true,
          );
        }
      }

      var sMin = (k == 0 && flight.startOpen) ? -0.14 : 0.0;
      if (k > 0) {
        final alpha = side * geom.miters[k].dot(tk);
        if (alpha < -1e-4) sMin = math.min(sMin, 1.00 * alpha * ws);
      }
      var sMax = (k == nPts - 2 && flight.endOpen) ? (L + 0.14) : L;
      if (k + 1 < nPts - 1) {
        final beta = side * geom.miters[k + 1].dot(tk);
        if (beta > 1e-4) sMax = math.max(sMax, L + 1.00 * beta * ws);
      }

      // Exposed taruki rafters (0.48 m pitch)
      final irStart = ((sMin + 0.08) / 0.48).ceil();
      final irEnd = ((sMax - 0.08) / 0.48).floor();
      for (var ir = irStart; ir <= irEnd; ir++) {
        final s = ir * 0.48;
        final rng = _hipClippedWRange(
          geom,
          k,
          side,
          s,
          wLoCap: 0.38,
          wHiCap: 0.93,
          clearance: 0.06,
          startOpen: flight.startOpen,
          endOpen: flight.endOpen,
          nPts: nPts,
          openEndExtend: 0.14,
        );
        if (rng == null) continue;
        final (rw0, rw1) = rng;
        final pStart = Vector3(
          p0.x + tk.x * s + nk.x * (side * rw0 * ws),
          baseY + slopeZ(rw0) - 0.10 * hs,
          p0.y + tk.y * s + nk.y * (side * rw0 * ws),
        );
        final pEnd = Vector3(
          p0.x + tk.x * s + nk.x * (side * rw1 * ws),
          baseY + slopeZ(rw1) - 0.10 * hs,
          p0.y + tk.y * s + nk.y * (side * rw1 * ws),
        );
        final rvec = pEnd - pStart;
        final rlen = rvec.length;
        if (rlen < 0.15) continue;
        final rdir = rvec / rlen;
        var rperp = rdir.cross(t3).normalized();
        if (rperp.y < 0) rperp = -rperp;
        _addOrientedBox(
          b.charredCedar,
          center: (pStart + pEnd) * 0.5,
          xAxis: t3,
          yAxis: rperp,
          zAxis: rdir,
          sx: 0.058,
          sy: 0.068,
          sz: rlen,
          uvScale: 0.65,
        );
      }

      // Hip-clipped 3D marugawara ribs + eave drums (0.34 m pitch)
      final itStart = ((sMin + 0.06) / 0.34).ceil();
      final itEnd = ((sMax - 0.06) / 0.34).floor();
      for (var it = itStart; it <= itEnd; it++) {
        final s = it * 0.34;
        final rng = _hipClippedWRange(
          geom,
          k,
          side,
          s,
          wLoCap: 0.06,
          wHiCap: 1,
          clearance: 0.065,
          startOpen: flight.startOpen,
          endOpen: flight.endOpen,
          nPts: nPts,
          openEndExtend: 0.14,
        );
        if (rng == null) continue;
        final (rw0, rw1) = rng;
        final knots = <double>[
          rw0,
          for (final wk in const [0.35, 0.67])
            if (wk > rw0 + 0.04 && wk < rw1 - 0.04) wk,
          rw1,
        ];
        final baseXZ = p0 + tk * s;
        final pts3 = [
          for (final wk in knots)
            Vector3(
              baseXZ.x + nk.x * (side * wk * ws),
              baseY + slopeZ(wk),
              baseXZ.y + nk.y * (side * wk * ws),
            ),
        ];
        _addSweptTube3D(
          b.kawaraTile,
          pts3,
          ribProf,
          uScale: 0.6,
          vScale: 0.6,
          closedLoop: false,
        );

        if (rw1 >= 0.985) {
          final eaveT = (pts3.last - pts3[pts3.length - 2]).normalized();
          final eaveP = pts3.last + Vector3(0, 0.008, 0);
          _addCylinderSegment(
            b.smoothSlate,
            eaveP + eaveT * 0.002,
            eaveP + eaveT * 0.042,
            radius: 0.044,
            sides: 6,
          );
        }
      }
    }
  }

  // 7. Outer corner diagonal hip ridges (kudari-mune) + crescent onigawara
  final hipProf = <(double, double)>[
    (-0.082 * ws, -0.025),
    (0.082 * ws, -0.025),
    (0.072 * ws, 0.048 * hs),
    (0.000, 0.096 * hs),
    (-0.072 * ws, 0.048 * hs),
  ];
  for (var i = 1; i < nPts - 1; i++) {
    final p = pts[i];
    final m = geom.miters[i];
    final outSign = geom.turnSigns[i];
    final outHipXZ = (m * outSign).normalized();
    final ridgeP = Vector3(p.x, dy(3.56), p.y);
    final eaveP = Vector3(
      p.x + outSign * m.x * 1.00 * ws,
      dy(2.90),
      p.y + outSign * m.y * 1.00 * ws,
    );
    final mid1 = _lerpVec3(ridgeP, eaveP, 0.33) + Vector3(0, -0.045 * hs, 0);
    final mid2 = _lerpVec3(ridgeP, eaveP, 0.66) + Vector3(0, -0.040 * hs, 0);
    _addSweptTube3D(
      b.smoothSlate,
      [ridgeP, mid1, mid2, eaveP],
      hipProf,
      uScale: 0.6,
      vScale: 0.6,
    );
    _addCylinderSegment(
      b.smoothSlate,
      eaveP - (eaveP - ridgeP).normalized() * 0.04 + Vector3(0, 0.025, 0),
      eaveP + (eaveP - ridgeP).normalized() * 0.08 + Vector3(0, 0.055, 0),
      radius: 0.058,
      sides: 8,
    );
    _addOnigawara(
      b.smoothSlate,
      Vector3(p.x, dy(3.56), p.y),
      outHipXZ,
      scale: 1.08,
    );
  }

  // 8. Closed overhanging gables (hafu, king-post, crescent onigawaras)
  void emitGable(Vector2 pWall, Vector2 tOut, Vector2 nDir) {
    final pGable = pWall + tOut * 0.245;
    final t3 = Vector3(tOut.x, 0, tOut.y);
    final n3 = Vector3(nDir.x, 0, nDir.y);
    final up3 = Vector3(0, 1, 0);

    _addOnigawara(
      b.smoothSlate,
      Vector3(pWall.x + tOut.x * 0.26, dy(3.52), pWall.y + tOut.y * 0.26),
      tOut,
      scale: 1,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.13,
        dy(2.74),
        pWall.y + tOut.y * 0.13,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.12,
      sy: 0.12 * hs,
      sz: 0.88 * ws,
      uvScale: 0.65,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.13,
        dy(3.05),
        pWall.y + tOut.y * 0.13,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.12,
      sy: 0.54 * hs,
      sz: 0.11 * ws,
      uvScale: 0.65,
      verticalGrain: true,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.14,
        dy(3.34),
        pWall.y + tOut.y * 0.14,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.14,
      sy: 0.13 * hs,
      sz: 0.13 * ws,
      uvScale: 0.65,
    );

    for (final side in const [-1.0, 1.0]) {
      final top = Vector3(pGable.x, dy(3.38), pGable.y);
      final bot = Vector3(
        pGable.x + nDir.x * side * 0.98 * ws,
        dy(2.76),
        pGable.y + nDir.y * side * 0.98 * ws,
      );
      final dSlope = (bot - top).normalized();
      var upB = t3.cross(dSlope).normalized();
      if (upB.y < 0) upB = -upB;
      _addOrientedBox(
        b.charredCedar,
        center: (top + bot) * 0.5,
        xAxis: t3,
        yAxis: upB,
        zAxis: dSlope,
        sx: 0.065,
        sy: 0.115,
        sz: (bot - top).length + 0.04,
        uvScale: 0.65,
      );
    }
  }

  if (flight.startOpen) {
    emitGable(pts.first, -geom.tangents.first, geom.normals.first);
  }
  if (flight.endOpen) {
    emitGable(pts.last, geom.tangents.last, geom.normals.last);
  }
}

// ---------------------------------------------------------------------------
// KIT W2: AMATERASU ISHIGAKI SANCTUARY BASTION
// ---------------------------------------------------------------------------
void _appendSanctuaryIshigakiFlight(
  TsumaWallMeshBuffers b,
  TsumaWallFlight flight,
  List<Vector2> pts,
  _PolylineMetrics geom,
) {
  final nPts = pts.length;
  final baseY = flight.baseY;
  final hs = flight.heightScale;
  final ws = flight.widthScale;
  double dy(double z) => baseY + (z > 0 ? z * hs : z);

  double ishigakiHalfW(double dz) =>
      _lerpPiecewise(dz, const [
        (-3.80, 1.45),
        (0.00, 0.98),
        (1.08, 0.81),
        (2.16, 0.69),
      ]) *
      ws;

  // 1. Monumental full-depth battered ishigaki rampart (-3.80 .. +2.16 m)
  _addSweptClosedStrip(
    b.w2CastleIshigaki,
    pts,
    geom,
    [
      (-1.45 * ws, dy(-3.80)),
      (1.45 * ws, dy(-3.80)),
      (0.98 * ws, dy(0)),
      (0.81 * ws, dy(1.08)),
      (0.69 * ws, dy(2.16)),
      (-0.69 * ws, dy(2.16)),
      (-0.81 * ws, dy(1.08)),
      (-0.98 * ws, dy(0)),
    ],
    uScale: 0.40,
    vScale: 0.40,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 2. 14 cm dressed granite coping (+2.16 .. +2.30 m) with granite slabs
  _addSweptClosedStrip(
    b.w2StoneQuoinCoping,
    pts,
    geom,
    [
      (-0.76 * ws, dy(2.16)),
      (0.76 * ws, dy(2.16)),
      (0.75 * ws, dy(2.25)),
      (0.66 * ws, dy(2.30)),
      (-0.66 * ws, dy(2.30)),
      (-0.75 * ws, dy(2.25)),
    ],
    slabPatches: _kGraniteQuoinPatches,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  final trimPts = _insetOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.025 : 0.0,
    flight.endOpen ? 0.025 : 0.0,
  );
  final trimGeom = _computePolylineMetrics(trimPts);

  // 3. Fortified shikkui parapet & heavy cedar framing (+2.30 .. +3.58 m)
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.54 * ws, dy(2.302)),
      (0.54 * ws, dy(2.302)),
      (0.54 * ws, dy(2.48)),
      (-0.54 * ws, dy(2.48)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addSweptClosedStrip(
    b.shikkuiPlaster,
    pts,
    geom,
    [
      (-0.46 * ws, dy(2.485)),
      (0.46 * ws, dy(2.485)),
      (0.46 * ws, dy(3.54)),
      (0.00, dy(4.12)),
      (-0.46 * ws, dy(3.54)),
    ],
    uScale: 0.34,
    vScale: 0.34,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.50 * ws, dy(3.20)),
      (0.50 * ws, dy(3.20)),
      (0.50 * ws, dy(3.31)),
      (-0.50 * ws, dy(3.31)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addSweptClosedStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    [
      (-0.52 * ws, dy(3.44)),
      (0.52 * ws, dy(3.44)),
      (0.52 * ws, dy(3.58)),
      (-0.52 * ws, dy(3.58)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  _emitCornerAndEndPosts(
    b.charredCedar,
    pts: pts,
    geom: geom,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    postCenterY: dy(2.96),
    postHeight: 1.24 * hs,
    postSize: 0.18,
    cornerPlasterHalfW: 0.46 * ws,
    lowerEndSealCenterY: dy(2.390),
    lowerEndSealHeight: 0.174 * hs,
    lowerEndSealWidth: 0.96 * ws,
  );

  // 4. 6-course alternating sangi-zumi granite quoins at outer convex corners
  for (var i = 1; i < nPts - 1; i++) {
    final p = pts[i];
    final tIn = geom.tangents[i - 1];
    final tOut = geom.tangents[i];
    final lenIn = geom.segLengths[i - 1];
    final lenOut = geom.segLengths[i];
    final outSign = geom.turnSigns[i];
    final mOut = geom.miters[i] * outSign;
    final nInOut = geom.normals[i - 1] * outSign;
    final nOutOut = geom.normals[i] * outSign;

    for (var c = 0; c < 6; c++) {
      final dzBot = -0.36 + c * 0.42 + 0.015;
      final dzTop = math.min(2.15, -0.36 + (c + 1) * 0.42 - 0.015);
      final rawLIn = c.isEven ? 0.94 : 0.48;
      final rawLOut = c.isEven ? 0.48 : 0.94;
      final lIn = math.min(rawLIn, 0.35 * lenIn);
      final lOut = math.min(rawLOut, 0.35 * lenOut);

      final wbExt = ishigakiHalfW(dzBot) + 0.056 * ws;
      final wbBur = ishigakiHalfW(dzBot) - 0.34 * ws;
      final wtExt = ishigakiHalfW(dzTop) + 0.056 * ws;
      final wtBur = ishigakiHalfW(dzTop) - 0.34 * ws;

      final patchA =
          _kGraniteQuoinPatches[(c + i) % _kGraniteQuoinPatches.length];
      final patchB =
          _kGraniteQuoinPatches[(c + i + 2) % _kGraniteQuoinPatches.length];

      final q0b = p + mOut * wbExt;
      final q3b = p + mOut * wbBur;
      final q1b = p - tIn * lIn + nInOut * wbExt;
      final q2b = p - tIn * lIn + nInOut * wbBur;
      final q0t = p + mOut * wtExt;
      final q3t = p + mOut * wtBur;
      final q1t = p - tIn * lIn + nInOut * wtExt;
      final q2t = p - tIn * lIn + nInOut * wtBur;
      _addBatteredQuadPrism(
        b.w2StoneQuoinCoping,
        botXZ: [q0b, q1b, q2b, q3b],
        topXZ: [q0t, q1t, q2t, q3t],
        yBot: dy(dzBot),
        yTop: dy(dzTop),
        uvBox: patchA,
      );

      final q5b = p + tOut * lOut + nOutOut * wbExt;
      final q4b = p + tOut * lOut + nOutOut * wbBur;
      final q5t = p + tOut * lOut + nOutOut * wtExt;
      final q4t = p + tOut * lOut + nOutOut * wtBur;
      _addBatteredQuadPrism(
        b.w2StoneQuoinCoping,
        botXZ: [q0b, q3b, q4b, q5b],
        topXZ: [q0t, q3t, q4t, q5t],
        yBot: dy(dzBot),
        yTop: dy(dzTop),
        uvBox: patchB,
      );
    }
  }

  // 5. Heavy concave kawara bastion roof (+-1.18 m eaves, +0.26 m gable)
  final fasciaPts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.190 : 0.0,
    flight.endOpen ? 0.190 : 0.0,
  );
  final roofPts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.265 : 0.0,
    flight.endOpen ? 0.265 : 0.0,
  );
  final munePts = _extendOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.300 : 0.0,
    flight.endOpen ? 0.300 : 0.0,
  );

  _addSweptClosedStrip(
    b.charredCedar,
    fasciaPts,
    _computePolylineMetrics(fasciaPts),
    [
      (-1.15 * ws, dy(3.50)),
      (-0.78 * ws, dy(3.64)),
      (-0.44 * ws, dy(3.84)),
      (0.00, dy(4.18)),
      (0.44 * ws, dy(3.84)),
      (0.78 * ws, dy(3.64)),
      (1.15 * ws, dy(3.50)),
      (1.16 * ws, dy(3.55)),
      (0.78 * ws, dy(3.71)),
      (0.41 * ws, dy(3.94)),
      (0.00, dy(4.24)),
      (-0.41 * ws, dy(3.94)),
      (-0.78 * ws, dy(3.71)),
      (-1.16 * ws, dy(3.55)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    concavePairs: 6,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  _addSweptClosedStrip(
    b.kawaraTile,
    roofPts,
    _computePolylineMetrics(roofPts),
    [
      (-1.18 * ws, dy(3.57)),
      (-0.79 * ws, dy(3.74)),
      (-0.41 * ws, dy(3.98)),
      (0.00, dy(4.28)),
      (0.41 * ws, dy(3.98)),
      (0.79 * ws, dy(3.74)),
      (1.18 * ws, dy(3.57)),
      (1.18 * ws, dy(3.62)),
      (0.79 * ws, dy(3.80)),
      (0.41 * ws, dy(4.04)),
      (0.00, dy(4.33)),
      (-0.41 * ws, dy(4.04)),
      (-0.79 * ws, dy(3.80)),
      (-1.18 * ws, dy(3.62)),
    ],
    uScale: 0.45,
    vScale: 0.75,
    concavePairs: 6,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  _addSweptClosedStrip(
    b.smoothSlate,
    munePts,
    _computePolylineMetrics(munePts),
    [
      (-0.145 * ws, dy(4.31)),
      (0.145 * ws, dy(4.31)),
      (0.135 * ws, dy(4.395)),
      (0.108 * ws, dy(4.415)),
      (0.095 * ws, dy(4.45)),
      (0.068 * ws, dy(4.51)),
      (0.00, dy(4.54)),
      (-0.068 * ws, dy(4.51)),
      (-0.095 * ws, dy(4.45)),
      (-0.108 * ws, dy(4.415)),
      (-0.135 * ws, dy(4.395)),
    ],
    uScale: 0.60,
    vScale: 0.60,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  double slopeZ(double w) =>
      _lerpPiecewise(w, const [
        (0.07, 4.308),
        (0.42, 4.028),
        (0.80, 3.790),
        (1.20, 3.605),
      ]) *
      hs;

  final ribProf = <(double, double)>[
    (-0.040 * ws, -0.005),
    (-0.022 * ws, 0.032 * hs),
    (0.022 * ws, 0.032 * hs),
    (0.040 * ws, -0.005),
  ];

  // 6. Bay posts, recessed barred renji-koshi fortress windows, rafters & tiles
  for (var k = 0; k < nPts - 1; k++) {
    final p0 = pts[k];
    final tk = geom.tangents[k];
    final nk = geom.normals[k];
    final L = geom.segLengths[k];
    final t3 = Vector3(tk.x, 0, tk.y);
    final n3 = Vector3(nk.x, 0, nk.y);
    final up3 = Vector3(0, 1, 0);

    final (pLo, pHi) = _safeSBounds(pts, geom, k, 0.56 * ws, 0.45);
    if (pHi > pLo + 0.6) {
      final nBays = math.max(1, ((pHi - pLo) / 2.8).round());
      final bayLen = (pHi - pLo) / nBays;
      for (var bi = 1; bi < nBays; bi++) {
        final s = pLo + bayLen * bi;
        final pos = p0 + tk * s;
        _addOrientedBox(
          b.charredCedar,
          center: Vector3(pos.x, dy(2.96), pos.y),
          xAxis: t3,
          yAxis: up3,
          zAxis: n3,
          sx: 0.18,
          sy: 1.24 * hs,
          sz: 1.02 * ws,
          uvScale: 0.55,
          verticalGrain: true,
        );
      }

      if (bayLen >= 1.85) {
        for (var bi = 0; bi < nBays; bi++) {
          final sMid = pLo + (bi + 0.5) * bayLen;
          final midXZ = p0 + tk * sMid;
          for (final side in const [-1.0, 1.0]) {
            // Window shadow recess (proud of plaster at +/-0.460 by >= 2 mm)
            _addOrientedBox(
              b.windowShadow,
              center: Vector3(
                midXZ.x + nk.x * side * 0.470 * ws,
                dy(2.94),
                midXZ.y + nk.y * side * 0.470 * ws,
              ),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.78,
              sy: 0.40 * hs,
              sz: 0.016,
              uvScale: 1,
            );
            for (final ds in const [-0.26, -0.13, 0.0, 0.13, 0.26]) {
              final barXZ = midXZ + tk * ds + nk * (side * 0.494 * ws);
              _addOrientedBox(
                b.charredCedar,
                center: Vector3(barXZ.x, dy(2.94), barXZ.y),
                xAxis: t3,
                yAxis: up3,
                zAxis: n3,
                sx: 0.036,
                sy: 0.40 * hs,
                sz: 0.032,
                uvScale: 0.75,
                verticalGrain: true,
              );
            }
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(
                midXZ.x + nk.x * side * 0.500 * ws,
                dy(3.16),
                midXZ.y + nk.y * side * 0.500 * ws,
              ),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.94,
              sy: 0.068 * hs,
              sz: 0.074,
              uvScale: 0.65,
            );
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(
                midXZ.x + nk.x * side * 0.508 * ws,
                dy(2.71),
                midXZ.y + nk.y * side * 0.508 * ws,
              ),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.98,
              sy: 0.072 * hs,
              sz: 0.090,
              uvScale: 0.65,
            );
            for (final ds in const [-0.43, 0.43]) {
              final jXZ = midXZ + tk * ds + nk * (side * 0.496 * ws);
              _addOrientedBox(
                b.charredCedar,
                center: Vector3(jXZ.x, dy(2.94), jXZ.y),
                xAxis: t3,
                yAxis: up3,
                zAxis: n3,
                sx: 0.072,
                sy: 0.44 * hs,
                sz: 0.068,
                uvScale: 0.65,
                verticalGrain: true,
              );
            }
          }
        }
      }
    }

    for (final side in const [-1.0, 1.0]) {
      var sMin = (k == 0 && flight.startOpen) ? -0.18 : 0.0;
      if (k > 0) {
        final alpha = side * geom.miters[k].dot(tk);
        if (alpha < -1e-4) sMin = math.min(sMin, 1.19 * alpha * ws);
      }
      var sMax = (k == nPts - 2 && flight.endOpen) ? (L + 0.18) : L;
      if (k + 1 < nPts - 1) {
        final beta = side * geom.miters[k + 1].dot(tk);
        if (beta > 1e-4) sMax = math.max(sMax, L + 1.19 * beta * ws);
      }

      // Exposed taruki rafters (0.50 m pitch)
      final irStart = ((sMin + 0.08) / 0.50).ceil();
      final irEnd = ((sMax - 0.08) / 0.50).floor();
      for (var ir = irStart; ir <= irEnd; ir++) {
        final s = ir * 0.50;
        final rng = _hipClippedWRange(
          geom,
          k,
          side,
          s,
          wLoCap: 0.48,
          wHiCap: 1.13,
          clearance: 0.065,
          startOpen: flight.startOpen,
          endOpen: flight.endOpen,
          nPts: nPts,
          openEndExtend: 0.18,
        );
        if (rng == null) continue;
        final (rw0, rw1) = rng;
        final pStart = Vector3(
          p0.x + tk.x * s + nk.x * (side * rw0 * ws),
          baseY + slopeZ(rw0) - 0.11 * hs,
          p0.y + tk.y * s + nk.y * (side * rw0 * ws),
        );
        final pEnd = Vector3(
          p0.x + tk.x * s + nk.x * (side * rw1 * ws),
          baseY + slopeZ(rw1) - 0.11 * hs,
          p0.y + tk.y * s + nk.y * (side * rw1 * ws),
        );
        final rvec = pEnd - pStart;
        final rlen = rvec.length;
        if (rlen < 0.16) continue;
        final rdir = rvec / rlen;
        var rperp = rdir.cross(t3).normalized();
        if (rperp.y < 0) rperp = -rperp;
        _addOrientedBox(
          b.charredCedar,
          center: (pStart + pEnd) * 0.5,
          xAxis: t3,
          yAxis: rperp,
          zAxis: rdir,
          sx: 0.064,
          sy: 0.076,
          sz: rlen,
          uvScale: 0.65,
        );
      }

      // Hip-clipped 3D marugawara ribs + eave drums (0.36 m pitch)
      final itStart = ((sMin + 0.06) / 0.36).ceil();
      final itEnd = ((sMax - 0.06) / 0.36).floor();
      for (var it = itStart; it <= itEnd; it++) {
        final s = it * 0.36;
        final rng = _hipClippedWRange(
          geom,
          k,
          side,
          s,
          wLoCap: 0.07,
          wHiCap: 1.19,
          clearance: 0.070,
          startOpen: flight.startOpen,
          endOpen: flight.endOpen,
          nPts: nPts,
          openEndExtend: 0.18,
        );
        if (rng == null) continue;
        final (rw0, rw1) = rng;
        final knots = <double>[
          rw0,
          for (final wk in const [0.42, 0.80])
            if (wk > rw0 + 0.05 && wk < rw1 - 0.05) wk,
          rw1,
        ];
        final baseXZ = p0 + tk * s;
        final pts3 = [
          for (final wk in knots)
            Vector3(
              baseXZ.x + nk.x * (side * wk * ws),
              baseY + slopeZ(wk),
              baseXZ.y + nk.y * (side * wk * ws),
            ),
        ];
        _addSweptTube3D(
          b.kawaraTile,
          pts3,
          ribProf,
          uScale: 0.6,
          vScale: 0.6,
          closedLoop: false,
        );

        if (rw1 >= 1.175) {
          final eaveT = (pts3.last - pts3[pts3.length - 2]).normalized();
          final eaveP = pts3.last + Vector3(0, 0.008, 0);
          _addCylinderSegment(
            b.smoothSlate,
            eaveP + eaveT * 0.002,
            eaveP + eaveT * 0.046,
            radius: 0.048,
            sides: 6,
          );
        }
      }
    }
  }

  // 7. Diagonal hip ridges + outward crescent onigawara
  final hipProf = <(double, double)>[
    (-0.092 * ws, -0.025),
    (0.092 * ws, -0.025),
    (0.080 * ws, 0.052 * hs),
    (0.000, 0.106 * hs),
    (-0.080 * ws, 0.052 * hs),
  ];
  for (var i = 1; i < nPts - 1; i++) {
    final p = pts[i];
    final m = geom.miters[i];
    final outSign = geom.turnSigns[i];
    final outHipXZ = (m * outSign).normalized();
    final ridgeP = Vector3(p.x, dy(4.46), p.y);
    final eaveP = Vector3(
      p.x + outSign * m.x * 1.19 * ws,
      dy(3.66),
      p.y + outSign * m.y * 1.19 * ws,
    );
    final mid1 = _lerpVec3(ridgeP, eaveP, 0.33) + Vector3(0, -0.060 * hs, 0);
    final mid2 = _lerpVec3(ridgeP, eaveP, 0.66) + Vector3(0, -0.055 * hs, 0);
    _addSweptTube3D(
      b.smoothSlate,
      [ridgeP, mid1, mid2, eaveP],
      hipProf,
      uScale: 0.6,
      vScale: 0.6,
    );
    _addCylinderSegment(
      b.smoothSlate,
      eaveP - (eaveP - ridgeP).normalized() * 0.04 + Vector3(0, 0.03, 0),
      eaveP + (eaveP - ridgeP).normalized() * 0.08 + Vector3(0, 0.06, 0),
      radius: 0.064,
      sides: 8,
    );
    _addOnigawara(
      b.smoothSlate,
      Vector3(p.x, dy(4.46), p.y),
      outHipXZ,
      scale: 1.22,
    );
  }

  // 8. Closed overhanging gables (hafu, tsuka king-post, munagi & onigawaras)
  void emitGable(Vector2 pWall, Vector2 tOut, Vector2 nDir) {
    final pGable = pWall + tOut * 0.275;
    final t3 = Vector3(tOut.x, 0, tOut.y);
    final n3 = Vector3(nDir.x, 0, nDir.y);
    final up3 = Vector3(0, 1, 0);

    _addOnigawara(
      b.smoothSlate,
      Vector3(pWall.x + tOut.x * 0.29, dy(4.42), pWall.y + tOut.y * 0.29),
      tOut,
      scale: 1.14,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.14,
        dy(3.55),
        pWall.y + tOut.y * 0.14,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.14,
      sy: 0.13 * hs,
      sz: 1.04 * ws,
      uvScale: 0.65,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.14,
        dy(3.90),
        pWall.y + tOut.y * 0.14,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.14,
      sy: 0.62 * hs,
      sz: 0.12 * ws,
      uvScale: 0.65,
      verticalGrain: true,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.15,
        dy(4.22),
        pWall.y + tOut.y * 0.15,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.16,
      sy: 0.14 * hs,
      sz: 0.14 * ws,
      uvScale: 0.65,
    );

    for (final side in const [-1.0, 1.0]) {
      final top = Vector3(pGable.x, dy(4.24), pGable.y);
      final bot = Vector3(
        pGable.x + nDir.x * side * 1.18 * ws,
        dy(3.55),
        pGable.y + nDir.y * side * 1.18 * ws,
      );
      final dSlope = (bot - top).normalized();
      var upB = t3.cross(dSlope).normalized();
      if (upB.y < 0) upB = -upB;
      _addOrientedBox(
        b.charredCedar,
        center: (top + bot) * 0.5,
        xAxis: t3,
        yAxis: upB,
        zAxis: dSlope,
        sx: 0.072,
        sy: 0.13,
        sz: (bot - top).length + 0.05,
        uvScale: 0.65,
      );
    }
  }

  if (flight.startOpen) {
    emitGable(pts.first, -geom.tangents.first, geom.normals.first);
  }
  if (flight.endOpen) {
    emitGable(pts.last, geom.tangents.last, geom.normals.last);
  }
}

// ---------------------------------------------------------------------------
// GEOMETRY & POLYLINE MATH HELPERS
// ---------------------------------------------------------------------------
class _PolylineMetrics {
  const new({
    required this.tangents,
    required this.normals,
    required this.miters,
    required this.segLengths,
    required this.cumS,
    required this.turnSigns,
    required this.miterProj,
  });

  final List<Vector2> tangents;
  final List<Vector2> normals;
  final List<Vector2> miters;
  final List<double> segLengths;
  final List<double> cumS;
  final List<double> turnSigns;
  final List<double> miterProj;
}

_PolylineMetrics _computePolylineMetrics(List<Vector2> pts) {
  final n = pts.length;
  final tangents = <Vector2>[];
  final normals = <Vector2>[];
  final segLengths = <double>[];
  final cumS = <double>[0];
  for (var i = 0; i < n - 1; i++) {
    final d = pts[i + 1] - pts[i];
    final len = math.max(1e-4, d.length);
    final t = d / len;
    tangents.add(t);
    normals.add(Vector2(-t.y, t.x));
    segLengths.add(len);
    cumS.add(cumS.last + len);
  }

  final miters = <Vector2>[];
  final turnSigns = List<double>.filled(n, 0);
  final miterProj = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    if (i == 0) {
      miters.add(Vector2.copy(normals.first));
    } else if (i == n - 1) {
      miters.add(Vector2.copy(normals.last));
    } else {
      final nPrev = normals[i - 1];
      final nNext = normals[i];
      final avg = nPrev + nNext;
      final navg = avg.length2 > 1e-6 ? avg.normalized() : Vector2.copy(nPrev);
      final denom = math.max(0.38, navg.dot(nPrev));
      miters.add(navg / denom);

      final t0 = tangents[i - 1];
      final t1 = tangents[i];
      final cy = t0.y * t1.x - t0.x * t1.y;
      final dt = t0.dot(t1).clamp(-0.999, 0.999);
      turnSigns[i] = cy >= 0 ? 1.0 : -1.0;
      miterProj[i] = math.tan(0.5 * math.acos(dt));
    }
  }

  return _PolylineMetrics(
    tangents: tangents,
    normals: normals,
    miters: miters,
    segLengths: segLengths,
    cumS: cumS,
    turnSigns: turnSigns,
    miterProj: miterProj,
  );
}

List<Vector2> _extendOpenEnds(
  List<Vector2> pts,
  _PolylineMetrics geom,
  double startExt,
  double endExt,
) {
  final out = [for (final p in pts) Vector2.copy(p)];
  if (startExt != 0.0) out.first -= geom.tangents.first * startExt;
  if (endExt != 0.0) out.last += geom.tangents.last * endExt;
  return out;
}

List<Vector2> _insetOpenEnds(
  List<Vector2> pts,
  _PolylineMetrics geom,
  double startInset,
  double endInset,
) {
  final out = [for (final p in pts) Vector2.copy(p)];
  if (geom.segLengths.first > startInset + 0.15) {
    out.first += geom.tangents.first * startInset;
  }
  if (geom.segLengths.last > endInset + 0.15) {
    out.last -= geom.tangents.last * endInset;
  }
  return out;
}

(double, double) _safeSBounds(
  List<Vector2> pts,
  _PolylineMetrics geom,
  int segI,
  double wLat,
  double margin,
) {
  final L = geom.segLengths[segI];
  var sLo = margin;
  if (segI > 0) {
    final projStart = (-geom.turnSigns[segI] * wLat) * geom.miterProj[segI];
    sLo = math.max(sLo, projStart.abs() + margin);
  }
  var sHi = L - margin;
  if (segI + 1 < pts.length - 1) {
    final projEnd =
        (-geom.turnSigns[segI + 1] * wLat) * geom.miterProj[segI + 1];
    sHi = math.min(sHi, L - projEnd.abs() - margin);
  }
  return (sLo, sHi);
}

(double, double)? _hipClippedWRange(
  _PolylineMetrics geom,
  int segI,
  double side,
  double s, {
  required double wLoCap,
  required double wHiCap,
  required double clearance,
  required bool startOpen,
  required bool endOpen,
  required int nPts,
  required double openEndExtend,
}) {
  final L = geom.segLengths[segI];
  var w0 = wLoCap;
  var w1 = wHiCap;

  if (segI > 0) {
    final alpha = side * geom.miters[segI].dot(geom.tangents[segI]);
    if (alpha > 1e-4) {
      if (s <= 0.0) return null;
      w1 = math.min(w1, s / alpha - clearance);
    } else if (alpha < -1e-4 && s < 0.0) {
      w0 = math.max(w0, s / alpha + clearance);
    }
  } else {
    if (startOpen && s < -openEndExtend) return null;
    if (!startOpen && s < 0.05) return null;
  }

  if (segI + 1 < nPts - 1) {
    final beta = side * geom.miters[segI + 1].dot(geom.tangents[segI]);
    if (beta < -1e-4) {
      if (s >= L) return null;
      w1 = math.min(w1, (s - L) / beta - clearance);
    } else if (beta > 1e-4 && s > L) {
      w0 = math.max(w0, (s - L) / beta + clearance);
    }
  } else {
    if (endOpen && s > L + openEndExtend) return null;
    if (!endOpen && s > L - 0.05) return null;
  }

  if (w1 <= w0 + 0.14) return null;
  return (w0, w1);
}

double _lerpPiecewise(double x, List<(double, double)> knots) {
  if (x <= knots.first.$1) return knots.first.$2;
  if (x >= knots.last.$1) return knots.last.$2;
  for (var i = 0; i < knots.length - 1; i++) {
    final (x0, y0) = knots[i];
    final (x1, y1) = knots[i + 1];
    if (x >= x0 && x <= x1) {
      final t = (x - x0) / (x1 - x0);
      return y0 + (y1 - y0) * t;
    }
  }
  return knots.last.$2;
}

Vector3 _lerpVec3(Vector3 a, Vector3 b, double t) => a + (b - a) * t;

void _emitCornerAndEndPosts(
  GeometryBuilder b, {
  required List<Vector2> pts,
  required _PolylineMetrics geom,
  required bool startOpen,
  required bool endOpen,
  required double postCenterY,
  required double postHeight,
  required double postSize,
  required double cornerPlasterHalfW,
  required double lowerEndSealCenterY,
  required double lowerEndSealHeight,
  required double lowerEndSealWidth,
}) {
  final nPts = pts.length;
  final up3 = Vector3(0, 1, 0);

  void emitOpenEnd(Vector2 p, Vector2 tOut, Vector2 n) {
    final tOut3 = Vector3(tOut.x, 0, tOut.y);
    final n3 = Vector3(n.x, 0, n.y);
    for (final side in const [-1.0, 1.0]) {
      final cXZ = p + tOut * 0.015 + n * (side * (cornerPlasterHalfW + 0.015));
      _addOrientedBox(
        b,
        center: Vector3(cXZ.x, postCenterY, cXZ.y),
        xAxis: tOut3,
        yAxis: up3,
        zAxis: n3,
        sx: postSize,
        sy: postHeight,
        sz: postSize,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }
    final sealXZ = p - tOut * 0.065;
    _addOrientedBox(
      b,
      center: Vector3(sealXZ.x, lowerEndSealCenterY, sealXZ.y),
      xAxis: tOut3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.12,
      sy: lowerEndSealHeight,
      sz: lowerEndSealWidth,
      uvScale: 0.55,
      verticalGrain: true,
    );
  }

  for (var i = 0; i < nPts; i++) {
    final p = pts[i];
    if (i == 0) {
      if (!startOpen) continue;
      emitOpenEnd(p, -geom.tangents.first, geom.normals.first);
    } else if (i == nPts - 1) {
      if (!endOpen) continue;
      emitOpenEnd(p, geom.tangents.last, geom.normals.last);
    } else {
      final mVec = geom.miters[i];
      final mUnit = mVec.normalized();
      final tBisect = Vector3(mUnit.y, 0, -mUnit.x);
      final m3 = Vector3(mUnit.x, 0, mUnit.y);
      for (final side in const [-1.0, 1.0]) {
        final isConvex = side == geom.turnSigns[i];
        final radialShift = isConvex ? -0.02 : 0.03;
        final cXZ =
            p +
            mVec * (side * cornerPlasterHalfW) +
            mUnit * (side * radialShift);
        _addOrientedBox(
          b,
          center: Vector3(cXZ.x, postCenterY, cXZ.y),
          xAxis: tBisect,
          yAxis: up3,
          zAxis: m3,
          sx: postSize,
          sy: postHeight,
          sz: postSize,
          uvScale: 0.55,
          verticalGrain: true,
        );
      }
    }
  }
}

void _addQuad(
  GeometryBuilder b,
  Vector3 p0,
  Vector3 p1,
  Vector3 p2,
  Vector3 p3,
  Vector2 uv0,
  Vector2 uv1,
  Vector2 uv2,
  Vector2 uv3,
) {
  final e1 = p1 - p0;
  final e2 = p2 - p0;
  final crossN = e1.cross(e2);
  final len2 = crossN.length2;
  if (len2 < 1e-12) return;
  final normal = crossN / math.sqrt(len2);

  final du1 = uv1.x - uv0.x;
  final dv1 = uv1.y - uv0.y;
  final du2 = uv2.x - uv0.x;
  final dv2 = uv2.y - uv0.y;
  final det = du1 * dv2 - du2 * dv1;
  Vector4 tangent;
  if (det.abs() > 1e-8) {
    final invDet = 1.0 / det;
    final tx = (e1.x * dv2 - e2.x * dv1) * invDet;
    final ty = (e1.y * dv2 - e2.y * dv1) * invDet;
    final tz = (e1.z * dv2 - e2.z * dv1) * invDet;
    var tVec = Vector3(tx, ty, tz);
    tVec -= normal * tVec.dot(normal);
    if (tVec.length2 > 1e-8) {
      tVec.normalize();
      final bVec = Vector3(
        (e2.x * du1 - e1.x * du2) * invDet,
        (e2.y * du1 - e1.y * du2) * invDet,
        (e2.z * du1 - e1.z * du2) * invDet,
      );
      final wSign = normal.cross(tVec).dot(bVec) < 0 ? -1.0 : 1.0;
      tangent = Vector4(tVec.x, tVec.y, tVec.z, wSign);
    } else {
      tangent = _fallbackTangent(normal);
    }
  } else {
    tangent = _fallbackTangent(normal);
  }

  b
    ..normal(normal)
    ..tangent(tangent)
    ..texCoord(uv0);
  final i0 = b.addVertex(p0);
  b.texCoord(uv1);
  final i1 = b.addVertex(p1);
  b.texCoord(uv2);
  final i2 = b.addVertex(p2);
  b.texCoord(uv3);
  final i3 = b.addVertex(p3);
  b
    ..addTriangle(i0, i1, i2)
    ..addTriangle(i0, i2, i3);
}

Vector4 _fallbackTangent(Vector3 normal) {
  final ref = normal.y.abs() < 0.9 ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
  final t = ref.cross(normal).normalized();
  return Vector4(t.x, t.y, t.z, 1);
}

void _addOutwardQuad(
  GeometryBuilder b,
  Vector3 p0,
  Vector3 p1,
  Vector3 p2,
  Vector3 p3,
  Vector2 uv0,
  Vector2 uv1,
  Vector2 uv2,
  Vector2 uv3,
  Vector3 interiorRef,
) {
  final center = (p0 + p1 + p2 + p3) * 0.25;
  final n = (p1 - p0).cross(p2 - p0);
  if (n.dot(center - interiorRef) >= 0) {
    _addQuad(b, p0, p1, p2, p3, uv0, uv1, uv2, uv3);
  } else {
    _addQuad(b, p0, p3, p2, p1, uv0, uv3, uv2, uv1);
  }
}

void _addSweptClosedStrip(
  GeometryBuilder b,
  List<Vector2> pts,
  _PolylineMetrics geom,
  List<(double, double)> profilePts, {
  double uScale = 0.5,
  double vScale = 0.5,
  bool swapUv = false,
  List<(double, double, double, double)>? slabPatches,
  int concavePairs = 0,
  bool capStart = true,
  bool capEnd = true,
}) {
  final nPts = pts.length;
  final nProf = profilePts.length;

  final sweepPts = <Vector2>[];
  final sweepMiters = <Vector2>[];
  final sweepS = <double>[];
  if (slabPatches != null) {
    for (var i = 0; i < nPts - 1; i++) {
      final a = pts[i];
      final bPt = pts[i + 1];
      final L = geom.segLengths[i];
      final nSub = math.max(1, (L / 1.6).round());
      for (var sub = 0; sub < nSub; sub++) {
        final t = sub / nSub;
        sweepPts.add(a + (bPt - a) * t);
        sweepMiters.add(sub == 0 ? geom.miters[i] : geom.normals[i]);
        sweepS.add(geom.cumS[i] + L * t);
      }
    }
    sweepPts.add(pts.last);
    sweepMiters.add(geom.miters.last);
    sweepS.add(geom.cumS.last);
  } else {
    sweepPts.addAll(pts);
    sweepMiters.addAll(geom.miters);
    sweepS.addAll(geom.cumS);
  }

  final rings = <List<Vector3>>[
    for (var i = 0; i < sweepPts.length; i++)
      [
        for (final (w, y) in profilePts)
          Vector3(
            sweepPts[i].x + w * sweepMiters[i].x,
            y,
            sweepPts[i].y + w * sweepMiters[i].y,
          ),
      ],
  ];

  final profU = <double>[0];
  for (var k = 1; k <= nProf; k++) {
    final (w0, z0) = profilePts[k - 1];
    final (w1, z1) = profilePts[k % nProf];
    final dw = w1 - w0;
    final dz = z1 - z0;
    profU.add(profU.last + math.sqrt(dw * dw + dz * dz));
  }

  Vector2 makeUv(double su, double pv) =>
      swapUv ? Vector2(pv, su) : Vector2(su, pv);

  for (var i = 0; i < sweepPts.length - 1; i++) {
    final r0 = rings[i];
    final r1 = rings[i + 1];
    final s0 = sweepS[i];
    final s1 = sweepS[i + 1];
    for (var k = 0; k < nProf; k++) {
      final k2 = (k + 1) % nProf;
      if (slabPatches != null) {
        final patch = slabPatches[i % slabPatches.length];
        final (u0, bv0, u1, bv1) = patch;
        final tv0 = 1.0 - (2.0 * (profU[k] / profU.last) - 1.0).abs();
        final tv1 = 1.0 - (2.0 * (profU[k2] / profU.last) - 1.0).abs();
        final v0 = bv0 + (bv1 - bv0) * tv0;
        final v1 = bv0 + (bv1 - bv0) * tv1;
        _addQuad(
          b,
          r0[k],
          r1[k],
          r1[k2],
          r0[k2],
          makeUv(u0, v0),
          makeUv(u1, v0),
          makeUv(u1, v1),
          makeUv(u0, v1),
        );
      } else {
        final v0 = profU[k] * vScale;
        final v1 = profU[k2] * vScale;
        _addQuad(
          b,
          r0[k],
          r1[k],
          r1[k2],
          r0[k2],
          makeUv(s0 * uScale, v0),
          makeUv(s1 * uScale, v0),
          makeUv(s1 * uScale, v1),
          makeUv(s0 * uScale, v1),
        );
      }
    }
  }

  void emitCap(List<Vector3> ring, Vector3 capOutwardDir) {
    if (concavePairs > 0 && nProf == (concavePairs + 1) * 2) {
      // Paired convex quads from top half to reversed bottom half.
      final half = concavePairs + 1;
      for (var j = 0; j < concavePairs; j++) {
        final a0 = ring[j];
        final a1 = ring[j + 1];
        final b0 = ring[nProf - 1 - j];
        final b1 = ring[nProf - 2 - j];
        final center = (a0 + a1 + b1 + b0) * 0.25;
        _addOutwardQuad(
          b,
          a0,
          a1,
          b1,
          b0,
          Vector2(0.2, 0.2),
          Vector2(0.8, 0.2),
          Vector2(0.8, 0.8),
          Vector2(0.2, 0.8),
          center - capOutwardDir,
        );
      }
      if (half < nProf - 1) {}
    } else if (nProf >= 3) {
      final center =
          ring.reduce((a, bVec) => a + bVec) / ring.length.toDouble();
      final p0 = ring[0];
      for (var k = 1; k < nProf - 1; k++) {
        final p1 = ring[k];
        final p2 = ring[k + 1];
        final triCenter = (p0 + p1 + p2) / 3.0;
        final n = (p1 - p0).cross(p2 - p0);
        if (n.length2 < 1e-12) continue;
        final orient = n.dot(capOutwardDir) >= 0;
        final vA = p0;
        final vB = orient ? p1 : p2;
        final vC = orient ? p2 : p1;
        final fn = (vB - vA).cross(vC - vA).normalized();
        b
          ..normal(fn)
          ..tangent(_fallbackTangent(fn));
        Vector2 capUv(Vector3 p) =>
            Vector2((p.x + p.z) * uScale + 0.5, p.y * vScale);
        b.texCoord(capUv(vA));
        final ia = b.addVertex(vA);
        b.texCoord(capUv(vB));
        final ib = b.addVertex(vB);
        b.texCoord(capUv(vC));
        final ic = b.addVertex(vC);
        b.addTriangle(ia, ib, ic);
        if (triCenter.y.isNaN) break;
      }
      if (center.x.isNaN) return;
    }
  }

  if (capStart) {
    final t = geom.tangents.first;
    emitCap(rings.first, Vector3(-t.x, 0, -t.y));
  }
  if (capEnd) {
    final t = geom.tangents.last;
    emitCap(rings.last, Vector3(t.x, 0, t.y));
  }
}

void _addOrientedBox(
  GeometryBuilder b, {
  required Vector3 center,
  required Vector3 xAxis,
  required Vector3 yAxis,
  required Vector3 zAxis,
  required double sx,
  required double sy,
  required double sz,
  required double uvScale,
  bool verticalGrain = false,
}) {
  final hx = sx * 0.5;
  final hy = sy * 0.5;
  final hz = sz * 0.5;

  Vector3 pt(double lx, double ly, double lz) =>
      center + xAxis * lx + yAxis * ly + zAxis * lz;

  Vector2 faceUv(double uCoord, double vCoord) => verticalGrain
      ? Vector2(vCoord * uvScale + 0.5, uCoord * uvScale + 0.5)
      : Vector2(uCoord * uvScale + 0.5, vCoord * uvScale + 0.5);

  // +X / -X faces
  for (final sign in const [-1.0, 1.0]) {
    final px = sign * hx;
    _addOutwardQuad(
      b,
      pt(px, -hy, -hz),
      pt(px, hy, -hz),
      pt(px, hy, hz),
      pt(px, -hy, hz),
      faceUv(-hz, -hy),
      faceUv(-hz, hy),
      faceUv(hz, hy),
      faceUv(hz, -hy),
      center,
    );
  }
  // +Y / -Y faces
  for (final sign in const [-1.0, 1.0]) {
    final py = sign * hy;
    _addOutwardQuad(
      b,
      pt(-hx, py, -hz),
      pt(hx, py, -hz),
      pt(hx, py, hz),
      pt(-hx, py, hz),
      Vector2(-hx * uvScale + 0.5, -hz * uvScale + 0.5),
      Vector2(hx * uvScale + 0.5, -hz * uvScale + 0.5),
      Vector2(hx * uvScale + 0.5, hz * uvScale + 0.5),
      Vector2(-hx * uvScale + 0.5, hz * uvScale + 0.5),
      center,
    );
  }
  // +Z / -Z faces
  for (final sign in const [-1.0, 1.0]) {
    final pz = sign * hz;
    _addOutwardQuad(
      b,
      pt(-hx, -hy, pz),
      pt(hx, -hy, pz),
      pt(hx, hy, pz),
      pt(-hx, hy, pz),
      faceUv(-hx, -hy),
      faceUv(hx, -hy),
      faceUv(hx, hy),
      faceUv(-hx, hy),
      center,
    );
  }
}

void _addBatteredQuadPrism(
  GeometryBuilder b, {
  required List<Vector2> botXZ,
  required List<Vector2> topXZ,
  required double yBot,
  required double yTop,
  required (double, double, double, double) uvBox,
}) {
  final vb = [for (final p in botXZ) Vector3(p.x, yBot, p.y)];
  final vt = [for (final p in topXZ) Vector3(p.x, yTop, p.y)];
  var center = Vector3.zero();
  for (final p in vb) {
    center += p;
  }
  for (final p in vt) {
    center += p;
  }
  center /= 8.0;

  final (u0, v0, u1, v1) = uvBox;
  final uv00 = Vector2(u0, v0);
  final uv10 = Vector2(u1, v0);
  final uv11 = Vector2(u1, v1);
  final uv01 = Vector2(u0, v1);

  _addOutwardQuad(
    b,
    vb[0],
    vb[1],
    vb[2],
    vb[3],
    uv00,
    uv10,
    uv11,
    uv01,
    center,
  );
  _addOutwardQuad(
    b,
    vt[0],
    vt[1],
    vt[2],
    vt[3],
    uv00,
    uv10,
    uv11,
    uv01,
    center,
  );
  for (var k = 0; k < 4; k++) {
    final k2 = (k + 1) % 4;
    _addOutwardQuad(
      b,
      vb[k],
      vb[k2],
      vt[k2],
      vt[k],
      uv00,
      uv10,
      uv11,
      uv01,
      center,
    );
  }
}

void _addCylinderSegment(
  GeometryBuilder b,
  Vector3 p0,
  Vector3 p1, {
  required double radius,
  required int sides,
}) {
  final axis = p1 - p0;
  final L = axis.length;
  if (L < 1e-5) return;
  final zAx = axis / L;
  final ref = zAx.y.abs() < 0.9 ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
  final xAx = ref.cross(zAx).normalized();
  final yAx = zAx.cross(xAx).normalized();
  final mid = (p0 + p1) * 0.5;

  final r0 = <Vector3>[];
  final r1 = <Vector3>[];
  for (var i = 0; i < sides; i++) {
    final a = 2.0 * math.pi * i / sides;
    final off = xAx * (math.cos(a) * radius) + yAx * (math.sin(a) * radius);
    r0.add(p0 + off);
    r1.add(p1 + off);
  }

  for (var i = 0; i < sides; i++) {
    final j = (i + 1) % sides;
    _addOutwardQuad(
      b,
      r0[i],
      r1[i],
      r1[j],
      r0[j],
      Vector2(i / sides, 0.2),
      Vector2(i / sides, 0.8),
      Vector2((i + 1) / sides, 0.8),
      Vector2((i + 1) / sides, 0.2),
      mid,
    );
  }

  for (final (ring, capOut) in [(r0, -zAx), (r1, zAx)]) {
    final v0 = ring[0];
    for (var i = 1; i < sides - 1; i++) {
      final v1 = ring[i];
      final v2 = ring[i + 1];
      final n = (v1 - v0).cross(v2 - v0);
      if (n.length2 < 1e-12) continue;
      final orient = n.dot(capOut) >= 0;
      final va = v0;
      final vb = orient ? v1 : v2;
      final vc = orient ? v2 : v1;
      final fn = (vb - va).cross(vc - va).normalized();
      b
        ..normal(fn)
        ..tangent(_fallbackTangent(fn))
        ..texCoord(Vector2(0.5, 0.5));
      final ia = b.addVertex(va);
      final ib = b.addVertex(vb);
      final ic = b.addVertex(vc);
      b.addTriangle(ia, ib, ic);
    }
  }
}

void _addSweptTube3D(
  GeometryBuilder b,
  List<Vector3> pts3,
  List<(double, double)> profile, {
  required double uScale,
  required double vScale,
  bool closedLoop = true,
}) {
  if (pts3.length < 2) return;
  final nP = pts3.length;
  final m = profile.length;
  final upRef = Vector3(0, 1, 0);
  final cumS = <double>[0];
  for (var i = 1; i < nP; i++) {
    cumS.add(cumS.last + (pts3[i] - pts3[i - 1]).length);
  }

  final rings = <List<Vector3>>[];
  for (var i = 0; i < nP; i++) {
    final Vector3 t;
    if (i == 0) {
      t = (pts3[1] - pts3[0]).normalized();
    } else if (i == nP - 1) {
      t = (pts3.last - pts3[nP - 2]).normalized();
    } else {
      t =
          ((pts3[i] - pts3[i - 1]).normalized() +
                  (pts3[i + 1] - pts3[i]).normalized())
              .normalized();
    }
    var right = upRef.cross(t);
    if (right.length2 < 1e-8) {
      right = Vector3(1, 0, 0);
    } else {
      right.normalize();
    }
    final up = t.cross(right).normalized();
    rings.add([for (final (rw, ru) in profile) pts3[i] + right * rw + up * ru]);
  }

  for (var i = 0; i < nP - 1; i++) {
    final r0 = rings[i];
    final r1 = rings[i + 1];
    final s0 = cumS[i];
    final s1 = cumS[i + 1];
    final center = (pts3[i] + pts3[i + 1]) * 0.5 - Vector3(0, 0.04, 0);
    final endK = closedLoop ? m : m - 1;
    for (var k = 0; k < endK; k++) {
      final k2 = (k + 1) % m;
      final f0 = k / math.max(1, m - 1) * vScale;
      final f1 = (k + 1) / math.max(1, m - 1) * vScale;
      _addOutwardQuad(
        b,
        r0[k],
        r1[k],
        r1[k2],
        r0[k2],
        Vector2(s0 * uScale, f0),
        Vector2(s1 * uScale, f0),
        Vector2(s1 * uScale, f1),
        Vector2(s0 * uScale, f1),
        center,
      );
    }
  }
}

void _addOnigawara(
  GeometryBuilder b,
  Vector3 pos3,
  Vector2 dirXZ, {
  double scale = 1.0,
}) {
  final fwd = Vector3(dirXZ.x, 0, dirXZ.y).normalized();
  final up = Vector3(0, 1, 0);
  final right = up.cross(fwd).normalized();
  final bossC = pos3 + up * (0.11 * scale);

  // Main crescent shield body + twin corner horns + central medallion drum
  _addOrientedBox(
    b,
    center: pos3 + up * (0.095 * scale),
    xAxis: fwd,
    yAxis: up,
    zAxis: right,
    sx: 0.11 * scale,
    sy: 0.21 * scale,
    sz: 0.24 * scale,
    uvScale: 0.5,
  );
  for (final side in const [-1.0, 1.0]) {
    _addOrientedBox(
      b,
      center: pos3 + right * (side * 0.125 * scale) + up * (0.205 * scale),
      xAxis: fwd,
      yAxis: up,
      zAxis: right,
      sx: 0.105 * scale,
      sy: 0.095 * scale,
      sz: 0.068 * scale,
      uvScale: 0.5,
    );
  }
  _addCylinderSegment(
    b,
    bossC - fwd * (0.072 * scale),
    bossC + fwd * (0.072 * scale),
    radius: 0.058 * scale,
    sides: 8,
  );
}
