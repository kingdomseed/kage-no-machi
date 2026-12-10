import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:material_ui/material_ui.dart';

class _Vec3 {
  const new(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
}

class _KarstTri {
  const new({
    required this.i0,
    required this.i1,
    required this.i2,
    required this.nx,
    required this.ny,
    required this.nz,
    required this.mx,
    required this.my,
    required this.mz,
    required this.elevFrac,
    required this.base01,
    required this.base12,
    required this.base20,
  });

  final int i0;
  final int i1;
  final int i2;
  final double nx;
  final double ny;
  final double nz;
  final double mx;
  final double my;
  final double mz;
  final double elevFrac;
  final bool base01;
  final bool base12;
  final bool base20;
}

class _KarstEdge {
  const new({
    required this.a,
    required this.b,
    required this.triA,
    required this.triB,
    required this.isBase,
    required this.isSharpCrease,
  });

  final int a;
  final int b;
  final int triA;
  final int triB;
  final bool isBase;
  final bool isSharpCrease;
}

class _KarstMesh {
  const new({
    required this.cx,
    required this.cz,
    required this.snowyNW,
    required this.isCrag,
    required this.isBackdrop,
    required this.verts,
    required this.tris,
    required this.edges,
    required this.triEdges,
    required this.baseIndices,
  });

  final double cx;
  final double cz;
  final bool snowyNW;
  final bool isCrag;
  final bool isBackdrop;
  final List<_Vec3> verts;
  final List<_KarstTri> tris;
  final List<_KarstEdge> edges;
  final List<List<int>> triEdges;
  final List<int> baseIndices;
}

class TsumaLandscapeRenderer {
  static final List<Tsuma2dFlora> _cachedFlora =
      TsumaMapData.generateFloraPlacements();

  static List<Tsuma2dFlora> get flora => _cachedFlora;

  static final List<_KarstMesh> _mountainMeshes = () {
    final out = <_KarstMesh>[];
    for (var i = 0; i < TsumaMapData.worldMountainSpires.length; i++) {
      final sp = TsumaMapData.worldMountainSpires[i];
      final rawUV = TsumaMapData.mountainSpiresUV[i];
      final snowy = rawUV.$1 < 0.30 && rawUV.$2 > 0.16;
      final isBackdrop = i >= 17;
      final seed = 1009 + i * 97;
      out.add(
        _buildKarstMesh(
          cx: sp.$1,
          cz: sp.$2,
          heightM: sp.$3,
          radX: sp.$4,
          radZ: sp.$5,
          snowyNW: snowy,
          seed: seed,
          isBackdrop: isBackdrop,
        ),
      );
      if (!isBackdrop && sp.$3 >= 65) {
        final sign = _signedNoise(seed, 5) >= 0 ? 1.0 : -1.0;
        out.add(
          _buildKarstMesh(
            cx: sp.$1 + sign * 0.44 * sp.$4,
            cz: sp.$2 + _signedNoise(seed, 6) * 0.18 * sp.$5,
            heightM: sp.$3 * 0.56,
            radX: sp.$4 * 0.58,
            radZ: sp.$5 * 0.54,
            snowyNW: snowy,
            seed: seed + 409,
          ),
        );
      }
    }
    return out;
  }();

  static List<_KarstMesh>? _cosMountainMeshes;
  static List<Tsuma2dFlora>? _cosFlora;

  static void _ensureRegionalLoaded() {
    final sdf =
        CourtsOfStoneSdf.maybeInstance ??
        CourtsOfStoneSdf.ensureSyncLoadedForTest();
    if (_cosMountainMeshes == null && sdf != null) {
      final out = <_KarstMesh>[];
      for (var i = 0; i < CourtsOfStoneData.cosMountains.length; i++) {
        final r = CourtsOfStoneData.cosMountains[i];
        final cx = CourtsOfStoneData.fxToWorldX(r.fx);
        final cz = CourtsOfStoneData.fyToWorldZ(r.fy);
        final seed = 5003 + i * 113;
        final isBackdrop = r.heightM < 300;
        final hScale = r.heightM * 1.65;
        final rxScale = r.radXM * 1.45;
        final rzScale = r.radZM * 1.45;
        out.add(
          _buildKarstMesh(
            cx: cx,
            cz: cz,
            heightM: hScale,
            radX: rxScale,
            radZ: rzScale,
            snowyNW: r.snowy,
            seed: seed,
            isBackdrop: isBackdrop,
            regionalSdf: sdf,
          ),
        );
        if (!isBackdrop && r.heightM >= 360) {
          final sign = _signedNoise(seed, 5) >= 0 ? 1.0 : -1.0;
          out.add(
            _buildKarstMesh(
              cx: cx + sign * 0.42 * rxScale,
              cz: cz + _signedNoise(seed, 6) * 0.18 * rzScale,
              heightM: hScale * 0.54,
              radX: rxScale * 0.56,
              radZ: rzScale * 0.52,
              snowyNW: r.snowy,
              seed: seed + 509,
              regionalSdf: sdf,
            ),
          );
        }
      }
      _cosMountainMeshes = out;
    }

    if (_cosFlora == null && sdf != null) {
      final flora = <Tsuma2dFlora>[];
      final rng = math.Random(16030999);
      for (final g in CourtsOfStoneData.cosPineGroves) {
        final gx = CourtsOfStoneData.fxToWorldX(g.$1);
        final gz = CourtsOfStoneData.fyToWorldZ(g.$2);
        for (var i = 0; i < g.$3; i++) {
          final ang = rng.nextDouble() * math.pi * 2;
          final rad = math.sqrt(rng.nextDouble()) * g.$4;
          final x = gx + math.cos(ang) * rad;
          final z = gz + math.sin(ang) * rad;
          if (x * x + z * z <= 680.0 * 680.0) continue;
          if (sdf.sampleWaterDist(x, z) < 35.0) continue;
          flora.add((
            id: 'cos_pine_${flora.length}',
            kind: Tsuma2dFloraKind.pine,
            x: x,
            y: 0,
            z: z,
            yaw: rng.nextDouble() * math.pi * 2,
            scale: 78.0 + rng.nextDouble() * 44.0,
          ));
        }
      }
      for (final b in CourtsOfStoneData.cosBlossomGroves) {
        final bx = CourtsOfStoneData.fxToWorldX(b.$1);
        final bz = CourtsOfStoneData.fyToWorldZ(b.$2);
        for (var i = 0; i < b.$3; i++) {
          final ang = rng.nextDouble() * math.pi * 2;
          final rad = math.sqrt(rng.nextDouble()) * b.$4;
          final x = bx + math.cos(ang) * rad;
          final z = bz + math.sin(ang) * rad;
          if (x * x + z * z <= 680.0 * 680.0) continue;
          if (sdf.sampleWaterDist(x, z) < 35.0) continue;
          flora.add((
            id: 'cos_blossom_${flora.length}',
            kind: Tsuma2dFloraKind.blossom,
            x: x,
            y: 0,
            z: z,
            yaw: rng.nextDouble() * math.pi * 2,
            scale: 68.0 + rng.nextDouble() * 34.0,
          ));
        }
      }
      _cosFlora = flora;
    }
  }

  static final Map<String, _KarstMesh> _cragMeshes = {
    for (final f in _cachedFlora)
      if (f.kind == Tsuma2dFloraKind.crag)
        f.id: _buildKarstMesh(
          cx: f.x,
          cz: f.z,
          heightM: f.scale * 0.46,
          radX: f.scale * 0.64,
          radZ: f.scale * 0.56,
          snowyNW: false,
          seed: f.id.hashCode,
          isCrag: true,
        ),
  };

  static Iterable<({double x, double z})> get mountainBaseVertices sync* {
    for (final mesh in _mountainMeshes) {
      for (final idx in mesh.baseIndices) {
        final v = mesh.verts[idx];
        yield (x: v.x, z: v.z);
      }
    }
  }

  static double _hash1(int n) {
    var x = (n * 747796405 + 2891336453) & 0xffffffff;
    x = (((x >> ((x >> 28) + 4)) ^ x) * 277803737) & 0xffffffff;
    x = ((x >> 22) ^ x) & 0x7fffffff;
    return x / 2147483647.0;
  }

  static double _signedNoise(int seed, int step) =>
      _hash1(seed * 31 + step * 131) * 2.0 - 1.0;

  static ({double x, double z}) _clampBaseAwayFromWater(
    double cx,
    double cz,
    double bx,
    double bz,
    double minSafeWater, {
    CourtsOfStoneSdf? regionalSdf,
  }) {
    double waterDist(double x, double z) => regionalSdf != null
        ? regionalSdf.sampleWaterDist(x, z)
        : TsumaMapData.sampleWaterField(x, z).signedDist;

    if (waterDist(bx, bz) >= minSafeWater) {
      return (x: bx, z: bz);
    }
    var lo = 0.15;
    var hi = 1.0;
    var bestX = cx + (bx - cx) * lo;
    var bestZ = cz + (bz - cz) * lo;
    for (var step = 0; step < 10; step++) {
      final mid = (lo + hi) * 0.5;
      final mx = cx + (bx - cx) * mid;
      final mz = cz + (bz - cz) * mid;
      if (waterDist(mx, mz) >= minSafeWater) {
        bestX = mx;
        bestZ = mz;
        lo = mid;
      } else {
        hi = mid;
      }
    }
    if (waterDist(bestX, bestZ) < minSafeWater) {
      if (waterDist(cx, cz) >= minSafeWater) {
        return (x: cx, z: cz);
      }
    }
    return (x: bestX, z: bestZ);
  }

  static _KarstMesh _buildKarstMesh({
    required double cx,
    required double cz,
    required double heightM,
    required double radX,
    required double radZ,
    required bool snowyNW,
    required int seed,
    bool isCrag = false,
    bool isBackdrop = false,
    CourtsOfStoneSdf? regionalSdf,
  }) {
    final verts = <_Vec3>[];
    final tris = <_KarstTri>[];
    final baseIndices = <int>[];

    final ribs = isCrag ? 8 : (isBackdrop ? 12 : 10);
    final half = ribs ~/ 2;
    final baseScale = isCrag ? 0.62 : (isBackdrop ? 0.66 : 0.74);
    final peakH = isCrag
        ? heightM * 0.72
        : heightM * (isBackdrop ? 0.44 : 0.68);
    final minSafeWater = isCrag ? 1.2 : (regionalSdf != null ? 40.0 : 4.5);

    final ridgeYaw = _signedNoise(seed, 3) * 0.35;
    final ux = math.cos(ridgeYaw);
    final uz = math.sin(ridgeYaw);
    final pxPerp = -uz;
    final pzPerp = ux;

    final spineFrac = isCrag ? 0.16 : (isBackdrop ? 0.18 : 0.15);
    final spineSpanX = spineFrac * baseScale * radX;
    final spineSpanZ = spineFrac * baseScale * radZ;

    final mx = cx + _signedNoise(seed, 1) * 0.05 * baseScale * radX;
    final mz = cz + _signedNoise(seed, 2) * 0.05 * baseScale * radZ;
    final leftFactor = isCrag ? 0.85 : (isBackdrop ? 0.78 : 0.80);
    final rightFactor = isCrag ? 0.88 : (isBackdrop ? 0.82 : 0.84);
    final hL = peakH * (leftFactor + _signedNoise(seed, 4) * 0.05);
    final hR = peakH * (rightFactor + _signedNoise(seed, 5) * 0.05);

    final axL =
        mx - ux * spineSpanX + pxPerp * _signedNoise(seed, 6) * 0.05 * radZ;
    final azL =
        mz - uz * spineSpanZ + pzPerp * _signedNoise(seed, 6) * 0.05 * radZ;
    final axR =
        mx + ux * spineSpanX + pxPerp * _signedNoise(seed, 7) * 0.05 * radZ;
    final azR =
        mz + uz * spineSpanZ + pzPerp * _signedNoise(seed, 7) * 0.05 * radZ;

    final ringIndices = <List<int>>[];

    // Ring 0: Grounded base ring (y = 0) with water-safety radial clamp
    final r0 = <int>[];
    final ribAngles = <double>[];
    for (var i = 0; i < ribs; i++) {
      final baseAng = ridgeYaw + (i * math.pi * 2) / ribs;
      final isSpineTip = i == 0 || i == half;
      final angJitter = isSpineTip ? 0.04 : 0.14;
      final ang = baseAng + _signedNoise(seed, 10 + i) * angJitter;
      final spur = isSpineTip ? 1.12 : (i.isEven ? 1.02 : 0.78);
      final rScale = baseScale * (spur + _signedNoise(seed, 30 + i) * 0.10);
      ribAngles.add(ang);
      final rawX = cx + math.cos(ang) * radX * rScale;
      final rawZ = cz + math.sin(ang) * radZ * rScale;
      final safe = _clampBaseAwayFromWater(
        cx,
        cz,
        rawX,
        rawZ,
        minSafeWater,
        regionalSdf: regionalSdf,
      );
      final idx = verts.length;
      verts.add(_Vec3(safe.x, 0, safe.z));
      r0.add(idx);
      baseIndices.add(idx);
    }
    ringIndices.add(r0);

    if (isCrag) {
      final r1 = <int>[];
      for (var i = 0; i < ribs; i++) {
        final ang = ribAngles[i] + 0.12;
        final rFrac = 0.56 + _signedNoise(seed, 50 + i) * 0.07;
        final bx = verts[r0[i]].x;
        final bz = verts[r0[i]].z;
        final vx = mx + (bx - mx) * rFrac + math.cos(ang) * radX * 0.05;
        final vz = mz + (bz - mz) * rFrac + math.sin(ang) * radZ * 0.05;
        final vy = peakH * (0.58 + _signedNoise(seed, 70 + i) * 0.12);
        r1.add(verts.length);
        verts.add(_Vec3(vx, vy, vz));
      }
      ringIndices.add(r1);
    } else {
      final r1 = <int>[];
      final r2 = <int>[];
      for (var i = 0; i < ribs; i++) {
        final bx = verts[r0[i]].x;
        final bz = verts[r0[i]].z;
        final twist1 = ribAngles[i] + 0.10;
        final f1 = 0.62 + _signedNoise(seed, 50 + i) * 0.05;
        r1.add(verts.length);
        verts.add(
          _Vec3(
            mx + (bx - mx) * f1 + math.cos(twist1) * radX * 0.04,
            peakH * (0.28 + _signedNoise(seed, 70 + i) * 0.06),
            mz + (bz - mz) * f1 + math.sin(twist1) * radZ * 0.04,
          ),
        );

        final twist2 = ribAngles[i] - 0.08;
        final f2 = 0.34 + _signedNoise(seed, 90 + i) * 0.04;
        r2.add(verts.length);
        verts.add(
          _Vec3(
            mx + (bx - mx) * f2 + math.cos(twist2) * radX * 0.03,
            peakH * (0.64 + _signedNoise(seed, 110 + i) * 0.07),
            mz + (bz - mz) * f2 + math.sin(twist2) * radZ * 0.03,
          ),
        );
      }
      ringIndices
        ..add(r1)
        ..add(r2);
    }

    final apexR = verts.length;
    verts.add(_Vec3(axR, hR, azR));
    final apexM = verts.length;
    verts.add(_Vec3(mx, peakH, mz));
    final apexL = verts.length;
    verts.add(_Vec3(axL, hL, azL));

    void addTri(
      int a,
      int b,
      int c, {
      bool b01 = false,
      bool b12 = false,
      bool b20 = false,
    }) {
      var i1 = b;
      var i2 = c;
      var edge01 = b01;
      var edge20 = b20;
      final va = verts[a];
      final vb = verts[i1];
      final vc = verts[i2];
      final e1 = vb - va;
      final e2 = vc - va;
      var nx = e1.y * e2.z - e1.z * e2.y;
      var ny = e1.z * e2.x - e1.x * e2.z;
      var nz = e1.x * e2.y - e1.y * e2.x;
      final triMx = (va.x + vb.x + vc.x) / 3.0;
      final triMy = (va.y + vb.y + vc.y) / 3.0;
      final triMz = (va.z + vb.z + vc.z) / 3.0;
      final outX = triMx - cx;
      final outY = triMy;
      final outZ = triMz - cz;
      if (nx * outX + ny * outY + nz * outZ < 0) {
        i1 = c;
        i2 = b;
        edge01 = b20;
        edge20 = b01;
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (len < 1e-6) return;
      tris.add(
        _KarstTri(
          i0: a,
          i1: i1,
          i2: i2,
          nx: nx / len,
          ny: ny / len,
          nz: nz / len,
          mx: triMx,
          my: triMy,
          mz: triMz,
          elevFrac: (triMy / math.max(1.0, peakH)).clamp(0.0, 1.0),
          base01: edge01,
          base12: b12,
          base20: edge20,
        ),
      );
    }

    for (var r = 0; r < ringIndices.length - 1; r++) {
      final low = ringIndices[r];
      final high = ringIndices[r + 1];
      final isLowest = r == 0;
      for (var i = 0; i < ribs; i++) {
        final next = (i + 1) % ribs;
        addTri(low[i], low[next], high[next], b01: isLowest);
        addTri(low[i], high[next], high[i]);
      }
    }

    // Connect top ring to the 3-vertex sculpted ridge spine (manifold cap)
    final topRing = ringIndices.last;
    final mLo = half ~/ 2;
    for (var i = 0; i < mLo; i++) {
      addTri(topRing[i], topRing[i + 1], apexR);
    }
    addTri(topRing[mLo], apexM, apexR);
    addTri(topRing[mLo], topRing[mLo + 1], apexM);
    addTri(topRing[mLo + 1], apexL, apexM);
    for (var i = mLo + 1; i < half; i++) {
      addTri(topRing[i], topRing[i + 1], apexL);
    }

    int ribAt(int k) => topRing[k % ribs];
    final kMid = half + mLo;
    for (var k = half; k < kMid; k++) {
      addTri(ribAt(k), ribAt(k + 1), apexL);
    }
    addTri(ribAt(kMid), apexM, apexL);
    addTri(ribAt(kMid), ribAt(kMid + 1), apexM);
    addTri(ribAt(kMid + 1), apexR, apexM);
    for (var k = kMid + 1; k < ribs; k++) {
      addTri(ribAt(k), ribAt(k + 1), apexR);
    }

    final edgeMap = <int, int>{};
    final edges = <_KarstEdge>[];
    final triEdges = List<List<int>>.generate(tris.length, (_) => <int>[]);

    int edgeKey(int a, int b) => a < b ? (a << 20) | b : (b << 20) | a;

    for (var ti = 0; ti < tris.length; ti++) {
      final t = tris[ti];
      final pairs = [
        (t.i0, t.i1, t.base01),
        (t.i1, t.i2, t.base12),
        (t.i2, t.i0, t.base20),
      ];
      for (final p in pairs) {
        final a = math.min(p.$1, p.$2);
        final b = math.max(p.$1, p.$2);
        final k = edgeKey(a, b);
        final existing = edgeMap[k];
        if (existing == null) {
          final ei = edges.length;
          edgeMap[k] = ei;
          edges.add(
            _KarstEdge(
              a: a,
              b: b,
              triA: ti,
              triB: -1,
              isBase: p.$3,
              isSharpCrease: false,
            ),
          );
          triEdges[ti].add(ei);
        } else {
          final old = edges[existing];
          final other = tris[old.triA];
          final dotN = t.nx * other.nx + t.ny * other.ny + t.nz * other.nz;
          edges[existing] = _KarstEdge(
            a: old.a,
            b: old.b,
            triA: old.triA,
            triB: ti,
            isBase: old.isBase || p.$3,
            isSharpCrease: dotN < 0.78,
          );
          triEdges[ti].add(existing);
        }
      }
    }

    return _KarstMesh(
      cx: cx,
      cz: cz,
      snowyNW: snowyNW,
      isCrag: isCrag,
      isBackdrop: isBackdrop,
      verts: verts,
      tris: tris,
      edges: edges,
      triEdges: triEdges,
      baseIndices: baseIndices,
    );
  }

  static void drawHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    _drawFloraShadowsFor(canvas, viewport, camera, hatchPaint, _cachedFlora);
  }

  static void drawRegionalHatchedShadows(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
  ) {
    if (camera.zoom < 0.08) return;
    _ensureRegionalLoaded();
    final cosFlora = _cosFlora;
    if (cosFlora == null || cosFlora.isEmpty) return;
    _drawFloraShadowsFor(canvas, viewport, camera, hatchPaint, cosFlora);
  }

  static void _drawFloraShadowsFor(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Paint hatchPaint,
    List<Tsuma2dFlora> items,
  ) {
    final shadowPath = Path();
    for (final f in items) {
      if (f.kind == Tsuma2dFloraKind.crag || f.kind == Tsuma2dFloraKind.reeds) {
        continue;
      }
      final pBase = camera.project(f.x, 0, f.z, viewport);
      if (pBase.dx < -140 ||
          pBase.dx > viewport.width + 140 ||
          pBase.dy < -140 ||
          pBase.dy > viewport.height + 140) {
        continue;
      }

      final sx = camera.shadowDirX * f.scale * 0.86;
      final sz = camera.shadowDirZ * f.scale * 0.86;
      final pTip = camera.project(f.x + sx, 0, f.z + sz, viewport);
      final pMid = Offset.lerp(pBase, pTip, 0.58)!;

      final dx = pTip.dx - pBase.dx;
      final dy = pTip.dy - pBase.dy;
      final len = math.sqrt(dx * dx + dy * dy);
      if (len < 1.0) continue;
      final ux = dx / len;
      final uy = dy / len;
      final px = -uy;
      final py = ux;
      final rw = f.scale * 0.34 * camera.zoom;

      final bL = Offset(pBase.dx - px * rw * 0.24, pBase.dy - py * rw * 0.24);
      final bR = Offset(pBase.dx + px * rw * 0.24, pBase.dy + py * rw * 0.24);
      final mL = Offset(pMid.dx - px * rw, pMid.dy - py * rw);
      final mR = Offset(pMid.dx + px * rw, pMid.dy + py * rw);
      final tipBeyond = Offset(
        pTip.dx + ux * rw * 0.32,
        pTip.dy + uy * rw * 0.32,
      );

      final p = Path()
        ..moveTo(bL.dx, bL.dy)
        ..quadraticBezierTo(mL.dx, mL.dy, tipBeyond.dx, tipBeyond.dy)
        ..quadraticBezierTo(mR.dx, mR.dy, bR.dx, bR.dy)
        ..close();
      shadowPath.addPath(p, Offset.zero);
    }
    canvas.drawPath(shadowPath, hatchPaint);
  }

  static void collectDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    CartographicAssets assets,
  ) {
    final strokeW = (0.28 * camera.zoom).clamp(0.85, 1.5);
    final s0 = camera.project(0, 0, 0, viewport);
    final s1 = camera.project(camera.sunX * 15, 0, camera.sunZ * 15, viewport);
    final sdx = s1.dx - s0.dx;
    final sdy = s1.dy - s0.dy;
    final slen = math.max(1e-4, math.sqrt(sdx * sdx + sdy * sdy));
    final sunScreen = Offset(sdx / slen, sdy / slen);

    // 1. 19+ Northern 3D sculpted karst mountain ridges with slope ink-hatching
    for (final mesh in _mountainMeshes) {
      final p = camera.project(mesh.cx, 0, mesh.cz, viewport);
      if (p.dx < -460 ||
          p.dx > viewport.width + 460 ||
          p.dy < -480 ||
          p.dy > viewport.height + 400) {
        continue;
      }
      out.add((
        depth: camera.depthKey(mesh.cx, mesh.cz),
        draw: (canvas) =>
            _drawKarstMesh(canvas, viewport, camera, mesh, strokeW),
      ));
    }

    // 2. Granite Crags, Pines, Cherry Blossoms, Weeping Willows & Marsh Reeds
    for (final f in _cachedFlora) {
      final p = camera.project(f.x, f.y, f.z, viewport);
      if (p.dx < -180 ||
          p.dx > viewport.width + 180 ||
          p.dy < -180 ||
          p.dy > viewport.height + 180) {
        continue;
      }
      out.add((
        depth: camera.depthKey(f.x, f.z),
        draw: (canvas) {
          switch (f.kind) {
            case Tsuma2dFloraKind.crag:
              final mesh = _cragMeshes[f.id];
              if (mesh != null) {
                _drawKarstMesh(canvas, viewport, camera, mesh, strokeW);
              }
            case Tsuma2dFloraKind.pine:
              _drawPine(canvas, viewport, camera, f, strokeW, sunScreen);
            case Tsuma2dFloraKind.blossom:
              _drawBlossom(canvas, viewport, camera, f, strokeW, sunScreen);
            case Tsuma2dFloraKind.willow:
              _drawWillow(canvas, viewport, camera, f, strokeW, sunScreen);
            case Tsuma2dFloraKind.reeds:
              _drawReeds(canvas, viewport, camera, f, strokeW);
          }
        },
      ));
    }
  }

  static void collectRegionalDrawItems(
    List<Tsuma2dDrawItem> out,
    Size viewport,
    Tsuma2dCamera camera,
    CartographicAssets assets,
  ) {
    _ensureRegionalLoaded();
    final strokeW = (0.28 * camera.zoom).clamp(0.65, 1.35);
    final s0 = camera.project(0, 0, 0, viewport);
    final s1 = camera.project(camera.sunX * 15, 0, camera.sunZ * 15, viewport);
    final sdx = s1.dx - s0.dx;
    final sdy = s1.dy - s0.dy;
    final slen = math.max(1e-4, math.sqrt(sdx * sdx + sdy * sdy));
    final sunScreen = Offset(sdx / slen, sdy / slen);

    final meshes = _cosMountainMeshes;
    if (meshes != null) {
      for (final mesh in meshes) {
        final p = camera.project(mesh.cx, 0, mesh.cz, viewport);
        if (p.dx < -460 ||
            p.dx > viewport.width + 460 ||
            p.dy < -480 ||
            p.dy > viewport.height + 400) {
          continue;
        }
        out.add((
          depth: camera.depthKey(mesh.cx, mesh.cz),
          draw: (canvas) =>
              _drawKarstMesh(canvas, viewport, camera, mesh, strokeW),
        ));
      }
    }

    final flora = _cosFlora;
    if (flora != null) {
      final decimate = camera.zoom < 0.06;
      for (var i = 0; i < flora.length; i++) {
        if (decimate && i.isOdd) continue;
        final f = flora[i];
        final p = camera.project(f.x, f.y, f.z, viewport);
        if (p.dx < -140 ||
            p.dx > viewport.width + 140 ||
            p.dy < -140 ||
            p.dy > viewport.height + 140) {
          continue;
        }
        out.add((
          depth: camera.depthKey(f.x, f.z),
          draw: (canvas) {
            if (f.kind == Tsuma2dFloraKind.blossom) {
              _drawBlossom(canvas, viewport, camera, f, strokeW, sunScreen);
            } else {
              _drawPine(canvas, viewport, camera, f, strokeW, sunScreen);
            }
          },
        ));
      }
    }
  }

  static void _drawKarstMesh(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    _KarstMesh mesh,
    double strokeW,
  ) {
    final sunX = camera.sunX;
    const sunY = 0.5796;
    final sunZ = camera.sunZ;

    final projected = [
      for (final v in mesh.verts) camera.project(v.x, v.y, v.z, viewport),
    ];

    final visible = List<bool>.filled(mesh.tris.length, false);
    final drawn = List<bool>.filled(mesh.tris.length, false);
    final sorted = <({int idx, double depth, double sunDot})>[];

    for (var ti = 0; ti < mesh.tris.length; ti++) {
      final tri = mesh.tris[ti];
      final pa = projected[tri.i0];
      final pb = projected[tri.i1];
      final pc = projected[tri.i2];
      final cross2d =
          (pb.dx - pa.dx) * (pc.dy - pa.dy) - (pb.dy - pa.dy) * (pc.dx - pa.dx);
      if (cross2d <= 0.5) continue;
      visible[ti] = true;
      final depth =
          camera.depthKey(tri.mx, tri.mz) * camera.heightScale -
          tri.my * camera.pitchRatio;
      final sunDot = tri.nx * sunX + tri.ny * sunY + tri.nz * sunZ;
      sorted.add((idx: ti, depth: depth, sunDot: sunDot));
    }

    sorted.sort((a, b) => b.depth.compareTo(a.depth));

    final silhouettePaint = Paint()
      ..color = mesh.isBackdrop
          ? const Color(0x6E4D4539)
          : CartographicPalette.inkDark
      ..strokeWidth = mesh.isBackdrop
          ? (strokeW * 0.90).clamp(0.75, 1.35)
          : (strokeW * 1.18).clamp(0.95, 1.75)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final creasePaint = Paint()
      ..color = mesh.isBackdrop
          ? const Color(0x4A4E463A)
          : const Color(0xC8242320)
      ..strokeWidth = (strokeW * 0.85).clamp(0.7, 1.35)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final hatchPaint = Paint()
      ..color = mesh.isBackdrop
          ? const Color(0x523B3429)
          : const Color(0x7C2A231B)
      ..strokeWidth = (strokeW * 0.72).clamp(0.65, 1.15)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final entry in sorted) {
      final tri = mesh.tris[entry.idx];
      final sunDot = entry.sunDot;
      final pa = projected[tri.i0];
      final pb = projected[tri.i1];
      final pc = projected[tri.i2];

      Color fillColor;
      if (mesh.isCrag) {
        if (tri.ny > 0.68 && sunDot > 0.25) {
          fillColor = const Color(0xFF939C7E);
        } else if (sunDot >= 0.36) {
          fillColor = const Color(0xFFBBB5A5);
        } else if (sunDot >= 0.04) {
          fillColor = const Color(0xFF96948B);
        } else {
          fillColor = const Color(0xFF6F7476);
        }
      } else if (mesh.isBackdrop) {
        if (sunDot >= 0.32) {
          fillColor = const Color(0xFFD4CEB8);
        } else if (sunDot >= 0.02) {
          fillColor = const Color(0xFFC1B99F);
        } else {
          fillColor = const Color(0xFFA79F89);
        }
      } else {
        if ((mesh.snowyNW && sunDot >= 0.18) ||
            (tri.elevFrac > 0.66 && sunDot >= 0.38)) {
          fillColor = const Color(0xFFECE8DC);
        } else if (sunDot >= 0.36) {
          fillColor = const Color(0xFFE0D8C3);
        } else if (sunDot >= 0.06) {
          fillColor = mesh.snowyNW
              ? const Color(0xFFD5CFC0)
              : const Color(0xFFC5BA9F);
        } else if (sunDot >= -0.22) {
          fillColor = const Color(0xFF988E7B);
        } else {
          fillColor = const Color(0xFF7F796C);
        }
      }

      final touchesBase = tri.base01 || tri.base12 || tri.base20;
      if (!mesh.isCrag && touchesBase) {
        fillColor = Color.lerp(fillColor, const Color(0xFFC8C5AB), 0.35)!;
      }

      final triPath = Path()
        ..moveTo(pa.dx, pa.dy)
        ..lineTo(pb.dx, pb.dy)
        ..lineTo(pc.dx, pc.dy)
        ..close();

      canvas
        ..drawPath(triPath, Paint()..color = fillColor)
        ..drawPath(
          triPath,
          Paint()
            ..color = fillColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.65
            ..strokeJoin = StrokeJoin.round,
        );

      // Short tapered ridge hatching starting from top edge down ~48% of slope
      final shouldHatch =
          (!mesh.isBackdrop && sunDot < 0.14) ||
          (mesh.isBackdrop && !touchesBase && sunDot < 0.06);
      if (shouldHatch) {
        final va = mesh.verts[tri.i0];
        final vb = mesh.verts[tri.i1];
        final vc = mesh.verts[tri.i2];
        final Offset pTopA;
        final Offset pTopB;
        final Offset pBot;
        if (va.y <= vb.y && va.y <= vc.y) {
          pBot = pa;
          pTopA = pb;
          pTopB = pc;
        } else if (vb.y <= va.y && vb.y <= vc.y) {
          pBot = pb;
          pTopA = pc;
          pTopB = pa;
        } else {
          pBot = pc;
          pTopA = pa;
          pTopB = pb;
        }
        final topSpanX = pTopB.dx - pTopA.dx;
        final topSpanY = pTopB.dy - pTopA.dy;
        final topSpan = math.sqrt(topSpanX * topSpanX + topSpanY * topSpanY);
        final hatchCount = topSpan > 24 ? 5 : 3;
        canvas
          ..save()
          ..clipPath(triPath);
        for (var h = 1; h <= hatchCount; h++) {
          final t = h / (hatchCount + 1);
          final start = Offset.lerp(pTopA, pTopB, t)!;
          final end = Offset.lerp(start, pBot, 0.48)!;
          canvas.drawLine(start, end, hatchPaint);
        }
        canvas.restore();
      }

      drawn[entry.idx] = true;

      for (final ei in mesh.triEdges[entry.idx]) {
        final edge = mesh.edges[ei];
        if (edge.isBase) continue;
        final otherIdx = edge.triA == entry.idx ? edge.triB : edge.triA;
        if (otherIdx < 0 || !visible[otherIdx]) {
          canvas.drawLine(
            projected[edge.a],
            projected[edge.b],
            silhouettePaint,
          );
        } else if (edge.isSharpCrease && drawn[otherIdx]) {
          if (mesh.verts[edge.a].y == 0 || mesh.verts[edge.b].y == 0) {
            final na = mesh.tris[edge.triA];
            final nb = mesh.tris[edge.triB];
            final dot = na.nx * nb.nx + na.ny * nb.ny + na.nz * nb.nz;
            if (dot > 0.52) continue;
          }
          canvas.drawLine(projected[edge.a], projected[edge.b], creasePaint);
        }
      }
    }
  }

  static Path _scallopedPadPath(
    Offset center,
    double rx,
    double ry,
    int lobes,
    double flip,
  ) {
    final path = Path();
    final left = center.dx - rx;
    final right = center.dx + rx;
    final botY = center.dy + ry * 0.45;
    path
      ..moveTo(left, botY)
      ..quadraticBezierTo(center.dx, center.dy + ry * 0.72, right, botY);
    for (var i = 0; i < lobes; i++) {
      final t0 = i / lobes;
      final t1 = (i + 1) / lobes;
      final x0 = right - (right - left) * t0;
      final x1 = right - (right - left) * t1;
      final xm = (x0 + x1) * 0.5;
      final crownDist = 1.0 - ((t0 + t1) * 0.5 - 0.5).abs() * 1.35;
      final lean = flip * rx * 0.08;
      final yPeak =
          center.dy - ry * (0.72 + crownDist * 0.65) + (i.isEven ? -1.5 : 1.0);
      path.quadraticBezierTo(
        xm + lean,
        yPeak,
        x1,
        botY - ry * (0.35 + (i == lobes - 1 ? -0.35 : 0.45)),
      );
    }
    path.close();
    return path;
  }

  static void _drawPine(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dFlora f,
    double strokeW,
    Offset sunScreen,
  ) {
    final base = camera.project(f.x, 0, f.z, viewport);
    final top = camera.project(f.x, f.scale, f.z, viewport);
    final hash = f.id.hashCode.abs();
    final variant = hash % 3;
    final flip = (hash >> 2).isOdd ? -1.0 : 1.0;
    final hPx = (base.dy - top.dy).abs().clamp(4.0, 280.0);
    final wScale = f.scale * camera.zoom;
    if (wScale < 6.0) {
      final r = wScale.clamp(2.2, 6.0);
      final inkSmall = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7;
      canvas.drawLine(
        base,
        Offset(base.dx, base.dy - r * 0.9),
        Paint()
          ..color = const Color(0xFF564233)
          ..strokeWidth = math.max(1.2, r * 0.25)
          ..strokeCap = StrokeCap.round,
      );
      final crownRect = Rect.fromCenter(
        center: Offset(base.dx, base.dy - r * 1.15),
        width: r * 1.45,
        height: r * 1.15,
      );
      canvas
        ..drawOval(crownRect, Paint()..color = const Color(0xFF3E593E))
        ..drawOval(
          Rect.fromCenter(
            center: Offset(
              base.dx + sunScreen.dx * r * 0.2,
              base.dy - r * 1.32,
            ),
            width: r * 0.9,
            height: r * 0.65,
          ),
          Paint()..color = const Color(0xFF5D7E57),
        )
        ..drawOval(crownRect, inkSmall);
      return;
    }

    // Compact curved tapered trunk mostly nestled beneath lush bough tiers
    final midTrunk = Offset(
      base.dx + flip * wScale * 0.06,
      base.dy - hPx * 0.20,
    );
    final topTrunk = Offset(
      base.dx - flip * wScale * 0.03,
      base.dy - hPx * 0.38,
    );
    final trunkW = math.max(1.5, wScale * 0.14);
    final trunkPath = Path()
      ..moveTo(base.dx - trunkW * 0.78, base.dy)
      ..quadraticBezierTo(
        midTrunk.dx - trunkW * 0.5,
        midTrunk.dy,
        topTrunk.dx - trunkW * 0.25,
        topTrunk.dy,
      )
      ..lineTo(topTrunk.dx + trunkW * 0.25, topTrunk.dy)
      ..quadraticBezierTo(
        midTrunk.dx + trunkW * 0.5,
        midTrunk.dy,
        base.dx + trunkW * 0.78,
        base.dy,
      )
      ..close();

    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.85).clamp(0.75, 1.35)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas
      ..drawPath(trunkPath, Paint()..color = const Color(0xFF564233))
      ..drawPath(trunkPath, ink)
      ..drawLine(
        Offset(base.dx - trunkW * 1.15, base.dy),
        Offset(base.dx + trunkW * 1.15, base.dy),
        ink,
      );

    final shadeColor = switch (variant) {
      0 => const Color(0xFF37513A),
      1 => const Color(0xFF3E593E),
      _ => const Color(0xFF324A36),
    };
    const litColor = Color(0xFF5D7E57);
    const rimColor = Color(0xFF739367);

    final padSpecs = switch (variant) {
      0 => const [
        (0.28, -0.11, 0.44, 0.21, 4),
        (0.48, 0.14, 0.39, 0.19, 4),
        (0.68, -0.05, 0.32, 0.17, 3),
        (0.86, 0.03, 0.22, 0.13, 3),
      ],
      1 => const [
        (0.30, 0.10, 0.44, 0.21, 4),
        (0.52, -0.12, 0.38, 0.19, 4),
        (0.74, 0.04, 0.30, 0.16, 3),
        (0.89, -0.02, 0.20, 0.13, 3),
      ],
      _ => const [
        (0.27, -0.08, 0.43, 0.21, 4),
        (0.47, 0.11, 0.39, 0.19, 4),
        (0.67, -0.08, 0.31, 0.17, 3),
        (0.85, 0.04, 0.22, 0.13, 3),
      ],
    };

    for (final spec in padSpecs) {
      final c = Offset(
        base.dx + flip * wScale * spec.$2,
        base.dy - hPx * spec.$1,
      );
      final rx = wScale * spec.$3;
      final ry = wScale * spec.$4;
      final padPath = _scallopedPadPath(c, rx, ry, spec.$5, flip);
      final sunShift = Offset(
        sunScreen.dx * rx * 0.28,
        sunScreen.dy * ry * 0.22 - ry * 0.24,
      );

      canvas
        ..drawPath(padPath, Paint()..color = shadeColor)
        ..save()
        ..clipPath(padPath)
        ..drawOval(
          Rect.fromCenter(
            center: c + sunShift,
            width: rx * 1.85,
            height: ry * 1.65,
          ),
          Paint()..color = litColor,
        )
        ..drawOval(
          Rect.fromCenter(
            center: c + sunShift * 1.35 + Offset(0, -ry * 0.14),
            width: rx * 1.15,
            height: ry * 0.95,
          ),
          Paint()..color = rimColor,
        )
        ..restore()
        ..drawPath(padPath, ink);
    }
  }

  static void _drawBlossom(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dFlora f,
    double strokeW,
    Offset sunScreen,
  ) {
    final base = camera.project(f.x, 0, f.z, viewport);
    final top = camera.project(f.x, f.scale, f.z, viewport);
    final hPx = (base.dy - top.dy).abs().clamp(4.0, 260.0);
    final wScale = f.scale * camera.zoom;
    if (wScale < 6.0) {
      final r = wScale.clamp(2.2, 6.0);
      final inkSmall = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7;
      canvas.drawLine(
        base,
        Offset(base.dx, base.dy - r * 0.85),
        Paint()
          ..color = const Color(0xFF574236)
          ..strokeWidth = math.max(1.1, r * 0.22)
          ..strokeCap = StrokeCap.round,
      );
      final crown = Rect.fromCenter(
        center: Offset(base.dx, base.dy - r * 1.1),
        width: r * 1.5,
        height: r * 1.05,
      );
      canvas
        ..drawOval(crown, Paint()..color = const Color(0xFFDF8E99))
        ..drawOval(
          Rect.fromCenter(
            center: Offset(
              base.dx + sunScreen.dx * r * 0.2,
              base.dy - r * 1.24,
            ),
            width: r * 0.8,
            height: r * 0.55,
          ),
          Paint()..color = const Color(0xFFF3C9D0),
        )
        ..drawOval(crown, inkSmall);
      return;
    }
    final hash = f.id.hashCode.abs();
    final flip = hash.isOdd ? -1.0 : 1.0;
    final warmCoral = (hash % 3) == 0;

    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.85).clamp(0.75, 1.35)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final trunkMid = Offset(
      base.dx + flip * wScale * 0.05,
      base.dy - hPx * 0.22,
    );
    final trunkTop = Offset(
      base.dx - flip * wScale * 0.02,
      base.dy - hPx * 0.35,
    );
    final forkL = Offset(trunkTop.dx - wScale * 0.16, base.dy - hPx * 0.48);
    final forkR = Offset(trunkTop.dx + wScale * 0.16, base.dy - hPx * 0.50);
    final trunkPaint = Paint()
      ..color = const Color(0xFF574236)
      ..strokeWidth = math.max(1.5, wScale * 0.14)
      ..strokeCap = StrokeCap.round;

    canvas
      ..drawLine(
        base,
        trunkTop,
        Paint()
          ..color = CartographicPalette.inkDark
          ..strokeWidth = trunkPaint.strokeWidth + 1.5
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(base, trunkMid, trunkPaint)
      ..drawLine(trunkMid, trunkTop, trunkPaint)
      ..drawLine(
        trunkTop,
        forkL,
        trunkPaint..strokeWidth = trunkPaint.strokeWidth * 0.72,
      )
      ..drawLine(trunkTop, forkR, trunkPaint);

    final clusters = [
      (
        Offset(base.dx - flip * wScale * 0.22, base.dy - hPx * 0.46),
        wScale * 0.36,
        wScale * 0.25,
      ),
      (
        Offset(base.dx + flip * wScale * 0.22, base.dy - hPx * 0.49),
        wScale * 0.37,
        wScale * 0.26,
      ),
      (
        Offset(base.dx - flip * wScale * 0.08, base.dy - hPx * 0.65),
        wScale * 0.42,
        wScale * 0.28,
      ),
      (
        Offset(base.dx + flip * wScale * 0.09, base.dy - hPx * 0.76),
        wScale * 0.38,
        wScale * 0.27,
      ),
    ];

    var crownUnion = Path();
    for (final cl in clusters) {
      final oval = Path()
        ..addOval(
          Rect.fromCenter(
            center: cl.$1,
            width: cl.$2 * 1.9,
            height: cl.$3 * 1.8,
          ),
        );
      crownUnion = Path.combine(PathOperation.union, crownUnion, oval);
    }

    final mainCenter = clusters[2].$1;
    final mainRx = clusters[2].$2;
    final mainRy = clusters[2].$3;
    final sunShift = Offset(
      sunScreen.dx * mainRx * 0.36,
      sunScreen.dy * mainRy * 0.26 - mainRy * 0.32,
    );

    final shadeCol = warmCoral
        ? const Color(0xFFB55D6A)
        : const Color(0xFFB7626E);
    final litCol = warmCoral
        ? const Color(0xFFDF8E99)
        : const Color(0xFFE9AAB2);
    final rimCol = warmCoral
        ? const Color(0xFFF3C9D0)
        : const Color(0xFFF7DCE0);

    canvas
      ..drawPath(crownUnion, Paint()..color = shadeCol)
      ..save()
      ..clipPath(crownUnion)
      ..drawOval(
        Rect.fromCenter(
          center: mainCenter + sunShift,
          width: wScale * 1.18,
          height: wScale * 0.88,
        ),
        Paint()..color = litCol,
      )
      ..drawOval(
        Rect.fromCenter(
          center: mainCenter + sunShift * 1.3 + Offset(0, -mainRy * 0.24),
          width: wScale * 0.72,
          height: wScale * 0.48,
        ),
        Paint()..color = rimCol,
      )
      ..restore()
      ..drawPath(crownUnion, ink);

    final foldPaint = Paint()
      ..color = const Color(0x66242320)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.68).clamp(0.6, 1.05)
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawArc(
        Rect.fromCenter(
          center: Offset(
            mainCenter.dx - mainRx * 0.2,
            mainCenter.dy + mainRy * 0.32,
          ),
          width: mainRx * 0.9,
          height: mainRy * 0.5,
        ),
        math.pi * 0.12,
        math.pi * 0.65,
        false,
        foldPaint,
      )
      ..drawArc(
        Rect.fromCenter(
          center: Offset(
            mainCenter.dx + mainRx * 0.22,
            mainCenter.dy + mainRy * 0.12,
          ),
          width: mainRx * 0.75,
          height: mainRy * 0.42,
        ),
        math.pi * 0.2,
        math.pi * 0.55,
        false,
        foldPaint,
      );
  }

  static void _drawWillow(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dFlora f,
    double strokeW,
    Offset sunScreen,
  ) {
    final base = camera.project(f.x, 0, f.z, viewport);
    final top = camera.project(f.x, f.scale, f.z, viewport);
    final hPx = (base.dy - top.dy).abs().clamp(4.0, 260.0);
    final wScale = f.scale * camera.zoom;
    if (wScale < 6.0) {
      final r = wScale.clamp(2.2, 6.0);
      final inkSmall = Paint()
        ..color = CartographicPalette.inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7;
      canvas.drawLine(
        base,
        Offset(base.dx, base.dy - r * 0.85),
        Paint()
          ..color = const Color(0xFF574236)
          ..strokeWidth = math.max(1.1, r * 0.22)
          ..strokeCap = StrokeCap.round,
      );
      final crown = Rect.fromCenter(
        center: Offset(base.dx, base.dy - r * 1.1),
        width: r * 1.5,
        height: r * 1.05,
      );
      canvas
        ..drawOval(crown, Paint()..color = const Color(0xFFDF8E99))
        ..drawOval(
          Rect.fromCenter(
            center: Offset(
              base.dx + sunScreen.dx * r * 0.2,
              base.dy - r * 1.24,
            ),
            width: r * 0.8,
            height: r * 0.55,
          ),
          Paint()..color = const Color(0xFFF3C9D0),
        )
        ..drawOval(crown, inkSmall);
      return;
    }
    final flip = f.id.hashCode.isOdd ? -1.0 : 1.0;

    final trunkTop = Offset(
      base.dx + flip * wScale * 0.08,
      base.dy - hPx * 0.52,
    );
    canvas
      ..drawLine(
        base,
        trunkTop,
        Paint()
          ..color = CartographicPalette.inkDark
          ..strokeWidth = math.max(2.4, wScale * 0.15 + 1.4)
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        base,
        trunkTop,
        Paint()
          ..color = const Color(0xFF5A4A3B)
          ..strokeWidth = math.max(1.4, wScale * 0.15)
          ..strokeCap = StrokeCap.round,
      );

    final crown = Offset(trunkTop.dx, base.dy - hPx * 0.62);
    final rx = wScale * 0.48;
    final ry = wScale * 0.34;
    final canopy = Path()
      ..moveTo(crown.dx - rx, crown.dy + ry * 0.65)
      ..quadraticBezierTo(
        crown.dx - rx * 0.85,
        crown.dy - ry * 0.95,
        crown.dx,
        crown.dy - ry,
      )
      ..quadraticBezierTo(
        crown.dx + rx * 0.85,
        crown.dy - ry * 0.95,
        crown.dx + rx,
        crown.dy + ry * 0.65,
      )
      ..quadraticBezierTo(
        crown.dx,
        crown.dy + ry * 0.95,
        crown.dx - rx,
        crown.dy + ry * 0.65,
      )
      ..close();

    final ink = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.82).clamp(0.7, 1.25);

    final sunShift = Offset(
      sunScreen.dx * rx * 0.30,
      sunScreen.dy * ry * 0.22 - ry * 0.32,
    );

    canvas
      ..drawPath(canopy, Paint()..color = const Color(0xFF5E7C50))
      ..save()
      ..clipPath(canopy)
      ..drawOval(
        Rect.fromCenter(
          center: crown + sunShift,
          width: rx * 1.65,
          height: ry * 1.45,
        ),
        Paint()..color = const Color(0xFF86A46D),
      )
      ..restore()
      ..drawPath(canopy, ink);

    final frondInk = Paint()
      ..color = const Color(0x8C2B3828)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.65).clamp(0.65, 1.05)
      ..strokeCap = StrokeCap.round;
    final frondHi = Paint()
      ..color = const Color(0x998FA975)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.55).clamp(0.55, 0.9)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 9; i++) {
      final frac = (i - 4) / 4.0;
      final sx = crown.dx + frac * rx * 0.86;
      final sy = crown.dy + ry * (0.22 + (1 - frac.abs()) * 0.16);
      final drop = ry * (1.20 + (i.isEven ? 0.38 : 0.18));
      final sway = frac * rx * 0.18 + flip * 1.2;
      final fPath = Path()
        ..moveTo(sx, sy)
        ..quadraticBezierTo(
          sx + sway * 0.5,
          sy + drop * 0.55,
          sx + sway,
          sy + drop,
        );
      canvas.drawPath(fPath, i.isEven ? frondInk : frondHi);
    }
  }

  static void _drawReeds(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    Tsuma2dFlora f,
    double strokeW,
  ) {
    final base = camera.project(f.x, 0, f.z, viewport);
    final hPx = (f.scale * camera.zoom * 0.85).clamp(5.0, 26.0);
    final wSpread = hPx * 0.55;
    final bladeDark = Paint()
      ..color = const Color(0xFF5E774B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.85).clamp(0.8, 1.3)
      ..strokeCap = StrokeCap.round;
    final bladeLight = Paint()
      ..color = const Color(0xFF7C9464)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeW * 0.78).clamp(0.75, 1.2)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 6; i++) {
      final frac = (i - 2.5) / 2.5;
      final tipX = base.dx + frac * wSpread;
      final tipY = base.dy - hPx * (0.72 + (1 - frac.abs() * 0.5) * 0.28);
      final ctrlX = base.dx + frac * wSpread * 0.35;
      final ctrlY = base.dy - hPx * 0.52;
      final p = Path()
        ..moveTo(base.dx + frac * 1.4, base.dy)
        ..quadraticBezierTo(ctrlX, ctrlY, tipX, tipY);
      canvas.drawPath(p, i.isEven ? bladeDark : bladeLight);
      if (i == 1 || i == 4) {
        final headC = Offset(
          (ctrlX + tipX) * 0.5 + frac * 0.6,
          (ctrlY + tipY) * 0.5,
        );
        canvas.drawOval(
          Rect.fromCenter(center: headC, width: 2.2, height: 4.4),
          Paint()..color = const Color(0xFF6E4E34),
        );
      }
    }
  }
}
