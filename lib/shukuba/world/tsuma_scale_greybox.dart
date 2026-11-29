import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:kage_no_machi/shukuba/world/edo_kit_builder.dart'
    show EdoKitBuilder;
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:vector_math/vector_math.dart';

/// Enables the Phase 1 greybox scale-calibration overlay for Tsuma
/// (foundations, massing silhouettes, piers, bridges, boats, and `1.75 m`
/// human figures) so landmass proportions can be visually verified 1:1 against
/// zoomed PDF micro-slices before Phase 2 Tripo architecture begins.
const bool kShukubaTsumaGreybox = bool.fromEnvironment('SHUKUBA_TSUMA_GREYBOX');

/// Architectural greybox foundation + massing footprint placed on Tsuma land
/// strictly for Phase 1 scale verification.
typedef TsumaGreyboxBuilding = ({
  String id,
  double u,
  double v,
  double widthMeters,
  double depthMeters,
  double wallHeightMeters,
  double roofHeightMeters,
  int tiers,
  double yawRadians,
});

/// Scale-reference boat placed directly in Tsuma waterways at PDF dimensions.
typedef TsumaGreyboxBoat = ({
  String id,
  double u,
  double v,
  double lengthMeters,
  double beamMeters,
  double yawRadians,
  bool hasCabin,
  double sailHeightMeters,
});

/// Scale-reference wooden pier or bridge segment.
typedef TsumaGreyboxSpan = ({
  String id,
  double u0,
  double v0,
  double u1,
  double v1,
  double widthMeters,
  double deckY,
  bool covered,
  bool hasWaterwheel,
});

/// Builds lightweight, non-overlapping greybox scale-calibration geometry for
/// Tsuma: building foundations & massing blocks, piers, bridges, boats, and
/// `1.75 m` standing human figures.
class TsumaScaleGreybox {
  const new();

  /// Tripo HD `v3.1` 4-view Rokugan hero character (`Akodo Masako`, Lion Clan
  /// Bushi), normalized in Blender to `1.85 m` total height (`~1.75 m` human +
  /// Lion kabuto crest) with `y_min = 0.0` and raw un-graded PBR textures.
  static const String heroCharacterAssetPath =
      'assets/models/tsuma_hero_akodo_masako.glb';

  /// Standing placements `(u, v, yawRadians)` for Akodo Masako across key
  /// Tsuma landmarks to verify real-world character scale against buildings,
  /// piers, bridges, boats, and Tripo trees in tactical isometric cameras.
  static const List<(double, double, double)> heroCharacterSpotsUV = [
    (0.324, 0.850, -0.52), // Pagoda Peninsula south quay plaza (facing SE)
    (0.376, 0.802, 0.68), // North Harbor Quay by Torii pier (facing SW)
    (0.163, 0.572, 0.78), // Gate of Tsuma east road (clear of bridge)
  ];

  /// Traced directly off `ms_01_harbor_confluence.jpg`, `ms_02_west_approach`,
  /// and `ms_03_sw_river_crag.jpg` at `6.3 px/m` (`760 m x 660 m`).
  static const List<TsumaGreyboxBuilding> buildings = [
    // === PAGODA PENINSULA (`ms_01_harbor_confluence.jpg`) ===
    (
      id: 'peninsula_harbor_pagoda',
      u: 0.296,
      v: 0.838,
      widthMeters: 14.0,
      depthMeters: 14.0,
      wallHeightMeters: 12.5,
      roofHeightMeters: 4.5,
      tiers: 3,
      yawRadians: -0.08,
    ),
    (
      id: 'peninsula_west_warehouse_row',
      u: 0.262,
      v: 0.852,
      widthMeters: 28.0,
      depthMeters: 7.2,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.2,
      tiers: 1,
      yawRadians: -0.10,
    ),
    (
      id: 'peninsula_east_wing',
      u: 0.316,
      v: 0.844,
      widthMeters: 10.0,
      depthMeters: 6.0,
      wallHeightMeters: 3.8,
      roofHeightMeters: 1.9,
      tiers: 1,
      yawRadians: -0.10,
    ),
    (
      id: 'peninsula_triple_gable_w',
      u: 0.242,
      v: 0.825,
      widthMeters: 7.2,
      depthMeters: 12.5,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.6,
      tiers: 1,
      yawRadians: -0.06,
    ),
    (
      id: 'peninsula_triple_gable_m',
      u: 0.255,
      v: 0.825,
      widthMeters: 7.2,
      depthMeters: 12.5,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.6,
      tiers: 1,
      yawRadians: -0.06,
    ),
    (
      id: 'peninsula_triple_gable_e',
      u: 0.268,
      v: 0.825,
      widthMeters: 7.2,
      depthMeters: 12.5,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.6,
      tiers: 1,
      yawRadians: -0.06,
    ),
    (
      id: 'peninsula_hex_pavilion',
      u: 0.336,
      v: 0.838,
      widthMeters: 8.2,
      depthMeters: 8.2,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.8,
      tiers: 2,
      yawRadians: 0.0,
    ),
    (
      id: 'peninsula_east_watchtower',
      u: 0.356,
      v: 0.834,
      widthMeters: 5.2,
      depthMeters: 5.2,
      wallHeightMeters: 6.8,
      roofHeightMeters: 2.4,
      tiers: 2,
      yawRadians: 0.0,
    ),

    // === NORTH HARBOR QUAY (`Little Khanbulak` & `Merchant House`) ===
    (
      id: 'north_corner_pagoda',
      u: 0.332,
      v: 0.782,
      widthMeters: 12.5,
      depthMeters: 12.5,
      wallHeightMeters: 11.5,
      roofHeightMeters: 4.0,
      tiers: 3,
      yawRadians: 0.05,
    ),
    (
      id: 'little_khanbulak_curved_row',
      u: 0.278,
      v: 0.768,
      widthMeters: 28.0,
      depthMeters: 8.0,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.2,
      tiers: 1,
      yawRadians: -0.10,
    ),
    (
      id: 'little_khanbulak_west_row',
      u: 0.244,
      v: 0.760,
      widthMeters: 24.0,
      depthMeters: 7.5,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.1,
      tiers: 1,
      yawRadians: 0.14,
    ),
    (
      id: 'north_quay_shop_w',
      u: 0.350,
      v: 0.783,
      widthMeters: 11.2,
      depthMeters: 6.4,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      yawRadians: 0.04,
    ),
    (
      id: 'north_quay_gate_shop',
      u: 0.368,
      v: 0.784,
      widthMeters: 11.2,
      depthMeters: 6.4,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      yawRadians: 0.04,
    ),
    (
      id: 'north_quay_hall',
      u: 0.391,
      v: 0.793,
      widthMeters: 18.0,
      depthMeters: 10.5,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.8,
      tiers: 2,
      yawRadians: 0.24,
    ),
    (
      id: 'north_quay_east_warehouse',
      u: 0.428,
      v: 0.804,
      widthMeters: 22.0,
      depthMeters: 10.5,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.8,
      tiers: 1,
      yawRadians: -0.14,
    ),
    (
      id: 'merchant_house_main_hall',
      u: 0.420,
      v: 0.695,
      widthMeters: 24.0,
      depthMeters: 16.0,
      wallHeightMeters: 9.8,
      roofHeightMeters: 4.4,
      tiers: 2,
      yawRadians: -0.35,
    ),

    // === SOUTH WILLOW-LINED DOCKLAND (`ms_01_harbor_confluence.jpg`) ===
    (
      id: 'south_dock_cottage_w',
      u: 0.376,
      v: 0.916,
      widthMeters: 9.2,
      depthMeters: 6.2,
      wallHeightMeters: 3.6,
      roofHeightMeters: 1.8,
      tiers: 1,
      yawRadians: 0.06,
    ),
    (
      id: 'south_dock_cottage_m',
      u: 0.394,
      v: 0.912,
      widthMeters: 10.5,
      depthMeters: 6.6,
      wallHeightMeters: 3.8,
      roofHeightMeters: 1.9,
      tiers: 1,
      yawRadians: -0.05,
    ),
    (
      id: 'south_dock_cottage_e',
      u: 0.406,
      v: 0.902,
      widthMeters: 8.2,
      depthMeters: 5.8,
      wallHeightMeters: 3.5,
      roofHeightMeters: 1.7,
      tiers: 1,
      yawRadians: 0.08,
    ),
    (
      id: 'south_dock_long_warehouse',
      u: 0.436,
      v: 0.924,
      widthMeters: 23.0,
      depthMeters: 8.2,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      yawRadians: 0.68,
    ),
    (
      id: 'south_dock_large_hall',
      u: 0.488,
      v: 0.904,
      widthMeters: 21.0,
      depthMeters: 13.0,
      wallHeightMeters: 6.2,
      roofHeightMeters: 3.0,
      tiers: 1,
      yawRadians: 0.45,
    ),

    // === WEST APPROACH / GATE OF TSUMA (`ms_02` & `ms_03`) ===
    (
      id: 'gate_of_tsuma_gatehouse',
      u: 0.168,
      v: 0.556,
      widthMeters: 16.0,
      depthMeters: 9.2,
      wallHeightMeters: 6.8,
      roofHeightMeters: 3.2,
      tiers: 2,
      yawRadians: -0.58,
    ),
    (
      id: 'west_approach_row_n',
      u: 0.194,
      v: 0.532,
      widthMeters: 22.0,
      depthMeters: 7.5,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      yawRadians: -0.06,
    ),
    (
      id: 'west_approach_row_s',
      u: 0.198,
      v: 0.584,
      widthMeters: 18.0,
      depthMeters: 7.2,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.1,
      tiers: 1,
      yawRadians: -0.52,
    ),
    (
      id: 'west_mansion_riverfront',
      u: 0.175,
      v: 0.692,
      widthMeters: 24.0,
      depthMeters: 13.0,
      wallHeightMeters: 6.8,
      roofHeightMeters: 3.2,
      tiers: 2,
      yawRadians: 0.58,
    ),
    (
      id: 'west_pagoda_riverfront',
      u: 0.222,
      v: 0.720,
      widthMeters: 12.0,
      depthMeters: 12.0,
      wallHeightMeters: 11.0,
      roofHeightMeters: 3.8,
      tiers: 3,
      yawRadians: 0.08,
    ),
  ];

  /// Scale-reference river & harbor boats directly from `ms_01` & `ms_07`.
  static const List<TsumaGreyboxBoat> boats = [
    // Jason's exact reference boat in West River north of Pagoda Peninsula!
    (
      id: 'boat_west_river_skiff',
      u: 0.276,
      v: 0.798,
      lengthMeters: 8.0,
      beamMeters: 2.0,
      yawRadians: 0.08,
      hasCabin: false,
      sailHeightMeters: 3.8,
    ),
    // Moored sailing skiff beside Pagoda Peninsula south T-pier
    (
      id: 'boat_peninsula_south_skiff',
      u: 0.312,
      v: 0.868,
      lengthMeters: 10.5,
      beamMeters: 2.6,
      yawRadians: -0.18,
      hasCabin: false,
      sailHeightMeters: 6.2,
    ),
    // Single-sail merchant boat in Central Harbor Basin
    (
      id: 'boat_central_merchant_sail',
      u: 0.402,
      v: 0.842,
      lengthMeters: 13.5,
      beamMeters: 3.4,
      yawRadians: 0.24,
      hasCabin: false,
      sailHeightMeters: 10.5,
    ),
    // Covered luxury river barge near South Willow Dockland
    (
      id: 'boat_south_covered_barge',
      u: 0.356,
      v: 0.880,
      lengthMeters: 26.0,
      beamMeters: 5.0,
      yawRadians: -0.20,
      hasCabin: true,
      sailHeightMeters: 0.0,
    ),
    // Small skiff near east dogleg pier
    (
      id: 'boat_east_pier_skiff',
      u: 0.448,
      v: 0.834,
      lengthMeters: 7.0,
      beamMeters: 1.9,
      yawRadians: -0.35,
      hasCabin: false,
      sailHeightMeters: 2.8,
    ),
    // SW harbor exit sailing boat
    (
      id: 'boat_sw_estuary_sail',
      u: 0.262,
      v: 0.912,
      lengthMeters: 16.0,
      beamMeters: 3.8,
      yawRadians: -0.15,
      hasCabin: false,
      sailHeightMeters: 11.2,
    ),
    // East Inner Basin merchant boat (`ms_07_east_harbor.jpg`)
    (
      id: 'boat_east_inner_basin',
      u: 0.545,
      v: 0.768,
      lengthMeters: 11.0,
      beamMeters: 2.8,
      yawRadians: -0.52,
      hasCabin: false,
      sailHeightMeters: 7.5,
    ),
  ];

  /// Scale-reference piers (`3.2 m` wide) and landmark bridges traced off
  /// `ms_01`, `ms_02`, `ms_03`, `ms_05`, and `ms_07`.
  static const List<TsumaGreyboxSpan> spans = [
    // Pagoda Peninsula South T-Pier (`3.2 m` wide)
    (
      id: 'pier_peninsula_stem',
      u0: 0.296,
      v0: 0.862,
      u1: 0.303,
      v1: 0.873,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_peninsula_crossbar',
      u0: 0.305,
      v0: 0.877,
      u1: 0.336,
      v1: 0.864,
      widthMeters: 3.2,
      deckY: 0.78,
      covered: false,
      hasWaterwheel: false,
    ),
    // North Quay Waterfront Torii Pier
    (
      id: 'pier_north_torii',
      u0: 0.371,
      v0: 0.808,
      u1: 0.386,
      v1: 0.818,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      hasWaterwheel: false,
    ),
    // North Quay East Dogleg Pier
    (
      id: 'pier_east_dogleg_a',
      u0: 0.421,
      v0: 0.831,
      u1: 0.448,
      v1: 0.826,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_dogleg_b',
      u0: 0.423,
      v0: 0.836,
      u1: 0.428,
      v1: 0.849,
      widthMeters: 3.2,
      deckY: 0.78,
      covered: false,
      hasWaterwheel: false,
    ),
    // South Willow Dockland Pier
    (
      id: 'pier_south_dockland',
      u0: 0.414,
      v0: 0.889,
      u1: 0.440,
      v1: 0.876,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      hasWaterwheel: false,
    ),
    // Covered Waterwheel Bridge across East Harbor choke (`ms_01`)
    (
      id: 'bridge_waterwheel',
      u0: 0.464,
      v0: 0.800,
      u1: 0.484,
      v1: 0.840,
      widthMeters: 7.2,
      deckY: 3.8,
      covered: true,
      hasWaterwheel: true,
    ),
    // Gate of Tsuma Main Bridge across West River (`ms_02`)
    (
      id: 'bridge_gate_of_tsuma',
      u0: 0.120,
      v0: 0.572,
      u1: 0.156,
      v1: 0.568,
      widthMeters: 6.2,
      deckY: 2.6,
      covered: false,
      hasWaterwheel: false,
    ),
    // Twin Bridges on SW West River (`ms_03`)
    (
      id: 'bridge_twin_upper',
      u0: 0.128,
      v0: 0.734,
      u1: 0.158,
      v1: 0.716,
      widthMeters: 5.5,
      deckY: 2.8,
      covered: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_twin_lower',
      u0: 0.154,
      v0: 0.764,
      u1: 0.182,
      v1: 0.740,
      widthMeters: 5.5,
      deckY: 2.8,
      covered: true,
      hasWaterwheel: false,
    ),
    // Little Khanbulak Bridge across Central Canal (`ms_05`)
    (
      id: 'bridge_little_khanbulak',
      u0: 0.315,
      v0: 0.732,
      u1: 0.344,
      v1: 0.752,
      widthMeters: 5.4,
      deckY: 2.6,
      covered: false,
      hasWaterwheel: false,
    ),
    // East Inner Basin Arched Stone Bridge (`ms_07`)
    (
      id: 'bridge_east_basin_mid',
      u0: 0.582,
      v0: 0.712,
      u1: 0.604,
      v1: 0.742,
      widthMeters: 5.2,
      deckY: 3.0,
      covered: false,
      hasWaterwheel: false,
    ),
  ];

  /// `1.75 m` standing human scale figures placed on quays, plazas, and piers.
  static const List<(double, double)> humanSpotsUV = [
    // Pagoda Peninsula quay & courtyard
    (0.308, 0.826),
    (0.344, 0.834),
    (0.282, 0.858),
    // North Harbor Quay & Merchant House landing
    (0.346, 0.793),
    (0.352, 0.794),
    (0.412, 0.818),
    (0.436, 0.818),
    // South Willow Dockland quay
    (0.384, 0.904),
    (0.398, 0.900),
    (0.422, 0.896),
  ];

  static PhysicallyBasedMaterial _matteClay(
    double r,
    double g,
    double b, {
    double roughness = 0.86,
  }) => PhysicallyBasedMaterial()
    ..baseColorFactor = Vector4(r, g, b, 1)
    ..roughnessFactor = roughness
    ..metallicFactor = 0.0;

  static void _addOrientedBox(
    GeometryBuilder builder, {
    required double cx,
    required double baseY,
    required double cz,
    required double width,
    required double height,
    required double depth,
    required double yaw,
  }) {
    final hw = width * 0.5;
    final hd = depth * 0.5;
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);

    Vector3 xform(double lx, double ly, double lz) => Vector3(
      cx + lx * cosY + lz * sinY,
      baseY + ly,
      cz - lx * sinY + lz * cosY,
    );

    final b0 = xform(-hw, 0, -hd);
    final b1 = xform(hw, 0, -hd);
    final b2 = xform(hw, 0, hd);
    final b3 = xform(-hw, 0, hd);
    final t0 = xform(-hw, height, -hd);
    final t1 = xform(hw, height, -hd);
    final t2 = xform(hw, height, hd);
    final t3 = xform(-hw, height, hd);

    void addQuad(Vector3 a, Vector3 b, Vector3 c, Vector3 d) {
      final n = (b - a).cross(d - a).normalized();
      builder
        ..normal(n)
        ..color(Vector4(1, 1, 1, 1))
        ..texCoord(Vector2.zero());
      final i0 = builder.addVertex(a);
      builder
        ..normal(n)
        ..color(Vector4(1, 1, 1, 1))
        ..texCoord(Vector2.zero());
      final i1 = builder.addVertex(b);
      builder
        ..normal(n)
        ..color(Vector4(1, 1, 1, 1))
        ..texCoord(Vector2.zero());
      final i2 = builder.addVertex(c);
      builder
        ..normal(n)
        ..color(Vector4(1, 1, 1, 1))
        ..texCoord(Vector2.zero());
      final i3 = builder.addVertex(d);
      builder
        ..addTriangle(i0, i1, i2)
        ..addTriangle(i0, i2, i3);
    }

    // Left-handed outward winding matching `EdoKitBuilder.addBox`
    addQuad(t0, t3, t2, t1); // +Y top
    addQuad(b3, b0, b1, b2); // -Y bottom
    addQuad(b0, t0, t1, b1); // -Z side
    addQuad(b2, t2, t3, b3); // +Z side
    addQuad(b3, t3, t0, b0); // -X side
    addQuad(b1, t1, t2, b2); // +X side
  }

  /// Builds the full greybox calibration node hierarchy mounted under
  /// `_worldRoot` when `kShukubaTsumaGreybox` is enabled.
  static Node buildGreyboxRootNode(
    double Function(double x, double z) sampleGroundY,
  ) {
    final root = Node(name: 'tsuma_scale_greybox_root');

    final foundationMat = _matteClay(0.68, 0.66, 0.62, roughness: 0.90);
    final wallMat = _matteClay(0.86, 0.83, 0.76, roughness: 0.84);
    final roofMat = _matteClay(0.40, 0.46, 0.52, roughness: 0.78);
    final timberMat = _matteClay(0.66, 0.50, 0.34, roughness: 0.82);
    final boatHullMat = _matteClay(0.46, 0.30, 0.18, roughness: 0.76);
    final boatSailMat = _matteClay(0.95, 0.92, 0.84, roughness: 0.82);
    final humanMat = _matteClay(0.90, 0.25, 0.18, roughness: 0.65);

    final foundationBuilder = GeometryBuilder();
    final wallBuilder = GeometryBuilder();
    final roofBuilder = GeometryBuilder();
    final timberBuilder = GeometryBuilder();
    final boatHullBuilder = GeometryBuilder();
    final boatSailBuilder = GeometryBuilder();
    final humanBuilder = GeometryBuilder();

    // 1. Building foundations & tiered greybox massing blocks
    for (final b in buildings) {
      final cx = TsumaTerrain.mapUToX(b.u);
      final cz = TsumaTerrain.mapVToZ(b.v);
      final gy = sampleGroundY(cx, cz);

      // Stone foundation pad (extends 1.2 m below ground so no slope gap)
      _addOrientedBox(
        foundationBuilder,
        cx: cx,
        baseY: gy - 1.2,
        cz: cz,
        width: b.widthMeters + 1.2,
        height: 1.8,
        depth: b.depthMeters + 1.2,
        yaw: b.yawRadians,
      );

      final plinthTop = gy + 0.6;
      if (b.tiers <= 1) {
        _addOrientedBox(
          wallBuilder,
          cx: cx,
          baseY: plinthTop,
          cz: cz,
          width: b.widthMeters,
          height: b.wallHeightMeters,
          depth: b.depthMeters,
          yaw: b.yawRadians,
        );
        // Stepped greybox roof crown (2 crisp stepped eaves, zero coplanar)
        _addOrientedBox(
          roofBuilder,
          cx: cx,
          baseY: plinthTop + b.wallHeightMeters + 0.04,
          cz: cz,
          width: b.widthMeters + 1.6,
          height: b.roofHeightMeters * 0.48,
          depth: b.depthMeters + 1.6,
          yaw: b.yawRadians,
        );
        _addOrientedBox(
          roofBuilder,
          cx: cx,
          baseY: plinthTop + b.wallHeightMeters + b.roofHeightMeters * 0.54,
          cz: cz,
          width: b.widthMeters * 0.72,
          height: b.roofHeightMeters * 0.46,
          depth: b.depthMeters * 0.56,
          yaw: b.yawRadians,
        );
      } else {
        // Multi-tier pagoda / gatehouse silhouette
        var cursorY = plinthTop;
        final tierWallH = b.wallHeightMeters / b.tiers;
        final tierRoofH = b.roofHeightMeters / b.tiers;
        for (var t = 0; t < b.tiers; t++) {
          final shrink = 1.0 - t * 0.18;
          final tw = b.widthMeters * shrink;
          final td = b.depthMeters * shrink;
          _addOrientedBox(
            wallBuilder,
            cx: cx,
            baseY: cursorY,
            cz: cz,
            width: tw,
            height: tierWallH,
            depth: td,
            yaw: b.yawRadians,
          );
          cursorY += tierWallH + 0.04;
          _addOrientedBox(
            roofBuilder,
            cx: cx,
            baseY: cursorY,
            cz: cz,
            width: tw + 2.2,
            height: tierRoofH,
            depth: td + 2.2,
            yaw: b.yawRadians,
          );
          cursorY += tierRoofH + 0.04;
        }
      }
    }

    // 2. Wooden piers (`3.2 m` wide) and bridges
    for (final s in spans) {
      final x0 = TsumaTerrain.mapUToX(s.u0);
      final z0 = TsumaTerrain.mapVToZ(s.v0);
      final x1 = TsumaTerrain.mapUToX(s.u1);
      final z1 = TsumaTerrain.mapVToZ(s.v1);
      final cx = (x0 + x1) * 0.5;
      final cz = (z0 + z1) * 0.5;
      final dx = x1 - x0;
      final dz = z1 - z0;
      final len = math.sqrt(dx * dx + dz * dz);
      final yaw = math.atan2(-dz, dx);

      // Deck slab
      _addOrientedBox(
        timberBuilder,
        cx: cx,
        baseY: s.deckY,
        cz: cz,
        width: len,
        height: 0.45,
        depth: s.widthMeters,
        yaw: yaw,
      );

      // Timber support pilings down into bed
      final pileCount = math.max(2, (len / 7.0).round());
      for (var i = 0; i <= pileCount; i++) {
        final t = i / pileCount;
        final px = x0 + dx * t;
        final pz = z0 + dz * t;
        _addOrientedBox(
          timberBuilder,
          cx: px,
          baseY: -3.2,
          cz: pz,
          width: 0.65,
          height: s.deckY + 3.16,
          depth: s.widthMeters * 0.72,
          yaw: yaw,
        );
      }

      if (s.covered) {
        // Covered bridge roof canopy
        _addOrientedBox(
          roofBuilder,
          cx: cx,
          baseY: s.deckY + 3.2,
          cz: cz,
          width: len * 0.92,
          height: 1.8,
          depth: s.widthMeters + 1.4,
          yaw: yaw,
        );
        // Side wall posts
        for (final side in [-1.0, 1.0]) {
          final offX = math.sin(yaw) * (s.widthMeters * 0.44 * side);
          final offZ = math.cos(yaw) * (s.widthMeters * 0.44 * side);
          _addOrientedBox(
            wallBuilder,
            cx: cx + offX,
            baseY: s.deckY + 0.50,
            cz: cz + offZ,
            width: len * 0.86,
            height: 2.65,
            depth: 0.45,
            yaw: yaw,
          );
        }
      }

      if (s.hasWaterwheel) {
        // Iconic Waterwheel on EAST flank of Waterwheel Bridge (`8.8 m` tall)
        final offX = math.sin(yaw) * (s.widthMeters * 0.68);
        final offZ = math.cos(yaw) * (s.widthMeters * 0.68);
        _addOrientedBox(
          timberBuilder,
          cx: cx + offX,
          baseY: -0.6,
          cz: cz + offZ,
          width: 8.8,
          height: 8.8,
          depth: 1.4,
          yaw: yaw,
        );
      }
    }

    // 3. Scale-calibration boats directly in water (`8 m`, `13.5 m`, `26 m`)
    for (final boat in boats) {
      final bx = TsumaTerrain.mapUToX(boat.u);
      final bz = TsumaTerrain.mapVToZ(boat.v);
      // Lower hull
      _addOrientedBox(
        boatHullBuilder,
        cx: bx,
        baseY: 0.08,
        cz: bz,
        width: boat.lengthMeters * 0.82,
        height: 1.15,
        depth: boat.beamMeters,
        yaw: boat.yawRadians,
      );
      // Pointed bow & stern extensions
      final cosY = math.cos(boat.yawRadians);
      final sinY = math.sin(boat.yawRadians);
      for (final endSign in [-1.0, 1.0]) {
        final offset = boat.lengthMeters * 0.46 * endSign;
        _addOrientedBox(
          boatHullBuilder,
          cx: bx + offset * cosY,
          baseY: 0.24,
          cz: bz - offset * sinY,
          width: boat.lengthMeters * 0.14,
          height: 1.25,
          depth: boat.beamMeters * 0.52,
          yaw: boat.yawRadians,
        );
      }
      if (boat.hasCabin) {
        // Covered luxury barge cabin (`~55%` of hull length)
        _addOrientedBox(
          boatSailBuilder,
          cx: bx,
          baseY: 1.28,
          cz: bz,
          width: boat.lengthMeters * 0.54,
          height: 2.6,
          depth: boat.beamMeters * 0.80,
          yaw: boat.yawRadians,
        );
        _addOrientedBox(
          roofBuilder,
          cx: bx,
          baseY: 3.92,
          cz: bz,
          width: boat.lengthMeters * 0.58,
          height: 1.1,
          depth: boat.beamMeters * 0.94,
          yaw: boat.yawRadians,
        );
      }
      if (boat.sailHeightMeters > 0) {
        // Mast + billowing greybox sail silhouette
        _addOrientedBox(
          boatHullBuilder,
          cx: bx,
          baseY: 1.28,
          cz: bz,
          width: 0.28,
          height: boat.sailHeightMeters,
          depth: 0.28,
          yaw: boat.yawRadians,
        );
        _addOrientedBox(
          boatSailBuilder,
          cx: bx + 0.35 * cosY,
          baseY: 2.2,
          cz: bz - 0.35 * sinY,
          width: boat.lengthMeters * 0.34,
          height: boat.sailHeightMeters * 0.68,
          depth: 0.36,
          yaw: boat.yawRadians + 0.25,
        );
      }
    }

    // 4. `1.75 m` standing human scale figures (high-contrast vermilion)
    for (final h in humanSpotsUV) {
      final hx = TsumaTerrain.mapUToX(h.$1);
      final hz = TsumaTerrain.mapVToZ(h.$2);
      final hy = sampleGroundY(hx, hz);
      // Body (`1.38 m`) + Head (`0.33 m`, 0.04 m neck gap) = exact `1.75 m`
      EdoKitBuilder.addBox(
        humanBuilder,
        Vector3(hx - 0.24, hy + 0.02, hz - 0.16),
        Vector3(hx + 0.24, hy + 1.40, hz + 0.16),
      );
      EdoKitBuilder.addBox(
        humanBuilder,
        Vector3(hx - 0.15, hy + 1.44, hz - 0.15),
        Vector3(hx + 0.15, hy + 1.75, hz + 0.15),
      );
    }

    root
      ..add(
        Node(
          name: 'tsuma_greybox_foundations',
          mesh: Mesh(foundationBuilder.build(), foundationMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_walls',
          mesh: Mesh(wallBuilder.build(), wallMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_roofs',
          mesh: Mesh(roofBuilder.build(), roofMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_timber',
          mesh: Mesh(timberBuilder.build(), timberMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_boat_hulls',
          mesh: Mesh(boatHullBuilder.build(), boatHullMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_boat_sails',
          mesh: Mesh(boatSailBuilder.build(), boatSailMat),
        ),
      )
      ..add(
        Node(
          name: 'tsuma_greybox_humans',
          mesh: Mesh(humanBuilder.build(), humanMat),
        ),
      );

    return root;
  }
}
