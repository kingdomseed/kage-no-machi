import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

/// World-space placement record for one modular wall bay or pier instance.
typedef TsumaWallModelPlacement = ({
  String name,
  String assetPath,
  double x,
  double y,
  double z,
  double yaw,
  double scaleX,
  double scaleY,
  double scaleZ,
});

/// Configuration describing an Age-of-Empires-style drag-tileable wall kit
/// consisting of an 8 m flush-cut wall bay and a 4-way symmetrical corner/step
/// pier that swallows angled and elevation-stepped junctions cleanly.
class TsumaWallKitSpec {
  const new({
    required this.bayAssetPath,
    required this.pierAssetPath,
    required this.nominalBayLengthMeters,
    required this.pierHalfWidthMeters,
    required this.pierEmbedMeters,
    required this.maxFlightElevationDeltaMeters,
    required this.minStepFlightMeters,
  });

  /// Estate & Academy *tsujibei* plastered garden compound wall kit.
  static const TsumaWallKitSpec estateTsujibei = TsumaWallKitSpec(
    bayAssetPath: 'assets/models/tsuma_062_wall_estate_bay.glb',
    pierAssetPath: 'assets/models/tsuma_062_wall_estate_pier.glb',
    nominalBayLengthMeters: 8,
    pierHalfWidthMeters: 0.83,
    pierEmbedMeters: 0.40,
    maxFlightElevationDeltaMeters: 0.42,
    minStepFlightMeters: 6,
  );

  /// Temple to Amaterasu terraced *ishigaki* stone-bastion wall kit.
  static const TsumaWallKitSpec sanctuaryIshigaki = TsumaWallKitSpec(
    bayAssetPath: 'assets/models/tsuma_065_wall_sanctuary_bay.glb',
    pierAssetPath: 'assets/models/tsuma_065_wall_sanctuary_pier.glb',
    nominalBayLengthMeters: 8,
    pierHalfWidthMeters: 1.14,
    pierEmbedMeters: 0.48,
    maxFlightElevationDeltaMeters: 0.85,
    minStepFlightMeters: 10,
  );

  final String bayAssetPath;
  final String pierAssetPath;
  final double nominalBayLengthMeters;
  final double pierHalfWidthMeters;
  final double pierEmbedMeters;
  final double maxFlightElevationDeltaMeters;
  final double minStepFlightMeters;
}

/// Converts a planar XZ polyline into modular level wall flights separated by
/// corner piers and automatic intermediate step piers on sloping ground.
///
/// Designed as the shared geometric core for both static city-plan perimeter
/// walls and a future interactive drag-to-build wall placement tool.
List<TsumaWallModelPlacement> buildModularWallChain({
  required String id,
  required List<Vector2> pointsXZ,
  required TsumaWallKitSpec kit,
  required double Function(double x, double z) sampleGroundY,
  double scaleY = 1,
  double scaleZ = 1,
}) {
  if (pointsXZ.length < 2) {
    return const [];
  }

  // 1. Subdivide segments along hills whenever terrain delta exceeds threshold.
  final nodes = <Vector2>[pointsXZ.first];
  for (var i = 0; i < pointsXZ.length - 1; i++) {
    final a = pointsXZ[i];
    final b = pointsXZ[i + 1];
    final segDx = b.x - a.x;
    final segDz = b.y - a.y;
    final segLen = math.sqrt(segDx * segDx + segDz * segDz);
    if (segLen < 1e-4) {
      continue;
    }
    var sStart = 0.0;
    var minY = sampleGroundY(a.x, a.y);
    var maxY = minY;
    const step = 2.0;
    for (var s = step; s < segLen - 0.5; s += step) {
      final t = s / segLen;
      final px = a.x + segDx * t;
      final pz = a.y + segDz * t;
      final y = sampleGroundY(px, pz);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
      final flightLen = s - sStart;
      final remainingLen = segLen - s;
      if (maxY - minY > kit.maxFlightElevationDeltaMeters &&
          flightLen >= kit.minStepFlightMeters &&
          remainingLen >= kit.minStepFlightMeters) {
        nodes.add(Vector2(px, pz));
        sStart = s;
        minY = y;
        maxY = y;
      }
    }
    nodes.add(b);
  }

  if (nodes.length < 2) {
    return const [];
  }

  final flightCount = nodes.length - 1;
  final flightY = List<double>.filled(flightCount, 0);
  final segYaws = List<double>.filled(flightCount, 0);
  final segLens = List<double>.filled(flightCount, 0);

  // 2. Compute horizontal flight elevations (tucked -4 cm at highest grade)
  // and right-handed Y-up yaw angles matching glTF +X length alignment.
  for (var k = 0; k < flightCount; k++) {
    final a = nodes[k];
    final b = nodes[k + 1];
    final dx = b.x - a.x;
    final dz = b.y - a.y;
    final len = math.sqrt(dx * dx + dz * dz);
    segLens[k] = len;
    segYaws[k] = len > 1e-5 ? -math.atan2(dz, dx) : 0.0;

    var maxSampleY = -1e9;
    for (final t in const [0.08, 0.28, 0.50, 0.72, 0.92]) {
      final sx = a.x + dx * t;
      final sz = a.y + dz * t;
      maxSampleY = math.max(maxSampleY, sampleGroundY(sx, sz));
    }
    flightY[k] = maxSampleY - 0.04;
  }

  final placements = <TsumaWallModelPlacement>[];

  // 3. Place symmetrical 4-way corner/end/step piers at max adjacent flight Y
  // so pier roofs always swallow lower stepped bays cleanly.
  for (var i = 0; i < nodes.length; i++) {
    final p = nodes[i];
    final double pierY;
    final double pierYaw;
    if (i == 0) {
      pierY = math.max(flightY[0], sampleGroundY(p.x, p.y) - 0.04);
      pierYaw = segYaws[0];
    } else if (i == nodes.length - 1) {
      pierY = math.max(flightY.last, sampleGroundY(p.x, p.y) - 0.04);
      pierYaw = segYaws.last;
    } else {
      pierY = math.max(flightY[i - 1], flightY[i]);
      final prevYaw = segYaws[i - 1];
      final nextYaw = segYaws[i];
      final delta = math.atan2(
        math.sin(nextYaw - prevYaw),
        math.cos(nextYaw - prevYaw),
      ).abs();
      if (delta < math.pi / 12) {
        pierYaw = nextYaw;
      } else if (delta >= 75 * math.pi / 180 && delta <= 105 * math.pi / 180) {
        pierYaw = prevYaw;
      } else {
        pierYaw = math.atan2(
          math.sin(prevYaw) + math.sin(nextYaw),
          math.cos(prevYaw) + math.cos(nextYaw),
        );
      }
    }

    placements.add((
      name: 'tsuma_${id}_pier_$i',
      assetPath: kit.pierAssetPath,
      x: p.x,
      y: pierY,
      z: p.y,
      yaw: pierYaw,
      scaleX: scaleZ,
      scaleY: scaleY,
      scaleZ: scaleZ,
    ));
  }

  // 4. Tile uniformly stretched wall bays between each consecutive pier pair.
  final clearTrim =
      (kit.pierHalfWidthMeters - kit.pierEmbedMeters) * scaleZ;
  for (var k = 0; k < flightCount; k++) {
    final a = nodes[k];
    final b = nodes[k + 1];
    final len = segLens[k];
    final baySpan = len - 2 * clearTrim;
    if (baySpan <= 1.2 || len < 1e-4) {
      continue;
    }

    final ux = (b.x - a.x) / len;
    final uz = (b.y - a.y) / len;
    final nx = -uz;
    final nz = ux;

    final bayCount = math.max(
      1,
      (baySpan / kit.nominalBayLengthMeters).round(),
    );
    final bayLen = baySpan / bayCount;
    final scaleX = bayLen / kit.nominalBayLengthMeters;

    for (var bay = 0; bay < bayCount; bay++) {
      final sMid = clearTrim + (bay + 0.5) * bayLen;
      // Micro-stagger alternating bays laterally (+/- 4 mm) to guarantee zero
      // theoretical coplanar triangle overlap at flush X = +/- 4 m seams.
      final lat = (bay.isEven ? 1.0 : -1.0) * 0.004;
      placements.add((
        name: 'tsuma_${id}_f${k}_b$bay',
        assetPath: kit.bayAssetPath,
        x: a.x + ux * sMid + nx * lat,
        y: flightY[k],
        z: a.y + uz * sMid + nz * lat,
        yaw: segYaws[k],
        scaleX: scaleX,
        scaleY: scaleY,
        scaleZ: scaleZ,
      ));
    }
  }

  return placements;
}
