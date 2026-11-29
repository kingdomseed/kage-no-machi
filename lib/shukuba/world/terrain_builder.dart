import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart'
    show GeometryBuilder, Mesh, MeshGeometry, Node, ShadowCastingMode;
import 'package:kage_no_machi/shukuba/model/shukuba_types.dart'
    show
        CourtyardWall,
        GroundHeightSampler,
        PlacedStructure,
        RoadSpline,
        RoadStyle,
        ShowcaseRealm,
        ShukubaMaterialResolver,
        ShukubaSurfaceRole,
        TerraceCourse,
        Vec3;
import 'package:kage_no_machi/shukuba/world/edo_kit_builder.dart'
    show EdoKitBuilder;
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart'
    show TsumaTerrain;
import 'package:vector_math/vector_math.dart'
    show Aabb2, Vector2, Vector3, Vector4;

class TerrainConfig {
  const new();

  static const double minX = -88;
  static const double maxX = 88;
  static const double minZ = -88;
  static const double maxZ = 88;
  static const double gridStep = 0.5;

  static const int gridDimension = 4;
  static const int chunkCount = 16;
  static const double chunkSpan = 44;

  static double chunkMinX(int cx) => minX + cx * chunkSpan;
  static double chunkMaxX(int cx) => minX + (cx + 1) * chunkSpan;
  static double chunkMinZ(int cz) => minZ + cz * chunkSpan;
  static double chunkMaxZ(int cz) => minZ + (cz + 1) * chunkSpan;

  static const double bridgeMinX = -5.2;
  static const double bridgeMaxX = 5.2;
  static const double bridgeMinZ = -1.8;
  static const double bridgeMaxZ = 1.8;
  static const double bridgeWestElevation = 0.40;
  static const double bridgeEastElevation = 1.80;
  static const double bridgeArchCamber = 0.48;

  static const double riverBedElevation = -1.85;
  static const double waterSurfaceElevation = -0.55;
  static const double riverBankHalfWidth = 2.15;
  static const double riverTransitionWidth = 1.85;

  static double riverCenterX(double z) =>
      1.05 * math.sin(z * 0.09) + 0.25 * math.sin(z * 0.22);

  static double bridgeDeckHeightAt(double x) {
    final t = (x - bridgeMinX) / (bridgeMaxX - bridgeMinX);
    final clampedT = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    final baseline =
        bridgeWestElevation +
        (bridgeEastElevation - bridgeWestElevation) * clampedT;
    final arch = 4 * bridgeArchCamber * clampedT * (1 - clampedT);
    return baseline + arch;
  }

  static bool isInsideBridgeFootprint(double x, double z) =>
      x >= bridgeMinX && x <= bridgeMaxX && z >= bridgeMinZ && z <= bridgeMaxZ;
}

class _RoadTerraceCrossing {
  const new({
    required this.segIndex,
    required this.segT,
    required this.point,
    required this.along,
    required this.platNormal,
    required this.roadWidth,
    required this.isBridgeApproach,
    required this.lowY,
    required this.topY,
  });

  final int segIndex;
  final double segT;
  final Vec3 point;
  final Vec3 along;
  final Vec3 platNormal;
  final double roadWidth;
  final bool isBridgeApproach;
  final double lowY;
  final double topY;

  double get halfWallGap => roadWidth * 0.5 + (isBridgeApproach ? 0.88 : 0.42);
}

class RoadRibbonData {
  const new({
    required this.positions,
    required this.normals,
    required this.colors,
    required this.texCoords,
    required this.texCoords1,
    required this.indices,
    required this.rowCount,
    required this.colCount,
    required this.freeStart,
    required this.freeEnd,
    required this.startCrossBlendsToKaido,
    required this.endCrossBlendsToKaido,
  });

  final Float32List positions;
  final Float32List normals;
  final Float32List colors;
  final Float32List texCoords;
  final Float32List texCoords1;
  final List<int> indices;
  final int rowCount;
  final int colCount;
  final bool freeStart;
  final bool freeEnd;
  final bool startCrossBlendsToKaido;
  final bool endCrossBlendsToKaido;
}

class _RoadBuildPlan {
  const new({
    required this.ribbon,
    required this.samples,
    required this.tangents2D,
    required this.normals2D,
    required this.arcLengths,
    required this.startParent,
    required this.endParent,
    required this.stairCrossings,
    required this.otherRoads,
    required this.otherBounds,
    required this.terraceList,
  });

  final RoadRibbonData ribbon;
  final List<Vec3> samples;
  final List<Vec3> tangents2D;
  final List<Vec3> normals2D;
  final List<double> arcLengths;
  final RoadSpline? startParent;
  final RoadSpline? endParent;
  final List<_RoadTerraceCrossing> stairCrossings;
  final List<RoadSpline> otherRoads;
  final List<(Vec3, Vec3, Vec3, Vec3)> otherBounds;
  final List<TerraceCourse> terraceList;
}

class TerrainBuilder {
  new({this._realm = ShowcaseRealm.shukubaValley});

  final TsumaTerrain tsumaTerrain = const TsumaTerrain();

  ShowcaseRealm _realm;

  ShowcaseRealm get realm => _realm;

  set realm(ShowcaseRealm nextRealm) {
    if (_realm == nextRealm) {
      return;
    }
    _realm = nextRealm;
    geometryCache.clear();
    markAllDirty();
    _cachedTerracesRef = null;
    _cachedRoadsRef = null;
    _cachedSortedTerraces = const [];
    _cachedCrossings = const {};
  }

  final Set<int> dirtyChunkIndices = <int>{for (var i = 0; i < 16; i++) i};

  final Map<int, MeshGeometry> geometryCache = <int, MeshGeometry>{};

  void markAllDirty() {
    for (var i = 0; i < 16; i++) {
      dirtyChunkIndices.add(i);
    }
  }

  void markDirty(Aabb2 bounds) {
    if (bounds.min.x > bounds.max.x || bounds.min.y > bounds.max.y) {
      return;
    }
    const margin = 3.5;
    final expMinX = bounds.min.x - margin;
    final expMaxX = bounds.max.x + margin;
    final expMinZ = bounds.min.y - margin;
    final expMaxZ = bounds.max.y + margin;

    if (expMaxX < TerrainConfig.minX ||
        expMinX > TerrainConfig.maxX ||
        expMaxZ < TerrainConfig.minZ ||
        expMinZ > TerrainConfig.maxZ) {
      return;
    }

    final minCx = ((expMinX - TerrainConfig.minX) / TerrainConfig.chunkSpan)
        .floor()
        .clamp(0, 3);
    final maxCx = ((expMaxX - TerrainConfig.minX) / TerrainConfig.chunkSpan)
        .floor()
        .clamp(0, 3);
    final minCz = ((expMinZ - TerrainConfig.minZ) / TerrainConfig.chunkSpan)
        .floor()
        .clamp(0, 3);
    final maxCz = ((expMaxZ - TerrainConfig.minZ) / TerrainConfig.chunkSpan)
        .floor()
        .clamp(0, 3);

    for (var cz = minCz; cz <= maxCz; cz++) {
      for (var cx = minCx; cx <= maxCx; cx++) {
        dirtyChunkIndices.add(cz * 4 + cx);
      }
    }
  }

  bool isChunkDirty(int cx, int cz) => dirtyChunkIndices.contains(cz * 4 + cx);

  void clearDirty() => dirtyChunkIndices.clear();

  List<TerraceCourse>? _cachedTerracesRef;
  List<RoadSpline>? _cachedRoadsRef;
  List<TerraceCourse> _cachedSortedTerraces = const [];
  Map<TerraceCourse, List<_RoadTerraceCrossing>> _cachedCrossings = const {};

  static bool _sameElements<T>(List<T>? a, List<T> b) {
    if (a == null || a.length != b.length) {
      return false;
    }
    if (identical(a, b)) {
      return true;
    }
    for (var i = 0; i < b.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  static double _quintic(double t) {
    final c = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double minatoCoastlineX(double z) {
    // Sheltered cove curving gently along the central quay (z in [-12, 32])
    final coveBase = 6.8 + 0.9 * math.sin((z - 10.0) * 0.12);

    // Castle Promontory headland pulled cleanly inside the battered stone walls
    final promEnter = _quintic((z - (-42.2)) / 3.2);
    final promExit = 1.0 - _quintic((z - (-16.2)) / 3.2);
    final castlePromontory = promEnter * promExit;

    // SE Breakwater spit jutting to x ~ 25.0 at z = 33 for tōdai lighthouse
    final spitEnter = _quintic((z - 28.5) / 3.8);
    final spitExit = 1.0 - _quintic((z - 35.5) / 8.5);
    final breakwaterSpit = spitEnter * spitExit;

    final northRetreat = _quintic((-46.0 - z) / 28.0);
    // Rich cove & bay undulations north of castle & south of breakwater spit
    final naturalShoreMask =
        (1.0 - _quintic((z - (-42.8)) / 3.8)) + _quintic((z - 33.5) / 5.5);
    final shoreUndulation =
        (2.45 * math.sin(z * 0.11 + 0.5) +
            1.35 * math.cos(z * 0.23 - 0.8) +
            0.65 * math.sin(z * 0.41 + 1.2)) *
        naturalShoreMask.clamp(0.0, 1.0);
    return coveBase +
        castlePromontory * 17.6 +
        breakwaterSpit * 18.2 -
        northRetreat * 24.0 +
        shoreUndulation;
  }

  double sampleMinatoRawTerrain(double x, double z) {
    final coastX = minatoCoastlineX(z);

    // Inner town & hill baseline rising westward cleanly behind the quay
    final westFrac = _quintic(((-4.0 - x) / 48.0).clamp(0.0, 1.0));
    final outerWestFrac = _quintic(((-36.0 - x) / 42.0).clamp(0.0, 1.0));
    final townUndulate =
        0.16 * math.sin(x * 0.08 + 0.4) * math.cos(z * 0.09 - 0.3) +
        0.08 * math.sin(z * 0.18 - x * 0.06);
    final avenueCorridor =
        1.0 - _quintic((((z - (-0.28 * (x + 2.0) + 6.5)).abs()) - 3.0) / 5.5);
    var landY =
        0.78 +
        westFrac * (3.1 + 3.4 * outerWestFrac) +
        townUndulate * (1.0 - 0.55 * avenueCorridor);

    // Castle Promontory (Ninomaru -> Honmaru acropolis), inside stone ramparts
    final castleZMask =
        _quintic((z - (-41.5)) / 3.0) * (1.0 - _quintic((z - (-16.0)) / 3.0));
    final honmaruXMask = _quintic((x - (-2.4)) / 3.6);
    final ninomaruXMask =
        _quintic((x - (-15.5)) / 7.5) * (1.0 - _quintic((x - (-2.2)) / 4.0));
    const castleNinomaruY = 4.65;
    const castleHonmaruY = 7.80;
    final castleWeight =
        castleZMask * math.max(honmaruXMask, ninomaruXMask * 0.72);
    if (castleWeight > 1e-4) {
      final plateauTarget =
          castleNinomaruY + (castleHonmaruY - castleNinomaruY) * honmaruXMask;
      final blendTarget = math.max(landY, plateauTarget);
      landY = landY + (blendTarget - landY) * castleWeight;
    }

    // Flatten the sheltered Stone Quay Promenade (z in [-12.5, 32.0])
    final paveCamber =
        0.016 * math.sin(x * 0.27 + z * 0.19) +
        0.010 * math.cos(z * 0.35 - x * 0.21);
    final quayZMask =
        _quintic((z - (-12.5)) / 2.2) * (1.0 - _quintic((z - 30.0) / 3.5));
    final quayXDist = coastX - x;
    final quayXMask =
        (1.0 - _quintic((quayXDist - 7.5) / 4.5)) *
        _quintic((quayXDist + 0.5) / 1.0);
    final quayBlend = quayZMask * quayXMask * (1.0 - castleZMask);
    if (quayBlend > 1e-4) {
      landY = landY + (0.78 + paveCamber - landY) * quayBlend;
    }

    // Level SE Breakwater Spit ridge to y ~ 0.86 around (x ~ 24, z ~ 33)
    final spitZ =
        _quintic((z - 28.8) / 2.8) * (1.0 - _quintic((z - 35.8) / 3.8));
    final spitX =
        _quintic((x - 4.0) / 4.0) * (1.0 - _quintic((x - 24.5) / 2.8));
    final spitW = spitZ * spitX;
    if (spitW > 1e-4) {
      landY = landY + (0.86 + paveCamber - landY) * spitW;
    }

    final engineeredEdge = math.max(quayZMask, castleZMask).clamp(0.0, 1.0);
    final naturalCoast = 1.0 - engineeredEdge;
    final seaward = x - coastX;

    // Gentle landward coastal berm grading on natural shores
    if (naturalCoast > 1e-3 && seaward < 20.0) {
      final landDist = math.max<double>(0, coastX - x);
      final beachGradeW =
          naturalCoast *
          (1.0 - spitW * 0.88) *
          (1.0 - _quintic((landDist / 20.0).clamp(0.0, 1.0)));
      if (beachGradeW > 1e-4) {
        final beachBermY =
            0.46 +
            0.18 * math.sin(z * 0.16 + 0.4) +
            0.10 * math.cos(x * 0.22 - z * 0.14);
        landY = landY + (beachBermY - landY) * beachGradeW;
      }
    }

    if (seaward <= 0.0) {
      return landY;
    }

    const seaFloorY = -4.50;
    final shoalRipple =
        0.16 * math.sin(x * 0.19 + z * 0.15) +
        0.09 * math.cos(z * 0.31 - x * 0.14);

    // Engineered seawall / castle drop across harbor basin & promontory ramparts
    final engDrop = 1.55 + 0.45 * castleZMask;
    final engU = _quintic((seaward / engDrop).clamp(0.0, 1.0));
    final engineeredY = landY + (seaFloorY + shoalRipple * 0.35 - landY) * engU;

    // Natural two-stage beach + shallow shoal shelf -> deep harbor bay
    const beachSlopeSpan = 8.5;
    const outerShelfSpan = 12.0;
    final shoalTarget = -1.68 + shoalRipple;
    final tBeach = _quintic((seaward / beachSlopeSpan).clamp(0.0, 1.0));
    final tShelf = _quintic(
      ((seaward - beachSlopeSpan) / outerShelfSpan).clamp(0.0, 1.0),
    );
    final naturalY =
        landY +
        (shoalTarget - landY) * tBeach +
        (seaFloorY + shoalRipple * 0.35 - shoalTarget) * tShelf;

    return naturalY * naturalCoast + engineeredY * (1.0 - naturalCoast);
  }

  double sampleRawTerrain(double x, double z) {
    if (_realm == ShowcaseRealm.tsuma) {
      return tsumaTerrain.sampleRawTerrain(x, z);
    }
    if (_realm == ShowcaseRealm.minatoJo) {
      return sampleMinatoRawTerrain(x, z);
    }
    final rivX = TerrainConfig.riverCenterX(z);
    final signed = x - rivX;
    final dist = signed.abs();

    final bridgeWestAnchor = math.exp(
      -(math.pow((x + 5.2) / 3.4, 2) + math.pow(z / 3.2, 2)),
    );
    final westUndulation =
        0.15 * math.sin(x * 0.11 + 0.35) * math.cos(z * 0.12 - 0.25) +
        0.07 * math.sin(z * 0.21 - x * 0.08);
    var westPlain = 0.40 + westUndulation * (1.0 - bridgeWestAnchor);

    if (x < -35.0) {
      final outerWestWeight = _quintic(((-x) - 35.0) / 15.0);
      final westAgrarianSwell =
          0.18 * math.sin(x * 0.05 + 0.8) * math.cos(z * 0.06 - 0.4) +
          0.08 * math.sin(z * 0.12 + x * 0.03);
      final westRoadNotch = math.exp(-math.pow(z / 4.2, 2)) * 0.08;
      westPlain += (westAgrarianSwell - westRoadNotch) * outerWestWeight;
    }

    final eastHillFrac = ((x - 5.4) / 26.5).clamp(0.0, 1.0);
    final eastHillBase =
        0.34 +
        2.95 * _quintic(eastHillFrac) +
        0.22 * math.sin(z * 0.10 + x * 0.06) * _quintic(eastHillFrac);
    final causewayX = 1.0 - _quintic(((x - 8.2).abs() - 3.2) / 3.8);
    final causewayZ = 1.0 - _quintic((z.abs() - 2.1) / 2.6);
    final bridgeEastMound = causewayX * causewayZ;
    var eastSlope =
        eastHillBase * (1.0 - bridgeEastMound) + 1.80 * bridgeEastMound;

    if (x > 35.0) {
      final outerEastFrac = ((x - 35.0) / 45.0).clamp(0.0, 1.0);
      final outerEastRise =
          3.2 * _quintic(outerEastFrac) +
          0.35 * math.sin(z * 0.06) * outerEastFrac;
      final eastRoadNotch =
          math.exp(-math.pow(z / 4.8, 2)) * (outerEastRise * 0.72);
      eastSlope += outerEastRise - eastRoadNotch;
    }

    final bridgeCalm = _quintic(((z.abs() - 3.6) / 3.8).clamp(0.0, 1.0));
    final countrysideOpen = _quintic(((z.abs() - 15.0) / 14.0).clamp(0.0, 1.0));
    final shoalBias =
        0.5 + 0.5 * math.sin(z * 0.105 + (signed < 0 ? 0.55 : 3.69));
    final bankWave =
        (0.48 * math.sin(z * 0.13 + (signed < 0 ? 0.4 : 1.9)) +
            0.26 * math.cos(z * 0.27 - (signed < 0 ? 0.8 : 0.3)) +
            0.14 * math.sin(z * 0.51 + x * 0.16)) *
        bridgeCalm;
    final innerBedHalfWidth = 1.06 + 0.12 * bridgeCalm;
    final townEastTrim = signed > 0 ? 0.20 * (1.0 - countrysideOpen) : 0.0;
    final totalSlopeWidth =
        (3.88 +
                0.38 * bridgeCalm -
                townEastTrim +
                (1.35 + 0.95 * shoalBias) * countrysideOpen +
                0.48 * bankWave)
            .clamp(3.40, 6.50);

    if (dist <= innerBedHalfWidth) {
      final shoal = 0.08 * math.sin(z * 0.34) * math.cos(x * 0.44);
      return TerrainConfig.riverBedElevation + shoal;
    }

    final bankTarget = signed < 0 ? westPlain : eastSlope;
    final u = (dist - innerBedHalfWidth) / totalSlopeWidth;
    if (u >= 1) {
      return bankTarget;
    }

    final tSub = _quintic((u / 0.26).clamp(0.0, 1.0));
    final tBank = ((u - 0.18) / 0.82).clamp(0.0, 1.0);
    final bankEase = 1.0 - math.pow(1.0 - tBank, 1.28);
    final ySub =
        TerrainConfig.riverBedElevation +
        (-0.84 - TerrainConfig.riverBedElevation) * tSub;
    return ySub + (bankTarget - ySub) * bankEase;
  }

  List<_RoadTerraceCrossing> _findCrossingsForTerrace(
    TerraceCourse terrace,
    List<RoadSpline> roads,
    List<TerraceCourse> allTerraces,
  ) {
    if (roads.isEmpty) {
      return const [];
    }
    final results = <_RoadTerraceCrossing>[];
    for (var i = 0; i < terrace.crestPoints.length - 1; i++) {
      final a = terrace.crestPoints[i];
      final b = terrace.crestPoints[i + 1];
      final abX = b.x - a.x;
      final abZ = b.z - a.z;
      final segLen = math.sqrt(abX * abX + abZ * abZ);
      if (segLen <= 1e-6) {
        continue;
      }
      final along = Vec3(abX / segLen, 0, abZ / segLen);
      final platN = terrace.platformNormalBetween(a, b);

      for (final road in roads) {
        final pts = road.smoothCenterline(stepMeters: 0.85);
        for (var j = 0; j < pts.length - 1; j++) {
          final r0 = pts[j];
          final r1 = pts[j + 1];
          final rx = r1.x - r0.x;
          final rz = r1.z - r0.z;
          final denom = abX * rz - abZ * rx;
          if (denom.abs() <= 1e-7) {
            continue;
          }
          final u = ((r0.x - a.x) * rz - (r0.z - a.z) * rx) / denom;
          final v = ((r0.x - a.x) * abZ - (r0.z - a.z) * abX) / denom;
          if (u < -0.02 || u > 1.02 || v < -0.02 || v > 1.02) {
            continue;
          }
          final clampedU = u.clamp(0.0, 1.0);
          final pt = Vec3.lerp(a, b, clampedU);
          final duplicate = results.any(
            (c) => c.point.horizontalDistanceTo(pt) < 2.2,
          );
          if (duplicate) {
            continue;
          }

          final footX = pt.x - platN.x * 1.95;
          final footZ = pt.z - platN.z * 1.95;
          var lowY = sampleRawTerrain(footX, footZ);
          for (final other in allTerraces) {
            if (identical(other, terrace) ||
                other.topElevation >= terrace.topElevation - 0.20) {
              continue;
            }
            lowY = other.sampleGradedElevation(footX, footZ, lowY);
          }
          lowY = math.min(lowY, terrace.topElevation - 0.35);

          results.add(
            _RoadTerraceCrossing(
              segIndex: i,
              segT: clampedU,
              point: pt,
              along: along,
              platNormal: platN,
              roadWidth: road.widthMeters,
              isBridgeApproach:
                  road.isBridgeApproach && pt.x.abs() < 9.5 && pt.z.abs() < 3.5,
              lowY: lowY,
              topY: terrace.topElevation,
            ),
          );
        }
      }
    }
    return results;
  }

  static const List<double> tanadaTierElevations = [
    3.36,
    3.80,
    4.28,
    4.78,
    5.30,
    5.84,
  ];
  static const double tanadaTierWidth = 5;

  static double tanadaBaseCurveX(double z) {
    final isSouth = z < 0;
    final dz = z - (isSouth ? -36.0 : 36.0);
    final bowl = 0.011 * dz * dz;
    final wave =
        1.45 * math.sin(z * 0.12 + (isSouth ? -0.7 : 0.4)) +
        0.65 * math.cos(z * 0.23);
    return 39.2 + bowl + wave;
  }

  static double tanadaTierHalfZ(int tier) => 18.2 - tier * 1.15;

  static bool isInsideTanadaFloodedBasin(double x, double z) {
    if (x < 38.0 || x > 73.0) {
      return false;
    }
    final absZ = z.abs();
    if (absZ < 17.5 || absZ > 54.5) {
      return false;
    }
    final dz = (z - (z < 0 ? -36.0 : 36.0)).abs();
    final u = x - tanadaBaseCurveX(z);
    if (u < 0.95 || u >= tanadaTierElevations.length * tanadaTierWidth - 0.15) {
      return false;
    }
    final tier = (u / tanadaTierWidth).floor().clamp(
      0,
      tanadaTierElevations.length - 1,
    );
    final localU = u - tier * tanadaTierWidth;
    final halfZ = tanadaTierHalfZ(tier);
    return dz <= halfZ - 2.4 &&
        localU >= 1.24 &&
        localU <= tanadaTierWidth - 0.16;
  }

  static double sampleTanadaMossAffinity(double x, double z) {
    if (x < 36.5 || x > 74.5) {
      return 0;
    }
    final absZ = z.abs();
    if (absZ < 15.0 || absZ > 57.0) {
      return 0;
    }
    final dz = (z - (z < 0 ? -36.0 : 36.0)).abs();
    final u = x - tanadaBaseCurveX(z);
    const totalDepth = 6 * tanadaTierWidth;
    if (u < -1.8 || u > totalDepth + 2.2) {
      return 0;
    }
    final clampedTier = (u / tanadaTierWidth).floor().clamp(
      0,
      tanadaTierElevations.length - 1,
    );
    final halfZ = tanadaTierHalfZ(clampedTier);
    if (dz > halfZ + 1.2) {
      return 0;
    }
    final zFade = dz > halfZ - 2.0
        ? 1.0 - _quintic((dz - (halfZ - 2.0)) / 3.2)
        : 1.0;
    if (u >= 0 && u <= totalDepth) {
      final localU = u - clampedTier * tanadaTierWidth;
      final bundProx = 1.0 - ((localU - 0.58).abs() / 0.72).clamp(0.0, 1.0);
      return bundProx * zFade;
    }
    final rimProx = u < 0
        ? 1.0 - ((-u) / 1.8).clamp(0.0, 1.0)
        : 1.0 - ((u - totalDepth) / 2.2).clamp(0.0, 1.0);
    return rimProx * 0.55 * zFade;
  }

  static double sampleTanadaGradedElevation(
    double x,
    double z,
    double rawHeight,
  ) {
    if (x < 36.5 || x > 74.5) {
      return rawHeight;
    }
    final absZ = z.abs();
    if (absZ < 14.5 || absZ > 57.5) {
      return rawHeight;
    }
    final dz = (z - (z < 0 ? -36.0 : 36.0)).abs();
    final u = x - tanadaBaseCurveX(z);
    const tierCount = 6;
    const totalDepth = tierCount * tanadaTierWidth;
    if (u <= -2.4 || u >= totalDepth + 3.2) {
      return rawHeight;
    }

    final clampedTier = (u / tanadaTierWidth).floor().clamp(0, tierCount - 1);
    final halfZ = tanadaTierHalfZ(clampedTier);
    if (dz >= halfZ) {
      return rawHeight;
    }

    final wZ = dz > halfZ - 1.8
        ? 1.0 - _quintic((dz - (halfZ - 1.8)) / 1.8)
        : 1.0;
    final double wX;
    if (u < 0) {
      wX = 1.0 - _quintic((-u) / 2.4);
    } else if (u > totalDepth) {
      wX = 1.0 - _quintic((u - totalDepth) / 3.2);
    } else {
      wX = 1.0;
    }
    final weight = wX * wZ;
    if (weight <= 1e-5) {
      return rawHeight;
    }

    final double shelfY;
    if (u <= 0) {
      shelfY = tanadaTierElevations.first - 0.34;
    } else if (u >= totalDepth) {
      shelfY = tanadaTierElevations.last + 0.24;
    } else {
      final tier = clampedTier;
      final localU = u - tier * tanadaTierWidth;
      final basinY = tanadaTierElevations[tier];
      final bundCrownY = basinY + 0.115;
      final prevFloorY = tier == 0
          ? math.min(rawHeight, basinY - 0.38)
          : tanadaTierElevations[tier - 1];
      if (localU < 0.84) {
        final t = _quintic(localU / 0.84);
        shelfY = prevFloorY + (bundCrownY - prevFloorY) * t;
      } else if (localU < 1.04) {
        shelfY = bundCrownY;
      } else {
        final double basinFloor;
        if (localU < 1.24) {
          final t = _quintic((localU - 1.04) / 0.20);
          basinFloor = bundCrownY + (basinY - bundCrownY) * t;
        } else {
          basinFloor =
              basinY +
              0.008 *
                  math.sin(x * 1.35 + z * 0.85) *
                  math.cos(z * 1.25 - x * 0.65);
        }
        final endBund = _quintic(
          ((dz - (halfZ - 2.48)) / 0.46).clamp(0.0, 1.0),
        );
        shelfY = basinFloor + (bundCrownY - basinFloor) * endBund;
      }
    }

    return rawHeight + (shelfY - rawHeight) * weight;
  }

  double _evaluateGradedPoint(
    double x,
    double z, {
    required List<TerraceCourse> sortedTerraces,
    required Map<TerraceCourse, List<_RoadTerraceCrossing>> crossingsByTerrace,
    required bool recessUnderStairs,
  }) {
    var height = _realm == ShowcaseRealm.shukubaValley
        ? sampleTanadaGradedElevation(x, z, sampleRawTerrain(x, z))
        : sampleRawTerrain(x, z);
    for (var i = 0; i < sortedTerraces.length; i++) {
      final terrace = sortedTerraces[i];
      height = terrace.sampleGradedElevation(x, z, height);

      final crossings = crossingsByTerrace[terrace];
      if (crossings == null || crossings.isEmpty) {
        continue;
      }
      for (var k = 0; k < crossings.length; k++) {
        final c = crossings[k];
        if (c.isBridgeApproach) {
          continue;
        }
        final relX = x - c.point.x;
        final relZ = z - c.point.z;
        final uAlong = (relX * c.along.x + relZ * c.along.z).abs();
        final outerLat = c.halfWallGap + 0.65;
        if (uAlong >= outerLat) {
          continue;
        }
        final inward = relX * c.platNormal.x + relZ * c.platNormal.z;
        const inStart = -1.72;
        const inEnd = 0.94;
        final maxOutMargin = recessUnderStairs ? 0.52 : 0.45;
        if (inward < inStart - maxOutMargin || inward > inEnd + maxOutMargin) {
          continue;
        }
        if (inward >= inStart - 0.45 && inward <= inEnd + 0.45) {
          final latFrac =
              ((uAlong - (c.roadWidth * 0.5 + 0.06)) /
                      (outerLat - (c.roadWidth * 0.5 + 0.06)))
                  .clamp(0.0, 1.0);
          final wLat = 1.0 - _quintic(latFrac);
          final endFade = inward < inStart
              ? 1.0 - _quintic((inStart - inward) / 0.45)
              : (inward > inEnd
                    ? 1.0 - _quintic((inward - inEnd) / 0.45)
                    : 1.0);
          final weight = wLat * endFade;
          if (weight > 1e-5) {
            final f = ((inward - inStart) / (inEnd - inStart)).clamp(0.0, 1.0);
            final stairY = c.lowY + (c.topY - c.lowY) * (f * f * (3 - 2 * f));
            height = height + (stairY - height) * weight;
          }
        }
        if (recessUnderStairs) {
          final halfRoad = c.roadWidth * 0.5;
          if (uAlong < halfRoad + 0.30 && inward > -2.20 && inward < 1.44) {
            final inRecess = inward < -1.72
                ? 1.0 - _quintic((-1.72 - inward) / 0.48)
                : (inward > 0.98
                      ? 1.0 - _quintic((inward - 0.98) / 0.46)
                      : 1.0);
            final latRecess = uAlong <= halfRoad + 0.02
                ? 1.0
                : 1.0 - _quintic((uAlong - (halfRoad + 0.02)) / 0.28);
            height -= 0.18 * inRecess * latRecess;
          }
        }
      }
    }
    return height;
  }

  double sampleGroundHeight(
    double x,
    double z, {
    Iterable<TerraceCourse> terraces = const [],
    Iterable<RoadSpline> roads = const [],
  }) {
    if (_realm == ShowcaseRealm.shukubaValley &&
        TerrainConfig.isInsideBridgeFootprint(x, z)) {
      return TerrainConfig.bridgeDeckHeightAt(x);
    }

    final inTerraces = terraces is List<TerraceCourse>
        ? terraces
        : terraces.toList();
    if (inTerraces.isEmpty) {
      return _realm == ShowcaseRealm.shukubaValley
          ? sampleTanadaGradedElevation(x, z, sampleRawTerrain(x, z))
          : sampleRawTerrain(x, z);
    }

    final inRoads = roads is List<RoadSpline> ? roads : roads.toList();
    if (!identical(inTerraces, _cachedTerracesRef) ||
        !identical(inRoads, _cachedRoadsRef)) {
      if (_sameElements(_cachedTerracesRef, inTerraces) &&
          _sameElements(_cachedRoadsRef, inRoads)) {
        _cachedTerracesRef = inTerraces;
        _cachedRoadsRef = inRoads;
      } else {
        final sorted = List<TerraceCourse>.of(inTerraces)
          ..sort((a, b) => a.topElevation.compareTo(b.topElevation));
        final crossings = <TerraceCourse, List<_RoadTerraceCrossing>>{
          if (inRoads.isNotEmpty)
            for (final t in sorted)
              t: _findCrossingsForTerrace(t, inRoads, sorted),
        };
        _cachedTerracesRef = inTerraces;
        _cachedRoadsRef = inRoads;
        _cachedSortedTerraces = sorted;
        _cachedCrossings = crossings;
      }
    }

    return _evaluateGradedPoint(
      x,
      z,
      sortedTerraces: _cachedSortedTerraces,
      crossingsByTerrace: _cachedCrossings,
      recessUnderStairs: false,
    );
  }

  static double horizontalDistanceToSegment(
    double px,
    double pz,
    Vec3 a,
    Vec3 b,
  ) {
    final abx = b.x - a.x;
    final abz = b.z - a.z;
    final lenSq = abx * abx + abz * abz;
    if (lenSq <= 1e-8) {
      final dx = px - a.x;
      final dz = pz - a.z;
      return math.sqrt(dx * dx + dz * dz);
    }
    final t = (((px - a.x) * abx + (pz - a.z) * abz) / lenSq).clamp(0.0, 1.0);
    final cx = a.x + abx * t;
    final cz = a.z + abz * t;
    final dx = px - cx;
    final dz = pz - cz;
    return math.sqrt(dx * dx + dz * dz);
  }

  static double signedFootprintMargin(double px, double pz, PlacedStructure s) {
    final dx = px - s.position.x;
    final dz = pz - s.position.z;
    final cy = math.cos(-s.yawRadians);
    final sy = math.sin(-s.yawRadians);
    final lx = (dx * cy + dz * sy).abs();
    final lz = (-dx * sy + dz * cy).abs();
    final spec = s.kind.spec;
    final mx = lx - spec.footprintWidth * 0.5;
    final mz = lz - spec.footprintDepth * 0.5;
    if (mx <= 0 && mz <= 0) {
      return math.max(mx, mz);
    }
    final ox = math.max<double>(0, mx);
    final oz = math.max<double>(0, mz);
    return math.sqrt(ox * ox + oz * oz);
  }

  MeshGeometry _buildChunkGeometry({
    required int cx,
    required int cz,
    required Iterable<TerraceCourse> terraces,
    required Iterable<RoadSpline> roads,
    required Iterable<PlacedStructure> structures,
  }) {
    final minX = TerrainConfig.chunkMinX(cx);
    final maxX = TerrainConfig.chunkMaxX(cx);
    final minZ = TerrainConfig.chunkMinZ(cz);
    final maxZ = TerrainConfig.chunkMaxZ(cz);
    const step = TerrainConfig.gridStep;

    const queryMargin = 6.0;
    final qMinX = minX - queryMargin;
    final qMaxX = maxX + queryMargin;
    final qMinZ = minZ - queryMargin;
    final qMaxZ = maxZ + queryMargin;

    final activeTerraces = <TerraceCourse>[];
    for (final t in terraces) {
      var overlaps = false;
      for (final cp in t.crestPoints) {
        if (cp.x >= qMinX && cp.x <= qMaxX && cp.z >= qMinZ && cp.z <= qMaxZ) {
          overlaps = true;
          break;
        }
      }
      if (overlaps) {
        activeTerraces.add(t);
      }
    }
    activeTerraces.sort((a, b) => a.topElevation.compareTo(b.topElevation));

    final activeRoads = <RoadSpline>[];
    for (final r in roads) {
      var overlaps = false;
      for (final cp in r.controlPoints) {
        if (cp.x >= qMinX - r.widthMeters &&
            cp.x <= qMaxX + r.widthMeters &&
            cp.z >= qMinZ - r.widthMeters &&
            cp.z <= qMaxZ + r.widthMeters) {
          overlaps = true;
          break;
        }
      }
      if (overlaps) {
        activeRoads.add(r);
      }
    }

    final activeCrossings = <TerraceCourse, List<_RoadTerraceCrossing>>{
      if (activeRoads.isNotEmpty)
        for (final t in activeTerraces)
          t: _findCrossingsForTerrace(t, activeRoads, activeTerraces),
    };

    final roadSegAx = <double>[];
    final roadSegAz = <double>[];
    final roadSegBx = <double>[];
    final roadSegBz = <double>[];
    final roadSegHw = <double>[];
    for (final road in activeRoads) {
      final pts = road.smoothCenterline(stepMeters: 1.4);
      final hw = road.widthMeters * 0.5;
      for (var i = 0; i < pts.length - 1; i++) {
        final ax = pts[i].x;
        final az = pts[i].z;
        final bx = pts[i + 1].x;
        final bz = pts[i + 1].z;
        if (math.max(ax, bx) >= minX - hw - 3.0 &&
            math.min(ax, bx) <= maxX + hw + 3.0 &&
            math.max(az, bz) >= minZ - hw - 3.0 &&
            math.min(az, bz) <= maxZ + hw + 3.0) {
          roadSegAx.add(ax);
          roadSegAz.add(az);
          roadSegBx.add(bx);
          roadSegBz.add(bz);
          roadSegHw.add(hw);
        }
      }
    }

    final terSegAx = <double>[];
    final terSegAz = <double>[];
    final terSegBx = <double>[];
    final terSegBz = <double>[];
    for (final t in activeTerraces) {
      for (var i = 0; i < t.crestPoints.length - 1; i++) {
        final ax = t.crestPoints[i].x;
        final az = t.crestPoints[i].z;
        final bx = t.crestPoints[i + 1].x;
        final bz = t.crestPoints[i + 1].z;
        if (math.max(ax, bx) >= minX - 3.0 &&
            math.min(ax, bx) <= maxX + 3.0 &&
            math.max(az, bz) >= minZ - 3.0 &&
            math.min(az, bz) <= maxZ + 3.0) {
          terSegAx.add(ax);
          terSegAz.add(az);
          terSegBx.add(bx);
          terSegBz.add(bz);
        }
      }
    }

    final buildingList = <PlacedStructure>[];
    final naturalList = <PlacedStructure>[];
    for (final s in structures) {
      if (s.position.x >= minX - 8.0 &&
          s.position.x <= maxX + 8.0 &&
          s.position.z >= minZ - 8.0 &&
          s.position.z <= maxZ + 8.0) {
        if (s.kind.isNaturalFeature) {
          naturalList.add(s);
        } else {
          buildingList.add(s);
        }
      }
    }

    const skirtDim = 91;
    final skirtHeights = Float64List(skirtDim * skirtDim);
    for (var sr = 0; sr < skirtDim; sr++) {
      final z = minZ + (sr - 1) * step;
      for (var sc = 0; sc < skirtDim; sc++) {
        final x = minX + (sc - 1) * step;
        final y = _evaluateGradedPoint(
          x,
          z,
          sortedTerraces: activeTerraces,
          crossingsByTerrace: activeCrossings,
          recessUnderStairs: true,
        );
        skirtHeights[sr * skirtDim + sc] = y;
      }
    }

    const localCols = 89;
    const localRows = 89;
    final builder = GeometryBuilder();

    for (var lr = 0; lr < localRows; lr++) {
      final sr = lr + 1;
      final z = minZ + lr * step;
      final v =
          (z - TerrainConfig.minZ) / (TerrainConfig.maxZ - TerrainConfig.minZ);
      final rivX = TerrainConfig.riverCenterX(z);

      for (var lc = 0; lc < localCols; lc++) {
        final sc = lc + 1;
        final x = minX + lc * step;
        final u =
            (x - TerrainConfig.minX) /
            (TerrainConfig.maxX - TerrainConfig.minX);
        final y = skirtHeights[sr * skirtDim + sc];

        final hL = skirtHeights[sr * skirtDim + (sc - 1)];
        final hR = skirtHeights[sr * skirtDim + (sc + 1)];
        final hD = skirtHeights[(sr - 1) * skirtDim + sc];
        final hU = skirtHeights[(sr + 1) * skirtDim + sc];

        final nx = hL - hR;
        const ny = 1.0;
        final nz = hD - hU;
        final invLen = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz);

        final rivDist = (x - rivX).abs();
        var roadWear = 0.0;
        for (var s = 0; s < roadSegAx.length; s++) {
          final ax = roadSegAx[s];
          final az = roadSegAz[s];
          final bx = roadSegBx[s];
          final bz = roadSegBz[s];
          final hw = roadSegHw[s];
          if (x < math.min(ax, bx) - hw - 3.0 ||
              x > math.max(ax, bx) + hw + 3.0 ||
              z < math.min(az, bz) - hw - 3.0 ||
              z > math.max(az, bz) + hw + 3.0) {
            continue;
          }
          final vx = bx - ax;
          final vz = bz - az;
          final lenSq = vx * vx + vz * vz;
          final t = lenSq <= 1e-8
              ? 0.0
              : (((x - ax) * vx + (z - az) * vz) / lenSq).clamp(0.0, 1.0);
          final dx = x - (ax + vx * t);
          final dz = z - (az + vz * t);
          final d = math.sqrt(dx * dx + dz * dz);
          final w = 1.0 - ((d - hw) / 2.6).clamp(0.0, 1.0);
          if (w > roadWear) {
            roadWear = w;
          }
        }

        var yardWear = 0.0;
        var plinthDamp = 0.0;
        for (var bIdx = 0; bIdx < buildingList.length; bIdx++) {
          final b = buildingList[bIdx];
          final dx = x - b.position.x;
          final dz = z - b.position.z;
          if (dx * dx + dz * dz > 42) {
            continue;
          }
          final margin = signedFootprintMargin(x, z, b);
          final yw = 1.0 - (margin / 2.5).clamp(0.0, 1.0);
          if (yw > yardWear) {
            yardWear = yw;
          }
          if (margin > -0.3 && margin < 0.78) {
            final pd = 1.0 - margin.abs() / 0.78;
            if (pd > plinthDamp) {
              plinthDamp = pd;
            }
          }
        }

        var habitatMoss = 0.0;
        for (var tIdx = 0; tIdx < terSegAx.length; tIdx++) {
          final ax = terSegAx[tIdx];
          final az = terSegAz[tIdx];
          final bx = terSegBx[tIdx];
          final bz = terSegBz[tIdx];
          if (x < math.min(ax, bx) - 2.8 ||
              x > math.max(ax, bx) + 2.8 ||
              z < math.min(az, bz) - 2.8 ||
              z > math.max(az, bz) + 2.8) {
            continue;
          }
          final vx = bx - ax;
          final vz = bz - az;
          final lenSq = vx * vx + vz * vz;
          final t = lenSq <= 1e-8
              ? 0.0
              : (((x - ax) * vx + (z - az) * vz) / lenSq).clamp(0.0, 1.0);
          final dx = x - (ax + vx * t);
          final dz = z - (az + vz * t);
          final tm = 1.0 - (math.sqrt(dx * dx + dz * dz) / 2.4).clamp(0.0, 1.0);
          if (tm > habitatMoss) {
            habitatMoss = tm;
          }
        }

        for (var nIdx = 0; nIdx < naturalList.length; nIdx++) {
          final n = naturalList[nIdx];
          final dx = x - n.position.x;
          final dz = z - n.position.z;
          final dSq = dx * dx + dz * dz;
          if (dSq < 11.5) {
            final nm = 1.0 - (math.sqrt(dSq) / 3.35).clamp(0.0, 1.0);
            if (nm > habitatMoss) {
              habitatMoss = nm;
            }
          }
        }

        if (_realm == ShowcaseRealm.minatoJo) {
          final coastX = minatoCoastlineX(z);
          final seaward = x - coastX;
          final slopeSteepness = (1.0 - (ny * invLen)).clamp(0.0, 1.0);
          final wx = x + 2.0 * math.sin(z * 0.14 + 0.5);
          final wz = z + 2.0 * math.cos(x * 0.15 - 0.3);
          final warmWash =
              0.5 + 0.5 * math.sin(wx * 0.15 + wz * 0.12) * math.cos(wz * 0.18);

          var rCol = 0.80 + 0.16 * warmWash;
          var gCol = 0.84 + 0.14 * warmWash;
          var bCol = 0.68 + 0.12 * warmWash;

          // Granite cliff slopes & promontory bluffs
          final cliffT = (slopeSteepness * 3.8).clamp(0.0, 1.0);
          rCol = rCol * (1 - cliffT) + 0.60 * cliffT;
          gCol = gCol * (1 - cliffT) + 0.62 * cliffT;
          bCol = bCol * (1 - cliffT) + 0.64 * cliffT;

          // Waterfront stone quay promenade & Honmaru masonry apron
          final onQuay =
              z >= -10.8 && z <= 32.2 && x >= coastX - 9.2 && x <= coastX + 0.2;
          final onCastle = z >= -44.0 && z <= -12.0 && x >= -4.0 && x <= 26.5;
          final urbanApron = onQuay || onCastle ? 0.85 : 0.0;

          final mossBlend = habitatMoss * 0.44;
          rCol = rCol * (1 - mossBlend) + 0.58 * mossBlend;
          gCol = gCol * (1 - mossBlend) + 0.82 * mossBlend;
          bCol = bCol * (1 - mossBlend) + 0.50 * mossBlend;

          final totalWear = math.max(
            math.max(roadWear * 0.90, yardWear * 0.82),
            urbanApron,
          );
          rCol = rCol * (1 - totalWear) + 1.04 * totalWear;
          gCol = gCol * (1 - totalWear) + 0.92 * totalWear;
          bCol = bCol * (1 - totalWear) + 0.78 * totalWear;

          final dampShade = 1.0 - 0.24 * plinthDamp;
          rCol *= dampShade;
          gCol *= dampShade;
          bCol *= dampShade;

          final naturalShoreMask = !(onQuay || onCastle);
          final pebbleShoreT = naturalShoreMask && y < 1.15 && y > -0.82
              ? (1.0 - ((y - 0.10).abs() / 0.95).clamp(0.0, 1.0))
              : 0.0;
          final dryPebbleW = pebbleShoreT * (y > -0.22 ? 0.78 : 0.35);
          rCol = rCol * (1 - dryPebbleW) + 0.86 * dryPebbleW;
          gCol = gCol * (1 - dryPebbleW) + 0.80 * dryPebbleW;
          bCol = bCol * (1 - dryPebbleW) + 0.66 * dryPebbleW;

          final seaWet = seaward >= 1.8
              ? 1.0
              : (y < -0.10 ? ((-0.10 - y) / 0.95).clamp(0.0, 1.0) : 0.0);
          final finalR = rCol * (1 - seaWet * 0.64) + 0.34 * (seaWet * 0.64);
          final finalG = gCol * (1 - seaWet * 0.64) + 0.38 * (seaWet * 0.64);
          final finalB = bCol * (1 - seaWet * 0.64) + 0.36 * (seaWet * 0.64);
          final shoreWear = math.max(dryPebbleW * 0.92, seaWet * 0.82);
          final wearAlpha =
              (math.max(totalWear, shoreWear) * (1.0 - habitatMoss * 0.30))
                  .clamp(0.0, 1.0);

          builder
            ..normal(Vector3(nx * invLen, ny * invLen, nz * invLen))
            ..color(Vector4(finalR, finalG, finalB, wearAlpha))
            ..texCoord(Vector2(u * 16.0, v * 16.0))
            ..addVertex(Vector3(x, y, z));
          continue;
        }

        final tanadaMoss = sampleTanadaMossAffinity(x, z);
        if (tanadaMoss > habitatMoss) {
          habitatMoss = tanadaMoss;
        }
        final inTanadaBasin = isInsideTanadaFloodedBasin(x, z);

        final wx = x + 2.2 * math.sin(z * 0.14 + 0.5);
        final wz = z + 2.2 * math.cos(x * 0.15 - 0.3);
        final warmWash =
            0.5 + 0.5 * math.sin(wx * 0.16 + wz * 0.13) * math.cos(wz * 0.19);
        final riverBandFade = (!inTanadaBasin && rivDist < 9.5)
            ? (1.0 - ((rivDist - 6.0) / 3.5).clamp(0.0, 1.0))
            : 0.0;
        final mossCollarT =
            (1.0 - ((y - 0.08).abs() / 0.38).clamp(0.0, 1.0)) * riverBandFade;
        final pebbleBarT =
            (1.0 - ((y - (-0.35)).abs() / 0.55).clamp(0.0, 1.0)) *
            riverBandFade *
            (0.78 + 0.22 * warmWash);
        final submergedT = ((-0.50 - y) / 0.72).clamp(0.0, 1.0) * riverBandFade;

        var rCol = 0.88 + 0.18 * warmWash;
        var gCol = 0.86 + 0.14 * warmWash;
        var bCol = 0.78 + 0.12 * warmWash;

        if (inTanadaBasin) {
          rCol = 0.56;
          gCol = 0.53;
          bCol = 0.40;
        }

        if (x < -35.0) {
          final loamT = (((-x) - 35.0) / 20.0).clamp(0.0, 1.0);
          final furrow = 0.04 * math.sin(z * 1.8) * math.cos(x * 0.4);
          rCol = rCol * (1 - loamT) + (0.80 + furrow) * loamT;
          gCol = gCol * (1 - loamT) + (0.74 + furrow * 0.8) * loamT;
          bCol = bCol * (1 - loamT) + (0.60 + furrow * 0.6) * loamT;
        }

        final mossBlend = habitatMoss * 0.42;
        rCol = rCol * (1 - mossBlend) + 0.62 * mossBlend;
        gCol = gCol * (1 - mossBlend) + 0.84 * mossBlend;
        bCol = bCol * (1 - mossBlend) + 0.54 * mossBlend;

        final totalWear = math.max(roadWear * 0.88, yardWear * 0.80);
        rCol = rCol * (1 - totalWear) + 1.08 * totalWear;
        gCol = gCol * (1 - totalWear) + 0.94 * totalWear;
        bCol = bCol * (1 - totalWear) + 0.78 * totalWear;

        final dampShade = 1.0 - 0.26 * plinthDamp;
        rCol *= dampShade;
        gCol *= dampShade;
        bCol *= dampShade;

        final collarMix = mossCollarT * 0.42;
        rCol = rCol * (1 - collarMix) + 0.54 * collarMix;
        gCol = gCol * (1 - collarMix) + 0.74 * collarMix;
        bCol = bCol * (1 - collarMix) + 0.46 * collarMix;

        final pebbleMix = pebbleBarT * 0.84;
        rCol = rCol * (1 - pebbleMix) + 0.94 * pebbleMix;
        gCol = gCol * (1 - pebbleMix) + 0.87 * pebbleMix;
        bCol = bCol * (1 - pebbleMix) + 0.72 * pebbleMix;

        final subMix = submergedT * 0.68;
        final finalR = rCol * (1 - subMix) + 0.34 * subMix;
        final finalG = gCol * (1 - subMix) + 0.42 * subMix;
        final finalB = bCol * (1 - subMix) + 0.44 * subMix;
        final bankWear = math.max(pebbleBarT * 0.90, submergedT * 0.82);
        final wearAlpha =
            (math.max(totalWear, bankWear) * (1.0 - habitatMoss * 0.30)).clamp(
              0.0,
              1.0,
            );

        builder
          ..normal(Vector3(nx * invLen, ny * invLen, nz * invLen))
          ..color(Vector4(finalR, finalG, finalB, wearAlpha))
          ..texCoord(Vector2(u * 16.0, v * 16.0))
          ..addVertex(Vector3(x, y, z));
      }
    }

    for (var lr = 0; lr < localRows - 1; lr++) {
      final sr = lr + 1;
      for (var lc = 0; lc < localCols - 1; lc++) {
        final sc = lc + 1;
        final v00 = lr * localCols + lc;
        final v10 = v00 + 1;
        final v01 = v00 + localCols;
        final v11 = v01 + 1;

        final h00 = skirtHeights[sr * skirtDim + sc];
        final h10 = skirtHeights[sr * skirtDim + sc + 1];
        final h01 = skirtHeights[(sr + 1) * skirtDim + sc];
        final h11 = skirtHeights[(sr + 1) * skirtDim + sc + 1];

        if ((h00 - h11).abs() < (h10 - h01).abs()) {
          builder
            ..addTriangle(v00, v01, v11)
            ..addTriangle(v00, v11, v10);
        } else {
          builder
            ..addTriangle(v00, v01, v10)
            ..addTriangle(v10, v01, v11);
        }
      }
    }

    return builder.build();
  }

  Node buildTerrainChunkNode(
    int cx,
    int cz,
    ShukubaMaterialResolver resolveMaterial, {
    Iterable<TerraceCourse> terraces = const [],
    Iterable<RoadSpline> roads = const [],
    Iterable<PlacedStructure> structures = const [],
  }) {
    final mat = resolveMaterial(ShukubaSurfaceRole.packedEarth);
    final chunkIdx = cz * TerrainConfig.gridDimension + cx;
    final MeshGeometry geo;
    if (!dirtyChunkIndices.contains(chunkIdx) &&
        geometryCache.containsKey(chunkIdx)) {
      geo = geometryCache[chunkIdx]!;
    } else {
      geo = _buildChunkGeometry(
        cx: cx,
        cz: cz,
        terraces: terraces,
        roads: roads,
        structures: structures,
      );
      geometryCache[chunkIdx] = geo;
      dirtyChunkIndices.remove(chunkIdx);
    }
    final chunkNode = Node(
      name: 'terrain_tile_${cz}_$cx',
      mesh: Mesh(geo, mat),
    );
    return markSubtreeShadowStatic(chunkNode);
  }

  Node buildTerrainNode(
    ShukubaMaterialResolver resolveMaterial, {
    Iterable<TerraceCourse> terraces = const [],
    Iterable<RoadSpline> roads = const [],
    Iterable<PlacedStructure> structures = const [],
  }) {
    final root = Node(name: 'terrain_tiled_root');
    final mat = resolveMaterial(ShukubaSurfaceRole.packedEarth);

    for (var cz = 0; cz < TerrainConfig.gridDimension; cz++) {
      for (var cx = 0; cx < TerrainConfig.gridDimension; cx++) {
        final chunkIdx = cz * TerrainConfig.gridDimension + cx;
        final MeshGeometry geo;
        if (!dirtyChunkIndices.contains(chunkIdx) &&
            geometryCache.containsKey(chunkIdx)) {
          geo = geometryCache[chunkIdx]!;
        } else {
          geo = _buildChunkGeometry(
            cx: cx,
            cz: cz,
            terraces: terraces,
            roads: roads,
            structures: structures,
          );
          geometryCache[chunkIdx] = geo;
          dirtyChunkIndices.remove(chunkIdx);
        }
        root.add(Node(name: 'terrain_tile_${cz}_$cx', mesh: Mesh(geo, mat)));
      }
    }

    root
      ..add(buildTanadaPaddiesNode(resolveMaterial))
      ..add(buildMitsukeCheckpointsNode(resolveMaterial));

    return markSubtreeShadowStatic(root);
  }

  Node buildTanadaPaddiesNode(ShukubaMaterialResolver resolveMaterial) {
    final root = Node(name: 'terrain_tile_tanada_paddies');
    final waterMat = resolveMaterial(ShukubaSurfaceRole.riverWater);
    final stoneMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final timberMat = resolveMaterial(ShukubaSurfaceRole.charredTimber);
    final shootMat = resolveMaterial(ShukubaSurfaceRole.bambooCanopy);

    final waterBuilder = GeometryBuilder();
    final stoneBuilder = GeometryBuilder();
    final timberBuilder = GeometryBuilder();
    final shootBuilder = GeometryBuilder();

    const waterClearance = 0.088;
    const segsZ = 32;

    for (final isSouth in const [false, true]) {
      final centerZ = isSouth ? -36.0 : 36.0;
      for (var tier = 0; tier < tanadaTierElevations.length; tier++) {
        final basinY = tanadaTierElevations[tier];
        final waterY = basinY + waterClearance;
        final prevY = tier == 0
            ? basinY - 0.42
            : tanadaTierElevations[tier - 1];
        final halfZ = tanadaTierHalfZ(tier) - 2.52;
        final zMin = centerZ - halfZ;
        final zMax = centerZ + halfZ;
        final uWater0 = tier * tanadaTierWidth + 1.28;
        final uWater1 = (tier + 1) * tanadaTierWidth - 0.28;

        for (var s = 0; s < segsZ; s++) {
          final z0 = zMin + (zMax - zMin) * (s / segsZ);
          final z1 = zMin + (zMax - zMin) * ((s + 1) / segsZ);
          final base0 = tanadaBaseCurveX(z0);
          final base1 = tanadaBaseCurveX(z1);

          final tipFrac0 = ((2 * s / segsZ) - 1.0).abs();
          final tipFrac1 = ((2 * (s + 1) / segsZ) - 1.0).abs();
          final midU = 0.5 * (uWater0 + uWater1);
          final baseHalfU = 0.5 * (uWater1 - uWater0);
          double taperedHalfU(double tf) {
            if (tf <= 0.66) {
              return baseHalfU;
            }
            final u = ((tf - 0.66) / 0.34).clamp(0.0, 1.0);
            return baseHalfU * math.sqrt(math.max(0.06, 1.0 - u * u * 0.94));
          }

          final halfU0 = taperedHalfU(tipFrac0);
          final halfU1 = taperedHalfU(tipFrac1);
          final wx0A = base0 + midU - halfU0;
          final wx0B = base0 + midU + halfU0;
          final wx1A = base1 + midU - halfU1;
          final wx1B = base1 + midU + halfU1;

          EdoKitBuilder.addQuadOutward(
            waterBuilder,
            Vector3(wx0A, waterY, z0),
            Vector3(wx0B, waterY, z0),
            Vector3(wx1B, waterY, z1),
            Vector3(wx1A, waterY, z1),
            Vector3(0, 1, 0),
          );

          if ((s * 3 + tier * 2) % 6 == 1) {
            final mz = 0.5 * (z0 + z1);
            final mBase = tanadaBaseCurveX(mz);
            final stoneX = mBase + tier * tanadaTierWidth + 0.30;
            final stoneY = 0.5 * (prevY + basinY) + 0.07;
            final h =
                (math.sin((tier * 23 + s * 11 + (isSouth ? 97 : 13)) * 1.7) *
                        913.7)
                    .abs() %
                1.0;
            EdoKitBuilder.addRockBoulder(
              stoneBuilder,
              Vector3(stoneX, stoneY, mz),
              Vector3(0.24 + 0.08 * h, 0.17 + 0.05 * h, 0.30 + 0.10 * (1 - h)),
              yaw: s * 0.72 + tier * 0.45,
              seed: tier * 31 + s * 7 + (isSouth ? 101 : 17),
            );
          }
        }

        final spillwayZ =
            centerZ + ((tier.isEven ? 1.0 : -1.0) * (3.2 + tier * 1.15));
        final spillX = tanadaBaseCurveX(spillwayZ) + tier * tanadaTierWidth;
        final troughTopY = basinY + 0.13;
        EdoKitBuilder.addBox(
          timberBuilder,
          Vector3(spillX + 0.06, troughTopY - 0.06, spillwayZ - 0.14),
          Vector3(spillX + 1.04, troughTopY, spillwayZ + 0.14),
          color: Vector4(0.84, 0.78, 0.68, 1),
        );

        for (var pz = zMin + 0.85; pz < zMax - 0.75; pz += 1.05) {
          final rowBase = tanadaBaseCurveX(pz);
          final rowX0 = rowBase + uWater0 + 0.46;
          final rowX1 = rowBase + uWater1 - 0.42;
          for (var px = rowX0; px < rowX1; px += 0.92) {
            final jitterX = 0.05 * math.cos(px * 1.7 - pz * 1.4);
            final jitterZ = 0.06 * math.sin(px * 1.9 + pz * 1.3);
            final sx = px + jitterX;
            final sz = pz + jitterZ;
            final seed = (math.sin(sx * 12.7 + sz * 7.3) * 419.3).abs() % 1.0;
            final shootColor = Vector4(
              0.72 + 0.14 * seed,
              0.98 + 0.10 * (1 - seed),
              0.44 + 0.08 * seed,
              1,
            );
            for (var b = 0; b < 3; b++) {
              final bladeYaw = seed * math.pi * 2 + b * (math.pi * 2 / 3);
              EdoKitBuilder.addArchedFoliageCard(
                shootBuilder,
                Vector3(sx, waterY - 0.02, sz),
                yaw: bladeYaw,
                pitchUp: 0.92 + 0.12 * b,
                length: 0.25 + 0.05 * seed,
                width: 0.14,
                droop: 0.06,
                color: shootColor,
              );
            }
          }
        }
      }
    }

    root
      ..add(Node(mesh: Mesh(waterBuilder.build(), waterMat)))
      ..add(Node(mesh: Mesh(stoneBuilder.build(), stoneMat)))
      ..add(Node(mesh: Mesh(timberBuilder.build(), timberMat)))
      ..add(Node(mesh: Mesh(shootBuilder.build(), shootMat)));

    return markSubtreeShadowStatic(root);
  }

  Node buildMitsukeCheckpointsNode(ShukubaMaterialResolver resolveMaterial) {
    final root = Node(name: 'terrain_tile_mitsuke_checkpoints');
    final stoneMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final timberMat = resolveMaterial(ShukubaSurfaceRole.charredTimber);
    final plasterMat = resolveMaterial(ShukubaSurfaceRole.plasterWall);
    final roofMat = resolveMaterial(ShukubaSurfaceRole.kawaraTile);

    final stoneBuilder = GeometryBuilder();
    final timberBuilder = GeometryBuilder();
    final plasterBuilder = GeometryBuilder();
    final roofBuilder = GeometryBuilder();

    const checkpointXList = [-66.0, 66.0];

    for (final cx in checkpointXList) {
      final gy = sampleRawTerrain(cx, 0);
      final bottomY = gy - 0.45;
      final rampartTopY = gy + 2.45;

      EdoKitBuilder.addBox(
        stoneBuilder,
        Vector3(cx - 3.4, bottomY, 2.05),
        Vector3(cx + 3.4, rampartTopY, 5.25),
        color: Vector4(0.92, 0.91, 0.88, 1),
      );
      EdoKitBuilder.addBox(
        stoneBuilder,
        Vector3(cx - 3.4, bottomY, -5.25),
        Vector3(cx + 3.4, rampartTopY, -2.05),
        color: Vector4(0.92, 0.91, 0.88, 1),
      );
      for (final signZ in const [-1.0, 1.0]) {
        final curbZ0 = signZ > 0 ? 1.74 : -2.04;
        final curbZ1 = signZ > 0 ? 2.04 : -1.74;
        EdoKitBuilder.addBox(
          stoneBuilder,
          Vector3(cx - 3.25, bottomY + 0.04, curbZ0),
          Vector3(cx + 3.25, gy + 0.14, curbZ1),
          color: Vector4(0.94, 0.93, 0.90, 1),
        );
      }

      final wingMinX = cx < 0 ? (cx - 3.38) : (cx + 2.88);
      final wingMaxX = cx < 0 ? (cx - 2.88) : (cx + 3.38);
      EdoKitBuilder.addBox(
        stoneBuilder,
        Vector3(wingMinX, bottomY + 0.01, 5.28),
        Vector3(wingMaxX, rampartTopY - 0.04, 6.72),
        color: Vector4(0.90, 0.89, 0.86, 1),
      );

      for (final signZ in const [-1.0, 1.0]) {
        for (final signX in const [-1.0, 1.0]) {
          final cornerX = cx + signX * 3.4;
          final innerZ = signZ * 2.05;
          for (var c = 0; c < 4; c++) {
            final qY0 = bottomY + 0.02 + c * 0.60;
            final qY1 = qY0 + 0.52;
            final longX = c.isEven ? 0.46 : 0.30;
            final wideZ = c.isEven ? 0.30 : 0.46;
            final qx0 = signX < 0 ? (cornerX - 0.04) : (cornerX - longX);
            final qx1 = signX < 0 ? (cornerX + longX) : (cornerX + 0.04);
            final qz0 = signZ > 0 ? (innerZ - 0.03) : (innerZ - wideZ);
            final qz1 = signZ > 0 ? (innerZ + wideZ) : (innerZ + 0.03);
            EdoKitBuilder.addBox(
              stoneBuilder,
              Vector3(qx0, qY0, qz0),
              Vector3(qx1, qY1, qz1),
              color: Vector4(0.96, 0.95, 0.92, 1),
            );
          }
        }
      }

      for (final signZ in const [-1.0, 1.0]) {
        final z0 = signZ > 0 ? 2.18 : -5.12;
        final z1 = signZ > 0 ? 5.12 : -2.18;
        EdoKitBuilder.addBox(
          timberBuilder,
          Vector3(cx - 3.28, rampartTopY + 0.01, z0),
          Vector3(cx + 3.28, rampartTopY + 0.09, z1),
        );
        final pZ0 = signZ > 0 ? 2.22 : -2.36;
        final pZ1 = signZ > 0 ? 2.36 : -2.22;
        for (final span in const [
          (-3.20, -1.47),
          (-1.17, 1.17),
          (1.47, 3.20),
        ]) {
          EdoKitBuilder.addBox(
            plasterBuilder,
            Vector3(cx + span.$1, rampartTopY + 0.105, pZ0),
            Vector3(cx + span.$2, rampartTopY + 0.78, pZ1),
          );
        }
        EdoKitBuilder.addBox(
          roofBuilder,
          Vector3(cx - 3.32, rampartTopY + 0.79, signZ > 0 ? 2.14 : -2.44),
          Vector3(cx + 3.32, rampartTopY + 0.87, signZ > 0 ? 2.44 : -2.14),
        );
      }

      const steps = 6;
      final dirX = cx < 0 ? -1.0 : 1.0;
      for (var s = 0; s < steps; s++) {
        final d0 = 1.58 + s * 0.212;
        final d1 = d0 + 0.198;
        final sx0 = dirX < 0 ? (cx - d1) : (cx + d0);
        final sx1 = dirX < 0 ? (cx - d0) : (cx + d1);
        final sy0 = bottomY + 0.02 + s * 0.003;
        final sy1 = gy + 0.34 + s * 0.39;
        EdoKitBuilder.addBox(
          stoneBuilder,
          Vector3(sx0, sy0, 5.30),
          Vector3(sx1, sy1, 6.26),
          color: Vector4(0.94, 0.93, 0.90, 1),
        );
      }

      final postTopY = gy + 2.92;
      for (final px in [cx - 1.32, cx + 1.32]) {
        for (final pz in [-2.28, 2.28]) {
          final plinthZ0 = pz > 0 ? 5.28 : -5.62;
          final plinthZ1 = pz > 0 ? 5.62 : -5.28;
          EdoKitBuilder.addBox(
            stoneBuilder,
            Vector3(px - 0.18, bottomY, plinthZ0),
            Vector3(px + 0.18, gy + 0.18, plinthZ1),
            color: Vector4(0.88, 0.86, 0.82, 1),
          );
          EdoKitBuilder.addBox(
            timberBuilder,
            Vector3(px - 0.13, rampartTopY + 0.09, pz - 0.13),
            Vector3(px + 0.13, postTopY + 0.42, pz + 0.13),
          );
        }
      }

      EdoKitBuilder.addBox(
        timberBuilder,
        Vector3(cx - 1.48, postTopY - 0.12, -2.52),
        Vector3(cx + 1.48, postTopY + 0.18, 2.52),
      );
      EdoKitBuilder.addBox(
        timberBuilder,
        Vector3(cx - 1.42, postTopY + 0.24, -2.46),
        Vector3(cx + 1.42, postTopY + 0.44, 2.46),
      );

      final roofEaveY = postTopY + 0.42;
      final roofRidgeY = roofEaveY + 1.02;
      EdoKitBuilder.addLeanToRoof(
        roofBuilder,
        xMin: cx - 2.15,
        xMax: cx + 2.15,
        zWall: -0.02,
        zFront: -2.95,
        yWall: roofRidgeY,
        yFront: roofEaveY,
        thick: 0.10,
      );
      EdoKitBuilder.addLeanToRoof(
        roofBuilder,
        xMin: cx - 2.15,
        xMax: cx + 2.15,
        zWall: 0.02,
        zFront: 2.95,
        yWall: roofRidgeY,
        yFront: roofEaveY,
        thick: 0.10,
      );
      EdoKitBuilder.addBox(
        roofBuilder,
        Vector3(cx - 2.22, roofRidgeY - 0.04, -0.14),
        Vector3(cx + 2.22, roofRidgeY + 0.12, 0.14),
      );
      EdoKitBuilder.addTriangleOutward(
        plasterBuilder,
        Vector3(cx - 1.98, roofEaveY + 0.02, -2.72),
        Vector3(cx - 1.98, roofRidgeY - 0.08, 0),
        Vector3(cx - 1.98, roofEaveY + 0.02, 2.72),
        Vector3(-1, 0, 0),
      );
      EdoKitBuilder.addTriangleOutward(
        plasterBuilder,
        Vector3(cx + 1.98, roofEaveY + 0.02, 2.72),
        Vector3(cx + 1.98, roofRidgeY - 0.08, 0),
        Vector3(cx + 1.98, roofEaveY + 0.02, -2.72),
        Vector3(1, 0, 0),
      );
    }

    root
      ..add(Node(mesh: Mesh(stoneBuilder.build(), stoneMat)))
      ..add(Node(mesh: Mesh(timberBuilder.build(), timberMat)))
      ..add(Node(mesh: Mesh(plasterBuilder.build(), plasterMat)))
      ..add(Node(mesh: Mesh(roofBuilder.build(), roofMat)));

    return markSubtreeShadowStatic(root);
  }

  static double extendedShukubaRiverCenterX(double z) {
    final base = TerrainConfig.riverCenterX(z);
    if (z.abs() <= 88.0) {
      return base;
    }
    final bend = _quintic((z.abs() - 88.0) / 50.0) * 44.0;
    return base + (z > 0 ? bend : -bend);
  }

  Node buildWaterNode(ShukubaMaterialResolver resolveMaterial) {
    final builder = GeometryBuilder();
    const minZ = -176.0;
    const maxZ = 176.0;
    const lengthSegs = 240;
    const crossSegs = 12;
    const zStep = (maxZ - minZ) / lengthSegs;
    const waterY = TerrainConfig.waterSurfaceElevation;
    const halfWidth = 6.8;
    const cols = crossSegs + 1;

    for (var i = 0; i <= lengthSegs; i++) {
      final z = minZ + i * zStep;
      final cX = extendedShukubaRiverCenterX(z);
      final v = i / lengthSegs;
      for (var c = 0; c <= crossSegs; c++) {
        final u = c / crossSegs;
        final x = cX + (u * 2 - 1) * halfWidth;
        builder
          ..texCoord(Vector2(u, v * 8.5))
          ..addVertex(Vector3(x, waterY, z));
      }
    }

    for (var i = 0; i < lengthSegs; i++) {
      for (var c = 0; c < crossSegs; c++) {
        final v00 = i * cols + c;
        final v01 = v00 + 1;
        final v10 = v00 + cols;
        final v11 = v10 + 1;
        builder
          ..addTriangle(v00, v10, v01)
          ..addTriangle(v01, v10, v11);
      }
    }

    final mesh = Mesh(
      builder.build(),
      resolveMaterial(ShukubaSurfaceRole.riverWater),
    );
    return markSubtreeShadowStatic(Node(mesh: mesh));
  }

  /// Seamless 360° terrain and ocean-seabed apron around the 4 outer sides
  /// strictly outside `[-88, +88]` and morphing to a `252m` circle.
  Node buildOuterTerrainApronNode(
    ShukubaMaterialResolver resolveMaterial, {
    Iterable<TerraceCourse> terraces = const [],
    Iterable<RoadSpline> roads = const [],
  }) {
    const halfExtents = <double>[88, 92, 98, 108, 122, 138, 158, 182, 212, 252];
    const segPerSide = 44;

    double outerCoastX(double z) {
      if (z < -88.0) {
        return minatoCoastlineX(-88) -
            _quintic(((-88.0 - z) / 55.0).clamp(0.0, 1.0)) * 18.0 +
            2.4 * math.sin(z * 0.08 + 0.5);
      }
      if (z > 88.0) {
        return minatoCoastlineX(88) -
            _quintic(((z - 88.0) / 55.0).clamp(0.0, 1.0)) * 24.0 +
            2.2 * math.cos(z * 0.07 - 0.4);
      }
      return minatoCoastlineX(z);
    }

    double seaBedY(double outDist) => outDist <= 1e-6
        ? -4.50
        : -4.50 -
              0.55 * _quintic(outDist / 8.0) -
              4.45 * _quintic((outDist - 8.0) / 156.0);

    ({double y, Vector4 color}) evalSample(double x, double z, double outDist) {
      if (outDist <= 1e-6) {
        final edgeY = sampleGroundHeight(
          x.clamp(-88.0, 88.0),
          z.clamp(-88.0, 88.0),
          terraces: terraces,
          roads: roads,
        );
        if (_realm == ShowcaseRealm.minatoJo) {
          final dryPebbleW = edgeY < 1.15 && edgeY > -0.35
              ? (1.0 - ((edgeY - 0.35).abs() / 0.85).clamp(0.0, 1.0)) * 0.72
              : 0.0;
          final seaWet = edgeY < -0.10
              ? ((-0.10 - edgeY) / 0.95).clamp(0.0, 1.0)
              : 0.0;
          final baseR = 0.76 * (1 - dryPebbleW) + 0.86 * dryPebbleW;
          final baseG = 0.84 * (1 - dryPebbleW) + 0.80 * dryPebbleW;
          final baseB = 0.66 * (1 - dryPebbleW) + 0.66 * dryPebbleW;
          return (
            y: edgeY,
            color: Vector4(
              baseR * (1 - seaWet * 0.64) + 0.34 * (seaWet * 0.64),
              baseG * (1 - seaWet * 0.64) + 0.38 * (seaWet * 0.64),
              baseB * (1 - seaWet * 0.64) + 0.36 * (seaWet * 0.64),
              math.max(dryPebbleW * 0.85, seaWet * 0.75),
            ),
          );
        }
        final rivDist = (x - TerrainConfig.riverCenterX(z)).abs();
        final bandFade = 1.0 - ((rivDist - 6.0) / 3.5).clamp(0.0, 1.0);
        final pebbleT =
            (1.0 - ((edgeY - (-0.42)).abs() / 0.48).clamp(0.0, 1.0)) * bandFade;
        final subT = ((-0.50 - edgeY) / 0.72).clamp(0.0, 1.0) * bandFade;
        var sR = 0.80 * (1 - pebbleT * 0.78) + 0.84 * (pebbleT * 0.78);
        var sG = 0.86 * (1 - pebbleT * 0.78) + 0.78 * (pebbleT * 0.78);
        var sB = 0.72 * (1 - pebbleT * 0.78) + 0.66 * (pebbleT * 0.78);
        sR = sR * (1 - subT * 0.68) + 0.34 * (subT * 0.68);
        sG = sG * (1 - subT * 0.68) + 0.42 * (subT * 0.68);
        sB = sB * (1 - subT * 0.68) + 0.44 * (subT * 0.68);
        return (
          y: edgeY,
          color: Vector4(
            sR,
            sG,
            sB,
            math.max(0.08, math.max(pebbleT * 0.90, subT * 0.82)),
          ),
        );
      }

      final xEdge = x.clamp(-88.0, 88.0);
      final zEdge = z.clamp(-88.0, 88.0);
      final edgeY = sampleGroundHeight(
        xEdge,
        zEdge,
        terraces: terraces,
        roads: roads,
      );

      final bedWave =
          0.42 * math.sin(x * 0.031 + z * 0.023) +
          0.28 * math.cos(z * 0.041 - x * 0.019);

      if (_realm == ShowcaseRealm.minatoJo) {
        final floorY = seaBedY(outDist) + bedWave * _quintic(outDist / 24.0);
        final coastX = outerCoastX(z);
        final seaward = x - coastX;
        if (seaward >= 18.5) {
          return (y: floorY, color: Vector4(0.32, 0.36, 0.36, 0.75));
        }
        var landH =
            edgeY +
            2.4 * _quintic(outDist / 34.0) +
            1.2 *
                math.sin(x * 0.045) *
                math.cos(z * 0.045) *
                _quintic(outDist / 24.0);
        if (seaward < 20.0) {
          final landDist = math.max<double>(0, coastX - x);
          final beachW = 1.0 - _quintic((landDist / 20.0).clamp(0.0, 1.0));
          final beachBerm = 0.48 + 0.16 * math.sin(z * 0.14 + 0.3);
          landH = landH + (beachBerm - landH) * beachW;
        }
        if (outDist > 26.0) {
          final tuck = _quintic((outDist - 26.0) / 42.0);
          final outerDrop =
              -8.2 - 0.015 * math.max<double>(0, outDist - 96.0) + bedWave;
          landH = landH * (1.0 - tuck) + outerDrop * tuck;
        }
        if (seaward > 0.0) {
          final tBeach = _quintic((seaward / 8.5).clamp(0.0, 1.0));
          final tShelf = _quintic(((seaward - 8.5) / 10.0).clamp(0.0, 1.0));
          final shoalTarget = -1.68 + 0.14 * math.sin(x * 0.17 + z * 0.13);
          final y =
              landH +
              (shoalTarget - landH) * tBeach +
              (floorY - shoalTarget) * tShelf;
          final dryP = y > -0.22 && y < 1.1
              ? (1.0 - ((y - 0.35).abs() / 0.85).clamp(0.0, 1.0)) * 0.72
              : 0.0;
          final wetU = y < -0.10 ? ((-0.10 - y) / 0.95).clamp(0.0, 1.0) : 0.0;
          final bR = 0.74 * (1 - dryP) + 0.86 * dryP;
          final bG = 0.82 * (1 - dryP) + 0.80 * dryP;
          final bB = 0.64 * (1 - dryP) + 0.66 * dryP;
          return (
            y: y,
            color: Vector4(
              bR * (1 - wetU * 0.64) + 0.32 * (wetU * 0.64),
              bG * (1 - wetU * 0.64) + 0.36 * (wetU * 0.64),
              bB * (1 - wetU * 0.64) + 0.36 * (wetU * 0.64),
              math.max(dryP * 0.85, wetU * 0.75),
            ),
          );
        }
        final outerTint = _quintic(((outDist - 8.0) / 30.0).clamp(0.0, 1.0));
        return (
          y: landH,
          color: Vector4(
            0.72 - 0.18 * outerTint,
            0.82 - 0.16 * outerTint,
            0.64 - 0.20 * outerTint,
            0.06,
          ),
        );
      }

      final rivX = extendedShukubaRiverCenterX(z);
      final rivDist = (x - rivX).abs();
      var hillY =
          edgeY +
          7.0 * _quintic(outDist / 36.0) +
          1.4 *
              math.sin(x * 0.04 + 0.5) *
              math.cos(z * 0.045 - 0.2) *
              _quintic(outDist / 24.0);
      if (outDist > 46.0) {
        final tuck = _quintic((outDist - 46.0) / 52.0);
        final outerDrop =
            -8.2 - 0.015 * math.max<double>(0, outDist - 96.0) + bedWave;
        hillY = hillY * (1.0 - tuck) + outerDrop * tuck;
      }

      if (z.abs() >= 88.0 && rivDist < 34.0 && outDist < 68.0) {
        const bedY = -1.78;
        final bankT = _quintic(((rivDist - 1.5) / 28.0).clamp(0.0, 1.0));
        final corridorY = bedY + (hillY - bedY) * bankT;
        final fadeT = _quintic((outDist - 24.0) / 42.0);
        final y = corridorY + (hillY - corridorY) * fadeT;
        final bandFade =
            (1.0 - ((rivDist - 5.5) / 4.0).clamp(0.0, 1.0)) * (1.0 - fadeT);
        final pebbleT =
            (1.0 - ((y - (-0.42)).abs() / 0.48).clamp(0.0, 1.0)) * bandFade;
        final subT = ((-0.50 - y) / 0.72).clamp(0.0, 1.0) * bandFade;
        var cR = 0.78 * (1 - pebbleT * 0.78) + 0.84 * (pebbleT * 0.78);
        var cG = 0.85 * (1 - pebbleT * 0.78) + 0.78 * (pebbleT * 0.78);
        var cB = 0.70 * (1 - pebbleT * 0.78) + 0.66 * (pebbleT * 0.78);
        cR = cR * (1 - subT * 0.68) + 0.34 * (subT * 0.68);
        cG = cG * (1 - subT * 0.68) + 0.42 * (subT * 0.68);
        cB = cB * (1 - subT * 0.68) + 0.44 * (subT * 0.68);
        return (
          y: y,
          color: Vector4(
            cR,
            cG,
            cB,
            math.max(0.06, math.max(pebbleT * 0.90, subT * 0.82)),
          ),
        );
      }

      return (y: hillY, color: Vector4(0.78, 0.85, 0.70, 0.06));
    }

    double evalY(double px, double pz) {
      final outD = math.max<double>(0, math.max(px.abs(), pz.abs()) - 88.0);
      return evalSample(px, pz, outD).y;
    }

    (double x, double z) sideRingPoint(int side, double h, double t) {
      final span = 2.0 * h;
      final (double sx, double sz) = switch (side) {
        0 => (-h + span * t, -h),
        1 => (h, -h + span * t),
        2 => (h - span * t, h),
        _ => (-h, h - span * t),
      };
      final outDist = h - 88.0;
      if (outDist <= 1e-6) {
        return (sx, sz);
      }
      final circBlend = _quintic(outDist / 70.0);
      final len = math.sqrt(sx * sx + sz * sz);
      final cx = sx / len * h;
      final cz = sz / len * h;
      return (sx + (cx - sx) * circBlend, sz + (cz - sz) * circBlend);
    }

    final earthMat = resolveMaterial(ShukubaSurfaceRole.packedEarth);
    final apronRoot = Node(name: 'terrain_outer_apron');
    const sectorPairs = <(String, String)>[
      ('north_west', 'north_east'),
      ('east_north', 'east_south'),
      ('south_east', 'south_west'),
      ('west_south', 'west_north'),
    ];
    const halfSeg = segPerSide ~/ 2;
    const halfCols = halfSeg + 1;

    for (var side = 0; side < 4; side++) {
      for (var half = 0; half < 2; half++) {
        final colStart = half * halfSeg;
        final sectorBuilder = GeometryBuilder();
        final sectorIndices = List<int>.filled(
          halfExtents.length * halfCols,
          0,
        );
        var k = 0;
        for (var r = 0; r < halfExtents.length; r++) {
          final h = halfExtents[r];
          final outDist = h - 88.0;
          for (var localIc = 0; localIc < halfCols; localIc++) {
            final ic = colStart + localIc;
            final t = ic / segPerSide;
            final (x, z) = sideRingPoint(side, h, t);
            final sample = evalSample(x, z, outDist);
            final yL = evalY(x - 1.5, z);
            final yR = evalY(x + 1.5, z);
            final yD = evalY(x, z - 1.5);
            final yU = evalY(x, z + 1.5);
            final n = Vector3(yL - yR, 3, yD - yU).normalized();
            sectorBuilder
              ..normal(n)
              ..color(sample.color)
              ..texCoord(Vector2((x + 88.0) / 11.0, (z + 88.0) / 11.0));
            sectorIndices[k++] = sectorBuilder.addVertex(
              Vector3(x, sample.y, z),
            );
          }
        }

        for (var r = 0; r < halfExtents.length - 1; r++) {
          final ringA = r * halfCols;
          final ringB = (r + 1) * halfCols;
          for (var localIc = 0; localIc < halfSeg; localIc++) {
            final v00 = sectorIndices[ringA + localIc];
            final v01 = sectorIndices[ringA + localIc + 1];
            final v10 = sectorIndices[ringB + localIc];
            final v11 = sectorIndices[ringB + localIc + 1];
            // Clockwise loop + outward -> (v01-v00)x(v11-v00) = +Y up normal.
            sectorBuilder
              ..addTriangle(v00, v01, v11)
              ..addTriangle(v00, v11, v10);
          }
        }

        final sectorName = half == 0
            ? sectorPairs[side].$1
            : sectorPairs[side].$2;
        apronRoot.add(
          Node(
            name: 'terrain_outer_apron_$sectorName',
            mesh: Mesh(sectorBuilder.build(), earthMat),
          )..shadowCastingMode = ShadowCastingMode.off,
        );
      }
    }

    return markSubtreeShadowStatic(apronRoot);
  }

  Node buildMinatoHarborWaterNode(ShukubaMaterialResolver resolveMaterial) {
    final builder = GeometryBuilder();

    final xCoords = <double>[
      -96,
      -64,
      -36,
      for (var x = -18.0; x <= 92.0; x += 2.0) x,
      118,
      152,
      188,
      224,
      264,
      340,
      440,
      560,
    ];
    final zCoords = <double>[
      -560,
      -440,
      -340,
      -264,
      -220,
      -176,
      -132,
      for (var z = -92.0; z <= 92.0; z += 2.0) z,
      132,
      176,
      220,
      264,
      340,
      440,
      560,
    ];

    final rows = zCoords.length;
    final cols = xCoords.length;
    for (var iz = 0; iz < rows; iz++) {
      final z = zCoords[iz];
      final v = (z + 92.0) / 184.0;
      for (var ix = 0; ix < cols; ix++) {
        final x = xCoords[ix];
        final u = (x + 18.0) / 110.0;
        builder
          ..normal(Vector3(0, 1, 0))
          ..texCoord(Vector2(u, v))
          ..addVertex(Vector3(x, 0, z));
      }
    }

    for (var iz = 0; iz < rows - 1; iz++) {
      for (var ix = 0; ix < cols - 1; ix++) {
        final v00 = iz * cols + ix;
        final v01 = v00 + 1;
        final v10 = v00 + cols;
        final v11 = v10 + 1;
        builder
          ..addTriangle(v00, v10, v01)
          ..addTriangle(v01, v10, v11);
      }
    }

    final waterMat = resolveMaterial(ShukubaSurfaceRole.harborWater);
    final node =
        Node(name: 'minato_harbor_water', mesh: Mesh(builder.build(), waterMat))
          ..position = Vector3(0, TerrainConfig.waterSurfaceElevation, 0)
          ..shadowCastingMode = ShadowCastingMode.off;
    return node;
  }

  Node buildMinatoSeawallNode(ShukubaMaterialResolver resolveMaterial) {
    final root = Node(name: 'minato_quay_seawall');
    final stoneMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final timberMat = resolveMaterial(ShukubaSurfaceRole.charredTimber);

    final stoneBuilder = GeometryBuilder();
    final copingBuilder = GeometryBuilder();
    final fenderBuilder = GeometryBuilder();

    const zStart = -10.5;
    const zEnd = 31.5;
    const segsZ = 48;
    const yBottom = -2.40;
    const yTop = 0.90;

    // Continuous concave-battered harbor seawall matching minatoCoastlineX(z),
    // tapering smoothly into coastal rock shoulders at both ends.
    final crestFront = <Vector3>[];
    final toeFront = <Vector3>[];
    final crestBack = <Vector3>[];
    for (var i = 0; i <= segsZ; i++) {
      final z = zStart + (zEnd - zStart) * (i / segsZ);
      final cx = minatoCoastlineX(z);
      final distFromEnd = math.min(i, segsZ - i);
      final tEnd = (distFromEnd / 3.0).clamp(0.0, 1.0);
      final smoothIn = tEnd * tEnd * (3.0 - 2.0 * tEnd);
      final recess = 1.0 - smoothIn;
      final topY = yTop - 0.28 * recess;
      crestFront.add(Vector3(cx - 0.06 - 1.10 * recess, topY, z));
      toeFront.add(Vector3(cx + 0.52 - 1.35 * recess, yBottom, z));
      crestBack.add(Vector3(cx - 0.92 - 0.95 * recess, topY, z));
    }

    for (var i = 0; i < segsZ; i++) {
      final cf0 = crestFront[i];
      final cf1 = crestFront[i + 1];
      final tf0 = toeFront[i];
      final tf1 = toeFront[i + 1];
      final cb0 = crestBack[i];
      final cb1 = crestBack[i + 1];

      final dz = cf1.z - cf0.z;
      final dx = cf1.x - cf0.x;
      final sideOutN = Vector3(dz, 0.22 * dz, -dx).normalized();
      // Quad winding outward (+X toward bay): tf0 -> tf1 -> cf1 -> cf0
      EdoKitBuilder.addQuadOutward(
        stoneBuilder,
        tf0,
        tf1,
        cf1,
        cf0,
        sideOutN,
        uvScale: 0.36,
        color: Vector4(0.92, 0.90, 0.87, 1),
      );
      EdoKitBuilder.addQuadOutward(
        stoneBuilder,
        cb0,
        cf0,
        cf1,
        cb1,
        Vector3(0, 1, 0),
        uvScale: 0.36,
        color: Vector4(0.95, 0.93, 0.90, 1),
      );

      if (i.isEven && i >= 2 && i <= segsZ - 4) {
        final zMid = (cf0.z + cf1.z) * 0.5;
        final cxMid = minatoCoastlineX(zMid);
        EdoKitBuilder.addBox(
          copingBuilder,
          Vector3(cxMid - 0.88, yTop + 0.025, cf0.z + 0.02),
          Vector3(
            cxMid + 0.04,
            yTop + 0.115,
            crestFront[i + 2 <= segsZ ? i + 2 : i + 1].z - 0.02,
          ),
          color: Vector4(0.96, 0.94, 0.90, 1),
        );
      }
    }

    // End caps so the seawall terminates cleanly at north & south headlands
    EdoKitBuilder.addQuadOutward(
      stoneBuilder,
      toeFront.first,
      crestFront.first,
      crestBack.first,
      Vector3(crestBack.first.x, yBottom, zStart),
      Vector3(0, 0, -1),
      uvScale: 0.36,
    );
    EdoKitBuilder.addQuadOutward(
      stoneBuilder,
      crestBack.last,
      crestFront.last,
      toeFront.last,
      Vector3(crestBack.last.x, yBottom, zEnd),
      Vector3(0, 0, 1),
      uvScale: 0.36,
    );

    // Timber fender pilings staggered cleanly between pier slots
    const pierZCenters = [-5.5, 5.5, 17.5, 26.5];
    for (var z = -9.6; z <= 30.6; z += 1.65) {
      final nearPier = pierZCenters.any((pz) => (z - pz).abs() < 2.35);
      if (nearPier) {
        continue;
      }
      final cx = minatoCoastlineX(z);
      EdoKitBuilder.addBox(
        fenderBuilder,
        Vector3(cx + 0.16, yBottom, z - 0.11),
        Vector3(cx + 0.40, 1.04, z + 0.11),
      );
    }

    root
      ..add(Node(mesh: Mesh(stoneBuilder.build(), stoneMat)))
      ..add(Node(mesh: Mesh(copingBuilder.build(), stoneMat)))
      ..add(Node(mesh: Mesh(fenderBuilder.build(), timberMat)));
    return markSubtreeShadowStatic(root);
  }

  Node buildBridgeNode(ShukubaMaterialResolver resolveMaterial) {
    final root = Node();
    final timberMat = resolveMaterial(ShukubaSurfaceRole.charredTimber);
    final stoneMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final lacquerMat = resolveMaterial(ShukubaSurfaceRole.vermilionLacquer);

    final plankBuilder = GeometryBuilder();
    const plankCount = 26;
    const x0 = TerrainConfig.bridgeMinX;
    const x1 = TerrainConfig.bridgeMaxX;
    const step = (x1 - x0) / plankCount;
    const zLeft = -1.74;
    const zRight = 1.74;
    const plankThick = 0.09;

    for (var i = 0; i < plankCount; i++) {
      final pxA = x0 + i * step + 0.022;
      final pxB = x0 + (i + 1) * step - 0.022;
      final pxMid = (pxA + pxB) * 0.5;
      final jitter = 0.008 * math.sin(i * 2.3 + 0.7);
      final yTop = TerrainConfig.bridgeDeckHeightAt(pxMid) + jitter;
      final yBot = yTop - plankThick;
      final tone = 0.90 + 0.22 * (0.5 + 0.5 * math.sin(i * 3.7 + 1.1));
      EdoKitBuilder.addBox(
        plankBuilder,
        Vector3(pxA, yBot, zLeft),
        Vector3(pxB, yTop, zRight),
        color: Vector4(tone * 1.06, tone, tone * 0.92, 1),
      );
    }
    root.add(Node(mesh: Mesh(plankBuilder.build(), timberMat)));

    final structureBuilder = GeometryBuilder();
    const stringerSegs = 16;
    const sStep = (x1 - x0) / stringerSegs;
    for (final sZ in const [-1.34, 0.0, 1.34]) {
      for (var i = 0; i < stringerSegs; i++) {
        final sxA = x0 + i * sStep;
        final sxB = sxA + sStep - 0.015;
        final yA = TerrainConfig.bridgeDeckHeightAt(sxA) - 0.11;
        final yB = TerrainConfig.bridgeDeckHeightAt(sxB) - 0.11;
        final pA = Vec3(sxA, yA - 0.08, sZ);
        final pB = Vec3(sxB, yB - 0.08, sZ);
        EdoKitBuilder.addCordSegment(structureBuilder, pA, pB, halfThick: 0.07);
      }
    }

    const postXList = [-5.0, -3.35, -1.68, 0.0, 1.68, 3.35, 5.0];
    final finialBuilder = GeometryBuilder();
    for (final px in postXList) {
      final yDeck = TerrainConfig.bridgeDeckHeightAt(px);
      for (final side in const [-1.85, 1.85]) {
        EdoKitBuilder.addBox(
          structureBuilder,
          Vector3(px - 0.065, yDeck - 0.22, side - 0.065),
          Vector3(px + 0.065, yDeck + 0.88, side + 0.065),
        );
        EdoKitBuilder.addBox(
          finialBuilder,
          Vector3(px - 0.08, yDeck + 0.90, side - 0.08),
          Vector3(px + 0.08, yDeck + 0.95, side + 0.08),
        );
        EdoKitBuilder.addBox(
          finialBuilder,
          Vector3(px - 0.05, yDeck + 0.96, side - 0.05),
          Vector3(px + 0.05, yDeck + 1.07, side + 0.05),
        );
      }
    }

    for (var i = 0; i < postXList.length - 1; i++) {
      final pxA = postXList[i] + 0.08;
      final pxB = postXList[i + 1] - 0.08;
      final yA = TerrainConfig.bridgeDeckHeightAt(pxA);
      final yB = TerrainConfig.bridgeDeckHeightAt(pxB);
      for (final side in const [-1.85, 1.85]) {
        EdoKitBuilder.addCordSegment(
          structureBuilder,
          Vec3(pxA, yA + 0.74, side),
          Vec3(pxB, yB + 0.74, side),
          halfThick: 0.036,
        );
        EdoKitBuilder.addCordSegment(
          structureBuilder,
          Vec3(pxA, yA + 0.38, side),
          Vec3(pxB, yB + 0.38, side),
          halfThick: 0.030,
        );
      }
    }

    final footingBuilder = GeometryBuilder();
    for (final pierX in const [-2.25, 2.25]) {
      final yUnderside = TerrainConfig.bridgeDeckHeightAt(pierX) - 0.20;
      EdoKitBuilder.addBox(
        structureBuilder,
        Vector3(pierX - 0.11, yUnderside - 0.16, -1.52),
        Vector3(pierX + 0.11, yUnderside, 1.52),
      );
      for (final pZ in const [-1.25, 0.0, 1.25]) {
        EdoKitBuilder.addRockBoulder(
          footingBuilder,
          Vector3(pierX, -1.10, pZ),
          Vector3(0.36, 0.68, 0.42),
          yaw: pierX * 0.4 + pZ * 0.3,
          seed: pierX + pZ,
        );
        EdoKitBuilder.addBox(
          structureBuilder,
          Vector3(pierX - 0.095, -0.38, pZ - 0.095),
          Vector3(pierX + 0.095, yUnderside - 0.18, pZ + 0.095),
        );
      }
    }

    for (final abutmentX in const [-5.28, 5.28]) {
      final yEnd = TerrainConfig.bridgeDeckHeightAt(abutmentX);
      EdoKitBuilder.addBox(
        footingBuilder,
        Vector3(abutmentX - 0.26, yEnd - 1.35, -1.96),
        Vector3(abutmentX + 0.26, yEnd - 0.12, 1.96),
      );
      final sillX0 = abutmentX < 0 ? -5.64 : 5.21;
      final sillX1 = abutmentX < 0 ? -5.21 : 5.64;
      EdoKitBuilder.addBox(
        footingBuilder,
        Vector3(sillX0, yEnd - 0.10, -1.66),
        Vector3(sillX1, yEnd + 0.015, 1.66),
        color: Vector4(0.93, 0.92, 0.89, 1),
      );
    }

    root
      ..add(Node(mesh: Mesh(footingBuilder.build(), stoneMat)))
      ..add(Node(mesh: Mesh(structureBuilder.build(), timberMat)))
      ..add(Node(mesh: Mesh(finialBuilder.build(), lacquerMat)));
    return markSubtreeShadowStatic(root);
  }

  static bool _isClearOfRoadCorridors(
    double x,
    double z,
    double rockRadius,
    List<RoadSpline> roads,
  ) {
    for (var i = 0; i < roads.length; i++) {
      final road = roads[i];
      final minDist = road.widthMeters * 0.5 + rockRadius + 0.60;
      if (road.nearestSample(Vec3(x, 0, z)).horizontalDistance < minDist) {
        return false;
      }
    }
    return true;
  }

  List<({Vec3 center, double radius})> computeGorgeRockFootprints({
    Iterable<RoadSpline> roads = const [],
  }) {
    final roadList = roads.toList();
    final placements = <({Vec3 center, double radius})>[];

    void recordRock(double x, double y, double z, double rx, double rz) {
      final r = math.max(rx, rz);
      if (_isClearOfRoadCorridors(x, z, r, roadList)) {
        placements.add((center: Vec3(x, y, z), radius: r));
      }
    }

    for (final s in _gorgeShoalSpecs) {
      final z = s.$1;
      final x = TerrainConfig.riverCenterX(z) + s.$2;
      recordRock(x, -0.68, z, s.$3, s.$5);
      final sideShift = s.$2 < 0 ? 0.96 : -0.96;
      recordRock(
        x + sideShift * 0.55,
        -0.78,
        z + 1.05,
        s.$3 * 0.56,
        s.$5 * 0.58,
      );
    }

    for (final c in _gorgeStrataSpecs) {
      final z = c.$1;
      final x = TerrainConfig.riverCenterX(z) + c.$2;
      recordRock(x, sampleRawTerrain(x, z) - 0.24, z, c.$3, c.$5);
    }

    for (final b in _gorgeBankSpecs) {
      final z = b.$1;
      final x = TerrainConfig.riverCenterX(z) + b.$2;
      recordRock(x, sampleRawTerrain(x, z) + 0.12, z, b.$3, b.$5);
    }

    for (final m in _gorgeMeadowOutcrops) {
      final mx = m.$1;
      final mz = m.$2;
      final my = sampleRawTerrain(mx, mz);
      recordRock(mx, my - 0.14, mz, m.$3, m.$5);
      recordRock(mx + 1.05, my + 0.06, mz + 0.68, m.$3 * 0.48, m.$5 * 0.46);
    }

    return placements;
  }

  static const _gorgeShoalSpecs = [
    (-24.5, -1.45, 0.88, 0.56, 0.72, 0.4),
    (-16.2, 1.55, 0.96, 0.58, 0.80, 1.3),
    (-9.4, -1.35, 0.78, 0.50, 0.68, 2.2),
    (8.2, 1.40, 0.86, 0.54, 0.74, 0.9),
    (15.6, -1.55, 1.04, 0.60, 0.84, 1.8),
    (23.8, 1.30, 0.82, 0.52, 0.70, 2.7),
  ];

  static const _gorgeStrataSpecs = [
    (-4.6, 3.05, 1.25, 0.92, 1.35, -0.25),
    (-7.2, 3.35, 1.45, 1.15, 1.55, 0.35),
    (4.8, 3.10, 1.32, 1.04, 1.42, -0.45),
    (7.6, 3.42, 1.52, 1.18, 1.60, 0.22),
    (-4.2, -3.15, 1.18, 0.78, 1.22, 0.55),
    (4.4, -3.10, 1.22, 0.82, 1.28, -0.38),
    (-18.6, 3.30, 1.58, 1.16, 1.48, 0.42),
    (-21.2, 3.65, 1.36, 0.94, 1.32, -0.28),
    (16.8, 3.38, 1.62, 1.22, 1.54, -0.52),
    (19.6, 3.72, 1.38, 0.96, 1.34, 0.18),
    (-15.4, -3.35, 1.42, 0.92, 1.38, 0.64),
    (14.8, -3.30, 1.46, 0.96, 1.40, -0.62),
  ];

  static const _gorgeBankSpecs = [
    (-24.0, -3.45, 1.18, 0.66, 0.98, 0.5, true),
    (-11.8, -3.28, 0.96, 0.54, 0.84, 1.7, false),
    (10.8, -3.32, 1.02, 0.58, 0.88, 2.1, true),
    (23.2, -3.50, 1.22, 0.68, 1.02, 1.2, true),
    (-12.6, 3.32, 0.98, 0.56, 0.86, 2.6, false),
    (11.6, 3.36, 1.06, 0.60, 0.90, 0.3, true),
    (24.4, 3.48, 1.20, 0.68, 1.00, 1.9, false),
  ];

  static const _gorgeMeadowOutcrops = [
    (-24.2, -21.0, 1.48, 0.96, 1.28, 0.6),
    (-25.4, 20.5, 1.42, 0.88, 1.22, 1.9),
    (23.8, -21.5, 1.46, 0.94, 1.26, 1.1),
    (24.8, 22.0, 1.54, 1.02, 1.34, 2.4),
  ];

  Node buildGorgeDressingNode(
    ShukubaMaterialResolver resolveMaterial, {
    Iterable<RoadSpline> roads = const [],
  }) {
    final root = Node();
    final roadList = roads.toList();
    final shrubBuilder = GeometryBuilder();

    for (final b in _gorgeBankSpecs) {
      if (!b.$7) {
        continue;
      }
      final z = b.$1;
      final x = TerrainConfig.riverCenterX(z) + b.$2;
      final sx = x + (b.$2 < 0 ? -0.95 : 0.95);
      final sz = z + 0.72;
      if (_isClearOfRoadCorridors(sx, sz, 0.84, roadList)) {
        final sy = sampleRawTerrain(sx, sz);
        EdoKitBuilder.addShrubRosette(
          shrubBuilder,
          Vector3(sx, sy + 0.06, sz),
          Vector3(0.84, 0.36, 0.78),
          color: Vector4(0.80, 0.94, 0.70, 1),
          phase: b.$6,
        );
      }
    }

    for (final m in _gorgeMeadowOutcrops) {
      final mx = m.$1;
      final mz = m.$2;
      final my = sampleRawTerrain(mx, mz);
      final sx = mx - 0.92;
      final sz = mz + 0.58;
      if (_isClearOfRoadCorridors(sx, sz, 0.88, roadList)) {
        EdoKitBuilder.addShrubRosette(
          shrubBuilder,
          Vector3(sx, my + 0.06, sz),
          Vector3(0.88, 0.38, 0.82),
          color: Vector4(0.82, 0.96, 0.72, 1),
          phase: m.$6,
        );
      }
    }

    const extraBankRosettes = <(double z, double dx, double phase)>[
      (-41.0, -5.0, 0.4),
      (-31.5, 5.1, 1.3),
      (-22.5, -4.7, 2.2),
      (-17.5, -4.5, 3.0),
      (17.5, -4.7, 0.9),
      (31.0, -4.9, 1.9),
      (35.5, 5.2, 2.7),
      (41.5, 4.9, 0.2),
    ];
    for (final r in extraBankRosettes) {
      if (r.$1.abs() < 4.0) {
        continue;
      }
      final sx = TerrainConfig.riverCenterX(r.$1) + r.$2;
      final sz = r.$1;
      if (_isClearOfRoadCorridors(sx, sz, 0.92, roadList)) {
        final sy = sampleRawTerrain(sx, sz);
        if (sy > -0.10) {
          EdoKitBuilder.addShrubRosette(
            shrubBuilder,
            Vector3(sx, sy + 0.06, sz),
            Vector3(0.92, 0.40, 0.84),
            color: Vector4(0.76, 0.92, 0.64, 1),
            phase: r.$3,
          );
        }
      }
    }

    if (shrubBuilder.vertexCount > 0) {
      root.add(
        Node(
          mesh: Mesh(
            shrubBuilder.build(),
            resolveMaterial(ShukubaSurfaceRole.bambooCanopy),
          ),
        ),
      );
    }
    return markSubtreeShadowStatic(root);
  }

  static void _addOrientedStoneBlock(
    GeometryBuilder builder, {
    required Vec3 center,
    required Vec3 along,
    required Vec3 normal,
    required double halfLength,
    required double halfWidth,
    required double bottomY,
    required double topY,
    Vector4? color,
  }) {
    final p00 = center - along * halfLength - normal * halfWidth;
    final p10 = center + along * halfLength - normal * halfWidth;
    final p11 = center + along * halfLength + normal * halfWidth;
    final p01 = center - along * halfLength + normal * halfWidth;

    final b00 = Vector3(p00.x, bottomY, p00.z);
    final b10 = Vector3(p10.x, bottomY, p10.z);
    final b11 = Vector3(p11.x, bottomY, p11.z);
    final b01 = Vector3(p01.x, bottomY, p01.z);

    final t00 = Vector3(p00.x, topY, p00.z);
    final t10 = Vector3(p10.x, topY, p10.z);
    final t11 = Vector3(p11.x, topY, p11.z);
    final t01 = Vector3(p01.x, topY, p01.z);

    final nLeft = Vector3(-normal.x, 0.08, -normal.z);
    final nRight = Vector3(normal.x, 0.08, normal.z);
    final nBack = Vector3(-along.x, 0.08, -along.z);
    final nFront = Vector3(along.x, 0.08, along.z);
    final nTop = Vector3(0, 1, 0);

    EdoKitBuilder.addQuadOutward(
      builder,
      b00,
      b10,
      t10,
      t00,
      nLeft,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b11,
      b01,
      t01,
      t11,
      nRight,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b01,
      b00,
      t00,
      t01,
      nBack,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b10,
      b11,
      t11,
      t10,
      nFront,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      t00,
      t10,
      t11,
      t01,
      nTop,
      color: color,
    );
  }

  static void _addCrownedCurbStoneBlock(
    GeometryBuilder builder, {
    required GroundHeightSampler sampleGroundY,
    required Vec3 center,
    required Vec3 along,
    required Vec3 normal,
    required double halfLength,
    required double halfWidth,
    required double bottomY,
    required double topProud,
    required double crownRise,
    Vector4? color,
  }) {
    final p00 = center - along * halfLength - normal * halfWidth;
    final p10 = center + along * halfLength - normal * halfWidth;
    final p11 = center + along * halfLength + normal * halfWidth;
    final p01 = center - along * halfLength + normal * halfWidth;
    final rBack = center - along * halfLength;
    final rFront = center + along * halfLength;

    final b00 = Vector3(p00.x, bottomY, p00.z);
    final b10 = Vector3(p10.x, bottomY, p10.z);
    final b11 = Vector3(p11.x, bottomY, p11.z);
    final b01 = Vector3(p01.x, bottomY, p01.z);

    final t00 = Vector3(p00.x, sampleGroundY(p00.x, p00.z) + topProud, p00.z);
    final t10 = Vector3(p10.x, sampleGroundY(p10.x, p10.z) + topProud, p10.z);
    final t11 = Vector3(p11.x, sampleGroundY(p11.x, p11.z) + topProud, p11.z);
    final t01 = Vector3(p01.x, sampleGroundY(p01.x, p01.z) + topProud, p01.z);
    final c0 = Vector3(
      rBack.x,
      sampleGroundY(rBack.x, rBack.z) + topProud + crownRise,
      rBack.z,
    );
    final c1 = Vector3(
      rFront.x,
      sampleGroundY(rFront.x, rFront.z) + topProud + crownRise,
      rFront.z,
    );

    final nLeft = Vector3(-normal.x, 0.08, -normal.z);
    final nRight = Vector3(normal.x, 0.08, normal.z);
    final nBack = Vector3(-along.x, 0.08, -along.z);
    final nFront = Vector3(along.x, 0.08, along.z);
    final nCrownLeft = Vector3(-normal.x * 0.20, 0.98, -normal.z * 0.20);
    final nCrownRight = Vector3(normal.x * 0.20, 0.98, normal.z * 0.20);

    EdoKitBuilder.addQuadOutward(
      builder,
      b00,
      b10,
      t10,
      t00,
      nLeft,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b11,
      b01,
      t01,
      t11,
      nRight,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b01,
      b00,
      t00,
      t01,
      nBack,
      color: color,
    );
    EdoKitBuilder.addTriangleOutward(
      builder,
      t01,
      t00,
      c0,
      nBack,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      b10,
      b11,
      t11,
      t10,
      nFront,
      color: color,
    );
    EdoKitBuilder.addTriangleOutward(
      builder,
      t10,
      t11,
      c1,
      nFront,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      t00,
      t10,
      c1,
      c0,
      nCrownLeft,
      color: color,
    );
    EdoKitBuilder.addQuadOutward(
      builder,
      c0,
      c1,
      t11,
      t01,
      nCrownRight,
      color: color,
    );
  }

  static void _addSteppingStoneSlab(
    GeometryBuilder builder, {
    required GroundHeightSampler sampleGroundY,
    required double cx,
    required double cz,
    required double baseLift,
    required double topLift,
    required double radiusX,
    required double radiusZ,
    required double yaw,
    required double seed,
  }) {
    const sides = 8;
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    final tone = 0.94 + 0.22 * ((math.sin(seed * 9.7) * 413.1).abs() % 1.0);
    final slabColor = Vector4(tone * 1.08, tone * 0.98, tone * 0.84, 0.50);

    Vector2 ringPt(int i, double scale) {
      final a = (i / sides) * math.pi * 2;
      final wob = 0.88 + 0.20 * math.sin(a * 3 + seed * 4.3);
      final lx = math.cos(a) * radiusX * wob * scale;
      final lz = math.sin(a) * radiusZ * wob * scale;
      return Vector2(cx + lx * cy - lz * sy, cz + lx * sy + lz * cy);
    }

    final topCenter = Vector3(cx, sampleGroundY(cx, cz) + topLift + 0.008, cz);
    for (var i = 0; i < sides; i++) {
      final next = (i + 1) % sides;
      final bA2 = ringPt(i, 0.99);
      final bB2 = ringPt(next, 0.99);
      final tA2 = ringPt(i, 0.96);
      final tB2 = ringPt(next, 0.96);

      final bA = Vector3(bA2.x, sampleGroundY(bA2.x, bA2.y) + baseLift, bA2.y);
      final bB = Vector3(bB2.x, sampleGroundY(bB2.x, bB2.y) + baseLift, bB2.y);
      final tA = Vector3(tA2.x, sampleGroundY(tA2.x, tA2.y) + topLift, tA2.y);
      final tB = Vector3(tB2.x, sampleGroundY(tB2.x, tB2.y) + topLift, tB2.y);
      final outN = Vector3(
        (tA.x + tB.x) * 0.5 - cx,
        0.25,
        (tA.z + tB.z) * 0.5 - cz,
      );
      EdoKitBuilder.addQuadOutward(
        builder,
        bA,
        bB,
        tB,
        tA,
        outN,
        color: slabColor,
      );
      EdoKitBuilder.addTriangleOutward(
        builder,
        topCenter,
        tA,
        tB,
        Vector3(0, 1, 0),
        color: slabColor,
      );
    }
  }

  RoadRibbonData computeRoadRibbonData(
    RoadSpline road,
    GroundHeightSampler sampleGroundY, {
    Iterable<RoadSpline> allRoads = const [],
    Iterable<TerraceCourse> terraces = const [],
  }) => _computeRoadBuildPlan(
    road,
    sampleGroundY,
    allRoads: allRoads,
    terraces: terraces,
  ).ribbon;

  static double _smoothStep01(double x) {
    final c = x < 0 ? 0.0 : (x > 1 ? 1.0 : x);
    return c * c * (3.0 - 2.0 * c);
  }

  _RoadBuildPlan _computeRoadBuildPlan(
    RoadSpline road,
    GroundHeightSampler sampleGroundY, {
    Iterable<RoadSpline> allRoads = const [],
    Iterable<TerraceCourse> terraces = const [],
  }) {
    final halfWidth = road.widthMeters * 0.5;
    final isGarden = road.style == RoadStyle.gardenPath;
    final rawSamples = road.smoothCenterline(stepMeters: 0.24);

    final allRoadList = allRoads.toList();
    final selfIndex = allRoadList.indexWhere((r) => r.id == road.id);
    final earlierRoads = selfIndex > 0
        ? allRoadList.sublist(0, selfIndex)
        : const <RoadSpline>[];
    final otherRoads = [
      for (final r in allRoadList)
        if (r.id != road.id) r,
    ];

    final terraceList = terraces.toList();
    final stairCrossings = <_RoadTerraceCrossing>[];
    if (terraceList.isNotEmpty) {
      final probeRoads = allRoadList.isEmpty ? [road] : allRoadList;
      for (final t in terraceList) {
        for (final c in _findCrossingsForTerrace(t, probeRoads, terraceList)) {
          if (!c.isBridgeApproach) {
            stairCrossings.add(c);
          }
        }
      }
    }

    (Vec3, Vec3, Vec3, Vec3) roadEndHalfPlanes(RoadSpline r) {
      final pts = r.smoothCenterline();
      final startTang = (pts[1] - pts.first).normalizedHorizontal();
      final endTang = (pts.last - pts[pts.length - 2]).normalizedHorizontal();
      return (pts.first, startTang, pts.last, endTang);
    }

    final otherBounds = [for (final or in otherRoads) roadEndHalfPlanes(or)];

    if (rawSamples.length < 2) {
      return _RoadBuildPlan(
        ribbon: RoadRibbonData(
          positions: Float32List(0),
          normals: Float32List(0),
          colors: Float32List(0),
          texCoords: Float32List(0),
          texCoords1: Float32List(0),
          indices: const [],
          rowCount: 0,
          colCount: 5,
          freeStart: true,
          freeEnd: true,
          startCrossBlendsToKaido: false,
          endCrossBlendsToKaido: false,
        ),
        samples: const [],
        tangents2D: const [],
        normals2D: const [],
        arcLengths: const [],
        startParent: null,
        endParent: null,
        stairCrossings: stairCrossings,
        otherRoads: otherRoads,
        otherBounds: otherBounds,
        terraceList: terraceList,
      );
    }

    bool withinSpanMargin(
      double x,
      double z,
      (Vec3, Vec3, Vec3, Vec3) bounds,
      double margin,
    ) {
      final (startPt, startTang, endPt, endTang) = bounds;
      final dStart =
          (x - startPt.x) * startTang.x + (z - startPt.z) * startTang.z;
      if (dStart < -margin) {
        return false;
      }
      final dEnd = (x - endPt.x) * endTang.x + (z - endPt.z) * endTang.z;
      if (dEnd > margin) {
        return false;
      }
      return true;
    }

    bool isNearStairThreshold(double x, double z) {
      for (var i = 0; i < stairCrossings.length; i++) {
        final c = stairCrossings[i];
        final rx = x - c.point.x;
        final rz = z - c.point.z;
        final uAlong = (rx * c.along.x + rz * c.along.z).abs();
        final inward = rx * c.platNormal.x + rz * c.platNormal.z;
        if (uAlong <= c.halfWallGap + 0.38 &&
            inward >= -2.42 &&
            inward <= 1.72) {
          return true;
        }
      }
      return false;
    }

    bool isInsideStairFlight(double x, double z) {
      for (var i = 0; i < stairCrossings.length; i++) {
        final c = stairCrossings[i];
        final rx = x - c.point.x;
        final rz = z - c.point.z;
        final uAlong = (rx * c.along.x + rz * c.along.z).abs();
        final inward = rx * c.platNormal.x + rz * c.platNormal.z;
        if (uAlong <= c.halfWallGap + 0.14 &&
            inward >= -1.78 &&
            inward <= 1.04) {
          return true;
        }
      }
      return false;
    }

    RoadSpline? findParentAtEndpoint(Vec3 endPt) {
      RoadSpline? best;
      var bestDist = double.infinity;
      for (var o = 0; o < otherRoads.length; o++) {
        final other = otherRoads[o];
        final bounds = otherBounds[o];
        if (!withinSpanMargin(endPt.x, endPt.z, bounds, 0.90)) {
          continue;
        }
        final ns = other.nearestSample(endPt);
        final otherHalfW = other.widthMeters * 0.5;
        if (ns.horizontalDistance > otherHalfW + 1.25) {
          continue;
        }
        if (!isGarden && other.style == RoadStyle.gardenPath) {
          continue;
        }
        if (isGarden == (other.style == RoadStyle.gardenPath)) {
          final (oStart, oStartTang, oEnd, oEndTang) = bounds;
          final dStart =
              (ns.point.x - oStart.x) * oStartTang.x +
              (ns.point.z - oStart.z) * oStartTang.z;
          final dEnd =
              (ns.point.x - oEnd.x) * oEndTang.x +
              (ns.point.z - oEnd.z) * oEndTang.z;
          final isInteriorOnOther =
              dStart > otherHalfW + 0.30 && dEnd < -(otherHalfW + 0.30);
          if (!isInteriorOnOther) {
            final otherIndex = allRoadList.indexWhere((r) => r.id == other.id);
            if (selfIndex <= 0 || otherIndex < 0 || otherIndex > selfIndex) {
              continue;
            }
          }
        }
        if (ns.horizontalDistance < bestDist) {
          bestDist = ns.horizontalDistance;
          best = other;
        }
      }
      return best;
    }

    final startParent = findParentAtEndpoint(rawSamples.first);
    final endParent = findParentAtEndpoint(rawSamples.last);

    final samples = List<Vec3>.of(rawSamples);

    if (startParent != null) {
      final targetEdgeDist = startParent.widthMeters * 0.5 + 0.028;
      while (samples.length > 2 &&
          startParent.nearestSample(samples[1]).horizontalDistance <
              targetEdgeDist) {
        samples.removeAt(0);
      }
      final first = samples.first;
      final ns = startParent.nearestSample(first);
      if (ns.horizontalDistance < targetEdgeDist) {
        var dir = (first - ns.point).normalizedHorizontal();
        if (dir.horizontalLength < 1e-4) {
          dir = (samples[1] - ns.point).normalizedHorizontal();
        }
        final sx = ns.point.x + dir.x * targetEdgeDist;
        final sz = ns.point.z + dir.z * targetEdgeDist;
        samples[0] = Vec3(sx, sampleGroundY(sx, sz), sz);
      } else if (ns.horizontalDistance > targetEdgeDist + 0.03) {
        final toParent = (ns.point - first).normalizedHorizontal();
        final reach = ns.horizontalDistance - targetEdgeDist;
        final steps = math.max(1, (reach / 0.24).ceil());
        final prepended = <Vec3>[];
        for (var k = steps; k >= 1; k--) {
          final d = reach * (k / steps);
          final px = first.x + toParent.x * d;
          final pz = first.z + toParent.z * d;
          prepended.add(Vec3(px, sampleGroundY(px, pz), pz));
        }
        samples.insertAll(0, prepended);
      }
    }

    if (endParent != null) {
      final targetEdgeDist = endParent.widthMeters * 0.5 + 0.028;
      while (samples.length > 2 &&
          endParent
                  .nearestSample(samples[samples.length - 2])
                  .horizontalDistance <
              targetEdgeDist) {
        samples.removeLast();
      }
      final last = samples.last;
      final ns = endParent.nearestSample(last);
      if (ns.horizontalDistance < targetEdgeDist) {
        var dir = (last - ns.point).normalizedHorizontal();
        if (dir.horizontalLength < 1e-4) {
          dir = (samples[samples.length - 2] - ns.point).normalizedHorizontal();
        }
        final ex = ns.point.x + dir.x * targetEdgeDist;
        final ez = ns.point.z + dir.z * targetEdgeDist;
        samples[samples.length - 1] = Vec3(ex, sampleGroundY(ex, ez), ez);
      } else if (ns.horizontalDistance > targetEdgeDist + 0.03) {
        final toParent = (ns.point - last).normalizedHorizontal();
        final reach = ns.horizontalDistance - targetEdgeDist;
        final steps = math.max(1, (reach / 0.24).ceil());
        for (var k = 1; k <= steps; k++) {
          final d = reach * (k / steps);
          final px = last.x + toParent.x * d;
          final pz = last.z + toParent.z * d;
          samples.add(Vec3(px, sampleGroundY(px, pz), pz));
        }
      }
    }

    final normals2D = <Vec3>[];
    final tangents2D = <Vec3>[];
    final arcLengths = <double>[0];
    for (var i = 0; i < samples.length; i++) {
      if (i > 0) {
        arcLengths.add(
          arcLengths.last + samples[i].horizontalDistanceTo(samples[i - 1]),
        );
      }
      final current = samples[i];
      final Vec3 tangent;
      if (i == 0) {
        tangent = (samples[1] - current).normalizedHorizontal();
      } else if (i == samples.length - 1) {
        tangent = (current - samples[i - 1]).normalizedHorizontal();
      } else {
        tangent = (samples[i + 1] - samples[i - 1]).normalizedHorizontal();
      }
      tangents2D.add(tangent);
      normals2D.add(Vec3(-tangent.z, 0, tangent.x));
    }

    bool isAnchoredEnd(Vec3 pt, RoadSpline? parentRoad) {
      if (parentRoad != null) {
        return true;
      }
      if (TerrainConfig.isInsideBridgeFootprint(pt.x, pt.z) ||
          (road.isBridgeApproach && pt.x.abs() <= 5.8 && pt.z.abs() <= 2.2)) {
        return true;
      }
      if (pt.x.abs() >= 84.0 ||
          pt.z.abs() >= 84.0 ||
          ((pt.x.abs() - 66.0).abs() < 4.5 && pt.z.abs() < 4.0)) {
        return true;
      }
      if (isNearStairThreshold(pt.x, pt.z)) {
        return true;
      }
      return false;
    }

    final freeStart = !isAnchoredEnd(samples.first, startParent);
    final freeEnd = !isAnchoredEnd(samples.last, endParent);
    final startCrossBlendsToKaido =
        isGarden &&
        startParent != null &&
        startParent.style == RoadStyle.kaidoRoad;
    final endCrossBlendsToKaido =
        isGarden && endParent != null && endParent.style == RoadStyle.kaidoRoad;

    const colCount = 5;
    const crossFracs = [-1.0, -0.58, 0.0, 0.58, 1.0];
    const crossU = [0.0, 0.21, 0.50, 0.79, 1.0];
    final camberLifts = isGarden
        ? const [0.046, 0.062, 0.070, 0.062, 0.046]
        : const [0.048, 0.068, 0.080, 0.068, 0.048];
    final styleAlpha = isGarden ? 0.35 : 1.0;

    final totalLen = arcLengths.last;
    final featherSpan = math.min(totalLen * 0.48, 2);
    final junctionBlendSpan = math.min(1.6, totalLen * 0.48);

    final rowCount = samples.length;
    final vertCount = rowCount * colCount;
    final positions = Float32List(vertCount * 3);
    final normals = Float32List(vertCount * 3);
    final colors = Float32List(vertCount * 4);
    final texCoords = Float32List(vertCount * 2);
    final texCoords1 = Float32List(vertCount * 2);

    (double, double, bool) clampAgainstParent(
      double px,
      double pz,
      RoadSpline parent,
      Vec3 interiorRef, {
      required bool snapExactToEdge,
    }) {
      final pHalf = parent.widthMeters * 0.5;
      final minAllowed = pHalf + 0.024;
      final ns = parent.nearestSample(Vec3(px, 0, pz));
      if (!snapExactToEdge && ns.horizontalDistance >= minAllowed) {
        return (px, pz, false);
      }
      var rx = px - ns.point.x;
      var rz = pz - ns.point.z;
      final refX = interiorRef.x - ns.point.x;
      final refZ = interiorRef.z - ns.point.z;
      if (rx * refX + rz * refZ < 0) {
        rx = -rx;
        rz = -rz;
      }
      var rLen = math.sqrt(rx * rx + rz * rz);
      if (rLen < 1e-4) {
        rx = refX;
        rz = refZ;
        rLen = math.sqrt(rx * rx + rz * rz);
      }
      if (rLen < 1e-4) {
        return (px, pz, false);
      }
      return (
        ns.point.x + (rx / rLen) * minAllowed,
        ns.point.z + (rz / rLen) * minAllowed,
        true,
      );
    }

    final startInteriorRef = samples[math.min(3, samples.length - 1)];
    final endInteriorRef = samples[math.max(0, samples.length - 4)];

    Vec3? alignedMouthNormal(RoadSpline? parent, Vec3 endPt, Vec3 baseN) {
      if (parent == null) {
        return null;
      }
      final ns = parent.nearestSample(endPt);
      var pt = Vec3(ns.tangent.x, 0, ns.tangent.z);
      if (pt.horizontalLength <= 1e-4) {
        return null;
      }
      pt = pt.normalizedHorizontal();
      if (pt.x * baseN.x + pt.z * baseN.z < 0) {
        pt = pt * -1.0;
      }
      return pt;
    }

    final startMouthNormal = alignedMouthNormal(
      startParent,
      samples.first,
      normals2D.first,
    );
    final endMouthNormal = alignedMouthNormal(
      endParent,
      samples.last,
      normals2D.last,
    );

    for (var i = 0; i < rowCount; i++) {
      final current = samples[i];
      var normal = normals2D[i];
      final s = arcLengths[i];
      if (startMouthNormal != null && s < 0.96) {
        final w = _smoothStep01(1.0 - s / 0.96);
        normal = (normal * (1.0 - w) + startMouthNormal * w)
            .normalizedHorizontal();
      }
      if (endMouthNormal != null && (totalLen - s) < 0.96) {
        final w = _smoothStep01(1.0 - (totalLen - s) / 0.96);
        normal = (normal * (1.0 - w) + endMouthNormal * w)
            .normalizedHorizontal();
      }

      var freeSmoothT = 1.0;
      if (freeStart && featherSpan > 1e-4 && s < featherSpan) {
        freeSmoothT = math.min(freeSmoothT, _smoothStep01(s / featherSpan));
      }
      if (freeEnd && featherSpan > 1e-4 && (totalLen - s) < featherSpan) {
        freeSmoothT = math.min(
          freeSmoothT,
          _smoothStep01((totalLen - s) / featherSpan),
        );
      }
      final tipFeather = 1.0 - freeSmoothT;

      var junctionBlend = 0.0;
      var bellFlare = 0.0;
      if (startParent != null &&
          junctionBlendSpan > 1e-4 &&
          s < junctionBlendSpan) {
        final jt = _smoothStep01(1.0 - s / junctionBlendSpan);
        bellFlare = math.max(bellFlare, isGarden ? 0.28 * jt : 0.10 * jt);
        if (startCrossBlendsToKaido) {
          junctionBlend = math.max(junctionBlend, 0.88 * jt);
        }
      }
      if (endParent != null &&
          junctionBlendSpan > 1e-4 &&
          (totalLen - s) < junctionBlendSpan) {
        final jt = _smoothStep01(1.0 - (totalLen - s) / junctionBlendSpan);
        bellFlare = math.max(bellFlare, isGarden ? 0.28 * jt : 0.10 * jt);
        if (endCrossBlendsToKaido) {
          junctionBlend = math.max(junctionBlend, 0.88 * jt);
        }
      }

      final effectiveHalfW =
          halfWidth * (0.38 + 0.62 * freeSmoothT) * (1.0 + bellFlare);
      final camberScale = 0.74 + 0.26 * freeSmoothT;
      final vCoord = s * 0.45;

      for (var col = 0; col < colCount; col++) {
        final frac = crossFracs[col];
        var px = current.x + normal.x * (effectiveHalfW * frac);
        var pz = current.z + normal.z * (effectiveHalfW * frac);
        var snappedToParent = false;

        if (startParent != null &&
            s < 2.4 &&
            !TerrainConfig.isInsideBridgeFootprint(current.x, current.z)) {
          final clamped = clampAgainstParent(
            px,
            pz,
            startParent,
            startInteriorRef,
            snapExactToEdge: i == 0,
          );
          px = clamped.$1;
          pz = clamped.$2;
          snappedToParent = snappedToParent || clamped.$3;
        }
        if (endParent != null &&
            (totalLen - s) < 2.4 &&
            !TerrainConfig.isInsideBridgeFootprint(current.x, current.z)) {
          final clamped = clampAgainstParent(
            px,
            pz,
            endParent,
            endInteriorRef,
            snapExactToEdge: i == rowCount - 1,
          );
          px = clamped.$1;
          pz = clamped.$2;
          snappedToParent = snappedToParent || clamped.$3;
        }

        final lift = snappedToParent ? 0.048 : camberLifts[col] * camberScale;
        final py = sampleGroundY(px, pz) + lift;
        final tilt = -frac * 0.08;
        final nVec = Vector3(normal.x * tilt, 1, normal.z * tilt).normalized();
        final edgeTone = (col == 0 || col == 4) ? 0.92 : 1.0;
        final shoulderFeather = (col == 0 || col == 4) ? 0.55 : 0.0;
        final uv1X = (1.0 - (1.0 - tipFeather) * (1.0 - shoulderFeather)).clamp(
          0.0,
          1.0,
        );

        final vIdx = i * colCount + col;
        positions[vIdx * 3] = px;
        positions[vIdx * 3 + 1] = py;
        positions[vIdx * 3 + 2] = pz;
        normals[vIdx * 3] = nVec.x;
        normals[vIdx * 3 + 1] = nVec.y;
        normals[vIdx * 3 + 2] = nVec.z;
        colors[vIdx * 4] = edgeTone;
        colors[vIdx * 4 + 1] = edgeTone;
        colors[vIdx * 4 + 2] = edgeTone * 0.98;
        colors[vIdx * 4 + 3] = styleAlpha;
        texCoords[vIdx * 2] = crossU[col];
        texCoords[vIdx * 2 + 1] = vCoord;
        texCoords1[vIdx * 2] = uv1X;
        texCoords1[vIdx * 2 + 1] = junctionBlend;
      }
    }

    final blockingRoads = <RoadSpline>[...earlierRoads];
    final blockingBounds = <(Vec3, Vec3, Vec3, Vec3)>[
      for (final er in earlierRoads) roadEndHalfPlanes(er),
    ];
    if (isGarden) {
      for (var o = 0; o < otherRoads.length; o++) {
        final or = otherRoads[o];
        if (or.style == RoadStyle.kaidoRoad &&
            !blockingRoads.any((r) => r.id == or.id)) {
          blockingRoads.add(or);
          blockingBounds.add(otherBounds[o]);
        }
      }
    }

    bool vertexOverlapsBlockingRoad(double x, double z) {
      for (var b = 0; b < blockingRoads.length; b++) {
        final br = blockingRoads[b];
        if (!withinSpanMargin(x, z, blockingBounds[b], 0.04)) {
          continue;
        }
        if (br.nearestSample(Vec3(x, 0, z)).horizontalDistance <
            br.widthMeters * 0.5 + 0.008) {
          return true;
        }
      }
      return false;
    }

    final indices = <int>[];
    for (var i = 0; i < rowCount - 1; i++) {
      final p0 = samples[i];
      final p1 = samples[i + 1];
      final mid = Vec3.lerp(p0, p1, 0.5);
      if (TerrainConfig.isInsideBridgeFootprint(mid.x, mid.z) ||
          isInsideStairFlight(p0.x, p0.z) ||
          isInsideStairFlight(p1.x, p1.z) ||
          isInsideStairFlight(mid.x, mid.z)) {
        continue;
      }

      final row0 = i * colCount;
      final row1 = (i + 1) * colCount;
      for (var col = 0; col < colCount - 1; col++) {
        final v00 = row0 + col;
        final v01 = v00 + 1;
        final v10 = row1 + col;
        final v11 = v10 + 1;

        final x00 = positions[v00 * 3];
        final z00 = positions[v00 * 3 + 2];
        final x01 = positions[v01 * 3];
        final z01 = positions[v01 * 3 + 2];
        final x10 = positions[v10 * 3];
        final z10 = positions[v10 * 3 + 2];
        final x11 = positions[v11 * 3];
        final z11 = positions[v11 * 3 + 2];
        final qx = 0.25 * (x00 + x01 + x10 + x11);
        final qz = 0.25 * (z00 + z01 + z10 + z11);

        if (vertexOverlapsBlockingRoad(qx, qz) ||
            vertexOverlapsBlockingRoad(x00, z00) ||
            vertexOverlapsBlockingRoad(x01, z01) ||
            vertexOverlapsBlockingRoad(x10, z10) ||
            vertexOverlapsBlockingRoad(x11, z11)) {
          continue;
        }

        final areaA = (z01 - z00) * (x10 - x00) - (x01 - x00) * (z10 - z00);
        if (areaA > 1e-6) {
          indices
            ..add(v00)
            ..add(v01)
            ..add(v10);
        }
        final areaB = (z11 - z01) * (x10 - x01) - (x11 - x01) * (z10 - z01);
        if (areaB > 1e-6) {
          indices
            ..add(v01)
            ..add(v11)
            ..add(v10);
        }
      }
    }

    return _RoadBuildPlan(
      ribbon: RoadRibbonData(
        positions: positions,
        normals: normals,
        colors: colors,
        texCoords: texCoords,
        texCoords1: texCoords1,
        indices: indices,
        rowCount: rowCount,
        colCount: colCount,
        freeStart: freeStart,
        freeEnd: freeEnd,
        startCrossBlendsToKaido: startCrossBlendsToKaido,
        endCrossBlendsToKaido: endCrossBlendsToKaido,
      ),
      samples: samples,
      tangents2D: tangents2D,
      normals2D: normals2D,
      arcLengths: arcLengths,
      startParent: startParent,
      endParent: endParent,
      stairCrossings: stairCrossings,
      otherRoads: otherRoads,
      otherBounds: otherBounds,
      terraceList: terraceList,
    );
  }

  Node buildRoadNode(
    RoadSpline road,
    ShukubaMaterialResolver resolveMaterial,
    GroundHeightSampler sampleGroundY, {
    Iterable<RoadSpline> allRoads = const [],
    Iterable<TerraceCourse> terraces = const [],
  }) {
    final root = Node(name: 'road_${road.id.value}');
    final plan = _computeRoadBuildPlan(
      road,
      sampleGroundY,
      allRoads: allRoads,
      terraces: terraces,
    );
    final ribbon = plan.ribbon;
    if (plan.samples.length < 2) {
      return root;
    }

    final halfWidth = road.widthMeters * 0.5;
    final isGarden = road.style == RoadStyle.gardenPath;
    final samples = plan.samples;
    final tangents2D = plan.tangents2D;
    final normals2D = plan.normals2D;
    final arcLengths = plan.arcLengths;
    final stairCrossings = plan.stairCrossings;
    final otherRoads = plan.otherRoads;
    final otherBounds = plan.otherBounds;
    final terraceList = plan.terraceList;

    if (ribbon.indices.isNotEmpty) {
      final ribbonBuilder = GeometryBuilder();
      final vertCount = ribbon.rowCount * ribbon.colCount;
      for (var v = 0; v < vertCount; v++) {
        ribbonBuilder
          ..normal(
            Vector3(
              ribbon.normals[v * 3],
              ribbon.normals[v * 3 + 1],
              ribbon.normals[v * 3 + 2],
            ),
          )
          ..color(
            Vector4(
              ribbon.colors[v * 4],
              ribbon.colors[v * 4 + 1],
              ribbon.colors[v * 4 + 2],
              ribbon.colors[v * 4 + 3],
            ),
          )
          ..texCoord(
            Vector2(ribbon.texCoords[v * 2], ribbon.texCoords[v * 2 + 1]),
          )
          ..texCoord1(
            Vector2(ribbon.texCoords1[v * 2], ribbon.texCoords1[v * 2 + 1]),
          )
          ..addVertex(
            Vector3(
              ribbon.positions[v * 3],
              ribbon.positions[v * 3 + 1],
              ribbon.positions[v * 3 + 2],
            ),
          );
      }
      ribbonBuilder.texCoord1(Vector2.zero());
      for (var t = 0; t < ribbon.indices.length; t += 3) {
        ribbonBuilder.addTriangle(
          ribbon.indices[t],
          ribbon.indices[t + 1],
          ribbon.indices[t + 2],
        );
      }
      root.add(
        Node(
          name: 'road_surface_${road.id.value}',
          mesh: Mesh(
            ribbonBuilder.build(),
            resolveMaterial(ShukubaSurfaceRole.laneOverlay),
          ),
        ),
      );
    }

    bool isNearStairThreshold(double x, double z) {
      for (var i = 0; i < stairCrossings.length; i++) {
        final c = stairCrossings[i];
        final rx = x - c.point.x;
        final rz = z - c.point.z;
        final uAlong = (rx * c.along.x + rz * c.along.z).abs();
        final inward = rx * c.platNormal.x + rz * c.platNormal.z;
        if (uAlong <= c.halfWallGap + 0.38 &&
            inward >= -2.42 &&
            inward <= 1.72) {
          return true;
        }
      }
      return false;
    }

    bool isNearOtherRoadOrTerrace(double x, double z) {
      if (TerrainConfig.isInsideBridgeFootprint(x, z) ||
          (x.abs() < 6.6 && z.abs() < 3.0) ||
          isNearStairThreshold(x, z) ||
          ((x.abs() - 66.0).abs() < 3.6 && z.abs() < 5.4)) {
        return true;
      }
      for (var o = 0; o < otherRoads.length; o++) {
        final or = otherRoads[o];
        final (startPt, startTang, endPt, endTang) = otherBounds[o];
        final dStart =
            (x - startPt.x) * startTang.x + (z - startPt.z) * startTang.z;
        final dEnd = (x - endPt.x) * endTang.x + (z - endPt.z) * endTang.z;
        if (dStart < -1.05 || dEnd > 1.05) {
          continue;
        }
        final junctionAllowance = (dStart < 1.25 || dEnd > -1.25)
            ? or.widthMeters * 0.16 + 0.56
            : 0.38;
        if (or.nearestSample(Vec3(x, 0, z)).horizontalDistance <
            or.widthMeters * 0.5 + junctionAllowance) {
          return true;
        }
      }
      for (var t = 0; t < terraceList.length; t++) {
        final ter = terraceList[t];
        for (var s = 0; s < ter.crestPoints.length - 1; s++) {
          if (horizontalDistanceToSegment(
                x,
                z,
                ter.crestPoints[s],
                ter.crestPoints[s + 1],
              ) <
              1.15) {
            return true;
          }
        }
      }
      return false;
    }

    final stoneBuilder = GeometryBuilder();
    final steppingStoneBuilder = GeometryBuilder();
    var stoneCount = 0;
    final curbSpacing = isGarden ? 0.62 : 0.72;
    final totalLen = arcLengths.last;
    final featherSpan = math.min(totalLen * 0.48, 2);
    final curbSlots = (totalLen / curbSpacing).floor();

    int sampleIdxAtArc(double targetArc) {
      var lo = 0;
      var hi = arcLengths.length - 1;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (arcLengths[mid] < targetArc) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      return lo.clamp(0, samples.length - 1);
    }

    for (var slot = 0; slot < curbSlots; slot++) {
      final arc = (slot + 0.5) * curbSpacing;
      var freeSmoothT = 1.0;
      if (ribbon.freeStart && featherSpan > 1e-4 && arc < featherSpan) {
        freeSmoothT = math.min(freeSmoothT, _smoothStep01(arc / featherSpan));
      }
      if (ribbon.freeEnd &&
          featherSpan > 1e-4 &&
          (totalLen - arc) < featherSpan) {
        freeSmoothT = math.min(
          freeSmoothT,
          _smoothStep01((totalLen - arc) / featherSpan),
        );
      }
      if (freeSmoothT < 0.35) {
        continue;
      }

      final sIdx = sampleIdxAtArc(arc);
      final base = samples[sIdx];
      final tang = tangents2D[sIdx];
      final norm = normals2D[sIdx];
      final localHalfW = halfWidth * (0.38 + 0.62 * freeSmoothT);

      for (final side in const [-1.0, 1.0]) {
        final hash =
            (math.sin((slot * 2 + (side > 0 ? 1 : 0)) * 17.3 + halfWidth) *
                    4913.7)
                .abs() %
            1.0;
        final runWave = math.sin(slot * 0.68 + (side > 0 ? 1.8 : 0.3));
        if (!isGarden && (runWave < -0.18 || hash < 0.14)) {
          continue;
        }
        if (isGarden && hash < 0.06) {
          continue;
        }
        final endScale = 0.72 + 0.28 * freeSmoothT;
        final halfWid = (isGarden ? 0.072 : 0.088) * endScale;
        final curbOffset = localHalfW + halfWid + 0.032;
        final cx = base.x + norm.x * side * curbOffset;
        final cz = base.z + norm.z * side * curbOffset;
        if (isNearOtherRoadOrTerrace(cx, cz)) {
          continue;
        }
        final gy = sampleGroundY(cx, cz);
        final rawProud = isGarden
            ? (0.064 + 0.018 * hash)
            : (0.068 + 0.022 * hash);
        final topProud = math.max(0.044, rawProud * freeSmoothT);
        final halfLen =
            (isGarden ? (0.28 + 0.03 * hash) : (0.33 + 0.03 * hash)) * endScale;
        final shade = 0.92 + 0.22 * hash;
        _addCrownedCurbStoneBlock(
          stoneBuilder,
          sampleGroundY: sampleGroundY,
          center: Vec3(cx, gy, cz),
          along: tang,
          normal: norm,
          halfLength: halfLen,
          halfWidth: halfWid,
          bottomY: gy - 0.18,
          topProud: topProud,
          crownRise: 0.016,
          color: Vector4(shade * 1.12, shade * 1.00, shade * 0.84, 0.50),
        );
        stoneCount++;
      }
    }

    var steppingStoneCount = 0;
    if (isGarden) {
      final placedStones = <Vector2>[];

      bool tryAddSteppingStone({
        required double cx,
        required double cz,
        required double baseLift,
        required double topLift,
        required double radiusX,
        required double radiusZ,
        required double yaw,
        required double seed,
        bool allowNearParentJunction = false,
      }) {
        if (TerrainConfig.isInsideBridgeFootprint(cx, cz) ||
            isNearStairThreshold(cx, cz)) {
          return false;
        }
        if (!allowNearParentJunction && isNearOtherRoadOrTerrace(cx, cz)) {
          return false;
        }
        if (allowNearParentJunction) {
          for (var o = 0; o < otherRoads.length; o++) {
            final or = otherRoads[o];
            final minDist =
                or.widthMeters * 0.5 + math.max(radiusX, radiusZ) + 0.04;
            if (or.nearestSample(Vec3(cx, 0, cz)).horizontalDistance <
                minDist) {
              return false;
            }
          }
          for (var t = 0; t < terraceList.length; t++) {
            final ter = terraceList[t];
            for (var s = 0; s < ter.crestPoints.length - 1; s++) {
              if (horizontalDistanceToSegment(
                    cx,
                    cz,
                    ter.crestPoints[s],
                    ter.crestPoints[s + 1],
                  ) <
                  1.15) {
                return false;
              }
            }
          }
        }
        for (var p = 0; p < placedStones.length; p++) {
          final prev = placedStones[p];
          final dx = cx - prev.x;
          final dz = cz - prev.y;
          if (dx * dx + dz * dz < 0.30) {
            return false;
          }
        }
        placedStones.add(Vector2(cx, cz));
        _addSteppingStoneSlab(
          steppingStoneBuilder,
          sampleGroundY: sampleGroundY,
          cx: cx,
          cz: cz,
          baseLift: baseLift,
          topLift: topLift,
          radiusX: radiusX,
          radiusZ: radiusZ,
          yaw: yaw,
          seed: seed,
        );
        steppingStoneCount++;
        return true;
      }

      if (plan.startParent != null && totalLen > 1.2) {
        const mouthSpecs = [
          (0.34, -0.26, 0.24),
          (0.42, 0.26, 0.22),
          (0.86, 0.02, 0.25),
        ];
        for (var m = 0; m < mouthSpecs.length; m++) {
          final spec = mouthSpecs[m];
          final sIdx = sampleIdxAtArc(spec.$1);
          final base = samples[sIdx];
          final norm = normals2D[sIdx];
          tryAddSteppingStone(
            cx: base.x + norm.x * (halfWidth * spec.$2),
            cz: base.z + norm.z * (halfWidth * spec.$2),
            baseLift: 0.072,
            topLift: 0.120,
            radiusX: spec.$3,
            radiusZ: spec.$3 * 0.84,
            yaw: m * 1.15 + 0.3,
            seed: m * 2.1 + 7.4,
            allowNearParentJunction: true,
          );
        }
      }

      if (plan.endParent != null && totalLen > 1.2) {
        const mouthSpecs = [
          (0.34, -0.26, 0.24),
          (0.42, 0.26, 0.22),
          (0.86, 0.02, 0.25),
        ];
        for (var m = 0; m < mouthSpecs.length; m++) {
          final spec = mouthSpecs[m];
          final sIdx = sampleIdxAtArc(math.max(0, totalLen - spec.$1));
          final base = samples[sIdx];
          final norm = normals2D[sIdx];
          tryAddSteppingStone(
            cx: base.x + norm.x * (halfWidth * spec.$2),
            cz: base.z + norm.z * (halfWidth * spec.$2),
            baseLift: 0.072,
            topLift: 0.120,
            radiusX: spec.$3,
            radiusZ: spec.$3 * 0.84,
            yaw: m * 1.35 + 1.1,
            seed: m * 2.7 + 13.1,
            allowNearParentJunction: true,
          );
        }
      }

      if (ribbon.freeStart) {
        final tip = samples.first;
        final outTang = tangents2D.first * -1.0;
        final norm = normals2D.first;
        const tipSpecs = [
          (0.12, -0.10, 0.19, 0.100),
          (0.38, 0.11, 0.15, 0.095),
          (0.62, -0.06, 0.12, 0.090),
        ];
        for (var k = 0; k < tipSpecs.length; k++) {
          final sp = tipSpecs[k];
          tryAddSteppingStone(
            cx: tip.x + outTang.x * sp.$1 + norm.x * sp.$2,
            cz: tip.z + outTang.z * sp.$1 + norm.z * sp.$2,
            baseLift: 0.058,
            topLift: sp.$4 + 0.016,
            radiusX: sp.$3,
            radiusZ: sp.$3 * 0.85,
            yaw: k * 1.4 + 0.5,
            seed: k * 3.1 + 19.2,
          );
        }
      }

      if (ribbon.freeEnd) {
        final tip = samples.last;
        final outTang = tangents2D.last;
        final norm = normals2D.last;
        const tipSpecs = [
          (0.12, 0.10, 0.19, 0.100),
          (0.38, -0.11, 0.15, 0.095),
          (0.62, 0.06, 0.12, 0.090),
        ];
        for (var k = 0; k < tipSpecs.length; k++) {
          final sp = tipSpecs[k];
          tryAddSteppingStone(
            cx: tip.x + outTang.x * sp.$1 + norm.x * sp.$2,
            cz: tip.z + outTang.z * sp.$1 + norm.z * sp.$2,
            baseLift: 0.058,
            topLift: sp.$4 + 0.016,
            radiusX: sp.$3,
            radiusZ: sp.$3 * 0.85,
            yaw: k * 1.6 + 0.9,
            seed: k * 3.7 + 29.4,
          );
        }
      }

      const stepSpacing = 0.68;
      final stepSlots = (totalLen / stepSpacing).floor();
      for (var s = 0; s < stepSlots; s++) {
        final arc = (s + 0.5) * stepSpacing;
        var freeSmoothT = 1.0;
        if (ribbon.freeStart && featherSpan > 1e-4 && arc < featherSpan) {
          freeSmoothT = math.min(freeSmoothT, _smoothStep01(arc / featherSpan));
        }
        if (ribbon.freeEnd &&
            featherSpan > 1e-4 &&
            (totalLen - arc) < featherSpan) {
          freeSmoothT = math.min(
            freeSmoothT,
            _smoothStep01((totalLen - arc) / featherSpan),
          );
        }
        if (freeSmoothT < 0.20) {
          continue;
        }
        final sIdx = sampleIdxAtArc(arc);
        final base = samples[sIdx];
        final norm = normals2D[sIdx];
        final h = (math.sin(s * 23.7 + 1.9) * 3719.3).abs() % 1.0;
        final sideJitter =
            (s.isEven ? -1.0 : 1.0) * (0.14 + 0.08 * h) * freeSmoothT;
        final sx = base.x + norm.x * sideJitter;
        final sz = base.z + norm.z * sideJitter;
        final isAccentStone = s % 5 == 2;
        tryAddSteppingStone(
          cx: sx,
          cz: sz,
          baseLift: 0.072,
          topLift: (isAccentStone ? 0.126 : 0.114) + 0.010 * h,
          radiusX:
              (isAccentStone ? 0.30 : (0.22 + 0.05 * h)) *
              (0.75 + 0.25 * freeSmoothT),
          radiusZ:
              (isAccentStone ? 0.25 : (0.18 + 0.04 * (1 - h))) *
              (0.75 + 0.25 * freeSmoothT),
          yaw: h * math.pi * 2,
          seed: s * 1.3 + 0.4,
        );
      }
    }

    if (stoneCount > 0) {
      root.add(
        Node(
          name: 'road_stones_${road.id.value}',
          mesh: Mesh(
            stoneBuilder.build(),
            resolveMaterial(ShukubaSurfaceRole.ishigakiStone),
          ),
        ),
      );
    }
    if (steppingStoneCount > 0) {
      root.add(
        Node(
          name: 'road_stepping_stones_${road.id.value}',
          mesh: Mesh(
            steppingStoneBuilder.build(),
            resolveMaterial(ShukubaSurfaceRole.steppingStone),
          ),
        ),
      );
    }

    return markSubtreeShadowStatic(root);
  }

  Node buildTerraceNode(
    TerraceCourse terrace,
    ShukubaMaterialResolver resolveMaterial, {
    Iterable<RoadSpline> roads = const [],
    Iterable<TerraceCourse> allTerraces = const [],
  }) {
    final root = Node(name: 'terrace_${terrace.id.value}');
    final stoneMaterial = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final timberMaterial = resolveMaterial(ShukubaSurfaceRole.charredTimber);
    const frontLip = 0.20;
    const backSetback = 1.08;

    final roadList = roads.toList();
    final terraceList = allTerraces.isEmpty ? [terrace] : allTerraces.toList();
    final crossings = roadList.isNotEmpty
        ? _findCrossingsForTerrace(terrace, roadList, terraceList)
        : const <_RoadTerraceCrossing>[];

    final quoinAndCapBuilder = GeometryBuilder();
    final stairStoneBuilder = GeometryBuilder();
    final stairTimberBuilder = GeometryBuilder();
    var hasQuoinsOrCaps = false;
    var hasStairStone = false;
    var hasStairTimber = false;

    void emitSangiZumiCorner(
      Vec3 vertex,
      Vec3 dirA,
      Vec3 dropN, {
      required double topY,
      required double baseY,
      required double batter,
      required int seed,
      required double verticalStagger,
    }) {
      const courses = 4;
      final totalH = topY - baseY;
      final courseH = totalH / courses;
      for (var c = 0; c < courses; c++) {
        final y0 = baseY + c * courseH + 0.01 + verticalStagger;
        final y1 = y0 + courseH - 0.032;
        final fracMid = (c + 0.5) / courses;
        final outShift = frontLip + batter * (1.0 - fracMid) + 0.032;
        final longAlong = c.isEven ? 0.34 : 0.21;
        final deepIn = c.isEven ? 0.24 : 0.38;
        final center =
            Vec3(vertex.x, (y0 + y1) * 0.5, vertex.z) +
            dirA * (longAlong * 0.88) +
            dropN * (outShift - deepIn * 0.5);
        final shade = 0.92 + 0.16 * (((seed + c) * 0.37) % 1.0);
        _addOrientedStoneBlock(
          quoinAndCapBuilder,
          center: center,
          along: dirA,
          normal: dropN,
          halfLength: longAlong,
          halfWidth: deepIn * 0.5,
          bottomY: y0,
          topY: y1,
          color: Vector4(shade, shade * 0.99, shade * 0.96, 1),
        );
        hasQuoinsOrCaps = true;
      }
    }

    void emitWallSpan(
      Vec3 spanA,
      Vec3 spanB, {
      required int segIdx,
      required int spanSeed,
      required bool quoinStart,
      required bool quoinEnd,
    }) {
      final delta = spanB - spanA;
      final segLen = delta.horizontalLength;
      if (segLen <= 0.25) {
        return;
      }
      final along = Vec3(delta.x / segLen, 0, delta.z / segLen);
      final dropNormal = terrace.dropNormalBetween(spanA, spanB);

      final segStep = segIdx.isOdd ? 0.034 : 0.0;
      final topY = terrace.topElevation + segStep;
      final wallTopY = topY + 0.04;
      final baseY = topY - terrace.riseMeters - 0.48;
      final backBaseY = topY - 0.38;
      final batter = (wallTopY - baseY) * 0.23;

      final nFront = Vector3(dropNormal.x, 0.23, dropNormal.z);
      final nBack = Vector3(-dropNormal.x, 0, -dropNormal.z);
      final nTop = Vector3(0, 1, 0);
      final nStart = Vector3(-along.x, 0, -along.z);
      final nEnd = Vector3(along.x, 0, along.z);

      final chunks = math.max(1, (segLen / 4.2).ceil());
      for (var k = 0; k < chunks; k++) {
        final cA = Vec3.lerp(spanA, spanB, k / chunks);
        final cB = Vec3.lerp(spanA, spanB, (k + 1) / chunks);
        final builder = GeometryBuilder();

        final fbA = (Vec3(cA.x, baseY, cA.z) + dropNormal * (frontLip + batter))
            .toVector3();
        final fbB = (Vec3(cB.x, baseY, cB.z) + dropNormal * (frontLip + batter))
            .toVector3();
        final fcA = (Vec3(cA.x, wallTopY, cA.z) + dropNormal * frontLip)
            .toVector3();
        final fcB = (Vec3(cB.x, wallTopY, cB.z) + dropNormal * frontLip)
            .toVector3();
        final bcA = (Vec3(cA.x, wallTopY, cA.z) - dropNormal * backSetback)
            .toVector3();
        final bcB = (Vec3(cB.x, wallTopY, cB.z) - dropNormal * backSetback)
            .toVector3();
        final bbA = (Vec3(cA.x, backBaseY, cA.z) - dropNormal * backSetback)
            .toVector3();
        final bbB = (Vec3(cB.x, backBaseY, cB.z) - dropNormal * backSetback)
            .toVector3();

        EdoKitBuilder.addQuadOutward(
          builder,
          fbA,
          fbB,
          fcB,
          fcA,
          nFront,
          uvScale: 0.45,
        );
        EdoKitBuilder.addQuadOutward(
          builder,
          fcA,
          fcB,
          bcB,
          bcA,
          nTop,
          uvScale: 0.45,
        );
        EdoKitBuilder.addQuadOutward(
          builder,
          bbA,
          bbB,
          bcB,
          bcA,
          nBack,
          uvScale: 0.45,
        );
        if (k == 0) {
          EdoKitBuilder.addQuadOutward(
            builder,
            fbA,
            fcA,
            bcA,
            bbA,
            nStart,
            uvScale: 0.45,
          );
        }
        if (k == chunks - 1) {
          EdoKitBuilder.addQuadOutward(
            builder,
            fbB,
            fcB,
            bcB,
            bbB,
            nEnd,
            uvScale: 0.45,
          );
        }
        root.add(Node(mesh: Mesh(builder.build(), stoneMaterial)));
      }

      final capCount = math.max(1, (segLen / 0.88).round());
      final capSlotLen = segLen / capCount;
      for (var c = 0; c < capCount; c++) {
        final h =
            (math.sin((spanSeed * 37 + c) * 13.9 + 0.7) * 2917.3).abs() % 1.0;
        final mid = Vec3.lerp(spanA, spanB, (c + 0.5) / capCount);
        final capCenter = mid - dropNormal * 0.22;
        final capTop = topY + 0.125 + 0.038 * h;
        final shade = 0.88 + 0.22 * h;
        _addOrientedStoneBlock(
          quoinAndCapBuilder,
          center: capCenter,
          along: along,
          normal: dropNormal,
          halfLength: math.max(0.18, capSlotLen * 0.5 - 0.022),
          halfWidth: 0.46 + 0.04 * (h - 0.5),
          bottomY: wallTopY - 0.04,
          topY: capTop,
          color: Vector4(shade, shade * 0.99, shade * 0.96, 1),
        );
        hasQuoinsOrCaps = true;

        if (c % 4 == 1 && c > 0 && c < capCount - 1) {
          final toeX = mid.x + dropNormal.x * (frontLip + batter * 0.78);
          final toeZ = mid.z + dropNormal.z * (frontLip + batter * 0.78);
          final toeY = sampleRawTerrain(toeX, toeZ);
          if (toeY < topY - 0.45 &&
              (toeX - TerrainConfig.riverCenterX(toeZ)).abs() > 3.2) {
            EdoKitBuilder.addRockBoulder(
              quoinAndCapBuilder,
              Vector3(toeX, toeY + 0.08, toeZ),
              Vector3(0.32 + 0.14 * h, 0.22 + 0.08 * h, 0.28 + 0.12 * h),
              yaw: h * math.pi * 2,
              seed: spanSeed + c * 0.9,
            );
          }
        }
      }

      if (quoinStart && segLen > 1.2) {
        emitSangiZumiCorner(
          spanA,
          along,
          dropNormal,
          topY: wallTopY - 0.02,
          baseY: topY - terrace.riseMeters - 0.15,
          batter: batter,
          seed: spanSeed * 7 + 1,
          verticalStagger: 0,
        );
      }
      if (quoinEnd && segLen > 1.2) {
        emitSangiZumiCorner(
          spanB,
          along * -1,
          dropNormal,
          topY: wallTopY - 0.02,
          baseY: topY - terrace.riseMeters - 0.15,
          batter: batter,
          seed: spanSeed * 7 + 4,
          verticalStagger: 0.048,
        );
      }
    }

    void emitKaidanStaircase(_RoadTerraceCrossing c) {
      final dropN = c.platNormal * -1;
      if (c.isBridgeApproach) {
        for (final side in const [-1.0, 1.0]) {
          final cheekCenter =
              c.point +
              c.along * (side * (c.halfWallGap - 0.16)) +
              dropN * 0.22;
          _addOrientedStoneBlock(
            stairStoneBuilder,
            center: cheekCenter,
            along: c.platNormal,
            normal: c.along,
            halfLength: 0.78,
            halfWidth: 0.18,
            bottomY: c.topY - terrace.riseMeters - 0.35,
            topY: c.topY + 0.22,
          );
        }
        hasStairStone = true;
        return;
      }

      final rise = (c.topY - c.lowY).clamp(0.35, 4.2);
      final stepCount = math.max(5, (rise / 0.205).round());
      const inStart = -1.70;
      const inEnd = 0.90;
      final stepRun = (inEnd - inStart) / stepCount;
      final stepRise = rise / stepCount;
      final treadHalfW = c.roadWidth * 0.5 + 0.04;

      void emitShikishiApron({
        required double inMin,
        required double inMax,
        required double minBaseY,
        required Vector4 color,
      }) {
        final apronHalfW = treadHalfW - 0.02;
        final p00 = c.point + c.platNormal * inMin - c.along * apronHalfW;
        final p10 = c.point + c.platNormal * inMin + c.along * apronHalfW;
        final p11 = c.point + c.platNormal * inMax + c.along * apronHalfW;
        final p01 = c.point + c.platNormal * inMax - c.along * apronHalfW;
        double apronTopAt(Vec3 p) =>
            sampleGroundHeight(
              p.x,
              p.z,
              terraces: terraceList,
              roads: roadList,
            ) +
            0.028;
        final y00 = apronTopAt(p00);
        final y10 = apronTopAt(p10);
        final y11 = apronTopAt(p11);
        final y01 = apronTopAt(p01);
        final yBot =
            math.min(
              minBaseY,
              math.min(math.min(y00, y10), math.min(y11, y01)),
            ) -
            0.36;
        final t00 = Vector3(p00.x, y00, p00.z);
        final t10 = Vector3(p10.x, y10, p10.z);
        final t11 = Vector3(p11.x, y11, p11.z);
        final t01 = Vector3(p01.x, y01, p01.z);
        final b00 = Vector3(p00.x, yBot, p00.z);
        final b10 = Vector3(p10.x, yBot, p10.z);
        final b11 = Vector3(p11.x, yBot, p11.z);
        final b01 = Vector3(p01.x, yBot, p01.z);
        EdoKitBuilder.addQuadOutward(
          stairStoneBuilder,
          t00,
          t10,
          t11,
          t01,
          Vector3(0, 1, 0),
          color: color,
        );
        EdoKitBuilder.addQuadOutward(
          stairStoneBuilder,
          b00,
          b10,
          t10,
          t00,
          Vector3(-c.platNormal.x, 0, -c.platNormal.z),
          color: color,
        );
        EdoKitBuilder.addQuadOutward(
          stairStoneBuilder,
          b10,
          b11,
          t11,
          t10,
          Vector3(c.along.x, 0, c.along.z),
          color: color,
        );
        EdoKitBuilder.addQuadOutward(
          stairStoneBuilder,
          b11,
          b01,
          t01,
          t11,
          Vector3(c.platNormal.x, 0, c.platNormal.z),
          color: color,
        );
        EdoKitBuilder.addQuadOutward(
          stairStoneBuilder,
          b01,
          b00,
          t00,
          t01,
          Vector3(-c.along.x, 0, -c.along.z),
          color: color,
        );
      }

      emitShikishiApron(
        inMin: inStart - 0.62,
        inMax: inStart + 0.04,
        minBaseY: c.lowY,
        color: Vector4(0.93, 0.92, 0.89, 1),
      );
      emitShikishiApron(
        inMin: inEnd - 0.02,
        inMax: inEnd + 0.66,
        minBaseY: c.topY,
        color: Vector4(0.94, 0.93, 0.90, 1),
      );
      hasStairStone = true;

      for (var s = 0; s < stepCount; s++) {
        final inA = inStart + s * stepRun;
        final inB = inStart + (s + 1) * stepRun + 0.04;
        final midIn = (inA + 0.05 + inB) * 0.5;
        final halfDepth = (inB - (inA + 0.05)) * 0.5;
        final yTop = c.lowY + (s + 1) * stepRise;
        final yBot = c.lowY + s * stepRise - 0.34;
        final shade = 0.90 + 0.16 * ((s * 0.37) % 1.0);

        final stoneCenter = c.point + c.platNormal * midIn;
        _addOrientedStoneBlock(
          stairStoneBuilder,
          center: stoneCenter,
          along: c.platNormal,
          normal: c.along,
          halfLength: halfDepth,
          halfWidth: treadHalfW,
          bottomY: yBot,
          topY: yTop - 0.008,
          color: Vector4(shade, shade * 0.99, shade * 0.97, 1),
        );
        hasStairStone = true;

        final nosingCenter = c.point + c.platNormal * (inA + 0.025);
        _addOrientedStoneBlock(
          stairTimberBuilder,
          center: nosingCenter,
          along: c.platNormal,
          normal: c.along,
          halfLength: 0.052,
          halfWidth: treadHalfW + 0.012,
          bottomY: yTop - 0.088,
          topY: yTop + 0.004,
        );
        hasStairTimber = true;
      }

      const cheekSegments = 3;
      for (final side in const [-1.0, 1.0]) {
        final latOffset = treadHalfW + 0.19;
        for (var b = 0; b < cheekSegments; b++) {
          final f0 = b / cheekSegments;
          final f1 = (b + 1) / cheekSegments;
          final in0 = inStart - 0.06 + (inEnd + 0.14 - (inStart - 0.06)) * f0;
          final in1 = inStart - 0.06 + (inEnd + 0.14 - (inStart - 0.06)) * f1;
          final midIn = (in0 + in1) * 0.5;
          final yTop =
              c.lowY + rise * ((b + 1) / cheekSegments) + 0.16 - 0.02 * b;
          final yBot = c.lowY + rise * f0 - 0.42;
          final center =
              c.point + c.along * (side * latOffset) + c.platNormal * midIn;
          _addOrientedStoneBlock(
            stairStoneBuilder,
            center: center,
            along: c.platNormal,
            normal: c.along,
            halfLength: (in1 - in0) * 0.5 - 0.012,
            halfWidth: 0.15,
            bottomY: yBot,
            topY: yTop,
          );
        }
      }
    }

    for (var i = 0; i < terrace.crestPoints.length - 1; i++) {
      final pA = terrace.crestPoints[i];
      final pB = terrace.crestPoints[i + 1];
      final segLen = pA.horizontalDistanceTo(pB);
      if (segLen <= 1e-4) {
        continue;
      }

      final segCrossings = [
        for (final c in crossings)
          if (c.segIndex == i) c,
      ]..sort((a, b) => a.segT.compareTo(b.segT));

      if (segCrossings.isEmpty) {
        emitWallSpan(
          pA,
          pB,
          segIdx: i,
          spanSeed: i * 11 + 3,
          quoinStart: true,
          quoinEnd: true,
        );
        continue;
      }

      var cursorT = 0.0;
      for (var k = 0; k < segCrossings.length; k++) {
        final c = segCrossings[k];
        final dtGap = c.halfWallGap / segLen;
        final gapStart = (c.segT - dtGap).clamp(0.0, 1.0);
        final gapEnd = (c.segT + dtGap).clamp(0.0, 1.0);
        if (gapStart > cursorT + 0.02) {
          emitWallSpan(
            Vec3.lerp(pA, pB, cursorT),
            Vec3.lerp(pA, pB, gapStart),
            segIdx: i,
            spanSeed: i * 17 + k * 3 + 1,
            quoinStart: cursorT <= 1e-4,
            quoinEnd: false,
          );
        }
        emitKaidanStaircase(c);
        cursorT = math.max(cursorT, gapEnd);
      }
      if (cursorT < 0.98) {
        emitWallSpan(
          Vec3.lerp(pA, pB, cursorT),
          pB,
          segIdx: i,
          spanSeed: i * 17 + 9,
          quoinStart: false,
          quoinEnd: true,
        );
      }
    }

    if (hasQuoinsOrCaps) {
      root.add(Node(mesh: Mesh(quoinAndCapBuilder.build(), stoneMaterial)));
    }
    if (hasStairStone) {
      root.add(Node(mesh: Mesh(stairStoneBuilder.build(), stoneMaterial)));
    }
    if (hasStairTimber) {
      root.add(Node(mesh: Mesh(stairTimberBuilder.build(), timberMaterial)));
    }

    return markSubtreeShadowStatic(root);
  }

  Node buildWallNode(
    CourtyardWall wall,
    ShukubaMaterialResolver resolveMaterial,
    GroundHeightSampler sampleGroundY,
  ) {
    final root = Node(name: 'wall_${wall.id.value}');
    final stoneMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final plasterMat = resolveMaterial(ShukubaSurfaceRole.kuraPlaster);
    final timberMat = resolveMaterial(ShukubaSurfaceRole.charredTimber);
    final roofMat = resolveMaterial(ShukubaSurfaceRole.kawaraTile);

    final postHalf = wall.thicknessMeters * 0.62;
    final postClear = wall.thicknessMeters * 0.68;

    final postTimber = GeometryBuilder();
    final postCaps = GeometryBuilder();
    for (final cp in wall.controlPoints) {
      final gy = sampleGroundY(cp.x, cp.z);
      final topY = gy + wall.heightMeters;
      EdoKitBuilder.addBox(
        postTimber,
        Vector3(cp.x - postHalf, gy - 0.55, cp.z - postHalf),
        Vector3(cp.x + postHalf, topY - 0.14, cp.z + postHalf),
      );
      final capHalf = postHalf + 0.09;
      EdoKitBuilder.addBox(
        postCaps,
        Vector3(cp.x - capHalf, topY - 0.12, cp.z - capHalf),
        Vector3(cp.x + capHalf, topY + 0.05, cp.z + capHalf),
      );
    }
    root
      ..add(Node(mesh: Mesh(postTimber.build(), timberMat)))
      ..add(Node(mesh: Mesh(postCaps.build(), roofMat)));

    void emitPrismBay(
      GeometryBuilder builder,
      Vec3 a,
      Vec3 b,
      Vec3 rightN, {
      required double halfWidth,
      required double yBotA,
      required double yTopA,
      required double yBotB,
      required double yTopB,
      required bool capStart,
      required bool capEnd,
    }) {
      final along = (b - a).normalizedHorizontal();
      final nLeft = Vector3(-rightN.x, 0, -rightN.z);
      final nRight = Vector3(rightN.x, 0, rightN.z);
      final nTop = Vector3(0, 1, 0);
      final nStart = Vector3(-along.x, 0, -along.z);
      final nEnd = Vector3(along.x, 0, along.z);

      final lbA = (Vec3(a.x, yBotA, a.z) - rightN * halfWidth).toVector3();
      final lbB = (Vec3(b.x, yBotB, b.z) - rightN * halfWidth).toVector3();
      final ltA = (Vec3(a.x, yTopA, a.z) - rightN * halfWidth).toVector3();
      final ltB = (Vec3(b.x, yTopB, b.z) - rightN * halfWidth).toVector3();
      final rbA = (Vec3(a.x, yBotA, a.z) + rightN * halfWidth).toVector3();
      final rbB = (Vec3(b.x, yBotB, b.z) + rightN * halfWidth).toVector3();
      final rtA = (Vec3(a.x, yTopA, a.z) + rightN * halfWidth).toVector3();
      final rtB = (Vec3(b.x, yTopB, b.z) + rightN * halfWidth).toVector3();

      EdoKitBuilder.addQuadOutward(builder, lbA, lbB, ltB, ltA, nLeft);
      EdoKitBuilder.addQuadOutward(builder, rbA, rbB, rtB, rtA, nRight);
      EdoKitBuilder.addQuadOutward(builder, ltA, ltB, rtB, rtA, nTop);
      if (capStart) {
        EdoKitBuilder.addQuadOutward(builder, lbA, ltA, rtA, rbA, nStart);
      }
      if (capEnd) {
        EdoKitBuilder.addQuadOutward(builder, lbB, ltB, rtB, rbB, nEnd);
      }
    }

    for (var i = 0; i < wall.controlPoints.length - 1; i++) {
      final rawA = wall.controlPoints[i];
      final rawB = wall.controlPoints[i + 1];
      final delta = rawB - rawA;
      final rawLen = delta.horizontalLength;
      if (rawLen <= postClear * 2 + 0.08) {
        continue;
      }
      final along = Vec3(delta.x / rawLen, 0, delta.z / rawLen);
      final rightN = Vec3(-along.z, 0, along.x);
      final spanA = rawA + along * postClear;
      final spanB = rawB - along * postClear;
      final clearLen = rawLen - postClear * 2;
      final chunks = math.max(1, (clearLen / 2.2).ceil());

      for (var k = 0; k < chunks; k++) {
        final cA = Vec3.lerp(spanA, spanB, k / chunks);
        final cB = Vec3.lerp(spanA, spanB, (k + 1) / chunks);
        final gyA = sampleGroundY(cA.x, cA.z);
        final gyB = sampleGroundY(cB.x, cB.z);
        final capStart = k == 0;
        final capEnd = k == chunks - 1;

        final bayStone = GeometryBuilder();
        emitPrismBay(
          bayStone,
          cA,
          cB,
          rightN,
          halfWidth: wall.thicknessMeters * 0.56,
          yBotA: gyA - 0.55,
          yTopA: gyA + 0.42,
          yBotB: gyB - 0.55,
          yTopB: gyB + 0.42,
          capStart: capStart,
          capEnd: capEnd,
        );

        final bayPlaster = GeometryBuilder();
        emitPrismBay(
          bayPlaster,
          cA,
          cB,
          rightN,
          halfWidth: wall.thicknessMeters * 0.44,
          yBotA: gyA + 0.44,
          yTopA: gyA + wall.heightMeters - 0.28,
          yBotB: gyB + 0.44,
          yTopB: gyB + wall.heightMeters - 0.28,
          capStart: capStart,
          capEnd: capEnd,
        );

        final bayTimber = GeometryBuilder();
        emitPrismBay(
          bayTimber,
          cA,
          cB,
          rightN,
          halfWidth: wall.thicknessMeters * 0.50,
          yBotA: gyA + wall.heightMeters - 0.26,
          yTopA: gyA + wall.heightMeters - 0.18,
          yBotB: gyB + wall.heightMeters - 0.26,
          yTopB: gyB + wall.heightMeters - 0.18,
          capStart: capStart,
          capEnd: capEnd,
        );

        final bayRoof = GeometryBuilder();
        final eaveHalf = wall.thicknessMeters * 0.96;
        final eaveYA = gyA + wall.heightMeters - 0.16;
        final eaveYB = gyB + wall.heightMeters - 0.16;
        final ridgeYA = gyA + wall.heightMeters + 0.08;
        final ridgeYB = gyB + wall.heightMeters + 0.08;

        final lEaveA = (Vec3(cA.x, eaveYA, cA.z) - rightN * eaveHalf)
            .toVector3();
        final lEaveB = (Vec3(cB.x, eaveYB, cB.z) - rightN * eaveHalf)
            .toVector3();
        final rEaveA = (Vec3(cA.x, eaveYA, cA.z) + rightN * eaveHalf)
            .toVector3();
        final rEaveB = (Vec3(cB.x, eaveYB, cB.z) + rightN * eaveHalf)
            .toVector3();
        final ridgeA = Vector3(cA.x, ridgeYA, cA.z);
        final ridgeB = Vector3(cB.x, ridgeYB, cB.z);

        EdoKitBuilder.addQuadOutward(
          bayRoof,
          lEaveA,
          lEaveB,
          ridgeB,
          ridgeA,
          Vector3(-rightN.x * 0.5, 1, -rightN.z * 0.5),
          uvScale: 0.75,
        );
        EdoKitBuilder.addQuadOutward(
          bayRoof,
          ridgeA,
          ridgeB,
          rEaveB,
          rEaveA,
          Vector3(rightN.x * 0.5, 1, rightN.z * 0.5),
          uvScale: 0.75,
        );
        EdoKitBuilder.addQuadOutward(
          bayRoof,
          lEaveA,
          lEaveB,
          rEaveB,
          rEaveA,
          Vector3(0, -1, 0),
        );
        if (capStart) {
          EdoKitBuilder.addTriangleOutward(
            bayRoof,
            lEaveA,
            rEaveA,
            ridgeA,
            Vector3(-along.x, 0, -along.z),
          );
        }
        if (capEnd) {
          EdoKitBuilder.addTriangleOutward(
            bayRoof,
            lEaveB,
            rEaveB,
            ridgeB,
            Vector3(along.x, 0, along.z),
          );
        }

        root
          ..add(Node(mesh: Mesh(bayStone.build(), stoneMat)))
          ..add(Node(mesh: Mesh(bayPlaster.build(), plasterMat)))
          ..add(Node(mesh: Mesh(bayTimber.build(), timberMat)))
          ..add(Node(mesh: Mesh(bayRoof.build(), roofMat)));
      }
    }

    return markSubtreeShadowStatic(root);
  }

  Node buildTsumaTerrainRootNode(ShukubaMaterialResolver resolveMaterial) =>
      tsumaTerrain.buildTerrainRootNode(resolveMaterial);

  Node buildTsumaWaterNode(ShukubaMaterialResolver resolveMaterial) =>
      tsumaTerrain.buildWaterNode(resolveMaterial);

  Node buildHorizonMountainRidgesNode(ShukubaMaterialResolver resolveMaterial) {
    final mountainMat = resolveMaterial(ShukubaSurfaceRole.ishigakiStone);
    final root = Node(name: 'horizon_mountain_ridges')
      ..shadowCastingMode = ShadowCastingMode.off;

    const segsPerQuad = 36;
    const rings = [
      (
        prefix: 'horizon_foothill',
        innerPad: 10.0,
        crestPad: 28.0,
        outerPad: 50.0,
        baseY: 9.0,
        ampY: 6.5,
        phase: 0.4,
        freqA: 3,
        freqB: 7,
        tintBase: (0.24, 0.30, 0.32),
        tintCrest: (0.30, 0.36, 0.42),
      ),
      (
        prefix: 'horizon_midridge',
        innerPad: 42.0,
        crestPad: 70.0,
        outerPad: 102.0,
        baseY: 22.0,
        ampY: 16.0,
        phase: 1.7,
        freqA: 4,
        freqB: 9,
        tintBase: (0.30, 0.34, 0.48),
        tintCrest: (0.40, 0.42, 0.56),
      ),
      (
        prefix: 'horizon_farpeak',
        innerPad: 86.0,
        crestPad: 122.0,
        outerPad: 160.0,
        baseY: 38.0,
        ampY: 24.0,
        phase: 2.9,
        freqA: 5,
        freqB: 11,
        tintBase: (0.44, 0.42, 0.54),
        tintCrest: (0.58, 0.50, 0.58),
      ),
    ];

    for (final ring in rings) {
      for (var q = 0; q < 4; q++) {
        final builder = GeometryBuilder();
        const cols = 3;
        final thetaStart = -math.pi / 4 + q * (math.pi / 2);
        const thetaSpan = math.pi / 2;

        for (var i = 0; i <= segsPerQuad; i++) {
          final theta = thetaStart + (i / segsPerQuad) * thetaSpan;
          final cosT = math.cos(theta);
          final sinT = math.sin(theta);
          final squareR = TerrainConfig.maxX / math.max(cosT.abs(), sinT.abs());

          final ridgeA = 1.0 - math.sin(theta * ring.freqA + ring.phase).abs();
          final ridgeB = math.cos(theta * ring.freqB - ring.phase * 1.3);
          final ridgeC = math.sin(theta * (ring.freqB + 6) + ring.phase * 0.7);
          final undulate =
              (ridgeA * 0.56 + ridgeB * 0.28 + ridgeC * 0.16 + 0.16).clamp(
                0.05,
                1.0,
              );
          final peakY = ring.baseY + ring.ampY * undulate;

          final rInner = squareR + ring.innerPad;
          final rCrest = squareR + ring.crestPad + 3.0 * math.sin(theta * 5);
          final rOuter = squareR + ring.outerPad;

          final pInner = Vector3(cosT * rInner, -5.5, sinT * rInner);
          final pCrest = Vector3(cosT * rCrest, peakY, sinT * rCrest);
          final pOuter = Vector3(cosT * rOuter, -8, sinT * rOuter);

          final inN = Vector3(-cosT * 0.45, 0.89, -sinT * 0.45).normalized();
          final crN = Vector3(-cosT * 0.20, 0.98, -sinT * 0.20).normalized();
          final outN = Vector3(cosT * 0.45, 0.89, sinT * 0.45).normalized();

          final uCoord = (theta / (math.pi * 2)) * 8;
          builder
            ..normal(inN)
            ..color(
              Vector4(
                ring.tintBase.$1,
                ring.tintBase.$2,
                ring.tintBase.$3,
                0.05,
              ),
            )
            ..texCoord(Vector2(uCoord, 0))
            ..addVertex(pInner)
            ..normal(crN)
            ..color(
              Vector4(
                ring.tintCrest.$1,
                ring.tintCrest.$2,
                ring.tintCrest.$3,
                0.05,
              ),
            )
            ..texCoord(Vector2(uCoord, 0.5))
            ..addVertex(pCrest)
            ..normal(outN)
            ..color(
              Vector4(
                ring.tintCrest.$1,
                ring.tintCrest.$2,
                ring.tintCrest.$3,
                0.05,
              ),
            )
            ..texCoord(Vector2(uCoord, 1))
            ..addVertex(pOuter);
        }

        for (var i = 0; i < segsPerQuad; i++) {
          final r0 = i * cols;
          final r1 = (i + 1) * cols;
          builder
            ..addTriangle(r0, r1, r0 + 1)
            ..addTriangle(r0 + 1, r1, r1 + 1)
            ..addTriangle(r0 + 1, r1 + 1, r0 + 2)
            ..addTriangle(r0 + 2, r1 + 1, r1 + 2);
        }

        root.add(
          Node(
            name: '${ring.prefix}_q$q',
            mesh: Mesh(builder.build(), mountainMat),
          )..shadowCastingMode = ShadowCastingMode.off,
        );
      }
    }

    return root;
  }
}
