import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_bridge_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_renderer.dart';
import 'package:material_ui/material_ui.dart';

class TsumaInfrastructureRenderer {
  static double _hypot(double dx, double dz) => math.sqrt(dx * dx + dz * dz);

  static bool _isAcademyBoardwalk(String wallId) =>
      wallId == 'wall_academy_west_south' ||
      wallId == 'wall_academy_north_east';

  static List<({double f0, double r0, double f1, double r1})>
  _amaterasuOuterWallRuns() {
    const s1Clear = Amaterasu2dLayout.giantStairTreadWidth * 0.5 + 3.0;
    const nwGateHalfF = 4.4;
    const midGateHalfR = 3.5;
    const eastTowerHalfF = 4.8;
    const eastGateHalfR = 3.8;
    return [
      // W1 NW outer wall split cleanly around temple_amaterasu_nw_gate (bf=-20)
      (
        f0: Amaterasu2dLayout.w2LF,
        r0: Amaterasu2dLayout.w1R,
        f1: (-20.0 - nwGateHalfF) * Amaterasu2dLayout.scale,
        r1: Amaterasu2dLayout.w1R,
      ),
      (
        f0: (-20.0 + nwGateHalfF) * Amaterasu2dLayout.scale,
        r0: Amaterasu2dLayout.w1R,
        f1: Amaterasu2dLayout.w4F,
        r1: Amaterasu2dLayout.w1R,
      ),
      // W2 SW front wall split cleanly around nw_mid_gate, S1, and sw_gate
      (
        f0: Amaterasu2dLayout.w2LF,
        r0: Amaterasu2dLayout.w1R,
        f1: Amaterasu2dLayout.w2LF,
        r1: (-17.0 - midGateHalfR) * Amaterasu2dLayout.scale,
      ),
      (
        f0: Amaterasu2dLayout.w2LF,
        r0: (-17.0 + midGateHalfR) * Amaterasu2dLayout.scale,
        f1: Amaterasu2dLayout.w2LF,
        r1: -s1Clear,
      ),
      (
        f0: Amaterasu2dLayout.w2RF,
        r0: s1Clear,
        f1: Amaterasu2dLayout.w2RF,
        r1: (17.0 - midGateHalfR) * Amaterasu2dLayout.scale,
      ),
      (
        f0: Amaterasu2dLayout.w2RF,
        r0: (17.0 + midGateHalfR) * Amaterasu2dLayout.scale,
        f1: Amaterasu2dLayout.w2RF,
        r1: Amaterasu2dLayout.w3R,
      ),
      // W3 SE outer wall split cleanly around temple_east_watchtower (bf=24)
      (
        f0: Amaterasu2dLayout.w2RF,
        r0: Amaterasu2dLayout.w3R,
        f1: (24.0 - eastTowerHalfF) * Amaterasu2dLayout.scale,
        r1: Amaterasu2dLayout.w3R,
      ),
      (
        f0: (24.0 + eastTowerHalfF) * Amaterasu2dLayout.scale,
        r0: Amaterasu2dLayout.w3R,
        f1: Amaterasu2dLayout.w4F,
        r1: Amaterasu2dLayout.w3R,
      ),
      // W4 NE rear outer wall split cleanly around torii_east_gatehouse (br=9)
      (
        f0: Amaterasu2dLayout.w4F,
        r0: Amaterasu2dLayout.w1R,
        f1: Amaterasu2dLayout.w4F,
        r1: (9.0 - eastGateHalfR) * Amaterasu2dLayout.scale,
      ),
      (
        f0: Amaterasu2dLayout.w4F,
        r0: (9.0 + eastGateHalfR) * Amaterasu2dLayout.scale,
        f1: Amaterasu2dLayout.w4F,
        r1: Amaterasu2dLayout.w3R,
      ),
    ];
  }

  static List<({double f0, double r0, double f1, double r1})>
  _amaterasuP1ParapetRuns() {
    const inset = 0.8;
    const fMin = Amaterasu2dLayout.p1FMin + inset;
    const fMax = Amaterasu2dLayout.p1FMax - inset;
    const rMin = Amaterasu2dLayout.p1RMin + inset;
    const rMax = Amaterasu2dLayout.p1RMax - inset;
    const cornerClear = 3.2;
    const s1Clear = Amaterasu2dLayout.giantStairTreadWidth * 0.5 + 0.5;
    const s2F = Amaterasu2dLayout.s2BaseF * Amaterasu2dLayout.scale;
    const s2Half = Amaterasu2dLayout.s2TreadWidth * 0.5 + 0.5;
    const s3F = Amaterasu2dLayout.s3BaseF * Amaterasu2dLayout.scale;
    const s3Half = Amaterasu2dLayout.s3TreadWidth * 0.5 + 0.5;
    return [
      // NW P1 parapet
      (f0: fMin + cornerClear, r0: rMin, f1: fMax - cornerClear, r1: rMin),
      // NE P1 parapet
      (f0: fMax, r0: rMin + cornerClear, f1: fMax, r1: rMax - cornerClear),
      // SW P1 parapet split around Grand Staircase S1
      (f0: fMin, r0: rMin + cornerClear, f1: fMin, r1: -s1Clear),
      (f0: fMin, r0: s1Clear, f1: fMin, r1: rMax - cornerClear),
      // SE P1 parapet split cleanly around S2 & S3
      (f0: fMin + cornerClear, r0: rMax, f1: s2F - s2Half, r1: rMax),
      (f0: s2F + s2Half, r0: rMax, f1: s3F - s3Half, r1: rMax),
      (f0: s3F + s3Half, r0: rMax, f1: fMax - cornerClear, r1: rMax),
    ];
  }

  static List<({double x, double z})> _orientedRect(
    double cx,
    double cz,
    double hw,
    double hd,
    double yaw,
  ) {
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return [
      for (final pt in [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)])
        (x: cx + pt.$1 * c + pt.$2 * s, z: cz - pt.$1 * s + pt.$2 * c),
    ];
  }

  static void drawHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    final shadowPath = Path();

    // 1. Compound & seawalls
    for (final w in TsumaMapData.walls) {
      if (w.isStoneSeawall || _isAcademyBoardwalk(w.id)) continue;
      for (var i = 0; i < w.pointsUV.length - 1; i++) {
        final x0 = TsumaMapData.mapUToX(w.pointsUV[i].$1);
        final z0 = TsumaMapData.mapVToZ(w.pointsUV[i].$2);
        final x1 = TsumaMapData.mapUToX(w.pointsUV[i + 1].$1);
        final z1 = TsumaMapData.mapVToZ(w.pointsUV[i + 1].$2);
        final len = _hypot(x1 - x0, z1 - z0);
        if (len < 0.2) continue;
        final nx = -(z1 - z0) / len * (w.thicknessMeters * 0.5);
        final nz = (x1 - x0) / len * (w.thicknessMeters * 0.5);
        TsumaBuildingRenderer.addSweptPolyShadow(
          shadowPath,
          [
            (x: x0 - nx, z: z0 - nz),
            (x: x1 - nx, z: z1 - nz),
            (x: x1 + nx, z: z1 + nz),
            (x: x0 + nx, z: z0 + nz),
          ],
          0,
          w.heightMeters,
          viewport,
          camera,
        );
      }
    }

    // 2. Amaterasu outer fortress walls + 4 corner bastions
    const outerThick = 1.6;
    for (final run in _amaterasuOuterWallRuns()) {
      final a = Amaterasu2dLayout.frToXZ(run.f0, run.r0);
      final b = Amaterasu2dLayout.frToXZ(run.f1, run.r1);
      final len = _hypot(b.x - a.x, b.z - a.z);
      if (len < 0.2) continue;
      final nx = -(b.z - a.z) / len * outerThick;
      final nz = (b.x - a.x) / len * outerThick;
      TsumaBuildingRenderer.addSweptPolyShadow(
        shadowPath,
        [
          (x: a.x - nx, z: a.z - nz),
          (x: b.x - nx, z: b.z - nz),
          (x: b.x + nx, z: b.z + nz),
          (x: a.x + nx, z: a.z + nz),
        ],
        Amaterasu2dLayout.level0Y,
        7.4,
        viewport,
        camera,
      );
    }
    for (final corner in const [
      (Amaterasu2dLayout.w2LF, Amaterasu2dLayout.w1R),
      (Amaterasu2dLayout.w4F, Amaterasu2dLayout.w1R),
      (Amaterasu2dLayout.w4F, Amaterasu2dLayout.w3R),
      (Amaterasu2dLayout.w2RF, Amaterasu2dLayout.w3R),
    ]) {
      final cPt = Amaterasu2dLayout.frToXZ(corner.$1, corner.$2);
      TsumaBuildingRenderer.addSweptPolyShadow(
        shadowPath,
        _orientedRect(cPt.x, cPt.z, 2.8, 2.8, Amaterasu2dLayout.yawForward),
        Amaterasu2dLayout.level0Y,
        8.6,
        viewport,
        camera,
      );
    }

    // 3. P1 stone terrace + S1/S2/S3 stairs shadow onto lower courtyard (y=0)
    final p1Base = [
      Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.p1FMin,
        Amaterasu2dLayout.p1RMin,
      ),
      Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.p1FMax,
        Amaterasu2dLayout.p1RMin,
      ),
      Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.p1FMax,
        Amaterasu2dLayout.p1RMax,
      ),
      Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.p1FMin,
        Amaterasu2dLayout.p1RMax,
      ),
    ];
    TsumaBuildingRenderer.addSweptPolyShadow(
      shadowPath,
      p1Base,
      Amaterasu2dLayout.level0Y,
      Amaterasu2dLayout.level2Y,
      viewport,
      camera,
    );

    // 4. Gatehouses & ground-level torii pillar shadows
    for (final g in TsumaMapData.gates) {
      final gx = TsumaMapData.mapUToX(g.u);
      final gz = TsumaMapData.mapVToZ(g.v);
      if (g.kind != Tsuma2dGateKind.torii) {
        TsumaBuildingRenderer.addSweptPolyShadow(
          shadowPath,
          _orientedRect(
            gx,
            gz,
            g.widthMeters * 0.5,
            g.depthMeters * 0.5,
            g.yawRadians,
          ),
          0,
          g.heightMeters * 0.8,
          viewport,
          camera,
        );
      } else if (_gateGroundY(g, gx, gz) < 0.25) {
        final c = math.cos(g.yawRadians);
        final s = math.sin(g.yawRadians);
        final halfW = g.widthMeters * 0.42;
        final colR = (g.widthMeters * 0.065).clamp(0.45, 1.15);
        for (final sign in const [-1.0, 1.0]) {
          TsumaBuildingRenderer.addSweptCircleShadow(
            shadowPath,
            gx + sign * halfW * c,
            gz - sign * halfW * s,
            colR,
            0,
            g.heightMeters * 0.65,
            viewport,
            camera,
          );
        }
      }
    }

    TsumaBridgeRenderer.addAbutmentShadows(shadowPath, viewport, camera);
    canvas.drawPath(shadowPath, hatchPaint);
  }

  static void collectDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    double animTime, {
    Paint? hatchPaint,
    bool showInteriors = false,
  }) {
    final strokeW = (0.28 * camera.zoom).clamp(0.85, 1.55);

    // 1. Amaterasu 4-sided outer fortress perimeter + unified P1 terrace
    _collectAmaterasuTerrace(out, viewport, camera, strokeW, hatchPaint);
    _collectAmaterasuOuterPerimeter(out, viewport, camera, strokeW);

    // 2. Compound walls, Academy boardwalks & seawalls
    for (final w in TsumaMapData.walls) {
      final isBoardwalk = _isAcademyBoardwalk(w.id);
      for (var i = 0; i < w.pointsUV.length - 1; i++) {
        final ax = TsumaMapData.mapUToX(w.pointsUV[i].$1);
        final az = TsumaMapData.mapVToZ(w.pointsUV[i].$2);
        final bx = TsumaMapData.mapUToX(w.pointsUV[i + 1].$1);
        final bz = TsumaMapData.mapVToZ(w.pointsUV[i + 1].$2);
        final len = _hypot(bx - ax, bz - az);
        final segs = math.max(1, (len / 14.0).round());
        for (var s = 0; s < segs; s++) {
          final t0 = s / segs;
          final t1 = (s + 1) / segs;
          final sx0 = ax + (bx - ax) * t0;
          final sz0 = az + (bz - az) * t0;
          final sx1 = ax + (bx - ax) * t1;
          final sz1 = az + (bz - az) * t1;
          final mx = (sx0 + sx1) * 0.5;
          final mz = (sz0 + sz1) * 0.5;
          const baseY = 0.0;
          final showStartPillar = !w.isStoneSeawall && !isBoardwalk && s == 0;
          final showEndPillar =
              !w.isStoneSeawall &&
              !isBoardwalk &&
              i == w.pointsUV.length - 2 &&
              s == segs - 1;
          out.add((
            depth: camera.depthKey(mx, mz),
            draw: (canvas) {
              if (isBoardwalk) {
                _drawAcademyBoardwalk(
                  canvas,
                  viewport,
                  camera,
                  sx0,
                  sz0,
                  sx1,
                  sz1,
                  baseY,
                  strokeW,
                );
              } else {
                _drawWallSegment(
                  canvas,
                  viewport,
                  camera,
                  sx0,
                  sz0,
                  sx1,
                  sz1,
                  baseY,
                  w.heightMeters,
                  w.thicknessMeters,
                  isSeawall: w.isStoneSeawall,
                  capStart: i == 0 && s == 0,
                  capEnd: i == w.pointsUV.length - 2 && s == segs - 1,
                  drawStartPillar: showStartPillar,
                  drawEndPillar: showEndPillar,
                  strokeW: strokeW,
                );
              }
            },
          ));
        }
      }
    }

    // 3. Bridges & Wooden Piers
    for (final sp in TsumaMapData.spans) {
      final x0 = TsumaMapData.mapUToX(sp.u0);
      final z0 = TsumaMapData.mapVToZ(sp.v0);
      final x1 = TsumaMapData.mapUToX(sp.u1);
      final z1 = TsumaMapData.mapVToZ(sp.v1);
      final mx = (x0 + x1) * 0.5;
      final mz = (z0 + z1) * 0.5;
      out.add((
        depth: camera.depthKey(mx, mz),
        draw: (canvas) {
          if (sp.isBridge) {
            TsumaBridgeRenderer.drawBridge(
              canvas,
              viewport,
              camera,
              sp,
              x0,
              z0,
              x1,
              z1,
              animTime,
              strokeW,
            );
          } else {
            _drawPier(canvas, viewport, camera, sp, x0, z0, x1, z1, strokeW);
          }
        },
      ));
    }

    // 4. City Gates, Estate Gates & Ground-level Torii Portals
    for (final g in TsumaMapData.gates) {
      if (g.id == 'torii_amaterasu_5' ||
          g.id == 'torii_amaterasu_6' ||
          g.id == 'torii_amaterasu_7') {
        continue;
      }
      final gx = TsumaMapData.mapUToX(g.u);
      final gz = TsumaMapData.mapVToZ(g.v);
      final baseY = _gateGroundY(g, gx, gz);
      out.add((
        depth: camera.depthKey(gx, gz),
        draw: (canvas) {
          if (g.kind == Tsuma2dGateKind.torii) {
            _drawTorii(canvas, viewport, camera, g, gx, baseY, gz, strokeW);
          } else {
            _drawGatehouse(
              canvas,
              viewport,
              camera,
              g,
              gx,
              baseY,
              gz,
              strokeW,
              showInterior: showInteriors,
            );
          }
        },
      ));
    }
  }

  static void drawRegionalHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    if (camera.zoom < 0.08) return;
    final shadowPath = Path();
    for (final w in CourtsOfStoneData.placeholderWalls) {
      for (var i = 0; i < w.pointsUV.length - 1; i++) {
        final x0 = CourtsOfStoneData.fxToWorldX(w.pointsUV[i].$1);
        final z0 = CourtsOfStoneData.fyToWorldZ(w.pointsUV[i].$2);
        final x1 = CourtsOfStoneData.fxToWorldX(w.pointsUV[i + 1].$1);
        final z1 = CourtsOfStoneData.fyToWorldZ(w.pointsUV[i + 1].$2);
        final pm = camera.project(
          (x0 + x1) * 0.5,
          0,
          (z0 + z1) * 0.5,
          viewport,
        );
        if (pm.dx < -380 ||
            pm.dx > viewport.width + 380 ||
            pm.dy < -380 ||
            pm.dy > viewport.height + 380) {
          continue;
        }
        final len = _hypot(x1 - x0, z1 - z0);
        if (len < 0.2) continue;
        final nx = -(z1 - z0) / len * (w.thicknessMeters * 0.5);
        final nz = (x1 - x0) / len * (w.thicknessMeters * 0.5);
        TsumaBuildingRenderer.addSweptPolyShadow(
          shadowPath,
          [
            (x: x0 - nx, z: z0 - nz),
            (x: x1 - nx, z: z1 - nz),
            (x: x1 + nx, z: z1 + nz),
            (x: x0 + nx, z: z0 + nz),
          ],
          0,
          w.heightMeters,
          viewport,
          camera,
        );
      }
    }
    canvas.drawPath(shadowPath, hatchPaint);
  }

  static void collectRegionalDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    double animTime,
  ) {
    final strokeW = (0.26 * camera.zoom).clamp(0.65, 1.35);
    for (final w in CourtsOfStoneData.placeholderWalls) {
      for (var i = 0; i < w.pointsUV.length - 1; i++) {
        final ax = CourtsOfStoneData.fxToWorldX(w.pointsUV[i].$1);
        final az = CourtsOfStoneData.fyToWorldZ(w.pointsUV[i].$2);
        final bx = CourtsOfStoneData.fxToWorldX(w.pointsUV[i + 1].$1);
        final bz = CourtsOfStoneData.fyToWorldZ(w.pointsUV[i + 1].$2);
        final mx = (ax + bx) * 0.5;
        final mz = (az + bz) * 0.5;
        final pm = camera.project(mx, 0, mz, viewport);
        if (pm.dx < -400 ||
            pm.dx > viewport.width + 400 ||
            pm.dy < -400 ||
            pm.dy > viewport.height + 400) {
          continue;
        }
        out.add((
          depth: camera.depthKey(mx, mz),
          draw: (canvas) => _drawWallSegment(
            canvas,
            viewport,
            camera,
            ax,
            az,
            bx,
            bz,
            0,
            w.heightMeters,
            w.thicknessMeters,
            isSeawall: w.isStoneSeawall,
            capStart: i == 0,
            capEnd: i == w.pointsUV.length - 2,
            drawStartPillar: i == 0,
            drawEndPillar: i == w.pointsUV.length - 2,
            strokeW: strokeW,
          ),
        ));
      }
    }

    for (final sp in CourtsOfStoneData.placeholderSpans) {
      final x0 = CourtsOfStoneData.fxToWorldX(sp.u0);
      final z0 = CourtsOfStoneData.fyToWorldZ(sp.v0);
      final x1 = CourtsOfStoneData.fxToWorldX(sp.u1);
      final z1 = CourtsOfStoneData.fyToWorldZ(sp.v1);
      final mx = (x0 + x1) * 0.5;
      final mz = (z0 + z1) * 0.5;
      final pm = camera.project(mx, 0, mz, viewport);
      if (pm.dx < -340 ||
          pm.dx > viewport.width + 340 ||
          pm.dy < -340 ||
          pm.dy > viewport.height + 340) {
        continue;
      }
      out.add((
        depth: camera.depthKey(mx, mz),
        draw: (canvas) {
          if (sp.isBridge) {
            TsumaBridgeRenderer.drawBridge(
              canvas,
              viewport,
              camera,
              sp,
              x0,
              z0,
              x1,
              z1,
              animTime,
              strokeW,
            );
          } else {
            _drawPier(canvas, viewport, camera, sp, x0, z0, x1, z1, strokeW);
          }
        },
      ));
    }
  }

  static double _gateGroundY(Tsuma2dGate g, double gx, double gz) {
    if (g.id.startsWith('torii_amaterasu_')) {
      if (g.id == 'torii_amaterasu_east') return Amaterasu2dLayout.level0Y;
      final fr = Amaterasu2dLayout.xzToFR(gx, gz);
      return Amaterasu2dLayout.giantStairSurfaceY(fr.f);
    }
    return 0;
  }

  static void _collectAmaterasuOuterPerimeter(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    double strokeW,
  ) {
    const l0 = Amaterasu2dLayout.level0Y;
    const h = 7.4;
    const thick = 3.2;

    for (final run in _amaterasuOuterWallRuns()) {
      final a = Amaterasu2dLayout.frToXZ(run.f0, run.r0);
      final b = Amaterasu2dLayout.frToXZ(run.f1, run.r1);
      final len = _hypot(b.x - a.x, b.z - a.z);
      if (len < 0.3) continue;
      final segs = math.max(1, (len / 14.0).round());
      for (var s = 0; s < segs; s++) {
        final t0 = s / segs;
        final t1 = (s + 1) / segs;
        final sx0 = a.x + (b.x - a.x) * t0;
        final sz0 = a.z + (b.z - a.z) * t0;
        final sx1 = a.x + (b.x - a.x) * t1;
        final sz1 = a.z + (b.z - a.z) * t1;
        final mx = (sx0 + sx1) * 0.5;
        final mz = (sz0 + sz1) * 0.5;
        out.add((
          depth: camera.depthKey(mx, mz),
          draw: (canvas) => _drawWallSegment(
            canvas,
            viewport,
            camera,
            sx0,
            sz0,
            sx1,
            sz1,
            l0,
            h,
            thick,
            isSeawall: false,
            capStart: s == 0,
            capEnd: s == segs - 1,
            drawStartPillar: false,
            drawEndPillar: false,
            strokeW: strokeW,
          ),
        ));
      }
    }

    // 4 yaw-aligned outer fortress corner bastions
    for (final corner in const [
      (Amaterasu2dLayout.w2LF, Amaterasu2dLayout.w1R),
      (Amaterasu2dLayout.w4F, Amaterasu2dLayout.w1R),
      (Amaterasu2dLayout.w4F, Amaterasu2dLayout.w3R),
      (Amaterasu2dLayout.w2RF, Amaterasu2dLayout.w3R),
    ]) {
      final cPt = Amaterasu2dLayout.frToXZ(corner.$1, corner.$2);
      out.add((
        depth: camera.depthKey(cPt.x, cPt.z),
        draw: (canvas) => _drawBastionTower(
          canvas,
          viewport,
          camera,
          cPt.x,
          l0,
          cPt.z,
          2.8,
          8.6,
          Amaterasu2dLayout.yawForward,
          strokeW,
        ),
      ));
    }
  }

  static void _drawBastionTower(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double cx,
    double baseY,
    double cz,
    double halfSize,
    double height,
    double yaw,
    double strokeW,
  ) {
    final pts = _orientedRect(cx, cz, halfSize, halfSize, yaw);
    final bot = [
      for (final p in pts) camera.project(p.x, baseY, p.z, viewport),
    ];
    final top = [
      for (final p in pts) camera.project(p.x, baseY + height, p.z, viewport),
    ];
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;

    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final cross =
          (bot[j].dx - bot[i].dx) * (top[i].dy - bot[i].dy) -
          (bot[j].dy - bot[i].dy) * (top[i].dx - bot[i].dx);
      if (cross >= 0) continue;
      final nx = pts[j].z - pts[i].z;
      final nz = -(pts[j].x - pts[i].x);
      final lit = nx * 0.54 + nz * 0.61 >= 0;
      final face = Path()
        ..moveTo(bot[i].dx, bot[i].dy)
        ..lineTo(bot[j].dx, bot[j].dy)
        ..lineTo(top[j].dx, top[j].dy)
        ..lineTo(top[i].dx, top[i].dy)
        ..close();
      canvas
        ..drawPath(
          face,
          Paint()
            ..color = lit
                ? CartographicPalette.plasterLit
                : CartographicPalette.plasterShade,
        )
        ..drawPath(face, ink);
    }

    final eavePts = _orientedRect(
      cx,
      cz,
      halfSize * 1.14,
      halfSize * 1.14,
      yaw,
    );
    _drawPyramidalRoofWorld(
      canvas,
      viewport,
      camera,
      eavePts,
      baseY + height,
      cx,
      baseY + height + 1.8,
      cz,
      CartographicPalette.craneSlateLit,
      CartographicPalette.craneSlateShade,
      strokeW,
    );
  }

  static void _collectAmaterasuTerrace(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    double strokeW,
    Paint? hatchPaint,
  ) {
    final cNW = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.p1FMin,
      Amaterasu2dLayout.p1RMin,
    );
    final cNE = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.p1FMax,
      Amaterasu2dLayout.p1RMin,
    );
    final cSE = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.p1FMax,
      Amaterasu2dLayout.p1RMax,
    );
    final cSW = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.p1FMin,
      Amaterasu2dLayout.p1RMax,
    );
    final mid = Amaterasu2dLayout.frToXZ(0, 0);
    final p1Depth = camera.depthKey(mid.x, mid.z);

    final s1Mid = Amaterasu2dLayout.frToXZ(
      (Amaterasu2dLayout.giantStairStartF + Amaterasu2dLayout.giantStairEndF) *
          0.5,
      0,
    );
    final s2Mid = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.s2BaseF * Amaterasu2dLayout.scale,
      (Amaterasu2dLayout.s2RTop + Amaterasu2dLayout.s2RFoot) * 0.5,
    );
    final s3Mid = Amaterasu2dLayout.frToXZ(
      Amaterasu2dLayout.s3BaseF * Amaterasu2dLayout.scale,
      (Amaterasu2dLayout.s3RTop + Amaterasu2dLayout.s3RFoot) * 0.5,
    );

    final terraceBuildings = [
      for (final b in TsumaMapData.buildings)
        if (TsumaBuildingRenderer.isAmaterasuTerraceBuilding(b)) b,
    ];
    final ascendingTorii = [
      for (final g in TsumaMapData.gates)
        if (g.id == 'torii_amaterasu_5' ||
            g.id == 'torii_amaterasu_6' ||
            g.id == 'torii_amaterasu_7')
          g,
    ];

    void drawS1(Canvas canvas) {
      final ink = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW;
      const steps = 14;
      const halfW = Amaterasu2dLayout.giantStairTreadWidth * 0.5;
      final s1FootL = Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.giantStairStartF,
        -halfW,
      );
      final s1FootR = Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.giantStairStartF,
        halfW,
      );
      final s1TopR = Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.giantStairEndF,
        halfW,
      );
      final s1TopL = Amaterasu2dLayout.frToXZ(
        Amaterasu2dLayout.giantStairEndF,
        -halfW,
      );

      final s1Ramp = Path()
        ..moveTo(
          camera
              .project(
                s1FootL.x,
                Amaterasu2dLayout.level0Y,
                s1FootL.z,
                viewport,
              )
              .dx,
          camera
              .project(
                s1FootL.x,
                Amaterasu2dLayout.level0Y,
                s1FootL.z,
                viewport,
              )
              .dy,
        )
        ..lineTo(
          camera
              .project(
                s1FootR.x,
                Amaterasu2dLayout.level0Y,
                s1FootR.z,
                viewport,
              )
              .dx,
          camera
              .project(
                s1FootR.x,
                Amaterasu2dLayout.level0Y,
                s1FootR.z,
                viewport,
              )
              .dy,
        )
        ..lineTo(
          camera
              .project(s1TopR.x, Amaterasu2dLayout.level2Y, s1TopR.z, viewport)
              .dx,
          camera
              .project(s1TopR.x, Amaterasu2dLayout.level2Y, s1TopR.z, viewport)
              .dy,
        )
        ..lineTo(
          camera
              .project(s1TopL.x, Amaterasu2dLayout.level2Y, s1TopL.z, viewport)
              .dx,
          camera
              .project(s1TopL.x, Amaterasu2dLayout.level2Y, s1TopL.z, viewport)
              .dy,
        )
        ..close();
      canvas
        ..drawPath(s1Ramp, Paint()..color = CartographicPalette.quayStone)
        ..drawPath(s1Ramp, ink);

      for (final side in [-halfW, halfW]) {
        final sf = Amaterasu2dLayout.frToXZ(
          Amaterasu2dLayout.giantStairStartF,
          side,
        );
        final st = Amaterasu2dLayout.frToXZ(
          Amaterasu2dLayout.giantStairEndF,
          side,
        );
        final pFoot = camera.project(
          sf.x,
          Amaterasu2dLayout.level0Y,
          sf.z,
          viewport,
        );
        final pBot = camera.project(
          st.x,
          Amaterasu2dLayout.level0Y,
          st.z,
          viewport,
        );
        final pTop = camera.project(
          st.x,
          Amaterasu2dLayout.level2Y,
          st.z,
          viewport,
        );
        final cheek = Path()
          ..moveTo(pFoot.dx, pFoot.dy)
          ..lineTo(pBot.dx, pBot.dy)
          ..lineTo(pTop.dx, pTop.dy)
          ..close();
        canvas
          ..drawPath(cheek, Paint()..color = CartographicPalette.quayStoneShade)
          ..drawPath(cheek, ink);
      }

      for (var s = 0; s < steps; s++) {
        final f0 =
            Amaterasu2dLayout.giantStairStartF +
            (s / steps) *
                (Amaterasu2dLayout.giantStairEndF -
                    Amaterasu2dLayout.giantStairStartF);
        final f1 =
            Amaterasu2dLayout.giantStairStartF +
            ((s + 1) / steps) *
                (Amaterasu2dLayout.giantStairEndF -
                    Amaterasu2dLayout.giantStairStartF);
        final prevY = s == 0
            ? Amaterasu2dLayout.level0Y
            : Amaterasu2dLayout.giantStairSurfaceY(
                Amaterasu2dLayout.giantStairStartF +
                    ((s - 1) / steps) *
                        (Amaterasu2dLayout.giantStairEndF -
                            Amaterasu2dLayout.giantStairStartF),
              );
        final y = Amaterasu2dLayout.giantStairSurfaceY(f0);
        final p0 = Amaterasu2dLayout.frToXZ(f0, -halfW);
        final p1 = Amaterasu2dLayout.frToXZ(f0, halfW);
        final p2 = Amaterasu2dLayout.frToXZ(f1, halfW);
        final p3 = Amaterasu2dLayout.frToXZ(f1, -halfW);
        final b0 = camera.project(p0.x, prevY, p0.z, viewport);
        final b1 = camera.project(p1.x, prevY, p1.z, viewport);
        final sp = [
          camera.project(p0.x, y, p0.z, viewport),
          camera.project(p1.x, y, p1.z, viewport),
          camera.project(p2.x, y, p2.z, viewport),
          camera.project(p3.x, y, p3.z, viewport),
        ];
        final riser = Path()
          ..moveTo(b0.dx, b0.dy)
          ..lineTo(b1.dx, b1.dy)
          ..lineTo(sp[1].dx, sp[1].dy)
          ..lineTo(sp[0].dx, sp[0].dy)
          ..close();
        final stepPath = Path()
          ..moveTo(sp[0].dx, sp[0].dy)
          ..lineTo(sp[1].dx, sp[1].dy)
          ..lineTo(sp[2].dx, sp[2].dy)
          ..lineTo(sp[3].dx, sp[3].dy)
          ..close();
        canvas
          ..drawPath(riser, Paint()..color = CartographicPalette.quayStoneShade)
          ..drawPath(
            stepPath,
            Paint()
              ..color = s.isEven
                  ? CartographicPalette.plazaStone
                  : CartographicPalette.quayStone,
          )
          ..drawPath(stepPath, ink..strokeWidth = strokeW * 0.75);
      }

      // Flanking stone stair curbs on S1
      for (final side in [-halfW, halfW]) {
        final curbL0 = Amaterasu2dLayout.frToXZ(
          Amaterasu2dLayout.giantStairStartF,
          side,
        );
        final curbL1 = Amaterasu2dLayout.frToXZ(
          Amaterasu2dLayout.giantStairEndF,
          side,
        );
        canvas.drawLine(
          camera.project(
            curbL0.x,
            Amaterasu2dLayout.level0Y + 0.8,
            curbL0.z,
            viewport,
          ),
          camera.project(
            curbL1.x,
            Amaterasu2dLayout.level2Y + 0.8,
            curbL1.z,
            viewport,
          ),
          Paint()
            ..color = CartographicPalette.inkDark
            ..strokeWidth = math.max(1.8, strokeW * 1.4)
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    void drawSeStair(
      Canvas canvas,
      double baseF,
      double w,
      double rTop,
      double rFoot,
    ) {
      final ink = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW;
      final hw = w * 0.5;
      final fL = Amaterasu2dLayout.frToXZ(baseF - hw, rFoot);
      final fR = Amaterasu2dLayout.frToXZ(baseF + hw, rFoot);
      final tR = Amaterasu2dLayout.frToXZ(baseF + hw, rTop);
      final tL = Amaterasu2dLayout.frToXZ(baseF - hw, rTop);
      final ramp = Path()
        ..moveTo(
          camera.project(fL.x, Amaterasu2dLayout.level0Y, fL.z, viewport).dx,
          camera.project(fL.x, Amaterasu2dLayout.level0Y, fL.z, viewport).dy,
        )
        ..lineTo(
          camera.project(fR.x, Amaterasu2dLayout.level0Y, fR.z, viewport).dx,
          camera.project(fR.x, Amaterasu2dLayout.level0Y, fR.z, viewport).dy,
        )
        ..lineTo(
          camera.project(tR.x, Amaterasu2dLayout.level2Y, tR.z, viewport).dx,
          camera.project(tR.x, Amaterasu2dLayout.level2Y, tR.z, viewport).dy,
        )
        ..lineTo(
          camera.project(tL.x, Amaterasu2dLayout.level2Y, tL.z, viewport).dx,
          camera.project(tL.x, Amaterasu2dLayout.level2Y, tL.z, viewport).dy,
        )
        ..close();
      canvas
        ..drawPath(ramp, Paint()..color = CartographicPalette.quayStone)
        ..drawPath(ramp, ink);

      for (final sideOff in [-hw, hw]) {
        final gf = Amaterasu2dLayout.frToXZ(baseF + sideOff, rFoot);
        final gt = Amaterasu2dLayout.frToXZ(baseF + sideOff, rTop);
        final pF = camera.project(
          gf.x,
          Amaterasu2dLayout.level0Y,
          gf.z,
          viewport,
        );
        final pB = camera.project(
          gt.x,
          Amaterasu2dLayout.level0Y,
          gt.z,
          viewport,
        );
        final pT = camera.project(
          gt.x,
          Amaterasu2dLayout.level2Y,
          gt.z,
          viewport,
        );
        final cheek = Path()
          ..moveTo(pF.dx, pF.dy)
          ..lineTo(pB.dx, pB.dy)
          ..lineTo(pT.dx, pT.dy)
          ..close();
        canvas
          ..drawPath(cheek, Paint()..color = CartographicPalette.quayStoneShade)
          ..drawPath(cheek, ink);
      }

      const seSteps = 8;
      for (var k = 0; k < seSteps; k++) {
        final sr0 = rFoot - (k / seSteps) * (rFoot - rTop);
        final sr1 = rFoot - ((k + 1) / seSteps) * (rFoot - rTop);
        final prevY = k == 0
            ? Amaterasu2dLayout.level0Y
            : Amaterasu2dLayout.level0Y +
                  ((k - 1) / seSteps) *
                      (Amaterasu2dLayout.level2Y - Amaterasu2dLayout.level0Y);
        final y =
            Amaterasu2dLayout.level0Y +
            (k / seSteps) *
                (Amaterasu2dLayout.level2Y - Amaterasu2dLayout.level0Y);
        final a = Amaterasu2dLayout.frToXZ(baseF - hw, sr0);
        final b = Amaterasu2dLayout.frToXZ(baseF + hw, sr0);
        final c = Amaterasu2dLayout.frToXZ(baseF + hw, sr1);
        final d = Amaterasu2dLayout.frToXZ(baseF - hw, sr1);
        final pA0 = camera.project(a.x, prevY, a.z, viewport);
        final pB0 = camera.project(b.x, prevY, b.z, viewport);
        final pA1 = camera.project(a.x, y, a.z, viewport);
        final pB1 = camera.project(b.x, y, b.z, viewport);
        final pC1 = camera.project(c.x, y, c.z, viewport);
        final pD1 = camera.project(d.x, y, d.z, viewport);
        final riser = Path()
          ..moveTo(pA0.dx, pA0.dy)
          ..lineTo(pB0.dx, pB0.dy)
          ..lineTo(pB1.dx, pB1.dy)
          ..lineTo(pA1.dx, pA1.dy)
          ..close();
        final path = Path()
          ..moveTo(pA1.dx, pA1.dy)
          ..lineTo(pB1.dx, pB1.dy)
          ..lineTo(pC1.dx, pC1.dy)
          ..lineTo(pD1.dx, pD1.dy)
          ..close();
        canvas
          ..drawPath(riser, Paint()..color = CartographicPalette.quayStoneShade)
          ..drawPath(path, Paint()..color = CartographicPalette.plazaStone)
          ..drawPath(path, ink);
      }

      // Flanking stone curbs on S2/S3
      for (final sideOff in [-hw, hw]) {
        final gf = Amaterasu2dLayout.frToXZ(baseF + sideOff, rFoot);
        final gt = Amaterasu2dLayout.frToXZ(baseF + sideOff, rTop);
        canvas.drawLine(
          camera.project(gf.x, Amaterasu2dLayout.level0Y + 0.7, gf.z, viewport),
          camera.project(gt.x, Amaterasu2dLayout.level2Y + 0.7, gt.z, viewport),
          Paint()
            ..color = CartographicPalette.inkDark
            ..strokeWidth = math.max(1.5, strokeW * 1.2)
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    out.add((
      depth: p1Depth,
      draw: (canvas) {
        final s1Depth = camera.depthKey(s1Mid.x, s1Mid.z);
        final s2Depth = camera.depthKey(s2Mid.x, s2Mid.z);
        final s3Depth = camera.depthKey(s3Mid.x, s3Mid.z);

        // 1. Far-side staircases occluded behind P1 foundation
        if (s1Depth > p1Depth) drawS1(canvas);
        if (s2Depth > p1Depth) {
          drawSeStair(
            canvas,
            Amaterasu2dLayout.s2BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.s2TreadWidth,
            Amaterasu2dLayout.s2RTop,
            Amaterasu2dLayout.s2RFoot,
          );
        }
        if (s3Depth > p1Depth) {
          drawSeStair(
            canvas,
            Amaterasu2dLayout.s3BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.s3TreadWidth,
            Amaterasu2dLayout.s3RTop,
            Amaterasu2dLayout.s3RFoot,
          );
        }

        // 2. P1 solid masonry foundation (y: 0 -> 9.2)
        final corners = [cSW, cSE, cNE, cNW];
        final ink = Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW;

        for (var i = 0; i < 4; i++) {
          final j = (i + 1) % 4;
          final a0 = camera.project(
            corners[i].x,
            Amaterasu2dLayout.level0Y,
            corners[i].z,
            viewport,
          );
          final b0 = camera.project(
            corners[j].x,
            Amaterasu2dLayout.level0Y,
            corners[j].z,
            viewport,
          );
          final b1 = camera.project(
            corners[j].x,
            Amaterasu2dLayout.level2Y,
            corners[j].z,
            viewport,
          );
          final a1 = camera.project(
            corners[i].x,
            Amaterasu2dLayout.level2Y,
            corners[i].z,
            viewport,
          );
          final cross =
              (b0.dx - a0.dx) * (a1.dy - a0.dy) -
              (b0.dy - a0.dy) * (a1.dx - a0.dx);
          if (cross >= 0) continue;
          final nx = corners[j].z - corners[i].z;
          final nz = -(corners[j].x - corners[i].x);
          final lit = nx * 0.54 + nz * 0.61 >= 0;
          final p = Path()
            ..moveTo(a0.dx, a0.dy)
            ..lineTo(b0.dx, b0.dy)
            ..lineTo(b1.dx, b1.dy)
            ..lineTo(a1.dx, a1.dy)
            ..close();
          canvas
            ..drawPath(
              p,
              Paint()
                ..color = lit
                    ? CartographicPalette.quayStone
                    : CartographicPalette.quayStoneShade,
            )
            ..drawPath(p, ink);
        }

        final deck = Path();
        for (var i = 0; i < 4; i++) {
          final tp = camera.project(
            corners[i].x,
            Amaterasu2dLayout.level2Y,
            corners[i].z,
            viewport,
          );
          if (i == 0) {
            deck.moveTo(tp.dx, tp.dy);
          } else {
            deck.lineTo(tp.dx, tp.dy);
          }
        }
        deck.close();
        canvas
          ..drawPath(deck, Paint()..color = CartographicPalette.plazaStone)
          ..drawPath(deck, ink);

        // 3. Near-side staircases descending front/sides of P1
        if (s1Depth <= p1Depth) drawS1(canvas);
        if (s2Depth <= p1Depth) {
          drawSeStair(
            canvas,
            Amaterasu2dLayout.s2BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.s2TreadWidth,
            Amaterasu2dLayout.s2RTop,
            Amaterasu2dLayout.s2RFoot,
          );
        }
        if (s3Depth <= p1Depth) {
          drawSeStair(
            canvas,
            Amaterasu2dLayout.s3BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.s3TreadWidth,
            Amaterasu2dLayout.s3RTop,
            Amaterasu2dLayout.s3RFoot,
          );
        }

        // 4. Clipped P1 top-deck hatched shadows (Rotunda, turrets, parapets)
        final parapetRuns = _amaterasuP1ParapetRuns();
        if (hatchPaint != null) {
          final p1Shadow = Path();
          for (final b in terraceBuildings) {
            final bx = TsumaMapData.mapUToX(b.u);
            final bz = TsumaMapData.mapVToZ(b.v);
            if (b.id == 'temple_amaterasu_sun_rotunda') {
              TsumaBuildingRenderer.addSweptCircleShadow(
                p1Shadow,
                bx,
                bz,
                b.widthMeters * 0.5,
                Amaterasu2dLayout.level2Y,
                13,
                viewport,
                camera,
              );
            } else {
              TsumaBuildingRenderer.addSweptPolyShadow(
                p1Shadow,
                _orientedRect(
                  bx,
                  bz,
                  b.widthMeters * 0.5,
                  b.depthMeters * 0.5,
                  b.yawRadians,
                ),
                Amaterasu2dLayout.level2Y,
                9,
                viewport,
                camera,
              );
            }
          }
          for (final run in parapetRuns) {
            final a = Amaterasu2dLayout.frToXZ(run.f0, run.r0);
            final b = Amaterasu2dLayout.frToXZ(run.f1, run.r1);
            final len = _hypot(b.x - a.x, b.z - a.z);
            if (len < 0.2) continue;
            final nx = -(b.z - a.z) / len * 0.8;
            final nz = (b.x - a.x) / len * 0.8;
            TsumaBuildingRenderer.addSweptPolyShadow(
              p1Shadow,
              [
                (x: a.x - nx, z: a.z - nz),
                (x: b.x - nx, z: b.z - nz),
                (x: b.x + nx, z: b.z + nz),
                (x: a.x + nx, z: a.z + nz),
              ],
              Amaterasu2dLayout.level2Y,
              2.6,
              viewport,
              camera,
            );
          }
          canvas
            ..save()
            ..clipPath(deck)
            ..drawPath(p1Shadow, hatchPaint)
            ..restore();
        }

        // 5. Depth-sorted upper P1 structures (parapets, turrets, rotunda)
        final p1Items = <Tsuma2dDrawItem>[];

        for (final run in parapetRuns) {
          final a = Amaterasu2dLayout.frToXZ(run.f0, run.r0);
          final b = Amaterasu2dLayout.frToXZ(run.f1, run.r1);
          final len = _hypot(b.x - a.x, b.z - a.z);
          if (len < 0.2) continue;
          final segs = math.max(1, (len / 12.0).round());
          for (var s = 0; s < segs; s++) {
            final t0 = s / segs;
            final t1 = (s + 1) / segs;
            final sx0 = a.x + (b.x - a.x) * t0;
            final sz0 = a.z + (b.z - a.z) * t0;
            final sx1 = a.x + (b.x - a.x) * t1;
            final sz1 = a.z + (b.z - a.z) * t1;
            p1Items.add((
              depth: camera.depthKey((sx0 + sx1) * 0.5, (sz0 + sz1) * 0.5),
              draw: (c) => _drawWallSegment(
                c,
                viewport,
                camera,
                sx0,
                sz0,
                sx1,
                sz1,
                Amaterasu2dLayout.level2Y,
                2.6,
                1.6,
                isSeawall: false,
                capStart: s == 0,
                capEnd: s == segs - 1,
                drawStartPillar: false,
                drawEndPillar: false,
                strokeW: strokeW,
              ),
            ));
          }
        }

        // Ceremonial archways at tops of S2 & S3
        for (final archPt in [
          Amaterasu2dLayout.frToXZ(
            Amaterasu2dLayout.s2BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.p1RMax - 0.8,
          ),
          Amaterasu2dLayout.frToXZ(
            Amaterasu2dLayout.s3BaseF * Amaterasu2dLayout.scale,
            Amaterasu2dLayout.p1RMax - 0.8,
          ),
        ]) {
          p1Items.add((
            depth: camera.depthKey(archPt.x, archPt.z),
            draw: (c) => _drawTerraceArch(
              c,
              viewport,
              camera,
              archPt.x,
              Amaterasu2dLayout.level2Y,
              archPt.z,
              Amaterasu2dLayout.yawForward,
              strokeW,
            ),
          ));
        }

        for (final b in terraceBuildings) {
          final bx = TsumaMapData.mapUToX(b.u);
          final bz = TsumaMapData.mapVToZ(b.v);
          p1Items.add((
            depth: camera.depthKey(bx, bz),
            draw: (c) => TsumaBuildingRenderer.drawSingleBuilding(
              c,
              viewport,
              camera,
              b,
              strokeW,
            ),
          ));
        }

        for (final g in ascendingTorii) {
          final gx = TsumaMapData.mapUToX(g.u);
          final gz = TsumaMapData.mapVToZ(g.v);
          final baseY = _gateGroundY(g, gx, gz);
          p1Items.add((
            depth: camera.depthKey(gx, gz),
            draw: (c) =>
                _drawTorii(c, viewport, camera, g, gx, baseY, gz, strokeW),
          ));
        }

        p1Items.sort((a, b) => b.depth.compareTo(a.depth));
        for (final item in p1Items) {
          item.draw(canvas);
        }
      },
    ));
  }

  static void _drawTerraceArch(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double cx,
    double baseY,
    double cz,
    double yaw,
    double strokeW,
  ) {
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    const halfSpan = 2.1;
    const h = 4.6;
    final pL0 = camera.project(
      cx - halfSpan * c,
      baseY,
      cz + halfSpan * s,
      viewport,
    );
    final pR0 = camera.project(
      cx + halfSpan * c,
      baseY,
      cz - halfSpan * s,
      viewport,
    );
    final pL1 = camera.project(
      cx - halfSpan * c,
      baseY + h,
      cz + halfSpan * s,
      viewport,
    );
    final pR1 = camera.project(
      cx + halfSpan * c,
      baseY + h,
      cz - halfSpan * s,
      viewport,
    );
    final postW = math.max(1.8, 0.45 * camera.zoom);
    final postPaint = Paint()
      ..color = CartographicPalette.slateTorii
      ..strokeWidth = postW
      ..strokeCap = StrokeCap.round;
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = postW + strokeW
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(pL0, pL1, ink)
      ..drawLine(pR0, pR1, ink)
      ..drawLine(pL0, pL1, postPaint)
      ..drawLine(pR0, pR1, postPaint);

    final lintelL = pL1 + (pL1 - pR1) * 0.25;
    final lintelR = pR1 + (pR1 - pL1) * 0.25;
    canvas
      ..drawLine(lintelL, lintelR, ink..strokeWidth = postW * 1.1 + strokeW)
      ..drawLine(lintelL, lintelR, postPaint..strokeWidth = postW * 1.1);
  }

  static void _drawAcademyBoardwalk(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double x1,
    double z1,
    double baseY,
    double strokeW,
  ) {
    final len = _hypot(x1 - x0, z1 - z0);
    if (len < 0.2) return;
    const halfW = 1.65;
    final nx = -(z1 - z0) / len * halfW;
    final nz = (x1 - x0) / len * halfW;
    final deckY = baseY + 1.25;

    final postCount = math.max(2, (len / 4.5).round());
    final postPaint = Paint()
      ..color = CartographicPalette.pierTimberShade
      ..strokeWidth = math.max(1.2, 0.28 * camera.zoom);
    for (var i = 0; i <= postCount; i++) {
      final t = i / postCount;
      final px = x0 + (x1 - x0) * t;
      final pz = z0 + (z1 - z0) * t;
      for (final side in const [-0.85, 0.85]) {
        canvas.drawLine(
          camera.project(px + nx * side, deckY, pz + nz * side, viewport),
          camera.project(px + nx * side, baseY - 0.5, pz + nz * side, viewport),
          postPaint,
        );
      }
    }

    final pts = [
      camera.project(x0 - nx, deckY, z0 - nz, viewport),
      camera.project(x1 - nx, deckY, z1 - nz, viewport),
      camera.project(x1 + nx, deckY, z1 + nz, viewport),
      camera.project(x0 + nx, deckY, z0 + nz, viewport),
    ];
    final deck = Path()
      ..moveTo(pts[0].dx, pts[0].dy)
      ..lineTo(pts[1].dx, pts[1].dy)
      ..lineTo(pts[2].dx, pts[2].dy)
      ..lineTo(pts[3].dx, pts[3].dy)
      ..close();
    canvas
      ..drawPath(deck, Paint()..color = const Color(0xFF8C7354))
      ..drawPath(
        deck,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      );
  }

  static void _drawWallSegment(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double x1,
    double z1,
    double baseY,
    double height,
    double thickness, {
    required bool isSeawall,
    required bool capStart,
    required bool capEnd,
    required bool drawStartPillar,
    required bool drawEndPillar,
    required double strokeW,
  }) {
    final len = _hypot(x1 - x0, z1 - z0);
    if (len < 0.2) return;
    final tx = (x1 - x0) / len;
    final tz = (z1 - z0) / len;
    final nx = -tz * (thickness * 0.5);
    final nz = tx * (thickness * 0.5);

    final worldBot = [
      (x: x0 - nx, z: z0 - nz),
      (x: x1 - nx, z: z1 - nz),
      (x: x1 + nx, z: z1 + nz),
      (x: x0 + nx, z: z0 + nz),
    ];
    final bot = [
      for (final p in worldBot) camera.project(p.x, baseY, p.z, viewport),
    ];
    final top = [
      for (final p in worldBot)
        camera.project(p.x, baseY + height, p.z, viewport),
    ];

    final roofColor = isSeawall
        ? CartographicPalette.quayStoneShade
        : CartographicPalette.craneSlateLit;
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;

    for (var i = 0; i < 4; i++) {
      if (i == 1 && !capEnd) continue;
      if (i == 3 && !capStart) continue;
      final j = (i + 1) % 4;
      final cross =
          (bot[j].dx - bot[i].dx) * (top[i].dy - bot[i].dy) -
          (bot[j].dy - bot[i].dy) * (top[i].dx - bot[i].dx);
      if (cross >= 0) continue;
      final fnx = worldBot[j].z - worldBot[i].z;
      final fnz = -(worldBot[j].x - worldBot[i].x);
      final lit = fnx * 0.54 + fnz * 0.61 >= 0;
      final wallCol = isSeawall
          ? (lit
                ? CartographicPalette.quayStone
                : CartographicPalette.quayStoneShade)
          : (lit
                ? CartographicPalette.plasterLit
                : CartographicPalette.plasterShade);
      final side = Path()
        ..moveTo(bot[i].dx, bot[i].dy)
        ..lineTo(bot[j].dx, bot[j].dy)
        ..lineTo(top[j].dx, top[j].dy)
        ..lineTo(top[i].dx, top[i].dy)
        ..close();
      canvas.drawPath(side, Paint()..color = wallCol);
      if (i == 0 || i == 2) {
        canvas
          ..drawLine(bot[i], bot[j], ink)
          ..drawLine(top[i], top[j], ink);
        if (capStart) {
          canvas.drawLine(
            i == 0 ? bot[0] : bot[3],
            i == 0 ? top[0] : top[3],
            ink,
          );
        }
        if (capEnd) {
          canvas.drawLine(
            i == 0 ? bot[1] : bot[2],
            i == 0 ? top[1] : top[2],
            ink,
          );
        }
      } else {
        canvas.drawPath(side, ink);
      }
    }

    final cap = Path()
      ..moveTo(top[0].dx, top[0].dy)
      ..lineTo(top[1].dx, top[1].dy)
      ..lineTo(top[2].dx, top[2].dy)
      ..lineTo(top[3].dx, top[3].dy)
      ..close();
    canvas
      ..drawPath(cap, Paint()..color = roofColor)
      ..drawPath(
        cap,
        Paint()
          ..color = roofColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.65,
      )
      ..drawLine(top[0], top[1], ink)
      ..drawLine(top[2], top[3], ink);
    if (capEnd) canvas.drawLine(top[1], top[2], ink);
    if (capStart) canvas.drawLine(top[3], top[0], ink);

    void drawPillarAt(double px, double pz) {
      final pw = thickness * 0.85;
      final pH = height * 1.18;
      final yaw = math.atan2(-tz, tx);
      final pWorld = _orientedRect(px, pz, pw, pw, yaw);
      final pBot = [
        for (final pt in pWorld) camera.project(pt.x, baseY, pt.z, viewport),
      ];
      final pTop = [
        for (final pt in pWorld)
          camera.project(pt.x, baseY + pH, pt.z, viewport),
      ];
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) % 4;
        final cross =
            (pBot[j].dx - pBot[i].dx) * (pTop[i].dy - pBot[i].dy) -
            (pBot[j].dy - pBot[i].dy) * (pTop[i].dx - pBot[i].dx);
        if (cross >= 0) continue;
        final fnx = pWorld[j].z - pWorld[i].z;
        final fnz = -(pWorld[j].x - pWorld[i].x);
        final lit = fnx * 0.54 + fnz * 0.61 >= 0;
        final face = Path()
          ..moveTo(pBot[i].dx, pBot[i].dy)
          ..lineTo(pBot[j].dx, pBot[j].dy)
          ..lineTo(pTop[j].dx, pTop[j].dy)
          ..lineTo(pTop[i].dx, pTop[i].dy)
          ..close();
        canvas
          ..drawPath(
            face,
            Paint()
              ..color = lit
                  ? CartographicPalette.plasterLit
                  : CartographicPalette.plasterShade,
          )
          ..drawPath(face, ink);
      }
      final pCap = Path()
        ..moveTo(pTop[0].dx, pTop[0].dy)
        ..lineTo(pTop[1].dx, pTop[1].dy)
        ..lineTo(pTop[2].dx, pTop[2].dy)
        ..lineTo(pTop[3].dx, pTop[3].dy)
        ..close();
      canvas
        ..drawPath(pCap, Paint()..color = CartographicPalette.craneSlateShade)
        ..drawPath(pCap, ink);
    }

    if (!isSeawall && drawStartPillar) drawPillarAt(x0, z0);
    if (!isSeawall && drawEndPillar) drawPillarAt(x1, z1);
  }

  static void _drawPier(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double x1,
    double z1,
    double strokeW,
  ) {
    final len = _hypot(x1 - x0, z1 - z0);
    if (len < 0.2) return;
    final nx = -(z1 - z0) / len * (sp.widthMeters * 0.5);
    final nz = (x1 - x0) / len * (sp.widthMeters * 0.5);

    final sPath = Path()
      ..moveTo(
        camera.project(x0 - nx - 0.8, 0, z0 - nz - 1.2, viewport).dx,
        camera.project(x0 - nx - 0.8, 0, z0 - nz - 1.2, viewport).dy,
      )
      ..lineTo(
        camera.project(x1 - nx - 0.8, 0, z1 - nz - 1.2, viewport).dx,
        camera.project(x1 - nx - 0.8, 0, z1 - nz - 1.2, viewport).dy,
      )
      ..lineTo(
        camera.project(x1 + nx - 0.8, 0, z1 + nz - 1.2, viewport).dx,
        camera.project(x1 + nx - 0.8, 0, z1 + nz - 1.2, viewport).dy,
      )
      ..lineTo(
        camera.project(x0 + nx - 0.8, 0, z0 + nz - 1.2, viewport).dx,
        camera.project(x0 + nx - 0.8, 0, z0 + nz - 1.2, viewport).dy,
      )
      ..close();
    canvas.drawPath(sPath, Paint()..color = const Color(0x3D26343F));

    final postCount = math.max(2, (len / 3.2).round());
    final postPaint = Paint()
      ..color = CartographicPalette.pierTimberShade
      ..strokeWidth = math.max(1.5, 0.35 * camera.zoom)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= postCount; i++) {
      final t = i / postCount;
      final px = x0 + (x1 - x0) * t;
      final pz = z0 + (z1 - z0) * t;
      for (final side in const [-0.9, 0.9]) {
        final top = camera.project(
          px + nx * side,
          sp.deckY,
          pz + nz * side,
          viewport,
        );
        final bot = camera.project(
          px + nx * side,
          -0.1,
          pz + nz * side,
          viewport,
        );
        canvas.drawLine(top, bot, postPaint);
      }
    }

    final dPts = [
      camera.project(x0 - nx, sp.deckY, z0 - nz, viewport),
      camera.project(x1 - nx, sp.deckY, z1 - nz, viewport),
      camera.project(x1 + nx, sp.deckY, z1 + nz, viewport),
      camera.project(x0 + nx, sp.deckY, z0 + nz, viewport),
    ];
    final deck = Path()
      ..moveTo(dPts[0].dx, dPts[0].dy)
      ..lineTo(dPts[1].dx, dPts[1].dy)
      ..lineTo(dPts[2].dx, dPts[2].dy)
      ..lineTo(dPts[3].dx, dPts[3].dy)
      ..close();
    canvas
      ..drawPath(deck, Paint()..color = CartographicPalette.pierTimber)
      ..drawPath(
        deck,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      );
  }

  static void _drawTorii(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dGate g,
    double gx,
    double baseY,
    double gz,
    double strokeW,
  ) {
    final c = math.cos(g.yawRadians);
    final s = math.sin(g.yawRadians);
    final halfW = g.widthMeters * 0.42;
    final h = g.heightMeters;
    final isColossal = g.id.startsWith('torii_amaterasu_');
    final color = isColossal
        ? CartographicPalette.slateTorii
        : CartographicPalette.vermilionTorii;

    final wL = (x: gx - halfW * c, z: gz + halfW * s);
    final wR = (x: gx + halfW * c, z: gz - halfW * s);
    final pL0 = camera.project(wL.x, baseY, wL.z, viewport);
    final pR0 = camera.project(wR.x, baseY, wR.z, viewport);
    final pL1 = camera.project(
      gx - halfW * 0.92 * c,
      baseY + h,
      gz + halfW * 0.92 * s,
      viewport,
    );
    final pR1 = camera.project(
      gx + halfW * 0.92 * c,
      baseY + h,
      gz - halfW * 0.92 * s,
      viewport,
    );

    final colW = (g.widthMeters * 0.08 * camera.zoom).clamp(2.0, 7.5);
    final colPaint = Paint()
      ..color = color
      ..strokeWidth = colW
      ..strokeCap = StrokeCap.round;
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = colW + strokeW * 1.5
      ..strokeCap = StrokeCap.round;

    void drawPillar(Offset p0, Offset p1, double wx, double wz) {
      final plinthR = colW * 0.72;
      canvas
        ..drawOval(
          Rect.fromCenter(
            center: p0,
            width: plinthR * 2,
            height: plinthR * 2 * camera.pitchRatio,
          ),
          Paint()..color = CartographicPalette.quayStoneShade,
        )
        ..drawLine(p0, p1, ink)
        ..drawLine(p0, p1, colPaint);
    }

    final dL = camera.depthKey(wL.x, wL.z);
    final dR = camera.depthKey(wR.x, wR.z);
    if (dL >= dR) {
      drawPillar(pL0, pL1, wL.x, wL.z);
    } else {
      drawPillar(pR0, pR1, wR.x, wR.z);
    }

    // Cross tie-beam (nuki)
    final nukiL = Offset.lerp(pL0, pL1, 0.78)!;
    final nukiR = Offset.lerp(pR0, pR1, 0.78)!;
    canvas
      ..drawLine(nukiL, nukiR, ink..strokeWidth = colW * 0.8 + strokeW)
      ..drawLine(nukiL, nukiR, colPaint..strokeWidth = colW * 0.8);

    // Near pillar
    if (dL >= dR) {
      drawPillar(pR0, pR1, wR.x, wR.z);
    } else {
      drawPillar(pL0, pL1, wL.x, wL.z);
    }

    // 3D top lintel (kasagi) with depth thickness for edge-on silhouettes
    final kasagiSpan = halfW * 1.18;
    final kasagiDepth = math.max(0.95, g.depthMeters * 0.42);
    final kBot = _orientedRect(gx, gz, kasagiSpan, kasagiDepth, g.yawRadians);
    final kY0 = baseY + h * 0.94;
    final kY1 = baseY + h * 1.04;
    final kb = [
      for (final pt in kBot) camera.project(pt.x, kY0, pt.z, viewport),
    ];
    final kt = [
      for (final pt in kBot) camera.project(pt.x, kY1, pt.z, viewport),
    ];
    final kInk = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final cross =
          (kb[j].dx - kb[i].dx) * (kt[i].dy - kb[i].dy) -
          (kb[j].dy - kb[i].dy) * (kt[i].dx - kb[i].dx);
      if (cross >= 0) continue;
      final face = Path()
        ..moveTo(kb[i].dx, kb[i].dy)
        ..lineTo(kb[j].dx, kb[j].dy)
        ..lineTo(kt[j].dx, kt[j].dy)
        ..lineTo(kt[i].dx, kt[i].dy)
        ..close();
      canvas
        ..drawPath(face, Paint()..color = color)
        ..drawPath(face, kInk);
    }
    final kCap = Path()
      ..moveTo(kt[0].dx, kt[0].dy)
      ..lineTo(kt[1].dx, kt[1].dy)
      ..lineTo(kt[2].dx, kt[2].dy)
      ..lineTo(kt[3].dx, kt[3].dy)
      ..close();
    canvas
      ..drawPath(kCap, Paint()..color = const Color(0xFF282B2E))
      ..drawPath(kCap, kInk);
  }

  static void _drawGatehouse(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dGate g,
    double gx,
    double baseY,
    double gz,
    double strokeW, {
    bool showInterior = false,
  }) {
    if (g.kind == Tsuma2dGateKind.estateGate) {
      _drawNagayamonEstateGate(
        canvas,
        viewport,
        camera,
        g,
        gx,
        baseY,
        gz,
        strokeW,
        showInterior: showInterior,
      );
      return;
    }
    final hw = g.widthMeters * 0.5;
    final hd = g.depthMeters * 0.5;
    final xz = _orientedRect(gx, gz, hw, hd, g.yawRadians);
    final bot = [for (final p in xz) camera.project(p.x, baseY, p.z, viewport)];
    final wallH = g.heightMeters * 0.65;
    final top = [
      for (final p in xz) camera.project(p.x, baseY + wallH, p.z, viewport),
    ];
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;

    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final cross =
          (bot[j].dx - bot[i].dx) * (top[i].dy - bot[i].dy) -
          (bot[j].dy - bot[i].dy) * (top[i].dx - bot[i].dx);
      if (cross >= 0) continue;
      final fnx = xz[j].z - xz[i].z;
      final fnz = -(xz[j].x - xz[i].x);
      final lit = fnx * 0.54 + fnz * 0.61 >= 0;
      final wall = Path()
        ..moveTo(bot[i].dx, bot[i].dy)
        ..lineTo(bot[j].dx, bot[j].dy)
        ..lineTo(top[j].dx, top[j].dy)
        ..lineTo(top[i].dx, top[i].dy)
        ..close();
      canvas
        ..drawPath(
          wall,
          Paint()
            ..color = lit
                ? CartographicPalette.plasterLit
                : CartographicPalette.plasterShade,
        )
        ..drawPath(wall, ink);

      if (i.isEven) {
        final archC = Offset.lerp(bot[i], bot[j], 0.5)!;
        final archW = (bot[j] - bot[i]).distance * 0.28;
        final archH = (bot[i] - top[i]).distance * 0.62;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromCenter(
              center: Offset(archC.dx, archC.dy - archH * 0.45),
              width: archW,
              height: archH,
            ),
            topLeft: Radius.circular(archW * 0.5),
            topRight: Radius.circular(archW * 0.5),
          ),
          Paint()..color = const Color(0xFF23201E),
        );
      }
    }

    final eaveWorld = _orientedRect(gx, gz, hw * 1.14, hd * 1.14, g.yawRadians);
    _drawPyramidalRoofWorld(
      canvas,
      viewport,
      camera,
      eaveWorld,
      baseY + wallH,
      gx,
      baseY + g.heightMeters,
      gz,
      CartographicPalette.craneSlateLit,
      CartographicPalette.craneSlateShade,
      strokeW,
    );
  }

  static void _drawPyramidalRoofWorld(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<({double x, double z})> worldEave,
    double eaveY,
    double apexX,
    double apexY,
    double apexZ,
    Color lit,
    Color shade,
    double strokeW,
  ) {
    final n = worldEave.length;
    final eave = [
      for (final p in worldEave) camera.project(p.x, eaveY, p.z, viewport),
    ];
    final apex = camera.project(apexX, apexY, apexZ, viewport);
    final tris = <({double depth, Path path, Color color})>[];
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final mx = (worldEave[i].x + worldEave[j].x + apexX) / 3.0;
      final my = (eaveY * 2 + apexY) / 3.0;
      final mz = (worldEave[i].z + worldEave[j].z + apexZ) / 3.0;
      final isLit = TsumaBuildingRenderer.isFaceLit3d(
        worldEave[i].x,
        eaveY,
        worldEave[i].z,
        worldEave[j].x,
        eaveY,
        worldEave[j].z,
        apexX,
        apexY,
        apexZ,
        apexX,
        eaveY,
        apexZ,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      tris.add((
        depth:
            camera.depthKey(mx, mz) * camera.heightScale -
            my * camera.pitchRatio,
        path: Path()
          ..moveTo(eave[i].dx, eave[i].dy)
          ..lineTo(eave[j].dx, eave[j].dy)
          ..lineTo(apex.dx, apex.dy)
          ..close(),
        color: isLit ? lit : shade,
      ));
    }
    tris.sort((a, b) => b.depth.compareTo(a.depth));
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;
    for (final t in tris) {
      canvas
        ..drawPath(t.path, Paint()..color = t.color)
        ..drawPath(t.path, ink);
    }
  }

  static void _drawNagayamonEstateGate(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dGate g,
    double gx,
    double baseY,
    double gz,
    double strokeW, {
    required bool showInterior,
  }) {
    final hw = g.widthMeters * 0.5;
    final hd = g.depthMeters * 0.5;
    final bSW = strokeW * 0.78;
    final c = math.cos(g.yawRadians);
    final s = math.sin(g.yawRadians);
    ({double x, double z}) w2(double lx, double lz) =>
        (x: gx + lx * c + lz * s, z: gz - lx * s + lz * c);

    void drawPoly3(
      List<({double x, double y, double z})> pts,
      Color fill, {
      double? sw,
      Color? strokeColor,
    }) {
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final sp = camera.project(pts[i].x, pts[i].y, pts[i].z, viewport);
        if (i == 0) {
          path.moveTo(sp.dx, sp.dy);
        } else {
          path.lineTo(sp.dx, sp.dy);
        }
      }
      path.close();
      canvas
        ..drawPath(path, Paint()..color = fill)
        ..drawPath(
          path,
          Paint()
            ..color = strokeColor ?? CartographicPalette.inkDark
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw ?? bSW
            ..strokeJoin = StrokeJoin.round,
        );
    }

    void drawLine3(
      ({double x, double y, double z}) a,
      ({double x, double y, double z}) b,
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
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    Color lit3(
      ({double x, double y, double z}) a,
      ({double x, double y, double z}) b,
      ({double x, double y, double z}) cPt,
      double outX,
      double outY,
      double outZ,
      Color lit,
      Color shade,
    ) =>
        TsumaBuildingRenderer.isFaceLit3d(
          a.x,
          a.y,
          a.z,
          b.x,
          b.y,
          b.z,
          cPt.x,
          cPt.y,
          cPt.z,
          gx + outX,
          baseY + outY,
          gz + outZ,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        )
        ? lit
        : shade;

    // 1. Dressed ashlar stone plinth under estate nagayamon.
    const plinthH = 0.55;
    final slabY = baseY + plinthH;
    final pPts = _orientedRect(gx, gz, hw + 0.14, hd + 0.14, g.yawRadians);
    final plinthFaces = <({double depth, VoidCallback draw})>[];
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final a0 = (x: pPts[i].x, y: baseY, z: pPts[i].z);
      final a1 = (x: pPts[j].x, y: baseY, z: pPts[j].z);
      final a2 = (x: pPts[j].x, y: slabY, z: pPts[j].z);
      final a3 = (x: pPts[i].x, y: slabY, z: pPts[i].z);
      final mx = (a0.x + a1.x) * 0.5;
      final mz = (a0.z + a1.z) * 0.5;
      plinthFaces.add((
        depth: camera.depthKey(mx, mz),
        draw: () => drawPoly3(
          [a0, a1, a2, a3],
          lit3(
            a0,
            a1,
            a2,
            mx - gx,
            0,
            mz - gz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
          ),
        ),
      ));
    }
    plinthFaces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in plinthFaces) {
      f.draw();
    }

    final xz = _orientedRect(gx, gz, hw, hd, g.yawRadians);
    if (showInterior) {
      // Zero-furniture Nagayamon cutaway: central flagstone carriageway +
      // flanking tatami guardrooms + camera-yaw-aware cut perimeter walls.
      const cutFar = 1.45;
      const cutNear = 0.40;
      const wallThick = 0.34;
      const tatamiColor = Color(0xFFDAD0AC);
      const tatamiHeri = Color(0xFF394652);
      const flagstoneColor = Color(0xFFB5AD9C);
      const cedarColor = Color(0xFFC4A074);
      const pocheColor = Color(0xFF2C2620);

      ({double x, double y, double z}) gp(double u, double v, double y) {
        final wp = w2(-hw + g.widthMeters * u, -hd + g.depthMeters * v);
        return (x: wp.x, y: y, z: wp.z);
      }

      final camCenterD = camera.depthKey(gx, gz);
      final wallSpecs =
          [
              (i: 0, u0: 0.0, v0: 0.0, u1: 1.0, v1: 0.0, inU: 0.0, inV: 1.0),
              (i: 1, u0: 1.0, v0: 0.0, u1: 1.0, v1: 1.0, inU: -1.0, inV: 0.0),
              (i: 2, u0: 1.0, v0: 1.0, u1: 0.0, v1: 1.0, inU: 0.0, inV: -1.0),
              (i: 3, u0: 0.0, v0: 1.0, u1: 0.0, v1: 0.0, inU: 1.0, inV: 0.0),
            ].map((e) {
              final mid = gp((e.u0 + e.u1) * 0.5, (e.v0 + e.v1) * 0.5, slabY);
              final d = camera.depthKey(mid.x, mid.z);
              return (
                i: e.i,
                u0: e.u0,
                v0: e.v0,
                u1: e.u1,
                v1: e.v1,
                inU: e.inU,
                inV: e.inV,
                depth: d,
                isFar: d >= camCenterD,
              );
            }).toList()
            ..sort((a, b) => b.depth.compareTo(a.depth));

      void drawGateWall(
        ({
          int i,
          double u0,
          double v0,
          double u1,
          double v1,
          double inU,
          double inV,
          double depth,
          bool isFar,
        })
        e,
      ) {
        final h = e.isFar ? cutFar : cutNear;
        final tU = e.inU * (wallThick / g.widthMeters);
        final tV = e.inV * (wallThick / g.depthMeters);
        final p0 = gp(e.u0, e.v0, slabY);
        final p1 = gp(e.u1, e.v1, slabY);
        final p2 = gp(e.u1, e.v1, slabY + h);
        final p3 = gp(e.u0, e.v0, slabY + h);
        final in0 = gp(e.u0 + tU, e.v0 + tV, slabY);
        final in1 = gp(e.u1 + tU, e.v1 + tV, slabY);
        final in2 = gp(e.u1 + tU, e.v1 + tV, slabY + h);
        final in3 = gp(e.u0 + tU, e.v0 + tV, slabY + h);
        drawPoly3(
          [p0, p1, p2, p3],
          e.isFar
              ? CartographicPalette.plasterLit
              : CartographicPalette.plasterShade,
        );
        if (e.isFar) {
          drawPoly3([in0, in1, in2, in3], CartographicPalette.plasterShade);
          drawPoly3([p0, in0, in3, p3], pocheColor, strokeColor: pocheColor);
          drawPoly3([p1, in1, in2, p2], pocheColor, strokeColor: pocheColor);
        }
        if (e.i.isEven) {
          for (final seg in const [(0.0, 0.33), (0.67, 1.0)]) {
            final q3 = gp(e.u0 + (e.u1 - e.u0) * seg.$1, e.v0, slabY + h);
            final q2 = gp(e.u0 + (e.u1 - e.u0) * seg.$2, e.v1, slabY + h);
            drawPoly3([
              q3,
              q2,
              gp(e.u0 + (e.u1 - e.u0) * seg.$2 + tU, e.v1 + tV, slabY + h),
              gp(e.u0 + (e.u1 - e.u0) * seg.$1 + tU, e.v0 + tV, slabY + h),
            ], pocheColor);
          }
          drawPoly3([
            gp(e.u0 + (e.u1 - e.u0) * 0.33, e.v0, slabY + 0.04),
            gp(e.u0 + (e.u1 - e.u0) * 0.67, e.v1, slabY + 0.04),
            gp(e.u0 + (e.u1 - e.u0) * 0.67 + tU, e.v1 + tV, slabY + 0.04),
            gp(e.u0 + (e.u1 - e.u0) * 0.33 + tU, e.v0 + tV, slabY + 0.04),
          ], cedarColor);
        } else {
          drawPoly3([p3, p2, in2, in3], pocheColor);
        }
      }

      wallSpecs.where((e) => e.isFar).forEach(drawGateWall);
      // Flanking guardroom tatami + central flagstone carriageway.
      for (final xRange in const [(0.04, 0.33), (0.67, 0.96)]) {
        drawPoly3(
          [
            gp(xRange.$1, 0.05, slabY + 0.02),
            gp(xRange.$2, 0.05, slabY + 0.02),
            gp(xRange.$2, 0.95, slabY + 0.02),
            gp(xRange.$1, 0.95, slabY + 0.02),
          ],
          tatamiColor,
          strokeColor: tatamiHeri,
        );
        drawLine3(
          gp(xRange.$1, 0.50, slabY + 0.03),
          gp(xRange.$2, 0.50, slabY + 0.03),
          tatamiHeri.withValues(alpha: 0.72),
          bSW * 0.55,
        );
      }
      drawPoly3([
        gp(0.33, 0.03, slabY + 0.01),
        gp(0.67, 0.03, slabY + 0.01),
        gp(0.67, 0.97, slabY + 0.01),
        gp(0.33, 0.97, slabY + 0.01),
      ], flagstoneColor);
      // Guardroom interior timber grille dividers flanking carriageway.
      for (final uLine in const [0.33, 0.67]) {
        for (final seg in const [(0.05, 0.42), (0.62, 0.95)]) {
          drawPoly3([
            gp(uLine, seg.$1, slabY),
            gp(uLine, seg.$2, slabY),
            gp(uLine, seg.$2, slabY + 1.15),
            gp(uLine, seg.$1, slabY + 1.15),
          ], CartographicPalette.pierTimber);
          drawLine3(
            gp(uLine, seg.$1, slabY + 1.15),
            gp(uLine, seg.$2, slabY + 1.15),
            pocheColor,
            bSW * 1.4,
          );
        }
      }
      wallSpecs.where((e) => !e.isFar).forEach(drawGateWall);
      return;
    }

    // 2. Exterior nagayamon timber-and-plaster guardhouse walls.
    final wallH = g.heightMeters * 0.56;
    final yTop = slabY + wallH;
    final wainY = slabY + wallH * 0.30;
    final wallFaces = <({double depth, VoidCallback draw})>[];
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final botI = camera.project(xz[i].x, slabY, xz[i].z, viewport);
      final botJ = camera.project(xz[j].x, slabY, xz[j].z, viewport);
      final topI = camera.project(xz[i].x, yTop, xz[i].z, viewport);
      final cross =
          (botJ.dx - botI.dx) * (topI.dy - botI.dy) -
          (botJ.dy - botI.dy) * (topI.dx - botI.dx);
      if (cross >= 0) continue;
      final mx = (xz[i].x + xz[j].x) * 0.5;
      final mz = (xz[i].z + xz[j].z) * 0.5;
      wallFaces.add((
        depth: camera.depthKey(mx, mz),
        draw: () {
          ({double x, double y, double z}) ep(double u, double y) => (
            x: xz[i].x + (xz[j].x - xz[i].x) * u,
            y: y,
            z: xz[i].z + (xz[j].z - xz[i].z) * u,
          );
          final p0 = ep(0, slabY);
          final p1 = ep(1, slabY);
          final p2 = ep(1, yTop);
          final wFill = lit3(
            p0,
            p1,
            p2,
            mx - gx,
            0,
            mz - gz,
            CartographicPalette.plasterLit,
            CartographicPalette.plasterShade,
          );
          final tFill = lit3(
            p0,
            p1,
            p2,
            mx - gx,
            0,
            mz - gz,
            CartographicPalette.pierTimber,
            CartographicPalette.pierTimberShade,
          );
          drawPoly3([p0, p1, p2, ep(0, yTop)], wFill);
          drawPoly3([p0, p1, ep(1, wainY), ep(0, wainY)], tFill);
          drawLine3(
            ep(0, yTop - 0.14),
            ep(1, yTop - 0.14),
            CartographicPalette.pierTimberShade,
            bSW * 1.9,
          );
          if (i.isEven) {
            // Vertical timber posts at 0, 0.33, 0.67, 1.0.
            for (final pu in const [0.0, 0.33, 0.67, 1.0]) {
              drawLine3(
                ep(pu, slabY),
                ep(pu, yTop),
                CartographicPalette.pierTimberShade,
                bSW * 1.8,
              );
            }
            // Flanking barred bansho-mado guard windows.
            final winBot = slabY + wallH * 0.36;
            final winTop = slabY + wallH * 0.78;
            for (final wSpan in const [(0.08, 0.26), (0.74, 0.92)]) {
              drawPoly3([
                ep(wSpan.$1, winBot),
                ep(wSpan.$2, winBot),
                ep(wSpan.$2, winTop),
                ep(wSpan.$1, winTop),
              ], const Color(0xFF2B2520));
              for (var k = 1; k < 5; k++) {
                final u = wSpan.$1 + (wSpan.$2 - wSpan.$1) * (k / 5);
                drawLine3(
                  ep(u, winBot),
                  ep(u, winTop),
                  CartographicPalette.pierTimber,
                  bSW * 0.7,
                );
              }
            }
            // Central rectangular recessed cedar carriageway + double gates.
            final doorBot = slabY;
            final doorTop = slabY + wallH * 0.78;
            drawPoly3([
              ep(0.36, doorBot),
              ep(0.64, doorBot),
              ep(0.64, doorTop),
              ep(0.36, doorTop),
            ], const Color(0xFF473729));
            drawLine3(
              ep(0.50, doorBot),
              ep(0.50, doorTop),
              CartographicPalette.inkDark,
              bSW * 1.0,
            );
            for (final hy in const [0.24, 0.66]) {
              final yy = doorBot + (doorTop - doorBot) * hy;
              drawLine3(
                ep(0.36, yy),
                ep(0.45, yy),
                CartographicPalette.inkDark,
                bSW * 1.4,
              );
              drawLine3(
                ep(0.55, yy),
                ep(0.64, yy),
                CartographicPalette.inkDark,
                bSW * 1.4,
              );
            }
            drawLine3(
              ep(0.34, doorTop + 0.14),
              ep(0.66, doorTop + 0.14),
              CartographicPalette.pierTimberShade,
              bSW * 2.2,
            );
          } else {
            drawLine3(
              ep(0, slabY),
              ep(0, yTop),
              CartographicPalette.pierTimberShade,
              bSW * 1.7,
            );
            drawLine3(
              ep(1, slabY),
              ep(1, yTop),
              CartographicPalette.pierTimberShade,
              bSW * 1.7,
            );
          }
        },
      ));
    }
    wallFaces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in wallFaces) {
      f.draw();
    }

    // 3. Pitched Edo nagayamon roof with horizontal ridge along long axis.
    final eHW = hw + 1.05;
    final eHD = hd + 1.05;
    final ePts = _orientedRect(gx, gz, eHW, eHD, g.yawRadians);
    final ridgeH = g.heightMeters * 0.38;
    final ridgeY = yTop + ridgeH;
    final ridgeHalf = math.max<double>(1.5, eHW * 0.72);
    final rw0 = w2(-ridgeHalf, 0);
    final rw1 = w2(ridgeHalf, 0);
    final r0 = (x: rw0.x, y: ridgeY, z: rw0.z);
    final r1 = (x: rw1.x, y: ridgeY, z: rw1.z);

    double d3(double mx, double my, double mz) =>
        camera.depthKey(mx, mz) * camera.heightScale - my * camera.pitchRatio;

    final roofFaces = <({double depth, VoidCallback draw})>[];
    for (final sp in [(0, 1, r0, r1), (2, 3, r1, r0)]) {
      final p0 = (x: ePts[sp.$1].x, y: yTop, z: ePts[sp.$1].z);
      final p1 = (x: ePts[sp.$2].x, y: yTop, z: ePts[sp.$2].z);
      final mx = (p0.x + p1.x + sp.$3.x + sp.$4.x) * 0.25;
      final mz = (p0.z + p1.z + sp.$3.z + sp.$4.z) * 0.25;
      roofFaces.add((
        depth: d3(mx, (yTop + ridgeY) * 0.5, mz),
        draw: () {
          drawPoly3(
            [p0, p1, sp.$4, sp.$3],
            lit3(
              p0,
              p1,
              sp.$4,
              mx - gx,
              0.85,
              mz - gz,
              CartographicPalette.craneSlateLit,
              CartographicPalette.craneSlateShade,
            ),
          );
          final ribs = (g.widthMeters / 1.15).round().clamp(5, 18);
          for (var k = 1; k < ribs; k++) {
            final t = k / ribs;
            drawLine3(
              (
                x: p0.x + (p1.x - p0.x) * t,
                y: yTop,
                z: p0.z + (p1.z - p0.z) * t,
              ),
              (
                x: sp.$3.x + (sp.$4.x - sp.$3.x) * t,
                y: ridgeY,
                z: sp.$3.z + (sp.$4.z - sp.$3.z) * t,
              ),
              CartographicPalette.inkDark.withValues(alpha: 0.35),
              bSW * 0.52,
            );
          }
        },
      ));
    }
    for (final ep in [(3, 0, r0), (1, 2, r1)]) {
      final p0 = (x: ePts[ep.$1].x, y: yTop, z: ePts[ep.$1].z);
      final p1 = (x: ePts[ep.$2].x, y: yTop, z: ePts[ep.$2].z);
      final rr = ep.$3;
      final mx = (p0.x + p1.x + rr.x) / 3.0;
      final mz = (p0.z + p1.z + rr.z) / 3.0;
      roofFaces.add((
        depth: d3(mx, (yTop * 2 + ridgeY) / 3.0, mz),
        draw: () => drawPoly3(
          [p0, p1, rr],
          lit3(
            p0,
            p1,
            rr,
            mx - gx,
            0.75,
            mz - gz,
            CartographicPalette.craneSlateLit,
            CartographicPalette.craneSlateShade,
          ),
        ),
      ));
    }
    roofFaces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final rf in roofFaces) {
      rf.draw();
    }
    drawLine3(r0, r1, CartographicPalette.inkDark, bSW * 2.8);
    drawLine3(r0, r1, CartographicPalette.plasterLit, bSW * 1.5);
  }
}
