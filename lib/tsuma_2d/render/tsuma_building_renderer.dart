import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_building_architecture.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_detail_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/verify/tsuma_layout_validator.dart';
import 'package:material_ui/material_ui.dart';

typedef _Pt = ({double x, double z});

class _MiteredWing {
  const new({
    required this.outerA,
    required this.outerB,
    required this.innerB,
    required this.innerA,
    required this.eOuterA,
    required this.eOuterB,
    required this.eInnerB,
    required this.eInnerA,
    required this.ridgeA,
    required this.ridgeB,
    this.drawOuter = true,
    this.drawEndB = true,
    this.drawInner = true,
    this.drawEndA = true,
    this.capEndA = true,
    this.capEndB = true,
  });

  final _Pt outerA;
  final _Pt outerB;
  final _Pt innerB;
  final _Pt innerA;
  final _Pt eOuterA;
  final _Pt eOuterB;
  final _Pt eInnerB;
  final _Pt eInnerA;
  final _Pt ridgeA;
  final _Pt ridgeB;
  final bool drawOuter;
  final bool drawEndB;
  final bool drawInner;
  final bool drawEndA;
  final bool capEndA;
  final bool capEndB;

  _Pt get center => (
    x: (outerA.x + outerB.x + innerB.x + innerA.x) * 0.25,
    z: (outerA.z + outerB.z + innerB.z + innerA.z) * 0.25,
  );
}

class TsumaBuildingRenderer {
  static bool isAmaterasuTerraceBuilding(Tsuma2dBuilding b) =>
      b.id == 'temple_amaterasu_sun_rotunda' ||
      b.id == 'temple_amaterasu_sw_turret' ||
      b.id == 'temple_amaterasu_se_turret' ||
      b.id == 'temple_amaterasu_nw_stair_turret' ||
      b.id == 'temple_amaterasu_ne_turret';

  static double groundYForBuilding(Tsuma2dBuilding b, double x, double z) =>
      isAmaterasuTerraceBuilding(b) ? Amaterasu2dLayout.level2Y : 0;

  static List<Offset> convexHull2d(List<Offset> pts) {
    if (pts.length <= 2) return pts;
    final sorted = List<Offset>.from(pts)
      ..sort(
        (a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy),
      );
    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final lower = <Offset>[];
    for (final p in sorted) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower[lower.length - 1], p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }
    final upper = <Offset>[];
    for (var i = sorted.length - 1; i >= 0; i--) {
      final p = sorted[i];
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper[upper.length - 1], p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }
    lower.removeLast();
    upper.removeLast();
    return [...lower, ...upper];
  }

  static void addSweptPolyShadow(
    Path out,
    List<({double x, double z})> basePoly,
    double baseY,
    double heightMeters,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    if (basePoly.length < 3) return;
    final effH = heightMeters.clamp(0.5, 16.0);
    final sxOff = camera.shadowDirX * effH;
    final szOff = camera.shadowDirZ * effH;
    final pts = <Offset>[
      for (final p in basePoly) camera.project(p.x, baseY, p.z, viewport),
      for (final p in basePoly)
        camera.project(p.x + sxOff, baseY, p.z + szOff, viewport),
    ];
    final hull = convexHull2d(pts);
    if (hull.length < 3) return;
    final poly = Path()..moveTo(hull.first.dx, hull.first.dy);
    for (var i = 1; i < hull.length; i++) {
      poly.lineTo(hull[i].dx, hull[i].dy);
    }
    poly.close();
    out.addPath(poly, Offset.zero);
  }

  static void addSweptCircleShadow(
    Path out,
    double cx,
    double cz,
    double radius,
    double baseY,
    double heightMeters,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    final pts = <({double x, double z})>[
      for (var i = 0; i < 12; i++)
        (
          x: cx + math.cos((i / 12) * math.pi * 2) * radius,
          z: cz + math.sin((i / 12) * math.pi * 2) * radius,
        ),
    ];
    addSweptPolyShadow(out, pts, baseY, heightMeters, viewport, camera);
  }

  static bool isFaceLit3d(
    double ax,
    double ay,
    double az,
    double bx,
    double by,
    double bz,
    double cx,
    double cy,
    double cz,
    double refX,
    double refY,
    double refZ, {
    double sunX = 0.5396,
    double sunZ = 0.6096,
  }) {
    final ux = bx - ax;
    final uy = by - ay;
    final uz = bz - az;
    final vx = cx - ax;
    final vy = cy - ay;
    final vz = cz - az;
    var nx = uy * vz - uz * vy;
    var ny = uz * vx - ux * vz;
    var nz = ux * vy - uy * vx;
    final mx = (ax + bx + cx) / 3.0;
    final my = (ay + by + cz) / 3.0;
    final mz = (az + bz + cz) / 3.0;
    if (nx * (mx - refX) + ny * (my - refY) + nz * (mz - refZ) < 0) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    final len = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (len < 1e-6) return true;
    final dot = (nx * sunX + ny * 0.5796 + nz * sunZ) / len;
    return dot >= 0.34;
  }

  static ({Color lit, Color shade}) _roofColors(Tsuma2dBuilding b) {
    if (b.roofLitColor != null && b.roofShadeColor != null) {
      return (lit: Color(b.roofLitColor!), shade: Color(b.roofShadeColor!));
    }
    if (b.id == 'poisoned_water_sake_house') {
      return (
        lit: CartographicPalette.crimsonLit,
        shade: CartographicPalette.crimsonShade,
      );
    }
    if (b.id == 'shrine_fortunes_sanctuary') {
      return (
        lit: CartographicPalette.goldOrb,
        shade: CartographicPalette.goldOrbShade,
      );
    }
    if (b.id == 'laughing_carp_main_inn' ||
        b.district == 'House of the Laughing Carp') {
      return (lit: const Color(0xFF724D3E), shade: const Color(0xFF4F3428));
    }
    if (b.district == 'House of the Red Lotus') {
      return (
        lit: CartographicPalette.craneSlateLit,
        shade: CartographicPalette.craneSlateShade,
      );
    }
    if (b.kind == Tsuma2dBuildingKind.house) {
      final h = b.id.hashCode.abs() % 5;
      if (h == 0 || h == 1) {
        return (
          lit: CartographicPalette.cedarRoofLit,
          shade: CartographicPalette.cedarRoofShade,
        );
      }
      if (h == 2) {
        return (lit: const Color(0xFF6B777D), shade: const Color(0xFF4A5459));
      }
    }
    return (
      lit: CartographicPalette.craneSlateLit,
      shade: CartographicPalette.craneSlateShade,
    );
  }

  static ({Color lit, Color shade}) _wallColors(Tsuma2dBuilding b) {
    if (b.wallColor != null) {
      final base = Color(b.wallColor!);
      final shade = Color.lerp(base, const Color(0xFF2B241D), 0.25)!;
      return (lit: base, shade: shade);
    }
    return (
      lit: CartographicPalette.plasterLit,
      shade: CartographicPalette.plasterShade,
    );
  }

  /// Matches 3D `_addOrientedBox` transform:
  /// `(cx + lx * cosY + lz * sinY, cz - lx * sinY + lz * cosY)`.
  static _Pt _toWorld(
    double cx,
    double cz,
    double lx,
    double lz,
    double c,
    double s,
  ) => (x: cx + lx * c + lz * s, z: cz - lx * s + lz * c);

  static List<_Pt> _rectFootprint(
    double cx,
    double cz,
    double hw,
    double hd,
    double yaw,
  ) {
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    final corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)];
    return [for (final pt in corners) _toWorld(cx, cz, pt.$1, pt.$2, c, s)];
  }

  static void drawHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    final combined = Path();
    for (final b in TsumaMapData.buildings) {
      if (b.kind == Tsuma2dBuildingKind.pond ||
          b.kind == Tsuma2dBuildingKind.skybridge ||
          isAmaterasuTerraceBuilding(b)) {
        continue;
      }
      final cx = TsumaMapData.mapUToX(b.u);
      final cz = TsumaMapData.mapVToZ(b.v);
      final pCenter = camera.project(cx, 0, cz, viewport);
      if (pCenter.dx < -320 ||
          pCenter.dx > viewport.width + 320 ||
          pCenter.dy < -320 ||
          pCenter.dy > viewport.height + 320) {
        continue;
      }

      final totalH = b.wallHeightMeters + b.roofHeightMeters * 0.7;
      if (b.effectiveShape == Tsuma2dBuildingShape.circular) {
        addSweptCircleShadow(
          combined,
          cx,
          cz,
          b.widthMeters * 0.5,
          0,
          totalH,
          viewport,
          camera,
        );
      } else {
        for (final obb in TsumaLayoutValidator.decomposeBuilding(b)) {
          addSweptPolyShadow(
            combined,
            _rectFootprint(obb.cx, obb.cz, obb.hw, obb.hd, obb.yaw),
            0,
            totalH,
            viewport,
            camera,
          );
        }
      }
    }
    canvas.drawPath(combined, hatchPaint);
  }

  static void collectDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera, {
    bool showInteriors = false,
    String? cutawayBuildingId,
  }) {
    final strokeW = (0.28 * camera.zoom).clamp(0.85, 1.55);
    for (final b in TsumaMapData.buildings) {
      if (isAmaterasuTerraceBuilding(b)) continue;
      final cx = TsumaMapData.mapUToX(b.u);
      final cz = TsumaMapData.mapVToZ(b.v);
      final pCenter = camera.project(cx, 0, cz, viewport);
      if (pCenter.dx < -340 ||
          pCenter.dx > viewport.width + 340 ||
          pCenter.dy < -340 ||
          pCenter.dy > viewport.height + 340) {
        continue;
      }

      final baseY = groundYForBuilding(b, cx, cz);
      final buildingShowInterior =
          showInteriors ||
          (cutawayBuildingId != null && cutawayBuildingId == b.id);

      if (b.kind == Tsuma2dBuildingKind.house ||
          b.kind == Tsuma2dBuildingKind.landmark ||
          b.kind == Tsuma2dBuildingKind.sacred) {
        final shape = b.effectiveShape;
        if (b.id != 'temple_amaterasu_sun_rotunda' &&
            b.id != 'shrine_fortunes_sanctuary' &&
            (shape == Tsuma2dBuildingShape.lShape ||
                shape == Tsuma2dBuildingShape.uShape ||
                shape == Tsuma2dBuildingShape.tShape ||
                shape == Tsuma2dBuildingShape.courtyard)) {
          _collectCompositeBuilding(
            out,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
            showInterior: buildingShowInterior,
          );
          continue;
        }
      }

      final depth = camera.depthKey(cx, cz);
      out.add((
        depth: depth,
        draw: (canvas) => drawSingleBuilding(
          canvas,
          viewport,
          camera,
          b,
          strokeW,
          showInterior: buildingShowInterior,
        ),
      ));
    }
  }

  static void drawSingleBuilding(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double strokeW, {
    bool showInterior = false,
  }) {
    final cx = TsumaMapData.mapUToX(b.u);
    final cz = TsumaMapData.mapVToZ(b.v);
    final baseY = groundYForBuilding(b, cx, cz);
    drawSingleBuildingAt(
      canvas,
      viewport,
      camera,
      b,
      cx,
      baseY,
      cz,
      strokeW,
      showInterior: showInterior,
    );
  }

  static void drawSingleBuildingAt(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW, {
    bool showInterior = false,
  }) {
    final arch = TsumaArchitectureRegistry.forBuilding(b);
    if (arch != null) {
      TsumaBuildingDetailRenderer.drawDetailedBuilding(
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
    switch (b.kind) {
      case Tsuma2dBuildingKind.pond:
        _drawKoiPond(canvas, viewport, camera, b, cx, baseY, cz, strokeW);
      case Tsuma2dBuildingKind.monument:
        if (b.id == 'academy_sparring_ring') {
          _drawSparringRing(
            canvas,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
          );
        } else {
          _drawMonument(canvas, viewport, camera, b, cx, baseY, cz, strokeW);
        }
      case Tsuma2dBuildingKind.wallConnector:
        _drawWallConnector(canvas, viewport, camera, b, cx, baseY, cz, strokeW);
      case Tsuma2dBuildingKind.skybridge:
        _drawSkybridge(canvas, viewport, camera, b, cx, baseY, cz, strokeW);
      case Tsuma2dBuildingKind.house:
      case Tsuma2dBuildingKind.landmark:
      case Tsuma2dBuildingKind.sacred:
        if (b.id == 'temple_amaterasu_sun_rotunda') {
          _drawAmaterasuSunRotunda(
            canvas,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
          );
        } else if (b.id == 'shrine_fortunes_sanctuary') {
          _drawShrineFortunes(
            canvas,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
          );
        } else if (b.effectiveShape == Tsuma2dBuildingShape.circular) {
          _drawCircularLandmark(
            canvas,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
          );
        } else {
          _drawRectBuilding(
            canvas,
            viewport,
            camera,
            b,
            cx,
            baseY,
            cz,
            strokeW,
          );
        }
    }
  }

  static const List<({double dx, double dz, Tsuma2dBuilding spec})>
  _tsumaFarCluster = [
    (
      dx: -95.0,
      dz: -45.0,
      spec: Tsuma2dBuilding(
        id: 'tsuma_far_west',
        district: 'Tsuma',
        quadrant: 'hero',
        kind: Tsuma2dBuildingKind.landmark,
        u: 0,
        v: 0,
        widthMeters: 115,
        depthMeters: 85,
        yawRadians: 0.65,
        wallHeightMeters: 22,
        roofHeightMeters: 16,
      ),
    ),
    (
      dx: 105.0,
      dz: 40.0,
      spec: Tsuma2dBuilding(
        id: 'tsuma_far_east',
        district: 'Tsuma',
        quadrant: 'hero',
        kind: Tsuma2dBuildingKind.landmark,
        u: 0,
        v: 0,
        widthMeters: 120,
        depthMeters: 85,
        yawRadians: 0.65,
        wallHeightMeters: 20,
        roofHeightMeters: 14,
      ),
    ),
    (
      dx: -20.0,
      dz: 75.0,
      spec: Tsuma2dBuilding(
        id: 'tsuma_far_shrine',
        district: 'Tsuma',
        quadrant: 'hero',
        kind: Tsuma2dBuildingKind.sacred,
        u: 0,
        v: 0,
        widthMeters: 92,
        depthMeters: 92,
        yawRadians: 0,
        wallHeightMeters: 28,
        roofHeightMeters: 20,
        tiers: 2,
        shape: Tsuma2dBuildingShape.circular,
        roofLitColor: 0xFFC59D44,
        roofShadeColor: 0xFF937126,
        circular: true,
      ),
    ),
    (
      dx: 45.0,
      dz: -85.0,
      spec: Tsuma2dBuilding(
        id: 'tsuma_far_docks',
        district: 'Tsuma',
        quadrant: 'hero',
        kind: Tsuma2dBuildingKind.house,
        u: 0,
        v: 0,
        widthMeters: 105,
        depthMeters: 74,
        yawRadians: 0.65,
        wallHeightMeters: 18,
        roofHeightMeters: 14,
      ),
    ),
  ];

  static void drawRegionalHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    if (camera.zoom < 0.08) return;
    final combined = Path();
    for (final b in CourtsOfStoneData.placeholderBuildings) {
      if (b.kind == Tsuma2dBuildingKind.pond ||
          b.kind == Tsuma2dBuildingKind.skybridge) {
        continue;
      }
      final cx = CourtsOfStoneData.fxToWorldX(b.u);
      final cz = CourtsOfStoneData.fyToWorldZ(b.v);
      final pCenter = camera.project(cx, 0, cz, viewport);
      if (pCenter.dx < -320 ||
          pCenter.dx > viewport.width + 320 ||
          pCenter.dy < -320 ||
          pCenter.dy > viewport.height + 320) {
        continue;
      }
      final totalH = b.wallHeightMeters + b.roofHeightMeters * 0.7;
      if (b.circular) {
        addSweptCircleShadow(
          combined,
          cx,
          cz,
          b.widthMeters * 0.5,
          0,
          totalH,
          viewport,
          camera,
        );
      } else {
        addSweptPolyShadow(
          combined,
          _rectFootprint(
            cx,
            cz,
            b.widthMeters * 0.5,
            b.depthMeters * 0.5,
            b.yawRadians,
          ),
          0,
          totalH,
          viewport,
          camera,
        );
      }
    }
    canvas.drawPath(combined, hatchPaint);
  }

  static void collectRegionalDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    final strokeW = (0.28 * camera.zoom).clamp(0.65, 1.35);
    for (final b in CourtsOfStoneData.placeholderBuildings) {
      final cx = CourtsOfStoneData.fxToWorldX(b.u);
      final cz = CourtsOfStoneData.fyToWorldZ(b.v);
      final pCenter = camera.project(cx, 0, cz, viewport);
      if (pCenter.dx < -340 ||
          pCenter.dx > viewport.width + 340 ||
          pCenter.dy < -340 ||
          pCenter.dy > viewport.height + 340) {
        continue;
      }
      out.add((
        depth: camera.depthKey(cx, cz),
        draw: (canvas) => drawSingleBuildingAt(
          canvas,
          viewport,
          camera,
          b,
          cx,
          0,
          cz,
          strokeW,
        ),
      ));
    }
  }

  static void collectTsumaFarPlaceholder(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
  ) {
    final pCenter = camera.project(0, 0, 0, viewport);
    if (pCenter.dx < -340 ||
        pCenter.dx > viewport.width + 340 ||
        pCenter.dy < -340 ||
        pCenter.dy > viewport.height + 340) {
      return;
    }
    final strokeW = (0.28 * camera.zoom).clamp(0.7, 1.35);
    for (final item in _tsumaFarCluster) {
      out.add((
        depth: camera.depthKey(item.dx, item.dz),
        draw: (canvas) => drawSingleBuildingAt(
          canvas,
          viewport,
          camera,
          item.spec,
          item.dx,
          0,
          item.dz,
          strokeW,
        ),
      ));
    }
  }

  static void _collectCompositeBuilding(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW, {
    bool showInterior = false,
  }) {
    final c = math.cos(b.yawRadians);
    final s = math.sin(b.yawRadians);
    final localWings = switch (b.effectiveShape) {
      Tsuma2dBuildingShape.lShape => _buildLShapeWings(b),
      Tsuma2dBuildingShape.uShape => _buildUShapeWings(b),
      Tsuma2dBuildingShape.tShape => _buildTShapeWings(b),
      Tsuma2dBuildingShape.courtyard => _buildCourtyardWings(b),
      _ => <_MiteredWing>[],
    };

    final colors = _roofColors(b);
    final wallCols = _wallColors(b);
    final hasCrimsonBalcony =
        b.district == 'House of the Red Lotus' ||
        b.id == 'poisoned_water_sake_house';

    for (final lw in localWings) {
      final norm = _ensureCcw(lw);
      final worldWing = _transformWing(norm, cx, cz, c, s);
      final mid = worldWing.center;
      out.add((
        depth: camera.depthKey(mid.x, mid.z),
        draw: (canvas) => _drawMiteredWing(
          canvas,
          viewport,
          camera,
          b,
          worldWing,
          baseY,
          wallCols.lit,
          wallCols.shade,
          colors.lit,
          colors.shade,
          strokeW,
          hasCrimsonBalcony: hasCrimsonBalcony && b.tiers >= 2,
          showInterior: showInterior,
        ),
      ));
    }
  }

  static _MiteredWing _ensureCcw(_MiteredWing w) {
    final pts = [w.outerA, w.outerB, w.innerB, w.innerA];
    var area = 0.0;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      area += pts[i].x * pts[j].z - pts[j].x * pts[i].z;
    }
    if (area >= 0) return w;
    return _MiteredWing(
      outerA: w.outerB,
      outerB: w.outerA,
      innerB: w.innerA,
      innerA: w.innerB,
      eOuterA: w.eOuterB,
      eOuterB: w.eOuterA,
      eInnerB: w.eInnerA,
      eInnerA: w.eInnerB,
      ridgeA: w.ridgeB,
      ridgeB: w.ridgeA,
      drawOuter: w.drawOuter,
      drawEndB: w.drawEndA,
      drawInner: w.drawInner,
      drawEndA: w.drawEndB,
      capEndA: w.capEndB,
      capEndB: w.capEndA,
    );
  }

  static _MiteredWing _transformWing(
    _MiteredWing w,
    double cx,
    double cz,
    double c,
    double s,
  ) {
    _Pt p(_Pt pt) => _toWorld(cx, cz, pt.x, pt.z, c, s);
    return _MiteredWing(
      outerA: p(w.outerA),
      outerB: p(w.outerB),
      innerB: p(w.innerB),
      innerA: p(w.innerA),
      eOuterA: p(w.eOuterA),
      eOuterB: p(w.eOuterB),
      eInnerB: p(w.eInnerB),
      eInnerA: p(w.eInnerA),
      ridgeA: p(w.ridgeA),
      ridgeB: p(w.ridgeB),
      drawOuter: w.drawOuter,
      drawEndB: w.drawEndB,
      drawInner: w.drawInner,
      drawEndA: w.drawEndA,
      capEndA: w.capEndA,
      capEndB: w.capEndB,
    );
  }

  static _MiteredWing _mapWing(_MiteredWing w, _Pt Function(_Pt) fn) =>
      _MiteredWing(
        outerA: fn(w.outerA),
        outerB: fn(w.outerB),
        innerB: fn(w.innerB),
        innerA: fn(w.innerA),
        eOuterA: fn(w.eOuterA),
        eOuterB: fn(w.eOuterB),
        eInnerB: fn(w.eInnerB),
        eInnerA: fn(w.eInnerA),
        ridgeA: fn(w.ridgeA),
        ridgeB: fn(w.ridgeB),
        drawOuter: w.drawOuter,
        drawEndB: w.drawEndB,
        drawInner: w.drawInner,
        drawEndA: w.drawEndA,
        capEndA: w.capEndA,
        capEndB: w.capEndB,
      );

  static List<_MiteredWing> _buildLShapeWings(Tsuma2dBuilding b) {
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters - 1.2));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters - 1.2));
    const eave = 0.72;
    final inEave = math.min(
      eave,
      math.min((b.widthMeters - tB) * 0.35, (b.depthMeters - tA) * 0.35),
    );
    final rCorner = (x: -hw + tB * 0.5, z: hd - tA * 0.5);

    final northBar = _MiteredWing(
      outerA: (x: -hw, z: hd),
      outerB: (x: hw, z: hd),
      innerB: (x: hw, z: hd - tA),
      innerA: (x: -hw + tB, z: hd - tA),
      eOuterA: (x: -hw - eave, z: hd + eave),
      eOuterB: (x: hw + eave, z: hd + eave),
      eInnerB: (x: hw + eave, z: hd - tA - eave),
      eInnerA: (x: -hw + tB + inEave, z: hd - tA - inEave),
      ridgeA: rCorner,
      ridgeB: (
        x: math.max(
          rCorner.x + 0.4,
          hw - math.min(tA * 0.42, (hw - rCorner.x) * 0.6),
        ),
        z: hd - tA * 0.5,
      ),
      drawEndA: false,
      capEndA: false,
    );

    final westBar = _MiteredWing(
      outerA: (x: -hw, z: -hd),
      outerB: (x: -hw, z: hd),
      innerB: (x: -hw + tB, z: hd - tA),
      innerA: (x: -hw + tB, z: -hd),
      eOuterA: (x: -hw - eave, z: -hd - eave),
      eOuterB: (x: -hw - eave, z: hd + eave),
      eInnerB: (x: -hw + tB + inEave, z: hd - tA - inEave),
      eInnerA: (x: -hw + tB + eave, z: -hd - eave),
      ridgeA: (
        x: -hw + tB * 0.5,
        z: math.min(
          rCorner.z - 0.4,
          -hd + math.min(tB * 0.42, (rCorner.z + hd) * 0.6),
        ),
      ),
      ridgeB: rCorner,
      drawEndB: false,
      capEndB: false,
    );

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
      for (final w in [northBar, westBar])
        _mapWing(w, (p) => (x: p.x * flipX, z: p.z * flipZ)),
    ];
  }

  static List<_MiteredWing> _buildUShapeWings(Tsuma2dBuilding b) {
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final open = b.orientation;
    const eave = 0.72;

    if (open == Tsuma2dOrientation.east || open == Tsuma2dOrientation.west) {
      final tA = b.wingThicknessA.clamp(
        2.5,
        math.max(2.5, b.widthMeters - 1.2),
      );
      final tB = b.wingThicknessB.clamp(
        2.5,
        math.max(2.5, b.depthMeters * 0.44),
      );
      final inX = math.min(eave, (b.widthMeters - tA) * 0.35);
      final inZ = math.min(eave, (b.depthMeters - 2 * tB) * 0.35);
      final rNW = (x: -hw + tA * 0.5, z: hd - tB * 0.5);
      final rSW = (x: -hw + tA * 0.5, z: -hd + tB * 0.5);
      final flipX = open == Tsuma2dOrientation.west ? -1.0 : 1.0;

      final spine = _MiteredWing(
        outerA: (x: -hw, z: -hd),
        outerB: (x: -hw, z: hd),
        innerB: (x: -hw + tA, z: hd - tB),
        innerA: (x: -hw + tA, z: -hd + tB),
        eOuterA: (x: -hw - eave, z: -hd - eave),
        eOuterB: (x: -hw - eave, z: hd + eave),
        eInnerB: (x: -hw + tA + inX, z: hd - tB - inZ),
        eInnerA: (x: -hw + tA + inX, z: -hd + tB + inZ),
        ridgeA: rSW,
        ridgeB: rNW,
        drawEndA: false,
        drawEndB: false,
        capEndA: false,
        capEndB: false,
      );
      final northArm = _MiteredWing(
        outerA: (x: -hw, z: hd),
        outerB: (x: hw, z: hd),
        innerB: (x: hw, z: hd - tB),
        innerA: (x: -hw + tA, z: hd - tB),
        eOuterA: (x: -hw - eave, z: hd + eave),
        eOuterB: (x: hw + eave, z: hd + eave),
        eInnerB: (x: hw + eave, z: hd - tB - eave),
        eInnerA: (x: -hw + tA + inX, z: hd - tB - inZ),
        ridgeA: rNW,
        ridgeB: (
          x: math.max(
            rNW.x + 0.4,
            hw - math.min(tB * 0.42, (hw - rNW.x) * 0.6),
          ),
          z: hd - tB * 0.5,
        ),
        drawEndA: false,
        capEndA: false,
      );
      final southArm = _mapWing(northArm, (p) => (x: p.x, z: -p.z));
      return [
        for (final w in [spine, northArm, southArm])
          _mapWing(w, (p) => (x: p.x * flipX, z: p.z)),
      ];
    }

    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters - 1.2));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters * 0.44));
    final inX = math.min(eave, (b.widthMeters - 2 * tB) * 0.35);
    final inZ = math.min(eave, (b.depthMeters - tA) * 0.35);
    final rNW = (x: -hw + tB * 0.5, z: hd - tA * 0.5);
    final rNE = (x: hw - tB * 0.5, z: hd - tA * 0.5);
    final flipZ = open == Tsuma2dOrientation.north ? -1.0 : 1.0;

    final spine = _MiteredWing(
      outerA: (x: -hw, z: hd),
      outerB: (x: hw, z: hd),
      innerB: (x: hw - tB, z: hd - tA),
      innerA: (x: -hw + tB, z: hd - tA),
      eOuterA: (x: -hw - eave, z: hd + eave),
      eOuterB: (x: hw + eave, z: hd + eave),
      eInnerB: (x: hw - tB - inX, z: hd - tA - inZ),
      eInnerA: (x: -hw + tB + inX, z: hd - tA - inZ),
      ridgeA: rNW,
      ridgeB: rNE,
      drawEndA: false,
      drawEndB: false,
      capEndA: false,
      capEndB: false,
    );
    final westArm = _MiteredWing(
      outerA: (x: -hw, z: -hd),
      outerB: (x: -hw, z: hd),
      innerB: (x: -hw + tB, z: hd - tA),
      innerA: (x: -hw + tB, z: -hd),
      eOuterA: (x: -hw - eave, z: -hd - eave),
      eOuterB: (x: -hw - eave, z: hd + eave),
      eInnerB: (x: -hw + tB + inX, z: hd - tA - inZ),
      eInnerA: (x: -hw + tB + eave, z: -hd - eave),
      ridgeA: (
        x: -hw + tB * 0.5,
        z: math.min(rNW.z - 0.4, -hd + math.min(tB * 0.42, (rNW.z + hd) * 0.6)),
      ),
      ridgeB: rNW,
      drawEndB: false,
      capEndB: false,
    );
    final eastArm = _mapWing(westArm, (p) => (x: -p.x, z: p.z));
    return [
      for (final w in [spine, westArm, eastArm])
        _mapWing(w, (p) => (x: p.x, z: p.z * flipZ)),
    ];
  }

  static List<_MiteredWing> _buildTShapeWings(Tsuma2dBuilding b) {
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final stem = b.orientation;
    const eave = 0.72;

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
      final flipX = stem == Tsuma2dOrientation.west ? -1.0 : 1.0;
      final inX = math.min(eave, (b.widthMeters - tA) * 0.35);
      final inZ = math.min(
        eave,
        math.min(hd - sz - tB * 0.5, sz + hd - tB * 0.5) * 0.4,
      );
      final rJunc = (x: -hw + tA * 0.5, z: sz);

      final barTop = _MiteredWing(
        outerA: (x: -hw, z: sz),
        outerB: (x: -hw, z: hd),
        innerB: (x: -hw + tA, z: hd),
        innerA: (x: -hw + tA, z: sz + tB * 0.5),
        eOuterA: (x: -hw - eave, z: sz),
        eOuterB: (x: -hw - eave, z: hd + eave),
        eInnerB: (x: -hw + tA + eave, z: hd + eave),
        eInnerA: (x: -hw + tA + inX, z: sz + tB * 0.5 + inZ),
        ridgeA: rJunc,
        ridgeB: (
          x: -hw + tA * 0.5,
          z: math.max(
            rJunc.z + 0.4,
            hd - math.min(tA * 0.42, (hd - rJunc.z) * 0.6),
          ),
        ),
        drawEndA: false,
        capEndA: false,
      );
      final barBot = _MiteredWing(
        outerA: (x: -hw, z: -hd),
        outerB: (x: -hw, z: sz),
        innerB: (x: -hw + tA, z: sz - tB * 0.5),
        innerA: (x: -hw + tA, z: -hd),
        eOuterA: (x: -hw - eave, z: -hd - eave),
        eOuterB: (x: -hw - eave, z: sz),
        eInnerB: (x: -hw + tA + inX, z: sz - tB * 0.5 - inZ),
        eInnerA: (x: -hw + tA + eave, z: -hd - eave),
        ridgeA: (
          x: -hw + tA * 0.5,
          z: math.min(
            rJunc.z - 0.4,
            -hd + math.min(tA * 0.42, (rJunc.z + hd) * 0.6),
          ),
        ),
        ridgeB: rJunc,
        drawEndB: false,
        capEndB: false,
      );
      final stemWing = _MiteredWing(
        outerA: (x: -hw + tA, z: sz + tB * 0.5),
        outerB: (x: hw, z: sz + tB * 0.5),
        innerB: (x: hw, z: sz - tB * 0.5),
        innerA: (x: -hw + tA, z: sz - tB * 0.5),
        eOuterA: (x: -hw + tA + inX, z: sz + tB * 0.5 + inZ),
        eOuterB: (x: hw + eave, z: sz + tB * 0.5 + eave),
        eInnerB: (x: hw + eave, z: sz - tB * 0.5 - eave),
        eInnerA: (x: -hw + tA + inX, z: sz - tB * 0.5 - inZ),
        ridgeA: rJunc,
        ridgeB: (
          x: math.max(
            rJunc.x + 0.4,
            hw - math.min(tB * 0.42, (hw - rJunc.x) * 0.6),
          ),
          z: sz,
        ),
        drawEndA: false,
        capEndA: false,
      );
      return [
        for (final w in [barTop, barBot, stemWing])
          _mapWing(w, (p) => (x: p.x * flipX, z: p.z)),
      ];
    }

    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters - 1.2));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters - 1.2));
    final maxOff = math.max<double>(0, hw - tB * 0.5 - 0.5);
    final sx = b.stemOffset.clamp(-maxOff, maxOff);
    final flipZ = stem == Tsuma2dOrientation.north ? -1.0 : 1.0;
    final inZ = math.min(eave, (b.depthMeters - tA) * 0.35);
    final inX = math.min(
      eave,
      math.min(hw - sx - tB * 0.5, sx + hw - tB * 0.5) * 0.4,
    );
    final rJunc = (x: sx, z: hd - tA * 0.5);

    final barLeft = _MiteredWing(
      outerA: (x: -hw, z: hd),
      outerB: (x: sx, z: hd),
      innerB: (x: sx - tB * 0.5, z: hd - tA),
      innerA: (x: -hw, z: hd - tA),
      eOuterA: (x: -hw - eave, z: hd + eave),
      eOuterB: (x: sx, z: hd + eave),
      eInnerB: (x: sx - tB * 0.5 - inX, z: hd - tA - inZ),
      eInnerA: (x: -hw - eave, z: hd - tA - eave),
      ridgeA: (
        x: math.min(
          rJunc.x - 0.4,
          -hw + math.min(tA * 0.42, (rJunc.x + hw) * 0.6),
        ),
        z: hd - tA * 0.5,
      ),
      ridgeB: rJunc,
      drawEndB: false,
      capEndB: false,
    );
    final barRight = _MiteredWing(
      outerA: (x: sx, z: hd),
      outerB: (x: hw, z: hd),
      innerB: (x: hw, z: hd - tA),
      innerA: (x: sx + tB * 0.5, z: hd - tA),
      eOuterA: (x: sx, z: hd + eave),
      eOuterB: (x: hw + eave, z: hd + eave),
      eInnerB: (x: hw + eave, z: hd - tA - eave),
      eInnerA: (x: sx + tB * 0.5 + inX, z: hd - tA - inZ),
      ridgeA: rJunc,
      ridgeB: (
        x: math.max(
          rJunc.x + 0.4,
          hw - math.min(tA * 0.42, (hw - rJunc.x) * 0.6),
        ),
        z: hd - tA * 0.5,
      ),
      drawEndA: false,
      capEndA: false,
    );
    final stemWing = _MiteredWing(
      outerA: (x: sx - tB * 0.5, z: -hd),
      outerB: (x: sx - tB * 0.5, z: hd - tA),
      innerB: (x: sx + tB * 0.5, z: hd - tA),
      innerA: (x: sx + tB * 0.5, z: -hd),
      eOuterA: (x: sx - tB * 0.5 - eave, z: -hd - eave),
      eOuterB: (x: sx - tB * 0.5 - inX, z: hd - tA - inZ),
      eInnerB: (x: sx + tB * 0.5 + inX, z: hd - tA - inZ),
      eInnerA: (x: sx + tB * 0.5 + eave, z: -hd - eave),
      ridgeA: (
        x: sx,
        z: math.min(
          rJunc.z - 0.4,
          -hd + math.min(tB * 0.42, (rJunc.z + hd) * 0.6),
        ),
      ),
      ridgeB: rJunc,
      drawEndB: false,
      capEndB: false,
    );
    return [
      for (final w in [barLeft, barRight, stemWing])
        _mapWing(w, (p) => (x: p.x, z: p.z * flipZ)),
    ];
  }

  static List<_MiteredWing> _buildCourtyardWings(Tsuma2dBuilding b) {
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final tA = b.wingThicknessA.clamp(2.5, math.max(2.5, b.depthMeters * 0.42));
    final tB = b.wingThicknessB.clamp(2.5, math.max(2.5, b.widthMeters * 0.42));
    const eave = 0.72;
    final inX = math.min(eave, (b.widthMeters - 2 * tB) * 0.32);
    final inZ = math.min(eave, (b.depthMeters - 2 * tA) * 0.32);

    final rNW = (x: -hw + tB * 0.5, z: hd - tA * 0.5);
    final rNE = (x: hw - tB * 0.5, z: hd - tA * 0.5);
    final rSE = (x: hw - tB * 0.5, z: -hd + tA * 0.5);
    final rSW = (x: -hw + tB * 0.5, z: -hd + tA * 0.5);

    final wings = <_MiteredWing>[];

    void addHoriz(double signZ, bool hasGap) {
      final oz = signZ * hd;
      final iz = signZ * (hd - tA);
      final rz = signZ * (hd - tA * 0.5);
      final eOz = signZ * (hd + eave);
      final eIz = signZ * (hd - tA - inZ);
      final leftR = signZ > 0 ? rNW : rSW;
      final rightR = signZ > 0 ? rNE : rSE;

      if (!hasGap || b.gateGapMeters <= 0.5) {
        wings.add(
          _MiteredWing(
            outerA: (x: -hw, z: oz),
            outerB: (x: hw, z: oz),
            innerB: (x: hw - tB, z: iz),
            innerA: (x: -hw + tB, z: iz),
            eOuterA: (x: -hw - eave, z: eOz),
            eOuterB: (x: hw + eave, z: eOz),
            eInnerB: (x: hw - tB - inX, z: eIz),
            eInnerA: (x: -hw + tB + inX, z: eIz),
            ridgeA: leftR,
            ridgeB: rightR,
            drawEndA: false,
            drawEndB: false,
            capEndA: false,
            capEndB: false,
          ),
        );
        return;
      }

      final gap = b.gateGapMeters.clamp(
        1.0,
        math.max(1.0, b.widthMeters - 2 * tB - 1.0),
      );
      final gH = gap * 0.5;
      final endEave = math.min(0.45, gH * 0.45);
      wings
        ..add(
          _MiteredWing(
            outerA: (x: -hw, z: oz),
            outerB: (x: -gH, z: oz),
            innerB: (x: -gH, z: iz),
            innerA: (x: -hw + tB, z: iz),
            eOuterA: (x: -hw - eave, z: eOz),
            eOuterB: (x: -gH + endEave, z: eOz),
            eInnerB: (x: -gH + endEave, z: eIz),
            eInnerA: (x: -hw + tB + inX, z: eIz),
            ridgeA: leftR,
            ridgeB: (x: math.max(leftR.x + 0.3, -gH - tA * 0.35), z: rz),
            drawEndA: false,
            capEndA: false,
          ),
        )
        ..add(
          _MiteredWing(
            outerA: (x: gH, z: oz),
            outerB: (x: hw, z: oz),
            innerB: (x: hw - tB, z: iz),
            innerA: (x: gH, z: iz),
            eOuterA: (x: gH - endEave, z: eOz),
            eOuterB: (x: hw + eave, z: eOz),
            eInnerB: (x: hw - tB - inX, z: eIz),
            eInnerA: (x: gH - endEave, z: eIz),
            ridgeA: (x: math.min(rightR.x - 0.3, gH + tA * 0.35), z: rz),
            ridgeB: rightR,
            drawEndB: false,
            capEndB: false,
          ),
        );
    }

    void addVert(double signX, bool hasGap) {
      final ox = signX * hw;
      final ix = signX * (hw - tB);
      final rx = signX * (hw - tB * 0.5);
      final eOx = signX * (hw + eave);
      final eIx = signX * (hw - tB - inX);
      final botR = signX < 0 ? rSW : rSE;
      final topR = signX < 0 ? rNW : rNE;

      if (!hasGap || b.gateGapMeters <= 0.5) {
        wings.add(
          _MiteredWing(
            outerA: (x: ox, z: -hd),
            outerB: (x: ox, z: hd),
            innerB: (x: ix, z: hd - tA),
            innerA: (x: ix, z: -hd + tA),
            eOuterA: (x: eOx, z: -hd - eave),
            eOuterB: (x: eOx, z: hd + eave),
            eInnerB: (x: eIx, z: hd - tA - inZ),
            eInnerA: (x: eIx, z: -hd + tA + inZ),
            ridgeA: botR,
            ridgeB: topR,
            drawEndA: false,
            drawEndB: false,
            capEndA: false,
            capEndB: false,
          ),
        );
        return;
      }

      final gap = b.gateGapMeters.clamp(
        1.0,
        math.max(1.0, b.depthMeters - 2 * tA - 1.0),
      );
      final gH = gap * 0.5;
      final endEave = math.min(0.45, gH * 0.45);
      wings
        ..add(
          _MiteredWing(
            outerA: (x: ox, z: -hd),
            outerB: (x: ox, z: -gH),
            innerB: (x: ix, z: -gH),
            innerA: (x: ix, z: -hd + tA),
            eOuterA: (x: eOx, z: -hd - eave),
            eOuterB: (x: eOx, z: -gH + endEave),
            eInnerB: (x: eIx, z: -gH + endEave),
            eInnerA: (x: eIx, z: -hd + tA + inZ),
            ridgeA: botR,
            ridgeB: (x: rx, z: math.max(botR.z + 0.3, -gH - tB * 0.35)),
            drawEndA: false,
            capEndA: false,
          ),
        )
        ..add(
          _MiteredWing(
            outerA: (x: ox, z: gH),
            outerB: (x: ox, z: hd),
            innerB: (x: ix, z: hd - tA),
            innerA: (x: ix, z: gH),
            eOuterA: (x: eOx, z: gH - endEave),
            eOuterB: (x: eOx, z: hd + eave),
            eInnerB: (x: eIx, z: hd - tA - inZ),
            eInnerA: (x: eIx, z: gH - endEave),
            ridgeA: (x: rx, z: math.min(topR.z - 0.3, gH + tB * 0.35)),
            ridgeB: topR,
            drawEndB: false,
            capEndB: false,
          ),
        );
    }

    addHoriz(1, b.gateSide == Tsuma2dOrientation.north);
    addHoriz(-1, b.gateSide == Tsuma2dOrientation.south);
    addVert(-1, b.gateSide == Tsuma2dOrientation.west);
    addVert(1, b.gateSide == Tsuma2dOrientation.east);
    return wings;
  }

  static void _drawMiteredWing(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    _MiteredWing w,
    double baseY,
    Color wallLit,
    Color wallShade,
    Color roofLit,
    Color roofShade,
    double strokeW, {
    bool hasCrimsonBalcony = false,
    bool showInterior = false,
  }) {
    final arch = TsumaArchitectureRegistry.forBuilding(b);
    if (arch != null) {
      TsumaBuildingDetailRenderer.drawDetailedMiteredWing(
        canvas,
        viewport,
        camera,
        b,
        arch,
        w.outerA,
        w.outerB,
        w.innerB,
        w.innerA,
        w.eOuterA,
        w.eOuterB,
        w.eInnerB,
        w.eInnerA,
        w.ridgeA,
        w.ridgeB,
        baseY,
        strokeW,
        drawOuter: w.drawOuter,
        drawEndB: w.drawEndB,
        drawInner: w.drawInner,
        drawEndA: w.drawEndA,
        capEndA: w.capEndA,
        capEndB: w.capEndB,
        showInterior: showInterior,
      );
      return;
    }
    final pts = [w.outerA, w.outerB, w.innerB, w.innerA];
    final wallFlags = [w.drawOuter, w.drawEndB, w.drawInner, w.drawEndA];
    final y1 = baseY + b.wallHeightMeters;

    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      pts,
      baseY,
      y1,
      wallLit,
      wallShade,
      strokeW,
      faceMask: wallFlags,
      drawWindows: camera.zoom >= 1.6,
      verandaAccent: hasCrimsonBalcony ? CartographicPalette.crimsonLit : null,
    );

    final eOuterA = camera.project(w.eOuterA.x, y1, w.eOuterA.z, viewport);
    final eOuterB = camera.project(w.eOuterB.x, y1, w.eOuterB.z, viewport);
    final eInnerB = camera.project(w.eInnerB.x, y1, w.eInnerB.z, viewport);
    final eInnerA = camera.project(w.eInnerA.x, y1, w.eInnerA.z, viewport);
    final ridgeY = y1 + b.roofHeightMeters;
    final rA = camera.project(w.ridgeA.x, ridgeY, w.ridgeA.z, viewport);
    final rB = camera.project(w.ridgeB.x, ridgeY, w.ridgeB.z, viewport);
    final refC = w.center;

    double quadDepth(double mx, double my, double mz) =>
        camera.depthKey(mx, mz) * camera.heightScale - my * camera.pitchRatio;

    final polys = <({double depth, Path path, Color color})>[
      (
        depth: quadDepth(
          (w.eOuterA.x + w.eOuterB.x + w.ridgeA.x + w.ridgeB.x) * 0.25,
          (y1 + ridgeY) * 0.5,
          (w.eOuterA.z + w.eOuterB.z + w.ridgeA.z + w.ridgeB.z) * 0.25,
        ),
        path: Path()
          ..moveTo(eOuterA.dx, eOuterA.dy)
          ..lineTo(eOuterB.dx, eOuterB.dy)
          ..lineTo(rB.dx, rB.dy)
          ..lineTo(rA.dx, rA.dy)
          ..close(),
        color:
            isFaceLit3d(
              w.eOuterA.x,
              y1,
              w.eOuterA.z,
              w.eOuterB.x,
              y1,
              w.eOuterB.z,
              w.ridgeB.x,
              ridgeY,
              w.ridgeB.z,
              refC.x,
              y1,
              refC.z,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            )
            ? roofLit
            : roofShade,
      ),
      (
        depth: quadDepth(
          (w.eInnerB.x + w.eInnerA.x + w.ridgeA.x + w.ridgeB.x) * 0.25,
          (y1 + ridgeY) * 0.5,
          (w.eInnerB.z + w.eInnerA.z + w.ridgeA.z + w.ridgeB.z) * 0.25,
        ),
        path: Path()
          ..moveTo(eInnerB.dx, eInnerB.dy)
          ..lineTo(eInnerA.dx, eInnerA.dy)
          ..lineTo(rA.dx, rA.dy)
          ..lineTo(rB.dx, rB.dy)
          ..close(),
        color:
            isFaceLit3d(
              w.eInnerB.x,
              y1,
              w.eInnerB.z,
              w.eInnerA.x,
              y1,
              w.eInnerA.z,
              w.ridgeA.x,
              ridgeY,
              w.ridgeA.z,
              refC.x,
              y1,
              refC.z,
              sunX: camera.sunX,
              sunZ: camera.sunZ,
            )
            ? roofLit
            : roofShade,
      ),
      if (w.capEndB)
        (
          depth: quadDepth(
            (w.eOuterB.x + w.eInnerB.x + w.ridgeB.x) / 3.0,
            (y1 * 2 + ridgeY) / 3.0,
            (w.eOuterB.z + w.eInnerB.z + w.ridgeB.z) / 3.0,
          ),
          path: Path()
            ..moveTo(eOuterB.dx, eOuterB.dy)
            ..lineTo(eInnerB.dx, eInnerB.dy)
            ..lineTo(rB.dx, rB.dy)
            ..close(),
          color:
              isFaceLit3d(
                w.eOuterB.x,
                y1,
                w.eOuterB.z,
                w.eInnerB.x,
                y1,
                w.eInnerB.z,
                w.ridgeB.x,
                ridgeY,
                w.ridgeB.z,
                refC.x,
                y1,
                refC.z,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              )
              ? roofLit
              : roofShade,
        ),
      if (w.capEndA)
        (
          depth: quadDepth(
            (w.eInnerA.x + w.eOuterA.x + w.ridgeA.x) / 3.0,
            (y1 * 2 + ridgeY) / 3.0,
            (w.eInnerA.z + w.eOuterA.z + w.ridgeA.z) / 3.0,
          ),
          path: Path()
            ..moveTo(eInnerA.dx, eInnerA.dy)
            ..lineTo(eOuterA.dx, eOuterA.dy)
            ..lineTo(rA.dx, rA.dy)
            ..close(),
          color:
              isFaceLit3d(
                w.eInnerA.x,
                y1,
                w.eInnerA.z,
                w.eOuterA.x,
                y1,
                w.eOuterA.z,
                w.ridgeA.x,
                ridgeY,
                w.ridgeA.z,
                refC.x,
                y1,
                refC.z,
                sunX: camera.sunX,
                sunZ: camera.sunZ,
              )
              ? roofLit
              : roofShade,
        ),
    ]..sort((a, b) => b.depth.compareTo(a.depth));
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;

    for (final p in polys) {
      canvas
        ..drawPath(p.path, Paint()..color = p.color)
        ..drawPath(p.path, ink);
    }

    canvas.drawLine(
      rA,
      rB,
      Paint()
        ..color = CartographicPalette.inkDark
        ..strokeWidth = strokeW * 1.25
        ..strokeCap = StrokeCap.round,
    );
  }

  static void _drawKoiPond(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final c = camera.project(cx, baseY + 0.05, cz, viewport);
    final w = b.widthMeters * camera.zoom;
    final h = b.depthMeters * camera.zoom * camera.pitchRatio;
    final rect = Rect.fromCenter(center: c, width: w, height: h);
    canvas
      ..drawOval(
        rect.inflate(2),
        Paint()..color = CartographicPalette.quayStone,
      )
      ..drawOval(rect, Paint()..color = const Color(0xFF7B98A6))
      ..drawOval(
        rect,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      );
  }

  static void _drawSparringRing(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final outerPts = _rectFootprint(cx, cz, hw, hd, b.yawRadians);
    const rimH = 1.15;
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      outerPts,
      baseY,
      baseY + rimH,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW,
    );

    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;

    final deckPoly = Path();
    final outerTop = [
      for (final p in outerPts)
        camera.project(p.x, baseY + rimH, p.z, viewport),
    ];
    for (var i = 0; i < 4; i++) {
      if (i == 0) {
        deckPoly.moveTo(outerTop[i].dx, outerTop[i].dy);
      } else {
        deckPoly.lineTo(outerTop[i].dx, outerTop[i].dy);
      }
    }
    deckPoly.close();
    canvas
      ..drawPath(deckPoly, Paint()..color = const Color(0xFFC4B694))
      ..drawPath(deckPoly, ink);

    final sandPts = _rectFootprint(cx, cz, hw * 0.78, hd * 0.78, b.yawRadians);
    final sandPoly = Path();
    for (var i = 0; i < 4; i++) {
      final sp = camera.project(
        sandPts[i].x,
        baseY + rimH + 0.05,
        sandPts[i].z,
        viewport,
      );
      if (i == 0) {
        sandPoly.moveTo(sp.dx, sp.dy);
      } else {
        sandPoly.lineTo(sp.dx, sp.dy);
      }
    }
    sandPoly.close();
    canvas
      ..drawPath(sandPoly, Paint()..color = const Color(0xFFE2D9BE))
      ..drawPath(sandPoly, ink..strokeWidth = strokeW * 0.75);

    final ringCenter = camera.project(cx, baseY + rimH + 0.08, cz, viewport);
    final ringR = hw * 0.52 * camera.zoom;
    canvas.drawOval(
      Rect.fromCenter(
        center: ringCenter,
        width: ringR * 2,
        height: ringR * 2 * camera.pitchRatio,
      ),
      Paint()
        ..color = const Color(0x66564834)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, strokeW * 0.85),
    );

    final postPts = _rectFootprint(cx, cz, hw * 0.86, hd * 0.86, b.yawRadians);
    final postInk = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = math.max(2.2, 0.45 * camera.zoom + strokeW)
      ..strokeCap = StrokeCap.round;
    final postWood = Paint()
      ..color = const Color(0xFF4F3E30)
      ..strokeWidth = math.max(1.3, 0.35 * camera.zoom)
      ..strokeCap = StrokeCap.round;
    for (final p in postPts) {
      final p0 = camera.project(p.x, baseY + rimH, p.z, viewport);
      final p1 = camera.project(p.x, baseY + rimH + 2.4, p.z, viewport);
      canvas
        ..drawLine(p0, p1, postInk)
        ..drawLine(p0, p1, postWood);
    }
  }

  static void _drawMonument(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final fw = b.widthMeters;
    final fd = b.depthMeters;
    final wh = b.wallHeightMeters;
    final rh = b.roofHeightMeters;
    final pts = _rectFootprint(cx, cz, fw * 0.45, fd * 0.45, b.yawRadians);
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      pts,
      baseY,
      baseY + wh,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW,
    );
    final eavePts = _rectFootprint(
      cx,
      cz,
      fw * 0.45 * 1.25,
      fd * 0.45 * 1.25,
      b.yawRadians,
    );
    final colors = _roofColors(b);
    _drawPyramidalRoof3d(
      canvas,
      viewport,
      camera,
      eavePts,
      baseY + wh,
      cx,
      baseY + wh + rh,
      cz,
      colors.lit,
      colors.shade,
      strokeW,
    );
  }

  static void _drawWallConnector(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final fw = b.widthMeters;
    final fd = math.min(1.9, b.depthMeters);
    final pts = _rectFootprint(cx, cz, fw * 0.5, fd * 0.5, b.yawRadians);
    final walls = _wallColors(b);
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      pts,
      baseY,
      baseY + 3.5,
      walls.lit,
      walls.shade,
      strokeW,
    );
    final eavePts = _rectFootprint(
      cx,
      cz,
      (fw + 0.4) * 0.5,
      (fd + 0.65) * 0.5,
      b.yawRadians,
    );
    final colors = _roofColors(b);
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      eavePts,
      baseY + 3.4,
      baseY + 4.1,
      colors.lit,
      colors.shade,
      strokeW,
    );
  }

  static void _drawSkybridge(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final fw = b.widthMeters;
    final fd = b.depthMeters;
    final deckY = baseY + 3.5;
    final pts = _rectFootprint(cx, cz, fw * 0.5, fd * 0.5, b.yawRadians);
    final walls = _wallColors(b);
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      pts,
      deckY,
      deckY + 3.0,
      walls.lit,
      walls.shade,
      strokeW,
    );
    final eavePts = _rectFootprint(cx, cz, fw * 0.56, fd * 0.58, b.yawRadians);
    final colors = _roofColors(b);
    _drawPyramidalRoof3d(
      canvas,
      viewport,
      camera,
      eavePts,
      deckY + 3.0,
      cx,
      deckY + 4.3,
      cz,
      colors.lit,
      colors.shade,
      strokeW,
    );
  }

  /// Open-oculus circular Sun Rotunda matching `a16_sun_rotunda` concept art.
  static void _drawAmaterasuSunRotunda(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final outerR = b.widthMeters * 0.5;
    final innerR = outerR * 0.54;
    const wallH = 7.3;
    final roofTopY = baseY + wallH + 5.7;
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;

    const segs = 16;
    final basePts = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * outerR,
          z: cz + math.sin((i / segs) * math.pi * 2) * outerR,
        ),
    ];
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      basePts,
      baseY,
      baseY + wallH,
      CartographicPalette.plasterLit,
      CartographicPalette.plasterShade,
      strokeW,
      drawWindows: camera.zoom >= 1.5,
    );

    final outerEaveR = outerR * 1.12;
    final midRidgeR = (outerR + innerR) * 0.52;
    final outerRing3d = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * outerEaveR,
          z: cz + math.sin((i / segs) * math.pi * 2) * outerEaveR,
        ),
    ];
    final ridgeRing3d = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * midRidgeR,
          z: cz + math.sin((i / segs) * math.pi * 2) * midRidgeR,
        ),
    ];
    final innerRing3d = [
      for (var i = 0; i < segs; i++)
        (
          x: cx + math.cos((i / segs) * math.pi * 2) * innerR,
          z: cz + math.sin((i / segs) * math.pi * 2) * innerR,
        ),
    ];

    final outerEavePts = [
      for (final p in outerRing3d)
        camera.project(p.x, baseY + wallH, p.z, viewport),
    ];
    final ridgePts = [
      for (final p in ridgeRing3d) camera.project(p.x, roofTopY, p.z, viewport),
    ];
    final innerPts = [
      for (final p in innerRing3d)
        camera.project(p.x, baseY + wallH + 0.8, p.z, viewport),
    ];

    final innerOculus = Path()..moveTo(innerPts.first.dx, innerPts.first.dy);
    for (final p in innerPts.skip(1)) {
      innerOculus.lineTo(p.dx, p.dy);
    }
    innerOculus.close();
    canvas.drawPath(
      innerOculus,
      Paint()..color = CartographicPalette.plasterShade,
    );

    final wedges =
        <({double depth, Path path, Color color, Offset ribA, Offset ribB})>[];
    for (var i = 0; i < segs; i++) {
      final j = (i + 1) % segs;
      final oa = outerRing3d[i];
      final ob = outerRing3d[j];
      final ra = ridgeRing3d[i];
      final rb = ridgeRing3d[j];
      final ia = innerRing3d[i];
      final ib = innerRing3d[j];

      final litOuter = isFaceLit3d(
        oa.x,
        baseY + wallH,
        oa.z,
        ob.x,
        baseY + wallH,
        ob.z,
        rb.x,
        roofTopY,
        rb.z,
        cx,
        baseY + wallH,
        cz,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      wedges.add((
        depth:
            camera.depthKey(
                  (oa.x + ob.x + ra.x + rb.x) * 0.25,
                  (oa.z + ob.z + ra.z + rb.z) * 0.25,
                ) *
                camera.heightScale -
            (baseY + wallH + roofTopY) * 0.5 * camera.pitchRatio,
        path: Path()
          ..moveTo(outerEavePts[i].dx, outerEavePts[i].dy)
          ..lineTo(outerEavePts[j].dx, outerEavePts[j].dy)
          ..lineTo(ridgePts[j].dx, ridgePts[j].dy)
          ..lineTo(ridgePts[i].dx, ridgePts[i].dy)
          ..close(),
        color: litOuter
            ? CartographicPalette.craneSlateLit
            : CartographicPalette.craneSlateShade,
        ribA: outerEavePts[i],
        ribB: ridgePts[i],
      ));

      final litInner = isFaceLit3d(
        ra.x,
        roofTopY,
        ra.z,
        rb.x,
        roofTopY,
        rb.z,
        ib.x,
        baseY + wallH + 0.8,
        ib.z,
        cx,
        roofTopY + 4,
        cz,
        sunX: camera.sunX,
        sunZ: camera.sunZ,
      );
      wedges.add((
        depth:
            camera.depthKey(
                  (ra.x + rb.x + ia.x + ib.x) * 0.25,
                  (ra.z + rb.z + ia.z + ib.z) * 0.25,
                ) *
                camera.heightScale -
            (roofTopY + baseY + wallH + 0.8) * 0.5 * camera.pitchRatio,
        path: Path()
          ..moveTo(ridgePts[i].dx, ridgePts[i].dy)
          ..lineTo(ridgePts[j].dx, ridgePts[j].dy)
          ..lineTo(innerPts[j].dx, innerPts[j].dy)
          ..lineTo(innerPts[i].dx, innerPts[i].dy)
          ..close(),
        color: litInner
            ? CartographicPalette.craneSlateLit
            : CartographicPalette.craneSlateShade,
        ribA: ridgePts[i],
        ribB: innerPts[i],
      ));
    }
    wedges.sort((a, b) => b.depth.compareTo(a.depth));
    final ribPaint = Paint()
      ..color = const Color(0x55242320)
      ..strokeWidth = (strokeW * 0.7).clamp(0.6, 1.0);
    for (final w in wedges) {
      canvas
        ..drawPath(w.path, Paint()..color = w.color)
        ..drawPath(
          w.path,
          Paint()
            ..color = w.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6,
        )
        ..drawLine(w.ribA, w.ribB, ribPaint);
    }

    final outerOutline = Path()
      ..moveTo(outerEavePts.first.dx, outerEavePts.first.dy);
    final ridgeOutline = Path()..moveTo(ridgePts.first.dx, ridgePts.first.dy);
    for (var i = 1; i < segs; i++) {
      outerOutline.lineTo(outerEavePts[i].dx, outerEavePts[i].dy);
      ridgeOutline.lineTo(ridgePts[i].dx, ridgePts[i].dy);
    }
    outerOutline.close();
    ridgeOutline.close();
    canvas
      ..drawPath(outerOutline, ink)
      ..drawPath(innerOculus, ink)
      ..drawPath(ridgeOutline, ink..strokeWidth = strokeW * 0.9);

    final hondenR = innerR * 0.44;
    final hondenPts = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * hondenR,
          z: cz + math.sin((i / 8) * math.pi * 2) * hondenR,
        ),
    ];
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      hondenPts,
      baseY + 1.2,
      baseY + wallH + 2.0,
      CartographicPalette.plasterLit,
      CartographicPalette.plasterShade,
      strokeW,
    );
    final hondenEave = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * hondenR * 1.25,
          z: cz + math.sin((i / 8) * math.pi * 2) * hondenR * 1.25,
        ),
    ];
    _drawPyramidalRoof3d(
      canvas,
      viewport,
      camera,
      hondenEave,
      baseY + wallH + 2.0,
      cx,
      roofTopY + 1.5,
      cz,
      CartographicPalette.craneSlateLit,
      CartographicPalette.craneSlateShade,
      strokeW,
    );

    final orbPos = camera.project(cx, roofTopY + 5.8, cz, viewport);
    final orbR = (3.4 * camera.zoom).clamp(3.0, 18.0);
    canvas
      ..drawCircle(
        orbPos,
        orbR,
        Paint()
          ..color = CartographicPalette.goldOrb
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, orbR * 0.30),
      )
      ..drawCircle(
        orbPos,
        orbR * 1.15,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      )
      ..drawCircle(
        orbPos,
        orbR * 0.48,
        Paint()..color = CartographicPalette.goldOrbShade,
      );
  }

  /// Tall battered ishigaki plinth + white bastion + golden-ochre roof.
  static void _drawShrineFortunes(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final r = b.widthMeters * 0.5;
    final plinthH = b.wallHeightMeters * 0.52;
    final upperH = b.wallHeightMeters * 0.48;
    final roofH = b.roofHeightMeters;

    final octBot = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * r,
          z: cz + math.sin((i / 8) * math.pi * 2) * r,
        ),
    ];
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      octBot,
      baseY,
      baseY + plinthH,
      CartographicPalette.quayStone,
      CartographicPalette.quayStoneShade,
      strokeW,
    );
    final octTop = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * r * 0.72,
          z: cz + math.sin((i / 8) * math.pi * 2) * r * 0.72,
        ),
    ];
    _drawBoxPrism(
      canvas,
      viewport,
      camera,
      octTop,
      baseY + plinthH,
      baseY + plinthH + upperH,
      CartographicPalette.plasterLit,
      CartographicPalette.plasterShade,
      strokeW,
    );
    final eave = [
      for (var i = 0; i < 8; i++)
        (
          x: cx + math.cos((i / 8) * math.pi * 2) * r * 0.92,
          z: cz + math.sin((i / 8) * math.pi * 2) * r * 0.92,
        ),
    ];
    _drawPyramidalRoof3d(
      canvas,
      viewport,
      camera,
      eave,
      baseY + plinthH + upperH,
      cx,
      baseY + plinthH + upperH + roofH,
      cz,
      CartographicPalette.goldOrb,
      CartographicPalette.goldOrbShade,
      strokeW,
    );
  }

  static void _drawCircularLandmark(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final colors = _roofColors(b);
    final walls = _wallColors(b);
    final radius = b.widthMeters * 0.5;
    final tierCount = math.max(1, b.tiers);
    var curY = baseY;
    final tierWallH = b.wallHeightMeters / tierCount;

    for (var t = 0; t < tierCount; t++) {
      final frac = 1.0 - t * 0.24;
      final r = radius * frac;
      const segs = 8;
      final poly = <_Pt>[
        for (var i = 0; i < segs; i++)
          (
            x: cx + math.cos((i / segs) * math.pi * 2) * r,
            z: cz + math.sin((i / segs) * math.pi * 2) * r,
          ),
      ];
      _drawBoxPrism(
        canvas,
        viewport,
        camera,
        poly,
        curY,
        curY + tierWallH,
        walls.lit,
        walls.shade,
        strokeW,
      );

      final roofBase = curY + tierWallH;
      final roofH = (b.roofHeightMeters / tierCount) * (t == 0 ? 0.95 : 1.15);
      final eaveR = r * 1.16;
      final eavePts = [
        for (var i = 0; i < segs; i++)
          (
            x: cx + math.cos((i / segs) * math.pi * 2) * eaveR,
            z: cz + math.sin((i / segs) * math.pi * 2) * eaveR,
          ),
      ];
      _drawPyramidalRoof3d(
        canvas,
        viewport,
        camera,
        eavePts,
        roofBase,
        cx,
        roofBase + roofH,
        cz,
        colors.lit,
        colors.shade,
        strokeW,
      );
      curY = roofBase + roofH * 0.42;
    }

    final finialPos = camera.project(cx, curY + 2.0, cz, viewport);
    final orbR = (1.1 * camera.zoom).clamp(2.2, 12).toDouble();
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

  static void _drawRectBuilding(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dBuilding b,
    double cx,
    double baseY,
    double cz,
    double strokeW,
  ) {
    final colors = _roofColors(b);
    final walls = _wallColors(b);
    final tiers = math.max(1, b.tiers);
    var curY = baseY;
    final tierWallH = b.wallHeightMeters / tiers;
    final hasCrimsonBalcony =
        b.district == 'House of the Red Lotus' ||
        b.id == 'poisoned_water_sake_house';

    for (var t = 0; t < tiers; t++) {
      final frac = 1.0 - t * 0.22;
      final hw = b.widthMeters * 0.5 * frac;
      final hd = b.depthMeters * 0.5 * frac;
      final basePts = _rectFootprint(cx, cz, hw, hd, b.yawRadians);

      _drawBoxPrism(
        canvas,
        viewport,
        camera,
        basePts,
        curY,
        curY + tierWallH,
        walls.lit,
        walls.shade,
        strokeW,
        drawWindows: camera.zoom >= 1.6 && hw >= 4.0,
        verandaAccent: (hasCrimsonBalcony && t == 1)
            ? CartographicPalette.crimsonLit
            : null,
      );

      final roofBase = curY + tierWallH;
      final eavePtsXZ = _rectFootprint(
        cx,
        cz,
        hw * 1.12,
        hd * 1.12,
        b.yawRadians,
      );
      final eaveScreen = [
        for (final p in eavePtsXZ) camera.project(p.x, roofBase, p.z, viewport),
      ];

      final roofH = (b.roofHeightMeters / tiers) + (t == tiers - 1 ? 0.6 : 0.0);
      final isSquarePagoda = tiers >= 3 || (hw - hd).abs() < 1.8;

      if (isSquarePagoda) {
        _drawPyramidalRoof3d(
          canvas,
          viewport,
          camera,
          eavePtsXZ,
          roofBase,
          cx,
          roofBase + roofH,
          cz,
          colors.lit,
          colors.shade,
          strokeW,
        );
      } else {
        final c = math.cos(b.yawRadians);
        final s = math.sin(b.yawRadians);
        final longIsW = hw >= hd;
        final ridgeLen = longIsW ? hw * 0.72 : hd * 0.72;
        final rx0 = longIsW ? -ridgeLen * c : -ridgeLen * s;
        final rz0 = longIsW ? ridgeLen * s : -ridgeLen * c;
        final wR0 = (x: cx + rx0, z: cz + rz0);
        final wR1 = (x: cx - rx0, z: cz - rz0);
        _drawHippedRoof3d(
          canvas,
          viewport,
          camera,
          eavePtsXZ,
          eaveScreen,
          wR0,
          wR1,
          roofBase,
          roofBase + roofH,
          cx,
          cz,
          longIsW,
          colors.lit,
          colors.shade,
          strokeW,
        );
      }
      curY = roofBase + roofH * 0.48;
    }

    if (b.id == 'poisoned_water_sake_house') {
      final crownBase = camera.project(cx, curY + 0.8, cz, viewport);
      final petalR = 5.5 * camera.zoom;
      final ink = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW;
      for (final angle in const [-0.85, -0.42, 0.0, 0.42, 0.85]) {
        final tip = Offset(
          crownBase.dx + math.sin(angle) * petalR * 1.4,
          crownBase.dy - math.cos(angle) * petalR * 1.55,
        );
        final petal = Path()
          ..moveTo(crownBase.dx - petalR * 0.35, crownBase.dy)
          ..quadraticBezierTo(
            crownBase.dx + math.sin(angle) * petalR * 0.9,
            crownBase.dy - petalR * 0.8,
            tip.dx,
            tip.dy,
          )
          ..quadraticBezierTo(
            crownBase.dx + math.sin(angle) * petalR * 0.25,
            crownBase.dy - petalR * 0.45,
            crownBase.dx + petalR * 0.35,
            crownBase.dy,
          )
          ..close();
        canvas
          ..drawPath(petal, Paint()..color = const Color(0xFFA94446))
          ..drawPath(petal, ink);
      }
      canvas
        ..drawCircle(
          Offset(crownBase.dx, crownBase.dy - petalR * 1.1),
          (1.4 * camera.zoom).clamp(2.2, 7.0),
          Paint()..color = CartographicPalette.goldOrb,
        )
        ..drawCircle(
          Offset(crownBase.dx, crownBase.dy - petalR * 1.1),
          (1.4 * camera.zoom).clamp(2.2, 7.0),
          ink,
        );
    }
  }

  static void _drawBoxPrism(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<_Pt> pts,
    double y0,
    double y1,
    Color litWall,
    Color shadeWall,
    double strokeW, {
    List<bool>? faceMask,
    bool drawWindows = false,
    Color? verandaAccent,
  }) {
    final bot = [for (final p in pts) camera.project(p.x, y0, p.z, viewport)];
    final top = [for (final p in pts) camera.project(p.x, y1, p.z, viewport)];
    final n = pts.length;
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;

    final faces = <({int idx, double depth, Path path, Color color})>[];
    for (var i = 0; i < n; i++) {
      if (faceMask != null && i < faceMask.length && !faceMask[i]) continue;
      final j = (i + 1) % n;
      final mx = (pts[i].x + pts[j].x) * 0.5;
      final mz = (pts[i].z + pts[j].z) * 0.5;
      final edgeX = bot[j].dx - bot[i].dx;
      final edgeY = bot[j].dy - bot[i].dy;
      final cross =
          edgeX * (top[i].dy - bot[i].dy) - edgeY * (top[i].dx - bot[i].dx);
      if (cross >= 0) continue;

      final nx = pts[j].z - pts[i].z;
      final nz = -(pts[j].x - pts[i].x);
      final sunDot = nx * 0.54 + nz * 0.61;
      final faceColor = sunDot >= 0 ? litWall : shadeWall;

      final p = Path()
        ..moveTo(bot[i].dx, bot[i].dy)
        ..lineTo(bot[j].dx, bot[j].dy)
        ..lineTo(top[j].dx, top[j].dy)
        ..lineTo(top[i].dx, top[i].dy)
        ..close();
      faces.add((
        idx: i,
        depth: camera.depthKey(mx, mz),
        path: p,
        color: faceColor,
      ));
    }

    faces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in faces) {
      final i = f.idx;
      final j = (i + 1) % n;
      canvas
        ..drawPath(f.path, Paint()..color = f.color)
        ..drawPath(f.path, ink);

      if (verandaAccent != null) {
        final railL = Offset.lerp(bot[i], top[i], 0.25)!;
        final railR = Offset.lerp(bot[j], top[j], 0.25)!;
        canvas.drawLine(
          railL,
          railR,
          Paint()
            ..color = verandaAccent
            ..strokeWidth = math.max(1.5, strokeW * 1.4),
        );
      }

      if (drawWindows) {
        final spanPx = (bot[j] - bot[i]).distance;
        final winCount = (spanPx / (5.5 * camera.zoom)).floor().clamp(1, 5);
        final winPaint = Paint()..color = const Color(0xFF2B2825);
        for (var w = 0; w < winCount; w++) {
          final t = (w + 0.5) / winCount;
          final bMid = Offset.lerp(bot[i], bot[j], t)!;
          final tMid = Offset.lerp(top[i], top[j], t)!;
          final center = Offset.lerp(bMid, tMid, 0.56)!;
          final wh = (bot[i] - top[i]).distance * 0.28;
          final ww = math.max(1.6, wh * 0.85);
          canvas.drawRect(
            Rect.fromCenter(center: center, width: ww, height: wh),
            winPaint,
          );
        }
      }
    }
  }

  static void _drawPyramidalRoof3d(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<_Pt> worldEave,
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
      final p = Path()
        ..moveTo(eave[i].dx, eave[i].dy)
        ..lineTo(eave[j].dx, eave[j].dy)
        ..lineTo(apex.dx, apex.dy)
        ..close();
      final mx = (worldEave[i].x + worldEave[j].x + apexX) / 3.0;
      final my = (eaveY * 2 + apexY) / 3.0;
      final mz = (worldEave[i].z + worldEave[j].z + apexZ) / 3.0;
      final isLit = isFaceLit3d(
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
        path: p,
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

  static void _drawHippedRoof3d(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    List<_Pt> worldEave,
    List<Offset> eave,
    _Pt worldR0,
    _Pt worldR1,
    double eaveY,
    double ridgeY,
    double cx,
    double cz,
    bool longIsW,
    Color lit,
    Color shade,
    double strokeW,
  ) {
    final r0 = camera.project(worldR0.x, ridgeY, worldR0.z, viewport);
    final r1 = camera.project(worldR1.x, ridgeY, worldR1.z, viewport);
    double depth3d(double mx, double my, double mz) =>
        camera.depthKey(mx, mz) * camera.heightScale - my * camera.pitchRatio;

    ({double depth, Path path, Color color}) quadFace(
      int i0,
      int i1,
      _Pt ra,
      _Pt rb,
      Offset sa,
      Offset sb,
    ) => (
      depth: depth3d(
        (worldEave[i0].x + worldEave[i1].x + ra.x + rb.x) * 0.25,
        (eaveY + ridgeY) * 0.5,
        (worldEave[i0].z + worldEave[i1].z + ra.z + rb.z) * 0.25,
      ),
      path: Path()
        ..moveTo(eave[i0].dx, eave[i0].dy)
        ..lineTo(eave[i1].dx, eave[i1].dy)
        ..lineTo(sb.dx, sb.dy)
        ..lineTo(sa.dx, sa.dy)
        ..close(),
      color:
          isFaceLit3d(
            worldEave[i0].x,
            eaveY,
            worldEave[i0].z,
            worldEave[i1].x,
            eaveY,
            worldEave[i1].z,
            rb.x,
            ridgeY,
            rb.z,
            cx,
            eaveY,
            cz,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          )
          ? lit
          : shade,
    );

    ({double depth, Path path, Color color}) triFace(
      int i0,
      int i1,
      _Pt rr,
      Offset sr,
    ) => (
      depth: depth3d(
        (worldEave[i0].x + worldEave[i1].x + rr.x) / 3.0,
        (eaveY * 2 + ridgeY) / 3.0,
        (worldEave[i0].z + worldEave[i1].z + rr.z) / 3.0,
      ),
      path: Path()
        ..moveTo(eave[i0].dx, eave[i0].dy)
        ..lineTo(eave[i1].dx, eave[i1].dy)
        ..lineTo(sr.dx, sr.dy)
        ..close(),
      color:
          isFaceLit3d(
            worldEave[i0].x,
            eaveY,
            worldEave[i0].z,
            worldEave[i1].x,
            eaveY,
            worldEave[i1].z,
            rr.x,
            ridgeY,
            rr.z,
            cx,
            eaveY,
            cz,
            sunX: camera.sunX,
            sunZ: camera.sunZ,
          )
          ? lit
          : shade,
    );

    final quads =
        (longIsW
              ? [
                  quadFace(0, 1, worldR0, worldR1, r0, r1),
                  quadFace(2, 3, worldR1, worldR0, r1, r0),
                  triFace(1, 2, worldR1, r1),
                  triFace(3, 0, worldR0, r0),
                ]
              : [
                  quadFace(1, 2, worldR0, worldR1, r0, r1),
                  quadFace(3, 0, worldR1, worldR0, r1, r0),
                  triFace(0, 1, worldR0, r0),
                  triFace(2, 3, worldR1, r1),
                ])
          ..sort((a, b) => b.depth.compareTo(a.depth));
    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;
    for (final q in quads) {
      canvas
        ..drawPath(q.path, Paint()..color = q.color)
        ..drawPath(q.path, ink);
    }
    canvas.drawLine(
      r0,
      r1,
      Paint()
        ..color = CartographicPalette.inkDark
        ..strokeWidth = strokeW * 1.25
        ..strokeCap = StrokeCap.round,
    );
  }
}
