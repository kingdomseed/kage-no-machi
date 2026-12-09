import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';

typedef Tsuma2dObb = ({
  String buildingId,
  String quadrant,
  double cx,
  double cz,
  double hw,
  double hd,
  double yaw,
});

typedef Tsuma2dOverlapIssue = ({
  String buildingA,
  String buildingB,
  String districtA,
  String districtB,
  double penetrationMeters,
});

typedef Tsuma2dWaterIssue = ({
  String buildingId,
  String district,
  double minSignedDist,
});

class TsumaLayoutValidator {
  /// Decomposes [b] into 1 or more non-overlapping oriented bounding boxes in
  /// 1:1 world meters matching 3D `_addOrientedBox`:
  /// `world = (cx + lx * cosY + lz * sinY, cz - lx * sinY + lz * cosY)`.
  static List<Tsuma2dObb> decomposeBuilding(Tsuma2dBuilding b) {
    final cx = TsumaMapData.mapUToX(b.u);
    final cz = TsumaMapData.mapVToZ(b.v);
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final c = math.cos(b.yawRadians);
    final s = math.sin(b.yawRadians);

    Tsuma2dObb makeObb(double lx, double lz, double subHw, double subHd) {
      return (
        buildingId: b.id,
        quadrant: b.quadrant,
        cx: cx + lx * c + lz * s,
        cz: cz - lx * s + lz * c,
        hw: subHw,
        hd: subHd,
        yaw: b.yawRadians,
      );
    }

    switch (b.effectiveShape) {
      case Tsuma2dBuildingShape.rect:
      case Tsuma2dBuildingShape.circular:
        return [makeObb(0, 0, hw, hd)];

      case Tsuma2dBuildingShape.lShape:
        final tA = b.wingThicknessA.clamp(
          2.5,
          math.max(2.5, b.depthMeters - 1.2),
        );
        final tB = b.wingThicknessB.clamp(
          2.5,
          math.max(2.5, b.widthMeters - 1.2),
        );
        final remH = b.depthMeters - tA;
        final flipX =
            (b.orientation == Tsuma2dOrientation.ne ||
                b.orientation == Tsuma2dOrientation.se ||
                b.orientation == Tsuma2dOrientation.east)
            ? -1.0
            : 1.0;
        final flipZ =
            (b.orientation == Tsuma2dOrientation.se ||
                b.orientation == Tsuma2dOrientation.sw ||
                b.orientation == Tsuma2dOrientation.south)
            ? -1.0
            : 1.0;
        return [
          makeObb(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
          makeObb(
            (-hw + tB * 0.5) * flipX,
            (-hd + remH * 0.5) * flipZ,
            tB * 0.5,
            remH * 0.5,
          ),
        ];

      case Tsuma2dBuildingShape.uShape:
        return _decomposeUShape(b, makeObb, hw, hd);

      case Tsuma2dBuildingShape.tShape:
        return _decomposeTShape(b, makeObb, hw, hd);

      case Tsuma2dBuildingShape.courtyard:
        return _decomposeCourtyard(b, makeObb, hw, hd);
    }
  }

  static List<Tsuma2dObb> _decomposeUShape(
    Tsuma2dBuilding b,
    Tsuma2dObb Function(double lx, double lz, double subHw, double subHd)
    makeObb,
    double hw,
    double hd,
  ) {
    final open = b.orientation;
    if (open == Tsuma2dOrientation.east || open == Tsuma2dOrientation.west) {
      final tA = b.wingThicknessA.clamp(
        2.5,
        math.max(2.5, b.widthMeters - 1.2),
      );
      final tB = b.wingThicknessB.clamp(
        2.5,
        math.max(2.5, b.depthMeters * 0.44),
      );
      final armLen = b.widthMeters - tA;
      final flipX = open == Tsuma2dOrientation.west ? 1.0 : -1.0;
      return [
        makeObb((hw - tA * 0.5) * flipX, 0, tA * 0.5, hd),
        makeObb(
          (-hw + armLen * 0.5) * flipX,
          hd - tB * 0.5,
          armLen * 0.5,
          tB * 0.5,
        ),
        makeObb(
          (-hw + armLen * 0.5) * flipX,
          -hd + tB * 0.5,
          armLen * 0.5,
          tB * 0.5,
        ),
      ];
    }

    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters - 1.2));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters * 0.44));
    final armLen = b.depthMeters - tA;
    final flipZ = open == Tsuma2dOrientation.north ? -1.0 : 1.0;
    return [
      makeObb(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
      makeObb(
        -hw + tB * 0.5,
        (-hd + armLen * 0.5) * flipZ,
        tB * 0.5,
        armLen * 0.5,
      ),
      makeObb(
        hw - tB * 0.5,
        (-hd + armLen * 0.5) * flipZ,
        tB * 0.5,
        armLen * 0.5,
      ),
    ];
  }

  static List<Tsuma2dObb> _decomposeTShape(
    Tsuma2dBuilding b,
    Tsuma2dObb Function(double lx, double lz, double subHw, double subHd)
    makeObb,
    double hw,
    double hd,
  ) {
    final stem = b.orientation;
    if (stem == Tsuma2dOrientation.east || stem == Tsuma2dOrientation.west) {
      final tA = b.wingThicknessA.clamp(
        2.5,
        math.max(2.5, b.widthMeters - 1.2),
      );
      final tB = b.wingThicknessB.clamp(
        2.5,
        math.max(2.5, b.depthMeters - 1.2),
      );
      final maxOff = math.max<double>(0, hd - tB * 0.5 - 0.5);
      final sz = b.stemOffset.clamp(-maxOff, maxOff);
      final stemLen = b.widthMeters - tA;
      final flipX = stem == Tsuma2dOrientation.west ? -1.0 : 1.0;
      return [
        makeObb((-hw + tA * 0.5) * flipX, 0, tA * 0.5, hd),
        makeObb(
          (hd * 0 + (hw - stemLen * 0.5)) * flipX,
          sz,
          stemLen * 0.5,
          tB * 0.5,
        ),
      ];
    }

    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters - 1.2));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters - 1.2));
    final maxOff = math.max<double>(0, hw - tB * 0.5 - 0.5);
    final sx = b.stemOffset.clamp(-maxOff, maxOff);
    final stemLen = b.depthMeters - tA;
    final flipZ = stem == Tsuma2dOrientation.north ? -1.0 : 1.0;
    return [
      makeObb(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
      makeObb(sx, (-hd + stemLen * 0.5) * flipZ, tB * 0.5, stemLen * 0.5),
    ];
  }

  static List<Tsuma2dObb> _decomposeCourtyard(
    Tsuma2dBuilding b,
    Tsuma2dObb Function(double lx, double lz, double subHw, double subHd)
    makeObb,
    double hw,
    double hd,
  ) {
    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters * 0.42));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters * 0.42));
    final innerH = math.max(0.5, b.depthMeters - 2 * tA);
    final out = <Tsuma2dObb>[];

    void addHorizArm(double lzCenter, bool hasGap) {
      if (!hasGap || b.gateGapMeters <= 0.5) {
        out.add(makeObb(0, lzCenter, hw, tA * 0.5));
        return;
      }
      final gap = b.gateGapMeters.clamp(1.0, math.max(1.0, b.widthMeters - 4));
      final wingW = (b.widthMeters - gap) * 0.5;
      if (wingW > 0.4) {
        out
          ..add(makeObb(-hw + wingW * 0.5, lzCenter, wingW * 0.5, tA * 0.5))
          ..add(makeObb(hw - wingW * 0.5, lzCenter, wingW * 0.5, tA * 0.5));
      }
    }

    void addVertArm(double lxCenter, bool hasGap) {
      if (!hasGap || b.gateGapMeters <= 0.5) {
        out.add(makeObb(lxCenter, 0, tB * 0.5, innerH * 0.5));
        return;
      }
      final gap = b.gateGapMeters.clamp(1.0, math.max(1.0, innerH - 1.0));
      final wingH = (innerH - gap) * 0.5;
      if (wingH > 0.4) {
        out
          ..add(
            makeObb(
              lxCenter,
              innerH * 0.5 - wingH * 0.5,
              tB * 0.5,
              wingH * 0.5,
            ),
          )
          ..add(
            makeObb(
              lxCenter,
              -innerH * 0.5 + wingH * 0.5,
              tB * 0.5,
              wingH * 0.5,
            ),
          );
      }
    }

    addHorizArm(hd - tA * 0.5, b.gateSide == Tsuma2dOrientation.north);
    addHorizArm(-hd + tA * 0.5, b.gateSide == Tsuma2dOrientation.south);
    addVertArm(-hw + tB * 0.5, b.gateSide == Tsuma2dOrientation.west);
    addVertArm(hw - tB * 0.5, b.gateSide == Tsuma2dOrientation.east);
    return out;
  }

  static List<({double x, double z})> obbCorners(Tsuma2dObb o) {
    final c = math.cos(o.yaw);
    final s = math.sin(o.yaw);
    return [
      for (final pt in [
        (-o.hw, -o.hd),
        (o.hw, -o.hd),
        (o.hw, o.hd),
        (-o.hw, o.hd),
      ])
        (x: o.cx + pt.$1 * c + pt.$2 * s, z: o.cz - pt.$1 * s + pt.$2 * c),
    ];
  }

  static double obbPenetrationMeters(Tsuma2dObb a, Tsuma2dObb b) {
    final p1 = obbCorners(a);
    final p2 = obbCorners(b);
    final axes = <({double x, double z})>[];
    for (final p in [p1, p2]) {
      for (var i = 0; i < 2; i++) {
        final dx = p[i + 1].x - p[i].x;
        final dz = p[i + 1].z - p[i].z;
        final len = math.sqrt(dx * dx + dz * dz);
        if (len > 1e-6) {
          axes.add((x: -dz / len, z: dx / len));
        }
      }
    }
    var minPen = double.infinity;
    for (final ax in axes) {
      var min1 = double.infinity;
      var max1 = -double.infinity;
      for (final p in p1) {
        final proj = p.x * ax.x + p.z * ax.z;
        if (proj < min1) min1 = proj;
        if (proj > max1) max1 = proj;
      }
      var min2 = double.infinity;
      var max2 = -double.infinity;
      for (final p in p2) {
        final proj = p.x * ax.x + p.z * ax.z;
        if (proj < min2) min2 = proj;
        if (proj > max2) max2 = proj;
      }
      final ov = math.min(max1, max2) - math.max(min1, min2);
      if (ov <= 0.02) return 0;
      if (ov < minPen) minPen = ov;
    }
    return minPen.isFinite ? minPen : 0;
  }

  static List<double> findSelfOverlaps(
    Tsuma2dBuilding b, {
    double thresholdMeters = 0.05,
  }) {
    final obbs = decomposeBuilding(b);
    final res = <double>[];
    for (var i = 0; i < obbs.length; i++) {
      for (var j = i + 1; j < obbs.length; j++) {
        final pen = obbPenetrationMeters(obbs[i], obbs[j]);
        if (pen > thresholdMeters) res.add(pen);
      }
    }
    return res;
  }

  static List<Tsuma2dOverlapIssue> findOverlaps(
    List<Tsuma2dBuilding> buildings, {
    double thresholdMeters = 0.20,
    Set<String>? onlyQuadrants,
  }) {
    final active = [
      for (final b in buildings)
        if (b.kind != Tsuma2dBuildingKind.pond &&
            b.kind != Tsuma2dBuildingKind.skybridge)
          (b: b, obbs: decomposeBuilding(b)),
    ];

    final issues = <Tsuma2dOverlapIssue>[];
    for (var i = 0; i < active.length; i++) {
      final a = active[i];
      for (var j = i + 1; j < active.length; j++) {
        final b = active[j];
        if (a.b.id == b.b.id) continue;
        if (onlyQuadrants != null &&
            !onlyQuadrants.contains(a.b.quadrant) &&
            !onlyQuadrants.contains(b.b.quadrant)) {
          continue;
        }
        var maxPen = 0.0;
        for (final oa in a.obbs) {
          for (final ob in b.obbs) {
            final distSq =
                (oa.cx - ob.cx) * (oa.cx - ob.cx) +
                (oa.cz - ob.cz) * (oa.cz - ob.cz);
            final maxR =
                math.sqrt(oa.hw * oa.hw + oa.hd * oa.hd) +
                math.sqrt(ob.hw * ob.hw + ob.hd * ob.hd);
            if (distSq > maxR * maxR + 1.0) continue;
            final pen = obbPenetrationMeters(oa, ob);
            if (pen > maxPen) maxPen = pen;
          }
        }
        if (maxPen > thresholdMeters) {
          issues.add((
            buildingA: a.b.id,
            buildingB: b.b.id,
            districtA: a.b.district,
            districtB: b.b.district,
            penetrationMeters: maxPen,
          ));
        }
      }
    }
    issues.sort((x, y) => y.penetrationMeters.compareTo(x.penetrationMeters));
    return issues;
  }

  static List<Tsuma2dWaterIssue> findWaterEncroachments(
    List<Tsuma2dBuilding> buildings, {
    double maxDepthIntoWater = 0.65,
    Set<String>? onlyQuadrants,
  }) {
    final issues = <Tsuma2dWaterIssue>[];
    for (final b in buildings) {
      if (b.kind == Tsuma2dBuildingKind.pond ||
          b.kind == Tsuma2dBuildingKind.skybridge ||
          b.allowWaterOverhang) {
        continue;
      }
      if (onlyQuadrants != null && !onlyQuadrants.contains(b.quadrant)) {
        continue;
      }
      var worst = 0.0;
      for (final o in decomposeBuilding(b)) {
        for (final pt in [...obbCorners(o), (x: o.cx, z: o.cz)]) {
          final sd = TsumaMapData.sampleWaterField(pt.x, pt.z).signedDist;
          if (sd < worst) worst = sd;
        }
      }
      if (worst < -maxDepthIntoWater) {
        issues.add((
          buildingId: b.id,
          district: b.district,
          minSignedDist: worst,
        ));
      }
    }
    issues.sort((x, y) => x.minSignedDist.compareTo(y.minSignedDist));
    return issues;
  }

  static List<({String wallId, double minSignedDist})>
  findWallWaterEncroachments(
    List<Tsuma2dWallRun> walls, {
    double maxDepthIntoWater = 0.25,
  }) {
    final issues = <({String wallId, double minSignedDist})>[];
    for (final w in walls) {
      if (w.isStoneSeawall) continue;
      var worst = double.infinity;
      for (var i = 0; i < w.pointsUV.length - 1; i++) {
        final x0 = TsumaMapData.mapUToX(w.pointsUV[i].$1);
        final z0 = TsumaMapData.mapVToZ(w.pointsUV[i].$2);
        final x1 = TsumaMapData.mapUToX(w.pointsUV[i + 1].$1);
        final z1 = TsumaMapData.mapVToZ(w.pointsUV[i + 1].$2);
        final len = math.sqrt((x1 - x0) * (x1 - x0) + (z1 - z0) * (z1 - z0));
        final steps = math.max(1, (len / 2.0).ceil());
        for (var s = 0; s <= steps; s++) {
          final t = s / steps;
          final x = x0 + (x1 - x0) * t;
          final z = z0 + (z1 - z0) * t;
          final sd = TsumaMapData.sampleWaterField(x, z).signedDist;
          if (sd < worst) worst = sd;
        }
      }
      if (worst < -maxDepthIntoWater) {
        issues.add((wallId: w.id, minSignedDist: worst));
      }
    }
    return issues;
  }
}
