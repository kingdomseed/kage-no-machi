import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/tsuma_building_architecture.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:material_ui/material_ui.dart';

typedef _Pt2 = ({double x, double z});
typedef _Pt3 = ({double x, double y, double z});

/// High-craft 2D isometric Sea Chart renderer for Tsuma's exterior
/// architecture, floor-by-floor interior cutaways (zero furniture), and
/// compound courtyards.
abstract final class TsumaBuildingDetailRenderer {
  static const Color _pocheFill = Color(0xFF2C2620);
  static const Color _tatamiFill = Color(0xFFDAD0AC);
  static const Color _tatamiHeri = Color(0xFF394652);
  static const Color _cedarFloorLit = Color(0xFFC4A074);
  static const Color _flagstoneLit = Color(0xFFB5AD9C);
  static const Color _domaEarthLit = Color(0xFFA99B80);
  static const Color _shojiPaper = Color(0xFFF6F1E2);

  static _Pt2 _toWorld(
    double cx,
    double cz,
    double lx,
    double lz,
    double c,
    double s,
  ) => (x: cx + lx * c + lz * s, z: cz - lx * s + lz * c);

  static Color _litFace(
    _Pt3 a,
    _Pt3 b,
    _Pt3 c,
    double outX,
    double outY,
    double outZ,
    Color lit,
    Color shade, {
    double threshold = 0.28,
    double sunX = 0.5396,
    double sunZ = 0.6096,
  }) {
    final ux = b.x - a.x;
    final uy = b.y - a.y;
    final uz = b.z - a.z;
    final vx = c.x - a.x;
    final vy = c.y - a.y;
    final vz = c.z - a.z;
    var nx = uy * vz - uz * vy;
    var ny = uz * vx - ux * vz;
    var nz = ux * vy - uy * vx;
    if (nx * outX + ny * outY + nz * outZ < 0) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    final norm = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (norm < 1e-6) return lit;
    final dot = (nx * sunX + ny * 0.5796 + nz * sunZ) / norm;
    return dot >= threshold ? lit : shade;
  }

  static void _drawPoly3(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<_Pt3> pts,
    Color fill, {
    double? strokeWidth,
    Color strokeColor = CartographicPalette.inkDark,
  }) {
    if (pts.length < 3) return;
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final p = camera.project(pts[i].x, pts[i].y, pts[i].z, viewport);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = fill);
    if (strokeWidth != null && strokeWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  static void _drawLine3(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    _Pt3 a,
    _Pt3 b,
    Color color,
    double width,
  ) {
    final pa = camera.project(a.x, a.y, a.z, viewport);
    final pb = camera.project(b.x, b.y, b.z, viewport);
    canvas.drawLine(
      pa,
      pb,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  // =========================================================================
  // 1. Compound Courtyards, Walkways & Gardens
  // =========================================================================
  /// Smooths walkway control points with a centripetal Catmull-Rom spline
  /// (`alpha = 0.5`) and resamples along arc length at uniform meter spacing.
  static List<_Pt2> _sampleSmoothSpline(List<_Pt2> ctrl, double spacingMeters) {
    if (ctrl.length < 2) return ctrl;
    final dense = <_Pt2>[];
    if (ctrl.length == 2) {
      final a = ctrl.first;
      final b = ctrl.last;
      final d = math.sqrt(
        (b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z),
      );
      final steps = math.max<int>(
        2,
        (d / math.max<double>(0.4, spacingMeters * 0.5)).ceil(),
      );
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        dense.add((x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t));
      }
    } else {
      final ext = <_Pt2>[
        (x: 2 * ctrl[0].x - ctrl[1].x, z: 2 * ctrl[0].z - ctrl[1].z),
        ...ctrl,
        (
          x: 2 * ctrl.last.x - ctrl[ctrl.length - 2].x,
          z: 2 * ctrl.last.z - ctrl[ctrl.length - 2].z,
        ),
      ];
      _Pt2 lerpP(_Pt2 a, _Pt2 b, double t) =>
          (x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t);
      double knotDelta(_Pt2 a, _Pt2 b) {
        final d = math.sqrt(
          (b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z),
        );
        return math.max<double>(1e-4, math.sqrt(d));
      }

      for (var i = 1; i < ext.length - 2; i++) {
        final p0 = ext[i - 1];
        final p1 = ext[i];
        final p2 = ext[i + 1];
        final p3 = ext[i + 2];
        const t0 = 0.0;
        final t1 = t0 + knotDelta(p0, p1);
        final t2 = t1 + knotDelta(p1, p2);
        final t3 = t2 + knotDelta(p2, p3);
        const subSteps = 12;
        for (var s = 0; s < subSteps; s++) {
          final t = t1 + (t2 - t1) * (s / subSteps);
          final a1 = lerpP(p0, p1, (t - t0) / (t1 - t0));
          final a2 = lerpP(p1, p2, (t - t1) / (t2 - t1));
          final a3 = lerpP(p2, p3, (t - t2) / (t3 - t2));
          final b1 = lerpP(a1, a2, (t - t0) / (t2 - t0));
          final b2 = lerpP(a2, a3, (t - t1) / (t3 - t1));
          dense.add(lerpP(b1, b2, (t - t1) / (t2 - t1)));
        }
      }
      dense.add(ctrl.last);
    }

    final cum = <double>[0];
    for (var i = 1; i < dense.length; i++) {
      final dx = dense[i].x - dense[i - 1].x;
      final dz = dense[i].z - dense[i - 1].z;
      cum.add(cum.last + math.sqrt(dx * dx + dz * dz));
    }
    final total = cum.last;
    if (total < 1e-3) return [ctrl.first, ctrl.last];
    final count = math.max<int>(2, (total / spacingMeters).round());
    final out = <_Pt2>[];
    var cursor = 0;
    for (var i = 0; i <= count; i++) {
      final target = total * (i / count);
      while (cursor < cum.length - 2 && cum[cursor + 1] < target) {
        cursor++;
      }
      final segLen = cum[cursor + 1] - cum[cursor];
      final f = segLen <= 1e-6
          ? 0.0
          : ((target - cum[cursor]) / segLen).clamp(0.0, 1.0);
      out.add((
        x: dense[cursor].x + (dense[cursor + 1].x - dense[cursor].x) * f,
        z: dense[cursor].z + (dense[cursor + 1].z - dense[cursor].z) * f,
      ));
    }
    return out;
  }

  static void drawCompoundYards(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    final strokeW = (0.26 * camera.zoom).clamp(0.75, 1.35);
    for (final yard in TsumaArchitectureRegistry.compoundYards) {
      if (yard.boundaryUV.length < 3) continue;
      final poly = <Offset>[];
      var minX = double.infinity;
      var maxX = -double.infinity;
      var minY = double.infinity;
      var maxY = -double.infinity;
      for (final uv in yard.boundaryUV) {
        final wx = TsumaMapData.mapUToX(uv.$1);
        final wz = TsumaMapData.mapVToZ(uv.$2);
        final sp = camera.project(wx, 0, wz, viewport);
        poly.add(sp);
        if (sp.dx < minX) minX = sp.dx;
        if (sp.dx > maxX) maxX = sp.dx;
        if (sp.dy < minY) minY = sp.dy;
        if (sp.dy > maxY) maxY = sp.dy;
      }
      if (maxX < -80 ||
          minX > viewport.width + 80 ||
          maxY < -80 ||
          minY > viewport.height + 80) {
        continue;
      }

      final path = Path()..moveTo(poly.first.dx, poly.first.dy);
      for (var i = 1; i < poly.length; i++) {
        path.lineTo(poly[i].dx, poly[i].dy);
      }
      path.close();

      final fill = switch (yard.groundKind) {
        TsumaYardGroundKind.rakedGravel => const Color(0xAAE2D8BC),
        TsumaYardGroundKind.whiteShirakawaGravel => const Color(0xBBEDE5CE),
        TsumaYardGroundKind.packedEarth => const Color(0x96D1C4A4),
        TsumaYardGroundKind.mossTurf => const Color(0xA6B8C594),
      };
      canvas.drawPath(path, Paint()..color = fill);
      if (yard.hasStoneCurb) {
        canvas.drawPath(
          path,
          Paint()
            ..color = CartographicPalette.inkDark.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeW * 0.85,
        );
      }

      // Subtle karesansui gravel rake lines for formal raked courts.
      if (yard.groundKind == TsumaYardGroundKind.rakedGravel ||
          yard.groundKind == TsumaYardGroundKind.whiteShirakawaGravel) {
        final u0 = yard.boundaryUV[0];
        final u1 = yard.boundaryUV[1];
        final u2 = yard.boundaryUV[2];
        final u3 = yard.boundaryUV[3];
        final rakePaint = Paint()
          ..color = const Color(0x28574C3A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (0.18 * camera.zoom).clamp(0.55, 1.0);
        for (var i = 1; i <= 7; i++) {
          final t = i / 8.0;
          final ax = TsumaMapData.mapUToX(u0.$1 + (u3.$1 - u0.$1) * t);
          final az = TsumaMapData.mapVToZ(u0.$2 + (u3.$2 - u0.$2) * t);
          final bx = TsumaMapData.mapUToX(u1.$1 + (u2.$1 - u1.$1) * t);
          final bz = TsumaMapData.mapVToZ(u1.$2 + (u2.$2 - u1.$2) * t);
          canvas.drawLine(
            camera.project(ax, 0, az, viewport),
            camera.project(bx, 0, bz, viewport),
            rakePaint,
          );
        }
      }

      // Curved dressed nobedan flagstones or smooth tobi-ishi stepping stones.
      for (final walk in yard.walkways) {
        if (walk.pointsUV.length < 2) continue;
        final wPts = [
          for (final uv in walk.pointsUV)
            (x: TsumaMapData.mapUToX(uv.$1), z: TsumaMapData.mapVToZ(uv.$2)),
        ];
        final hw = walk.widthMeters * 0.5;

        if (walk.isSteppingStones) {
          final pts = _sampleSmoothSpline(wPts, 1.75);
          for (var i = 0; i < pts.length; i++) {
            final prev = pts[math.max(0, i - 1)];
            final next = pts[math.min(pts.length - 1, i + 1)];
            final dx = next.x - prev.x;
            final dz = next.z - prev.z;
            final len = math.max<double>(1e-4, math.sqrt(dx * dx + dz * dz));
            final tx = dx / len;
            final tz = dz / len;
            final nx = -tz;
            final nz = tx;
            final gait = i.isEven ? 0.24 : -0.24;
            final cxStone = pts[i].x + nx * gait;
            final czStone = pts[i].z + nz * gait;
            final radA = hw * (0.68 + ((i * 37) % 19) * 0.012);
            final radB = hw * (0.52 + ((i * 53) % 17) * 0.011);
            final stonePoly = <_Pt3>[];
            for (var v = 0; v < 7; v++) {
              final ang = (v / 7.0) * math.pi * 2.0 + (i.isEven ? 0.2 : -0.2);
              final wobble = 0.86 + (((i * 17 + v * 29) % 11) / 40.0);
              final lAlong = math.cos(ang) * radA * wobble;
              final lCross = math.sin(ang) * radB * wobble;
              stonePoly.add((
                x: cxStone + tx * lAlong + nx * lCross,
                y: 0.04,
                z: czStone + tz * lAlong + nz * lCross,
              ));
            }
            _drawPoly3(
              canvas,
              viewport,
              camera,
              stonePoly,
              CartographicPalette.quayStone,
              strokeWidth: strokeW * 0.62,
              strokeColor: CartographicPalette.inkDark.withValues(alpha: 0.45),
            );
          }
        } else {
          final pts = _sampleSmoothSpline(wPts, 0.65);
          if (pts.length < 2) continue;
          final leftEdge = <_Pt2>[];
          final rightEdge = <_Pt2>[];
          final normals = <_Pt2>[];
          for (var i = 0; i < pts.length; i++) {
            final prev = pts[math.max(0, i - 1)];
            final next = pts[math.min(pts.length - 1, i + 1)];
            final dx = next.x - prev.x;
            final dz = next.z - prev.z;
            final len = math.max<double>(1e-4, math.sqrt(dx * dx + dz * dz));
            final nx = -dz / len;
            final nz = dx / len;
            normals.add((x: nx, z: nz));
            leftEdge.add((x: pts[i].x - nx * hw, z: pts[i].z - nz * hw));
            rightEdge.add((x: pts[i].x + nx * hw, z: pts[i].z + nz * hw));
          }

          final ribbonPath = Path();
          final pFirst = camera.project(
            leftEdge.first.x,
            0.03,
            leftEdge.first.z,
            viewport,
          );
          ribbonPath.moveTo(pFirst.dx, pFirst.dy);
          for (var i = 1; i < leftEdge.length; i++) {
            final p = camera.project(
              leftEdge[i].x,
              0.03,
              leftEdge[i].z,
              viewport,
            );
            ribbonPath.lineTo(p.dx, p.dy);
          }
          for (var i = rightEdge.length - 1; i >= 0; i--) {
            final p = camera.project(
              rightEdge[i].x,
              0.03,
              rightEdge[i].z,
              viewport,
            );
            ribbonPath.lineTo(p.dx, p.dy);
          }
          ribbonPath.close();

          canvas
            ..drawPath(
              ribbonPath,
              Paint()..color = CartographicPalette.plazaStone,
            )
            ..drawPath(
              ribbonPath,
              Paint()
                ..color = CartographicPalette.inkDark.withValues(alpha: 0.44)
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeW * 0.65
                ..strokeJoin = StrokeJoin.round,
            );

          // Subtle inner cut stone curb borders along +/- 0.84*hw.
          final curbPaint = Paint()
            ..color = CartographicPalette.inkDark.withValues(alpha: 0.18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeW * 0.45
            ..strokeJoin = StrokeJoin.round;
          for (final sideSign in const [-0.84, 0.84]) {
            final curbPath = Path();
            for (var i = 0; i < pts.length; i++) {
              final cx = pts[i].x + normals[i].x * hw * sideSign;
              final cz = pts[i].z + normals[i].z * hw * sideSign;
              final sp = camera.project(cx, 0.035, cz, viewport);
              if (i == 0) {
                curbPath.moveTo(sp.dx, sp.dy);
              } else {
                curbPath.lineTo(sp.dx, sp.dy);
              }
            }
            canvas.drawPath(curbPath, curbPaint);
          }

          // Smooth radial stone seams every ~1.85 m + staggered centerlines.
          var accDist = 0.0;
          var nextSeamDist = 1.85;
          var lastSeamIdx = 0;
          var seamIdx = 0;
          for (var i = 1; i < pts.length - 1; i++) {
            final dx = pts[i].x - pts[i - 1].x;
            final dz = pts[i].z - pts[i - 1].z;
            accDist += math.sqrt(dx * dx + dz * dz);
            if (accDist >= nextSeamDist) {
              _drawLine3(
                canvas,
                viewport,
                camera,
                (x: leftEdge[i].x, y: 0.04, z: leftEdge[i].z),
                (x: rightEdge[i].x, y: 0.04, z: rightEdge[i].z),
                CartographicPalette.inkDark.withValues(alpha: 0.28),
                strokeW * 0.52,
              );
              if (i - lastSeamIdx >= 2) {
                final longFrac = seamIdx.isEven ? 0.16 : -0.16;
                final stPath = Path();
                for (var k = lastSeamIdx; k <= i; k++) {
                  final jx = pts[k].x + normals[k].x * hw * longFrac;
                  final jz = pts[k].z + normals[k].z * hw * longFrac;
                  final sp = camera.project(jx, 0.04, jz, viewport);
                  if (k == lastSeamIdx) {
                    stPath.moveTo(sp.dx, sp.dy);
                  } else {
                    stPath.lineTo(sp.dx, sp.dy);
                  }
                }
                canvas.drawPath(
                  stPath,
                  Paint()
                    ..color = CartographicPalette.inkDark.withValues(
                      alpha: 0.22,
                    )
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = strokeW * 0.45,
                );
              }
              lastSeamIdx = i;
              seamIdx++;
              nextSeamDist += 1.85;
            }
          }
        }
      }
    }
  }

  // =========================================================================
  // 2. Entry Points for Single Buildings & Mitered L/U/T Wings
  // =========================================================================
  static void drawDetailedBuilding(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    TsumaBuildingArchitecture arch,
    double cx,
    double baseY,
    double cz,
    double strokeW, {
    bool showInterior = false,
  }) {
    if (b.id == 'kakita_koi_pond') {
      _drawRectangularStonePond(
        canvas,
        viewport,
        camera,
        b,
        cx,
        baseY,
        cz,
        strokeW,
      );
      return;
    }
    if (b.id == 'magistrate_garden_fountain') {
      _drawCircularStoneFountain(
        canvas,
        viewport,
        camera,
        b,
        cx,
        baseY,
        cz,
        strokeW,
      );
      return;
    }
    if (b.id == 'magistrate_garden_pav' || b.circular) {
      _drawOctagonalAzumaya(
        canvas,
        viewport,
        camera,
        b,
        arch,
        cx,
        baseY,
        cz,
        strokeW,
        showInterior: showInterior,
      );
      return;
    }

    final c = math.cos(b.yawRadians);
    final s = math.sin(b.yawRadians);
    final groundTier = arch.tiers.first;

    _drawPlinthAndExteriorStairs(
      canvas,
      viewport,
      camera,
      arch.plinth,
      arch.exteriorStairs,
      groundTier.widthMeters,
      groundTier.depthMeters,
      cx,
      baseY,
      cz,
      c,
      s,
      strokeW,
    );

    final slabY = baseY + arch.plinth.heightMeters;
    if (showInterior && groundTier.interior != null) {
      _drawStoryInteriorCutaway(
        canvas,
        viewport,
        camera,
        groundTier,
        groundTier.interior!,
        cx,
        slabY,
        cz,
        c,
        s,
        strokeW,
      );
      return;
    }

    var curY = slabY;
    for (var ti = 0; ti < arch.tiers.length; ti++) {
      final tier = arch.tiers[ti];
      _drawTierEngawas(
        canvas,
        viewport,
        camera,
        tier,
        cx,
        curY,
        cz,
        c,
        s,
        strokeW,
      );
      _drawTierWallsAndBays(
        canvas,
        viewport,
        camera,
        tier,
        cx,
        curY,
        cz,
        c,
        s,
        strokeW,
      );

      final roofBaseY = curY + tier.wallHeightMeters;
      final nextTier = ti + 1 < arch.tiers.length ? arch.tiers[ti + 1] : null;
      _drawTierRoof(
        canvas,
        viewport,
        camera,
        tier,
        nextTier,
        cx,
        roofBaseY,
        cz,
        c,
        s,
        strokeW,
      );
      curY = roofBaseY + tier.roof.riseMeters;
    }
  }

  static void drawDetailedMiteredWing(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    TsumaBuildingArchitecture arch,
    ({double x, double z}) outerA,
    ({double x, double z}) outerB,
    ({double x, double z}) innerB,
    ({double x, double z}) innerA,
    ({double x, double z}) eOuterA,
    ({double x, double z}) eOuterB,
    ({double x, double z}) eInnerB,
    ({double x, double z}) eInnerA,
    ({double x, double z}) ridgeA,
    ({double x, double z}) ridgeB,
    double baseY,
    double strokeW, {
    required bool drawOuter,
    required bool drawEndB,
    required bool drawInner,
    required bool drawEndA,
    required bool capEndA,
    required bool capEndB,
    bool showInterior = false,
  }) {
    final tier = arch.tiers.first;
    final pts = [outerA, outerB, innerB, innerA];
    final wallFlags = [drawOuter, drawEndB, drawInner, drawEndA];
    final plinthH = arch.plinth.heightMeters;
    final slabY = baseY + plinthH;
    final refX = (outerA.x + outerB.x + innerB.x + innerA.x) * 0.25;
    final refZ = (outerA.z + outerB.z + innerB.z + innerA.z) * 0.25;

    // 1. Stone plinth prism under wing.
    _drawSimpleQuadPrism(
      canvas,
      viewport,
      camera,
      pts,
      baseY,
      slabY,
      Color(arch.plinth.stoneColor),
      Color.lerp(Color(arch.plinth.stoneColor), const Color(0xFF2B241D), 0.25)!,
      strokeW * 0.85,
      refX,
      refZ,
      faceMask: wallFlags,
    );

    if (showInterior) {
      // High-craft zero-furniture wing cutaway: courtyard cedar irikawa,
      // dressed stone doma entry bay, woven tatami bays, 3D fusuma dividers,
      // and anchored corridor timber posts.
      _Pt2 lerp2(_Pt2 a, _Pt2 b, double t) =>
          (x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t);
      _Pt3 wPt(double sFrac, double cFrac, double y) {
        final inP = lerp2(innerA, innerB, sFrac);
        final outP = lerp2(outerA, outerB, sFrac);
        final p = lerp2(inP, outP, cFrac);
        return (x: p.x, y: y, z: p.z);
      }

      final wingLen = math.max<double>(
        4,
        math.sqrt(
          (innerB.x - innerA.x) * (innerB.x - innerA.x) +
              (innerB.z - innerA.z) * (innerB.z - innerA.z),
        ),
      );
      final roomCount = (wingLen / 6.8).round().clamp(2, 6);
      const corrFrac = 0.28;

      // 1. Continuous courtyard-side polished cedar irikawa corridor.
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          wPt(0.02, 0.02, slabY + 0.02),
          wPt(0.98, 0.02, slabY + 0.02),
          wPt(0.98, corrFrac, slabY + 0.02),
          wPt(0.02, corrFrac, slabY + 0.02),
        ],
        _cedarFloorLit,
        strokeWidth: strokeW * 0.48,
      );
      if (camera.zoom >= 1.2) {
        for (final cf in const [0.09, 0.16, 0.23]) {
          _drawLine3(
            canvas,
            viewport,
            camera,
            wPt(0.03, cf, slabY + 0.03),
            wPt(0.97, cf, slabY + 0.03),
            CartographicPalette.pierTimberShade.withValues(alpha: 0.35),
            strokeW * 0.48,
          );
        }
      }

      // 2. Room bays (end entry doma stone or woven tatami grid).
      for (var r = 0; r < roomCount; r++) {
        final s0 = 0.02 + 0.96 * (r / roomCount);
        final s1 = 0.02 + 0.96 * ((r + 1) / roomCount);
        final isEntryDoma =
            (r == 0 && capEndA) || (r == roomCount - 1 && !capEndA && capEndB);
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            wPt(s0, corrFrac, slabY + 0.03),
            wPt(s1, corrFrac, slabY + 0.03),
            wPt(s1, 0.98, slabY + 0.03),
            wPt(s0, 0.98, slabY + 0.03),
          ],
          isEntryDoma ? _flagstoneLit : _tatamiFill,
          strokeWidth: strokeW * 0.55,
          strokeColor: isEntryDoma ? CartographicPalette.inkDark : _tatamiHeri,
        );
        if (!isEntryDoma && camera.zoom >= 1.15) {
          final roomLen = wingLen * ((s1 - s0) / 0.96);
          final matsAlong = math.max<int>(2, (roomLen / 1.8).round());
          for (var mi = 1; mi < matsAlong; mi++) {
            final ms = s0 + (s1 - s0) * (mi / matsAlong);
            _drawLine3(
              canvas,
              viewport,
              camera,
              wPt(ms, corrFrac, slabY + 0.04),
              wPt(ms, 0.98, slabY + 0.04),
              _tatamiHeri.withValues(alpha: 0.72),
              strokeW * 0.55,
            );
          }
          _drawLine3(
            canvas,
            viewport,
            camera,
            wPt(s0, (corrFrac + 0.98) * 0.5, slabY + 0.04),
            wPt(s1, (corrFrac + 0.98) * 0.5, slabY + 0.04),
            _tatamiHeri.withValues(alpha: 0.72),
            strokeW * 0.55,
          );
        }
      }

      // Dark shikii threshold line between irikawa corridor and tatami rooms.
      _drawLine3(
        canvas,
        viewport,
        camera,
        wPt(0.02, corrFrac, slabY + 0.05),
        wPt(0.98, corrFrac, slabY + 0.05),
        CartographicPalette.inkDark,
        strokeW * 1.15,
      );

      // 3. Camera-yaw-aware perimeter walls + doorway threshold + poché.
      final cutWallEntries = <({int i, double depth, double cutH})>[];
      final camDir = camera.depthKey(refX, refZ);
      for (var i = 0; i < 4; i++) {
        if (!wallFlags[i]) continue;
        final j = (i + 1) % 4;
        final mx = (pts[i].x + pts[j].x) * 0.5;
        final mz = (pts[i].z + pts[j].z) * 0.5;
        final d = camera.depthKey(mx, mz);
        final isFarWall = d >= camDir;
        cutWallEntries.add((i: i, depth: d, cutH: isFarWall ? 1.45 : 0.40));
      }
      cutWallEntries.sort((a, b) => b.depth.compareTo(a.depth));

      void drawWingCutWall(({int i, double depth, double cutH}) e) {
        final pa = pts[e.i];
        final pb = pts[(e.i + 1) % 4];
        final edgeX = pb.x - pa.x;
        final edgeZ = pb.z - pa.z;
        final elen = math.max<double>(
          1e-4,
          math.sqrt(edgeX * edgeX + edgeZ * edgeZ),
        );
        final inX = refX - (pa.x + pb.x) * 0.5;
        final inZ = refZ - (pa.z + pb.z) * 0.5;
        final nx = -edgeZ / elen;
        final nz = edgeX / elen;
        final sign = (nx * inX + nz * inZ) >= 0 ? 1.0 : -1.0;
        final px = nx * sign * 0.30;
        final pz = nz * sign * 0.30;
        final p0 = (x: pa.x, y: slabY, z: pa.z);
        final p1 = (x: pb.x, y: slabY, z: pb.z);
        final p2 = (x: pb.x, y: slabY + e.cutH, z: pb.z);
        final p3 = (x: pa.x, y: slabY + e.cutH, z: pa.z);
        final in0 = (x: pa.x + px, y: slabY, z: pa.z + pz);
        final in1 = (x: pb.x + px, y: slabY, z: pb.z + pz);
        final in2 = (x: pb.x + px, y: slabY + e.cutH, z: pb.z + pz);
        final in3 = (x: pa.x + px, y: slabY + e.cutH, z: pa.z + pz);
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [p0, p1, p2, p3],
          _litFace(
            p0,
            p1,
            p2,
            -nx * sign,
            0,
            -nz * sign,
            CartographicPalette.plasterLit,
            CartographicPalette.plasterShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: strokeW * 0.72,
        );
        if (e.cutH > 1.0) {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [in0, in1, in2, in3],
            CartographicPalette.plasterShade,
            strokeWidth: strokeW * 0.65,
          );
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [p0, in0, in3, p3],
            _pocheFill,
            strokeWidth: strokeW * 0.6,
            strokeColor: _pocheFill,
          );
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [p1, in1, in2, p2],
            _pocheFill,
            strokeWidth: strokeW * 0.6,
            strokeColor: _pocheFill,
          );
        }
        if (e.i == 2) {
          // Courtyard inner wall with central entry threshold break.
          for (final seg in const [(0.0, 0.42), (0.58, 1.0)]) {
            final q3 = (
              x: p3.x + (p2.x - p3.x) * seg.$1,
              y: slabY + e.cutH,
              z: p3.z + (p2.z - p3.z) * seg.$1,
            );
            final q2 = (
              x: p3.x + (p2.x - p3.x) * seg.$2,
              y: slabY + e.cutH,
              z: p3.z + (p2.z - p3.z) * seg.$2,
            );
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [
                q3,
                q2,
                (x: q2.x + px, y: slabY + e.cutH, z: q2.z + pz),
                (x: q3.x + px, y: slabY + e.cutH, z: q3.z + pz),
              ],
              _pocheFill,
              strokeWidth: strokeW * 0.65,
            );
          }
          final d0 = (
            x: p0.x + (p1.x - p0.x) * 0.42,
            y: slabY + 0.05,
            z: p0.z + (p1.z - p0.z) * 0.42,
          );
          final d1 = (
            x: p0.x + (p1.x - p0.x) * 0.58,
            y: slabY + 0.05,
            z: p0.z + (p1.z - p0.z) * 0.58,
          );
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              d0,
              d1,
              (x: d1.x + px, y: slabY + 0.05, z: d1.z + pz),
              (x: d0.x + px, y: slabY + 0.05, z: d0.z + pz),
            ],
            _cedarFloorLit,
            strokeWidth: strokeW * 0.55,
          );
        } else {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [p3, p2, in2, in3],
            _pocheFill,
            strokeWidth: strokeW * 0.65,
          );
        }
      }

      // Draw far walls, then interior fusuma partitions/posts, then near stubs.
      cutWallEntries.where((e) => e.cutH > 1.0).forEach(drawWingCutWall);

      const partH = 1.15;
      for (var r = 1; r < roomCount; r++) {
        final ss = 0.02 + 0.96 * (r / roomCount);
        for (final seg in const [(corrFrac, 0.52), (0.74, 0.98)]) {
          final a0 = wPt(ss, seg.$1, slabY);
          final a1 = wPt(ss, seg.$2, slabY);
          final b1 = wPt(ss, seg.$2, slabY + partH);
          final b0 = wPt(ss, seg.$1, slabY + partH);
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [a0, a1, b1, b0],
            const Color(0xFFE6DEC6),
            strokeWidth: strokeW * 0.68,
          );
          _drawLine3(
            canvas,
            viewport,
            camera,
            b0,
            b1,
            CartographicPalette.pierTimberShade,
            strokeW * 1.4,
          );
        }
        // Anchored 3D cedar column post along the corridor junction line.
        final cp = wPt(ss, corrFrac, slabY);
        const colR = 0.16;
        final colPts = [
          (x: cp.x - colR, z: cp.z - colR),
          (x: cp.x + colR, z: cp.z - colR),
          (x: cp.x + colR, z: cp.z + colR),
          (x: cp.x - colR, z: cp.z + colR),
        ];
        _drawSimpleQuadPrism(
          canvas,
          viewport,
          camera,
          colPts,
          slabY,
          slabY + partH,
          CartographicPalette.pierTimber,
          CartographicPalette.pierTimberShade,
          strokeW * 0.62,
          cp.x,
          cp.z,
        );
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [for (final pt in colPts) (x: pt.x, y: slabY + partH, z: pt.z)],
          _pocheFill,
          strokeWidth: strokeW * 0.55,
        );
      }

      cutWallEntries.where((e) => e.cutH <= 1.0).forEach(drawWingCutWall);
      return;
    }

    // 2. Exterior walls with cedar wainscot, timber posts & koshi/shoji bays.
    final y1 = slabY + tier.wallHeightMeters;
    final bSW = strokeW * 0.74;
    final wainH = tier.wallHeightMeters * tier.wainscotFrac;
    final wallFaces = <({double depth, VoidCallback draw})>[];

    for (var i = 0; i < 4; i++) {
      if (!wallFlags[i]) continue;
      final pa = pts[i];
      final pb = pts[(i + 1) % 4];
      final spA = camera.project(pa.x, slabY, pa.z, viewport);
      final spB = camera.project(pb.x, slabY, pb.z, viewport);
      final spTopA = camera.project(pa.x, y1, pa.z, viewport);
      final cross =
          (spB.dx - spA.dx) * (spTopA.dy - spA.dy) -
          (spB.dy - spA.dy) * (spTopA.dx - spA.dx);
      if (cross >= 0) continue;

      final edgeLen = math.sqrt(
        (pb.x - pa.x) * (pb.x - pa.x) + (pb.z - pa.z) * (pb.z - pa.z),
      );
      final mx = (pa.x + pb.x) * 0.5;
      final mz = (pa.z + pb.z) * 0.5;
      final nx = -(pb.z - pa.z);
      final nz = pb.x - pa.x;
      final outSign = (nx * (mx - refX) + nz * (mz - refZ)) >= 0 ? 1.0 : -1.0;

      wallFaces.add((
        depth: camera.depthKey(mx, mz),
        draw: () {
          final isOuterWall = i == 0;
          final isCourtyard = i == 2;
          final baysCount = (edgeLen / 4.2).round().clamp(1, 8);
          const solidBay = TsumaBaySpec(kind: TsumaBayKind.solidPlaster);
          const mushaBay = TsumaBaySpec(
            kind: TsumaBayKind.mushaMadoVent,
            sillFrac: 0.56,
            barCount: 5,
          );
          const shojiBay = TsumaBaySpec(kind: TsumaBayKind.shojiScreen);
          const koshiBay = TsumaBaySpec(kind: TsumaBayKind.koshiWindow);
          final baySpecs = <TsumaBaySpec>[
            for (var k = 0; k < baysCount; k++)
              if (b.district == 'Town Magistrate Estate' &&
                  isOuterWall &&
                  k.isEven)
                solidBay
              else if (b.district == 'Town Magistrate Estate' && isOuterWall)
                mushaBay
              else if (isCourtyard && k.isOdd)
                shojiBay
              else
                koshiBay,
          ];
          _drawWallElevation(
            canvas: canvas,
            viewport: viewport,
            camera: camera,
            ax: pa.x,
            az: pa.z,
            bx: pb.x,
            bz: pb.z,
            axTop: pa.x,
            azTop: pa.z,
            bxTop: pb.x,
            bzTop: pb.z,
            outX: nx * outSign,
            outZ: nz * outSign,
            yBot: slabY,
            yTop: y1,
            wainscotKind: tier.wainscotKind,
            wainscotH: wainH,
            bays: baySpecs,
            hasIntermediatePosts: true,
            plasterColor: Color(tier.plasterColor),
            timberColor: Color(tier.timberColor),
            bSW: bSW,
          );
        },
      ));
    }
    wallFaces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in wallFaces) {
      f.draw();
    }

    // 3. Mitered slate/cedar roof with kawara tile ribs & pale omune ridge.
    final ridgeY = y1 + tier.roof.riseMeters;
    final roofLit = Color(tier.roof.litColor);
    final roofShade = Color(tier.roof.shadeColor);
    double depth3d(double mx, double my, double mz) =>
        camera.depthKey(mx, mz) * camera.heightScale - my * camera.pitchRatio;

    void drawRoofSlopeWithRibs(
      _Pt3 c0,
      _Pt3 c1,
      _Pt3 r1,
      _Pt3 r0,
      Color col,
      int ribs,
    ) {
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [c0, c1, r1, r0],
        col,
        strokeWidth: strokeW,
      );
      if (camera.zoom < 1.15) return;
      for (var i = 1; i < ribs; i++) {
        final t = i / ribs;
        _drawLine3(
          canvas,
          viewport,
          camera,
          (
            x: c0.x + (c1.x - c0.x) * t,
            y: c0.y + (c1.y - c0.y) * t,
            z: c0.z + (c1.z - c0.z) * t,
          ),
          (
            x: r0.x + (r1.x - r0.x) * t,
            y: r0.y + (r1.y - r0.y) * t,
            z: r0.z + (r1.z - r0.z) * t,
          ),
          CartographicPalette.inkDark.withValues(alpha: 0.30),
          strokeW * 0.52,
        );
      }
    }

    final roofList = <({double depth, VoidCallback draw})>[
      (
        depth: depth3d(
          (eOuterA.x + eOuterB.x + ridgeA.x + ridgeB.x) * 0.25,
          (y1 + ridgeY) * 0.5,
          (eOuterA.z + eOuterB.z + ridgeA.z + ridgeB.z) * 0.25,
        ),
        draw: () {
          final p0 = (x: eOuterA.x, y: y1, z: eOuterA.z);
          final p1 = (x: eOuterB.x, y: y1, z: eOuterB.z);
          final p2 = (x: ridgeB.x, y: ridgeY, z: ridgeB.z);
          final p3 = (x: ridgeA.x, y: ridgeY, z: ridgeA.z);
          final span = math.sqrt(
            (eOuterB.x - eOuterA.x) * (eOuterB.x - eOuterA.x) +
                (eOuterB.z - eOuterA.z) * (eOuterB.z - eOuterA.z),
          );
          drawRoofSlopeWithRibs(
            p0,
            p1,
            p2,
            p3,
            _litFace(
              p0,
              p1,
              p2,
              0,
              1,
              0,
              roofLit,
              roofShade,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            ),
            (span / 1.4).round().clamp(4, 24),
          );
        },
      ),
      (
        depth: depth3d(
          (eInnerB.x + eInnerA.x + ridgeA.x + ridgeB.x) * 0.25,
          (y1 + ridgeY) * 0.5,
          (eInnerB.z + eInnerA.z + ridgeA.z + ridgeB.z) * 0.25,
        ),
        draw: () {
          final p0 = (x: eInnerB.x, y: y1, z: eInnerB.z);
          final p1 = (x: eInnerA.x, y: y1, z: eInnerA.z);
          final p2 = (x: ridgeA.x, y: ridgeY, z: ridgeA.z);
          final p3 = (x: ridgeB.x, y: ridgeY, z: ridgeB.z);
          final span = math.sqrt(
            (eInnerB.x - eInnerA.x) * (eInnerB.x - eInnerA.x) +
                (eInnerB.z - eInnerA.z) * (eInnerB.z - eInnerA.z),
          );
          drawRoofSlopeWithRibs(
            p0,
            p1,
            p2,
            p3,
            _litFace(
              p0,
              p1,
              p2,
              0,
              1,
              0,
              roofLit,
              roofShade,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            ),
            (span / 1.4).round().clamp(4, 24),
          );
        },
      ),
      if (capEndB)
        (
          depth: depth3d(
            (eOuterB.x + eInnerB.x + ridgeB.x) / 3.0,
            (y1 * 2 + ridgeY) / 3.0,
            (eOuterB.z + eInnerB.z + ridgeB.z) / 3.0,
          ),
          draw: () {
            final p0 = (x: eOuterB.x, y: y1, z: eOuterB.z);
            final p1 = (x: eInnerB.x, y: y1, z: eInnerB.z);
            final p2 = (x: ridgeB.x, y: ridgeY, z: ridgeB.z);
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, p2],
              _litFace(
                p0,
                p1,
                p2,
                0,
                1,
                0,
                roofLit,
                roofShade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
          },
        ),
      if (capEndA)
        (
          depth: depth3d(
            (eInnerA.x + eOuterA.x + ridgeA.x) / 3.0,
            (y1 * 2 + ridgeY) / 3.0,
            (eInnerA.z + eOuterA.z + ridgeA.z) / 3.0,
          ),
          draw: () {
            final p0 = (x: eInnerA.x, y: y1, z: eInnerA.z);
            final p1 = (x: eOuterA.x, y: y1, z: eOuterA.z);
            final p2 = (x: ridgeA.x, y: ridgeY, z: ridgeA.z);
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, p2],
              _litFace(
                p0,
                p1,
                p2,
                0,
                1,
                0,
                roofLit,
                roofShade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
          },
        ),
    ]..sort((a, b) => b.depth.compareTo(a.depth));

    for (final r in roofList) {
      r.draw();
    }
    _drawLine3(
      canvas,
      viewport,
      camera,
      (x: ridgeA.x, y: ridgeY, z: ridgeA.z),
      (x: ridgeB.x, y: ridgeY, z: ridgeB.z),
      CartographicPalette.inkDark,
      strokeW * 2.4,
    );
    _drawLine3(
      canvas,
      viewport,
      camera,
      (x: ridgeA.x, y: ridgeY, z: ridgeA.z),
      (x: ridgeB.x, y: ridgeY, z: ridgeB.z),
      CartographicPalette.plasterLit,
      strokeW * 1.25,
    );
  }

  // =========================================================================
  // 3. Plinths, Exterior Stairs & Engawas
  // =========================================================================
  static void _drawPlinthAndExteriorStairs(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaPlinthSpec plinth,
    List<TsumaExteriorStairSpec> stairs,
    double w,
    double d,
    double cx,
    double baseY,
    double cz,
    double c,
    double s,
    double strokeW,
  ) {
    if (plinth.kind == TsumaPlinthKind.none || plinth.heightMeters <= 0.02) {
      return;
    }
    final bSW = strokeW * 0.78;
    final hw = w * 0.5 + plinth.batterMeters;
    final hd = d * 0.5 + plinth.batterMeters;
    final topHW = w * 0.5 + plinth.copingOverhangMeters;
    final topHD = d * 0.5 + plinth.copingOverhangMeters;
    final h = plinth.heightMeters;
    final bot = [
      _toWorld(cx, cz, -hw, -hd, c, s),
      _toWorld(cx, cz, hw, -hd, c, s),
      _toWorld(cx, cz, hw, hd, c, s),
      _toWorld(cx, cz, -hw, hd, c, s),
    ];
    final top = [
      _toWorld(cx, cz, -topHW, -topHD, c, s),
      _toWorld(cx, cz, topHW, -topHD, c, s),
      _toWorld(cx, cz, topHW, topHD, c, s),
      _toWorld(cx, cz, -topHW, topHD, c, s),
    ];
    final stoneLit = Color(plinth.stoneColor);
    final stoneShade = Color.lerp(stoneLit, const Color(0xFF2B241D), 0.28)!;
    final faces = <({int i, double depth, VoidCallback draw})>[];

    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final sb0 = camera.project(bot[i].x, baseY, bot[i].z, viewport);
      final sb1 = camera.project(bot[j].x, baseY, bot[j].z, viewport);
      final st0 = camera.project(top[i].x, baseY + h, top[i].z, viewport);
      final cross =
          (sb1.dx - sb0.dx) * (st0.dy - sb0.dy) -
          (sb1.dy - sb0.dy) * (st0.dx - sb0.dx);
      if (cross >= 0) continue;

      final mx = (bot[i].x + bot[j].x) * 0.5;
      final mz = (bot[i].z + bot[j].z) * 0.5;
      final p0 = (x: bot[i].x, y: baseY, z: bot[i].z);
      final p1 = (x: bot[j].x, y: baseY, z: bot[j].z);
      final p2 = (x: top[j].x, y: baseY + h, z: top[j].z);
      final p3 = (x: top[i].x, y: baseY + h, z: top[i].z);
      faces.add((
        i: i,
        depth: camera.depthKey(mx, mz),
        draw: () {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [p0, p1, p2, p3],
            _litFace(
              p0,
              p1,
              p2,
              mx - cx,
              0,
              mz - cz,
              stoneLit,
              stoneShade,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            ),
            strokeWidth: bSW,
          );
          if (plinth.courses > 1 && camera.zoom >= 1.4) {
            for (var k = 1; k < plinth.courses; k++) {
              final f = k / plinth.courses;
              final ly = baseY + h * f;
              _drawLine3(
                canvas,
                viewport,
                camera,
                (
                  x: p0.x + (p3.x - p0.x) * f,
                  y: ly,
                  z: p0.z + (p3.z - p0.z) * f,
                ),
                (
                  x: p1.x + (p2.x - p1.x) * f,
                  y: ly,
                  z: p1.z + (p2.z - p1.z) * f,
                ),
                CartographicPalette.inkDark.withValues(alpha: 0.40),
                bSW * 0.55,
              );
            }
          }
          if ((plinth.kind == TsumaPlinthKind.coursedIshigaki ||
                  plinth.kind == TsumaPlinthKind.dressedAshlarKidan) &&
              camera.zoom >= 1.8) {
            final edgeLen = math.sqrt(
              (p1.x - p0.x) * (p1.x - p0.x) + (p1.z - p0.z) * (p1.z - p0.z),
            );
            final cols = (edgeLen / 1.45).round().clamp(3, 18);
            final courses = math.max<int>(1, plinth.courses);
            for (var cIdx = 0; cIdx < courses; cIdx++) {
              final f0 = cIdx / courses;
              final f1 = (cIdx + 1) / courses;
              final y0 = baseY + h * f0;
              final y1 = baseY + h * f1;
              final stagger = cIdx.isOdd ? 0.5 : 0.0;
              for (var bIdx = 1; bIdx < cols; bIdx++) {
                final u = ((bIdx + stagger) / cols).clamp(0.05, 0.95);
                final bx0 = p0.x + (p1.x - p0.x) * u;
                final bz0 = p0.z + (p1.z - p0.z) * u;
                final bx1 = p3.x + (p2.x - p3.x) * u;
                final bz1 = p3.z + (p2.z - p3.z) * u;
                _drawLine3(
                  canvas,
                  viewport,
                  camera,
                  (x: bx0 + (bx1 - bx0) * f0, y: y0, z: bz0 + (bz1 - bz0) * f0),
                  (x: bx0 + (bx1 - bx0) * f1, y: y1, z: bz0 + (bz1 - bz0) * f1),
                  CartographicPalette.inkDark.withValues(alpha: 0.34),
                  bSW * 0.5,
                );
              }
            }
          }
        },
      ));
    }
    faces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in faces) {
      f.draw();
    }

    // Draw each exterior stone staircase mapped onto its face.
    for (final st in stairs) {
      _drawExteriorStair(
        canvas,
        viewport,
        camera,
        st,
        hw,
        hd,
        cx,
        baseY,
        cz,
        c,
        s,
        bSW,
      );
    }
  }

  static void _drawExteriorStair(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaExteriorStairSpec st,
    double plinthHW,
    double plinthHD,
    double cx,
    double baseY,
    double cz,
    double c,
    double s,
    double bSW,
  ) {
    final (faceAxisX, faceAxisZ, outX, outZ, anchorDist) = switch (st.face) {
      TsumaCardinalFace.southFront => (1.0, 0.0, 0.0, -1.0, plinthHD),
      TsumaCardinalFace.northRear => (-1.0, 0.0, 0.0, 1.0, plinthHD),
      TsumaCardinalFace.westLeft => (0.0, -1.0, -1.0, 0.0, plinthHW),
      TsumaCardinalFace.eastRight => (0.0, 1.0, 1.0, 0.0, plinthHW),
    };

    _Pt3 localPt(double alongW, double outRun, double yOff) {
      final lx =
          faceAxisX * (st.centerOffsetMeters + alongW) +
          outX * (anchorDist + outRun);
      final lz =
          faceAxisZ * (st.centerOffsetMeters + alongW) +
          outZ * (anchorDist + outRun);
      final wp = _toWorld(cx, cz, lx, lz, c, s);
      return (x: wp.x, y: baseY + yOff, z: wp.z);
    }

    final hw = st.widthMeters * 0.5;
    final runOuter = st.recessedIntoPlinth
        ? st.runDepthMeters * 0.45
        : st.runDepthMeters;
    final runInner = st.recessedIntoPlinth ? -st.runDepthMeters * 0.55 : -0.15;

    final leftSideDepth = camera.depthKey(
      localPt(-hw, runOuter * 0.5, 0).x,
      localPt(-hw, runOuter * 0.5, 0).z,
    );
    final rightSideDepth = camera.depthKey(
      localPt(hw, runOuter * 0.5, 0).x,
      localPt(hw, runOuter * 0.5, 0).z,
    );
    final farSide = leftSideDepth >= rightSideDepth ? -1.0 : 1.0;

    void drawCheek(double sign) {
      if (st.cheekStyle == TsumaStairCheekStyle.none) return;
      final innerS = sign * (hw - 0.30);
      final outerS = sign * hw;
      final c0 = localPt(outerS, runOuter, 0);
      final c1 = localPt(outerS, runInner, 0);
      final c2 = localPt(outerS, runInner, st.riseMeters);
      final c3 = localPt(
        outerS,
        runOuter,
        st.cheekStyle == TsumaStairCheekStyle.slopedStoneCheek
            ? 0.25
            : st.riseMeters * 0.55,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [c0, c1, c2, c3],
        _litFace(
          c0,
          c1,
          c2,
          outX,
          0.3,
          outZ,
          CartographicPalette.quayStone,
          CartographicPalette.quayStoneShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          localPt(innerS, runOuter, c3.y - baseY),
          localPt(innerS, runInner, st.riseMeters),
          c2,
          c3,
        ],
        CartographicPalette.plazaStone,
        strokeWidth: bSW * 0.72,
      );
    }

    drawCheek(farSide);
    final innerW = hw - 0.30;
    final outerFacingCloser =
        camera.depthKey(localPt(0, runOuter, 0).x, localPt(0, runOuter, 0).z) <
        camera.depthKey(localPt(0, runInner, 0).x, localPt(0, runInner, 0).z);
    final order = outerFacingCloser
        ? List<int>.generate(st.treadCount, (i) => st.treadCount - 1 - i)
        : List<int>.generate(st.treadCount, (i) => i);

    for (final i in order) {
      final f0 = i / st.treadCount;
      final f1 = (i + 1) / st.treadCount;
      final rA = runOuter + (runInner - runOuter) * f0;
      final rB = runOuter + (runInner - runOuter) * f1;
      final yBot = i == 0 ? 0.0 : st.riseMeters * f0;
      final yTop = st.riseMeters * f1;
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          localPt(-innerW, rA, yBot),
          localPt(innerW, rA, yBot),
          localPt(innerW, rA, yTop),
          localPt(-innerW, rA, yTop),
        ],
        CartographicPalette.quayStoneShade,
        strokeWidth: bSW * 0.72,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          localPt(-innerW, rA, yTop),
          localPt(innerW, rA, yTop),
          localPt(innerW, rB, yTop),
          localPt(-innerW, rB, yTop),
        ],
        CartographicPalette.plazaStone,
        strokeWidth: bSW * 0.72,
      );
    }
    drawCheek(-farSide);
  }

  static void _drawTierEngawas(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaStoryTier tier,
    double cx,
    double yFloor,
    double cz,
    double c,
    double s,
    double strokeW,
  ) {
    if (tier.engawas.isEmpty) return;
    final hw = tier.widthMeters * 0.5;
    final hd = tier.depthMeters * 0.5;
    final bSW = strokeW * 0.72;
    for (final eng in tier.engawas) {
      final (lx0, lz0, lx1, lz1, outX, outZ) = switch (eng.face) {
        TsumaCardinalFace.southFront => (-hw, -hd, hw, -hd, 0.0, -1.0),
        TsumaCardinalFace.northRear => (-hw, hd, hw, hd, 0.0, 1.0),
        TsumaCardinalFace.westLeft => (-hw, -hd, -hw, hd, -1.0, 0.0),
        TsumaCardinalFace.eastRight => (hw, -hd, hw, hd, 1.0, 0.0),
      };
      final pIn0 = _toWorld(cx, cz, lx0, lz0, c, s);
      final pIn1 = _toWorld(cx, cz, lx1, lz1, c, s);
      final pOut0 = _toWorld(
        cx,
        cz,
        lx0 + outX * eng.depthMeters,
        lz0 + outZ * eng.depthMeters,
        c,
        s,
      );
      final pOut1 = _toWorld(
        cx,
        cz,
        lx1 + outX * eng.depthMeters,
        lz1 + outZ * eng.depthMeters,
        c,
        s,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          (x: pIn0.x, y: yFloor + 0.16, z: pIn0.z),
          (x: pIn1.x, y: yFloor + 0.16, z: pIn1.z),
          (x: pOut1.x, y: yFloor + 0.16, z: pOut1.z),
          (x: pOut0.x, y: yFloor + 0.16, z: pOut0.z),
        ],
        _cedarFloorLit,
        strokeWidth: bSW,
      );
      if (eng.hasBalustrade) {
        _drawLine3(
          canvas,
          viewport,
          camera,
          (x: pOut0.x, y: yFloor + 1.05, z: pOut0.z),
          (x: pOut1.x, y: yFloor + 1.05, z: pOut1.z),
          CartographicPalette.pierTimberShade,
          bSW * 1.9,
        );
        for (var k = 0; k <= 4; k++) {
          final f = k / 4.0;
          final px = pOut0.x + (pOut1.x - pOut0.x) * f;
          final pz = pOut0.z + (pOut1.z - pOut0.z) * f;
          _drawLine3(
            canvas,
            viewport,
            camera,
            (x: px, y: yFloor + 0.16, z: pz),
            (x: px, y: yFloor + 1.08, z: pz),
            CartographicPalette.pierTimberShade,
            bSW * 1.6,
          );
        }
      }
    }
  }

  // =========================================================================
  // 4. Exterior Story Walls & Bay Fills
  // =========================================================================
  static void _drawTierWallsAndBays(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaStoryTier tier,
    double cx,
    double yBot,
    double cz,
    double c,
    double s,
    double strokeW,
  ) {
    final hw = tier.widthMeters * 0.5;
    final hd = tier.depthMeters * 0.5;
    final topHW = math.max<double>(1, hw - tier.wallBatterMeters);
    final topHD = math.max<double>(1, hd - tier.wallBatterMeters);
    final yTop = yBot + tier.wallHeightMeters;
    final bSW = strokeW * 0.76;

    final botPts = [
      _toWorld(cx, cz, -hw, -hd, c, s),
      _toWorld(cx, cz, hw, -hd, c, s),
      _toWorld(cx, cz, hw, hd, c, s),
      _toWorld(cx, cz, -hw, hd, c, s),
    ];
    final topPts = [
      _toWorld(cx, cz, -topHW, -topHD, c, s),
      _toWorld(cx, cz, topHW, -topHD, c, s),
      _toWorld(cx, cz, topHW, topHD, c, s),
      _toWorld(cx, cz, -topHW, topHD, c, s),
    ];
    const faceOrder = [
      TsumaCardinalFace.southFront,
      TsumaCardinalFace.eastRight,
      TsumaCardinalFace.northRear,
      TsumaCardinalFace.westLeft,
    ];

    final visibleFaces = <({double depth, VoidCallback draw})>[];
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final sb0 = camera.project(botPts[i].x, yBot, botPts[i].z, viewport);
      final sb1 = camera.project(botPts[j].x, yBot, botPts[j].z, viewport);
      final st0 = camera.project(topPts[i].x, yTop, topPts[i].z, viewport);
      final cross =
          (sb1.dx - sb0.dx) * (st0.dy - sb0.dy) -
          (sb1.dy - sb0.dy) * (st0.dx - sb0.dx);
      if (cross >= 0) continue;

      final faceKind = faceOrder[i];
      final bays = tier.facades[faceKind] ?? const <TsumaBaySpec>[];
      final mx = (botPts[i].x + botPts[j].x) * 0.5;
      final mz = (botPts[i].z + botPts[j].z) * 0.5;

      visibleFaces.add((
        depth: camera.depthKey(mx, mz),
        draw: () => _drawWallElevation(
          canvas: canvas,
          viewport: viewport,
          camera: camera,
          ax: botPts[i].x,
          az: botPts[i].z,
          bx: botPts[j].x,
          bz: botPts[j].z,
          axTop: topPts[i].x,
          azTop: topPts[i].z,
          bxTop: topPts[j].x,
          bzTop: topPts[j].z,
          outX: mx - cx,
          outZ: mz - cz,
          yBot: yBot,
          yTop: yTop,
          wainscotKind: tier.wainscotKind,
          wainscotH: tier.wallHeightMeters * tier.wainscotFrac,
          bays: bays,
          hasIntermediatePosts: tier.hasIntermediatePosts,
          plasterColor: Color(tier.plasterColor),
          timberColor: Color(tier.timberColor),
          bSW: bSW,
          isBatteredBastion:
              tier.wallKind == TsumaWallKind.batteredNurigomeBastion,
        ),
      ));
    }
    visibleFaces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in visibleFaces) {
      f.draw();
    }
  }

  static void _drawWallElevation({
    required Canvas canvas,
    required Size viewport,
    required Tsuma2dCamera camera,
    required double ax,
    required double az,
    required double bx,
    required double bz,
    required double axTop,
    required double azTop,
    required double bxTop,
    required double bzTop,
    required double outX,
    required double outZ,
    required double yBot,
    required double yTop,
    required TsumaWainscotKind wainscotKind,
    required double wainscotH,
    required List<TsumaBaySpec> bays,
    required bool hasIntermediatePosts,
    required Color plasterColor,
    required Color timberColor,
    required double bSW,
    bool isBatteredBastion = false,
  }) {
    final pShade = Color.lerp(plasterColor, const Color(0xFF2B241D), 0.24)!;
    final tLit = Color.lerp(timberColor, const Color(0xFFD8B892), 0.22)!;
    final aBot = (x: ax, y: yBot, z: az);
    final bBot = (x: bx, y: yBot, z: bz);
    final bTop = (x: bxTop, y: yTop, z: bzTop);
    final aTop = (x: axTop, y: yTop, z: azTop);
    final wallFill = _litFace(
      aBot,
      bBot,
      bTop,
      outX,
      0,
      outZ,
      plasterColor,
      pShade,
      sunX: camera.sunX,
      sunZ: camera.sunZ,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [aBot, bBot, bTop, aTop],
      wallFill,
      strokeWidth: bSW,
    );

    _Pt3 eval(double uFrac, double yFrac) {
      final bxU = ax + (bx - ax) * uFrac;
      final bzU = az + (bz - az) * uFrac;
      final txU = axTop + (bxTop - axTop) * uFrac;
      final tzU = azTop + (bzTop - azTop) * uFrac;
      return (
        x: bxU + (txU - bxU) * yFrac,
        y: yBot + (yTop - yBot) * yFrac,
        z: bzU + (tzU - bzU) * yFrac,
      );
    }

    // Wainscot across lower portion when present.
    final wallH = yTop - yBot;
    final wainFrac = wainscotKind == TsumaWainscotKind.none
        ? 0.0
        : (wainscotH / wallH).clamp(0.0, 0.45);
    if (wainFrac > 0.01) {
      final wFill = _litFace(
        aBot,
        bBot,
        eval(1, wainFrac),
        outX,
        0,
        outZ,
        tLit,
        timberColor,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [aBot, bBot, eval(1, wainFrac), eval(0, wainFrac)],
        wFill,
        strokeWidth: bSW * 0.72,
      );
      if (wainscotKind == TsumaWainscotKind.cofferedDado &&
          camera.zoom >= 1.35) {
        _drawLine3(
          canvas,
          viewport,
          camera,
          eval(0, wainFrac * 0.5),
          eval(1, wainFrac * 0.5),
          CartographicPalette.inkDark.withValues(alpha: 0.45),
          bSW * 0.7,
        );
      }
    }

    // Top timber lintel collar / frieze.
    if (isBatteredBastion) {
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [eval(0, 0.90), eval(1, 0.90), bTop, aTop],
        timberColor,
        strokeWidth: bSW * 0.75,
      );
    } else {
      _drawLine3(
        canvas,
        viewport,
        camera,
        eval(0, 0.96),
        eval(1, 0.96),
        timberColor,
        bSW * 1.9,
      );
    }

    if (bays.isEmpty) return;
    final totalW = bays.fold<double>(0, (sum, bay) => sum + bay.widthFraction);
    if (totalW <= 0) return;

    var cursor = 0.0;
    for (var bi = 0; bi < bays.length; bi++) {
      final bay = bays[bi];
      final u0 = cursor / totalW;
      cursor += bay.widthFraction;
      final u1 = cursor / totalW;

      if (!isBatteredBastion && (hasIntermediatePosts || bi == 0)) {
        _drawLine3(
          canvas,
          viewport,
          camera,
          eval(u0, 0),
          eval(u0, 1),
          timberColor,
          bSW * 1.7,
        );
      }

      _drawSingleBayFill(
        canvas,
        viewport,
        camera,
        bay,
        eval,
        u0,
        u1,
        wainFrac,
        timberColor,
        bSW,
      );
    }
    if (!isBatteredBastion) {
      _drawLine3(canvas, viewport, camera, bBot, bTop, timberColor, bSW * 1.7);
    }
  }

  static void _drawSingleBayFill(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaBaySpec bay,
    _Pt3 Function(double u, double y) eval,
    double u0,
    double u1,
    double wainFrac,
    Color timberColor,
    double bSW,
  ) {
    final baySpan = u1 - u0;
    switch (bay.kind) {
      case TsumaBayKind.solidPlaster:
      case TsumaBayKind.openColonnade:
        return;

      case TsumaBayKind.koshiWindow:
      case TsumaBayKind.mushaMadoVent:
        final pad =
            baySpan * (bay.kind == TsumaBayKind.mushaMadoVent ? 0.24 : 0.16);
        final bu0 = u0 + pad;
        final bu1 = u1 - pad;
        final y0 = math.max<double>(bay.sillFrac, wainFrac + 0.08);
        final y1 = bay.headFrac;
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [eval(bu0, y0), eval(bu1, y0), eval(bu1, y1), eval(bu0, y1)],
          const Color(0xFF2B2520),
          strokeWidth: bSW * 0.72,
        );
        if (camera.zoom >= 1.35) {
          final bars = bay.barCount.clamp(2, 6);
          for (var i = 1; i < bars; i++) {
            final bu = bu0 + (bu1 - bu0) * (i / bars);
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(bu, y0),
              eval(bu, y1),
              CartographicPalette.pierTimber,
              bSW * 0.75,
            );
          }
        }

      case TsumaBayKind.continuousRenjiRibbon:
        final y0 = bay.sillFrac;
        final y1 = bay.headFrac;
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [eval(u0, y0), eval(u1, y0), eval(u1, y1), eval(u0, y1)],
          const Color(0xFF28231E),
          strokeWidth: bSW * 0.75,
        );
        if (camera.zoom >= 1.2) {
          final bars = bay.barCount.clamp(4, 16);
          for (var i = 1; i < bars; i++) {
            final bu = u0 + baySpan * (i / bars);
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(bu, y0),
              eval(bu, y1),
              timberColor,
              bSW * 0.70,
            );
          }
        }

      case TsumaBayKind.shojiScreen:
        final bu0 = u0 + baySpan * 0.08;
        final bu1 = u1 - baySpan * 0.08;
        final y0 = math.max<double>(0.14, wainFrac);
        const y1 = 0.84;
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [eval(bu0, y0), eval(bu1, y0), eval(bu1, y1), eval(bu0, y1)],
          _shojiPaper,
          strokeWidth: bSW * 0.75,
        );
        _drawLine3(
          canvas,
          viewport,
          camera,
          eval((bu0 + bu1) * 0.5, y0),
          eval((bu0 + bu1) * 0.5, y1),
          timberColor,
          bSW * 1.1,
        );
        if (camera.zoom >= 1.5) {
          for (final rf in const [0.33, 0.67]) {
            final ry = y0 + (y1 - y0) * rf;
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(bu0, ry),
              eval(bu1, ry),
              timberColor.withValues(alpha: 0.65),
              bSW * 0.55,
            );
          }
        }

      case TsumaBayKind.amadoShutter:
        final bu0 = u0 + baySpan * 0.12;
        final bu1 = u1 - baySpan * 0.12;
        final y0 = bay.sillFrac > 0.45 ? bay.sillFrac : wainFrac;
        final y1 = bay.sillFrac > 0.45 ? bay.headFrac : 0.84;
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [eval(bu0, y0), eval(bu1, y0), eval(bu1, y1), eval(bu0, y1)],
          const Color(0xFF5D4B3A),
          strokeWidth: bSW * 0.9,
          strokeColor: timberColor,
        );
        _drawLine3(
          canvas,
          viewport,
          camera,
          eval((bu0 + bu1) * 0.5, y0),
          eval((bu0 + bu1) * 0.5, y1),
          CartographicPalette.inkDark,
          bSW * 0.95,
        );
        if (camera.zoom >= 1.5) {
          for (final sf in const [0.22, 0.36, 0.64, 0.78]) {
            final su = bu0 + (bu1 - bu0) * sf;
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(su, y0 + 0.02),
              eval(su, y1 - 0.02),
              CartographicPalette.inkDark.withValues(alpha: 0.45),
              bSW * 0.5,
            );
          }
        }

      case TsumaBayKind.samaLoophole:
        final bu0 = u0 + baySpan * 0.34;
        final bu1 = u1 - baySpan * 0.34;
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            eval(bu0 - baySpan * 0.05, bay.sillFrac - 0.03),
            eval(bu1 + baySpan * 0.05, bay.sillFrac - 0.03),
            eval(bu1 + baySpan * 0.05, bay.headFrac + 0.03),
            eval(bu0 - baySpan * 0.05, bay.headFrac + 0.03),
          ],
          const Color(0xFFD5CCB8),
          strokeWidth: bSW * 0.68,
        );
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            eval(bu0, bay.sillFrac),
            eval(bu1, bay.sillFrac),
            eval(bu1, bay.headFrac),
            eval(bu0, bay.headFrac),
          ],
          const Color(0xFF23201C),
          strokeWidth: bSW * 0.68,
        );

      case TsumaBayKind.portalIronStrapped:
      case TsumaBayKind.portalCraneCoffered:
      case TsumaBayKind.portalFortressStudded:
      case TsumaBayKind.portalPlainTimber:
        final bu0 = u0 + baySpan * 0.12;
        final bu1 = u1 - baySpan * 0.12;
        final doorFill = switch (bay.kind) {
          TsumaBayKind.portalFortressStudded => const Color(0xFF34302C),
          TsumaBayKind.portalCraneCoffered => CartographicPalette.pierTimber,
          _ => const Color(0xFF4F3E2F),
        };
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            eval(bu0, 0),
            eval(bu1, 0),
            eval(bu1, bay.headFrac),
            eval(bu0, bay.headFrac),
          ],
          doorFill,
          strokeWidth: bSW * 0.82,
        );
        _drawLine3(
          canvas,
          viewport,
          camera,
          eval((bu0 + bu1) * 0.5, 0),
          eval((bu0 + bu1) * 0.5, bay.headFrac),
          CartographicPalette.inkDark,
          bSW * 0.9,
        );
        if (bay.kind == TsumaBayKind.portalIronStrapped ||
            bay.kind == TsumaBayKind.portalFortressStudded) {
          for (final hf in const [0.22, 0.72]) {
            final hy = bay.headFrac * hf;
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(bu0, hy),
              eval(bu0 + (bu1 - bu0) * 0.30, hy),
              CartographicPalette.inkDark,
              bSW * 1.4,
            );
            _drawLine3(
              canvas,
              viewport,
              camera,
              eval(bu1, hy),
              eval(bu1 - (bu1 - bu0) * 0.30, hy),
              CartographicPalette.inkDark,
              bSW * 1.4,
            );
          }
        }
        if (bay.hasCarvedHeader) {
          _drawLine3(
            canvas,
            viewport,
            camera,
            eval(bu0 - 0.04, bay.headFrac + 0.05),
            eval(bu1 + 0.04, bay.headFrac + 0.05),
            timberColor,
            bSW * 2.2,
          );
        }
    }
  }

  // =========================================================================
  // 5. Roof Tiers (Mokoshi Skirt, Hisashi, Irimoya, Yosemune, Hogyo)
  // =========================================================================
  static void _drawTierRoof(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaStoryTier tier,
    TsumaStoryTier? nextTier,
    double cx,
    double roofBaseY,
    double cz,
    double c,
    double s,
    double strokeW,
  ) {
    final roof = tier.roof;
    if (roof.kind == TsumaRoofKind.rooflessOpen || roof.riseMeters <= 0.01) {
      return;
    }
    final lit = Color(roof.litColor);
    final shade = Color(roof.shadeColor);
    final topBaseHW = math.max<double>(
      1,
      tier.widthMeters * 0.5 - tier.wallBatterMeters,
    );
    final topBaseHD = math.max<double>(
      1,
      tier.depthMeters * 0.5 - tier.wallBatterMeters,
    );
    final eHW = topBaseHW + roof.eaveOverhangX;
    final eHD = topBaseHD + roof.eaveOverhangZ;
    final eavePts = [
      _toWorld(cx, cz, -eHW, -eHD, c, s),
      _toWorld(cx, cz, eHW, -eHD, c, s),
      _toWorld(cx, cz, eHW, eHD, c, s),
      _toWorld(cx, cz, -eHW, eHD, c, s),
    ];

    if (roof.kind == TsumaRoofKind.mokoshiSkirt ||
        roof.kind == TsumaRoofKind.hisashiPent) {
      final upperHW = nextTier != null
          ? nextTier.widthMeters * 0.5
          : topBaseHW * 0.92;
      final upperHD = nextTier != null
          ? nextTier.depthMeters * 0.5
          : topBaseHD * 0.92;
      final upperPts = [
        _toWorld(cx, cz, -upperHW, -upperHD, c, s),
        _toWorld(cx, cz, upperHW, -upperHD, c, s),
        _toWorld(cx, cz, upperHW, upperHD, c, s),
        _toWorld(cx, cz, -upperHW, upperHD, c, s),
      ];
      final topY = roofBaseY + roof.riseMeters;
      final skirts = <({double depth, VoidCallback draw})>[];
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) % 4;
        final p0 = (x: eavePts[i].x, y: roofBaseY, z: eavePts[i].z);
        final p1 = (x: eavePts[j].x, y: roofBaseY, z: eavePts[j].z);
        final p2 = (x: upperPts[j].x, y: topY, z: upperPts[j].z);
        final p3 = (x: upperPts[i].x, y: topY, z: upperPts[i].z);
        final mx = (p0.x + p1.x + p2.x + p3.x) * 0.25;
        final mz = (p0.z + p1.z + p2.z + p3.z) * 0.25;
        skirts.add((
          depth:
              camera.depthKey(mx, mz) * camera.heightScale -
              (roofBaseY + roof.riseMeters * 0.5) * camera.pitchRatio,
          draw: () {
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, p2, p3],
              _litFace(
                p0,
                p1,
                p2,
                mx - cx,
                0.85,
                mz - cz,
                lit,
                shade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
            if (camera.zoom >= 1.1) {
              final ribs =
                  ((i.isEven ? tier.widthMeters : tier.depthMeters) / 1.10)
                      .round()
                      .clamp(4, 26);
              for (var r = 1; r < ribs; r++) {
                final f = r / ribs;
                _drawLine3(
                  canvas,
                  viewport,
                  camera,
                  (
                    x: p0.x + (p1.x - p0.x) * f,
                    y: roofBaseY,
                    z: p0.z + (p1.z - p0.z) * f,
                  ),
                  (
                    x: p3.x + (p2.x - p3.x) * f,
                    y: topY,
                    z: p3.z + (p2.z - p3.z) * f,
                  ),
                  CartographicPalette.inkDark.withValues(alpha: 0.36),
                  strokeW * 0.52,
                );
              }
            }
          },
        ));
      }
      skirts.sort((a, b) => b.depth.compareTo(a.depth));
      for (final f in skirts) {
        f.draw();
      }
      return;
    }

    // Irimoya or Yosemune crowning roof.
    final ridgeY = roofBaseY + roof.riseMeters;
    final alongX = roof.ridgeAxis == TsumaAxis.x;
    final ridgeHalf = (alongX ? eHW : eHD) * roof.ridgeFrac;
    final wR0 = alongX
        ? _toWorld(cx, cz, -ridgeHalf, 0, c, s)
        : _toWorld(cx, cz, 0, -ridgeHalf, c, s);
    final wR1 = alongX
        ? _toWorld(cx, cz, ridgeHalf, 0, c, s)
        : _toWorld(cx, cz, 0, ridgeHalf, c, s);
    final r0 = (x: wR0.x, y: ridgeY, z: wR0.z);
    final r1 = (x: wR1.x, y: ridgeY, z: wR1.z);

    double d3d(double mx, double my, double mz) =>
        camera.depthKey(mx, mz) * camera.heightScale - my * camera.pitchRatio;

    if (roof.kind == TsumaRoofKind.irimoya) {
      // Two-part watertight Edo irimoya: lower 4-sided hipped skirt rising to
      // gable shoulders (gableBaseY), crowned by an upper gable prism whose
      // ridge (r0..r1 at ridgeY) is strictly the highest crest.
      final gableBaseY = roofBaseY + roof.riseMeters * 0.42;
      final gAlong = ridgeHalf;
      final gCross = (alongX ? eHD : eHW) * 0.56;
      final sHW = alongX ? gAlong : gCross;
      final sHD = alongX ? gCross : gAlong;
      final shoulderPts = [
        _toWorld(cx, cz, -sHW, -sHD, c, s),
        _toWorld(cx, cz, sHW, -sHD, c, s),
        _toWorld(cx, cz, sHW, sHD, c, s),
        _toWorld(cx, cz, -sHW, sHD, c, s),
      ];

      // Part A: Lower 4-sided hipped skirt.
      final skirtParts = <({double depth, VoidCallback draw})>[];
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) % 4;
        final p0 = (x: eavePts[i].x, y: roofBaseY, z: eavePts[i].z);
        final p1 = (x: eavePts[j].x, y: roofBaseY, z: eavePts[j].z);
        final p2 = (x: shoulderPts[j].x, y: gableBaseY, z: shoulderPts[j].z);
        final p3 = (x: shoulderPts[i].x, y: gableBaseY, z: shoulderPts[i].z);
        final mx = (p0.x + p1.x + p2.x + p3.x) * 0.25;
        final mz = (p0.z + p1.z + p2.z + p3.z) * 0.25;
        final edgeSpan = i.isEven ? (eHW * 2) : (eHD * 2);
        skirtParts.add((
          depth: d3d(mx, (roofBaseY + gableBaseY) * 0.5, mz),
          draw: () {
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, p2, p3],
              _litFace(
                p0,
                p1,
                p2,
                mx - cx,
                0.85,
                mz - cz,
                lit,
                shade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
            if (camera.zoom >= 1.1) {
              final ribs = (edgeSpan / 1.05).round().clamp(4, 28);
              for (var k = 1; k < ribs; k++) {
                final t = k / ribs;
                _drawLine3(
                  canvas,
                  viewport,
                  camera,
                  (
                    x: p0.x + (p1.x - p0.x) * t,
                    y: roofBaseY,
                    z: p0.z + (p1.z - p0.z) * t,
                  ),
                  (
                    x: p3.x + (p2.x - p3.x) * t,
                    y: gableBaseY,
                    z: p3.z + (p2.z - p3.z) * t,
                  ),
                  CartographicPalette.inkDark.withValues(alpha: 0.38),
                  strokeW * 0.52,
                );
              }
            }
          },
        ));
      }
      skirtParts.sort((a, b) => b.depth.compareTo(a.depth));
      for (final p in skirtParts) {
        p.draw();
      }

      // Part B: Upper pitched gable prism + vertical plaster hafu gables.
      final upperParts = <({double depth, VoidCallback draw})>[];
      final slopeDefs = alongX
          ? [(0, 1, r0, r1), (2, 3, r1, r0)]
          : [(1, 2, r0, r1), (3, 0, r1, r0)];
      final gableDefs = alongX
          ? [(3, 0, r0), (1, 2, r1)]
          : [(0, 1, r0), (2, 3, r1)];

      for (final sp in slopeDefs) {
        final p0 = (
          x: shoulderPts[sp.$1].x,
          y: gableBaseY,
          z: shoulderPts[sp.$1].z,
        );
        final p1 = (
          x: shoulderPts[sp.$2].x,
          y: gableBaseY,
          z: shoulderPts[sp.$2].z,
        );
        final mx = (p0.x + p1.x + sp.$3.x + sp.$4.x) * 0.25;
        final mz = (p0.z + p1.z + sp.$3.z + sp.$4.z) * 0.25;
        upperParts.add((
          depth: d3d(mx, (gableBaseY + ridgeY) * 0.5, mz),
          draw: () {
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, sp.$4, sp.$3],
              _litFace(
                p0,
                p1,
                sp.$4,
                mx - cx,
                0.85,
                mz - cz,
                lit,
                shade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
            if (camera.zoom >= 1.1) {
              final ribs = ((ridgeHalf * 2) / 1.05).round().clamp(4, 24);
              for (var k = 1; k < ribs; k++) {
                final t = k / ribs;
                _drawLine3(
                  canvas,
                  viewport,
                  camera,
                  (
                    x: p0.x + (p1.x - p0.x) * t,
                    y: gableBaseY,
                    z: p0.z + (p1.z - p0.z) * t,
                  ),
                  (
                    x: sp.$3.x + (sp.$4.x - sp.$3.x) * t,
                    y: ridgeY,
                    z: sp.$3.z + (sp.$4.z - sp.$3.z) * t,
                  ),
                  CartographicPalette.inkDark.withValues(alpha: 0.38),
                  strokeW * 0.52,
                );
              }
            }
          },
        ));
      }

      for (final gp in gableDefs) {
        final sA = (
          x: shoulderPts[gp.$1].x,
          y: gableBaseY,
          z: shoulderPts[gp.$1].z,
        );
        final sB = (
          x: shoulderPts[gp.$2].x,
          y: gableBaseY,
          z: shoulderPts[gp.$2].z,
        );
        final apex = gp.$3;
        final mx = (sA.x + sB.x + apex.x) / 3.0;
        final mz = (sA.z + sB.z + apex.z) / 3.0;
        upperParts.add((
          depth: d3d(mx, (gableBaseY * 2 + ridgeY) / 3.0, mz),
          draw: () {
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [sA, sB, apex],
              _litFace(
                sA,
                sB,
                apex,
                mx - cx,
                0.08,
                mz - cz,
                CartographicPalette.plasterLit,
                CartographicPalette.plasterShade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW * 0.88,
            );
            // Horizontal collar beam (nuki) & king post (tsuka / kaerumata).
            final cA = (
              x: (sA.x + apex.x) * 0.5,
              y: (gableBaseY + ridgeY) * 0.5,
              z: (sA.z + apex.z) * 0.5,
            );
            final cB = (
              x: (sB.x + apex.x) * 0.5,
              y: (gableBaseY + ridgeY) * 0.5,
              z: (sB.z + apex.z) * 0.5,
            );
            final baseMid = (
              x: (sA.x + sB.x) * 0.5,
              y: gableBaseY,
              z: (sA.z + sB.z) * 0.5,
            );
            final nukiMid = (
              x: (cA.x + cB.x) * 0.5,
              y: (gableBaseY + ridgeY) * 0.5,
              z: (cA.z + cB.z) * 0.5,
            );
            _drawLine3(
              canvas,
              viewport,
              camera,
              cA,
              cB,
              CartographicPalette.pierTimberShade,
              strokeW * 1.3,
            );
            if (roof.gableCraft == TsumaGableCraft.ornateKaerumata) {
              _drawLine3(
                canvas,
                viewport,
                camera,
                apex,
                (
                  x: baseMid.x + (sA.x - baseMid.x) * 0.28,
                  y: gableBaseY,
                  z: baseMid.z + (sA.z - baseMid.z) * 0.28,
                ),
                CartographicPalette.pierTimberShade,
                strokeW * 1.15,
              );
              _drawLine3(
                canvas,
                viewport,
                camera,
                apex,
                (
                  x: baseMid.x + (sB.x - baseMid.x) * 0.28,
                  y: gableBaseY,
                  z: baseMid.z + (sB.z - baseMid.z) * 0.28,
                ),
                CartographicPalette.pierTimberShade,
                strokeW * 1.15,
              );
            } else {
              _drawLine3(
                canvas,
                viewport,
                camera,
                nukiMid,
                apex,
                CartographicPalette.pierTimberShade,
                strokeW * 1.2,
              );
            }
            // Thick cedar bargeboards (hafu) along gable edges.
            _drawLine3(
              canvas,
              viewport,
              camera,
              apex,
              sA,
              CartographicPalette.pierTimberShade,
              strokeW * 1.85,
            );
            _drawLine3(
              canvas,
              viewport,
              camera,
              apex,
              sB,
              CartographicPalette.pierTimberShade,
              strokeW * 1.85,
            );
          },
        ));
      }
      upperParts.sort((a, b) => b.depth.compareTo(a.depth));
      for (final p in upperParts) {
        p.draw();
      }
    } else {
      // Yosemune hipped roof.
      final roofParts = <({double depth, VoidCallback draw})>[];
      final slopePairs = alongX
          ? [(0, 1, r0, r1), (2, 3, r1, r0)]
          : [(1, 2, r0, r1), (3, 0, r1, r0)];
      final endPairs = alongX
          ? [(3, 0, r0), (1, 2, r1)]
          : [(0, 1, r0), (2, 3, r1)];

      for (final sp in slopePairs) {
        final p0 = (x: eavePts[sp.$1].x, y: roofBaseY, z: eavePts[sp.$1].z);
        final p1 = (x: eavePts[sp.$2].x, y: roofBaseY, z: eavePts[sp.$2].z);
        final mx = (p0.x + p1.x + sp.$3.x + sp.$4.x) * 0.25;
        final mz = (p0.z + p1.z + sp.$3.z + sp.$4.z) * 0.25;
        roofParts.add((
          depth: d3d(mx, (roofBaseY + ridgeY) * 0.5, mz),
          draw: () {
            _drawPoly3(
              canvas,
              viewport,
              camera,
              [p0, p1, sp.$4, sp.$3],
              _litFace(
                p0,
                p1,
                sp.$4,
                mx - cx,
                0.85,
                mz - cz,
                lit,
                shade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: strokeW,
            );
            if (camera.zoom >= 1.1) {
              final ribs =
                  ((alongX ? tier.widthMeters : tier.depthMeters) / 1.10)
                      .round()
                      .clamp(4, 26);
              for (var k = 1; k < ribs; k++) {
                final t = k / ribs;
                _drawLine3(
                  canvas,
                  viewport,
                  camera,
                  (
                    x: p0.x + (p1.x - p0.x) * t,
                    y: roofBaseY,
                    z: p0.z + (p1.z - p0.z) * t,
                  ),
                  (
                    x: sp.$3.x + (sp.$4.x - sp.$3.x) * t,
                    y: ridgeY,
                    z: sp.$3.z + (sp.$4.z - sp.$3.z) * t,
                  ),
                  CartographicPalette.inkDark.withValues(alpha: 0.36),
                  strokeW * 0.52,
                );
              }
            }
          },
        ));
      }

      for (final ep in endPairs) {
        final p0 = (x: eavePts[ep.$1].x, y: roofBaseY, z: eavePts[ep.$1].z);
        final p1 = (x: eavePts[ep.$2].x, y: roofBaseY, z: eavePts[ep.$2].z);
        final rr = ep.$3;
        final mx = (p0.x + p1.x + rr.x) / 3.0;
        final mz = (p0.z + p1.z + rr.z) / 3.0;
        roofParts.add((
          depth: d3d(mx, (roofBaseY * 2 + ridgeY) / 3.0, mz),
          draw: () => _drawPoly3(
            canvas,
            viewport,
            camera,
            [p0, p1, rr],
            _litFace(
              p0,
              p1,
              rr,
              mx - cx,
              0.75,
              mz - cz,
              lit,
              shade,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            ),
            strokeWidth: strokeW,
          ),
        ));
      }
      roofParts.sort((a, b) => b.depth.compareTo(a.depth));
      for (final p in roofParts) {
        p.draw();
      }
    }

    // White plaster box ridge (kakita_se_keep) or pale omune spine + finials.
    final rDx = r1.x - r0.x;
    final rDz = r1.z - r0.z;
    final rLen = math.max<double>(1e-4, math.sqrt(rDx * rDx + rDz * rDz));
    final rUx = rDx / rLen;
    final rUz = rDz / rLen;
    final r0Ext = (x: r0.x - rUx * 0.12, y: r0.y, z: r0.z - rUz * 0.12);
    final r1Ext = (x: r1.x + rUx * 0.12, y: r1.y, z: r1.z + rUz * 0.12);
    _drawLine3(
      canvas,
      viewport,
      camera,
      r0Ext,
      r1Ext,
      CartographicPalette.inkDark,
      strokeW * (roof.hasPlasterBoxRidge ? 4.4 : 2.8),
    );
    _drawLine3(
      canvas,
      viewport,
      camera,
      r0Ext,
      r1Ext,
      CartographicPalette.plasterLit,
      strokeW * (roof.hasPlasterBoxRidge ? 2.8 : 1.6),
    );

    if (roof.finial == TsumaFinialKind.shachihoko ||
        roof.finial == TsumaFinialKind.onigawara) {
      for (final pair in [(r0, r1), (r1, r0)]) {
        final base = pair.$1;
        final opp = pair.$2;
        final dx = base.x - opp.x;
        final dz = base.z - opp.z;
        final dl = math.max<double>(1e-4, math.sqrt(dx * dx + dz * dz));
        final ux = dx / dl;
        final uz = dz / dl;
        if (roof.finial == TsumaFinialKind.shachihoko) {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              (x: base.x - ux * 0.45, y: base.y, z: base.z - uz * 0.45),
              (x: base.x + ux * 0.15, y: base.y + 0.15, z: base.z + uz * 0.15),
              (x: base.x + ux * 0.35, y: base.y + 1.25, z: base.z + uz * 0.35),
              (x: base.x - ux * 0.15, y: base.y + 0.85, z: base.z - uz * 0.15),
            ],
            const Color(0xFF4F5D68),
            strokeWidth: strokeW * 0.78,
          );
        } else {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              (x: base.x - ux * 0.55, y: base.y, z: base.z - uz * 0.55),
              base,
              (x: base.x + ux * 0.75, y: base.y + 0.65, z: base.z + uz * 0.75),
            ],
            CartographicPalette.plasterShade,
            strokeWidth: strokeW * 0.78,
          );
        }
      }
    }
  }

  // =========================================================================
  // 6. Interior Cutaway Renderer (Zero Furniture)
  // =========================================================================
  static void _drawStoryInteriorCutaway(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    TsumaStoryTier tier,
    TsumaInteriorCutaway cutaway,
    double cx,
    double slabY,
    double cz,
    double c,
    double s,
    double strokeW,
  ) {
    final hw = tier.widthMeters * 0.5;
    final hd = tier.depthMeters * 0.5;
    final w = tier.widthMeters;
    final d = tier.depthMeters;
    final bSW = strokeW * 0.78;

    _Pt3 uvPt(double u, double v, double y) => () {
      final wp = _toWorld(cx, cz, -hw + w * u, -hd + d * v, c, s);
      return (x: wp.x, y: y, z: wp.z);
    }();

    // Determine back/far vs front/near perimeter faces using camera depth.
    final camCenterDepth = camera.depthKey(cx, cz);
    final rimSpecs =
        <
          ({
            int idx,
            TsumaCardinalFace face,
            double u0,
            double v0,
            double u1,
            double v1,
            double inU,
            double inV,
            double depth,
            bool isFar,
          })
        >[];
    const edgeDefs = [
      (0, TsumaCardinalFace.southFront, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0),
      (1, TsumaCardinalFace.eastRight, 1.0, 0.0, 1.0, 1.0, -1.0, 0.0),
      (2, TsumaCardinalFace.northRear, 1.0, 1.0, 0.0, 1.0, 0.0, -1.0),
      (3, TsumaCardinalFace.westLeft, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0),
    ];
    for (final ed in edgeDefs) {
      final mid = uvPt((ed.$3 + ed.$5) * 0.5, (ed.$4 + ed.$6) * 0.5, slabY);
      final dMid = camera.depthKey(mid.x, mid.z);
      rimSpecs.add((
        idx: ed.$1,
        face: ed.$2,
        u0: ed.$3,
        v0: ed.$4,
        u1: ed.$5,
        v1: ed.$6,
        inU: ed.$7,
        inV: ed.$8,
        depth: dMid,
        isFar: dMid >= camCenterDepth,
      ));
    }
    rimSpecs.sort((a, b) => b.depth.compareTo(a.depth));

    void drawCutWallSegment(
      ({
        int idx,
        TsumaCardinalFace face,
        double u0,
        double v0,
        double u1,
        double v1,
        double inU,
        double inV,
        double depth,
        bool isFar,
      })
      spec,
    ) {
      final cutH = spec.isFar
          ? cutaway.farCutHeightMeters
          : cutaway.nearCutHeightMeters;
      final tU = spec.inU * (tier.wallThicknessMeters / w);
      final tV = spec.inV * (tier.wallThicknessMeters / d);
      final p0 = uvPt(spec.u0, spec.v0, slabY);
      final p1 = uvPt(spec.u1, spec.v1, slabY);
      final p2 = uvPt(spec.u1, spec.v1, slabY + cutH);
      final p3 = uvPt(spec.u0, spec.v0, slabY + cutH);
      final inner2 = uvPt(spec.u1 + tU, spec.v1 + tV, slabY + cutH);
      final inner3 = uvPt(spec.u0 + tU, spec.v0 + tV, slabY + cutH);

      final wallColor = spec.isFar
          ? CartographicPalette.plasterLit
          : CartographicPalette.plasterShade;
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [p0, p1, p2, p3],
        wallColor,
        strokeWidth: bSW,
      );
      if (spec.isFar) {
        final inner0 = uvPt(spec.u0 + tU, spec.v0 + tV, slabY);
        final inner1 = uvPt(spec.u1 + tU, spec.v1 + tV, slabY);
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [inner0, inner1, inner2, inner3],
          CartographicPalette.plasterShade,
          strokeWidth: bSW * 0.72,
        );
        // Watertight vertical end caps at both corners of the tall cut wall.
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [p0, inner0, inner3, p3],
          _pocheFill,
          strokeWidth: bSW * 0.65,
          strokeColor: _pocheFill,
        );
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [p1, inner1, inner2, p2],
          _pocheFill,
          strokeWidth: bSW * 0.65,
          strokeColor: _pocheFill,
        );
      }

      // Continuous dark architectural poché section cut broken only by portals.
      final bays = tier.facades[spec.face] ?? const <TsumaBaySpec>[];
      if (bays.isEmpty) {
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [p3, p2, inner2, inner3],
          _pocheFill,
          strokeWidth: bSW * 0.7,
        );
        return;
      }
      final totalFrac = bays.fold<double>(
        0,
        (s0, bay) => s0 + bay.widthFraction,
      );
      var cursor = 0.0;
      for (final bay in bays) {
        final f0 = cursor / totalFrac;
        cursor += bay.widthFraction;
        final f1 = cursor / totalFrac;
        final isDoorGap =
            bay.kind == TsumaBayKind.portalIronStrapped ||
            bay.kind == TsumaBayKind.portalCraneCoffered ||
            bay.kind == TsumaBayKind.portalFortressStudded ||
            bay.kind == TsumaBayKind.portalPlainTimber;
        final segU0 = spec.u0 + (spec.u1 - spec.u0) * f0;
        final segV0 = spec.v0 + (spec.v1 - spec.v0) * f0;
        final segU1 = spec.u0 + (spec.u1 - spec.u0) * f1;
        final segV1 = spec.v0 + (spec.v1 - spec.v0) * f1;
        if (isDoorGap) {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              uvPt(segU0, segV0, slabY + 0.04),
              uvPt(segU1, segV1, slabY + 0.04),
              uvPt(segU1 + tU, segV1 + tV, slabY + 0.04),
              uvPt(segU0 + tU, segV0 + tV, slabY + 0.04),
            ],
            _cedarFloorLit,
            strokeWidth: bSW * 0.65,
          );
        } else {
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              uvPt(segU0, segV0, slabY + cutH),
              uvPt(segU1, segV1, slabY + cutH),
              uvPt(segU1 + tU, segV1 + tV, slabY + cutH),
              uvPt(segU0 + tU, segV0 + tV, slabY + cutH),
            ],
            _pocheFill,
            strokeWidth: bSW * 0.72,
          );
        }
      }
    }

    // 1. Far perimeter walls behind interior rooms.
    rimSpecs.where((s) => s.isFar).forEach(drawCutWallSegment);

    // 2. Floor zones (tatami grid, cedar boards, flagstones, doma earth).
    for (final z in cutaway.floorZones) {
      final fy = slabY + z.elevationOffsetMeters;
      final fill = switch (z.material) {
        TsumaFloorMaterial.tatami => _tatamiFill,
        TsumaFloorMaterial.polishedCedar => _cedarFloorLit,
        TsumaFloorMaterial.dressedFlagstone => _flagstoneLit,
        TsumaFloorMaterial.domaEarth => _domaEarthLit,
        TsumaFloorMaterial.stairVoid => const Color(0xFF42392F),
      };
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [
          uvPt(z.uMin, z.vMin, fy),
          uvPt(z.uMax, z.vMin, fy),
          uvPt(z.uMax, z.vMax, fy),
          uvPt(z.uMin, z.vMax, fy),
        ],
        fill,
        strokeWidth: bSW * 0.65,
      );

      if (camera.zoom >= 1.2) {
        final zoneW = (z.uMax - z.uMin) * w;
        final zoneD = (z.vMax - z.vMin) * d;
        if (z.material == TsumaFloorMaterial.tatami) {
          final cols = math.max<int>(1, (zoneW / 1.8).round());
          final rows = math.max<int>(1, (zoneD / 0.95).round());
          for (var ci = 1; ci < cols; ci++) {
            final uu = z.uMin + (z.uMax - z.uMin) * (ci / cols);
            _drawLine3(
              canvas,
              viewport,
              camera,
              uvPt(uu, z.vMin, fy + 0.01),
              uvPt(uu, z.vMax, fy + 0.01),
              _tatamiHeri.withValues(alpha: 0.75),
              bSW * 0.6,
            );
          }
          for (var ri = 1; ri < rows; ri++) {
            final vv = z.vMin + (z.vMax - z.vMin) * (ri / rows);
            _drawLine3(
              canvas,
              viewport,
              camera,
              uvPt(z.uMin, vv, fy + 0.01),
              uvPt(z.uMax, vv, fy + 0.01),
              _tatamiHeri.withValues(alpha: 0.75),
              bSW * 0.6,
            );
          }
        } else if (z.material == TsumaFloorMaterial.polishedCedar) {
          final planks = math.max<int>(2, (zoneD / 0.65).round().clamp(2, 16));
          for (var pi = 1; pi < planks; pi++) {
            final vv = z.vMin + (z.vMax - z.vMin) * (pi / planks);
            _drawLine3(
              canvas,
              viewport,
              camera,
              uvPt(z.uMin, vv, fy + 0.01),
              uvPt(z.uMax, vv, fy + 0.01),
              CartographicPalette.pierTimberShade.withValues(alpha: 0.35),
              bSW * 0.5,
            );
          }
        }
      }
    }

    // 3. Raised jodan-no-ma platforms & tokonoma alcoves.
    for (final rp in cutaway.raisedPlatforms) {
      final pts = [
        _toWorld(cx, cz, -hw + w * rp.uMin, -hd + d * rp.vMin, c, s),
        _toWorld(cx, cz, -hw + w * rp.uMax, -hd + d * rp.vMin, c, s),
        _toWorld(cx, cz, -hw + w * rp.uMax, -hd + d * rp.vMax, c, s),
        _toWorld(cx, cz, -hw + w * rp.uMin, -hd + d * rp.vMax, c, s),
      ];
      _drawSimpleQuadPrism(
        canvas,
        viewport,
        camera,
        pts,
        slabY,
        slabY + rp.riseMeters,
        CartographicPalette.pierTimber,
        CartographicPalette.pierTimberShade,
        bSW * 0.72,
        cx,
        cz,
      );
      final topFill = rp.material == TsumaFloorMaterial.tatami
          ? _tatamiFill
          : _cedarFloorLit;
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [for (final pt in pts) (x: pt.x, y: slabY + rp.riseMeters, z: pt.z)],
        topFill,
        strokeWidth: bSW * 0.75,
        strokeColor: rp.isAlcove
            ? CartographicPalette.pierTimberShade
            : _tatamiHeri,
      );
    }

    // 4. Interior partitions (solid walls, fusuma, shoji, koshi, kamachi).
    for (final part in cutaway.partitions) {
      final color = switch (part.kind) {
        TsumaPartitionKind.solidPlaster => CartographicPalette.plasterLit,
        TsumaPartitionKind.fusumaSliding => const Color(0xFFE6DEC6),
        TsumaPartitionKind.shojiSliding => _shojiPaper,
        TsumaPartitionKind.koshiGrille => CartographicPalette.pierTimber,
        TsumaPartitionKind.openKamachiStep =>
          CartographicPalette.pierTimberShade,
      };
      final h = part.kind == TsumaPartitionKind.openKamachiStep
          ? 0.22
          : cutaway.farCutHeightMeters * 0.86;
      if (part.doorCenterFrac != null) {
        final dc = part.doorCenterFrac!.clamp(0.18, 0.82);
        final halfGap = part.kind == TsumaPartitionKind.shojiSliding
            ? 0.14
            : 0.09;
        final segments = [
          (0.0, math.max<double>(0, dc - halfGap)),
          (math.min<double>(1, dc + halfGap), 1.0),
        ];
        for (final seg in segments) {
          if (seg.$2 - seg.$1 <= 0.02) continue;
          final su0 = part.u0 + (part.u1 - part.u0) * seg.$1;
          final sv0 = part.v0 + (part.v1 - part.v0) * seg.$1;
          final su1 = part.u0 + (part.u1 - part.u0) * seg.$2;
          final sv1 = part.v0 + (part.v1 - part.v0) * seg.$2;
          _drawPoly3(
            canvas,
            viewport,
            camera,
            [
              uvPt(su0, sv0, slabY),
              uvPt(su1, sv1, slabY),
              uvPt(su1, sv1, slabY + h),
              uvPt(su0, sv0, slabY + h),
            ],
            color.withValues(alpha: 0.94),
            strokeWidth: bSW * 0.72,
          );
          if (part.kind == TsumaPartitionKind.shojiSliding &&
              camera.zoom >= 1.3) {
            for (final mf in const [0.33, 0.67]) {
              final mu = su0 + (su1 - su0) * mf;
              final mv = sv0 + (sv1 - sv0) * mf;
              _drawLine3(
                canvas,
                viewport,
                camera,
                uvPt(mu, mv, slabY),
                uvPt(mu, mv, slabY + h),
                CartographicPalette.pierTimberShade,
                bSW * 0.75,
              );
            }
          }
          _drawLine3(
            canvas,
            viewport,
            camera,
            uvPt(su0, sv0, slabY + h),
            uvPt(su1, sv1, slabY + h),
            part.kind == TsumaPartitionKind.solidPlaster
                ? _pocheFill
                : CartographicPalette.pierTimberShade,
            bSW * 1.55,
          );
        }
      } else {
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            uvPt(part.u0, part.v0, slabY),
            uvPt(part.u1, part.v1, slabY),
            uvPt(part.u1, part.v1, slabY + h),
            uvPt(part.u0, part.v0, slabY + h),
          ],
          color,
          strokeWidth: bSW * 0.72,
        );
        if (part.kind == TsumaPartitionKind.solidPlaster) {
          _drawLine3(
            canvas,
            viewport,
            camera,
            uvPt(part.u0, part.v0, slabY + h),
            uvPt(part.u1, part.v1, slabY + h),
            _pocheFill,
            bSW * 1.5,
          );
        }
      }
    }

    // 5. Interior structural stairs (anchored stringers + on-axis treads).
    for (final st in cutaway.stairs) {
      const topRise = 1.05;
      final steps = st.treadCount.clamp(6, 12);
      final isX = st.ascentAxis == TsumaAxis.x;
      for (final edgeFrac in const [0.0, 1.0]) {
        final (sb0, se0, se1) = isX
            ? (
                uvPt(st.uMin, st.vMin + (st.vMax - st.vMin) * edgeFrac, slabY),
                uvPt(st.uMax, st.vMin + (st.vMax - st.vMin) * edgeFrac, slabY),
                uvPt(
                  st.uMax,
                  st.vMin + (st.vMax - st.vMin) * edgeFrac,
                  slabY + topRise,
                ),
              )
            : (
                uvPt(st.uMin + (st.uMax - st.uMin) * edgeFrac, st.vMin, slabY),
                uvPt(st.uMin + (st.uMax - st.uMin) * edgeFrac, st.vMax, slabY),
                uvPt(
                  st.uMin + (st.uMax - st.uMin) * edgeFrac,
                  st.vMax,
                  slabY + topRise,
                ),
              );
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [sb0, se0, se1],
          CartographicPalette.pierTimberShade,
          strokeWidth: bSW * 0.65,
        );
      }
      for (var i = 0; i < steps; i++) {
        final f0 = i / steps;
        final f1 = (i + 1) / steps;
        final syPrev = slabY + topRise * f0;
        final sy = slabY + topRise * f1;
        final (u0, v0, u1, v1) = isX
            ? (
                st.uMin + (st.uMax - st.uMin) * f0,
                st.vMin,
                st.uMin + (st.uMax - st.uMin) * f1,
                st.vMax,
              )
            : (
                st.uMin,
                st.vMin + (st.vMax - st.vMin) * f0,
                st.uMax,
                st.vMin + (st.vMax - st.vMin) * f1,
              );
        // Vertical riser at step front.
        _drawPoly3(
          canvas,
          viewport,
          camera,
          isX
              ? [
                  uvPt(u0, v0, syPrev),
                  uvPt(u0, v1, syPrev),
                  uvPt(u0, v1, sy),
                  uvPt(u0, v0, sy),
                ]
              : [
                  uvPt(u0, v0, syPrev),
                  uvPt(u1, v0, syPrev),
                  uvPt(u1, v0, sy),
                  uvPt(u0, v0, sy),
                ],
          CartographicPalette.pierTimberShade,
          strokeWidth: bSW * 0.55,
        );
        // Horizontal tread.
        _drawPoly3(
          canvas,
          viewport,
          camera,
          [
            uvPt(u0, v0, sy),
            uvPt(u1, v0, sy),
            uvPt(u1, v1, sy),
            uvPt(u0, v1, sy),
          ],
          CartographicPalette.pierTimber,
          strokeWidth: bSW * 0.62,
        );
      }
    }

    // 6. Structural columns (anchored 3D cedar square prisms with dark tops).
    final colTopY = slabY + cutaway.farCutHeightMeters * 0.86;
    for (final col in cutaway.columns) {
      final cp = _toWorld(cx, cz, -hw + w * col.u, -hd + d * col.v, c, s);
      final colR = math.max<double>(0.18, col.sizeMeters * 0.5);
      final pts = [
        _toWorld(cx, cz, -hw + w * col.u - colR, -hd + d * col.v - colR, c, s),
        _toWorld(cx, cz, -hw + w * col.u + colR, -hd + d * col.v - colR, c, s),
        _toWorld(cx, cz, -hw + w * col.u + colR, -hd + d * col.v + colR, c, s),
        _toWorld(cx, cz, -hw + w * col.u - colR, -hd + d * col.v + colR, c, s),
      ];
      _drawSimpleQuadPrism(
        canvas,
        viewport,
        camera,
        pts,
        slabY,
        colTopY,
        CartographicPalette.pierTimber,
        CartographicPalette.pierTimberShade,
        bSW * 0.65,
        cp.x,
        cp.z,
      );
      _drawPoly3(
        canvas,
        viewport,
        camera,
        [for (final pt in pts) (x: pt.x, y: colTopY, z: pt.z)],
        _pocheFill,
        strokeWidth: bSW * 0.58,
      );
    }

    // 7. Near camera-facing cut stub walls (`0.40 m`).
    rimSpecs.where((s) => !s.isFar).forEach(drawCutWallSegment);
  }

  // =========================================================================
  // 7. Garden Specialties (Koi Pond, Fountain, Azumaya Octagonal Pavilion)
  // =========================================================================
  static void _drawRectangularStonePond(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final c = math.cos(b.yawRadians);
    final s = math.sin(b.yawRadians);
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final outer = [
      _toWorld(cx, cz, -hw, -hd, c, s),
      _toWorld(cx, cz, hw, -hd, c, s),
      _toWorld(cx, cz, hw, hd, c, s),
      _toWorld(cx, cz, -hw, hd, c, s),
    ];
    final inner = [
      _toWorld(cx, cz, -(hw - 0.72), -(hd - 0.72), c, s),
      _toWorld(cx, cz, hw - 0.72, -(hd - 0.72), c, s),
      _toWorld(cx, cz, hw - 0.72, hd - 0.72, c, s),
      _toWorld(cx, cz, -(hw - 0.72), hd - 0.72, c, s),
    ];
    _drawSimpleQuadPrism(
      canvas,
      viewport,
      camera,
      outer,
      baseY,
      baseY + 0.42,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW * 0.85,
      cx,
      cz,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [for (final pt in outer) (x: pt.x, y: baseY + 0.42, z: pt.z)],
      CartographicPalette.plazaStone,
      strokeWidth: strokeW * 0.8,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [for (final pt in inner) (x: pt.x, y: baseY + 0.44, z: pt.z)],
      CartographicPalette.waterBase,
      strokeWidth: strokeW * 0.75,
    );
  }

  static void _drawCircularStoneFountain(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final rOut = b.widthMeters * 0.5;
    final rIn = rOut * 0.72;
    const segs = 12;
    final outerPts = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * rOut,
          z: cz + math.sin((i / segs) * math.pi * 2) * rOut,
        ),
    ];
    _drawSimpleQuadPrism(
      canvas,
      viewport,
      camera,
      outerPts,
      baseY,
      baseY + 0.75,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW * 0.85,
      cx,
      cz,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [for (final pt in outerPts) (x: pt.x, y: baseY + 0.75, z: pt.z)],
      CartographicPalette.plazaStone,
      strokeWidth: strokeW * 0.8,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [
        for (var i = 0; i < segs; i++)
          (
            x: cx + math.cos((i / segs) * math.pi * 2) * rIn,
            y: baseY + 0.77,
            z: cz + math.sin((i / segs) * math.pi * 2) * rIn,
          ),
      ],
      CartographicPalette.waterBase,
      strokeWidth: strokeW * 0.7,
    );
    final ped = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * (rOut * 0.28),
          z: cz + math.sin((i / 8) * math.pi * 2) * (rOut * 0.28),
        ),
    ];
    _drawSimpleQuadPrism(
      canvas,
      viewport,
      camera,
      ped,
      baseY + 0.77,
      baseY + 1.65,
      CartographicPalette.plazaStone,
      CartographicPalette.quayStoneShade,
      strokeW * 0.75,
      cx,
      cz,
    );
  }

  static void _drawOctagonalAzumaya(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    TsumaBuildingArchitecture arch,
    double cx,
    double baseY,
    double cz,
    double strokeW, {
    required bool showInterior,
  }) {
    final r = b.widthMeters * 0.5;
    const segs = 8;
    final pts = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * r,
          z: cz + math.sin((i / segs) * math.pi * 2) * r,
        ),
    ];
    final deckY = baseY + arch.plinth.heightMeters;
    _drawSimpleQuadPrism(
      canvas,
      viewport,
      camera,
      pts,
      baseY,
      deckY,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW * 0.85,
      cx,
      cz,
    );
    _drawPoly3(
      canvas,
      viewport,
      camera,
      [for (final pt in pts) (x: pt.x, y: deckY, z: pt.z)],
      _cedarFloorLit,
      strokeWidth: strokeW * 0.75,
    );

    final eaveY = deckY + arch.tiers.first.wallHeightMeters;
    final colH = showInterior ? 1.45 : arch.tiers.first.wallHeightMeters;
    final posts = <(double depth, _Pt2 pt)>[
      for (final pt in pts) (camera.depthKey(pt.x, pt.z), pt),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final p in posts) {
      _drawLine3(
        canvas,
        viewport,
        camera,
        (x: p.$2.x, y: deckY, z: p.$2.z),
        (x: p.$2.x, y: deckY + colH, z: p.$2.z),
        CartographicPalette.pierTimberShade,
        strokeW * 1.9,
      );
    }
    if (showInterior) return;

    final roof = arch.tiers.first.roof;
    final eR = r + roof.eaveOverhangX;
    final ePts = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * eR,
          z: cz + math.sin((i / segs) * math.pi * 2) * eR,
        ),
    ];
    final apex = (x: cx, y: eaveY + roof.riseMeters, z: cz);
    final tris = <({double depth, VoidCallback draw})>[];
    for (var i = 0; i < segs; i++) {
      final j = (i + 1) % segs;
      final p0 = (x: ePts[i].x, y: eaveY, z: ePts[i].z);
      final p1 = (x: ePts[j].x, y: eaveY, z: ePts[j].z);
      final mx = (p0.x + p1.x + cx) / 3.0;
      final mz = (p0.z + p1.z + cz) / 3.0;
      tris.add((
        depth:
            camera.depthKey(mx, mz) * camera.heightScale -
            (eaveY + roof.riseMeters * 0.35) * camera.pitchRatio,
        draw: () => _drawPoly3(
          canvas,
          viewport,
          camera,
          [p0, p1, apex],
          _litFace(
            p0,
            p1,
            apex,
            mx - cx,
            0.85,
            mz - cz,
            Color(roof.litColor),
            Color(roof.shadeColor),
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: strokeW,
        ),
      ));
    }
    tris.sort((a, b) => b.depth.compareTo(a.depth));
    for (final t in tris) {
      t.draw();
    }
    final finialPos = camera.project(cx, apex.y + 0.55, cz, viewport);
    final orbR = (0.72 * camera.zoom).clamp(2.2, 8.0);
    canvas
      ..drawCircle(
        finialPos,
        orbR,
        Paint()..color = CartographicPalette.goldOrb,
      )
      ..drawCircle(
        finialPos,
        orbR,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      );
  }

  static void _drawSimpleQuadPrism(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<_Pt2> pts,
    double y0,
    double y1,
    Color lit,
    Color shade,
    double strokeW,
    double refX,
    double refZ, {
    List<bool>? faceMask,
  }) {
    final n = pts.length;
    final bot = [for (final p in pts) camera.project(p.x, y0, p.z, viewport)];
    final top = [for (final p in pts) camera.project(p.x, y1, p.z, viewport)];
    final faces = <({double depth, VoidCallback draw})>[];
    for (var i = 0; i < n; i++) {
      if (faceMask != null && i < faceMask.length && !faceMask[i]) continue;
      final j = (i + 1) % n;
      final cross =
          (bot[j].dx - bot[i].dx) * (top[i].dy - bot[i].dy) -
          (bot[j].dy - bot[i].dy) * (top[i].dx - bot[i].dx);
      if (cross >= 0) continue;
      final mx = (pts[i].x + pts[j].x) * 0.5;
      final mz = (pts[i].z + pts[j].z) * 0.5;
      final p0 = (x: pts[i].x, y: y0, z: pts[i].z);
      final p1 = (x: pts[j].x, y: y0, z: pts[j].z);
      final p2 = (x: pts[j].x, y: y1, z: pts[j].z);
      final p3 = (x: pts[i].x, y: y1, z: pts[i].z);
      faces.add((
        depth: camera.depthKey(mx, mz),
        draw: () => _drawPoly3(
          canvas,
          viewport,
          camera,
          [p0, p1, p2, p3],
          _litFace(
            p0,
            p1,
            p2,
            mx - refX,
            0,
            mz - refZ,
            lit,
            shade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: strokeW,
        ),
      ));
    }
    faces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in faces) {
      f.draw();
    }
  }
}
