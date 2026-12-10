import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart'
    show markSubtreeShadowStatic;
import 'package:vector_math/vector_math.dart';

/// Architectural style for a continuous perimeter wall, sanctuary terrace
/// bastion, or raised timber promenade.
enum TsumaWallStyle {
  /// Estate *tsujibei* Option 1A: slim ~22 cm fine cut-stone curb, cedar sill,
  /// full-height cream *shikkui* plaster panels, exposed rafters, and 3D tiles.
  estateTsujibeiPlaster,

  /// Estate *tsujibei* Option 1B: slim ~22 cm fine cut-stone curb, cedar sill,
  /// short ~0.60 m charred-cedar battened *tate-ita* wainscot, cream *shikkui*
  /// plaster panels, exposed rafters, and 3D tiles.
  estateTsujibeiWainscot,

  /// Temple to Amaterasu elevated fine-ashlar retaining escarpment: outer
  /// battered coursed stone cliff with dressed *sangi-zumi* corner quoins and
  /// granite coping supporting a flush-grade courtyard *shikkui* parapet with
  /// centered barred *renji-koshi* windows.
  sanctuaryTerraceAshlar,

  /// Kakita Dueling Academy raised wooden piling boardwalk: curved 2.8 m timber
  /// plank promenade carried on marsh pilings, X-braced bents, exterior
  /// *ran-kan* railings, iron-capped newels, and integrated descending stairs.
  academyPilingBoardwalk,
}

/// High-level polyline definition for a continuous perimeter wall, terrace
/// bastion, or boardwalk run.
class TsumaWallRunSpec {
  const new({
    required this.id,
    required this.pointsXZ,
    required this.style,
    this.heightScale = 1.0,
    this.widthScale = 1.0,
    this.exteriorNormalSign = 1.0,
    this.steppedFlights = false,
    this.roundedCornerIndices = const [],
    this.cornerFilletRadiusMeters = 8.0,
    this.stairFractions = const [],
    this.minTerraceHeightMeters = 4.8,
    this.raisedTerraceBoardwalk = false,
  });

  final String id;
  final List<Vector2> pointsXZ;
  final TsumaWallStyle style;
  final double heightScale;
  final double widthScale;

  /// Sign of the polyline normal (`(-tz, tx)`) that faces outside/downhill
  /// (`+1.0` or `-1.0`).
  final double exteriorNormalSign;

  /// Smooth terrain-following sweep is the default (`false`); explicit `true`
  /// preserves *dan-chigai* stepped horizontal flights when needed.
  final bool steppedFlights;

  /// Vertex indices along [pointsXZ] to fillet into smooth circular arcs.
  final List<int> roundedCornerIndices;

  final double cornerFilletRadiusMeters;

  /// Normalized arc-length `[0..1]` positions for integrated descending stairs
  /// on [TsumaWallStyle.academyPilingBoardwalk].
  final List<double> stairFractions;

  /// Minimum exposed outer escarpment drop on
  /// [TsumaWallStyle.sanctuaryTerraceAshlar].
  final double minTerraceHeightMeters;

  /// Uses extra uphill deck clearance on steep terrace flanks such as
  /// `wall_academy_west_south`.
  final bool raisedTerraceBoardwalk;
}

/// One continuous or stepped structural flight derived from a
/// [TsumaWallRunSpec].
class TsumaWallFlight {
  const new({
    required this.id,
    required this.style,
    required this.pointsXZ,
    required this.baseYPerPoint,
    required this.startOpen,
    required this.endOpen,
    this.outerFootYPerPoint,
    this.exteriorNormalSign = 1.0,
    this.stairFractions = const [],
    this.isSmoothTerrainRun = true,
    this.heightScale = 1.0,
    this.widthScale = 1.0,
    this.lateralOffsetMeters = 0.0,
  });

  final String id;
  final TsumaWallStyle style;
  final List<Vector2> pointsXZ;
  final List<double> baseYPerPoint;
  final List<double>? outerFootYPerPoint;
  final bool startOpen;
  final bool endOpen;
  final double exteriorNormalSign;
  final List<double> stairFractions;
  final bool isSmoothTerrainRun;
  final double heightScale;
  final double widthScale;
  final double lateralOffsetMeters;

  double get baseY => baseYPerPoint.isEmpty ? 0.0 : baseYPerPoint.first;
}

/// Accumulated geometry buckets matching the calibrated PBR material palette.
class TsumaWallMeshBuffers {
  new()
    : ashlarTerrace = GeometryBuilder(deduplicate: false),
      dressedGranite = GeometryBuilder(deduplicate: false),
      charredCedar = GeometryBuilder(deduplicate: false),
      warmTimber = GeometryBuilder(deduplicate: false),
      boardwalkSubstructure = GeometryBuilder(deduplicate: false),
      boardwalkPlanks = GeometryBuilder(deduplicate: false),
      shikkuiPlaster = GeometryBuilder(deduplicate: false),
      kawaraTile = GeometryBuilder(deduplicate: false),
      smoothSlate = GeometryBuilder(deduplicate: false),
      windowShadow = GeometryBuilder(deduplicate: false);

  final GeometryBuilder ashlarTerrace;
  final GeometryBuilder dressedGranite;
  final GeometryBuilder charredCedar;
  final GeometryBuilder warmTimber;
  final GeometryBuilder boardwalkSubstructure;
  final GeometryBuilder boardwalkPlanks;
  final GeometryBuilder shikkuiPlaster;
  final GeometryBuilder kawaraTile;
  final GeometryBuilder smoothSlate;
  final GeometryBuilder windowShadow;

  int get totalVertexCount =>
      ashlarTerrace.vertexCount +
      dressedGranite.vertexCount +
      charredCedar.vertexCount +
      warmTimber.vertexCount +
      boardwalkSubstructure.vertexCount +
      boardwalkPlanks.vertexCount +
      shikkuiPlaster.vertexCount +
      kawaraTile.vertexCount +
      smoothSlate.vertexCount +
      windowShadow.vertexCount;

  int get totalTriangleCount =>
      ashlarTerrace.triangleCount +
      dressedGranite.triangleCount +
      charredCedar.triangleCount +
      warmTimber.triangleCount +
      boardwalkSubstructure.triangleCount +
      boardwalkPlanks.triangleCount +
      shikkuiPlaster.triangleCount +
      kawaraTile.triangleCount +
      smoothSlate.triangleCount +
      windowShadow.triangleCount;
}

/// Calibrated PBR materials backing [TsumaWallMeshBuffers] using Tsuma's
/// seamless 2K hand-painted albedo and normal texture maps.
class TsumaWallMaterialPalette {
  const new({
    required this.ashlarTerrace,
    required this.dressedGranite,
    required this.charredCedar,
    required this.warmTimber,
    required this.boardwalkSubstructure,
    required this.boardwalkPlanks,
    required this.shikkuiPlaster,
    required this.kawaraTile,
    required this.smoothSlate,
    required this.windowShadow,
  });

  final PhysicallyBasedMaterial ashlarTerrace;
  final PhysicallyBasedMaterial dressedGranite;
  final PhysicallyBasedMaterial charredCedar;
  final PhysicallyBasedMaterial warmTimber;
  final PhysicallyBasedMaterial boardwalkSubstructure;
  final PhysicallyBasedMaterial boardwalkPlanks;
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
    int depthLayer = 0,
  }) {
    final mat =
        PhysicallyBasedMaterial(baseColorTexture: albedo, normalTexture: normal)
          ..baseColorFactor = baseColorFactor
          ..metallicFactor = 0
          ..roughnessFactor = roughness
          ..depthLayer = depthLayer;
    if (normal != null) {
      mat.normalScale = normalScale;
    }
    return mat;
  }

  static Future<TsumaWallMaterialPalette> _createPalette() async {
    final results = await Future.wait([
      _tryLoadTexture('assets/textures/ashlar_terrace_stone.png'),
      _tryLoadTexture('assets/textures/ashlar_terrace_stone_normal.png'),
      _tryLoadTexture('assets/textures/cedar_timber.png'),
      _tryLoadTexture('assets/textures/cedar_timber_normal.png'),
      _tryLoadTexture('assets/textures/harbor_planks.png'),
      _tryLoadTexture('assets/textures/harbor_planks_normal.png'),
      _tryLoadTexture('assets/textures/shikkui_plaster.png'),
      _tryLoadTexture('assets/textures/shikkui_plaster_normal.png'),
      _tryLoadTexture('assets/textures/kawara_tile.png'),
      _tryLoadTexture('assets/textures/kawara_tile_normal.png'),
    ]);

    final ashlarAlb = results[0];
    final ashlarNrm = results[1];
    final cedarAlb = results[2];
    final cedarNrm = results[3];
    final planksAlb = results[4];
    final planksNrm = results[5];
    final shikkuiAlb = results[6];
    final shikkuiNrm = results[7];
    final kawaraAlb = results[8];
    final kawaraNrm = results[9];

    return TsumaWallMaterialPalette(
      ashlarTerrace: _makePbr(
        albedo: ashlarAlb,
        normal: ashlarNrm,
        baseColorFactor: Vector4(0.92, 0.90, 0.87, 1),
        roughness: 0.88,
        normalScale: 1.15,
      ),
      dressedGranite: _makePbr(
        albedo: ashlarAlb,
        normal: ashlarNrm,
        baseColorFactor: Vector4(0.70, 0.70, 0.69, 1),
        roughness: 0.86,
        normalScale: 0.95,
      ),
      charredCedar: _makePbr(
        albedo: cedarAlb,
        normal: cedarNrm,
        baseColorFactor: Vector4(0.22, 0.18, 0.16, 1),
        roughness: 0.78,
        normalScale: 0.90,
      ),
      warmTimber: _makePbr(
        albedo: cedarAlb,
        normal: cedarNrm,
        baseColorFactor: Vector4(0.62, 0.45, 0.31, 1),
        roughness: 0.80,
        normalScale: 0.92,
        depthLayer: 3,
      ),
      boardwalkSubstructure: _makePbr(
        albedo: cedarAlb,
        normal: cedarNrm,
        baseColorFactor: Vector4(0.62, 0.45, 0.31, 1),
        roughness: 0.80,
        normalScale: 0.92,
        depthLayer: 1,
      ),
      boardwalkPlanks: _makePbr(
        albedo: planksAlb,
        normal: planksNrm,
        baseColorFactor: Vector4(0.84, 0.70, 0.52, 1),
        roughness: 0.82,
        normalScale: 0.95,
        depthLayer: 2,
      ),
      shikkuiPlaster: _makePbr(
        albedo: shikkuiAlb,
        normal: shikkuiNrm,
        baseColorFactor: Vector4(0.76, 0.83, 0.96, 1),
        roughness: 0.86,
        normalScale: 0.55,
      ),
      kawaraTile: _makePbr(
        albedo: kawaraAlb,
        normal: kawaraNrm,
        baseColorFactor: Vector4(0.54, 0.64, 0.80, 1),
        roughness: 0.52,
        normalScale: 1.05,
      ),
      smoothSlate: _makePbr(
        albedo: shikkuiAlb,
        normal: shikkuiNrm,
        baseColorFactor: Vector4(0.038, 0.064, 0.115, 1),
        roughness: 0.58,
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

/// Plans either one smooth terrain-following continuous sweep (default) or
/// discrete *dan-chigai* stepped horizontal flights when `run.steppedFlights`
/// is explicitly enabled.
List<TsumaWallFlight> planMiteredWallFlights({
  required TsumaWallRunSpec run,
  required double Function(double x, double z) sampleGroundY,
}) {
  if (run.pointsXZ.length < 2) {
    return const [];
  }

  if (run.steppedFlights) {
    return _planSteppedFlights(run: run, sampleGroundY: sampleGroundY);
  }

  final maxStep = run.style == TsumaWallStyle.academyPilingBoardwalk
      ? 3.2
      : 2.6;
  final smoothPts = _subdivideAndFilletPolyline(
    run.pointsXZ,
    roundedIndices: run.roundedCornerIndices.toSet(),
    filletRadius: run.cornerFilletRadiusMeters,
    maxStep: maxStep,
  );
  if (smoothPts.length < 2) {
    return const [];
  }

  final n = smoothPts.length;
  final geom = _computePolylineMetrics(smoothPts);

  Vector2 vertexNormalAt(int i) {
    if (i == 0) return geom.normals.first;
    if (i == n - 1) return geom.normals.last;
    return geom.miters[i].normalized();
  }

  late final List<double> baseYPerPoint;
  List<double>? outerFootYPerPoint;

  if (run.style == TsumaWallStyle.sanctuaryTerraceAshlar) {
    final rawRim = List<double>.filled(n, 0);
    final rawOut = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final p = smoothPts[i];
      final outN = vertexNormalAt(i) * run.exteriorNormalSign;
      final inN = -outN;
      final yCenter = sampleGroundY(p.x, p.y);
      final yIn0 = sampleGroundY(p.x + inN.x * 2.4, p.y + inN.y * 2.4);
      final yIn1 = sampleGroundY(p.x + inN.x * 4.2, p.y + inN.y * 4.2);
      final yIn2 = sampleGroundY(p.x + inN.x * 5.6, p.y + inN.y * 5.6);
      final yOut = sampleGroundY(p.x + outN.x * 3.6, p.y + outN.y * 3.6);
      rawRim[i] =
          math.max(math.max(yCenter, yIn0), math.max(yIn1, yIn2)) + 0.02;
      rawOut[i] = yOut - 0.35;
    }
    baseYPerPoint = _laplacianSmoothY(
      rawRim,
      passes: 4,
      minPerPoint: [for (final r in rawRim) r - 0.03],
    );
    outerFootYPerPoint = [
      for (var i = 0; i < n; i++)
        math.min(rawOut[i], baseYPerPoint[i] - run.minTerraceHeightMeters),
    ];
  } else if (run.style == TsumaWallStyle.academyPilingBoardwalk) {
    final rawDeck = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final p = smoothPts[i];
      final inN = -vertexNormalAt(i) * run.exteriorNormalSign;
      final yCenter = sampleGroundY(p.x, p.y);
      final yIn1 = sampleGroundY(p.x + inN.x * 1.5, p.y + inN.y * 1.5);
      final yIn2 = sampleGroundY(p.x + inN.x * 2.4, p.y + inN.y * 2.4);
      final yOut = sampleGroundY(p.x - inN.x * 2.6, p.y - inN.y * 2.6);
      rawDeck[i] = run.raisedTerraceBoardwalk
          ? math.max(
              math.max(yCenter + 1.45, yIn1 + 1.25),
              math.max(yIn2 + 0.90, yOut + 1.55),
            )
          : math.max(
              math.max(yCenter + 1.20, yIn1 + 0.62),
              math.max(yIn2 + 0.35, yOut + 1.30),
            );
    }
    baseYPerPoint = _laplacianSmoothY(
      rawDeck,
      passes: 4,
      minPerPoint: [for (final r in rawDeck) r - 0.08],
    );
  } else {
    final rawY = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final p = smoothPts[i];
      rawY[i] = sampleGroundY(p.x, p.y) - 0.04;
    }
    baseYPerPoint = _laplacianSmoothY(
      rawY,
      passes: 3,
      minPerPoint: [for (final r in rawY) r - 0.14],
    );
  }

  return [
    TsumaWallFlight(
      id: '${run.id}_f0',
      style: run.style,
      pointsXZ: smoothPts,
      baseYPerPoint: baseYPerPoint,
      outerFootYPerPoint: outerFootYPerPoint,
      startOpen: true,
      endOpen: true,
      exteriorNormalSign: run.exteriorNormalSign,
      stairFractions: run.stairFractions,
      heightScale: run.heightScale,
      widthScale: run.widthScale,
      lateralOffsetMeters: 0,
    ),
  ];
}

List<double> _laplacianSmoothY(
  List<double> raw, {
  required int passes,
  required List<double> minPerPoint,
}) {
  final n = raw.length;
  var cur = List<double>.from(raw);
  for (var p = 0; p < passes; p++) {
    final next = List<double>.from(cur);
    for (var i = 1; i < n - 1; i++) {
      final avg = 0.25 * cur[i - 1] + 0.50 * cur[i] + 0.25 * cur[i + 1];
      next[i] = math.max(minPerPoint[i], avg);
    }
    cur = next;
  }
  return cur;
}

List<Vector2> _subdivideAndFilletPolyline(
  List<Vector2> anchors, {
  required Set<int> roundedIndices,
  required double filletRadius,
  required double maxStep,
}) {
  final n = anchors.length;
  final coarse = <Vector2>[Vector2.copy(anchors.first)];

  for (var i = 1; i < n - 1; i++) {
    final prev = anchors[i - 1];
    final cur = anchors[i];
    final next = anchors[i + 1];
    final vIn = cur - prev;
    final vOut = next - cur;
    final lIn = vIn.length;
    final lOut = vOut.length;

    if (roundedIndices.contains(i) &&
        filletRadius > 0.2 &&
        lIn > 0.5 &&
        lOut > 0.5) {
      final tIn = vIn / lIn;
      final tOut = vOut / lOut;
      final dot = tIn.dot(tOut).clamp(-0.999, 0.999);
      final turnAng = math.acos(dot);
      if (turnAng > 0.08 && turnAng < math.pi - 0.08) {
        final halfTan = math.tan(turnAng * 0.5);
        final maxSetback = 0.38 * math.min(lIn, lOut);
        final setback = math.min(maxSetback, filletRadius * halfTan);
        final arcStart = cur - tIn * setback;
        final arcEnd = cur + tOut * setback;
        coarse.add(arcStart);
        const arcSegs = 6;
        for (var s = 1; s < arcSegs; s++) {
          final u = s / arcSegs;
          // Quadratic Bezier fillet tangent cleanly to both incoming legs.
          final p01 = arcStart + (cur - arcStart) * u;
          final p12 = cur + (arcEnd - cur) * u;
          coarse.add(p01 + (p12 - p01) * u);
        }
        coarse.add(arcEnd);
        continue;
      }
    }
    coarse.add(Vector2.copy(cur));
  }
  coarse.add(Vector2.copy(anchors.last));

  // Subdivide straight spans so terrain contours curve cleanly.
  final out = <Vector2>[Vector2.copy(coarse.first)];
  for (var i = 0; i < coarse.length - 1; i++) {
    final a = coarse[i];
    final b = coarse[i + 1];
    final L = (b - a).length;
    if (L < 0.04) continue;
    final nSub = math.max(1, (L / maxStep).ceil());
    for (var s = 1; s < nSub; s++) {
      out.add(a + (b - a) * (s / nSub));
    }
    out.add(Vector2.copy(b));
  }
  return out;
}

List<TsumaWallFlight> _planSteppedFlights({
  required TsumaWallRunSpec run,
  required double Function(double x, double z) sampleGroundY,
}) {
  final isTerrace = run.style == TsumaWallStyle.sanctuaryTerraceAshlar;
  final maxDelta = isTerrace ? 0.90 : 0.55;
  final minStepLen = isTerrace ? 9.0 : 7.0;

  final subdivided = <Vector2>[Vector2.copy(run.pointsXZ.first)];
  for (var i = 0; i < run.pointsXZ.length - 1; i++) {
    final a = run.pointsXZ[i];
    final b = run.pointsXZ[i + 1];
    final d = b - a;
    final len = d.length;
    if (len < 1e-4) continue;
    var sStart = 0.0;
    var minY = sampleGroundY(a.x, a.y);
    var maxY = minY;
    const step = 2.0;
    for (var s = step; s < len - 0.5; s += step) {
      final p = a + d * (s / len);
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
  if (subdivided.length < 2) return const [];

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

  final nFlights = rawFlights.length;
  final ptsPerFlight = [
    for (final f in rawFlights) [for (final p in f.pts) Vector2.copy(p)],
  ];
  final startOpen = List<bool>.filled(nFlights, true);
  final endOpen = List<bool>.filled(nFlights, true);
  final cornerCover = (isTerrace ? 0.78 : 0.55) * run.widthScale;

  for (var i = 0; i < nFlights - 1; i++) {
    final ptsA = ptsPerFlight[i];
    final ptsB = ptsPerFlight[i + 1];
    final tIn = (ptsA.last - ptsA[ptsA.length - 2]).normalized();
    final tOut = (ptsB[1] - ptsB.first).normalized();
    final angleRad = math.acos(tIn.dot(tOut).clamp(-1.0, 1.0));
    final angledStep = angleRad > (15.0 * math.pi / 180.0);

    if (rawFlights[i + 1].baseY > rawFlights[i].baseY) {
      endOpen[i] = false;
      startOpen[i + 1] = true;
      if (angledStep) ptsB.first -= tOut * cornerCover;
    } else {
      endOpen[i] = true;
      if (angledStep) ptsA.last += tIn * cornerCover;
      startOpen[i + 1] = false;
    }
  }

  return [
    for (var i = 0; i < nFlights; i++)
      TsumaWallFlight(
        id: '${run.id}_f$i',
        style: run.style,
        pointsXZ: ptsPerFlight[i],
        baseYPerPoint: List<double>.filled(
          ptsPerFlight[i].length,
          rawFlights[i].baseY,
        ),
        startOpen: startOpen[i],
        endOpen: endOpen[i],
        exteriorNormalSign: run.exteriorNormalSign,
        isSmoothTerrainRun: false,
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
      appendMiteredWallFlight(buffers, flight, sampleGroundY: sampleGroundY);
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
    'tsuma_g07_ashlar_terrace',
    buffers.ashlarTerrace,
    mat.ashlarTerrace,
  );
  addBucket(
    'tsuma_g07_dressed_granite',
    buffers.dressedGranite,
    mat.dressedGranite,
  );
  addBucket('tsuma_g07_charred_cedar', buffers.charredCedar, mat.charredCedar);
  addBucket('tsuma_g07_warm_timber', buffers.warmTimber, mat.warmTimber);
  addBucket(
    'tsuma_g07_boardwalk_substructure',
    buffers.boardwalkSubstructure,
    mat.boardwalkSubstructure,
  );
  addBucket(
    'tsuma_g07_boardwalk_planks',
    buffers.boardwalkPlanks,
    mat.boardwalkPlanks,
  );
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

/// Appends one continuous or stepped [flight] directly into [buffers].
void appendMiteredWallFlight(
  TsumaWallMeshBuffers buffers,
  TsumaWallFlight flight, {
  double Function(double x, double z)? sampleGroundY,
}) {
  if (flight.pointsXZ.length < 2) {
    return;
  }

  final cleanPts = <Vector2>[];
  final cleanY = <double>[];
  final cleanFootY = flight.outerFootYPerPoint != null ? <double>[] : null;
  for (var i = 0; i < flight.pointsXZ.length; i++) {
    final p = flight.pointsXZ[i];
    final y = i < flight.baseYPerPoint.length
        ? flight.baseYPerPoint[i]
        : flight.baseY;
    if (cleanPts.isEmpty ||
        i == flight.pointsXZ.length - 1 ||
        (p - cleanPts.last).length > 0.05) {
      cleanPts.add(Vector2.copy(p));
      cleanY.add(y);
      if (cleanFootY != null) {
        final fy = i < flight.outerFootYPerPoint!.length
            ? flight.outerFootYPerPoint![i]
            : y - 4.8;
        cleanFootY.add(fy);
      }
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

  switch (flight.style) {
    case TsumaWallStyle.estateTsujibeiPlaster:
      _appendEstateWallFlight(
        buffers,
        flight,
        pts,
        cleanY,
        geom,
        withWainscot: false,
      );
    case TsumaWallStyle.estateTsujibeiWainscot:
      _appendEstateWallFlight(
        buffers,
        flight,
        pts,
        cleanY,
        geom,
        withWainscot: true,
      );
    case TsumaWallStyle.sanctuaryTerraceAshlar:
      _appendSanctuaryTerraceFlight(
        buffers,
        flight,
        pts,
        cleanY,
        cleanFootY ?? [for (final y in cleanY) y - 4.8],
        geom,
      );
    case TsumaWallStyle.academyPilingBoardwalk:
      _appendAcademyBoardwalkFlight(
        buffers,
        flight,
        pts,
        cleanY,
        geom,
        sampleGroundY: sampleGroundY,
      );
  }
}

// ---------------------------------------------------------------------------
// KIT W1: ESTATE TSUJIBEI CONTINUOUS TERRAIN-FOLLOWING WALL (OPTION 1A / 1B)
// ---------------------------------------------------------------------------
void _appendEstateWallFlight(
  TsumaWallMeshBuffers b,
  TsumaWallFlight flight,
  List<Vector2> pts,
  List<double> yBase,
  _PolylineMetrics geom, {
  required bool withWainscot,
}) {
  final nPts = pts.length;
  final hs = flight.heightScale;
  final ws = flight.widthScale;
  double dy(double base, double z) => base + (z > 0 ? z * hs : z);

  // 1. Slim ~22 cm fine cut-ashlar curb (extending deeply underground)
  _addTerrainSweptStrip(
    b.ashlarTerrace,
    pts,
    geom,
    yBase,
    (i, p, bz) => [
      (-0.46 * ws, dy(bz, -1.50)),
      (0.46 * ws, dy(bz, -1.50)),
      (0.44 * ws, dy(bz, 0.19)),
      (0.39 * ws, dy(bz, 0.240)),
      (-0.39 * ws, dy(bz, 0.240)),
      (-0.44 * ws, dy(bz, 0.19)),
    ],
    uScale: 0.52,
    vScale: 0.52,
    levelWorldV: true,
    vRefList: yBase,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 2. Cedar ground sill (+0.242 .. +0.340 m)
  final trimPts = _insetOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.025 : 0.0,
    flight.endOpen ? 0.025 : 0.0,
  );
  final trimGeom = _computePolylineMetrics(trimPts);
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    yBase,
    (i, p, bz) => [
      (-0.43 * ws, dy(bz, 0.242)),
      (0.43 * ws, dy(bz, 0.242)),
      (0.43 * ws, dy(bz, 0.340)),
      (-0.43 * ws, dy(bz, 0.340)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  late final double plasterBot;
  if (withWainscot) {
    // Option 1B: short ~0.60 m charred-cedar vertical wainscot + beveled rail
    _addTerrainSweptStrip(
      b.charredCedar,
      trimPts,
      trimGeom,
      yBase,
      (i, p, bz) => [
        (-0.40 * ws, dy(bz, 0.342)),
        (0.40 * ws, dy(bz, 0.342)),
        (0.40 * ws, dy(bz, 0.900)),
        (-0.40 * ws, dy(bz, 0.900)),
      ],
      uScale: 0.80,
      vScale: 0.80,
      swapUv: true,
      capStart: false,
      capEnd: false,
    );
    _addTerrainSweptStrip(
      b.charredCedar,
      trimPts,
      trimGeom,
      yBase,
      (i, p, bz) => [
        (-0.44 * ws, dy(bz, 0.902)),
        (0.44 * ws, dy(bz, 0.902)),
        (0.44 * ws, dy(bz, 0.942)),
        (0.40 * ws, dy(bz, 0.980)),
        (-0.40 * ws, dy(bz, 0.980)),
        (-0.44 * ws, dy(bz, 0.942)),
      ],
      uScale: 0.55,
      vScale: 0.55,
      capStart: false,
      capEnd: false,
    );
    // Vertical battens spaced cleanly along smooth arc length
    final nBat = math.max(6, (geom.totalS / 0.50).floor());
    final up3 = Vector3(0, 1, 0);
    for (var ib = 1; ib < nBat; ib++) {
      final sq = geom.totalS * (ib / nBat);
      if (_isNearSharpCorner(geom, sq, 0.36)) continue;
      final smp = _samplePolylineAtS(pts, yBase, geom, sq);
      final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
      final n3 = Vector3(smp.normal.x, 0, smp.normal.y);
      for (final side in const [-1.0, 1.0]) {
        final bp = smp.posXZ + smp.normal * (side * 0.412 * ws);
        _addOrientedBox(
          b.charredCedar,
          center: Vector3(bp.x, dy(smp.y, 0.62), bp.y),
          xAxis: t3,
          yAxis: up3,
          zAxis: n3,
          sx: 0.040,
          sy: 0.54 * hs,
          sz: 0.024,
          uvScale: 0.75,
          verticalGrain: true,
        );
      }
    }
    plasterBot = 0.982;
  } else {
    plasterBot = 0.342;
  }

  // 3. Cream shikkui plaster panel + tie beam + top plate
  _addTerrainSweptStrip(
    b.shikkuiPlaster,
    pts,
    geom,
    yBase,
    (i, p, bz) => [
      (-0.37 * ws, dy(bz, plasterBot)),
      (0.37 * ws, dy(bz, plasterBot)),
      (0.37 * ws, dy(bz, 2.74)),
      (0.00, dy(bz, 3.28)),
      (-0.37 * ws, dy(bz, 2.74)),
    ],
    uScale: 0.34,
    vScale: 0.34,
    levelWorldV: true,
    vRefList: yBase,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    yBase,
    (i, p, bz) => [
      (-0.41 * ws, dy(bz, 2.18)),
      (0.41 * ws, dy(bz, 2.18)),
      (0.41 * ws, dy(bz, 2.28)),
      (-0.41 * ws, dy(bz, 2.28)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    yBase,
    (i, p, bz) => [
      (-0.43 * ws, dy(bz, 2.66)),
      (0.43 * ws, dy(bz, 2.66)),
      (0.43 * ws, dy(bz, 2.78)),
      (-0.43 * ws, dy(bz, 2.78)),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  // Corner & open-end hashira posts (full wall height above sill)
  _emitContinuousCornerAndEndPosts(
    b.charredCedar,
    pts: pts,
    yBase: yBase,
    geom: geom,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    postBotZ: 0.345 * hs,
    postTopZ: 2.735 * hs,
    postSize: 0.16,
    postHalfW: 0.385 * ws,
    endSealBotZ: withWainscot ? 0.345 * hs : null,
    endSealTopZ: withWainscot ? 0.985 * hs : null,
    endSealWidth: withWainscot ? 0.80 * ws : null,
  );

  // Regular plumb bay posts spaced evenly between sharp corners/ends
  final bayPostBot = (withWainscot ? 0.985 : 0.345) * hs;
  final bayPostTop = 2.655 * hs;
  final up3 = Vector3(0, 1, 0);
  final marks = _sharpCornerMarks(nPts, geom);
  for (var mi = 0; mi < marks.length - 1; mi++) {
    final sA = geom.cumS[marks[mi]];
    final sB = geom.cumS[marks[mi + 1]];
    final span = sB - sA;
    if (span <= 1.2) continue;
    final nBays = math.max(1, (span / 2.65).round());
    for (var bi = 1; bi < nBays; bi++) {
      final sq = sA + span * (bi / nBays);
      final smp = _samplePolylineAtS(pts, yBase, geom, sq);
      final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
      final n3 = Vector3(smp.normal.x, 0, smp.normal.y);
      _addOrientedBox(
        b.charredCedar,
        center: Vector3(
          smp.posXZ.x,
          smp.y + 0.5 * (bayPostBot + bayPostTop),
          smp.posXZ.y,
        ),
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.15,
        sy: bayPostTop - bayPostBot,
        sz: 0.80 * ws,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }
  }

  _emitContinuousRoofAndDetails(
    b,
    pts: pts,
    yBase: yBase,
    geom: geom,
    eaveHalfW: 0.98 * ws,
    eaveBaseZ: 2.76 * hs,
    ridgeZ: 3.45 * hs,
    muneH: 0.18 * hs,
    muneW: 0.115 * ws,
    postTopZ: 2.72 * hs,
    postHalfW: 0.38 * ws,
    rafterPitch: 0.46,
    ribPitch: 0.33,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    gableScale: 1,
    hs: hs,
    ws: ws,
  );
}

// ---------------------------------------------------------------------------
// KIT W2: TEMPLE TO AMATERASU ELEVATED FINE-ASHLAR TERRACE + PARAPET
// ---------------------------------------------------------------------------
void _appendSanctuaryTerraceFlight(
  TsumaWallMeshBuffers b,
  TsumaWallFlight flight,
  List<Vector2> pts,
  List<double> rimY,
  List<double> footY,
  _PolylineMetrics geom,
) {
  final nPts = pts.length;
  final hs = flight.heightScale;
  final ws = flight.widthScale;
  final sOut = flight.exteriorNormalSign >= 0 ? 1.0 : -1.0;

  double terraceOuterW(double y, double fY, double rY) {
    final zBotRef = fY - 1.80;
    final span = math.max(0.10, rY - zBotRef);
    final exposedH = span.clamp(3.0, 9.0);
    final topW = 0.62 * ws;
    final botW = (0.62 + 0.21 * exposedH) * ws;
    final t = ((y - zBotRef) / span).clamp(0.0, 1.0);
    return topW + (botW - topW) * math.pow(1.0 - t, 1.35);
  }

  List<(double, double)> orientProfile(List<(double, double)> outwardFirst) {
    final mapped = [for (final (wOut, y) in outwardFirst) (sOut * wOut, y)];
    return sOut >= 0 ? mapped : mapped.reversed.toList();
  }

  // 1. Asymmetric battered fine-ashlar retaining terrace (outside cliff only!)
  _addTerrainSweptStrip(
    b.ashlarTerrace,
    pts,
    geom,
    rimY,
    (i, p, rz) {
      final fY = footY[i];
      final zBot = fY - 1.80;
      final prof = <(double, double)>[
        (-0.56 * ws, zBot),
        for (final tf in const [0.0, 0.25, 0.50, 0.75, 1.0])
          (
            terraceOuterW(zBot + (rz - zBot) * tf, fY, rz),
            zBot + (rz - zBot) * tf,
          ),
        (-0.54 * ws, rz),
      ];
      return orientProfile(prof);
    },
    uScale: 0.68,
    vScale: 0.68,
    levelWorldV: true,
    vRefList: rimY,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 2. Solid dressed granite rim coping flush with interior courtyard
  _addTerrainSweptStrip(
    b.dressedGranite,
    pts,
    geom,
    rimY,
    (i, p, rz) => orientProfile([
      (-0.56 * ws, rz + 0.002),
      (0.67 * ws, rz + 0.002),
      (0.65 * ws, rz + 0.090),
      (0.57 * ws, rz + 0.140),
      (-0.50 * ws, rz + 0.140),
      (-0.55 * ws, rz + 0.090),
    ]),
    uScale: 0.55,
    vScale: 0.55,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 2b. Paved sanctuary perimeter walkway hiding interior scarp transition
  _addTerrainSweptStrip(
    b.dressedGranite,
    pts,
    geom,
    rimY,
    (i, p, rz) => orientProfile([
      (-1.85 * ws, rz - 2.80),
      (-0.57 * ws, rz - 2.80),
      (-0.57 * ws, rz + 0.095),
      (-1.55 * ws, rz + 0.095),
      (-1.85 * ws, rz - 0.65),
    ]),
    uScale: 0.45,
    vScale: 0.45,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );

  // 3. Full-height solid dressed sangi-zumi quoins on convex outer corners
  for (var ci = 1; ci < nPts - 1; ci++) {
    if (!geom.sharpCorner[ci]) continue;
    // Convex exterior corner iff turnSign matches outward exterior normal sign.
    if (geom.turnSigns[ci] * sOut < 0.5) continue;

    final p = pts[ci];
    final rz = rimY[ci];
    final fY = footY[ci];
    final mOut = geom.miters[ci] * sOut;
    final nInOut = geom.normals[ci - 1] * sOut;
    final nOutOut = geom.normals[ci] * sOut;
    final tIn = geom.tangents[ci - 1];
    final tOut = geom.tangents[ci];
    final lenIn = geom.segLengths[ci - 1];
    final lenOut = geom.segLengths[ci];

    final zQBot = fY - 0.30;
    final exposedH = (rz - 0.012) - zQBot;
    if (exposedH < 1.2) continue;
    final nCourses = (exposedH / 0.34).round().clamp(10, 16);
    final courseH = exposedH / nCourses;

    for (var c = 0; c < nCourses; c++) {
      final y0 = zQBot + c * courseH + 0.010;
      final y1 = math.min(rz - 0.012, zQBot + (c + 1) * courseH - 0.010);
      if (y1 <= y0 + 0.04) continue;
      final wb = terraceOuterW(y0, fY, rz) + 0.035 * ws;
      final wt = terraceOuterW(y1, fY, rz) + 0.035 * ws;
      const wBur = 0.22;
      final lIn = math.min(c.isEven ? 0.68 : 0.36, 0.36 * lenIn);
      final lOut = math.min(c.isEven ? 0.36 : 0.68, 0.36 * lenOut);
      const uvBox = (0.15, 0.15, 0.85, 0.85);

      final q0b = p + mOut * wb;
      final q3b = p + mOut * wBur;
      final q1b = p - tIn * lIn + nInOut * wb;
      final q2b = p - tIn * lIn + nInOut * wBur;
      final q0t = p + mOut * wt;
      final q3t = p + mOut * wBur;
      final q1t = p - tIn * lIn + nInOut * wt;
      final q2t = p - tIn * lIn + nInOut * wBur;
      _addBatteredQuadPrism(
        b.dressedGranite,
        botXZ: [q0b, q1b, q2b, q3b],
        topXZ: [q0t, q1t, q2t, q3t],
        yBot: y0,
        yTop: y1,
        uvBox: uvBox,
      );

      final q5b = p + tOut * lOut + nOutOut * wb;
      final q4b = p + tOut * lOut + nOutOut * wBur;
      final q5t = p + tOut * lOut + nOutOut * wt;
      final q4t = p + tOut * lOut + nOutOut * wBur;
      _addBatteredQuadPrism(
        b.dressedGranite,
        botXZ: [q0b, q3b, q4b, q5b],
        topXZ: [q0t, q3t, q4t, q5t],
        yBot: y0,
        yTop: y1,
        uvBox: uvBox,
      );
    }
  }

  // 4. Upper continuous parapet wall riding along courtyard rim (+0.14..+1.52)
  final trimPts = _insetOpenEnds(
    pts,
    geom,
    flight.startOpen ? 0.025 : 0.0,
    flight.endOpen ? 0.025 : 0.0,
  );
  final trimGeom = _computePolylineMetrics(trimPts);
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    rimY,
    (i, p, rz) => [
      (-0.46 * ws, rz + 0.142 * hs),
      (0.46 * ws, rz + 0.142 * hs),
      (0.46 * ws, rz + 0.280 * hs),
      (-0.46 * ws, rz + 0.280 * hs),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addTerrainSweptStrip(
    b.shikkuiPlaster,
    pts,
    geom,
    rimY,
    (i, p, rz) => [
      (-0.40 * ws, rz + 0.282 * hs),
      (0.40 * ws, rz + 0.282 * hs),
      (0.40 * ws, rz + 1.48 * hs),
      (0.00, rz + 2.02 * hs),
      (-0.40 * ws, rz + 1.48 * hs),
    ],
    uScale: 0.34,
    vScale: 0.34,
    levelWorldV: true,
    vRefList: rimY,
    capStart: flight.startOpen,
    capEnd: flight.endOpen,
  );
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    rimY,
    (i, p, rz) => [
      (-0.44 * ws, rz + 1.12 * hs),
      (0.44 * ws, rz + 1.12 * hs),
      (0.44 * ws, rz + 1.22 * hs),
      (-0.44 * ws, rz + 1.22 * hs),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );
  _addTerrainSweptStrip(
    b.charredCedar,
    trimPts,
    trimGeom,
    rimY,
    (i, p, rz) => [
      (-0.46 * ws, rz + 1.40 * hs),
      (0.46 * ws, rz + 1.40 * hs),
      (0.46 * ws, rz + 1.52 * hs),
      (-0.46 * ws, rz + 1.52 * hs),
    ],
    uScale: 0.55,
    vScale: 0.55,
    capStart: false,
    capEnd: false,
  );

  // Corner & open-end parapet hashira posts
  _emitContinuousCornerAndEndPosts(
    b.charredCedar,
    pts: pts,
    yBase: rimY,
    geom: geom,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    postBotZ: 0.285 * hs,
    postTopZ: 1.475 * hs,
    postSize: 0.17,
    postHalfW: 0.415 * ws,
  );

  // Equal-span bay posts & centered recessed barred renji-koshi windows
  final up3 = Vector3(0, 1, 0);
  final marks = _sharpCornerMarks(nPts, geom);
  for (var mi = 0; mi < marks.length - 1; mi++) {
    final sA = geom.cumS[marks[mi]];
    final sB = geom.cumS[marks[mi + 1]];
    final span = sB - sA;
    if (span <= 1.2) continue;
    final nBays = math.max(1, (span / 2.85).round());
    final bayL = span / nBays;

    for (var bi = 1; bi < nBays; bi++) {
      final sq = sA + bayL * bi;
      final smp = _samplePolylineAtS(pts, rimY, geom, sq);
      final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
      final n3 = Vector3(smp.normal.x, 0, smp.normal.y);
      _addOrientedBox(
        b.charredCedar,
        center: Vector3(smp.posXZ.x, smp.y + 0.84 * hs, smp.posXZ.y),
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.16,
        sy: 1.12 * hs,
        sz: 0.88 * ws,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }

    if (bayL >= 1.85) {
      for (var bi = 0; bi < nBays; bi++) {
        final bayKind = (bi + mi) % 3;
        if (bayKind == 0) {
          // Solid unbroken plaster bay for authentic defensive rhythm.
          continue;
        }
        final sqMid = sA + (bi + 0.5) * bayL;
        final smp = _samplePolylineAtS(pts, rimY, geom, sqMid);
        final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
        final n3 = Vector3(smp.normal.x, 0, smp.normal.y);
        final midXZ = smp.posXZ;
        final tk = smp.tangent;
        final nk = smp.normal;
        final rz = smp.y;

        if (bayKind == 1) {
          // Narrow vertical arrow/gun sama loophole slit with flush framing.
          for (final side in const [-1.0, 1.0]) {
            final wc = midXZ + nk * (side * 0.408 * ws);
            _addOrientedBox(
              b.windowShadow,
              center: Vector3(wc.x, rz + 0.80 * hs, wc.y),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.20,
              sy: 0.396 * hs,
              sz: 0.014,
              uvScale: 1,
            );
            final lc = midXZ + nk * (side * 0.428 * ws);
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(lc.x, rz + 1.032 * hs, lc.y),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.308,
              sy: 0.056 * hs,
              sz: 0.054,
              uvScale: 0.65,
            );
            final sc = midXZ + nk * (side * 0.430 * ws);
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(sc.x, rz + 0.568 * hs, sc.y),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.308,
              sy: 0.056 * hs,
              sz: 0.058,
              uvScale: 0.65,
            );
            for (final ds in const [-0.13, 0.13]) {
              final jc = midXZ + tk * ds + nk * (side * 0.424 * ws);
              _addOrientedBox(
                b.charredCedar,
                center: Vector3(jc.x, rz + 0.80 * hs, jc.y),
                xAxis: t3,
                yAxis: up3,
                zAxis: n3,
                sx: 0.048,
                sy: 0.408 * hs,
                sz: 0.046,
                uvScale: 0.65,
                verticalGrain: true,
              );
            }
          }
          continue;
        }

        // Tight flush-framed barred renji-koshi bay (zero mustache overhang).
        for (final side in const [-1.0, 1.0]) {
          final wc = midXZ + nk * (side * 0.408 * ws);
          _addOrientedBox(
            b.windowShadow,
            center: Vector3(wc.x, rz + 0.80 * hs, wc.y),
            xAxis: t3,
            yAxis: up3,
            zAxis: n3,
            sx: 0.68,
            sy: 0.368 * hs,
            sz: 0.014,
            uvScale: 1,
          );
          for (final ds in const [-0.225, -0.075, 0.075, 0.225]) {
            final bc = midXZ + tk * ds + nk * (side * 0.432 * ws);
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(bc.x, rz + 0.80 * hs, bc.y),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.036,
              sy: 0.376 * hs,
              sz: 0.028,
              uvScale: 0.75,
              verticalGrain: true,
            );
          }
          final lc = midXZ + nk * (side * 0.430 * ws);
          _addOrientedBox(
            b.charredCedar,
            center: Vector3(lc.x, rz + 1.022 * hs, lc.y),
            xAxis: t3,
            yAxis: up3,
            zAxis: n3,
            sx: 0.828,
            sy: 0.064 * hs,
            sz: 0.064,
            uvScale: 0.65,
          );
          final sc = midXZ + nk * (side * 0.432 * ws);
          _addOrientedBox(
            b.charredCedar,
            center: Vector3(sc.x, rz + 0.578 * hs, sc.y),
            xAxis: t3,
            yAxis: up3,
            zAxis: n3,
            sx: 0.828,
            sy: 0.068 * hs,
            sz: 0.068,
            uvScale: 0.65,
          );
          for (final ds in const [-0.38, 0.38]) {
            final jc = midXZ + tk * ds + nk * (side * 0.426 * ws);
            _addOrientedBox(
              b.charredCedar,
              center: Vector3(jc.x, rz + 0.80 * hs, jc.y),
              xAxis: t3,
              yAxis: up3,
              zAxis: n3,
              sx: 0.068,
              sy: 0.380 * hs,
              sz: 0.056,
              uvScale: 0.65,
              verticalGrain: true,
            );
          }
        }
      }
    }
  }

  _emitContinuousRoofAndDetails(
    b,
    pts: pts,
    yBase: rimY,
    geom: geom,
    eaveHalfW: 1.08 * ws,
    eaveBaseZ: 1.50 * hs,
    ridgeZ: 2.22 * hs,
    muneH: 0.20 * hs,
    muneW: 0.125 * ws,
    postTopZ: 1.47 * hs,
    postHalfW: 0.41 * ws,
    rafterPitch: 0.48,
    ribPitch: 0.35,
    startOpen: flight.startOpen,
    endOpen: flight.endOpen,
    gableScale: 1.08,
    hs: hs,
    ws: ws,
  );
}

// ---------------------------------------------------------------------------
// KIT B3: KAKITA DUELING ACADEMY RAISED WOODEN PILING BOARDWALK
// ---------------------------------------------------------------------------
void _appendAcademyBoardwalkFlight(
  TsumaWallMeshBuffers b,
  TsumaWallFlight flight,
  List<Vector2> pts,
  List<double> deckY,
  _PolylineMetrics geom, {
  double Function(double x, double z)? sampleGroundY,
}) {
  final ws = flight.widthScale;
  final halfW = 1.40 * ws;
  final sOut = flight.exteriorNormalSign >= 0 ? 1.0 : -1.0;
  final outHalfW = sOut * (halfW - 0.10 * ws);
  final up3 = Vector3(0, 1, 0);

  // 1. Continuous 2.80 m boardwalk plank deck (deckY - 0.10 .. deckY)
  _addTerrainSweptStrip(
    b.boardwalkPlanks,
    pts,
    geom,
    deckY,
    (i, p, dz) => [
      (-halfW, dz - 0.10),
      (halfW, dz - 0.10),
      (halfW, dz),
      (-halfW, dz),
    ],
    uScale: 0.55,
    vScale: 0.55,
  );

  // 2. Longitudinal outer & inner ledger girders (below plank soffit)
  for (final lat in [-(halfW - 0.14 * ws), (halfW - 0.14 * ws)]) {
    _addTerrainSweptStrip(
      b.boardwalkSubstructure,
      pts,
      geom,
      deckY,
      (i, p, dz) => [
        (lat - 0.10 * ws, dz - 0.36),
        (lat + 0.10 * ws, dz - 0.36),
        (lat + 0.10 * ws, dz - 0.18),
        (lat - 0.10 * ws, dz - 0.18),
      ],
      uScale: 0.55,
      vScale: 0.55,
    );
  }

  // Compute sorted open stairhead gaps along totalS
  const stairHalfOpen = 1.12;
  final stairSList = <double>[
    for (final f in flight.stairFractions) (f.clamp(0.08, 0.92)) * geom.totalS,
  ]..sort();

  bool inStairGap(double sQuery, [double pad = 0.16]) {
    for (final sStair in stairSList) {
      if ((sQuery - sStair).abs() < stairHalfOpen + pad) {
        return true;
      }
    }
    return false;
  }

  // 3. Outer ran-kan handrail + mid-rail split cleanly around each stairhead
  final railSpans = <(double, double)>[];
  var cursorS = 0.0;
  for (final sStair in stairSList) {
    final g0 = math.max(cursorS, sStair - stairHalfOpen);
    final g1 = math.min(geom.totalS, sStair + stairHalfOpen);
    if (g0 > cursorS + 0.4) {
      railSpans.add((cursorS, g0));
    }
    cursorS = math.max(cursorS, g1);
  }
  if (geom.totalS > cursorS + 0.4) {
    railSpans.add((cursorS, geom.totalS));
  }

  for (final (s0, s1) in railSpans) {
    final sliced = _slicePolylineWithYByS(pts, deckY, geom, s0, s1);
    if (sliced.pts.length < 2) continue;
    final rGeom = _computePolylineMetrics(sliced.pts);
    for (final (yOff, h, w) in const [
      (0.98, 0.08, 0.10),
      (0.48, 0.055, 0.06),
    ]) {
      _addTerrainSweptStrip(
        b.warmTimber,
        sliced.pts,
        rGeom,
        sliced.yList,
        (i, p, dz) => [
          (outHalfW - w * 0.5, dz + yOff - h * 0.5),
          (outHalfW + w * 0.5, dz + yOff - h * 0.5),
          (outHalfW + w * 0.5, dz + yOff + h * 0.5),
          (outHalfW - w * 0.5, dz + yOff + h * 0.5),
        ],
        uScale: 0.55,
        vScale: 0.55,
      );
    }
  }

  // Flanking stairhead newel posts + dark iron post caps at every stair opening
  void emitRailingNewel(Vector2 posXZ, double dy, Vector2 t, Vector2 n) {
    final t3 = Vector3(t.x, 0, t.y);
    final n3 = Vector3(n.x, 0, n.y);
    final np = posXZ + n * outHalfW;
    _addOrientedBox(
      b.warmTimber,
      center: Vector3(np.x, dy + 0.565, np.y),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.12,
      sy: 1.07,
      sz: 0.12,
      uvScale: 0.55,
      verticalGrain: true,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(np.x, dy + 1.097, np.y),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.14,
      sy: 0.05,
      sz: 0.14,
      uvScale: 0.6,
    );
  }

  for (final sStair in stairSList) {
    for (final edgeS in [
      math.max<double>(0, sStair - stairHalfOpen),
      math.min(geom.totalS, sStair + stairHalfOpen),
    ]) {
      final smp = _samplePolylineAtS(pts, deckY, geom, edgeS);
      emitRailingNewel(smp.posXZ, smp.y, smp.tangent, smp.normal);
    }
  }

  // 4. Marsh pilings, cross-girders, X-bracing, bent newels & balusters
  final nBents = math.max(4, (geom.totalS / 3.4).round());
  final bents = <({Vector2 pOut, double deckY, Vector2 n})>[];

  for (var ib = 0; ib <= nBents; ib++) {
    final sq = geom.totalS * (ib / nBents);
    final smp = _samplePolylineAtS(pts, deckY, geom, sq);
    final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
    final n3 = Vector3(smp.normal.x, 0, smp.normal.y);
    final pOut = smp.posXZ + smp.normal * (sOut * (halfW - 0.14 * ws));
    final pIn = smp.posXZ - smp.normal * (sOut * (halfW - 0.14 * ws));

    for (final px in [pIn, pOut]) {
      final gPiling = sampleGroundY != null
          ? sampleGroundY(px.x, px.y)
          : smp.y - 1.5;
      final pTop = smp.y - 0.18;
      final pBot = math.min(pTop - 0.90, gPiling - 0.35);
      final pH = math.max(0.90, pTop - pBot);
      _addOrientedBox(
        b.boardwalkSubstructure,
        center: Vector3(px.x, pTop - pH * 0.5, px.y),
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.21,
        sy: pH,
        sz: 0.21,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }
    _addOrientedBox(
      b.boardwalkSubstructure,
      center: Vector3(smp.posXZ.x, smp.y - 0.275, smp.posXZ.y),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.18,
      sy: 0.18,
      sz: halfW * 2.0 + 0.14 * ws,
      uvScale: 0.55,
    );

    if (!inStairGap(sq)) {
      emitRailingNewel(smp.posXZ, smp.y, smp.tangent, smp.normal);
    }
    bents.add((pOut: pOut, deckY: smp.y, n: smp.normal * sOut));

    if (ib < nBents) {
      final nextSq = geom.totalS * ((ib + 1) / nBents);
      for (final frac in const [0.25, 0.50, 0.75]) {
        final bsq = sq + (nextSq - sq) * frac;
        if (inStairGap(bsq)) continue;
        final bs = _samplePolylineAtS(pts, deckY, geom, bsq);
        final bw = bs.posXZ + bs.normal * outHalfW;
        _addOrientedBox(
          b.warmTimber,
          center: Vector3(bw.x, bs.y + 0.525, bw.y),
          xAxis: Vector3(bs.tangent.x, 0, bs.tangent.y),
          yAxis: up3,
          zAxis: Vector3(bs.normal.x, 0, bs.normal.y),
          sx: 0.055,
          sy: 0.95,
          sz: 0.055,
          uvScale: 0.6,
          verticalGrain: true,
        );
      }
    }
  }

  // Diagonal X-bracing between adjacent exterior pilings (non-coplanar lap)
  for (var ib = 0; ib < bents.length - 1; ib++) {
    final bA = bents[ib];
    final bB = bents[ib + 1];
    final pA = bA.pOut;
    final pB = bB.pOut;
    final gA = sampleGroundY != null
        ? sampleGroundY(pA.x, pA.y)
        : bA.deckY - 1.5;
    final gB = sampleGroundY != null
        ? sampleGroundY(pB.x, pB.y)
        : bB.deckY - 1.5;
    final gMid = sampleGroundY != null
        ? sampleGroundY((pA.x + pB.x) * 0.5, (pA.y + pB.y) * 0.5)
        : 0.5 * (bA.deckY + bB.deckY) - 1.5;
    final gSpan = math.max(math.max(gA, gB), gMid);
    final yHiA = bA.deckY - 0.28;
    final yHiB = bB.deckY - 0.28;
    final yLoA = math.min(
      bA.deckY - 0.50,
      math.max(gSpan + 0.55, bA.deckY - 1.45),
    );
    final yLoB = math.min(
      bB.deckY - 0.50,
      math.max(gSpan + 0.55, bB.deckY - 1.45),
    );

    final nAvg = (bA.n + bB.n).normalized();
    final n3 = Vector3(nAvg.x, 0, nAvg.y);

    for (final (yA, yB, latOff) in [
      (yLoA, yHiB, 0.038),
      (yHiA, yLoB, -0.038),
    ]) {
      final a3 = Vector3(pA.x, yA, pA.y) + n3 * latOff;
      final b3 = Vector3(pB.x, yB, pB.y) + n3 * latOff;
      final dv = b3 - a3;
      final L = dv.length;
      if (L < 0.4) continue;
      final dAx = dv / L;
      var yPerp = dAx.cross(n3).normalized();
      if (yPerp.y < 0) yPerp = -yPerp;
      final nOrtho = yPerp.cross(dAx).normalized();
      _addOrientedBox(
        b.boardwalkSubstructure,
        center: (a3 + b3) * 0.5,
        xAxis: nOrtho,
        yAxis: yPerp,
        zAxis: dAx,
        sx: 0.072,
        sy: 0.105,
        sz: L + 0.04,
        uvScale: 0.6,
      );
    }
  }

  // 5. Integrated descending marsh access stairs
  for (final sStair in stairSList) {
    final st = _samplePolylineAtS(pts, deckY, geom, sStair);
    final t3 = Vector3(st.tangent.x, 0, st.tangent.y);
    final outN = st.normal * sOut;
    final n3 = Vector3(outN.x, 0, outN.y);
    final stBotXZ = st.posXZ + outN * (halfW + 2.84);
    final gBot = sampleGroundY != null
        ? sampleGroundY(stBotXZ.x, stBotXZ.y)
        : st.y - 1.5;
    final yTop = st.y - 0.18;
    final yBot = math.min(st.y - 1.15, gBot + 0.04);

    final stairTop = Vector3(
      st.posXZ.x + outN.x * (halfW + 0.14),
      yTop,
      st.posXZ.y + outN.y * (halfW + 0.14),
    );
    final stairBot = Vector3(stBotXZ.x, yBot, stBotXZ.y);
    final stairVec = stairBot - stairTop;
    final stairLen = stairVec.length;
    if (stairLen < 0.6) continue;
    final stairDir = stairVec / stairLen;
    var stairUp = stairDir.cross(t3).normalized();
    if (stairUp.y < 0) stairUp = -stairUp;

    for (final side in const [-1.12, 1.12]) {
      final sc = (stairTop + stairBot) * 0.5 + t3 * side;
      _addOrientedBox(
        b.boardwalkSubstructure,
        center: sc,
        xAxis: t3,
        yAxis: stairUp,
        zAxis: stairDir,
        sx: 0.12,
        sy: 0.24,
        sz: stairLen,
        uvScale: 0.6,
      );
      _addOrientedBox(
        b.warmTimber,
        center: sc + Vector3(0, 0.92, 0),
        xAxis: t3,
        yAxis: stairUp,
        zAxis: stairDir,
        sx: 0.09,
        sy: 0.08,
        sz: stairLen + 0.08,
        uvScale: 0.6,
      );
      _addOrientedBox(
        b.warmTimber,
        center: sc + Vector3(0, 0.47, 0),
        xAxis: t3,
        yAxis: stairUp,
        zAxis: stairDir,
        sx: 0.06,
        sy: 0.055,
        sz: stairLen + 0.06,
        uvScale: 0.6,
      );
      for (final fBal in const [0.33, 0.67]) {
        final sb = _lerpVec3(stairTop, stairBot, fBal) + t3 * side;
        _addOrientedBox(
          b.warmTimber,
          center: sb + Vector3(0, 0.46, 0),
          xAxis: t3,
          yAxis: up3,
          zAxis: n3,
          sx: 0.055,
          sy: 0.92,
          sz: 0.055,
          uvScale: 0.6,
          verticalGrain: true,
        );
      }
      final bn = stairBot + t3 * side;
      _addOrientedBox(
        b.warmTimber,
        center: bn + Vector3(0, 0.50, 0),
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.12,
        sy: 1.06,
        sz: 0.12,
        uvScale: 0.6,
        verticalGrain: true,
      );
      _addOrientedBox(
        b.charredCedar,
        center: bn + Vector3(0, 1.032, 0),
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.14,
        sy: 0.05,
        sz: 0.14,
        uvScale: 0.6,
      );
    }

    for (var stepI = 0; stepI < 7; stepI++) {
      final f = (stepI + 0.5) / 7.0;
      final tc = _lerpVec3(stairTop, stairBot, f);
      _addOrientedBox(
        b.boardwalkPlanks,
        center: tc,
        xAxis: t3,
        yAxis: up3,
        zAxis: n3,
        sx: 1.98,
        sy: 0.08,
        sz: 0.36,
        uvScale: 0.6,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// SHARED CONTINUOUS ROOF, HIP-FAN, RAFTERS & GABLE BUILDER
// ---------------------------------------------------------------------------
void _emitContinuousRoofAndDetails(
  TsumaWallMeshBuffers b, {
  required List<Vector2> pts,
  required List<double> yBase,
  required _PolylineMetrics geom,
  required double eaveHalfW,
  required double eaveBaseZ,
  required double ridgeZ,
  required double muneH,
  required double muneW,
  required double postTopZ,
  required double postHalfW,
  required double rafterPitch,
  required double ribPitch,
  required bool startOpen,
  required bool endOpen,
  required double gableScale,
  required double hs,
  required double ws,
}) {
  final nPts = pts.length;
  final ew = eaveHalfW;
  final w1 = ew * 0.67;
  final w2 = ew * 0.35;
  final zb = eaveBaseZ;
  final zr = ridgeZ;

  double lerpSlopeZ(double w) {
    final frac = (w / ew).clamp(0.0, 1.0);
    final tCurve = math.pow(frac, 0.78).toDouble();
    return zr - (zr - zb) * tCurve + 0.04 * hs;
  }

  final fasciaPts = _extendOpenEnds(
    pts,
    geom,
    startOpen ? 0.18 : 0.0,
    endOpen ? 0.18 : 0.0,
  );
  _addTerrainSweptStrip(
    b.charredCedar,
    fasciaPts,
    _computePolylineMetrics(fasciaPts),
    yBase,
    (i, p, bz) => [
      (-(ew - 0.03 * ws), bz + zb - 0.03 * hs),
      (-w2, bz + lerpSlopeZ(w2) - 0.13 * hs),
      (0.00, bz + zr - 0.10 * hs),
      (w2, bz + lerpSlopeZ(w2) - 0.13 * hs),
      (ew - 0.03 * ws, bz + zb - 0.03 * hs),
      (ew - 0.02 * ws, bz + zb - 0.005 * hs),
      (w1, bz + lerpSlopeZ(w1) - 0.075 * hs),
      (w2, bz + lerpSlopeZ(w2) - 0.075 * hs),
      (0.00, bz + zr - 0.065 * hs),
      (-w2, bz + lerpSlopeZ(w2) - 0.075 * hs),
      (-w1, bz + lerpSlopeZ(w1) - 0.075 * hs),
      (-(ew - 0.02 * ws), bz + zb - 0.005 * hs),
    ],
    uScale: 0.55,
    vScale: 0.55,
    concavePairs: 5,
    capStart: startOpen,
    capEnd: endOpen,
  );

  final roofPts = _extendOpenEnds(
    pts,
    geom,
    startOpen ? 0.24 : 0.0,
    endOpen ? 0.24 : 0.0,
  );
  _addTerrainSweptStrip(
    b.kawaraTile,
    roofPts,
    _computePolylineMetrics(roofPts),
    yBase,
    (i, p, bz) => [
      (-ew, bz + zb + 0.022 * hs),
      (-w1, bz + lerpSlopeZ(w1) - 0.048 * hs),
      (-w2, bz + lerpSlopeZ(w2) - 0.048 * hs),
      (0.00, bz + zr - 0.018 * hs),
      (w2, bz + lerpSlopeZ(w2) - 0.048 * hs),
      (w1, bz + lerpSlopeZ(w1) - 0.048 * hs),
      (ew, bz + zb + 0.022 * hs),
      (ew, bz + zb + 0.072 * hs),
      (w1, bz + lerpSlopeZ(w1)),
      (w2, bz + lerpSlopeZ(w2)),
      (0.00, bz + zr + 0.032 * hs),
      (-w2, bz + lerpSlopeZ(w2)),
      (-w1, bz + lerpSlopeZ(w1)),
      (-ew, bz + zb + 0.072 * hs),
    ],
    uScale: 0.45,
    vScale: 0.75,
    concavePairs: 6,
    capStart: startOpen,
    capEnd: endOpen,
  );

  final munePts = _extendOpenEnds(
    pts,
    geom,
    startOpen ? 0.27 : 0.0,
    endOpen ? 0.27 : 0.0,
  );
  _addTerrainSweptStrip(
    b.smoothSlate,
    munePts,
    _computePolylineMetrics(munePts),
    yBase,
    (i, p, bz) => [
      (-muneW, bz + zr + 0.002 * hs),
      (muneW, bz + zr + 0.002 * hs),
      (muneW * 0.93, bz + zr + muneH * 0.42),
      (muneW * 0.72, bz + zr + muneH * 0.56),
      (muneW * 0.50, bz + zr + muneH * 0.85),
      (0.00, bz + zr + muneH),
      (-muneW * 0.50, bz + zr + muneH * 0.85),
      (-muneW * 0.72, bz + zr + muneH * 0.56),
      (-muneW * 0.93, bz + zr + muneH * 0.42),
    ],
    uScale: 0.60,
    vScale: 0.60,
    capStart: startOpen,
    capEnd: endOpen,
  );

  // Valley-only clipping near sharp corners (outer fan emits cleanly below!)
  (double, double)? valleyClippedRange(
    double sQuery,
    double side, {
    required double wLo,
    required double wHi,
    required double minSpan,
  }) {
    final r0 = wLo;
    var r1 = wHi;
    for (var ci = 1; ci < nPts - 1; ci++) {
      if (!geom.sharpCorner[ci]) continue;
      final ds = sQuery - geom.cumS[ci];
      if (ds.abs() > ew * 2.5) continue;
      final segT = ds >= 0 ? geom.tangents[ci] : geom.tangents[ci - 1];
      final alpha = (side * geom.miters[ci].dot(segT)).abs();
      if (alpha < 1e-4) continue;
      if (side != geom.turnSigns[ci]) {
        r1 = math.min(r1, ds.abs() / alpha - 0.045);
      }
    }
    if (r1 <= r0 + minSpan) return null;
    return (r0, r1);
  }

  _PolySample sampleExtendedAtS(double sq) {
    if (sq < 0.0) {
      final t0 = geom.tangents.first;
      return _PolySample(
        posXZ: pts.first + t0 * sq,
        y: yBase.first,
        tangent: t0,
        normal: geom.normals.first,
      );
    }
    if (sq > geom.totalS) {
      final tN = geom.tangents.last;
      return _PolySample(
        posXZ: pts.last + tN * (sq - geom.totalS),
        y: yBase.last,
        tangent: tN,
        normal: geom.normals.last,
      );
    }
    return _samplePolylineAtS(pts, yBase, geom, sq);
  }

  // Exposed taruki rafters along smooth arc length
  final sStartR = startOpen ? -0.14 : 0.08;
  final sEndR = geom.totalS + (endOpen ? 0.14 : -0.08);
  final nRaf = math.max(2, ((sEndR - sStartR) / rafterPitch).floor());
  for (var ir = 0; ir <= nRaf; ir++) {
    final sq = sStartR + (sEndR - sStartR) * (ir / nRaf);
    final smp = sampleExtendedAtS(sq);
    final t3 = Vector3(smp.tangent.x, 0, smp.tangent.y);
    for (final side in const [-1.0, 1.0]) {
      final rng = valleyClippedRange(
        sq,
        side,
        wLo: postHalfW * 0.96,
        wHi: ew - 0.06 * ws,
        minSpan: 0.14,
      );
      if (rng == null) continue;
      final (rw0, rw1) = rng;
      final pStart = Vector3(
        smp.posXZ.x + smp.normal.x * side * rw0,
        smp.y + lerpSlopeZ(rw0) - 0.095 * hs,
        smp.posXZ.y + smp.normal.y * side * rw0,
      );
      final pEnd = Vector3(
        smp.posXZ.x + smp.normal.x * side * rw1,
        smp.y + lerpSlopeZ(rw1) - 0.095 * hs,
        smp.posXZ.y + smp.normal.y * side * rw1,
      );
      final rvec = pEnd - pStart;
      final rlen = rvec.length;
      if (rlen < 0.14) continue;
      final rdir = rvec / rlen;
      var rperp = rdir.cross(t3).normalized();
      if (rperp.y < 0) rperp = -rperp;
      _addOrientedBox(
        b.charredCedar,
        center: (pStart + pEnd) * 0.5,
        xAxis: t3,
        yAxis: rperp,
        zAxis: rdir,
        sx: 0.056,
        sy: 0.066,
        sz: rlen,
        uvScale: 0.65,
      );
    }
  }

  // 3D marugawara tile ribs + nokimarugawara eave drums along smooth arc length
  final ribProf = <(double, double)>[
    (-0.036 * ws, -0.005),
    (-0.022 * ws, 0.028 * hs),
    (0.022 * ws, 0.028 * hs),
    (0.036 * ws, -0.005),
  ];
  final nRib = math.max(3, ((sEndR - sStartR) / ribPitch).floor());
  for (var it = 0; it <= nRib; it++) {
    final sq = sStartR + (sEndR - sStartR) * (it / nRib);
    final smp = sampleExtendedAtS(sq);
    for (final side in const [-1.0, 1.0]) {
      final rng = valleyClippedRange(
        sq,
        side,
        wLo: 0.06 * ws,
        wHi: ew + 0.02 * ws,
        minSpan: 0.14,
      );
      if (rng == null) continue;
      final (rw0, rw1) = rng;
      final knots = <double>[
        rw0,
        for (final wk in [w2, w1])
          if (wk > rw0 + 0.05 && wk < rw1 - 0.05) wk,
        rw1,
      ];
      final pts3 = [
        for (final wk in knots)
          Vector3(
            smp.posXZ.x + smp.normal.x * side * wk,
            smp.y + lerpSlopeZ(wk),
            smp.posXZ.y + smp.normal.y * side * wk,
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
      if (rw1 >= ew - 0.02) {
        final eaveT = (pts3.last - pts3[pts3.length - 2]).normalized();
        final eaveP = pts3.last + Vector3(0, 0.008, 0);
        _addCylinderSegment(
          b.smoothSlate,
          eaveP + eaveT * 0.002,
          eaveP + eaveT * 0.044,
          radius: 0.044,
          sides: 6,
        );
      }
    }
  }

  // Outer convex triangular hip-fan tile ribs & rafters at sharp corners
  for (var ci = 1; ci < nPts - 1; ci++) {
    if (!geom.sharpCorner[ci]) continue;
    final outSign = geom.turnSigns[ci];
    final p = pts[ci];
    final bz = yBase[ci];
    final mOut = geom.miters[ci] * outSign;

    for (final (legDir, legN) in [
      (geom.tangents[ci - 1], geom.normals[ci - 1] * outSign),
      (-geom.tangents[ci], geom.normals[ci] * outSign),
    ]) {
      final alphaLeg = mOut.dot(legDir);
      if (alphaLeg < 0.08) continue;
      final dMax = ew * alphaLeg;

      for (var d = ribPitch * 0.85; d <= dMax - 0.10; d += ribPitch) {
        final rw0 = d / alphaLeg + 0.05;
        final rw1 = ew + 0.02 * ws;
        if (rw1 <= rw0 + 0.12) continue;
        final baseXZ = p + legDir * d;
        final knots = <double>[
          rw0,
          for (final wk in [w2, w1])
            if (wk > rw0 + 0.05 && wk < rw1 - 0.05) wk,
          rw1,
        ];
        final pts3 = [
          for (final wk in knots)
            Vector3(
              baseXZ.x + legN.x * wk,
              bz + lerpSlopeZ(wk),
              baseXZ.y + legN.y * wk,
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
        final eaveT = (pts3.last - pts3[pts3.length - 2]).normalized();
        final eaveP = pts3.last + Vector3(0, 0.008, 0);
        _addCylinderSegment(
          b.smoothSlate,
          eaveP + eaveT * 0.002,
          eaveP + eaveT * 0.044,
          radius: 0.044,
          sides: 6,
        );
      }

      final t3 = Vector3(legDir.x, 0, legDir.y);
      for (var d = rafterPitch; d <= dMax - 0.14; d += rafterPitch) {
        final rw0 = math.max(postHalfW * 0.96, d / alphaLeg + 0.06);
        final rw1 = ew - 0.06 * ws;
        if (rw1 <= rw0 + 0.14) continue;
        final baseXZ = p + legDir * d;
        final pStart = Vector3(
          baseXZ.x + legN.x * rw0,
          bz + lerpSlopeZ(rw0) - 0.095 * hs,
          baseXZ.y + legN.y * rw0,
        );
        final pEnd = Vector3(
          baseXZ.x + legN.x * rw1,
          bz + lerpSlopeZ(rw1) - 0.095 * hs,
          baseXZ.y + legN.y * rw1,
        );
        final rvec = pEnd - pStart;
        final rlen = rvec.length;
        if (rlen < 0.14) continue;
        final rdir = rvec / rlen;
        var rperp = rdir.cross(t3).normalized();
        if (rperp.y < 0) rperp = -rperp;
        _addOrientedBox(
          b.charredCedar,
          center: (pStart + pEnd) * 0.5,
          xAxis: t3,
          yAxis: rperp,
          zAxis: rdir,
          sx: 0.056,
          sy: 0.066,
          sz: rlen,
          uvScale: 0.65,
        );
      }
    }
  }

  // Diagonal hip ridges (kudari-mune) seated snugly onto concave roof curve
  final hipProf = <(double, double)>[
    (-0.088 * ws, -0.065),
    (0.088 * ws, -0.065),
    (0.082 * ws, 0.055 * hs),
    (0.000, 0.105 * hs),
    (-0.082 * ws, 0.055 * hs),
  ];
  for (var i = 1; i < nPts - 1; i++) {
    if (!geom.sharpCorner[i]) continue;
    final p = pts[i];
    final bz = yBase[i];
    final m = geom.miters[i];
    final outSign = geom.turnSigns[i];
    final outHipXZ = (m * outSign).normalized();
    final hipPts = <Vector3>[
      for (final frac in const [-0.08, 0.20, 0.50, 0.80, 1.04])
        Vector3(
          p.x + m.x * (outSign * frac * ew),
          bz +
              lerpSlopeZ(frac.clamp(0.0, 1.0) * ew) +
              (0.044 * (1.0 - frac.clamp(0.0, 1.0)) + 0.015) * hs,
          p.y + m.y * (outSign * frac * ew),
        ),
    ];
    _addSweptTube3D(b.smoothSlate, hipPts, hipProf, uScale: 0.6, vScale: 0.6);
    final eaveP = hipPts.last;
    final eaveDir = (hipPts.last - hipPts[hipPts.length - 2]).normalized();
    _addCylinderSegment(
      b.smoothSlate,
      eaveP - eaveDir * 0.04 + Vector3(0, 0.03, 0),
      eaveP + eaveDir * 0.08 + Vector3(0, 0.05, 0),
      radius: 0.058,
      sides: 8,
    );
    _addOnigawara(
      b.smoothSlate,
      Vector3(p.x, bz + zr + muneH * 0.48, p.y),
      outHipXZ,
      scale: 1.08 * gableScale,
    );
  }

  // Open overhanging gables (hafu, tsuka king-post, munagi & onigawara)
  void emitGable(Vector2 pWall, double bz, Vector2 tOut, Vector2 nDir) {
    final pGable = pWall + tOut * 0.19;
    final t3 = Vector3(tOut.x, 0, tOut.y);
    final n3 = Vector3(nDir.x, 0, nDir.y);
    final up3 = Vector3(0, 1, 0);

    _addOnigawara(
      b.smoothSlate,
      Vector3(
        pWall.x + tOut.x * 0.25,
        bz + zr + muneH * 0.58,
        pWall.y + tOut.y * 0.25,
      ),
      tOut,
      scale: gableScale,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.12,
        bz + postTopZ,
        pWall.y + tOut.y * 0.12,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.13,
      sy: 0.12 * hs,
      sz: postHalfW * 2.25,
      uvScale: 0.65,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.12,
        bz + 0.5 * (postTopZ + zr),
        pWall.y + tOut.y * 0.12,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.13,
      sy: (zr - postTopZ) * 0.85,
      sz: 0.11 * ws,
      uvScale: 0.65,
      verticalGrain: true,
    );
    _addOrientedBox(
      b.charredCedar,
      center: Vector3(
        pWall.x + tOut.x * 0.13,
        bz + zr - 0.095 * hs,
        pWall.y + tOut.y * 0.13,
      ),
      xAxis: t3,
      yAxis: up3,
      zAxis: n3,
      sx: 0.15,
      sy: 0.11 * hs,
      sz: 0.13 * ws,
      uvScale: 0.65,
    );

    for (final side in const [-1.0, 1.0]) {
      final top = Vector3(pGable.x, bz + zr - 0.085 * hs, pGable.y);
      final bot = Vector3(
        pGable.x + nDir.x * side * (ew - 0.03 * ws),
        bz + zb - 0.055 * hs,
        pGable.y + nDir.y * side * (ew - 0.03 * ws),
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
        sy: 0.095,
        sz: (bot - top).length + 0.04,
        uvScale: 0.65,
      );
    }
  }

  if (startOpen) {
    emitGable(pts.first, yBase.first, -geom.tangents.first, geom.normals.first);
  }
  if (endOpen) {
    emitGable(pts.last, yBase.last, geom.tangents.last, geom.normals.last);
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
    required this.sharpCorner,
  });

  final List<Vector2> tangents;
  final List<Vector2> normals;
  final List<Vector2> miters;
  final List<double> segLengths;
  final List<double> cumS;
  final List<double> turnSigns;
  final List<bool> sharpCorner;

  double get totalS => cumS.isEmpty ? 0.0 : cumS.last;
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
  final sharpCorner = List<bool>.filled(n, false);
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
      final denom = math.max(0.35, navg.dot(nPrev));
      miters.add(navg / denom);

      final t0 = tangents[i - 1];
      final t1 = tangents[i];
      final cy = t0.y * t1.x - t0.x * t1.y;
      final dt = t0.dot(t1).clamp(-0.999, 0.999);
      final angDeg = math.acos(dt) * (180.0 / math.pi);
      turnSigns[i] = cy >= 0 ? 1.0 : -1.0;
      sharpCorner[i] = angDeg > 32.0;
    }
  }

  return _PolylineMetrics(
    tangents: tangents,
    normals: normals,
    miters: miters,
    segLengths: segLengths,
    cumS: cumS,
    turnSigns: turnSigns,
    sharpCorner: sharpCorner,
  );
}

class _PolySample {
  const new({
    required this.posXZ,
    required this.y,
    required this.tangent,
    required this.normal,
  });

  final Vector2 posXZ;
  final double y;
  final Vector2 tangent;
  final Vector2 normal;
}

_PolySample _samplePolylineAtS(
  List<Vector2> pts,
  List<double> yList,
  _PolylineMetrics geom,
  double sQuery,
) {
  final s = sQuery.clamp(0.0, geom.totalS);
  for (var i = 0; i < pts.length - 1; i++) {
    if (geom.cumS[i] - 1e-5 <= s && s <= geom.cumS[i + 1] + 1e-5) {
      final segL = math.max(1e-5, geom.cumS[i + 1] - geom.cumS[i]);
      final u = ((s - geom.cumS[i]) / segL).clamp(0.0, 1.0);
      final pos = pts[i] + (pts[i + 1] - pts[i]) * u;
      final y = yList[i] * (1.0 - u) + yList[i + 1] * u;
      final m = geom.miters[i] + (geom.miters[i + 1] - geom.miters[i]) * u;
      final nd = m.length2 > 1e-8 ? m.normalized() : geom.normals[i];
      final td = Vector2(nd.y, -nd.x);
      return _PolySample(posXZ: pos, y: y, tangent: td, normal: nd);
    }
  }
  return _PolySample(
    posXZ: Vector2.copy(pts.last),
    y: yList.last,
    tangent: geom.tangents.last,
    normal: geom.normals.last,
  );
}

({List<Vector2> pts, List<double> yList}) _slicePolylineWithYByS(
  List<Vector2> pts,
  List<double> yList,
  _PolylineMetrics geom,
  double s0,
  double s1,
) {
  final outPts = <Vector2>[];
  final outY = <double>[];
  final lo = math.max<double>(0, s0);
  final hi = math.min(geom.totalS, s1);
  if (hi <= lo + 1e-4) return (pts: outPts, yList: outY);

  final pLo = _samplePolylineAtS(pts, yList, geom, lo);
  outPts.add(pLo.posXZ);
  outY.add(pLo.y);
  for (var k = 1; k < pts.length - 1; k++) {
    if (geom.cumS[k] > lo + 1e-4 && geom.cumS[k] < hi - 1e-4) {
      outPts.add(Vector2.copy(pts[k]));
      outY.add(yList[k]);
    }
  }
  final pHi = _samplePolylineAtS(pts, yList, geom, hi);
  outPts.add(pHi.posXZ);
  outY.add(pHi.y);
  return (pts: outPts, yList: outY);
}

bool _isNearSharpCorner(_PolylineMetrics geom, double sq, double margin) {
  for (var i = 1; i < geom.sharpCorner.length - 1; i++) {
    if (geom.sharpCorner[i] && (sq - geom.cumS[i]).abs() < margin) {
      return true;
    }
  }
  return false;
}

List<int> _sharpCornerMarks(int nPts, _PolylineMetrics geom) => [
  0,
  for (var i = 1; i < nPts - 1; i++)
    if (geom.sharpCorner[i]) i,
  nPts - 1,
];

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

void _emitContinuousCornerAndEndPosts(
  GeometryBuilder b, {
  required List<Vector2> pts,
  required List<double> yBase,
  required _PolylineMetrics geom,
  required bool startOpen,
  required bool endOpen,
  required double postBotZ,
  required double postTopZ,
  required double postSize,
  required double postHalfW,
  double? endSealBotZ,
  double? endSealTopZ,
  double? endSealWidth,
}) {
  final nPts = pts.length;
  final up3 = Vector3(0, 1, 0);
  final postH = postTopZ - postBotZ;
  final postMidZ = 0.5 * (postBotZ + postTopZ);

  void emitOpenEnd(Vector2 p, double bz, Vector2 tOut, Vector2 n) {
    final tOut3 = Vector3(tOut.x, 0, tOut.y);
    final n3 = Vector3(n.x, 0, n.y);
    for (final side in const [-1.0, 1.0]) {
      final cXZ = p + tOut * 0.015 + n * (side * postHalfW);
      _addOrientedBox(
        b,
        center: Vector3(cXZ.x, bz + postMidZ, cXZ.y),
        xAxis: tOut3,
        yAxis: up3,
        zAxis: n3,
        sx: postSize,
        sy: postH,
        sz: postSize,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }
    if (endSealBotZ != null && endSealTopZ != null && endSealWidth != null) {
      final sealXZ = p - tOut * 0.055;
      _addOrientedBox(
        b,
        center: Vector3(
          sealXZ.x,
          bz + 0.5 * (endSealBotZ + endSealTopZ),
          sealXZ.y,
        ),
        xAxis: tOut3,
        yAxis: up3,
        zAxis: n3,
        sx: 0.11,
        sy: endSealTopZ - endSealBotZ,
        sz: endSealWidth,
        uvScale: 0.55,
        verticalGrain: true,
      );
    }
  }

  for (var i = 0; i < nPts; i++) {
    final p = pts[i];
    final bz = yBase[i];
    if (i == 0) {
      if (!startOpen) continue;
      emitOpenEnd(p, bz, -geom.tangents.first, geom.normals.first);
    } else if (i == nPts - 1) {
      if (!endOpen) continue;
      emitOpenEnd(p, bz, geom.tangents.last, geom.normals.last);
    } else if (geom.sharpCorner[i]) {
      final mVec = geom.miters[i];
      final mUnit = mVec.normalized();
      final tBisect = Vector3(mUnit.y, 0, -mUnit.x);
      final m3 = Vector3(mUnit.x, 0, mUnit.y);
      for (final side in const [-1.0, 1.0]) {
        final isConvex = side == geom.turnSigns[i];
        final radialShift = isConvex ? -0.012 : 0.025;
        final cXZ =
            p + mVec * (side * postHalfW) + mUnit * (side * radialShift);
        _addOrientedBox(
          b,
          center: Vector3(cXZ.x, bz + postMidZ, cXZ.y),
          xAxis: tBisect,
          yAxis: up3,
          zAxis: m3,
          sx: postSize,
          sy: postH,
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

void _addTerrainSweptStrip(
  GeometryBuilder b,
  List<Vector2> pts,
  _PolylineMetrics geom,
  List<double> yBase,
  List<(double, double)> Function(int i, Vector2 pt, double baseY) profileFn, {
  double uScale = 0.5,
  double vScale = 0.5,
  bool swapUv = false,
  bool levelWorldV = false,
  List<double>? vRefList,
  int concavePairs = 0,
  bool capStart = true,
  bool capEnd = true,
}) {
  final nPts = pts.length;
  final profiles = <List<(double, double)>>[
    for (var i = 0; i < nPts; i++) profileFn(i, pts[i], yBase[i]),
  ];
  final nProf = profiles.first.length;
  final rings = <List<Vector3>>[
    for (var i = 0; i < nPts; i++)
      [
        for (final (w, y) in profiles[i])
          Vector3(
            pts[i].x + w * geom.miters[i].x,
            y,
            pts[i].y + w * geom.miters[i].y,
          ),
      ],
  ];

  final profU = <double>[0];
  for (var k = 1; k <= nProf; k++) {
    final (w0, y0) = profiles.first[k - 1];
    final (w1, y1) = profiles.first[k % nProf];
    final dw = w1 - w0;
    final dy = y1 - y0;
    profU.add(profU.last + math.sqrt(dw * dw + dy * dy));
  }

  Vector2 makeUv(double su, double pv) =>
      swapUv ? Vector2(pv, su) : Vector2(su, pv);

  for (var i = 0; i < nPts - 1; i++) {
    final r0 = rings[i];
    final r1 = rings[i + 1];
    final s0 = geom.cumS[i];
    final s1 = geom.cumS[i + 1];
    for (var k = 0; k < nProf; k++) {
      final k2 = (k + 1) % nProf;
      if (levelWorldV) {
        final ref0 = vRefList != null ? vRefList[i] : 0.0;
        final ref1 = vRefList != null ? vRefList[i + 1] : 0.0;
        final v00 = (r0[k].y - ref0) * vScale;
        final v10 = (r1[k].y - ref1) * vScale;
        final v11 = (r1[k2].y - ref1) * vScale;
        final v01 = (r0[k2].y - ref0) * vScale;
        _addQuad(
          b,
          r0[k],
          r1[k],
          r1[k2],
          r0[k2],
          makeUv(s0 * uScale, v00),
          makeUv(s1 * uScale, v10),
          makeUv(s1 * uScale, v11),
          makeUv(s0 * uScale, v01),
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
    } else if (nProf >= 3) {
      final p0 = ring[0];
      for (var k = 1; k < nProf - 1; k++) {
        final p1 = ring[k];
        final p2 = ring[k + 1];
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
      }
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

Vector3 _lerpVec3(Vector3 a, Vector3 b, double t) => a + (b - a) * t;
