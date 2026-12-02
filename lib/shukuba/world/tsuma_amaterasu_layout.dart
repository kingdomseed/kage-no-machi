import 'dart:math' as math;

/// Reusable Torii scale presets preserved across Tsuma & future districts.
enum TsumaToriiScaleVariant {
  smallShrine(scale: 1, widthMeters: 6.4),
  mediumGrand(scale: 1.64, widthMeters: 10.5),
  colossalOtorii(scale: 2.25, widthMeters: 14.4);

  new({required this.scale, required this.widthMeters});

  final double scale;
  final double widthMeters;
}

/// Unified two-level hillside geometry, elevation terraces, staircase ascent,
/// and wall-thickness footprints for the Temple to Amaterasu district.
abstract final class TsumaAmaterasuLayout {
  static const TsumaToriiScaleVariant activeToriiVariant =
      TsumaToriiScaleVariant.colossalOtorii;

  // Temple local frame centered on the Level 2 Sun Rotunda.
  static const double originX = -86;
  static const double originZ = 128;
  static const double fx = 0.8210783;
  static const double fz = 0.5708156;
  static const double rx = 0.5708156;
  static const double rz = -0.8210783;
  static const double yawForward = 0.963356;

  static const double mapSpanX = 760;
  static const double mapSpanZ = 660;

  static const double level0Y = 3.8;
  static const double level1Y = 8.4;
  static const double level2Y = 14;

  static const double giantStairStartF = -59.5;
  static const double giantStairEndF = -25.5;
  static const double giantStairTreadWidth = 9.2;
  static const double giantStairCurbWidth = 1.25;

  /// 7 Torii gates at uniform 5.5 m pitch: #1 on Level 0 in front of stairs,
  /// #2-#7 ascending the 34.0 m Giant Ceremonial Staircase.
  static const List<double> toriiGateF = [
    -62,
    -56.5,
    -51,
    -45.5,
    -40,
    -34.5,
    -29,
  ];

  static const double outerWallDepthMeters = 4.4;
  static const double innerWallDepthMeters = 2.2;

  static const double l1FMin = -35.9;
  static const double l1FMax = 37.3;
  static const double l1RMin = 6;
  static const double l1RMax = 50.5;
  static const double l1NwRMin = -44.8;
  static const double l1NwRMax = -6;
  static const double l1NwFMax = 24.5;
  static const double l1Batter = 2.18;

  static const double l2FMin = -25.5;
  static const double l2FMax = 24.5;
  static const double l2RMin = -21;
  static const double l2RMax = 23.5;
  static const double l2Batter = 1.09;

  /// Clear open walkway width between the inner face of Level 1's SW Thick
  /// Outer Wall (`F = -31.5 m`) and the battered base toe of Level 2's
  /// Upper Stonework #2 (`F = -26.59 m`).
  static const double smallGapMeters = 4.91;

  /// Clear open walkway width across the left (NW) side of Level 1 between
  /// the inner face of the NW Thick Outer Wall (`R = -40.4 m`) and Level 2's
  /// battered NW cliff toe (`R = -22.09 m`).
  static const double nwCourtWidthMeters = 18.31;

  static ({double x, double z}) frToXZ(double f, double r) =>
      (x: originX + f * fx + r * rx, z: originZ + f * fz + r * rz);

  static ({double f, double r}) xzToFR(double x, double z) {
    final dx = x - originX;
    final dz = z - originZ;
    return (f: dx * fx + dz * fz, r: dx * rx + dz * rz);
  }

  static ({double u, double v}) frToUV(double f, double r) {
    final p = frToXZ(f, r);
    return (u: p.x / mapSpanX + 0.50, v: 0.58 - p.z / mapSpanZ);
  }

  static double giantStairSurfaceY(double f) {
    final t = ((f - giantStairStartF) / (giantStairEndF - giantStairStartF))
        .clamp(0.0, 1.0);
    return level0Y + (level2Y - level0Y) * t;
  }

  static bool isInsideAmaterasuCompound(double x, double z) {
    final fr = xzToFR(x, z);
    return fr.f >= -66 && fr.f <= 46 && fr.r >= -52 && fr.r <= 58;
  }

  static double _quintic(double t) {
    final c = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double _sdBox(
    double f,
    double r,
    double f0,
    double f1,
    double r0,
    double r1,
  ) {
    final df = math.max(f0 - f, f - f1);
    final dr = math.max(r0 - r, r - r1);
    if (df > 0.0 && dr > 0.0) {
      return math.sqrt(df * df + dr * dr);
    }
    return math.max(df, dr);
  }

  static double applyTwoLevelHillTerrain(
    double x,
    double z,
    double baseLandY,
  ) {
    final fr = xzToFR(x, z);
    final f = fr.f;
    final r = fr.r;
    if (f < -72.0 || f > 105.0 || r < -88.0 || r > 72.0) {
      return baseLandY;
    }

    var y = baseLandY;

    // 1. Level 0 approach apron covering Torii #1, A-02, A-03, A-04 foot,
    // and the NW/SW cliff base.
    final sdL0 = _sdBox(f, r, -64, -37.2, -49, 55);
    if (sdL0 < 6.0) {
      final w0 = _quintic(((6.0 - sdL0) / 6.0).clamp(0.0, 1.0));
      y = y + (level0Y - y) * w0;
    }

    // 1b. Elevated mountain bench & rising backslope behind the Temple
    // (+F >= 26): the temple embeds into the mountainside so the East Gate
    // exit and north annexes stay elevated (>= Level 1 = 8.4 m) and climb
    // smoothly into the northern mountain spires instead of dropping back down
    // to Level 0.
    final sdBack = _sdBox(f, r, 35, 72, -58, 44);
    if (sdBack < 15.0) {
      final wBack = _quintic(((15.0 - sdBack) / 15.0).clamp(0.0, 1.0));
      final fRaw = math.max<double>(0, f - 40);
      final fClimb = fRaw * 0.14 + 0.0022 * fRaw * fRaw;
      final rClimb =
          math.max<double>(0, 24 - r) *
          0.075 *
          _quintic(((f - 37.5) / 14.0).clamp(0.0, 1.0));
      final nwRearClimb =
          math.max<double>(0, f - 24) *
          0.18 *
          _quintic(((-14.0 - r) / 14.0).clamp(0.0, 1.0));
      final undulMask = _quintic(((f - 37.5) / 5.0).clamp(0.0, 1.0));
      final hillUndul =
          (0.48 * math.sin(f * 0.16 + r * 0.11) +
              0.34 * math.cos(f * 0.11 - r * 0.17)) *
          undulMask;
      final backTarget = level1Y + fClimb + rClimb + nwRearClimb + hillUndul;
      if (backTarget > y) {
        y = y + (backTarget - y) * wBack;
      }
    }

    // 1c. Gently lower only the outer NW skirt alongside the NW outer wall
    // (F in [-36, 18], R in [-48, -45.2]) so green grass clears the NW curb
    // without carving a cliff scar or lowering the elevated back mountainside.
    final sdNwOuter = _sdBox(f, r, -36, 18, -48, -45.2);
    if (sdNwOuter < 20.0) {
      final wNwOut = _quintic(((20.0 - sdNwOuter) / 20.0).clamp(0.0, 1.0));
      final frontMask = 1.0 - _quintic(((f - 16.0) / 10.0).clamp(0.0, 1.0));
      y = math.max(level0Y, y - 4.0 * wNwOut * frontMask);
    }

    // 2. Level 1 SE/Main Outer Court (8.4 m) plus the rear East-Gate lane
    // pocket behind Level 2 (F in [25.5, 37.3], R in [-12, 10]), pulled ~1.0 m
    // inside the outer SE/SW stone cliffs so grass never protrudes past stone.
    final sdL1 = _sdBox(f, r, -34.2, 33.8, 6.4, 49);
    final sdEastPocket = _sdBox(f, r, 25.5, 37.3, -12, 10);
    final sdL1All = math.min(sdL1, sdEastPocket);
    if (sdL1All < 1.2) {
      final wL1 = _quintic(((1.2 - sdL1All) / 2.2).clamp(0.0, 1.0));
      y = y + (level1Y - y) * wL1;
    }

    // 3. Level 1 Left (NW) Wide Walkable Courtyard (8.4 m), similarly inset
    // inside its battered stone cliff so NW/SW cliff toes stay crisp.
    final sdNW = _sdBox(f, r, -34.2, 23.6, -43, -6.4);
    if (sdNW < 1.2) {
      final wNW = _quintic(((1.2 - sdNW) / 2.2).clamp(0.0, 1.0));
      y = y + (level1Y - y) * wNW;
    }

    // 4. Level 2 Upper Inner Acropolis (14.0 m atop Upper Stonework #2).
    // Inset 4.2 m with a 1.8 m ramp so the terrain skirt ends at 2.4 m inside
    // the coping lip (strictly behind Level 2's 2.20 m wall inner backing)
    // and never pokes sawtooth triangles through the 1.09 m stone batter.
    final sdL2 = _sdBox(
      f,
      r,
      l2FMin + 4.2,
      l2FMax - 4.2,
      l2RMin + 4.2,
      l2RMax - 4.2,
    );
    if (sdL2 < 1.8) {
      final wL2 = _quintic(((1.8 - sdL2) / 1.8).clamp(0.0, 1.0));
      y = y + (level2Y - y) * wL2;
    }

    return y;
  }
}
