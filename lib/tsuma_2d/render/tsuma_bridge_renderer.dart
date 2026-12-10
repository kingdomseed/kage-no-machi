import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_renderer.dart';
import 'package:material_ui/material_ui.dart';

enum _BridgeStyle {
  stoneDrum,
  woodenFootbridge,
  coveredGallery,
  waterwheelGallery,
}

typedef _Pt3 = ({double x, double y, double z});

/// Renders all 13 bridges of Tsuma across four architectural archetypes with
/// dynamic 360-degree depth sorting, NE world sun shading, and cast shadows.
abstract final class TsumaBridgeRenderer {
  static _BridgeStyle _styleFor(Tsuma2dSpan sp) {
    if (sp.hasWaterwheel) return _BridgeStyle.waterwheelGallery;
    if (sp.covered) return _BridgeStyle.coveredGallery;
    if (sp.id == 'bridge_shrine_upper' ||
        sp.id == 'bridge_shrine_lower' ||
        sp.id == 'bridge_little_khanbulak') {
      return _BridgeStyle.woodenFootbridge;
    }
    return _BridgeStyle.stoneDrum;
  }

  static bool _isOpenColonnade(String id) =>
      id == 'bridge_twin_upper' || id == 'bridge_twin_lower';

  static bool _isVermilionRail(String id) =>
      id == 'bridge_shrine_upper' || id == 'bridge_little_khanbulak';

  /// Adds swept abutment shadows on y = 0 for every bridge into [shadowPath].
  static void addAbutmentShadows(
    Path shadowPath,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    for (final sp in TsumaMapData.spans) {
      if (!sp.isBridge) continue;
      final x0 = TsumaMapData.mapUToX(sp.u0);
      final z0 = TsumaMapData.mapVToZ(sp.v0);
      final x1 = TsumaMapData.mapUToX(sp.u1);
      final z1 = TsumaMapData.mapVToZ(sp.v1);
      final dx = x1 - x0;
      final dz = z1 - z0;
      final len = math.sqrt(dx * dx + dz * dz);
      if (len < 1e-4) continue;
      final tx = dx / len;
      final tz = dz / len;
      final nx = -tz;
      final nz = tx;
      final hw = sp.widthMeters * 0.5 * (sp.covered ? 1.32 : 1.18);
      final abutLen = math.min<double>(len * 0.13, sp.covered ? 4.8 : 4.2);
      final abutH = sp.covered ? 4.4 : 2.1;

      void addEnd(double ax, double az, double dir) {
        final bx = ax + tx * dir * abutLen;
        final bz = az + tz * dir * abutLen;
        final poly = <({double x, double z})>[
          (x: ax - nx * hw, z: az - nz * hw),
          (x: bx - nx * hw, z: bz - nz * hw),
          (x: bx + nx * hw, z: bz + nz * hw),
          (x: ax + nx * hw, z: az + nz * hw),
        ];
        TsumaBuildingRenderer.addSweptPolyShadow(
          shadowPath,
          poly,
          0,
          abutH,
          viewport,
          camera,
        );
      }

      addEnd(x0, z0, 1);
      if (!sp.hasWaterwheel) {
        addEnd(x1, z1, -1);
      }
    }
  }

  /// Draws a single bridge [sp] spanning ([x0],[z0]) -> ([x1],[z1]).
  static void drawBridge(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double x1,
    double z1,
    double animTime,
    double strokeW,
  ) {
    final dx = x1 - x0;
    final dz = z1 - z0;
    final len = math.sqrt(dx * dx + dz * dz);
    if (len < 1e-4) return;
    final tx = dx / len;
    final tz = dz / len;
    final nx = -tz;
    final nz = tx;

    // Determine which side (+n or -n) is farther from the camera.
    final mx = (x0 + x1) * 0.5;
    final mz = (z0 + z1) * 0.5;
    final dPlus = camera.depthKey(mx + nx, mz + nz);
    final dMinus = camera.depthKey(mx - nx, mz - nz);
    final farSign = dPlus >= dMinus ? 1.0 : -1.0;
    final nearSign = -farSign;

    // Determine which end (u=0 vs u=1) is farther from the camera.
    final startIsFar = camera.depthKey(x0, z0) >= camera.depthKey(x1, z1);

    final style = _styleFor(sp);
    switch (style) {
      case _BridgeStyle.stoneDrum:
        _drawStoneDrum(
          canvas,
          viewport,
          camera,
          sp,
          x0,
          z0,
          tx,
          tz,
          nx,
          nz,
          len,
          farSign,
          nearSign,
          startIsFar,
          strokeW,
        );
      case _BridgeStyle.woodenFootbridge:
        _drawWoodenFootbridge(
          canvas,
          viewport,
          camera,
          sp,
          x0,
          z0,
          tx,
          tz,
          nx,
          nz,
          len,
          farSign,
          nearSign,
          startIsFar,
          strokeW,
        );
      case _BridgeStyle.coveredGallery:
        _drawCoveredGallery(
          canvas,
          viewport,
          camera,
          sp,
          x0,
          z0,
          tx,
          tz,
          nx,
          nz,
          len,
          farSign,
          nearSign,
          startIsFar,
          strokeW,
        );
      case _BridgeStyle.waterwheelGallery:
        _drawWaterwheelMillBridge(
          canvas,
          viewport,
          camera,
          sp,
          x0,
          z0,
          tx,
          tz,
          nx,
          nz,
          len,
          farSign,
          nearSign,
          startIsFar,
          animTime,
          strokeW,
        );
    }
  }

  static _Pt3 _pt(
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double along,
    double side,
    double y,
  ) => (x: x0 + tx * along + nx * side, y: y, z: z0 + tz * along + nz * side);

  /// Shades a quad/triangle against the unified NE world sun using an explicit
  /// outward hint vector ([outX], [outY], [outZ]).
  static Color _litFaceColor(
    _Pt3 a,
    _Pt3 b,
    _Pt3 c,
    double outX,
    double outY,
    double outZ,
    Color lit,
    Color shade, {
    double threshold = 0.0,
    double sunX = 0.5396,
    double sunZ = 0.6096,
  }) {
    final ux = b.x - a.x;
    final uy = b.y - a.y;
    final uz = b.z - a.z;
    final vx = c.x - a.x;
    final vy = c.y - a.y;
    final vz = c.z - a.z;
    var cx = uy * vz - uz * vy;
    var cy = uz * vx - ux * vz;
    var cz = ux * vy - uy * vx;
    if (cx * outX + cy * outY + cz * outZ < 0) {
      cx = -cx;
      cy = -cy;
      cz = -cz;
    }
    final norm = math.sqrt(cx * cx + cy * cy + cz * cz);
    if (norm < 1e-6) return lit;
    final dot = (cx * sunX + cy * 0.5796 + cz * sunZ) / norm;
    return dot >= threshold ? lit : shade;
  }

  static void _drawQuad(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    _Pt3 a,
    _Pt3 b,
    _Pt3 c,
    _Pt3 d,
    Color fill, {
    double? strokeWidth,
    Color strokeColor = CartographicPalette.inkDark,
  }) {
    final p0 = camera.project(a.x, a.y, a.z, viewport);
    final p1 = camera.project(b.x, b.y, b.z, viewport);
    final p2 = camera.project(c.x, c.y, c.z, viewport);
    final p3 = camera.project(d.x, d.y, d.z, viewport);
    final path = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );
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

  static void _drawPoly(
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
    canvas.drawPath(
      path,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );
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

  static void _drawLine3d(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    _Pt3 a,
    _Pt3 b,
    Color color,
    double width,
  ) {
    final p0 = camera.project(a.x, a.y, a.z, viewport);
    final p1 = camera.project(b.x, b.y, b.z, viewport);
    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  static void _drawWaterShadow(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double halfW,
    double shadowH,
  ) {
    final poly = <({double x, double z})>[
      (x: x0 - nx * halfW, z: z0 - nz * halfW),
      (x: x0 + tx * len - nx * halfW, z: z0 + tz * len - nz * halfW),
      (x: x0 + tx * len + nx * halfW, z: z0 + tz * len + nz * halfW),
      (x: x0 + nx * halfW, z: z0 + nz * halfW),
    ];
    final shadowPath = Path();
    TsumaBuildingRenderer.addSweptPolyShadow(
      shadowPath,
      poly,
      0,
      shadowH,
      viewport,
      camera,
    );
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = const Color(0x38192B38)
        ..style = PaintingStyle.fill,
    );

    // Direct under-bridge arch shadow directly over river water.
    _drawQuad(
      canvas,
      viewport,
      camera,
      _pt(x0, z0, tx, tz, nx, nz, len * 0.12, -halfW, 0),
      _pt(x0, z0, tx, tz, nx, nz, len * 0.88, -halfW, 0),
      _pt(x0, z0, tx, tz, nx, nz, len * 0.88, halfW, 0),
      _pt(x0, z0, tx, tz, nx, nz, len * 0.12, halfW, 0),
      const Color(0x4215242E),
    );
  }

  static void _drawAbutmentBlock(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double aStart,
    double aEnd,
    double halfW,
    double topY,
    double farSign,
    double nearSign,
    bool outerEndIsStart,
    double strokeW,
  ) {
    final bSW = strokeW * 0.75;
    const stoneLit = CartographicPalette.quayStone;
    const stoneShade = CartographicPalette.quayStoneShade;
    const capLit = CartographicPalette.plazaStone;
    const capShade = CartographicPalette.quayStone;
    final riverDir = outerEndIsStart ? 1.0 : -1.0;

    final t0 = _pt(x0, z0, tx, tz, nx, nz, aStart, -halfW, topY);
    final t1 = _pt(x0, z0, tx, tz, nx, nz, aEnd, -halfW, topY);
    final t2 = _pt(x0, z0, tx, tz, nx, nz, aEnd, halfW, topY);
    final t3 = _pt(x0, z0, tx, tz, nx, nz, aStart, halfW, topY);

    void drawSide(double sign) {
      final s0 = _pt(x0, z0, tx, tz, nx, nz, aStart, sign * halfW, 0);
      final s1 = _pt(x0, z0, tx, tz, nx, nz, aEnd, sign * halfW, 0);
      final s2 = _pt(x0, z0, tx, tz, nx, nz, aEnd, sign * halfW, topY);
      final s3 = _pt(x0, z0, tx, tz, nx, nz, aStart, sign * halfW, topY);
      final col = _litFaceColor(
        s0,
        s1,
        s2,
        sign * nx,
        0,
        sign * nz,
        stoneLit,
        stoneShade,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      _drawQuad(
        canvas,
        viewport,
        camera,
        s0,
        s1,
        s2,
        s3,
        col,
        strokeWidth: bSW,
      );
      // Cut-stone ashlar horizontal course line.
      final midY = topY * 0.52;
      _drawLine3d(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, aStart, sign * halfW, midY),
        _pt(x0, z0, tx, tz, nx, nz, aEnd, sign * halfW, midY),
        CartographicPalette.inkSoft.withValues(alpha: 0.65),
        bSW * 0.65,
      );
    }

    void drawRiverFace() {
      final riverAlong = outerEndIsStart ? aEnd : aStart;
      final r0 = _pt(x0, z0, tx, tz, nx, nz, riverAlong, -halfW, 0);
      final r1 = _pt(x0, z0, tx, tz, nx, nz, riverAlong, halfW, 0);
      final r2 = _pt(x0, z0, tx, tz, nx, nz, riverAlong, halfW, topY);
      final r3 = _pt(x0, z0, tx, tz, nx, nz, riverAlong, -halfW, topY);
      final col = _litFaceColor(
        r0,
        r1,
        r2,
        riverDir * tx,
        0,
        riverDir * tz,
        stoneLit,
        stoneShade,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      _drawQuad(
        canvas,
        viewport,
        camera,
        r0,
        r1,
        r2,
        r3,
        col,
        strokeWidth: bSW,
      );
    }

    drawSide(farSign);
    drawRiverFace();
    _drawQuad(
      canvas,
      viewport,
      camera,
      t0,
      t1,
      t2,
      t3,
      _litFaceColor(
        t0,
        t1,
        t2,
        0,
        1,
        0,
        capLit,
        capShade,
        threshold: 0.34,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      ),
      strokeWidth: bSW,
    );
    drawSide(nearSign);
  }

  static void _drawGiboshiFinial(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    _Pt3 topBase,
    double budH,
    double radiusM,
    double strokeW,
    Color bodyColor,
    Color highlightColor,
  ) {
    final pBase = camera.project(topBase.x, topBase.y, topBase.z, viewport);
    final pMid = camera.project(
      topBase.x,
      topBase.y + budH * 0.48,
      topBase.z,
      viewport,
    );
    final pTip = camera.project(
      topBase.x,
      topBase.y + budH,
      topBase.z,
      viewport,
    );
    final halfPx = math.max<double>(1.8, radiusM * camera.zoom);
    final budPath = Path()
      ..moveTo(pBase.dx - halfPx * 0.65, pBase.dy)
      ..lineTo(pMid.dx - halfPx, pMid.dy)
      ..lineTo(pTip.dx, pTip.dy)
      ..lineTo(pMid.dx + halfPx, pMid.dy)
      ..lineTo(pBase.dx + halfPx * 0.65, pBase.dy)
      ..close();
    canvas
      ..drawPath(
        budPath,
        Paint()
          ..color = bodyColor
          ..style = PaintingStyle.fill,
      )
      ..drawPath(
        budPath,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW * 0.65
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(
        Offset(pMid.dx + halfPx * 0.15, (pMid.dy + pTip.dy) * 0.5),
        math.max<double>(0.8, halfPx * 0.28),
        Paint()
          ..color = highlightColor
          ..style = PaintingStyle.fill,
      );
  }

  // =========================================================================
  // 1. Stone & Timber Arched Drum Bridge (g01_gate_of_tsuma_bridge.jpg)
  // =========================================================================
  static void _drawStoneDrum(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double farSign,
    double nearSign,
    bool startIsFar,
    double strokeW,
  ) {
    final hw = sp.widthMeters * 0.5 * 1.18;
    const baseY = 1.6;
    final crownRise = math.min<double>(4.2, math.max<double>(2.4, len * 0.088));
    final bSW = strokeW * 0.78;

    _drawWaterShadow(
      canvas,
      viewport,
      camera,
      x0,
      z0,
      tx,
      tz,
      nx,
      nz,
      len,
      hw,
      baseY + crownRise + 2.0,
    );

    double archY(double t) => baseY + crownRise * math.sin(t * math.pi);

    const segs = 12;
    final abutLen = math.min<double>(len * 0.13, 4.4);
    const abutTop = baseY + 0.15;

    // Painter's order: draw BOTH cut-stone bank abutments FIRST so the arch
    // deck and sandstone parapets seat cleanly on top of them.
    if (startIsFar) {
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        0,
        abutLen,
        hw * 1.08,
        abutTop,
        farSign,
        nearSign,
        true,
        strokeW,
      );
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        len - abutLen,
        len,
        hw * 1.08,
        abutTop,
        farSign,
        nearSign,
        false,
        strokeW,
      );
    } else {
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        len - abutLen,
        len,
        hw * 1.08,
        abutTop,
        farSign,
        nearSign,
        false,
        strokeW,
      );
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        0,
        abutLen,
        hw * 1.08,
        abutTop,
        farSign,
        nearSign,
        true,
        strokeW,
      );
    }

    // Dark-timber curved arched rib + bold diagonal spandrel struts.
    void drawArchSupport(double sideSign) {
      final side = sideSign * hw;
      final ribPts = <_Pt3>[];
      final botPts = <_Pt3>[];
      for (var i = 0; i <= segs; i++) {
        final t = 0.08 + (0.84 * i / segs);
        final a = len * t;
        final top = archY(t) - 0.12;
        final bot = math.max<double>(0.2, top - 0.85);
        ribPts.add(_pt(x0, z0, tx, tz, nx, nz, a, side, top));
        botPts.add(_pt(x0, z0, tx, tz, nx, nz, a, side, bot));
      }
      for (var i = 0; i < segs; i++) {
        final col = _litFaceColor(
          botPts[i],
          botPts[i + 1],
          ribPts[i + 1],
          sideSign * nx,
          0,
          sideSign * nz,
          CartographicPalette.pierTimber,
          CartographicPalette.pierTimberShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        );
        _drawQuad(
          canvas,
          viewport,
          camera,
          botPts[i],
          botPts[i + 1],
          ribPts[i + 1],
          ribPts[i],
          col,
          strokeWidth: bSW * 0.78,
        );
      }
      for (final tStrut in const [0.18, 0.30, 0.70, 0.82]) {
        final aTop = len * tStrut;
        final aBot = len * (tStrut < 0.5 ? 0.11 : 0.89);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, aBot, side, 0.25),
          _pt(x0, z0, tx, tz, nx, nz, aTop, side, archY(tStrut) - 0.30),
          CartographicPalette.pierTimberShade,
          bSW * 2.5,
        );
      }
    }

    // Sandstone parapet wall + slate coping + weathered bronze giboshi finials.
    void drawParapet(double sideSign) {
      final sideOut = sideSign * (hw + 0.22);
      final sideIn = sideSign * (hw - 0.26);
      const wallH = 1.75;
      const copeH = 0.34;
      const wallLit = Color(0xFFE8DEC8);
      const wallShade = Color(0xFFC4B89E);

      final idxs = List<int>.generate(segs, (i) => i);
      if (!startIsFar) {
        idxs.sort((a, b) => b.compareTo(a));
      }

      for (final i in idxs) {
        final t0 = i / segs;
        final t1 = (i + 1) / segs;
        final a0 = len * t0;
        final a1 = len * t1;
        final y0 = archY(t0);
        final y1 = archY(t1);

        final o0 = _pt(x0, z0, tx, tz, nx, nz, a0, sideOut, y0);
        final o1 = _pt(x0, z0, tx, tz, nx, nz, a1, sideOut, y1);
        final o2 = _pt(x0, z0, tx, tz, nx, nz, a1, sideOut, y1 + wallH);
        final o3 = _pt(x0, z0, tx, tz, nx, nz, a0, sideOut, y0 + wallH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          o0,
          o1,
          o2,
          o3,
          _litFaceColor(
            o0,
            o1,
            o2,
            sideSign * nx,
            0,
            sideSign * nz,
            wallLit,
            wallShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.78,
        );

        final c0 = _pt(x0, z0, tx, tz, nx, nz, a0, sideIn, y0 + wallH);
        final c1 = _pt(x0, z0, tx, tz, nx, nz, a1, sideIn, y1 + wallH);
        final c2 = _pt(x0, z0, tx, tz, nx, nz, a1, sideOut, y1 + wallH + copeH);
        final c3 = _pt(x0, z0, tx, tz, nx, nz, a0, sideOut, y0 + wallH + copeH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          c0,
          c1,
          c2,
          c3,
          _litFaceColor(
            c0,
            c1,
            c2,
            sideSign * nx * 0.35,
            1,
            sideSign * nz * 0.35,
            CartographicPalette.craneSlateLit,
            CartographicPalette.craneSlateShade,
            threshold: 0.34,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.68,
        );
      }

      // 5 stone pilasters with weathered bronze giboshi lotus-bud finials.
      const postFrac = [0.04, 0.27, 0.50, 0.73, 0.96];
      final orderedPosts = startIsFar
          ? postFrac
          : postFrac.reversed.toList(growable: false);
      final postSide = sideSign * (hw + 0.06);
      for (final tf in orderedPosts) {
        final pa = len * tf;
        final py = archY(tf);
        const pw = 0.42;
        const ph = 2.35;
        final s0 = _pt(x0, z0, tx, tz, nx, nz, pa - pw, postSide, py);
        final s1 = _pt(x0, z0, tx, tz, nx, nz, pa + pw, postSide, py);
        final s2 = _pt(x0, z0, tx, tz, nx, nz, pa + pw, postSide, py + ph);
        final s3 = _pt(x0, z0, tx, tz, nx, nz, pa - pw, postSide, py + ph);
        _drawQuad(
          canvas,
          viewport,
          camera,
          s0,
          s1,
          s2,
          s3,
          _litFaceColor(
            s0,
            s1,
            s2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.78,
        );
        _drawGiboshiFinial(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, pa, postSide, py + ph),
          0.95,
          0.44,
          strokeW,
          const Color(0xFF5A655C),
          const Color(0xFF9EA79C),
        );
      }
    }

    drawArchSupport(farSign);
    drawParapet(farSign);

    final deckIdxs = List<int>.generate(segs, (i) => i);
    if (!startIsFar) {
      deckIdxs.sort((a, b) => b.compareTo(a));
    }
    for (final i in deckIdxs) {
      final t0 = i / segs;
      final t1 = (i + 1) / segs;
      final a0 = len * t0;
      final a1 = len * t1;
      final y0 = archY(t0);
      final y1 = archY(t1);

      final d0 = _pt(x0, z0, tx, tz, nx, nz, a0, -hw, y0);
      final d1 = _pt(x0, z0, tx, tz, nx, nz, a1, -hw, y1);
      final d2 = _pt(x0, z0, tx, tz, nx, nz, a1, hw, y1);
      final d3 = _pt(x0, z0, tx, tz, nx, nz, a0, hw, y0);
      _drawQuad(
        canvas,
        viewport,
        camera,
        d0,
        d1,
        d2,
        d3,
        _litFaceColor(
          d0,
          d1,
          d2,
          0,
          1,
          0,
          CartographicPalette.plazaStone,
          CartographicPalette.quayStone,
          threshold: 0.34,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.68,
      );
    }

    drawArchSupport(nearSign);
    drawParapet(nearSign);
  }

  // =========================================================================
  // 2. Open Slatted Wooden Footbridge (Shrine Upper/Lower, Little Khanbulak)
  // =========================================================================
  static void _drawWoodenFootbridge(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double farSign,
    double nearSign,
    bool startIsFar,
    double strokeW,
  ) {
    final hw = sp.widthMeters * 0.5 * 1.16;
    const baseY = 1.5;
    final crownRise = math.min<double>(3.8, math.max<double>(2.2, len * 0.095));
    final bSW = strokeW * 0.74;

    final vermilion = _isVermilionRail(sp.id);
    final railLit = vermilion
        ? const Color(0xFF993E2D)
        : const Color(0xFF755A44);
    final railShade = vermilion
        ? const Color(0xFF6B291D)
        : const Color(0xFF4D3B2C);
    final deckLit = vermilion
        ? const Color(0xFFA78E70)
        : CartographicPalette.pierTimber;
    final deckShade = vermilion
        ? const Color(0xFF816B52)
        : CartographicPalette.pierTimberShade;

    _drawWaterShadow(
      canvas,
      viewport,
      camera,
      x0,
      z0,
      tx,
      tz,
      nx,
      nz,
      len,
      hw,
      baseY + crownRise + 1.5,
    );

    double archY(double t) => baseY + crownRise * math.sin(t * math.pi);

    const segs = 10;
    final footingLen = math.min<double>(len * 0.11, 3);

    // Draw BOTH stone footing piers first so the wooden rails rest cleanly.
    if (startIsFar) {
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        0,
        footingLen,
        hw * 1.06,
        baseY + 0.05,
        farSign,
        nearSign,
        true,
        strokeW,
      );
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        len - footingLen,
        len,
        hw * 1.06,
        baseY + 0.05,
        farSign,
        nearSign,
        false,
        strokeW,
      );
    } else {
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        len - footingLen,
        len,
        hw * 1.06,
        baseY + 0.05,
        farSign,
        nearSign,
        false,
        strokeW,
      );
      _drawAbutmentBlock(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        0,
        footingLen,
        hw * 1.06,
        baseY + 0.05,
        farSign,
        nearSign,
        true,
        strokeW,
      );
    }

    void drawOpenRail(double sideSign) {
      final side = sideSign * (hw + 0.05);
      const railH = 1.85;
      const midRailH = 0.92;

      for (var i = 0; i < segs; i++) {
        final t0 = i / segs;
        final t1 = (i + 1) / segs;
        final a0 = len * t0;
        final a1 = len * t1;
        final y0 = archY(t0);
        final y1 = archY(t1);
        final b0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, y0 - 0.72);
        final b1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, y1 - 0.72);
        final b2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, y1);
        final b3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, y0);
        _drawQuad(
          canvas,
          viewport,
          camera,
          b0,
          b1,
          b2,
          b3,
          _litFaceColor(
            b0,
            b1,
            b2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.pierTimber,
            CartographicPalette.pierTimberShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.74,
        );
      }

      const postCount = 7;
      for (var i = 0; i < postCount; i++) {
        final tf = i / (postCount - 1);
        final pa = len * tf;
        final py = archY(tf);
        final bot = _pt(x0, z0, tx, tz, nx, nz, pa, side, py);
        final top = _pt(x0, z0, tx, tz, nx, nz, pa, side, py + railH + 0.22);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          bot,
          top,
          CartographicPalette.inkDark,
          bSW * 2.6,
        );
        _drawLine3d(canvas, viewport, camera, bot, top, railLit, bSW * 1.5);
        _drawGiboshiFinial(
          canvas,
          viewport,
          camera,
          top,
          0.55,
          0.24,
          strokeW,
          const Color(0xFF4F5750),
          const Color(0xFF8C948D),
        );
      }

      for (var i = 0; i < segs; i++) {
        final t0 = i / segs;
        final t1 = (i + 1) / segs;
        final a0 = len * t0;
        final a1 = len * t1;
        final y0 = archY(t0);
        final y1 = archY(t1);

        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a0, side, y0 + midRailH),
          _pt(x0, z0, tx, tz, nx, nz, a1, side, y1 + midRailH),
          railShade,
          bSW * 1.8,
        );
        final h0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, y0 + railH);
        final h1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, y1 + railH);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          h0,
          h1,
          CartographicPalette.inkDark,
          bSW * 2.7,
        );
        _drawLine3d(canvas, viewport, camera, h0, h1, railLit, bSW * 1.65);
      }
    }

    drawOpenRail(farSign);

    final deckIdxs = List<int>.generate(segs, (i) => i);
    if (!startIsFar) {
      deckIdxs.sort((a, b) => b.compareTo(a));
    }
    for (final i in deckIdxs) {
      final t0 = i / segs;
      final t1 = (i + 1) / segs;
      final a0 = len * t0;
      final a1 = len * t1;
      final y0 = archY(t0);
      final y1 = archY(t1);
      final d0 = _pt(x0, z0, tx, tz, nx, nz, a0, -hw, y0);
      final d1 = _pt(x0, z0, tx, tz, nx, nz, a1, -hw, y1);
      final d2 = _pt(x0, z0, tx, tz, nx, nz, a1, hw, y1);
      final d3 = _pt(x0, z0, tx, tz, nx, nz, a0, hw, y0);
      _drawQuad(
        canvas,
        viewport,
        camera,
        d0,
        d1,
        d2,
        d3,
        _litFaceColor(
          d0,
          d1,
          d2,
          0,
          1,
          0,
          deckLit,
          deckShade,
          threshold: 0.34,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.72,
      );
    }

    drawOpenRail(nearSign);
  }

  // =========================================================================
  // 3 & 4. Covered Gallery & Waterwheel Bridges (g02_waterwheel_bridge.jpg)
  // =========================================================================
  static ({
    double crownY,
    double deckBaseY,
    double camber,
    double wallH,
    double ridgeH,
  })
  _coveredProfile(Tsuma2dSpan sp) {
    if (sp.hasWaterwheel) {
      return (crownY: 4.8, deckBaseY: 4.2, camber: 1.6, wallH: 5.4, ridgeH: 4);
    }
    if (sp.id == 'bridge_east_covered_arch') {
      return (crownY: 5.4, deckBaseY: 4.4, camber: 2, wallH: 5.2, ridgeH: 3.8);
    }
    if (_isOpenColonnade(sp.id)) {
      return (
        crownY: 3.8,
        deckBaseY: 3.2,
        camber: 1.6,
        wallH: 4.6,
        ridgeH: 3.3,
      );
    }
    return (crownY: 4.4, deckBaseY: 3.8, camber: 1.6, wallH: 5, ridgeH: 3.7);
  }

  static void _drawCoveredGallery(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double farSign,
    double nearSign,
    bool startIsFar,
    double strokeW,
  ) {
    final hw = sp.widthMeters * 0.5 * 1.32;
    final bSW = strokeW * 0.76;
    final openColonnade = _isOpenColonnade(sp.id);

    final prof = _coveredProfile(sp);
    final archStart = len * 0.13;
    final archEnd = len * 0.87;
    final archSpan = archEnd - archStart;
    final archCrownY = prof.crownY;
    final deckBaseY = prof.deckBaseY;
    final wallH = prof.wallH;
    final ridgeH = prof.ridgeH;

    double deckAt(double t) =>
        deckBaseY + prof.camber * math.sin(t.clamp(0.0, 1.0) * math.pi);
    double eaveAt(double t) => deckAt(t) + wallH;

    _drawWaterShadow(
      canvas,
      viewport,
      camera,
      x0,
      z0,
      tx,
      tz,
      nx,
      nz,
      len,
      hw + 0.85,
      eaveAt(0.5) + ridgeH,
    );

    // Tapered stone approach stairs + cheek walls (flush to street at outer
    // road edge, climbing smoothly to portal threshold deckAt(gEnd)).
    void drawBankApproach({required bool atStart}) {
      final aOuter = atStart ? 0.0 : len;
      final aInner = atStart ? archStart : archEnd;
      final dir = atStart ? 1.0 : -1.0;
      final innerTopY = deckAt(aInner / len);
      const outerRoadY = 0.35;
      const stepHW = 0.72;

      void drawCheekWall(double sideSign) {
        final sOut = sideSign * hw;
        final sIn = sideSign * hw * stepHW;
        final c0 = _pt(x0, z0, tx, tz, nx, nz, aOuter, sOut, 0);
        final c1 = _pt(x0, z0, tx, tz, nx, nz, aInner, sOut, 0);
        final c2 = _pt(x0, z0, tx, tz, nx, nz, aInner, sOut, innerTopY + 0.55);
        final c3 = _pt(x0, z0, tx, tz, nx, nz, aOuter, sOut, outerRoadY + 0.45);
        _drawQuad(
          canvas,
          viewport,
          camera,
          c0,
          c1,
          c2,
          c3,
          _litFaceColor(
            c0,
            c1,
            c2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.75,
        );
        // Slate coping cap sloped along cheek wall.
        final k0 = _pt(x0, z0, tx, tz, nx, nz, aOuter, sIn, outerRoadY + 0.45);
        final k1 = _pt(x0, z0, tx, tz, nx, nz, aInner, sIn, innerTopY + 0.55);
        _drawQuad(
          canvas,
          viewport,
          camera,
          k0,
          k1,
          c2,
          c3,
          _litFaceColor(
            k0,
            k1,
            c2,
            0,
            1,
            0,
            CartographicPalette.craneSlateLit,
            CartographicPalette.craneSlateShade,
            threshold: 0.34,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.65,
        );
      }

      drawCheekWall(farSign);

      // Solid stone backing ramp under stairs so water/ground never peeks out.
      final br0 = _pt(x0, z0, tx, tz, nx, nz, aOuter, -hw * stepHW, outerRoadY);
      final br1 = _pt(x0, z0, tx, tz, nx, nz, aInner, -hw * stepHW, innerTopY);
      final br2 = _pt(x0, z0, tx, tz, nx, nz, aInner, hw * stepHW, innerTopY);
      final br3 = _pt(x0, z0, tx, tz, nx, nz, aOuter, hw * stepHW, outerRoadY);
      _drawQuad(
        canvas,
        viewport,
        camera,
        br0,
        br1,
        br2,
        br3,
        CartographicPalette.quayStoneShade,
      );

      const stepCount = 4;
      final stepSpan = (aInner - aOuter).abs();
      final order = (atStart == startIsFar)
          ? List<int>.generate(stepCount, (i) => i)
          : List<int>.generate(stepCount, (i) => stepCount - 1 - i);
      for (final i in order) {
        final f0 = i / stepCount;
        final f1 = (i + 1) / stepCount;
        final sa0 = aOuter + dir * stepSpan * f0;
        final sa1 = aOuter + dir * stepSpan * f1;
        final syPrev = i == 0
            ? 0.0
            : outerRoadY + (innerTopY - outerRoadY) * f0;
        final sy = outerRoadY + (innerTopY - outerRoadY) * f1;

        // Vertical stone riser.
        final r0 = _pt(x0, z0, tx, tz, nx, nz, sa0, -hw * stepHW, syPrev);
        final r1 = _pt(x0, z0, tx, tz, nx, nz, sa0, hw * stepHW, syPrev);
        final r2 = _pt(x0, z0, tx, tz, nx, nz, sa0, hw * stepHW, sy);
        final r3 = _pt(x0, z0, tx, tz, nx, nz, sa0, -hw * stepHW, sy);
        _drawQuad(
          canvas,
          viewport,
          camera,
          r0,
          r1,
          r2,
          r3,
          _litFaceColor(
            r0,
            r1,
            r2,
            -dir * tx,
            0,
            -dir * tz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.68,
        );

        // Horizontal stone tread.
        final st0 = _pt(x0, z0, tx, tz, nx, nz, sa0, -hw * stepHW, sy);
        final st1 = _pt(x0, z0, tx, tz, nx, nz, sa1, -hw * stepHW, sy);
        final st2 = _pt(x0, z0, tx, tz, nx, nz, sa1, hw * stepHW, sy);
        final st3 = _pt(x0, z0, tx, tz, nx, nz, sa0, hw * stepHW, sy);
        _drawQuad(
          canvas,
          viewport,
          camera,
          st0,
          st1,
          st2,
          st3,
          _litFaceColor(
            st0,
            st1,
            st2,
            0,
            1,
            0,
            CartographicPalette.plazaStone,
            CartographicPalette.quayStone,
            threshold: 0.34,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.68,
        );
      }

      drawCheekWall(nearSign);
    }

    // End gable doorway wall into the covered gallery.
    void drawEndPortal({required bool atStart}) {
      final portalAlong = atStart ? archStart * 0.92 : len - archStart * 0.92;
      final tPortal = portalAlong / len;
      final dY = deckAt(tPortal);
      final eY = eaveAt(tPortal);
      final dir = atStart ? -1.0 : 1.0;

      final w0 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, -hw, dY);
      final w1 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, hw, dY);
      final w2 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, hw, eY);
      final w3 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, -hw, eY);
      _drawQuad(
        canvas,
        viewport,
        camera,
        w0,
        w1,
        w2,
        w3,
        _litFaceColor(
          w0,
          w1,
          w2,
          dir * tx,
          0,
          dir * tz,
          CartographicPalette.plasterLit,
          CartographicPalette.plasterShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.78,
      );

      final doorHW = hw * 0.54;
      final doorTop = dY + wallH * 0.76;
      final d0 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, -doorHW, dY);
      final d1 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, doorHW, dY);
      final d2 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, doorHW, doorTop);
      final d3 = _pt(x0, z0, tx, tz, nx, nz, portalAlong, -doorHW, doorTop);
      _drawQuad(
        canvas,
        viewport,
        camera,
        d0,
        d1,
        d2,
        d3,
        const Color(0xFF262320),
        strokeWidth: bSW * 0.75,
      );
    }

    // Cut-stone semicircular arch spandrels, dark stone barrel vault,
    // radial voussoir arch ring, and dark timber deck cornice beam.
    void drawArchSpandrel(double sideSign, {required bool drawVault}) {
      final side = sideSign * hw;
      const archSegs = 14;
      final radius = archSpan * 0.5;
      final midArch = (archStart + archEnd) * 0.5;

      if (drawVault) {
        final oppSide = -side;
        for (var i = 0; i < archSegs; i++) {
          final a0 = math.pi * i / archSegs;
          final a1 = math.pi * (i + 1) / archSegs;
          final xA0 = midArch - radius * math.cos(a0);
          final yA0 = archCrownY * math.sin(a0);
          final xA1 = midArch - radius * math.cos(a1);
          final yA1 = archCrownY * math.sin(a1);
          _drawQuad(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, xA0, side, yA0),
            _pt(x0, z0, tx, tz, nx, nz, xA1, side, yA1),
            _pt(x0, z0, tx, tz, nx, nz, xA1, oppSide, yA1),
            _pt(x0, z0, tx, tz, nx, nz, xA0, oppSide, yA0),
            const Color(0xFF33302B),
            strokeWidth: bSW * 0.45,
          );
        }
      }

      for (var i = 0; i < archSegs; i++) {
        final a0 = math.pi * (archSegs - i) / archSegs;
        final a1 = math.pi * (archSegs - i - 1) / archSegs;
        final xA0 = midArch + radius * math.cos(a0);
        final yA0 = archCrownY * math.sin(a0);
        final xA1 = midArch + radius * math.cos(a1);
        final yA1 = archCrownY * math.sin(a1);
        final dY0 = deckAt(xA0 / len);
        final dY1 = deckAt(xA1 / len);

        final s0 = _pt(x0, z0, tx, tz, nx, nz, xA0, side, yA0);
        final s1 = _pt(x0, z0, tx, tz, nx, nz, xA1, side, yA1);
        final s2 = _pt(x0, z0, tx, tz, nx, nz, xA1, side, dY1);
        final s3 = _pt(x0, z0, tx, tz, nx, nz, xA0, side, dY0);
        _drawQuad(
          canvas,
          viewport,
          camera,
          s0,
          s1,
          s2,
          s3,
          _litFaceColor(
            s0,
            s1,
            s2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: 0,
        );

        // Radial dark stone voussoir arch blocks framing the semicircle.
        const ringDepth = 0.62;
        final vOuterX0 = midArch + (radius + ringDepth) * math.cos(a0);
        final vOuterY0 = math.min<double>(
          dY0,
          (archCrownY + ringDepth) * math.sin(a0),
        );
        final vOuterX1 = midArch + (radius + ringDepth) * math.cos(a1);
        final vOuterY1 = math.min<double>(
          dY1,
          (archCrownY + ringDepth) * math.sin(a1),
        );
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, xA0, side, yA0),
          _pt(x0, z0, tx, tz, nx, nz, xA1, side, yA1),
          _pt(x0, z0, tx, tz, nx, nz, vOuterX1, side, vOuterY1),
          _pt(x0, z0, tx, tz, nx, nz, vOuterX0, side, vOuterY0),
          const Color(0xFF6A6254),
          strokeWidth: bSW * 0.62,
        );

        // Dark timber deck cornice beam capping spandrel.
        const beamH = 0.45;
        final b0 = _pt(x0, z0, tx, tz, nx, nz, xA0, side, dY0 - beamH);
        final b1 = _pt(x0, z0, tx, tz, nx, nz, xA1, side, dY1 - beamH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          b0,
          b1,
          s2,
          s3,
          CartographicPalette.pierTimberShade,
          strokeWidth: bSW * 0.6,
        );
      }

      // Crisp spandrel outer vertical jambs.
      _drawLine3d(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, archStart, side, 0),
        _pt(x0, z0, tx, tz, nx, nz, archStart, side, deckAt(archStart / len)),
        CartographicPalette.inkDark,
        bSW * 0.9,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, archEnd, side, 0),
        _pt(x0, z0, tx, tz, nx, nz, archEnd, side, deckAt(archEnd / len)),
        CartographicPalette.inkDark,
        bSW * 0.9,
      );
    }

    // Arched gallery wall side following deckAt/eaveAt curve.
    void drawGalleryWall(double sideSign) {
      final side = sideSign * hw;
      final gStart = archStart * 0.92;
      final gEnd = len - gStart;
      final gLen = gEnd - gStart;

      if (openColonnade) {
        const bays = 5;
        final balH = wallH * 0.30;
        for (var i = 0; i < bays; i++) {
          final a0 = gStart + gLen * (i / bays);
          final a1 = gStart + gLen * ((i + 1) / bays);
          final d0 = deckAt(a0 / len);
          final d1 = deckAt(a1 / len);
          final b0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, d0);
          final b1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, d1);
          final b2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, d1 + balH);
          final b3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, d0 + balH);
          _drawQuad(
            canvas,
            viewport,
            camera,
            b0,
            b1,
            b2,
            b3,
            _litFaceColor(
              b0,
              b1,
              b2,
              sideSign * nx,
              0,
              sideSign * nz,
              const Color(0xFFDCD2BC),
              const Color(0xFFBBAFA0),
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            ),
            strokeWidth: bSW * 0.72,
          );
          // Bold dark-timber balustrade top handrail.
          _drawLine3d(
            canvas,
            viewport,
            camera,
            b3,
            b2,
            CartographicPalette.pierTimberShade,
            bSW * 2.0,
          );
          // Curved eave lintel.
          final e0 = eaveAt(a0 / len);
          final e1 = eaveAt(a1 / len);
          _drawLine3d(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, a0, side, e0 - 0.22),
            _pt(x0, z0, tx, tz, nx, nz, a1, side, e1 - 0.22),
            CartographicPalette.pierTimberShade,
            bSW * 2.1,
          );
        }
        // 6 heavy cedar columns + diagonal knee-braces.
        for (var i = 0; i <= bays; i++) {
          final a = gStart + gLen * (i / bays);
          final dY = deckAt(a / len);
          final eY = eaveAt(a / len);
          _drawLine3d(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, a, side, dY),
            _pt(x0, z0, tx, tz, nx, nz, a, side, eY),
            CartographicPalette.pierTimberShade,
            bSW * 2.5,
          );
          if (i < bays) {
            final braceA = a + gLen * 0.04;
            _drawLine3d(
              canvas,
              viewport,
              camera,
              _pt(x0, z0, tx, tz, nx, nz, a, side, eY - 0.9),
              _pt(
                x0,
                z0,
                tx,
                tz,
                nx,
                nz,
                braceA,
                side,
                eaveAt(braceA / len) - 0.15,
              ),
              CartographicPalette.pierTimberShade,
              bSW * 1.4,
            );
          }
          if (i > 0) {
            final braceA = a - gLen * 0.04;
            _drawLine3d(
              canvas,
              viewport,
              camera,
              _pt(x0, z0, tx, tz, nx, nz, a, side, eY - 0.9),
              _pt(
                x0,
                z0,
                tx,
                tz,
                nx,
                nz,
                braceA,
                side,
                eaveAt(braceA / len) - 0.15,
              ),
              CartographicPalette.pierTimberShade,
              bSW * 1.4,
            );
          }
        }
        return;
      }

      // Enclosed gallery matching g02_waterwheel_bridge.jpg across 6 bays.
      const bays = 6;
      final wainH = wallH * 0.34;
      for (var i = 0; i < bays; i++) {
        final a0 = gStart + gLen * (i / bays);
        final a1 = gStart + gLen * ((i + 1) / bays);
        final d0 = deckAt(a0 / len);
        final d1 = deckAt(a1 / len);
        final e0 = eaveAt(a0 / len);
        final e1 = eaveAt(a1 / len);

        // Lower 34% dark horizontal timber wainscot.
        final w0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, d0);
        final w1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, d1);
        final w2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, d1 + wainH);
        final w3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, d0 + wainH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          w0,
          w1,
          w2,
          w3,
          _litFaceColor(
            w0,
            w1,
            w2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.pierTimber,
            CartographicPalette.pierTimberShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.72,
        );
        // Horizontal plank seams in wainscot.
        for (final frac in const [0.34, 0.67]) {
          _drawLine3d(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, a0, side, d0 + wainH * frac),
            _pt(x0, z0, tx, tz, nx, nz, a1, side, d1 + wainH * frac),
            CartographicPalette.inkDark.withValues(alpha: 0.42),
            bSW * 0.58,
          );
        }

        // Upper 66% cream plaster wall bay.
        final u0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, d0 + wainH);
        final u1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, d1 + wainH);
        final u2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, e1);
        final u3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, e0);
        _drawQuad(
          canvas,
          viewport,
          camera,
          u0,
          u1,
          u2,
          u3,
          _litFaceColor(
            u0,
            u1,
            u2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.plasterLit,
            CartographicPalette.plasterShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.72,
        );

        // Dark top lintel & mid wainscot beam across each bay.
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a0, side, e0 - 0.16),
          _pt(x0, z0, tx, tz, nx, nz, a1, side, e1 - 0.16),
          CartographicPalette.pierTimberShade,
          bSW * 1.9,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a0, side, d0 + wainH),
          _pt(x0, z0, tx, tz, nx, nz, a1, side, d1 + wainH),
          CartographicPalette.pierTimberShade,
          bSW * 1.6,
        );
      }

      // 7 cedar timber posts framing all 6 bays.
      for (var i = 0; i <= bays; i++) {
        final a = gStart + gLen * (i / bays);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a, side, deckAt(a / len)),
          _pt(x0, z0, tx, tz, nx, nz, a, side, eaveAt(a / len)),
          CartographicPalette.pierTimberShade,
          bSW * 2.0,
        );
      }

      // 4 wide shuttered koshi lattice windows in inner bays 1..4.
      final bayW = gLen / bays;
      final upperH = wallH - wainH;
      for (var i = 1; i <= 4; i++) {
        final aMid = gStart + bayW * (i + 0.5);
        final aW0 = aMid - bayW * 0.34;
        final aW1 = aMid + bayW * 0.34;
        final wBot0 = deckAt(aW0 / len) + wainH + upperH * 0.24;
        final wBot1 = deckAt(aW1 / len) + wainH + upperH * 0.24;
        final wTop0 = eaveAt(aW0 / len) - upperH * 0.18;
        final wTop1 = eaveAt(aW1 / len) - upperH * 0.18;
        final k0 = _pt(x0, z0, tx, tz, nx, nz, aW0, side, wBot0);
        final k1 = _pt(x0, z0, tx, tz, nx, nz, aW1, side, wBot1);
        final k2 = _pt(x0, z0, tx, tz, nx, nz, aW1, side, wTop1);
        final k3 = _pt(x0, z0, tx, tz, nx, nz, aW0, side, wTop0);
        _drawQuad(
          canvas,
          viewport,
          camera,
          k0,
          k1,
          k2,
          k3,
          const Color(0xFF2B2520),
          strokeWidth: bSW * 0.72,
        );
        // Double vertical lattice mullions inside koshi window.
        for (final f in const [0.33, 0.67]) {
          final ax = aW0 + (aW1 - aW0) * f;
          final wb = deckAt(ax / len) + wainH + upperH * 0.24;
          final wt = eaveAt(ax / len) - upperH * 0.18;
          _drawLine3d(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, ax, side, wb),
            _pt(x0, z0, tx, tz, nx, nz, ax, side, wt),
            CartographicPalette.pierTimber,
            bSW * 0.85,
          );
        }
      }
    }

    // Painter's sequence: far bank steps -> far end portal -> far arch
    // spandrel & vault -> interior deck -> far gallery wall -> near arch
    // spandrel -> near gallery wall -> near end portal -> near bank steps.
    drawBankApproach(atStart: startIsFar);
    drawEndPortal(atStart: startIsFar);
    drawArchSpandrel(farSign, drawVault: true);

    const floorSegs = 6;
    final gStart = archStart * 0.92;
    final gEnd = len - gStart;
    for (var i = 0; i < floorSegs; i++) {
      final a0 = gStart + (gEnd - gStart) * (i / floorSegs);
      final a1 = gStart + (gEnd - gStart) * ((i + 1) / floorSegs);
      final d0 = deckAt(a0 / len);
      final d1 = deckAt(a1 / len);
      _drawQuad(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, a0, -hw, d0),
        _pt(x0, z0, tx, tz, nx, nz, a1, -hw, d1),
        _pt(x0, z0, tx, tz, nx, nz, a1, hw, d1),
        _pt(x0, z0, tx, tz, nx, nz, a0, hw, d0),
        openColonnade
            ? const Color(0xFFB39B7B)
            : CartographicPalette.pierTimberShade,
        strokeWidth: bSW * 0.45,
      );
    }

    drawGalleryWall(farSign);
    drawArchSpandrel(nearSign, drawVault: false);
    drawGalleryWall(nearSign);
    drawEndPortal(atStart: !startIsFar);
    drawBankApproach(atStart: !startIsFar);

    // Soaring arched & upturned irimoya slate roof.
    _drawCurvedBridgeRoof(
      canvas,
      viewport,
      camera,
      x0,
      z0,
      tx,
      tz,
      nx,
      nz,
      len,
      hw,
      eaveAt,
      ridgeH,
      farSign,
      nearSign,
      startIsFar,
      strokeW,
    );
  }

  static void _drawCurvedBridgeRoof(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double hw,
    double Function(double tSpan) eaveAt,
    double ridgeH,
    double farSign,
    double nearSign,
    bool startIsFar,
    double strokeW, {
    double? roofStartOverride,
    double? roofEndOverride,
    bool drawFinials = true,
  }) {
    final bSW = strokeW * 0.76;
    final roofStart = roofStartOverride ?? len * 0.06;
    final roofEnd = roofEndOverride ?? len * 0.94;
    final roofLen = roofEnd - roofStart;
    final eaveHalfW = hw + 0.85;
    final ridgeInset = roofLen * 0.13;
    const longSegs = 12;

    double flareAt(double t) {
      final edge = (2 * (t - 0.5)).abs();
      return 0.72 * math.pow(edge, 2.6);
    }

    _Pt3 ridgePt(double t) {
      final a = (roofStart + ridgeInset) + (roofLen - 2 * ridgeInset) * t;
      return _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        a,
        0,
        eaveAt(a / len) + ridgeH + flareAt(t) * 0.85,
      );
    }

    _Pt3 eavePt(double t, double sideSign) {
      final a = roofStart + roofLen * t;
      return _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        a,
        sideSign * eaveHalfW,
        eaveAt(a / len) + flareAt(t),
      );
    }

    _Pt3 midSlopePt(double t, double sideSign) {
      final r = ridgePt(t);
      final e = eavePt(t, sideSign);
      return (
        x: (r.x + e.x) * 0.5,
        y: (r.y + e.y) * 0.5 - 0.38,
        z: (r.z + e.z) * 0.5,
      );
    }

    void drawRoofSlope(double sideSign) {
      final idxs = List<int>.generate(longSegs, (i) => i);
      if (!startIsFar) {
        idxs.sort((a, b) => b.compareTo(a));
      }
      for (final i in idxs) {
        final t0 = i / longSegs;
        final t1 = (i + 1) / longSegs;
        final r0 = ridgePt(t0);
        final r1 = ridgePt(t1);
        final m1 = midSlopePt(t1, sideSign);
        final m0 = midSlopePt(t0, sideSign);
        _drawQuad(
          canvas,
          viewport,
          camera,
          r0,
          r1,
          m1,
          m0,
          _litFaceColor(
            r0,
            r1,
            m1,
            sideSign * nx,
            0.85,
            sideSign * nz,
            CartographicPalette.craneSlateLit,
            CartographicPalette.craneSlateShade,
            threshold: 0.34,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: 0,
        );
        final e0 = eavePt(t0, sideSign);
        final e1 = eavePt(t1, sideSign);
        _drawQuad(
          canvas,
          viewport,
          camera,
          m0,
          m1,
          e1,
          e0,
          _litFaceColor(
            m0,
            m1,
            e1,
            sideSign * nx,
            0.85,
            sideSign * nz,
            CartographicPalette.craneSlateLit,
            CartographicPalette.craneSlateShade,
            threshold: 0.34,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: 0,
        );
        // Parallel kawara roof tile rib lines.
        _drawLine3d(
          canvas,
          viewport,
          camera,
          r0,
          m0,
          CartographicPalette.inkDark.withValues(alpha: 0.36),
          bSW * 0.58,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          m0,
          e0,
          CartographicPalette.inkDark.withValues(alpha: 0.36),
          bSW * 0.58,
        );
      }

      for (var i = 0; i < longSegs; i++) {
        final t0 = i / longSegs;
        final t1 = (i + 1) / longSegs;
        _drawLine3d(
          canvas,
          viewport,
          camera,
          eavePt(t0, sideSign),
          eavePt(t1, sideSign),
          CartographicPalette.inkDark,
          bSW * 1.2,
        );
      }
      _drawLine3d(
        canvas,
        viewport,
        camera,
        ridgePt(0),
        eavePt(0, sideSign),
        CartographicPalette.inkDark,
        bSW * 1.05,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        ridgePt(1),
        eavePt(1, sideSign),
        CartographicPalette.inkDark,
        bSW * 1.05,
      );
    }

    // True irimoya hip-and-gable ends: lower slate hip apron + hafu plaster
    // gable pediment framed by dark bargeboards.
    void drawIrimoyaEnd(double tEnd) {
      final dir = tEnd < 0.5 ? -1.0 : 1.0;
      final r = ridgePt(tEnd);
      final eF = eavePt(tEnd, farSign);
      final eN = eavePt(tEnd, nearSign);
      final gableMidY = (r.y + (eF.y + eN.y) * 0.5) * 0.5;
      final gableA =
          (roofStart + ridgeInset) * (1 - tEnd) + (roofEnd - ridgeInset) * tEnd;
      final gF = _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        gableA,
        farSign * hw * 0.65,
        gableMidY,
      );
      final gN = _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        gableA,
        nearSign * hw * 0.65,
        gableMidY,
      );

      // Lower flared slate hip skirt.
      _drawPoly(
        canvas,
        viewport,
        camera,
        [gF, gN, eN, eF],
        _litFaceColor(
          eF,
          eN,
          gN,
          dir * tx,
          0.75,
          dir * tz,
          CartographicPalette.craneSlateLit,
          CartographicPalette.craneSlateShade,
          threshold: 0.34,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.88,
      );

      // Upper cream-plaster hafu gable triangle under ridge peak.
      _drawPoly(
        canvas,
        viewport,
        camera,
        [r, gF, gN],
        _litFaceColor(
          gF,
          gN,
          r,
          dir * tx,
          0,
          dir * tz,
          CartographicPalette.plasterLit,
          CartographicPalette.plasterShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.85,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        r,
        gF,
        CartographicPalette.pierTimberShade,
        bSW * 1.6,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        r,
        gN,
        CartographicPalette.pierTimberShade,
        bSW * 1.6,
      );
    }

    drawIrimoyaEnd(startIsFar ? 0.0 : 1.0);
    drawRoofSlope(farSign);
    drawRoofSlope(nearSign);
    drawIrimoyaEnd(startIsFar ? 1.0 : 0.0);

    // Pale stone/plaster ridge beam (omune) along the curved spine.
    for (var i = 0; i < longSegs; i++) {
      final t0 = i / longSegs;
      final t1 = (i + 1) / longSegs;
      final ra = ridgePt(t0);
      final rb = ridgePt(t1);
      _drawLine3d(
        canvas,
        viewport,
        camera,
        ra,
        rb,
        CartographicPalette.inkDark,
        bSW * 3.1,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        ra,
        rb,
        CartographicPalette.plasterLit,
        bSW * 1.75,
      );
    }

    // Sculpted upturned onigawara ridge end horns (pointed crescents, no dots).
    if (drawFinials) {
      for (final tEnd in const [0.0, 1.0]) {
        final dir = tEnd < 0.5 ? -1.0 : 1.0;
        final base = ridgePt(tEnd);
        final back = _pt(
          x0,
          z0,
          tx,
          tz,
          nx,
          nz,
          (roofStart + ridgeInset) +
              (roofLen - 2 * ridgeInset) * tEnd -
              dir * 0.75,
          0,
          base.y + 0.1,
        );
        final tip = (
          x: base.x + tx * dir * 0.95,
          y: base.y + 0.85,
          z: base.z + tz * dir * 0.95,
        );
        final heel = (
          x: base.x + tx * dir * 0.35,
          y: base.y - 0.12,
          z: base.z + tz * dir * 0.35,
        );
        _drawPoly(
          canvas,
          viewport,
          camera,
          [back, heel, tip],
          CartographicPalette.plasterShade,
          strokeWidth: bSW * 0.78,
        );
      }
    }
  }

  // =========================================================================
  // 4b. Harbor Covered Waterwheel Mill Bridge (#013 — C4-A + C4-B-E + C4-W)
  // =========================================================================
  static void _drawWaterwheelMillBridge(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dSpan sp,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double len,
    double farSign,
    double nearSign,
    bool startIsFar,
    double animTime,
    double strokeW,
  ) {
    final hw = sp.widthMeters * 0.5 * 1.32;
    final bSW = strokeW * 0.76;
    final millStart = math.min<double>(len * 0.14, 5.2);
    final minMillEnd = millStart + 14.0;
    final maxMillEnd = math.max<double>(minMillEnd, len - 5.5);
    double? bestWaterEnd;
    for (var a = minMillEnd; a <= len - 4.4; a += 0.5) {
      final tipX = x0 + tx * (a + 3.2);
      final tipZ = z0 + tz * (a + 3.2);
      if (TsumaMapData.sampleWaterField(tipX, tipZ).signedDist < -1.8) {
        bestWaterEnd = a;
      }
    }
    final millEnd = (bestWaterEnd ?? (len * 0.68)).clamp(
      minMillEnd,
      maxMillEnd,
    );
    final millLen = millEnd - millStart;
    const deckY = 3.55;
    const pierTopY = 2.95;
    const wallH = 5.25;
    const ridgeH = 3.85;
    double eaveAt(double t) => deckY + wallH;

    _drawWaterShadow(
      canvas,
      viewport,
      camera,
      x0 + tx * millStart,
      z0 + tz * millStart,
      tx,
      tz,
      nx,
      nz,
      millLen + 2.6,
      hw + 0.9,
      deckY + wallH + ridgeH,
    );

    void drawWaterPier(double alongCenter, double pierHalfLen) {
      final aA = alongCenter - pierHalfLen;
      final aB = alongCenter + pierHalfLen;
      const topInset = 0.34;
      final sideBot = hw * 0.96;
      final sideTop = hw * 0.84;
      final pFaces = <({double depth, VoidCallback draw})>[];

      void addFace(
        List<_Pt3> pts,
        _Pt3 outHint,
        Color lit,
        Color shade, {
        double yBot = -0.35,
      }) {
        final mx = (pts[0].x + pts[1].x + pts[2].x + pts[3].x) * 0.25;
        final mz = (pts[0].z + pts[1].z + pts[2].z + pts[3].z) * 0.25;
        pFaces.add((
          depth: camera.depthKey(mx, mz),
          draw: () {
            _drawQuad(
              canvas,
              viewport,
              camera,
              pts[0],
              pts[1],
              pts[2],
              pts[3],
              _litFaceColor(
                pts[0],
                pts[1],
                pts[2],
                outHint.x,
                outHint.y,
                outHint.z,
                lit,
                shade,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              ),
              strokeWidth: bSW * 0.78,
            );
            for (final jy in const [0.85, 1.90]) {
              final f = ((jy - yBot) / (pierTopY - yBot)).clamp(0.0, 1.0);
              _drawLine3d(
                canvas,
                viewport,
                camera,
                (
                  x: pts[0].x + (pts[3].x - pts[0].x) * f,
                  y: jy,
                  z: pts[0].z + (pts[3].z - pts[0].z) * f,
                ),
                (
                  x: pts[1].x + (pts[2].x - pts[1].x) * f,
                  y: jy,
                  z: pts[1].z + (pts[2].z - pts[1].z) * f,
                ),
                CartographicPalette.inkDark.withValues(alpha: 0.38),
                bSW * 0.6,
              );
            }
          },
        ));
      }

      for (final sSign in const [-1.0, 1.0]) {
        final sb = sSign * sideBot;
        final st = sSign * sideTop;
        addFace(
          [
            _pt(x0, z0, tx, tz, nx, nz, aA, sb, -0.35),
            _pt(x0, z0, tx, tz, nx, nz, aB, sb, -0.35),
            _pt(x0, z0, tx, tz, nx, nz, aB - topInset, st, pierTopY),
            _pt(x0, z0, tx, tz, nx, nz, aA + topInset, st, pierTopY),
          ],
          (x: sSign * nx, y: 0.15, z: sSign * nz),
          CartographicPalette.plazaStone,
          CartographicPalette.quayStone,
        );
      }
      for (final endSign in const [-1.0, 1.0]) {
        final aE = endSign < 0 ? aA : aB;
        final aETop = endSign < 0 ? aA + topInset : aB - topInset;
        addFace(
          [
            _pt(x0, z0, tx, tz, nx, nz, aE, -sideBot, -0.35),
            _pt(x0, z0, tx, tz, nx, nz, aE, sideBot, -0.35),
            _pt(x0, z0, tx, tz, nx, nz, aETop, sideTop, pierTopY),
            _pt(x0, z0, tx, tz, nx, nz, aETop, -sideTop, pierTopY),
          ],
          (x: endSign * tx, y: 0.15, z: endSign * tz),
          CartographicPalette.plazaStone,
          CartographicPalette.quayStone,
        );
      }
      pFaces.sort((a, b) => b.depth.compareTo(a.depth));
      for (final f in pFaces) {
        f.draw();
      }
    }

    void drawSubstructureAndApproach() {
      // Two tall pale granite water piers matching 3D render.
      final pierCenters = <double>[millStart + millLen * 0.30, millEnd - 2.2];
      final orderedPiers = startIsFar
          ? pierCenters
          : pierCenters.reversed.toList();
      for (final pc in orderedPiers) {
        drawWaterPier(pc, 1.9);
      }

      // Horizontal cedar longitudinal sill beams + angled pier knee-braces.
      for (final sSign in [farSign, nearSign]) {
        final side = sSign * hw * 0.92;
        final s0 = _pt(x0, z0, tx, tz, nx, nz, millStart, side, pierTopY);
        final s1 = _pt(x0, z0, tx, tz, nx, nz, millEnd, side, pierTopY);
        final s2 = _pt(x0, z0, tx, tz, nx, nz, millEnd, side, deckY);
        final s3 = _pt(x0, z0, tx, tz, nx, nz, millStart, side, deckY);
        _drawQuad(
          canvas,
          viewport,
          camera,
          s0,
          s1,
          s2,
          s3,
          CartographicPalette.pierTimberShade,
          strokeWidth: bSW * 0.72,
        );
        for (final pc in pierCenters) {
          for (final dir in const [-1.0, 1.0]) {
            final braceAlong = pc + dir * 4.4;
            if (braceAlong < millStart + 0.3 || braceAlong > millEnd - 0.3) {
              continue;
            }
            _drawLine3d(
              canvas,
              viewport,
              camera,
              _pt(x0, z0, tx, tz, nx, nz, pc + dir * 1.4, side * 0.92, 1.35),
              _pt(x0, z0, tx, tz, nx, nz, braceAlong, side * 0.92, pierTopY),
              CartographicPalette.pierTimberShade,
              bSW * 2.2,
            );
          }
        }
      }

      // Flush NW granite quay approach ramp & side cheek parapets (C2-P).
      const approachStepHW = 0.76;
      final r0 = _pt(x0, z0, tx, tz, nx, nz, 0, -hw * approachStepHW, 0.40);
      final r1 = _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        millStart,
        -hw * approachStepHW,
        deckY,
      );
      final r2 = _pt(
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        millStart,
        hw * approachStepHW,
        deckY,
      );
      final r3 = _pt(x0, z0, tx, tz, nx, nz, 0, hw * approachStepHW, 0.40);
      _drawQuad(
        canvas,
        viewport,
        camera,
        r0,
        r1,
        r2,
        r3,
        CartographicPalette.plazaStone,
        strokeWidth: bSW * 0.72,
      );
      for (final sSign in [farSign, nearSign]) {
        final sOut = sSign * hw;
        final sIn = sSign * hw * approachStepHW;
        final c0 = _pt(x0, z0, tx, tz, nx, nz, 0, sOut, 0);
        final c1 = _pt(x0, z0, tx, tz, nx, nz, millStart, sOut, 0);
        final c2 = _pt(x0, z0, tx, tz, nx, nz, millStart, sOut, deckY + 0.72);
        final c3 = _pt(x0, z0, tx, tz, nx, nz, 0, sOut, 1.05);
        _drawQuad(
          canvas,
          viewport,
          camera,
          c0,
          c1,
          c2,
          c3,
          _litFaceColor(
            c0,
            c1,
            c2,
            sSign * nx,
            0,
            sSign * nz,
            CartographicPalette.quayStone,
            CartographicPalette.quayStoneShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.75,
        );
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, 0, sIn, 1.05),
          _pt(x0, z0, tx, tz, nx, nz, millStart, sIn, deckY + 0.72),
          c2,
          c3,
          CartographicPalette.craneSlateLit,
          strokeWidth: bSW * 0.65,
        );
      }
    }

    void drawMillSideWall(double sideSign) {
      final side = sideSign * hw;
      const bays = 6;
      const wainH = wallH * 0.34;
      for (var i = 0; i < bays; i++) {
        final a0 = millStart + millLen * (i / bays);
        final a1 = millStart + millLen * ((i + 1) / bays);
        final w0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, deckY);
        final w1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, deckY);
        final w2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, deckY + wainH);
        final w3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, deckY + wainH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          w0,
          w1,
          w2,
          w3,
          _litFaceColor(
            w0,
            w1,
            w2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.pierTimber,
            CartographicPalette.pierTimberShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.72,
        );
        final u0 = _pt(x0, z0, tx, tz, nx, nz, a0, side, deckY + wainH);
        final u1 = _pt(x0, z0, tx, tz, nx, nz, a1, side, deckY + wainH);
        final u2 = _pt(x0, z0, tx, tz, nx, nz, a1, side, deckY + wallH);
        final u3 = _pt(x0, z0, tx, tz, nx, nz, a0, side, deckY + wallH);
        _drawQuad(
          canvas,
          viewport,
          camera,
          u0,
          u1,
          u2,
          u3,
          _litFaceColor(
            u0,
            u1,
            u2,
            sideSign * nx,
            0,
            sideSign * nz,
            CartographicPalette.plasterLit,
            CartographicPalette.plasterShade,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          ),
          strokeWidth: bSW * 0.72,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a0, side, deckY + wallH - 0.16),
          _pt(x0, z0, tx, tz, nx, nz, a1, side, deckY + wallH - 0.16),
          CartographicPalette.pierTimberShade,
          bSW * 1.9,
        );
      }
      for (var i = 0; i <= bays; i++) {
        final a = millStart + millLen * (i / bays);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a, side, deckY),
          _pt(x0, z0, tx, tz, nx, nz, a, side, deckY + wallH),
          CartographicPalette.pierTimberShade,
          bSW * 2.0,
        );
      }
      final bayW = millLen / bays;
      const upperH = wallH - wainH;
      for (var i = 1; i <= 4; i++) {
        final aMid = millStart + bayW * (i + 0.5);
        final aW0 = aMid - bayW * 0.34;
        final aW1 = aMid + bayW * 0.34;
        const wBot = deckY + wainH + upperH * 0.24;
        const wTop = deckY + wallH - upperH * 0.18;
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, aW0, side, wBot),
          _pt(x0, z0, tx, tz, nx, nz, aW1, side, wBot),
          _pt(x0, z0, tx, tz, nx, nz, aW1, side, wTop),
          _pt(x0, z0, tx, tz, nx, nz, aW0, side, wTop),
          const Color(0xFF2B2520),
          strokeWidth: bSW * 0.72,
        );
        for (final f in const [0.33, 0.67]) {
          final ax = aW0 + (aW1 - aW0) * f;
          _drawLine3d(
            canvas,
            viewport,
            camera,
            _pt(x0, z0, tx, tz, nx, nz, ax, side, wBot),
            _pt(x0, z0, tx, tz, nx, nz, ax, side, wTop),
            CartographicPalette.pierTimber,
            bSW * 0.85,
          );
        }
      }
    }

    void drawMillEndGable({required bool isSeWaterEnd}) {
      final a = isSeWaterEnd ? millEnd : millStart;
      final dir = isSeWaterEnd ? 1.0 : -1.0;
      const wainH = wallH * 0.34;
      const midBeamY = deckY + wallH * 0.56;
      // Lower wainscot & upper plaster end elevation.
      final w0 = _pt(x0, z0, tx, tz, nx, nz, a, -hw, deckY);
      final w1 = _pt(x0, z0, tx, tz, nx, nz, a, hw, deckY);
      final w2 = _pt(x0, z0, tx, tz, nx, nz, a, hw, deckY + wainH);
      final w3 = _pt(x0, z0, tx, tz, nx, nz, a, -hw, deckY + wainH);
      _drawQuad(
        canvas,
        viewport,
        camera,
        w0,
        w1,
        w2,
        w3,
        _litFaceColor(
          w0,
          w1,
          w2,
          dir * tx,
          0,
          dir * tz,
          CartographicPalette.pierTimber,
          CartographicPalette.pierTimberShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.75,
      );
      final u0 = _pt(x0, z0, tx, tz, nx, nz, a, -hw, deckY + wainH);
      final u1 = _pt(x0, z0, tx, tz, nx, nz, a, hw, deckY + wainH);
      final u2 = _pt(x0, z0, tx, tz, nx, nz, a, hw, deckY + wallH);
      final u3 = _pt(x0, z0, tx, tz, nx, nz, a, -hw, deckY + wallH);
      _drawQuad(
        canvas,
        viewport,
        camera,
        u0,
        u1,
        u2,
        u3,
        _litFaceColor(
          u0,
          u1,
          u2,
          dir * tx,
          0,
          dir * tz,
          CartographicPalette.plasterLit,
          CartographicPalette.plasterShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.78,
      );
      _drawLine3d(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, a, -hw, midBeamY),
        _pt(x0, z0, tx, tz, nx, nz, a, hw, midBeamY),
        CartographicPalette.pierTimberShade,
        bSW * 1.9,
      );

      final doorHW = hw * (isSeWaterEnd ? 0.44 : 0.50);
      final doorTop = isSeWaterEnd ? midBeamY - 0.12 : deckY + wallH * 0.76;
      _drawQuad(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, a, -doorHW, deckY),
        _pt(x0, z0, tx, tz, nx, nz, a, doorHW, deckY),
        _pt(x0, z0, tx, tz, nx, nz, a, doorHW, doorTop),
        _pt(x0, z0, tx, tz, nx, nz, a, -doorHW, doorTop),
        const Color(0xFF262320),
        strokeWidth: bSW * 0.75,
      );
      if (isSeWaterEnd) {
        // Recessed stone floor in SE millwork doorway + upper loft window.
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a - 2.4, -doorHW, deckY + 0.04),
          _pt(x0, z0, tx, tz, nx, nz, a, -doorHW, deckY + 0.04),
          _pt(x0, z0, tx, tz, nx, nz, a, doorHW, deckY + 0.04),
          _pt(x0, z0, tx, tz, nx, nz, a - 2.4, doorHW, deckY + 0.04),
          CartographicPalette.plazaStone,
          strokeWidth: bSW * 0.45,
        );
        final loftHW = hw * 0.24;
        const loftBot = midBeamY + 0.45;
        const loftTop = deckY + wallH - 0.45;
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a, -loftHW, loftBot),
          _pt(x0, z0, tx, tz, nx, nz, a, loftHW, loftBot),
          _pt(x0, z0, tx, tz, nx, nz, a, loftHW, loftTop),
          _pt(x0, z0, tx, tz, nx, nz, a, -loftHW, loftTop),
          const Color(0xFF2B2520),
          strokeWidth: bSW * 0.7,
        );
      }
      for (final f in const [-1.0, -0.44, 0.44, 1.0]) {
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a, f * hw, deckY),
          _pt(x0, z0, tx, tz, nx, nz, a, f * hw, deckY + wallH),
          CartographicPalette.pierTimberShade,
          bSW * 1.8,
        );
      }
    }

    void drawMillHouseBody() {
      drawMillEndGable(isSeWaterEnd: !startIsFar);
      for (var i = 0; i < 6; i++) {
        final a0 = millStart + millLen * (i / 6);
        final a1 = millStart + millLen * ((i + 1) / 6);
        _drawQuad(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, a0, -hw, deckY),
          _pt(x0, z0, tx, tz, nx, nz, a1, -hw, deckY),
          _pt(x0, z0, tx, tz, nx, nz, a1, hw, deckY),
          _pt(x0, z0, tx, tz, nx, nz, a0, hw, deckY),
          CartographicPalette.pierTimberShade,
          strokeWidth: bSW * 0.45,
        );
      }
      drawMillSideWall(farSign);
      drawMillSideWall(nearSign);
      drawMillEndGable(isSeWaterEnd: startIsFar);
      _drawCurvedBridgeRoof(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        len,
        hw,
        eaveAt,
        ridgeH,
        farSign,
        nearSign,
        startIsFar,
        strokeW,
        roofStartOverride: millStart - 0.85,
        roofEndOverride: millEnd + 0.85,
        drawFinials: false,
      );
    }

    drawSubstructureAndApproach();
    if (!startIsFar) {
      // SE waterwheel end is farther: draw SE wheel before mill-house.
      _drawEndMountedWaterwheel(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        millEnd,
        animTime,
        strokeW,
      );
      drawMillHouseBody();
    } else {
      // NW end is farther: draw mill-house first, then SE wheel in foreground.
      drawMillHouseBody();
      _drawEndMountedWaterwheel(
        canvas,
        viewport,
        camera,
        x0,
        z0,
        tx,
        tz,
        nx,
        nz,
        millEnd,
        animTime,
        strokeW,
      );
    }
  }

  /// Renders the 8-spoke cedar waterwheel mounted perpendicular to the SE end
  /// gable face (`C4-W`) with its bottom third dipping into open harbor water.
  static void _drawEndMountedWaterwheel(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double x0,
    double z0,
    double tx,
    double tz,
    double nx,
    double nz,
    double millEnd,
    double animTime,
    double strokeW,
  ) {
    final bSW = strokeW * 0.78;
    const wheelR = 4.65;
    const innerRimR = 3.85;
    const hubY = 2.05;
    final alongAxle0 = millEnd - 1.0;
    final alongInner = millEnd + 0.55;
    final alongOuter = millEnd + 2.05;
    final alongMid = (alongInner + alongOuter) * 0.5;
    final alongTip = millEnd + 2.55;

    final innerCloser =
        camera.depthKey(x0 + tx * alongInner, z0 + tz * alongInner) <
        camera.depthKey(x0 + tx * alongOuter, z0 + tz * alongOuter);
    final farRimAlong = innerCloser ? alongOuter : alongInner;
    final nearRimAlong = innerCloser ? alongInner : alongOuter;

    // Horizontal heavy cedar drive shaft projecting from SE pier & gable.
    _drawLine3d(
      canvas,
      viewport,
      camera,
      _pt(x0, z0, tx, tz, nx, nz, alongAxle0, 0, hubY),
      _pt(x0, z0, tx, tz, nx, nz, alongTip, 0, hubY),
      CartographicPalette.pierTimberShade,
      bSW * 3.6,
    );

    final angle = animTime * 0.58;
    const spokes = 8;

    _Pt3 wheelPt(double rad, double theta, double along) => _pt(
      x0,
      z0,
      tx,
      tz,
      nx,
      nz,
      along,
      rad * math.cos(theta),
      hubY + rad * math.sin(theta),
    );

    void drawWheelFace(double along, Color timberColor) {
      for (var i = 0; i < spokes; i++) {
        final theta = angle + (2 * math.pi * i / spokes);
        final nextTheta = angle + (2 * math.pi * (i + 1) / spokes);
        _drawLine3d(
          canvas,
          viewport,
          camera,
          _pt(x0, z0, tx, tz, nx, nz, along, 0, hubY),
          wheelPt(wheelR, theta, along),
          timberColor,
          bSW * 1.85,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          wheelPt(wheelR, theta, along),
          wheelPt(wheelR, nextTheta, along),
          CartographicPalette.inkDark,
          bSW * 3.0,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          wheelPt(wheelR, theta, along),
          wheelPt(wheelR, nextTheta, along),
          timberColor,
          bSW * 1.85,
        );
        _drawLine3d(
          canvas,
          viewport,
          camera,
          wheelPt(innerRimR, theta, along),
          wheelPt(innerRimR, nextTheta, along),
          timberColor,
          bSW * 1.45,
        );
      }
    }

    drawWheelFace(farRimAlong, CartographicPalette.pierTimberShade);

    final paddleOrder = List<({int idx, double depth})>.generate(spokes * 2, (
      i,
    ) {
      final theta = angle + (2 * math.pi * i / (spokes * 2));
      final mp = wheelPt((wheelR + innerRimR) * 0.5, theta, alongMid);
      return (idx: i, depth: camera.depthKey(mp.x, mp.z));
    })..sort((a, b) => b.depth.compareTo(a.depth));

    for (final entry in paddleOrder) {
      final theta = angle + (2 * math.pi * entry.idx / (spokes * 2));
      final p0 = wheelPt(innerRimR, theta, alongInner);
      final p1 = wheelPt(wheelR, theta, alongInner);
      final p2 = wheelPt(wheelR, theta, alongOuter);
      final p3 = wheelPt(innerRimR, theta, alongOuter);
      _drawQuad(
        canvas,
        viewport,
        camera,
        p0,
        p1,
        p2,
        p3,
        _litFaceColor(
          p0,
          p1,
          p2,
          math.cos(theta) * nx,
          math.sin(theta),
          math.cos(theta) * nz,
          CartographicPalette.pierTimber,
          CartographicPalette.pierTimberShade,
          sunX: camera.sunX,
          sunZ: camera.sunZ,
        ),
        strokeWidth: bSW * 0.70,
      );
    }

    drawWheelFace(nearRimAlong, const Color(0xFF83684C));

    final hubPt = camera.project(
      x0 + tx * alongTip,
      hubY,
      z0 + tz * alongTip,
      viewport,
    );
    final hubR = math.max<double>(3.8, bSW * 4.5);
    canvas
      ..drawCircle(
        hubPt,
        hubR,
        Paint()
          ..color = CartographicPalette.pierTimber
          ..style = PaintingStyle.fill,
      )
      ..drawCircle(
        hubPt,
        hubR,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = bSW * 0.95,
      );

    // Semitransparent harbor waterline wash + churned white foam arcs at y = 0.
    _drawQuad(
      canvas,
      viewport,
      camera,
      _pt(x0, z0, tx, tz, nx, nz, alongInner - 0.5, -wheelR * 1.15, 0.02),
      _pt(x0, z0, tx, tz, nx, nz, alongOuter + 0.9, -wheelR * 1.15, 0.02),
      _pt(x0, z0, tx, tz, nx, nz, alongOuter + 0.9, wheelR * 1.15, 0.02),
      _pt(x0, z0, tx, tz, nx, nz, alongInner - 0.5, wheelR * 1.15, 0.02),
      const Color(0x66497489),
    );
    for (var i = 0; i < 5; i++) {
      final ripplePhase = (animTime * 0.85 + i * 0.2) % 1.0;
      final rSide = -wheelR * 0.72 + i * (wheelR * 0.36);
      final rAlong = alongMid + (i.isEven ? 0.35 : -0.35) + ripplePhase * 0.8;
      _drawLine3d(
        canvas,
        viewport,
        camera,
        _pt(x0, z0, tx, tz, nx, nz, rAlong, rSide - 0.95, 0.06),
        _pt(x0, z0, tx, tz, nx, nz, rAlong, rSide + 0.95, 0.06),
        const Color(0xFFE8F4F6)
            .withValues(alpha: 0.86 * (1 - ripplePhase * 0.42)),
        bSW * 2.5,
      );
    }
  }
}
