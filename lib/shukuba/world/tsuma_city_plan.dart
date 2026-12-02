import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart'
    show markSubtreeShadowStatic;
import 'package:kage_no_machi/shukuba/world/tsuma_amaterasu_layout.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_wall_chain.dart';
import 'package:vector_math/vector_math.dart';

export 'package:kage_no_machi/shukuba/world/tsuma_amaterasu_layout.dart'
    show TsumaAmaterasuLayout, TsumaToriiScaleVariant;

/// Controls whether tall whitebox massing blocks are stacked atop building
/// foundations (`false` by default so the city plan shows clean foundations,
/// roads, bridges, gates, and walls ready for Phase 2 Tripo architecture).
const bool kShukubaTsumaWhiteboxMassing = bool.fromEnvironment(
  'SHUKUBA_TSUMA_WHITEBOX_MASSING',
);

/// Architectural role of a Tsuma foundation pad, determining foundation stone
/// tint and Phase 2 Tripo asset family.
enum TsumaFoundationKind {
  /// Standard residences, machiya shop rows, cottages, and dock warehouses.
  house,

  /// Major civic, mercantile, estate, or academy halls and pagodas.
  landmark,

  /// Sacred sun-temple and shrine plinths (Amaterasu & Fortunes).
  sacred,

  /// Carved stone plaza monuments, wells, lanterns, and garden pavilions.
  monument,

  /// Low plastered wall connectors linking paired houses.
  wallConnector,

  /// Elevated covered timber skybridges spanning alleys between halls.
  skybridge,

  /// Stone-rimmed garden koi pond inside noble estates.
  pond,
}

/// Architectural portal type for gates and torii across Tsuma.
enum TsumaGateKind {
  /// Major fortified city gates (Gate of Tsuma, Gate of Horizons, Gate of
  /// Duels).
  cityGate,

  /// Walled estate, academy, or market compound gates.
  estateGate,

  /// Sacred vermilion/indigo torii portals (Temple to Amaterasu colonnade,
  /// Shrine to the Fortunes, Waterfront Harbor Torii).
  torii,
}

/// Flat stone foundation footprint placed on Tsuma land directly from the
/// `0.02`-UV gridded map slices (`grid_01`..`grid_07`).
typedef TsumaFoundation = ({
  String id,
  String district,
  TsumaFoundationKind kind,
  double u,
  double v,
  double widthMeters,
  double depthMeters,
  double yawRadians,
  double wallHeightMeters,
  double roofHeightMeters,
  int tiers,
  bool circular,
});

/// Painted road or waterfront quay polyline `(u, v, halfWidthMeters)` baked
/// directly into `TsumaTerrain` vertices (`tsuma_terrain.fmat`) so roads never
/// z-fight or create coplanar overlaps at intersections.
typedef TsumaRoadSpline = ({
  String id,
  bool pavedStone,
  List<(double, double, double)> pointsUV,
});

/// Paved courtyard or market plaza ellipse baked into `TsumaTerrain`.
typedef TsumaPlaza = ({
  String id,
  double u,
  double v,
  double radiusXMeters,
  double radiusZMeters,
  double yawRadians,
});

/// Bridge or harbor pier span across Tsuma rivers and harbor basins.
typedef TsumaSpan = ({
  String id,
  double u0,
  double v0,
  double u1,
  double v1,
  double widthMeters,
  double deckY,
  bool covered,
  bool isBridge,
  bool hasWaterwheel,
});

/// City gate, compound gatehouse, or sacred torii portal.
typedef TsumaGate = ({
  String id,
  TsumaGateKind kind,
  double u,
  double v,
  double widthMeters,
  double depthMeters,
  double heightMeters,
  double yawRadians,
});

/// Walled compound perimeter or stone retaining seawall polyline.
typedef TsumaWallRun = ({
  String id,
  double heightMeters,
  double thicknessMeters,
  bool isStoneSeawall,
  List<(double, double)> pointsUV,
});

/// Scale-reference boat moored in Tsuma rivers and harbor basins.
typedef TsumaBoat = ({
  String id,
  double u,
  double v,
  double lengthMeters,
  double beamMeters,
  double yawRadians,
  bool hasCabin,
  double sailHeightMeters,
});

/// Full Phase 1.5 / Phase 2 city master plan for **Tsuma**:
/// - Painted Edo packed-earth roads, waterfront quays, and flagstone plazas
///   (sampled by [TsumaTerrain] into vertex channels for zero z-fighting),
/// - ~105 traced stone building foundations across every district,
/// - 20 bridges & harbor piers,
/// - 16 city gates, compound gates, and torii portals,
/// - Walled perimeters for Magistrate's Estate, Kakita Estate, Temple to
///   Amaterasu, House of the Red Lotus, and Kakita Dueling Academy,
/// - 7 scale-matched harbor/river boats and 3 standing hero placements.
class TsumaCityPlan {
  const new();

  /// Tripo HD 4-view Rokugan hero (`Akodo Masako`, normalized to `1.845 m`).
  static const String heroCharacterAssetPath =
      'assets/models/tsuma_hero_akodo_masako.glb';

  /// Pilot `#001` (`B-OPEN-1`) v2 4K PBR GLB for ceremonial stone-arch bridges.
  static const String bridge001AssetPath =
      'assets/models/tsuma_001_bridge_gate_of_tsuma.glb';

  /// Componentized `#002` (`B-OPEN-2`) 2K PBR GLB for canal arched timber
  /// bridges (`#002`–`#005`).
  static const String bridge002AssetPath =
      'assets/models/tsuma_002_bridge_canal_arch.glb';

  /// Componentized `#008` (`B-OPEN-3`) 2K PBR GLB for the east basin harbor
  /// timber trestle footbridge.
  static const String bridge008AssetPath =
      'assets/models/tsuma_008_bridge_harbor_footbridge.glb';

  /// Componentized `#009`/`#010` (`B-COV-1` Enclosed) 2K PBR GLB for the West
  /// River twin covered bridges.
  static const String bridge009AssetPath =
      'assets/models/tsuma_009_bridge_twin_covered.glb';

  /// Componentized `#011` (`B-COV-2` Enclosed) 2K PBR GLB for the Grand
  /// Central covered crane-gable bridge with flared granite approach stairs.
  static const String bridge011AssetPath =
      'assets/models/tsuma_011_bridge_central_covered.glb';

  /// Componentized `#012` (`B-COV-3` Enclosed) 2K PBR GLB for the East Gorge
  /// wide semicircular stone-arch covered bridge.
  static const String bridge012AssetPath =
      'assets/models/tsuma_012_bridge_east_covered_arch.glb';

  /// Componentized `#013` (`B-COV-4` Enclosed) 2K PBR GLB for the Harbor
  /// covered waterwheel mill bridge.
  static const String bridge013AssetPath =
      'assets/models/tsuma_013_bridge_waterwheel.glb';

  /// Group G03 (`D-PIER-1`) modular 8.0 m heavy timber harbor wharf span.
  static const String pierWharfSpanAssetPath =
      'assets/models/tsuma_014_pier_wharf_span.glb';

  /// Group G03 (`D-PIER-1`) square 3.6 m heavy mooring head & T/L junction hub.
  static const String pierWharfHeadAssetPath =
      'assets/models/tsuma_014_pier_wharf_head.glb';

  /// Group G03 (`D-PIER-2`) standalone 11.6 m rustic riverside skiff jetty.
  static const String pierRusticJettyAssetPath =
      'assets/models/tsuma_016_pier_rustic_jetty.glb';

  /// Group G03 (`D-QUAY-1`) modular 8.0 m dressed-granite seawall with cedar
  /// fender pilings on glTF `-Z` (waterward).
  static const String quayWallSegmentAssetPath =
      'assets/models/tsuma_022_quay_wall_segment.glb';

  /// Group G03 (`D-QUAY-1`) interlocked granite corner bastion pier (`2.6 m`
  /// square) with forged-iron mooring ring on glTF `-Z` (waterward).
  static const String quayCornerBastionAssetPath =
      'assets/models/tsuma_022_quay_corner_bastion.glb';

  /// Group G03 (`D-QUAY-1`) recessed 6-step granite *kawa-kaidan* water-steps
  /// facing glTF `-Z` (waterward).
  static const String quayWaterStepsAssetPath =
      'assets/models/tsuma_022_quay_water_steps.glb';

  /// Group G04 (`B1`) open crescent *wasen* river & harbor skiff (`8.0 m`).
  static const String boatRiverSkiffAssetPath =
      'assets/models/tsuma_025_boat_river_skiff.glb';

  /// Group G04 (`B2`) Crane indigo-slate twin-sail merchant craft (`13.5 m`).
  static const String boatMerchantSailAssetPath =
      'assets/models/tsuma_027_boat_merchant_sail.glb';

  /// Group G04 (`B3`) 26 m Noble Crane covered pleasure barge (*yakatabune*).
  static const String boatCoveredBargeAssetPath =
      'assets/models/tsuma_028_boat_covered_barge.glb';

  /// Group G04 (`B2-R`) SW estuary russet-terracotta broad-billow sailer.
  static const String boatEstuarySailAssetPath =
      'assets/models/tsuma_030_boat_estuary_sail.glb';

  /// Group G04 (`B2-L`) East Inner Basin reefed cream-hemp cargo lighter.
  static const String boatHarborLighterAssetPath =
      'assets/models/tsuma_031_boat_harbor_lighter.glb';

  /// Group G05 (`G1-A`) Crane indigo-slate sacred myojin-torii.
  static const String toriiAmaterasuAssetPath =
      'assets/models/tsuma_032_torii_amaterasu.glb';

  /// Group G05 (`G1-B`) Weathered cinnabar-vermilion torii.
  static const String toriiVermilionAssetPath =
      'assets/models/tsuma_038_torii_vermilion.glb';

  /// Group G05 (`G6`) Slender charred-cedar kabukimon lane gate.
  static const String gateKabukimonLaneAssetPath =
      'assets/models/tsuma_039_gate_kabukimon_lane.glb';

  /// Group G05 (`G4-A`) Noble Crane estate nagayamon long-gatehouse.
  static const String gateEstateNagayamonAssetPath =
      'assets/models/tsuma_040_gate_estate_nagayamon.glb';

  /// Group G05 (`G4-B`) House of the Red Lotus plum-slate & crimson gatehouse.
  static const String gateRedLotusAssetPath =
      'assets/models/tsuma_042_gate_red_lotus.glb';

  /// Group G05 (`G5`) Walled-compound yakuimon courtyard gateway.
  static const String gateCompoundYakuimonAssetPath =
      'assets/models/tsuma_043_gate_compound_yakuimon.glb';

  /// Group G05 (`G2`) Flagship wide flanking-wing Gate of Tsuma.
  static const String gateOfTsumaAssetPath =
      'assets/models/tsuma_046_gate_of_tsuma.glb';

  /// Group G05 (`G3`) Two-story stone-bastion yaguramon gorge watch-gate.
  static const String gateGorgeWatchAssetPath =
      'assets/models/tsuma_047_gate_gorge_watch.glb';

  /// Group G08 (`A-04`) SW base stone retaining staircase ascending the Temple
  /// to Amaterasu bastion terrace.
  static const String stairAmaterasuBaseAssetPath =
      'assets/models/tsuma_a04_base_stone_stair.glb';

  /// Group G07 (`RW-01`) modular 8.0 m organized flat-stone (*kirikomi-hagi*)
  /// battered retaining wall base (`6.58 m` total depth, `4.40 m` top coping,
  /// `4.6 m` above-grade + `1.8 m` skirt).
  static const String ishigakiStraightAAssetPath =
      'assets/models/tsuma_ishigaki_straight_a.glb';

  /// Group G07 (`RW-02`) modular 8.0 m *kirikomi-hagi* retaining wall variant
  /// with recessed Course-3 bronze-lined drainage weep hole.
  static const String ishigakiStraightBAssetPath =
      'assets/models/tsuma_ishigaki_straight_b.glb';

  /// Group G07 (`RW-03`) modular 6.58 m x 6.58 m 90-degree outer corner bastion
  /// with interlocking *sangi-zumi* quoins on `-Z` and `+X` battered faces.
  static const String ishigakiCornerOuterAssetPath =
      'assets/models/tsuma_ishigaki_corner_outer.glb';

  /// Group G07 (`RW-01-S`) modular 8.0 m Crane textured *shikkui* lime-plaster
  /// battered retaining wall base (`6.58 m` depth, `4.40 m` coping, `4.6 m`
  /// above-grade + `1.8 m` skirt, 2K hand-troweled plaster & granite plinth).
  static const String shikkuiStraightAAssetPath =
      'assets/models/tsuma_shikkui_straight_a.glb';

  /// Group G07 (`RW-02-S`) modular 8.0 m Crane *shikkui* retaining wall variant
  /// with carved pale-stone framed Course-3 drainage weep hole.
  static const String shikkuiStraightBAssetPath =
      'assets/models/tsuma_shikkui_straight_b.glb';

  /// Group G07 (`RW-03-S`) modular 6.58 m x 6.58 m 90-degree outer *shikkui*
  /// plaster corner bastion with beveled arris and limestone coping.
  static const String shikkuiCornerOuterAssetPath =
      'assets/models/tsuma_shikkui_corner_outer.glb';

  /// Procedural boat IDs replaced by sculpted Group G04 river & harbor craft.
  static const Set<String> replacedBoatIds = {
    'boat_west_river_skiff',
    'boat_peninsula_south_skiff',
    'boat_central_merchant_sail',
    'boat_south_covered_barge',
    'boat_east_pier_skiff',
    'boat_sw_estuary_sail',
    'boat_east_inner_basin',
  };

  /// Procedural gate & torii IDs replaced by sculpted Group G05 gateways.
  static const Set<String> replacedGateIds = {
    'gate_of_tsuma_portal',
    'gate_west_inner_lane',
    'gate_of_horizons_portal',
    'gate_of_duels_portal',
    'gate_magistrate_main',
    'gate_kakita_se',
    'gate_red_lotus_south',
    'gate_academy_west',
    'gate_academy_south',
    'gate_se_docks_arch',
    'torii_amaterasu_1',
    'torii_amaterasu_2',
    'torii_amaterasu_3',
    'torii_amaterasu_4',
    'torii_amaterasu_5',
    'torii_amaterasu_6',
    'torii_amaterasu_7',
    'torii_amaterasu_east',
    'torii_shrine_fortunes',
    'torii_north_harbor',
  };

  /// Procedural span IDs replaced by sculpted Tripo `.glb` models (all 13/13
  /// Tsuma map bridges across G01 & G02 plus all 8/8 wooden piers in G03).
  static const Set<String> replacedSpanIds = {
    'bridge_gate_of_tsuma',
    'bridge_twin_upper',
    'bridge_twin_lower',
    'bridge_shrine_upper',
    'bridge_shrine_lower',
    'bridge_central_arched',
    'bridge_central_covered',
    'bridge_little_khanbulak',
    'bridge_gate_of_horizons',
    'bridge_gate_of_duels',
    'bridge_east_covered_arch',
    'bridge_east_basin_mid',
    'bridge_waterwheel',
    'pier_peninsula_stem',
    'pier_peninsula_crossbar',
    'pier_north_torii',
    'pier_east_dogleg_a',
    'pier_east_dogleg_b',
    'pier_south_dockland',
    'pier_east_inner_north',
    'pier_sw_outer_dock',
  };

  /// Procedural wall-run IDs replaced by sculpted Group G03 stone quay kits.
  static const Set<String> replacedSeawallRunIds = {
    'seawall_pagoda_peninsula',
    'seawall_north_harbor_quay',
    'seawall_east_inner_wharf',
  };

  /// Procedural compound wall-run IDs replaced by sculpted Group G07 kits.
  /// (Amaterasu temple walls are retired here for 100% Tripo replacement.)
  static const Set<String> replacedCompoundWallRunIds = {
    'wall_magistrate_west_garden',
    'wall_kakita_north_wall',
    'wall_kakita_east_wall',
    'wall_academy_west_south',
    'wall_academy_north_east',
  };

  /// All procedural wall-run IDs suppressed from generic box fallback
  /// (replaced by sculpted kits or dedicated Tripo-ready foundations).
  static const Set<String> replacedWallRunIds = {
    ...replacedSeawallRunIds,
    ...replacedCompoundWallRunIds,
    'wall_amaterasu_south_bastion',
    'wall_amaterasu_west_bastion',
  };

  /// Returns world-space `.glb` placements for sculpted Tsuma structures that
  /// replace their procedural blueprint placeholders.
  static List<
    ({
      String name,
      String assetPath,
      double x,
      double y,
      double z,
      double yaw,
      double scaleX,
      double scaleY,
      double scaleZ,
    })
  >
  buildCustomModelPlacements(
    double Function(double x, double z) sampleGroundY,
  ) {
    final placements =
        <
          ({
            String name,
            String assetPath,
            double x,
            double y,
            double z,
            double yaw,
            double scaleX,
            double scaleY,
            double scaleZ,
          })
        >[];
    for (final s in spans) {
      if (!replacedSpanIds.contains(s.id)) {
        continue;
      }
      final x0 = TsumaTerrain.mapUToX(s.u0);
      final z0 = TsumaTerrain.mapVToZ(s.v0);
      final x1 = TsumaTerrain.mapUToX(s.u1);
      final z1 = TsumaTerrain.mapVToZ(s.v1);
      final dx = x1 - x0;
      final dz = z1 - z0;
      final spanLen = math.sqrt(dx * dx + dz * dz);
      var cx = (x0 + x1) * 0.5;
      var cz = (z0 + z1) * 0.5;
      final yaw = -math.atan2(dz, dx);
      final bankY = math.max(sampleGroundY(x0, z0), sampleGroundY(x1, z1));

      final String assetPath;
      final double endSeat;
      final double scaleX;
      final double scaleY;
      final double scaleZ;

      switch (s.id) {
        case 'bridge_gate_of_tsuma':
          assetPath = bridge001AssetPath;
          endSeat = 3.90;
          scaleX = 1;
          scaleY = 1;
          scaleZ = 1;
        case 'bridge_gate_of_horizons':
          assetPath = bridge001AssetPath;
          endSeat = 3.90;
          scaleX = (spanLen + 1.0) / 32.60;
          scaleY = 0.96;
          scaleZ = 0.92;
        case 'bridge_gate_of_duels':
          assetPath = bridge001AssetPath;
          endSeat = 3.90;
          scaleX = (spanLen + 1.0) / 32.60;
          scaleY = 0.95;
          scaleZ = 0.96;
        case 'bridge_central_arched':
          assetPath = bridge002AssetPath;
          endSeat = 3.12;
          scaleX = (spanLen - 2.6) / 24.40;
          scaleY = 1;
          scaleZ = (s.widthMeters + 0.6) / 5.80;
          cx -= (dx / spanLen) * 1.2;
          cz -= (dz / spanLen) * 1.2;
        case 'bridge_shrine_upper':
        case 'bridge_shrine_lower':
        case 'bridge_little_khanbulak':
          assetPath = bridge002AssetPath;
          endSeat = 3.12;
          scaleX = (spanLen - 0.4) / 24.40;
          scaleY = 1;
          scaleZ = (s.widthMeters + 0.6) / 5.80;
        case 'bridge_east_basin_mid':
          assetPath = bridge008AssetPath;
          endSeat = 3.30;
          scaleX = (spanLen + 1.4) / 26.80;
          scaleY = 1;
          scaleZ = (s.widthMeters + 0.6) / 5.80;
        case 'bridge_twin_upper':
        case 'bridge_twin_lower':
          assetPath = bridge009AssetPath;
          endSeat = 4.15;
          scaleX = (spanLen + 1.0) / 25.80;
          scaleY = 1;
          scaleZ = (s.widthMeters + 1.0) / 6.50;
        case 'bridge_central_covered':
          assetPath = bridge011AssetPath;
          endSeat = 3.22;
          scaleX = (spanLen - 0.2) / 25.80;
          scaleY = 1;
          scaleZ = (s.widthMeters + 1.0) / 6.50;
        case 'bridge_east_covered_arch':
          assetPath = bridge012AssetPath;
          endSeat = 5.95;
          scaleX = (spanLen + 1.2) / 27.00;
          scaleY = 1;
          scaleZ = (s.widthMeters + 0.8) / 7.00;
        case 'bridge_waterwheel':
          assetPath = bridge013AssetPath;
          endSeat = 5.15;
          scaleX = (spanLen - 3.2) / 30.50;
          scaleY = 1;
          scaleZ = (s.widthMeters + 0.8) / 7.80;
          cx -= (dx / spanLen) * 5.6;
          cz -= (dz / spanLen) * 5.6;
        default:
          continue;
      }

      placements.add((
        name: 'tsuma_${s.id}',
        assetPath: assetPath,
        x: cx,
        y: bankY - endSeat * scaleY,
        z: cz,
        yaw: yaw,
        scaleX: scaleX,
        scaleY: scaleY,
        scaleZ: scaleZ,
      ));
    }

    // -------------------------------------------------------------------------
    // GROUP G03: COURSED EDO STONE QUAY RETAINING SEAWALLS (#022-#024)
    // Processed before piers so stair-connected piers align flush to granite
    // water-step treads with zero gaps or coplanar overlaps.
    // -------------------------------------------------------------------------
    const quayWallCopingZ = 3.200;
    const quayBastionCopingZ = 3.450;
    const quayStepsCopingZ = 3.1285;
    const bastionTrimHalf = 1.25;

    final quayCopingByWallId = <String, double>{};
    final stairBayByKey =
        <
          String,
          ({
            double x,
            double z,
            double segYaw,
            double wx,
            double wz,
            double ax,
            double az,
          })
        >{};

    for (final w in walls) {
      if (!replacedSeawallRunIds.contains(w.id)) {
        continue;
      }
      final pts = [
        for (final p in w.pointsUV)
          Vector2(TsumaTerrain.mapUToX(p.$1), TsumaTerrain.mapVToZ(p.$2)),
      ];
      if (pts.length < 2) {
        continue;
      }
      final segYaws = <double>[];
      var maxLandY = 0.0;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final dx = b.x - a.x;
        final dz = b.y - a.y;
        final len = math.sqrt(dx * dx + dz * dz);
        segYaws.add(-math.atan2(dz, dx));
        // Sample 2.2 m landward (+Z local = (-dz/len, dx/len)) and take the
        // run maximum so coping clears sloping quay plazas with 0 z-fighting.
        final lx = -dz / len;
        final lz = dx / len;
        for (final t in const [0.05, 0.25, 0.5, 0.75, 0.95]) {
          final sx = a.x + dx * t + lx * 2.2;
          final sz = a.y + dz * t + lz * 2.2;
          maxLandY = math.max(maxLandY, sampleGroundY(sx, sz));
        }
      }
      final quayCopingY = math.max(1.26, maxLandY + 0.36);
      quayCopingByWallId[w.id] = quayCopingY;

      // Corner & endpoint granite bastions (proud +14 cm capstone, flip +pi
      // so forged-iron mooring rings face South/waterward into harbor).
      for (var i = 0; i < pts.length; i++) {
        final double bastionYaw;
        if (i == 0) {
          bastionYaw = segYaws.first;
        } else if (i == pts.length - 1) {
          bastionYaw = segYaws.last;
        } else {
          bastionYaw = (segYaws[i - 1] + segYaws[i]) * 0.5;
        }
        placements.add((
          name: 'tsuma_${w.id}_bastion_$i',
          assetPath: quayCornerBastionAssetPath,
          x: pts[i].x,
          y: quayCopingY + 0.14 - quayBastionCopingZ,
          z: pts[i].y,
          yaw: bastionYaw + math.pi,
          scaleX: 1,
          scaleY: 1,
          scaleZ: 1,
        ));
      }

      // Trimmed stone quay wall segments & focal recessed kawa-kaidan steps
      // (flip +pi so cedar fender pilings & water-steps face harbor water).
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final dx = b.x - a.x;
        final dz = b.y - a.y;
        final len = math.sqrt(dx * dx + dz * dz);
        const trim = bastionTrimHalf * 2;
        if (len <= trim + 1.0) {
          continue;
        }
        final usableLen = len - trim;
        final bayCount = math.max(1, (usableLen / 8.0).round());
        final subLen = usableLen / bayCount;
        final segYaw = segYaws[i];
        final yaw = segYaw + math.pi;
        final ax = dx / len;
        final az = dz / len;
        final wx = dz / len;
        final wz = -dx / len;

        for (var bay = 0; bay < bayCount; bay++) {
          final isSteps =
              (w.id == 'seawall_pagoda_peninsula' &&
                  i == 1 &&
                  (bay == 0 || bay == 2)) ||
              (w.id == 'seawall_north_harbor_quay' &&
                  ((i == 1 && (bay == 0 || bay == 3)) ||
                      (i == 2 && bay == 1))) ||
              (w.id == 'seawall_east_inner_wharf' &&
                  ((i == 0 && bay == 1) || (i == 1 && bay == 1)));
          final tm = (bastionTrimHalf + (bay + 0.5) * subLen) / len;
          final cx = a.x + dx * tm;
          final cz = a.y + dz * tm;
          if (isSteps) {
            stairBayByKey['${w.id}_s${i}_b$bay'] = (
              x: cx,
              z: cz,
              segYaw: segYaw,
              wx: wx,
              wz: wz,
              ax: ax,
              az: az,
            );
          }
          placements.add((
            name: 'tsuma_${w.id}_s${i}_b$bay',
            assetPath: isSteps
                ? quayWaterStepsAssetPath
                : quayWallSegmentAssetPath,
            x: cx,
            y: quayCopingY - (isSteps ? quayStepsCopingZ : quayWallCopingZ),
            z: cz,
            yaw: yaw,
            scaleX: math.max(0.1, (subLen - 0.02) / 8),
            scaleY: 1,
            scaleZ: 1,
          ));
        }
      }
    }

    // -------------------------------------------------------------------------
    // GROUP G03: WOODEN HARBOR PIERS (#014-#021)
    // -------------------------------------------------------------------------
    const wharfSpanDeckZ = 3.800;
    const wharfHeadDeckZ = 3.7685;
    const rusticJettyDeckZ = 2.9856;
    const defaultWharfDeckY = 0.88;
    const hubProudOffset = 0.03; // +3 cm proud at junctions/tips (0 z-fighting)
    const hubHalf = 1.82;

    void addWharfRun({
      required String id,
      required double x0,
      required double z0,
      required double x1,
      required double z1,
      required int bayCount,
      double deckY = defaultWharfDeckY,
      double widthMeters = 3.2,
    }) {
      final dx = x1 - x0;
      final dz = z1 - z0;
      final len = math.sqrt(dx * dx + dz * dz);
      if (len < 1.0) {
        return;
      }
      final yaw = -math.atan2(dz, dx);
      final subLen = len / bayCount;
      for (var i = 0; i < bayCount; i++) {
        final tm = (i + 0.5) / bayCount;
        placements.add((
          name: 'tsuma_${id}_bay_$i',
          assetPath: pierWharfSpanAssetPath,
          x: x0 + dx * tm,
          y: deckY - wharfSpanDeckZ,
          z: z0 + dz * tm,
          yaw: yaw,
          scaleX: math.max(0.1, (subLen - 0.02) / 8),
          scaleY: 1,
          scaleZ: widthMeters / 3.2,
        ));
      }
    }

    void addWharfHead({
      required String name,
      required double x,
      required double z,
      required double yaw,
      double deckY = defaultWharfDeckY,
    }) {
      placements.add((
        name: name,
        assetPath: pierWharfHeadAssetPath,
        x: x,
        y: deckY + hubProudOffset - wharfHeadDeckZ,
        z: z,
        yaw: yaw,
        scaleX: 1,
        scaleY: 1,
        scaleZ: 1,
      ));
    }

    // Ray-line intersection distance along `(wx, wz)` from `(ox, oz)` to line
    // `(p0x, p0z) -> (p1x, p1z)`, used to land stair gangways cleanly against
    // parallel offshore wharves without overshooting.
    double rayToLineDist({
      required double ox,
      required double oz,
      required double wx,
      required double wz,
      required double p0x,
      required double p0z,
      required double p1x,
      required double p1z,
    }) {
      final lx = p1x - p0x;
      final lz = p1z - p0z;
      final det = wx * (-lz) - wz * (-lx);
      return ((p0x - ox) * (-lz) - (p0z - oz) * (-lx)) / det;
    }

    final spanById = {for (final s in spans) s.id: s};

    // #014 + #015: Pagoda Peninsula T-Pier (flush to s1_b0 Step 2 = -0.51 m)
    final deckY14 = quayCopingByWallId['seawall_pagoda_peninsula']! - 0.51;
    final bay14 = stairBayByKey['seawall_pagoda_peninsula_s1_b0']!;
    final s15 = spanById['pier_peninsula_crossbar']!;
    final x14a = bay14.x - bay14.wx * 0.25;
    final z14a = bay14.z - bay14.wz * 0.25;
    final x15a = TsumaTerrain.mapUToX(s15.u0);
    final z15a = TsumaTerrain.mapVToZ(s15.v0);
    final x15b = TsumaTerrain.mapUToX(s15.u1);
    final z15b = TsumaTerrain.mapVToZ(s15.v1);
    final dx15 = x15b - x15a;
    final dz15 = z15b - z15a;
    final len15 = math.sqrt(dx15 * dx15 + dz15 * dz15);
    final yaw15 = -math.atan2(dz15, dx15);
    final hub14X = x15a - 0.4;
    final hub14Z = z15a + 0.6;
    addWharfHead(
      name: 'tsuma_pier_peninsula_hub',
      x: hub14X,
      z: hub14Z,
      yaw: yaw15,
      deckY: deckY14,
    );
    final dx14 = hub14X - x14a;
    final dz14 = hub14Z - z14a;
    final len14 = math.sqrt(dx14 * dx14 + dz14 * dz14);
    addWharfRun(
      id: 'pier_peninsula_stem',
      x0: x14a,
      z0: z14a,
      x1: hub14X - (dx14 / len14) * hubHalf,
      z1: hub14Z - (dz14 / len14) * hubHalf,
      bayCount: 1,
      deckY: deckY14,
    );
    addWharfRun(
      id: 'pier_peninsula_crossbar',
      x0: hub14X + (dx15 / len15) * hubHalf,
      z0: hub14Z + (dz15 / len15) * hubHalf,
      x1: x15b - (dx15 / len15) * hubHalf,
      z1: z15b - (dz15 / len15) * hubHalf,
      bayCount: 3,
      deckY: deckY14,
    );
    addWharfHead(
      name: 'tsuma_pier_peninsula_tip',
      x: x15b,
      z: z15b,
      yaw: yaw15,
      deckY: deckY14,
    );

    // #017 + #018: East Harbor Dogleg Pier (flush to s2_b1 Step 2 = -0.47 m)
    final deckY17 = quayCopingByWallId['seawall_north_harbor_quay']! - 0.47;
    final bay17 = stairBayByKey['seawall_north_harbor_quay_s2_b1']!;
    final s17 = spanById['pier_east_dogleg_a']!;
    final s18 = spanById['pier_east_dogleg_b']!;
    final x17a = TsumaTerrain.mapUToX(s17.u0);
    final z17a = TsumaTerrain.mapVToZ(s17.v0);
    final x17b = TsumaTerrain.mapUToX(s17.u1);
    final z17b = TsumaTerrain.mapVToZ(s17.v1);
    final x18b = TsumaTerrain.mapUToX(s18.u1);
    final z18b = TsumaTerrain.mapVToZ(s18.v1);
    final dx17 = x17b - x17a;
    final dz17 = z17b - z17a;
    final len17 = math.sqrt(dx17 * dx17 + dz17 * dz17);
    final yaw17 = -math.atan2(dz17, dx17);
    final hub17X = x17a + 0.7;
    final hub17Z = z17a - 1.2;
    addWharfHead(
      name: 'tsuma_pier_east_dogleg_hub',
      x: hub17X,
      z: hub17Z,
      yaw: yaw17,
      deckY: deckY17,
    );
    addWharfRun(
      id: 'pier_east_dogleg_a',
      x0: hub17X + (dx17 / len17) * hubHalf,
      z0: hub17Z + (dz17 / len17) * hubHalf,
      x1: x17b - (dx17 / len17) * hubHalf,
      z1: z17b - (dz17 / len17) * hubHalf,
      bayCount: 3,
      deckY: deckY17,
    );
    final dist17 = rayToLineDist(
      ox: bay17.x,
      oz: bay17.z,
      wx: bay17.wx,
      wz: bay17.wz,
      p0x: hub17X,
      p0z: hub17Z,
      p1x: x17b,
      p1z: z17b,
    );
    addWharfRun(
      id: 'pier_east_dogleg_gangway',
      x0: bay17.x - bay17.wx * 0.25,
      z0: bay17.z - bay17.wz * 0.25,
      x1: bay17.x + bay17.wx * (dist17 - 1.35),
      z1: bay17.z + bay17.wz * (dist17 - 1.35),
      bayCount: 1,
      deckY: deckY17 - 0.02,
    );
    addWharfHead(
      name: 'tsuma_pier_east_dogleg_east_tip',
      x: x17b,
      z: z17b,
      yaw: yaw17,
      deckY: deckY17,
    );
    final dx18 = x18b - hub17X;
    final dz18 = z18b - hub17Z;
    final len18 = math.sqrt(dx18 * dx18 + dz18 * dz18);
    final yaw18 = -math.atan2(dz18, dx18);
    addWharfRun(
      id: 'pier_east_dogleg_b',
      x0: hub17X + (dx18 / len18) * hubHalf,
      z0: hub17Z + (dz18 / len18) * hubHalf,
      x1: x18b - (dx18 / len18) * hubHalf,
      z1: z18b - (dz18 / len18) * hubHalf,
      bayCount: 1,
      deckY: deckY17,
    );
    addWharfHead(
      name: 'tsuma_pier_east_dogleg_south_tip',
      x: x18b,
      z: z18b,
      yaw: yaw18,
      deckY: deckY17,
    );

    // #019: South Dockland Wharf Pier
    final s19 = spanById['pier_south_dockland']!;
    final x19a = TsumaTerrain.mapUToX(s19.u0);
    final z19a = TsumaTerrain.mapVToZ(s19.v0);
    final x19b = TsumaTerrain.mapUToX(s19.u1);
    final z19b = TsumaTerrain.mapVToZ(s19.v1);
    final dx19 = x19b - x19a;
    final dz19 = z19b - z19a;
    final len19 = math.sqrt(dx19 * dx19 + dz19 * dz19);
    final yaw19 = -math.atan2(dz19, dx19);
    addWharfRun(
      id: 'pier_south_dockland',
      x0: x19a,
      z0: z19a,
      x1: x19b - (dx19 / len19) * hubHalf,
      z1: z19b - (dz19 / len19) * hubHalf,
      bayCount: 2,
    );
    addWharfHead(
      name: 'tsuma_pier_south_dockland_tip',
      x: x19b,
      z: z19b,
      yaw: yaw19,
    );

    // #020: East Inner Harbor North Wharf (flush to s0_b1 Step 2 = -0.56 m)
    final deckY20 = quayCopingByWallId['seawall_east_inner_wharf']! - 0.56;
    final bay20 = stairBayByKey['seawall_east_inner_wharf_s0_b1']!;
    final s20 = spanById['pier_east_inner_north']!;
    final x20a = TsumaTerrain.mapUToX(s20.u0);
    final z20a = TsumaTerrain.mapVToZ(s20.v0);
    final x20b = TsumaTerrain.mapUToX(s20.u1);
    final z20b = TsumaTerrain.mapVToZ(s20.v1);
    final dx20 = x20b - x20a;
    final dz20 = z20b - z20a;
    final len20 = math.sqrt(dx20 * dx20 + dz20 * dz20);
    final yaw20 = -math.atan2(dz20, dx20);
    addWharfHead(
      name: 'tsuma_pier_east_inner_west_tip',
      x: x20a,
      z: z20a,
      yaw: yaw20,
      deckY: deckY20,
    );
    addWharfRun(
      id: 'pier_east_inner_north',
      x0: x20a + (dx20 / len20) * hubHalf,
      z0: z20a + (dz20 / len20) * hubHalf,
      x1: x20b - (dx20 / len20) * hubHalf,
      z1: z20b - (dz20 / len20) * hubHalf,
      bayCount: 3,
      deckY: deckY20,
    );
    final dist20 = rayToLineDist(
      ox: bay20.x,
      oz: bay20.z,
      wx: bay20.wx,
      wz: bay20.wz,
      p0x: x20a,
      p0z: z20a,
      p1x: x20b,
      p1z: z20b,
    );
    addWharfRun(
      id: 'pier_east_inner_gangway',
      x0: bay20.x - bay20.wx * 0.32,
      z0: bay20.z - bay20.wz * 0.32,
      x1: bay20.x + bay20.wx * (dist20 - 1.35) + bay20.ax * 0.18,
      z1: bay20.z + bay20.wz * (dist20 - 1.35) + bay20.az * 0.18,
      bayCount: 1,
      deckY: deckY20 - 0.02,
    );
    addWharfHead(
      name: 'tsuma_pier_east_inner_east_tip',
      x: x20b,
      z: z20b,
      yaw: yaw20,
      deckY: deckY20,
    );

    // #016: North Harbor Torii Skiff Jetty (parallel to s1_b0 under Torii gate,
    // bridged to Step 2 at -0.47 m via a cedar landing apron aligned waterward)
    final s16 = spanById['pier_north_torii']!;
    final x16a = TsumaTerrain.mapUToX(s16.u0);
    final z16a = TsumaTerrain.mapVToZ(s16.v0);
    final x16b = TsumaTerrain.mapUToX(s16.u1);
    final z16b = TsumaTerrain.mapVToZ(s16.v1);
    final len16 = math.sqrt(
      (x16b - x16a) * (x16b - x16a) + (z16b - z16a) * (z16b - z16a),
    );
    final bay16 = stairBayByKey['seawall_north_harbor_quay_s1_b0']!;
    final jettyDeckY16 =
        quayCopingByWallId['seawall_north_harbor_quay']! - 0.47;
    placements
      ..add((
        name: 'tsuma_${s16.id}',
        assetPath: pierRusticJettyAssetPath,
        x: bay16.x + bay16.wx * 2.85 + bay16.ax * 1.2,
        y: jettyDeckY16 - rusticJettyDeckZ,
        z: bay16.z + bay16.wz * 2.85 + bay16.az * 1.2,
        yaw: bay16.segYaw,
        scaleX: len16 / 11.6,
        scaleY: 1,
        scaleZ: s16.widthMeters / 3.1,
      ))
      ..add((
        name: 'tsuma_${s16.id}_stair_apron',
        assetPath: pierWharfSpanAssetPath,
        x: bay16.x + bay16.wx * 0.58,
        y: jettyDeckY16 - 0.02 - wharfSpanDeckZ,
        z: bay16.z + bay16.wz * 0.58,
        yaw: bay16.segYaw,
        scaleX: 3.6 / 8,
        scaleY: 1,
        scaleZ: 1.75 / 3.2,
      ));

    // #021: SW Outer River Skiff Jetty (grounded firmly on dry SW riverbank)
    final s21 = spanById['pier_sw_outer_dock']!;
    final x21a = TsumaTerrain.mapUToX(s21.u0);
    final z21a = TsumaTerrain.mapVToZ(s21.v0);
    final x21b = TsumaTerrain.mapUToX(s21.u1);
    final z21b = TsumaTerrain.mapVToZ(s21.v1);
    final dx21 = x21b - x21a;
    final dz21 = z21b - z21a;
    final len21 = math.sqrt(dx21 * dx21 + dz21 * dz21);
    placements.add((
      name: 'tsuma_${s21.id}',
      assetPath: pierRusticJettyAssetPath,
      x: (x21a + x21b) * 0.5,
      y: 0.62 - rusticJettyDeckZ,
      z: (z21a + z21b) * 0.5,
      yaw: -math.atan2(dz21, dx21),
      scaleX: len21 / 11.6,
      scaleY: 1,
      scaleZ: s21.widthMeters / 3.1,
    ));

    // -------------------------------------------------------------------------
    // GROUP G04: RIVER & HARBOR BOATS (#025-#031, waterline pivot at Y = 0)
    // -------------------------------------------------------------------------
    for (final boat in boats) {
      if (!replacedBoatIds.contains(boat.id)) {
        continue;
      }
      final bx = TsumaTerrain.mapUToX(boat.u);
      final bz = TsumaTerrain.mapVToZ(boat.v);
      final spec = switch (boat.id) {
        'boat_west_river_skiff' => (
          assetPath: boatRiverSkiffAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 2.0 / 2.2,
        ),
        'boat_peninsula_south_skiff' => (
          assetPath: boatMerchantSailAssetPath,
          x: -135.65,
          z: -195.95,
          yaw: -0.322,
          scaleX: 10.5 / 13.5,
          scaleY: 0.78,
          scaleZ: 2.6 / 3.5,
        ),
        'boat_central_merchant_sail' => (
          assetPath: boatMerchantSailAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 3.4 / 3.5,
        ),
        'boat_south_covered_barge' => (
          assetPath: boatCoveredBargeAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 5.4 / 6.2,
        ),
        'boat_east_pier_skiff' => (
          assetPath: boatRiverSkiffAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 7.0 / 8.0,
          scaleY: 0.92,
          scaleZ: 1.9 / 2.2,
        ),
        'boat_sw_estuary_sail' => (
          assetPath: boatEstuarySailAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 16.0 / 16.85,
          scaleY: 0.98,
          scaleZ: 3.8 / 4.3,
        ),
        'boat_east_inner_basin' => (
          assetPath: boatHarborLighterAssetPath,
          x: 32.0,
          z: -125.0,
          yaw: -0.265,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 2.8 / 3.1,
        ),
        _ => (
          assetPath: boatRiverSkiffAssetPath,
          x: bx,
          z: bz,
          yaw: boat.yawRadians,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
      };
      placements.add((
        name: 'tsuma_${boat.id}',
        assetPath: spec.assetPath,
        x: spec.x,
        y: 0,
        z: spec.z,
        yaw: spec.yaw,
        scaleX: spec.scaleX,
        scaleY: spec.scaleY,
        scaleZ: spec.scaleZ,
      ));
    }

    // -------------------------------------------------------------------------
    // GROUP G05: TORII, ESTATE GATES & CITY GATES (#032-#048, grade Y + skirts)
    // -------------------------------------------------------------------------
    for (final gate in gates) {
      if (!replacedGateIds.contains(gate.id)) {
        continue;
      }
      final gx = TsumaTerrain.mapUToX(gate.u);
      final gz = TsumaTerrain.mapVToZ(gate.v);
      final baseX = switch (gate.id) {
        'gate_west_inner_lane' => gx + 0.8,
        'torii_shrine_fortunes' => gx + 3.2,
        'gate_academy_west' => gx - 0.5,
        _ => gx,
      };
      final baseZ = switch (gate.id) {
        'gate_west_inner_lane' => gz + 1.4,
        'torii_shrine_fortunes' => gz + 2.4,
        'gate_academy_west' => gz + 2.4,
        _ => gz,
      };
      final gy = sampleGroundY(baseX, baseZ);
      final groundY = switch (gate.id) {
        'torii_amaterasu_1' ||
        'torii_amaterasu_2' ||
        'torii_amaterasu_3' ||
        'torii_amaterasu_4' ||
        'torii_amaterasu_5' ||
        'torii_amaterasu_6' ||
        'torii_amaterasu_7' => TsumaAmaterasuLayout.giantStairSurfaceY(
          TsumaAmaterasuLayout.xzToFR(baseX, baseZ).f,
        ),
        'torii_north_harbor' => math.max(
          gy,
          (quayCopingByWallId['seawall_north_harbor_quay'] ?? gy) - 0.02,
        ),
        _ => gy,
      };
      final toriiScale = TsumaAmaterasuLayout.activeToriiVariant.scale;
      final spec = switch (gate.id) {
        'torii_amaterasu_1' ||
        'torii_amaterasu_2' ||
        'torii_amaterasu_3' ||
        'torii_amaterasu_4' ||
        'torii_amaterasu_5' ||
        'torii_amaterasu_6' ||
        'torii_amaterasu_7' => (
          assetPath: toriiAmaterasuAssetPath,
          scaleX: toriiScale,
          scaleY: toriiScale,
          scaleZ: toriiScale,
        ),
        'torii_amaterasu_east' => (
          assetPath: toriiAmaterasuAssetPath,
          scaleX: 6.0 / 6.4,
          scaleY: 5.8 / 6.2,
          scaleZ: 1.0,
        ),
        'torii_shrine_fortunes' => (
          assetPath: toriiVermilionAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
        'torii_north_harbor' => (
          assetPath: toriiVermilionAssetPath,
          scaleX: 1.0,
          scaleY: 5.2 / 5.6,
          scaleZ: 1.0,
        ),
        'gate_of_tsuma_portal' => (
          assetPath: gateOfTsumaAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
        'gate_west_inner_lane' => (
          assetPath: gateKabukimonLaneAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
        'gate_of_horizons_portal' => (
          assetPath: gateGorgeWatchAssetPath,
          scaleX: 1.0,
          scaleY: 8.2 / 9.2,
          scaleZ: 5.2 / 6.0,
        ),
        'gate_of_duels_portal' => (
          assetPath: gateGorgeWatchAssetPath,
          scaleX: 1.0,
          scaleY: 8.8 / 9.2,
          scaleZ: 5.0 / 6.0,
        ),
        'gate_magistrate_main' => (
          assetPath: gateEstateNagayamonAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
        'gate_kakita_se' => (
          assetPath: gateEstateNagayamonAssetPath,
          scaleX: 13.8 / 16.5,
          scaleY: 1.0,
          scaleZ: 0.96,
        ),
        'gate_red_lotus_south' => (
          assetPath: gateRedLotusAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
        'gate_academy_west' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 4.4 / 5.4,
        ),
        'gate_academy_south' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: 9.0 / 9.5,
          scaleY: 6.4 / 6.8,
          scaleZ: 4.2 / 5.4,
        ),
        'gate_se_docks_arch' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: 8.2 / 9.5,
          scaleY: 5.8 / 6.8,
          scaleZ: 3.8 / 5.4,
        ),
        _ => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: 1.0,
          scaleY: 1.0,
          scaleZ: 1.0,
        ),
      };
      placements.add((
        name: 'tsuma_${gate.id}',
        assetPath: spec.assetPath,
        x: baseX,
        y: groundY,
        z: baseZ,
        yaw: gate.yawRadians,
        scaleX: spec.scaleX,
        scaleY: spec.scaleY,
        scaleZ: spec.scaleZ,
      ));
    }

    // -------------------------------------------------------------------------
    // GROUP G07: 100% TRIPO KIRIKOMI-HAGI RETAINING WALL BASES (AMATERASU)
    // Phase 1 retaining bases only (flat coping; Phase 2 top walls stay
    // strictly separate). Top outer coping lip sits 1.11 * depthScale outward
    // from mesh origin along local -Z (and +X on RW-03 corners).
    // -------------------------------------------------------------------------
    const yawSw = TsumaAmaterasuLayout.yawForward;
    const yawNw = TsumaAmaterasuLayout.yawForward + math.pi * 0.5;
    const yawNe = TsumaAmaterasuLayout.yawForward + math.pi;
    const yawSe = TsumaAmaterasuLayout.yawForward - math.pi * 0.5;
    const copingLipOffset = 1.11;
    const cornerHalfBase = 3.29;
    const cornerTrim = 0.012;
    const bayGap = 0.012;

    void addIshigakiCorner({
      required String id,
      required double f,
      required double r,
      required double baseY,
      required double yaw,
      required double heightScale,
      required double depthScale,
    }) {
      final xz = TsumaAmaterasuLayout.frToXZ(f, r);
      placements.add((
        name: 'tsuma_amaterasu_$id',
        assetPath: shikkuiCornerOuterAssetPath,
        x: xz.x,
        y: baseY + 0.01,
        z: xz.z,
        yaw: yaw,
        scaleX: depthScale,
        scaleY: heightScale,
        scaleZ: depthScale,
      ));
    }

    void addIshigakiRun({
      required String id,
      required double f0,
      required double r0,
      required double f1,
      required double r1,
      required double baseY,
      required double yaw,
      required double heightScale,
      required double depthScale,
      bool startWithVariantB = false,
    }) {
      final df = f1 - f0;
      final dr = r1 - r0;
      final span = math.sqrt(df * df + dr * dr);
      if (span < 0.5) {
        return;
      }
      final bayCount = math.max(1, (span / 7.2).round());
      final subLen = span / bayCount;
      final bayScaleX = math.max(0.1, (subLen - bayGap) / 8.0);
      for (var bay = 0; bay < bayCount; bay++) {
        final tm = (bay + 0.5) / bayCount;
        final xz = TsumaAmaterasuLayout.frToXZ(f0 + df * tm, r0 + dr * tm);
        final useVariantB =
            subLen >= 6.0 && (startWithVariantB ? bay.isEven : bay.isOdd);
        placements.add((
          name: 'tsuma_amaterasu_${id}_b$bay',
          assetPath: useVariantB
              ? shikkuiStraightBAssetPath
              : shikkuiStraightAAssetPath,
          x: xz.x,
          y: baseY,
          z: xz.z,
          yaw: yaw,
          scaleX: bayScaleX,
          scaleY: heightScale,
          scaleZ: depthScale,
        ));
      }
    }

    // Level 1 Lower Stonework #1
    // (heightScale = 1.0, depthScale = 1.0 -> 4.40 m coping at 8.52 m).
    const l1HeightScale = 1.0;
    const l1DepthScale = 1.0;
    const l1BaseY = 3.92;
    const l1Inward = copingLipOffset * l1DepthScale; // 1.11
    const l1CornerHalf = cornerHalfBase * l1DepthScale; // 3.29
    const l1FSw = TsumaAmaterasuLayout.l1FMin + l1Inward; // -34.79
    const l1RSe = TsumaAmaterasuLayout.l1RMax - l1Inward; // +49.39
    const l1RNw = TsumaAmaterasuLayout.l1NwRMin + l1Inward; // -43.69
    const l1FNeSe = 33.0;
    const l1FNeNw = TsumaAmaterasuLayout.l1NwFMax - l1Inward; // +23.39

    addIshigakiCorner(
      id: 'l1_corner_sw_se',
      f: l1FSw,
      r: l1RSe,
      baseY: l1BaseY,
      yaw: yawSw,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );
    addIshigakiCorner(
      id: 'l1_corner_ne_se',
      f: l1FNeSe,
      r: l1RSe,
      baseY: l1BaseY,
      yaw: yawSe,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );
    addIshigakiCorner(
      id: 'l1_corner_sw_nw',
      f: l1FSw,
      r: l1RNw,
      baseY: l1BaseY,
      yaw: yawNw,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );
    addIshigakiCorner(
      id: 'l1_corner_ne_nw',
      f: l1FNeNw,
      r: l1RNw,
      baseY: l1BaseY,
      yaw: yawNe,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );

    // Level 1 Straight Runs (clearing Giant Stair curbs at R = +-5.85 by 5 cm).
    addIshigakiRun(
      id: 'l1_sw_se',
      f0: l1FSw,
      r0: 5.90,
      f1: l1FSw,
      r1: l1RSe - l1CornerHalf - cornerTrim,
      baseY: l1BaseY,
      yaw: yawSw,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );
    addIshigakiRun(
      id: 'l1_se',
      f0: l1FSw + l1CornerHalf + cornerTrim,
      r0: l1RSe,
      f1: l1FNeSe - l1CornerHalf - cornerTrim,
      r1: l1RSe,
      baseY: l1BaseY,
      yaw: yawSe,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );
    addIshigakiRun(
      id: 'l1_sw_nw',
      f0: l1FSw,
      r0: l1RNw + l1CornerHalf + cornerTrim,
      f1: l1FSw,
      r1: -5.90,
      baseY: l1BaseY,
      yaw: yawSw,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
      startWithVariantB: true,
    );
    addIshigakiRun(
      id: 'l1_nw',
      f0: l1FSw + l1CornerHalf + cornerTrim,
      r0: l1RNw,
      f1: l1FNeNw - l1CornerHalf - cornerTrim,
      r1: l1RNw,
      baseY: l1BaseY,
      yaw: yawNw,
      heightScale: l1HeightScale,
      depthScale: l1DepthScale,
    );

    // Level 2 Upper Stonework #2
    // (heightScale = 5.60 / 4.60, depthScale = 0.50 -> 2.20 m coping at 14.22 m).
    const l2HeightScale = 5.60 / 4.60;
    const l2DepthScale = 0.50;
    const l2BaseY = 8.62;
    const l2Inward = copingLipOffset * l2DepthScale; // 0.555
    const l2CornerHalf = cornerHalfBase * l2DepthScale; // 1.645
    const l2FSw = TsumaAmaterasuLayout.l2FMin + l2Inward;
    const l2FNe = TsumaAmaterasuLayout.l2FMax - l2Inward;
    const l2RNw = TsumaAmaterasuLayout.l2RMin + l2Inward;
    const l2RSe = TsumaAmaterasuLayout.l2RMax - l2Inward;

    addIshigakiCorner(
      id: 'l2_corner_sw_se',
      f: l2FSw,
      r: l2RSe,
      baseY: l2BaseY,
      yaw: yawSw,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiCorner(
      id: 'l2_corner_sw_nw',
      f: l2FSw,
      r: l2RNw,
      baseY: l2BaseY,
      yaw: yawNw,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiCorner(
      id: 'l2_corner_ne_nw',
      f: l2FNe,
      r: l2RNw,
      baseY: l2BaseY,
      yaw: yawNe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiCorner(
      id: 'l2_corner_ne_se',
      f: l2FNe,
      r: l2RSe,
      baseY: l2BaseY,
      yaw: yawSe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );

    // Level 2 Straight Runs (framing Giant Stair R in [-5.85, +5.85] and Twin
    // Upper Staircases F in [-8.55, -3.45] and [+10.38, +17.62]).
    addIshigakiRun(
      id: 'l2_sw_se',
      f0: l2FSw,
      r0: 5.90,
      f1: l2FSw,
      r1: l2RSe - l2CornerHalf - cornerTrim,
      baseY: l2BaseY,
      yaw: yawSw,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiRun(
      id: 'l2_sw_nw',
      f0: l2FSw,
      r0: l2RNw + l2CornerHalf + cornerTrim,
      f1: l2FSw,
      r1: -5.90,
      baseY: l2BaseY,
      yaw: yawSw,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiRun(
      id: 'l2_se_south',
      f0: l2FSw + l2CornerHalf + cornerTrim,
      r0: l2RSe,
      f1: -8.60,
      r1: l2RSe,
      baseY: l2BaseY,
      yaw: yawSe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiRun(
      id: 'l2_se_mid',
      f0: -3.40,
      r0: l2RSe,
      f1: 10.33,
      r1: l2RSe,
      baseY: l2BaseY,
      yaw: yawSe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
      startWithVariantB: true,
    );
    addIshigakiRun(
      id: 'l2_se_north',
      f0: 17.67,
      r0: l2RSe,
      f1: l2FNe - l2CornerHalf - cornerTrim,
      r1: l2RSe,
      baseY: l2BaseY,
      yaw: yawSe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiRun(
      id: 'l2_nw',
      f0: l2FSw + l2CornerHalf + cornerTrim,
      r0: l2RNw,
      f1: l2FNe - l2CornerHalf - cornerTrim,
      r1: l2RNw,
      baseY: l2BaseY,
      yaw: yawNw,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );
    addIshigakiRun(
      id: 'l2_ne',
      f0: l2FNe,
      r0: l2RNw + l2CornerHalf + cornerTrim,
      f1: l2FNe,
      r1: l2RSe - l2CornerHalf - cornerTrim,
      baseY: l2BaseY,
      yaw: yawNe,
      heightScale: l2HeightScale,
      depthScale: l2DepthScale,
    );

    return placements;
  }

  /// Continuous mitered Group G07 perimeter wall runs (`#062`-`#068`).
  static List<TsumaWallRunSpec> buildCompoundWallRunSpecs() {
    final specs = <TsumaWallRunSpec>[];
    for (final w in walls) {
      if (!replacedCompoundWallRunIds.contains(w.id)) {
        continue;
      }
      final pts = [
        for (final p in w.pointsUV)
          Vector2(TsumaTerrain.mapUToX(p.$1), TsumaTerrain.mapVToZ(p.$2)),
      ];
      final spec = switch (w.id) {
        'wall_amaterasu_south_bastion' ||
        'wall_amaterasu_west_bastion' => const (
          style: TsumaWallStyle.sanctuaryTerraceAshlar,
          heightScale: 1.0,
          widthScale: 1.0,
          exteriorNormalSign: -1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_magistrate_west_garden' => const (
          style: TsumaWallStyle.estateTsujibeiWainscot,
          heightScale: 3.3 / 3.6,
          widthScale: 1.0,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_kakita_north_wall' || 'wall_kakita_east_wall' => const (
          style: TsumaWallStyle.estateTsujibeiPlaster,
          heightScale: 3.2 / 3.6,
          widthScale: 0.94,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_academy_west_south' => const (
          style: TsumaWallStyle.academyPilingBoardwalk,
          heightScale: 1.0,
          widthScale: 1.0,
          exteriorNormalSign: -1.0,
          roundedCornerIndices: <int>[1, 2, 3],
          cornerFilletRadiusMeters: 7.5,
          stairFractions: <double>[0.34, 0.70],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_academy_north_east' => const (
          style: TsumaWallStyle.academyPilingBoardwalk,
          heightScale: 1.0,
          widthScale: 1.0,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[2],
          cornerFilletRadiusMeters: 6.5,
          stairFractions: <double>[0.42],
          minTerraceHeightMeters: 4.8,
        ),
        _ => const (
          style: TsumaWallStyle.estateTsujibeiPlaster,
          heightScale: 1.0,
          widthScale: 1.0,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
      };
      specs.add(
        TsumaWallRunSpec(
          id: w.id,
          pointsXZ: pts,
          style: spec.style,
          heightScale: spec.heightScale,
          widthScale: spec.widthScale,
          exteriorNormalSign: spec.exteriorNormalSign,
          roundedCornerIndices: spec.roundedCornerIndices,
          cornerFilletRadiusMeters: spec.cornerFilletRadiusMeters,
          stairFractions: spec.stairFractions,
          minTerraceHeightMeters: spec.minTerraceHeightMeters,
        ),
      );
    }
    return specs;
  }

  /// Standing placements `(u, v, yawRadians)` for Akodo Masako across key
  /// landmarks for live tactical scale verification.
  static const List<(double, double, double)> heroCharacterSpotsUV = [
    (0.324, 0.848, -0.52), // Pagoda Peninsula south quay plaza (facing SE)
    (0.383, 0.806, 0.68), // North Harbor Quay by Torii pier (facing SW)
    (0.160, 0.558, 0.78), // Gate of Tsuma bridge plaza (in front of portal)
    (0.1485, 0.768, 0.65), // Twin Covered Bridge #010 SW approach bank
    (0.438, 0.567, -0.35), // Grand Central Covered Bridge #011 west stairs
    (0.641, 0.653, -0.55), // East Gorge Covered Arch Bridge #012 NW approach
    (0.456, 0.789, 1.05), // Waterwheel Mill Bridge #013 NW quay approach
    (0.3184, 0.4372, 0.9634), // Torii #1 foot right-of-center (3 abreast)
    (0.3199, 0.4397, 0.9634), // Torii #1 foot centerline (3 abreast)
    (0.3214, 0.4422, 0.9634), // Torii #1 foot left-of-center (3 abreast)
    (0.3455, 0.3601, 0.9634), // Wide Left (NW) Level 1 walkable court SW
    (0.3650, 0.3445, 0.9634), // Wide Left (NW) Level 1 walkable court N
    (0.3636, 0.4047, 0.9634), // Level 2 forecourt past Torii #7 -> Sun Rotunda
    (0.3655, 0.4308, 0.9634), // 4.2m small space between L1 SW wall & L2 cliff
    (0.3707, 0.4395, 0.9634), // 4.2m small space near SW-SE Level 2 corner
    (0.3613, 0.4246, 0.9634), // Level 1 top landing inside A-05 gatehouse
    (0.4172, 0.4310, 0.9634), // Level 1 Outer Court by Octagonal Pavilion
    (0.4271, 0.4156, 2.5341), // Foot of Broad SE Grand Upper Staircase
  ];

  // ===========================================================================
  // 1. ROADS, AVENUES & WATERFRONT QUAYS (Baked into terrain vertex mask)
  // ===========================================================================
  static const List<TsumaRoadSpline> roads = [
    // Main West-to-East Spine: Gate of Tsuma -> Red Lotus -> Central Market
    // -> Covered Canal Bridge -> Sake House -> Gate of Duels -> Academy
    (
      id: 'road_west_approach_outside',
      pavedStone: false,
      pointsUV: [(0.055, 0.592, 4.2), (0.095, 0.580, 4.0), (0.122, 0.572, 3.6)],
    ),
    (
      id: 'road_main_west_to_central',
      pavedStone: false,
      pointsUV: [
        (0.156, 0.568, 3.8),
        (0.186, 0.566, 4.2),
        (0.228, 0.560, 4.0),
        (0.275, 0.556, 4.0),
        (0.325, 0.554, 4.2),
        (0.365, 0.556, 4.4),
        (0.415, 0.562, 4.5),
        (0.456, 0.566, 3.8),
      ],
    ),
    (
      id: 'road_central_to_gate_of_duels',
      pavedStone: false,
      pointsUV: [
        (0.486, 0.572, 3.8),
        (0.530, 0.568, 4.2),
        (0.585, 0.574, 4.2),
        (0.625, 0.576, 4.0),
        (0.658, 0.576, 3.8),
      ],
    ),
    (
      id: 'road_duels_to_academy',
      pavedStone: true,
      pointsUV: [
        (0.692, 0.580, 3.8),
        (0.728, 0.584, 4.2),
        (0.768, 0.566, 4.0),
        (0.830, 0.556, 3.8),
      ],
    ),

    // Magistrate's Estate & Kakita Estate Avenues (`grid_01`)
    (
      id: 'road_gate_to_magistrate',
      pavedStone: false,
      pointsUV: [
        (0.168, 0.564, 3.8),
        (0.185, 0.515, 3.8),
        (0.212, 0.474, 4.5),
        (0.258, 0.468, 4.4),
        (0.305, 0.456, 4.5),
      ],
    ),
    (
      id: 'road_magistrate_east_flank',
      pavedStone: false,
      pointsUV: [(0.258, 0.468, 3.6), (0.256, 0.422, 3.4), (0.248, 0.376, 3.2)],
    ),
    (
      id: 'road_kakita_west_south_lane',
      pavedStone: false,
      pointsUV: [(0.212, 0.474, 3.4), (0.236, 0.522, 3.4), (0.258, 0.552, 3.4)],
    ),

    // Sacred Torii Colonnade to Temple to Amaterasu (`grid_01` & `grid_04`)
    (
      id: 'road_amaterasu_torii_approach',
      pavedStone: true,
      pointsUV: [
        (0.3112, 0.4466, 4.6),
        (0.3204, 0.4393, 4.8),
      ],
    ),
    (
      id: 'road_amaterasu_south_promenade',
      pavedStone: true,
      pointsUV: [
        (0.348, 0.542, 3.8),
        (0.388, 0.516, 3.8),
        (0.442, 0.496, 4.0),
        (0.495, 0.498, 4.2),
      ],
    ),

    // Shrine to the Fortunes & Gate of Horizons North Road (`grid_04`,
    // `grid_06`)
    (
      id: 'road_shrine_upper_approach',
      pavedStone: true,
      pointsUV: [
        (0.495, 0.498, 3.6),
        (0.512, 0.480, 3.2),
        (0.542, 0.470, 3.6),
        (0.576, 0.466, 4.2),
      ],
    ),
    (
      id: 'road_shrine_south_to_horizons',
      pavedStone: false,
      pointsUV: [
        (0.502, 0.502, 3.6),
        (0.535, 0.508, 3.8),
        (0.585, 0.506, 3.8),
        (0.630, 0.494, 3.8),
        (0.658, 0.468, 3.8),
        (0.686, 0.458, 3.6),
      ],
    ),
    (
      id: 'road_horizons_to_ne_docks',
      pavedStone: false,
      pointsUV: [
        (0.720, 0.468, 3.6),
        (0.742, 0.482, 3.6),
        (0.718, 0.518, 3.8),
        (0.706, 0.562, 3.8),
      ],
    ),

    // West Riverfront & Twin Bridges Road (`grid_02`)
    (
      id: 'road_west_riverfront_south',
      pavedStone: false,
      pointsUV: [
        (0.168, 0.568, 3.6),
        (0.172, 0.625, 3.6),
        (0.205, 0.662, 3.6),
        (0.248, 0.688, 3.8),
        (0.285, 0.726, 3.8),
        (0.312, 0.742, 3.6),
      ],
    ),
    (
      id: 'road_twin_bridges_west_bank',
      pavedStone: false,
      pointsUV: [(0.125, 0.736, 3.2), (0.118, 0.768, 3.4), (0.152, 0.766, 3.2)],
    ),
    (
      id: 'road_brewery_to_laughing_carp',
      pavedStone: false,
      pointsUV: [
        (0.205, 0.662, 3.6),
        (0.268, 0.648, 4.0),
        (0.328, 0.648, 4.0),
        (0.372, 0.664, 3.6),
      ],
    ),

    // Central Market -> Merchant House -> Little Khanbulak (`grid_03`,
    // `grid_05`)
    (
      id: 'road_merchant_house_avenue',
      pavedStone: false,
      pointsUV: [(0.396, 0.680, 3.6), (0.382, 0.722, 3.8), (0.344, 0.752, 3.6)],
    ),
    (
      id: 'road_little_khanbulak_quay',
      pavedStone: false,
      pointsUV: [(0.315, 0.752, 3.6), (0.278, 0.782, 3.4), (0.236, 0.774, 3.2)],
    ),
    (
      id: 'road_sake_house_to_waterwheel',
      pavedStone: false,
      pointsUV: [
        (0.504, 0.572, 3.8),
        (0.506, 0.635, 3.8),
        (0.488, 0.698, 4.0),
        (0.474, 0.758, 4.0),
        (0.464, 0.798, 3.8),
      ],
    ),

    // Harbor Quays: North Harbor, Pagoda Peninsula, South Willow Dockland
    (
      id: 'road_north_harbor_quay',
      pavedStone: true,
      pointsUV: [
        (0.328, 0.790, 3.8),
        (0.365, 0.798, 4.0),
        (0.408, 0.816, 4.0),
        (0.445, 0.812, 3.8),
        (0.464, 0.800, 3.6),
      ],
    ),
    (
      id: 'road_pagoda_peninsula_quay',
      pavedStone: true,
      pointsUV: [
        (0.238, 0.858, 3.6),
        (0.286, 0.856, 4.2),
        (0.326, 0.848, 4.2),
        (0.352, 0.834, 3.4),
      ],
    ),
    (
      id: 'road_south_dockland_quay',
      pavedStone: false,
      pointsUV: [
        (0.362, 0.904, 3.8),
        (0.415, 0.896, 4.2),
        (0.462, 0.874, 4.2),
        (0.486, 0.844, 4.2),
        (0.538, 0.824, 4.2),
        (0.592, 0.792, 4.0),
      ],
    ),

    // East Inner Harbor North & South Wharves + Academy South Approach
    (
      id: 'road_east_inner_north_wharf',
      pavedStone: false,
      pointsUV: [
        (0.488, 0.768, 3.6),
        (0.542, 0.735, 3.8),
        (0.582, 0.712, 3.8),
        (0.625, 0.684, 3.6),
        (0.648, 0.656, 3.6),
      ],
    ),
    (
      id: 'road_east_inner_south_to_academy',
      pavedStone: false,
      pointsUV: [
        (0.604, 0.742, 3.8),
        (0.652, 0.748, 4.2),
        (0.692, 0.712, 4.2),
        (0.674, 0.676, 3.8),
      ],
    ),
    (
      id: 'road_se_docks_lane',
      pavedStone: false,
      pointsUV: [
        (0.592, 0.792, 3.6),
        (0.635, 0.778, 3.8),
        (0.688, 0.748, 3.6),
        (0.738, 0.732, 3.4),
      ],
    ),
  ];

  // ===========================================================================
  // 2. PAVED COURTYARDS & MARKET PLAZAS (Baked into terrain vertex mask)
  // ===========================================================================
  static const List<TsumaPlaza> plazas = [
    (
      id: 'plaza_magistrate_court',
      u: 0.205,
      v: 0.428,
      radiusXMeters: 24.0,
      radiusZMeters: 16.0,
      yawRadians: 0.08,
    ),
    (
      id: 'plaza_kakita_court',
      u: 0.295,
      v: 0.502,
      radiusXMeters: 24.0,
      radiusZMeters: 17.0,
      yawRadians: 0.04,
    ),
    (
      id: 'plaza_amaterasu_terrace',
      u: 0.392,
      v: 0.415,
      radiusXMeters: 30.0,
      radiusZMeters: 24.0,
      yawRadians: -0.22,
    ),
    (
      id: 'plaza_shrine_hilltop',
      u: 0.576,
      v: 0.456,
      radiusXMeters: 20.0,
      radiusZMeters: 15.0,
      yawRadians: 0.0,
    ),
    (
      id: 'plaza_central_market',
      u: 0.405,
      v: 0.562,
      radiusXMeters: 18.0,
      radiusZMeters: 14.0,
      yawRadians: 0.0,
    ),
    (
      id: 'plaza_merchant_forecourt',
      u: 0.432,
      v: 0.732,
      radiusXMeters: 16.0,
      radiusZMeters: 14.0,
      yawRadians: -0.25,
    ),
    (
      id: 'plaza_pagoda_peninsula',
      u: 0.312,
      v: 0.844,
      radiusXMeters: 18.0,
      radiusZMeters: 11.0,
      yawRadians: -0.10,
    ),
    (
      id: 'plaza_academy_main_court',
      u: 0.768,
      v: 0.612,
      radiusXMeters: 26.0,
      radiusZMeters: 20.0,
      yawRadians: 0.05,
    ),
    (
      id: 'plaza_academy_south_court',
      u: 0.798,
      v: 0.674,
      radiusXMeters: 24.0,
      radiusZMeters: 15.0,
      yawRadians: 0.05,
    ),
  ];

  // ===========================================================================
  // 3. BUILDING FOUNDATIONS ACROSS ALL DISTRICTS (~102 traced footprints)
  // ===========================================================================
  static const List<TsumaFoundation> foundations = [
    // Full 1:1 overlay-verified Tsuma blueprint (226 structures across
    // all 9 districts — zero uncovered roofs on Beginner_Game_Map_Tsuma)
    (
      id: 'west_bank_outer_hut',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.114,
      v: 0.592,
      widthMeters: 13.5,
      depthMeters: 6.2,
      yawRadians: -0.05,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_tsuma_south_annex',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.184,
      v: 0.571,
      widthMeters: 14.5,
      depthMeters: 6.4,
      yawRadians: 0.94,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_tsuma_nw_wing',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.164,
      v: 0.518,
      widthMeters: 23.0,
      depthMeters: 6.4,
      yawRadians: 1.12,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_river_hut_south',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.153,
      v: 0.535,
      widthMeters: 11.2,
      depthMeters: 5.6,
      yawRadians: 0.00,
      wallHeightMeters: 3.8,
      roofHeightMeters: 1.7,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_river_hut_north',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.152,
      v: 0.496,
      widthMeters: 11.6,
      depthMeters: 6.2,
      yawRadians: 0.10,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'monument_west_plaza',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.monument,
      u: 0.151,
      v: 0.514,
      widthMeters: 4.4,
      depthMeters: 4.4,
      yawRadians: 0.00,
      wallHeightMeters: 2.4,
      roofHeightMeters: 1.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'monument_magistrate_sq',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.monument,
      u: 0.160,
      v: 0.481,
      widthMeters: 4.2,
      depthMeters: 4.2,
      yawRadians: 0.00,
      wallHeightMeters: 2.2,
      roofHeightMeters: 1.0,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'monument_gate_inner_sq',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.monument,
      u: 0.197,
      v: 0.567,
      widthMeters: 5.0,
      depthMeters: 5.0,
      yawRadians: 0.00,
      wallHeightMeters: 2.4,
      roofHeightMeters: 1.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_inner_diag_wing',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.181,
      v: 0.515,
      widthMeters: 20.0,
      depthMeters: 5.6,
      yawRadians: 1.12,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_north_house_w',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.177,
      v: 0.490,
      widthMeters: 14.2,
      depthMeters: 6.6,
      yawRadians: -0.02,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_north_connector',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.wallConnector,
      u: 0.189,
      v: 0.490,
      widthMeters: 5.6,
      depthMeters: 2.8,
      yawRadians: -0.02,
      wallHeightMeters: 3.0,
      roofHeightMeters: 1.4,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_north_house_e',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.203,
      v: 0.488,
      widthMeters: 14.8,
      depthMeters: 6.6,
      yawRadians: -0.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_mid_long_house',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.207,
      v: 0.511,
      widthMeters: 20.0,
      depthMeters: 6.4,
      yawRadians: -0.10,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_mid_east_wing',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.222,
      v: 0.498,
      widthMeters: 15.5,
      depthMeters: 5.6,
      yawRadians: 1.22,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_lower_hall',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.204,
      v: 0.540,
      widthMeters: 23.5,
      depthMeters: 7.4,
      yawRadians: -0.04,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_skybridge',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.skybridge,
      u: 0.224,
      v: 0.537,
      widthMeters: 9.2,
      depthMeters: 2.6,
      yawRadians: 0.00,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_east_diag_hall',
      district: 'Gate of Tsuma',
      kind: TsumaFoundationKind.house,
      u: 0.233,
      v: 0.533,
      widthMeters: 22.0,
      depthMeters: 6.2,
      yawRadians: 1.08,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_sw_barracks',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.181,
      v: 0.457,
      widthMeters: 23.0,
      depthMeters: 6.6,
      yawRadians: -0.12,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_se_barracks',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.236,
      v: 0.449,
      widthMeters: 22.0,
      depthMeters: 6.4,
      yawRadians: -0.14,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_east_outer',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.247,
      v: 0.415,
      widthMeters: 28.0,
      depthMeters: 6.0,
      yawRadians: 1.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_east_inner',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.231,
      v: 0.422,
      widthMeters: 22.0,
      depthMeters: 5.8,
      yawRadians: 1.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_main_hall',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.landmark,
      u: 0.202,
      v: 0.418,
      widthMeters: 24.5,
      depthMeters: 9.2,
      yawRadians: -0.15,
      wallHeightMeters: 7.0,
      roofHeightMeters: 3.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'magistrate_west_inner',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.172,
      v: 0.425,
      widthMeters: 20.5,
      depthMeters: 5.8,
      yawRadians: 1.02,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_west_outer',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.160,
      v: 0.425,
      widthMeters: 19.0,
      depthMeters: 5.2,
      yawRadians: 1.02,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_nw_cloister',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.174,
      v: 0.402,
      widthMeters: 20.0,
      depthMeters: 5.5,
      yawRadians: -0.18,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_garden_pav',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.monument,
      u: 0.142,
      v: 0.424,
      widthMeters: 5.6,
      depthMeters: 5.6,
      yawRadians: 0.00,
      wallHeightMeters: 3.6,
      roofHeightMeters: 1.6,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'magistrate_garden_well',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.monument,
      u: 0.147,
      v: 0.448,
      widthMeters: 4.8,
      depthMeters: 4.8,
      yawRadians: 0.00,
      wallHeightMeters: 2.0,
      roofHeightMeters: 0.9,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'magistrate_watchtower',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.landmark,
      u: 0.191,
      v: 0.384,
      widthMeters: 9.0,
      depthMeters: 9.0,
      yawRadians: -0.08,
      wallHeightMeters: 9.2,
      roofHeightMeters: 4.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'magistrate_north_wing',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.224,
      v: 0.394,
      widthMeters: 22.0,
      depthMeters: 6.2,
      yawRadians: -0.22,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'magistrate_ne_corner',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.212,
      v: 0.396,
      widthMeters: 9.5,
      depthMeters: 5.4,
      yawRadians: 1.05,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_north',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.268,
      v: 0.390,
      widthMeters: 12.8,
      depthMeters: 6.4,
      yawRadians: -0.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_nw_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.256,
      v: 0.397,
      widthMeters: 13.0,
      depthMeters: 5.2,
      yawRadians: 1.05,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_east_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.287,
      v: 0.402,
      widthMeters: 19.5,
      depthMeters: 5.8,
      yawRadians: 1.02,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_mid',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.271,
      v: 0.414,
      widthMeters: 17.0,
      depthMeters: 6.4,
      yawRadians: -0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_west_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.264,
      v: 0.427,
      widthMeters: 15.5,
      depthMeters: 5.2,
      yawRadians: 1.02,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_south',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.284,
      v: 0.439,
      widthMeters: 22.0,
      depthMeters: 7.4,
      yawRadians: -0.10,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_west_pavilion',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.3153,
      v: 0.4175,
      widthMeters: 6.4,
      depthMeters: 10.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_south_shop_w',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.3356,
      v: 0.4538,
      widthMeters: 11.5,
      depthMeters: 6.2,
      yawRadians: 0.9634,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_east_gatehouse',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.3580,
      v: 0.4273,
      widthMeters: 7.2,
      depthMeters: 2.4,
      yawRadians: 0.9634,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_west_hall',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.253,
      v: 0.489,
      widthMeters: 21.5,
      depthMeters: 7.6,
      yawRadians: -0.06,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_west_wall_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.244,
      v: 0.514,
      widthMeters: 25.5,
      depthMeters: 5.8,
      yawRadians: 1.04,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_south_long_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.290,
      v: 0.537,
      widthMeters: 50.0,
      depthMeters: 6.0,
      yawRadians: -0.02,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_main_hall',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.landmark,
      u: 0.301,
      v: 0.478,
      widthMeters: 28.5,
      depthMeters: 8.8,
      yawRadians: -0.16,
      wallHeightMeters: 6.6,
      roofHeightMeters: 3.0,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'kakita_pond_hut',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.274,
      v: 0.498,
      widthMeters: 9.8,
      depthMeters: 6.0,
      yawRadians: -0.05,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_inner_pavilion',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.landmark,
      u: 0.293,
      v: 0.500,
      widthMeters: 16.5,
      depthMeters: 7.4,
      yawRadians: 0.96,
      wallHeightMeters: 5.4,
      roofHeightMeters: 2.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'kakita_koi_pond',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.pond,
      u: 0.309,
      v: 0.495,
      widthMeters: 11.5,
      depthMeters: 7.5,
      yawRadians: -0.10,
      wallHeightMeters: 0.2,
      roofHeightMeters: 0.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_north_inner_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.320,
      v: 0.486,
      widthMeters: 13.5,
      depthMeters: 5.8,
      yawRadians: 0.96,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_east_long_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.337,
      v: 0.498,
      widthMeters: 33.0,
      depthMeters: 6.8,
      yawRadians: 0.98,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_outer_east_hall',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.351,
      v: 0.485,
      widthMeters: 15.0,
      depthMeters: 6.5,
      yawRadians: -0.20,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_se_inner_annex',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.323,
      v: 0.524,
      widthMeters: 12.0,
      depthMeters: 5.6,
      yawRadians: -0.05,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_shop_sw',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.168,
      v: 0.585,
      widthMeters: 12.0,
      depthMeters: 6.0,
      yawRadians: -0.06,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_shop_mid',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.189,
      v: 0.588,
      widthMeters: 13.8,
      depthMeters: 6.0,
      yawRadians: -0.06,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_shop_diag',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.204,
      v: 0.601,
      widthMeters: 16.0,
      depthMeters: 5.8,
      yawRadians: 1.05,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_l_bar',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.186,
      v: 0.616,
      widthMeters: 18.0,
      depthMeters: 5.8,
      yawRadians: -0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_cottage_w1',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.152,
      v: 0.648,
      widthMeters: 12.8,
      depthMeters: 6.8,
      yawRadians: -0.22,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_cottage_w2',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.174,
      v: 0.644,
      widthMeters: 13.0,
      depthMeters: 6.0,
      yawRadians: -0.24,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_cottage_m',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.197,
      v: 0.635,
      widthMeters: 15.0,
      depthMeters: 6.2,
      yawRadians: -0.24,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_row_a',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.191,
      v: 0.665,
      widthMeters: 22.0,
      depthMeters: 7.2,
      yawRadians: -0.44,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_south_row_b',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.216,
      v: 0.648,
      widthMeters: 19.5,
      depthMeters: 7.2,
      yawRadians: -0.44,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_river_hut_sw',
      district: 'West Approach',
      kind: TsumaFoundationKind.house,
      u: 0.146,
      v: 0.684,
      widthMeters: 6.5,
      depthMeters: 12.0,
      yawRadians: -0.20,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'west_mansion_main',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.176,
      v: 0.692,
      widthMeters: 23.0,
      depthMeters: 12.0,
      yawRadians: 0.54,
      wallHeightMeters: 6.8,
      roofHeightMeters: 3.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_mansion_wing_nw',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.165,
      v: 0.683,
      widthMeters: 12.0,
      depthMeters: 8.5,
      yawRadians: 0.54,
      wallHeightMeters: 6.0,
      roofHeightMeters: 2.7,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_mansion_wing_sw',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.177,
      v: 0.709,
      widthMeters: 18.0,
      depthMeters: 8.0,
      yawRadians: 0.52,
      wallHeightMeters: 5.6,
      roofHeightMeters: 2.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_mansion_wing_e',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.198,
      v: 0.706,
      widthMeters: 15.5,
      depthMeters: 8.5,
      yawRadians: -0.35,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_river_pagoda',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.224,
      v: 0.718,
      widthMeters: 12.5,
      depthMeters: 12.5,
      yawRadians: 0.06,
      wallHeightMeters: 11.0,
      roofHeightMeters: 5.0,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'red_lotus_west_wing',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.landmark,
      u: 0.218,
      v: 0.586,
      widthMeters: 19.5,
      depthMeters: 6.6,
      yawRadians: 1.12,
      wallHeightMeters: 5.6,
      roofHeightMeters: 2.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'red_lotus_sw_ext',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.house,
      u: 0.226,
      v: 0.614,
      widthMeters: 17.5,
      depthMeters: 6.2,
      yawRadians: 1.12,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'red_lotus_north_wing',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.landmark,
      u: 0.232,
      v: 0.569,
      widthMeters: 18.0,
      depthMeters: 6.4,
      yawRadians: -0.06,
      wallHeightMeters: 5.6,
      roofHeightMeters: 2.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'red_lotus_mid_return',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.landmark,
      u: 0.246,
      v: 0.577,
      widthMeters: 13.0,
      depthMeters: 6.0,
      yawRadians: 1.00,
      wallHeightMeters: 5.4,
      roofHeightMeters: 2.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'red_lotus_ne_pavilion',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.house,
      u: 0.285,
      v: 0.562,
      widthMeters: 12.5,
      depthMeters: 6.8,
      yawRadians: -0.22,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'red_lotus_grand_hall',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.landmark,
      u: 0.281,
      v: 0.596,
      widthMeters: 39.5,
      depthMeters: 9.6,
      yawRadians: -0.46,
      wallHeightMeters: 6.8,
      roofHeightMeters: 3.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'red_lotus_east_corner',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.house,
      u: 0.312,
      v: 0.578,
      widthMeters: 14.5,
      depthMeters: 8.0,
      yawRadians: -0.32,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'red_lotus_south_hall',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.landmark,
      u: 0.246,
      v: 0.625,
      widthMeters: 16.8,
      depthMeters: 9.0,
      yawRadians: -0.35,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.6,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'red_lotus_south_hut',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.house,
      u: 0.229,
      v: 0.635,
      widthMeters: 9.2,
      depthMeters: 5.8,
      yawRadians: -0.30,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_north_e',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.308,
      v: 0.618,
      widthMeters: 15.0,
      depthMeters: 6.6,
      yawRadians: -0.18,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_row_w',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.252,
      v: 0.654,
      widthMeters: 18.0,
      depthMeters: 7.2,
      yawRadians: -0.38,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_west_annex',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.234,
      v: 0.665,
      widthMeters: 14.5,
      depthMeters: 6.8,
      yawRadians: 0.22,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_row_m',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.244,
      v: 0.686,
      widthMeters: 26.0,
      depthMeters: 9.0,
      yawRadians: 0.12,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_mid_shop',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.268,
      v: 0.668,
      widthMeters: 15.5,
      depthMeters: 6.8,
      yawRadians: -0.28,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_main_hall',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.landmark,
      u: 0.284,
      v: 0.658,
      widthMeters: 22.0,
      depthMeters: 9.5,
      yawRadians: -0.24,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.6,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'maneki_neko_east_hall',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.308,
      v: 0.654,
      widthMeters: 17.5,
      depthMeters: 7.4,
      yawRadians: -0.34,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_e1',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.282,
      v: 0.678,
      widthMeters: 14.5,
      depthMeters: 6.8,
      yawRadians: -0.36,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_e2',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.306,
      v: 0.682,
      widthMeters: 16.5,
      depthMeters: 7.0,
      yawRadians: 0.08,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_w',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.252,
      v: 0.714,
      widthMeters: 28.0,
      depthMeters: 8.5,
      yawRadians: -0.58,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_m',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.276,
      v: 0.722,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: 0.25,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_se_row',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.302,
      v: 0.720,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -0.68,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_sun_rotunda',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.3868,
      v: 0.3861,
      widthMeters: 33.0,
      depthMeters: 33.0,
      yawRadians: 0.9634,
      wallHeightMeters: 13.5,
      roofHeightMeters: 6.1,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'temple_amaterasu_sw_turret',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.3777,
      v: 0.4325,
      widthMeters: 3.6,
      depthMeters: 3.6,
      yawRadians: 0.9634,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_se_turret',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.4267,
      v: 0.3932,
      widthMeters: 3.6,
      depthMeters: 3.6,
      yawRadians: 0.9634,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_stair_turret',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.3551,
      v: 0.3958,
      widthMeters: 3.6,
      depthMeters: 3.6,
      yawRadians: 0.9634,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_west_cloister',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.3902,
      v: 0.3345,
      widthMeters: 16.0,
      depthMeters: 6.5,
      yawRadians: 0.9634,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_gate',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.3781,
      v: 0.3211,
      widthMeters: 9.0,
      depthMeters: 9.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.4,
      roofHeightMeters: 2.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_mid_gate',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.3397,
      v: 0.3453,
      widthMeters: 2.4,
      depthMeters: 9.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex1',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.4301,
      v: 0.3330,
      widthMeters: 7.0,
      depthMeters: 14.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex2',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.4475,
      v: 0.3486,
      widthMeters: 7.0,
      depthMeters: 13.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex3',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.4632,
      v: 0.3692,
      widthMeters: 7.0,
      depthMeters: 15.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_south_pav',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.4258,
      v: 0.4241,
      widthMeters: 10.5,
      depthMeters: 10.5,
      yawRadians: 0.9634,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'temple_amaterasu_east_hall',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.4475,
      v: 0.3910,
      widthMeters: 13.0,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.6,
      roofHeightMeters: 2.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'temple_east_watchtower',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.4729,
      v: 0.4159,
      widthMeters: 11.5,
      depthMeters: 11.5,
      yawRadians: 0.9634,
      wallHeightMeters: 9.5,
      roofHeightMeters: 4.3,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'central_north_pagoda',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.4482,
      v: 0.4505,
      widthMeters: 13.5,
      depthMeters: 13.5,
      yawRadians: 0.9634,
      wallHeightMeters: 12.0,
      roofHeightMeters: 5.4,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'shrine_west_approach_hall',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.504,
      v: 0.440,
      widthMeters: 14.0,
      depthMeters: 7.2,
      yawRadians: -0.35,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_moat_watch_w',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.476,
      v: 0.498,
      widthMeters: 16.5,
      depthMeters: 6.8,
      yawRadians: -0.36,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_moat_watch_pav',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.landmark,
      u: 0.487,
      v: 0.503,
      widthMeters: 9.5,
      depthMeters: 9.5,
      yawRadians: 0.00,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'shrine_moat_gate_hut',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.509,
      v: 0.476,
      widthMeters: 12.0,
      depthMeters: 7.5,
      yawRadians: -0.08,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_fortunes_sanctuary',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.sacred,
      u: 0.586,
      v: 0.432,
      widthMeters: 18.0,
      depthMeters: 18.0,
      yawRadians: 0.00,
      wallHeightMeters: 10.5,
      roofHeightMeters: 4.7,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'shrine_east_priest_hall',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.sacred,
      u: 0.642,
      v: 0.454,
      widthMeters: 14.5,
      depthMeters: 8.4,
      yawRadians: -0.25,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'central_north_row_w',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.374,
      v: 0.525,
      widthMeters: 22.0,
      depthMeters: 8.0,
      yawRadians: -0.34,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_m',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.431,
      v: 0.532,
      widthMeters: 18.0,
      depthMeters: 8.0,
      yawRadians: 0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_s1',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.402,
      v: 0.543,
      widthMeters: 20.0,
      depthMeters: 8.5,
      yawRadians: 0.00,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_s2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.429,
      v: 0.544,
      widthMeters: 18.0,
      depthMeters: 8.0,
      yawRadians: 0.00,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_s3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.453,
      v: 0.544,
      widthMeters: 18.0,
      depthMeters: 8.0,
      yawRadians: -0.10,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_ne',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.470,
      v: 0.534,
      widthMeters: 24.0,
      depthMeters: 8.0,
      yawRadians: -0.60,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_1',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.537,
      v: 0.524,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -0.58,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_2',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.553,
      v: 0.517,
      widthMeters: 20.0,
      depthMeters: 8.0,
      yawRadians: 0.04,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_3',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.544,
      v: 0.557,
      widthMeters: 20.0,
      depthMeters: 8.5,
      yawRadians: 0.04,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_4',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.525,
      v: 0.554,
      widthMeters: 15.0,
      depthMeters: 8.5,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_5',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.576,
      v: 0.558,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: 0.04,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_6',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.616,
      v: 0.527,
      widthMeters: 27.0,
      depthMeters: 9.0,
      yawRadians: 0.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_7',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.606,
      v: 0.557,
      widthMeters: 23.0,
      depthMeters: 8.5,
      yawRadians: -0.88,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_8',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.624,
      v: 0.556,
      widthMeters: 20.0,
      depthMeters: 9.5,
      yawRadians: -0.58,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_9',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.645,
      v: 0.532,
      widthMeters: 18.0,
      depthMeters: 9.5,
      yawRadians: -0.22,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_10',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.652,
      v: 0.504,
      widthMeters: 20.0,
      depthMeters: 9.0,
      yawRadians: -0.18,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_11',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.652,
      v: 0.483,
      widthMeters: 20.0,
      depthMeters: 8.5,
      yawRadians: -0.20,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_12',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.620,
      v: 0.504,
      widthMeters: 21.0,
      depthMeters: 9.5,
      yawRadians: 0.34,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_1',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.346,
      v: 0.580,
      widthMeters: 18.0,
      depthMeters: 6.8,
      yawRadians: -0.46,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.376,
      v: 0.570,
      widthMeters: 18.0,
      depthMeters: 6.8,
      yawRadians: 0.02,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.354,
      v: 0.610,
      widthMeters: 24.0,
      depthMeters: 7.4,
      yawRadians: -0.52,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_4',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.336,
      v: 0.608,
      widthMeters: 18.0,
      depthMeters: 7.2,
      yawRadians: 0.22,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_5',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.332,
      v: 0.640,
      widthMeters: 14.0,
      depthMeters: 7.0,
      yawRadians: 0.35,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_6',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.348,
      v: 0.658,
      widthMeters: 16.0,
      depthMeters: 7.0,
      yawRadians: 0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_7',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.334,
      v: 0.684,
      widthMeters: 19.0,
      depthMeters: 7.0,
      yawRadians: 0.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_8',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.353,
      v: 0.680,
      widthMeters: 16.0,
      depthMeters: 7.0,
      yawRadians: -0.52,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_market_monument',
      district: 'Central Market',
      kind: TsumaFoundationKind.monument,
      u: 0.368,
      v: 0.586,
      widthMeters: 4.8,
      depthMeters: 4.8,
      yawRadians: 0.00,
      wallHeightMeters: 2.2,
      roofHeightMeters: 1.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_market_hex_pav',
      district: 'Central Market',
      kind: TsumaFoundationKind.monument,
      u: 0.414,
      v: 0.573,
      widthMeters: 7.5,
      depthMeters: 7.5,
      yawRadians: 0.00,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'laughing_carp_main_inn',
      district: 'House of the Laughing Carp',
      kind: TsumaFoundationKind.landmark,
      u: 0.402,
      v: 0.608,
      widthMeters: 25.0,
      depthMeters: 12.5,
      yawRadians: -0.14,
      wallHeightMeters: 7.0,
      roofHeightMeters: 3.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'laughing_carp_tower',
      district: 'House of the Laughing Carp',
      kind: TsumaFoundationKind.landmark,
      u: 0.398,
      v: 0.592,
      widthMeters: 10.5,
      depthMeters: 9.5,
      yawRadians: -0.14,
      wallHeightMeters: 9.2,
      roofHeightMeters: 4.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'laughing_carp_ne_shop',
      district: 'House of the Laughing Carp',
      kind: TsumaFoundationKind.house,
      u: 0.427,
      v: 0.594,
      widthMeters: 14.5,
      depthMeters: 8.5,
      yawRadians: -0.50,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_1',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.477,
      v: 0.602,
      widthMeters: 24.0,
      depthMeters: 8.5,
      yawRadians: -0.64,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.462,
      v: 0.616,
      widthMeters: 14.0,
      depthMeters: 7.5,
      yawRadians: 0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.456,
      v: 0.638,
      widthMeters: 21.0,
      depthMeters: 8.5,
      yawRadians: -0.78,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_4',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.487,
      v: 0.638,
      widthMeters: 20.0,
      depthMeters: 8.5,
      yawRadians: -0.68,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_5',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.499,
      v: 0.606,
      widthMeters: 22.0,
      depthMeters: 9.5,
      yawRadians: -0.64,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_6',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.517,
      v: 0.576,
      widthMeters: 17.0,
      depthMeters: 8.5,
      yawRadians: 0.08,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'poisoned_water_sake_house',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.landmark,
      u: 0.546,
      v: 0.614,
      widthMeters: 24.0,
      depthMeters: 20.0,
      yawRadians: 0.04,
      wallHeightMeters: 9.8,
      roofHeightMeters: 4.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'sake_house_south_l1',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.502,
      v: 0.674,
      widthMeters: 20.0,
      depthMeters: 7.2,
      yawRadians: 0.10,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_south_l2',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.538,
      v: 0.684,
      widthMeters: 22.0,
      depthMeters: 7.4,
      yawRadians: -0.10,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_south_l3',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.566,
      v: 0.688,
      widthMeters: 16.5,
      depthMeters: 7.6,
      yawRadians: -0.45,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_east_row_1',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.588,
      v: 0.634,
      widthMeters: 24.0,
      depthMeters: 8.5,
      yawRadians: -0.88,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_east_row_2',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.604,
      v: 0.610,
      widthMeters: 17.0,
      depthMeters: 8.0,
      yawRadians: -0.78,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_se_row',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.613,
      v: 0.660,
      widthMeters: 21.0,
      depthMeters: 9.0,
      yawRadians: 0.05,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_row_w',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.388,
      v: 0.700,
      widthMeters: 30.0,
      depthMeters: 8.5,
      yawRadians: -0.82,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_main_hall',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.landmark,
      u: 0.436,
      v: 0.685,
      widthMeters: 34.0,
      depthMeters: 19.0,
      yawRadians: -0.52,
      wallHeightMeters: 9.8,
      roofHeightMeters: 4.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'merchant_house_west_wing',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.landmark,
      u: 0.415,
      v: 0.708,
      widthMeters: 17.0,
      depthMeters: 11.5,
      yawRadians: -0.52,
      wallHeightMeters: 7.2,
      roofHeightMeters: 3.2,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'merchant_house_east_wing',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.460,
      v: 0.713,
      widthMeters: 24.0,
      depthMeters: 9.0,
      yawRadians: -0.68,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_se_hall',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.landmark,
      u: 0.480,
      v: 0.724,
      widthMeters: 22.0,
      depthMeters: 10.5,
      yawRadians: -0.52,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'merchant_house_e_row',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.494,
      v: 0.728,
      widthMeters: 18.0,
      depthMeters: 7.4,
      yawRadians: -0.48,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_ne_row',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.482,
      v: 0.697,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -0.68,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.391,
      v: 0.756,
      widthMeters: 18.0,
      depthMeters: 9.0,
      yawRadians: -0.35,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex2',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.440,
      v: 0.768,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: -0.45,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_w1',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.228,
      v: 0.760,
      widthMeters: 20.0,
      depthMeters: 8.0,
      yawRadians: -0.62,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_west_row',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.255,
      v: 0.764,
      widthMeters: 24.0,
      depthMeters: 8.5,
      yawRadians: 0.14,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_curved_row',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.286,
      v: 0.765,
      widthMeters: 24.0,
      depthMeters: 8.5,
      yawRadians: -0.18,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_corner_pagoda',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.landmark,
      u: 0.332,
      v: 0.782,
      widthMeters: 13.5,
      depthMeters: 13.5,
      yawRadians: 0.04,
      wallHeightMeters: 11.5,
      roofHeightMeters: 5.2,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'north_quay_back_shop_w',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.356,
      v: 0.762,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_back_shop_e',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.376,
      v: 0.762,
      widthMeters: 11.5,
      depthMeters: 6.4,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_shop_w',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.350,
      v: 0.783,
      widthMeters: 11.2,
      depthMeters: 6.4,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_gate_shop',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.368,
      v: 0.784,
      widthMeters: 11.2,
      depthMeters: 6.4,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_hall',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.landmark,
      u: 0.391,
      v: 0.793,
      widthMeters: 18.5,
      depthMeters: 10.5,
      yawRadians: 0.24,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.9,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'north_quay_east_warehouse',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.428,
      v: 0.804,
      widthMeters: 23.0,
      depthMeters: 10.5,
      yawRadians: -0.14,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'waterwheel_north_curved_row',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.463,
      v: 0.766,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: -0.58,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_triple_gable_w',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.house,
      u: 0.242,
      v: 0.825,
      widthMeters: 7.4,
      depthMeters: 12.5,
      yawRadians: -0.06,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_triple_gable_m',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.house,
      u: 0.255,
      v: 0.825,
      widthMeters: 7.4,
      depthMeters: 12.5,
      yawRadians: -0.06,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_triple_gable_e',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.house,
      u: 0.268,
      v: 0.825,
      widthMeters: 7.4,
      depthMeters: 12.5,
      yawRadians: -0.06,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_west_warehouse_row',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.house,
      u: 0.262,
      v: 0.852,
      widthMeters: 27.0,
      depthMeters: 7.4,
      yawRadians: -0.10,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_harbor_pagoda',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.landmark,
      u: 0.296,
      v: 0.838,
      widthMeters: 14.5,
      depthMeters: 14.5,
      yawRadians: -0.08,
      wallHeightMeters: 12.5,
      roofHeightMeters: 5.6,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'peninsula_east_wing',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.house,
      u: 0.316,
      v: 0.842,
      widthMeters: 10.5,
      depthMeters: 6.2,
      yawRadians: -0.10,
      wallHeightMeters: 3.8,
      roofHeightMeters: 1.7,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'peninsula_hex_pavilion',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.landmark,
      u: 0.336,
      v: 0.838,
      widthMeters: 8.5,
      depthMeters: 8.5,
      yawRadians: 0.00,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'peninsula_east_watchtower',
      district: 'Pagoda Peninsula',
      kind: TsumaFoundationKind.landmark,
      u: 0.356,
      v: 0.834,
      widthMeters: 5.5,
      depthMeters: 5.5,
      yawRadians: 0.00,
      wallHeightMeters: 6.8,
      roofHeightMeters: 3.1,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'south_dock_cottage_w',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.house,
      u: 0.376,
      v: 0.916,
      widthMeters: 9.2,
      depthMeters: 6.2,
      yawRadians: 0.06,
      wallHeightMeters: 3.6,
      roofHeightMeters: 1.6,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'south_dock_cottage_m',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.house,
      u: 0.394,
      v: 0.912,
      widthMeters: 10.5,
      depthMeters: 6.6,
      yawRadians: -0.05,
      wallHeightMeters: 3.8,
      roofHeightMeters: 1.7,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'south_dock_cottage_e',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.house,
      u: 0.408,
      v: 0.902,
      widthMeters: 8.2,
      depthMeters: 5.8,
      yawRadians: 0.08,
      wallHeightMeters: 3.5,
      roofHeightMeters: 1.6,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'south_dock_long_warehouse',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.house,
      u: 0.436,
      v: 0.924,
      widthMeters: 23.0,
      depthMeters: 8.2,
      yawRadians: 0.68,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'south_dock_shed_n',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.house,
      u: 0.464,
      v: 0.888,
      widthMeters: 13.0,
      depthMeters: 6.8,
      yawRadians: -0.40,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'south_dock_large_hall',
      district: 'South Willow Dockland',
      kind: TsumaFoundationKind.landmark,
      u: 0.499,
      v: 0.896,
      widthMeters: 26.0,
      depthMeters: 14.0,
      yawRadians: -0.18,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'ne_docks_warehouse_n',
      district: 'NE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.719,
      v: 0.486,
      widthMeters: 11.0,
      depthMeters: 18.0,
      yawRadians: 0.05,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'ne_docks_hut_m',
      district: 'NE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.702,
      v: 0.526,
      widthMeters: 11.0,
      depthMeters: 7.0,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'ne_docks_warehouse_s',
      district: 'NE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.715,
      v: 0.556,
      widthMeters: 25.0,
      depthMeters: 8.5,
      yawRadians: -0.04,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_west_court_n',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.630,
      v: 0.605,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: 0.08,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_west_court_s',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.633,
      v: 0.625,
      widthMeters: 22.0,
      depthMeters: 9.5,
      yawRadians: 0.08,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_flank_n',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.651,
      v: 0.552,
      widthMeters: 14.0,
      depthMeters: 7.5,
      yawRadians: 1.45,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_east_wharf',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.718,
      v: 0.625,
      widthMeters: 16.0,
      depthMeters: 9.0,
      yawRadians: -0.45,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_north_hall_w',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.768,
      v: 0.572,
      widthMeters: 34.0,
      depthMeters: 12.0,
      yawRadians: -0.06,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.9,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'academy_west_dormitory',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.735,
      v: 0.610,
      widthMeters: 32.0,
      depthMeters: 11.0,
      yawRadians: 1.02,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_center_dojo',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.785,
      v: 0.635,
      widthMeters: 32.0,
      depthMeters: 10.0,
      yawRadians: -0.06,
      wallHeightMeters: 6.6,
      roofHeightMeters: 3.0,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'academy_mid_divider_wing',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.798,
      v: 0.596,
      widthMeters: 30.0,
      depthMeters: 10.0,
      yawRadians: 1.05,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_east_wing_n',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.830,
      v: 0.570,
      widthMeters: 32.0,
      depthMeters: 11.0,
      yawRadians: -0.06,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_east_wing_s',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.837,
      v: 0.613,
      widthMeters: 30.0,
      depthMeters: 11.0,
      yawRadians: -0.10,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_far_east_tower',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.870,
      v: 0.552,
      widthMeters: 12.0,
      depthMeters: 11.0,
      yawRadians: 0.04,
      wallHeightMeters: 7.8,
      roofHeightMeters: 3.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'academy_far_east_wing',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.878,
      v: 0.596,
      widthMeters: 26.0,
      depthMeters: 11.0,
      yawRadians: 1.05,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_south_west_hall',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.772,
      v: 0.692,
      widthMeters: 30.0,
      depthMeters: 10.0,
      yawRadians: -0.08,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.6,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'academy_south_west_wing',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.house,
      u: 0.746,
      v: 0.674,
      widthMeters: 9.5,
      depthMeters: 22.0,
      yawRadians: -0.45,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_south_east_hall',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.834,
      v: 0.686,
      widthMeters: 28.0,
      depthMeters: 10.0,
      yawRadians: -0.06,
      wallHeightMeters: 5.8,
      roofHeightMeters: 2.6,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'academy_round_tower',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.landmark,
      u: 0.724,
      v: 0.664,
      widthMeters: 11.5,
      depthMeters: 11.5,
      yawRadians: 0.00,
      wallHeightMeters: 9.5,
      roofHeightMeters: 4.3,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'east_inner_north_row_1',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.526,
      v: 0.718,
      widthMeters: 19.0,
      depthMeters: 7.5,
      yawRadians: -0.34,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_row_2',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.558,
      v: 0.706,
      widthMeters: 20.0,
      depthMeters: 7.4,
      yawRadians: -0.40,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_pav',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.585,
      v: 0.684,
      widthMeters: 9.5,
      depthMeters: 9.5,
      yawRadians: 0.04,
      wallHeightMeters: 5.4,
      roofHeightMeters: 2.4,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_south_wh_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.558,
      v: 0.806,
      widthMeters: 22.0,
      depthMeters: 8.2,
      yawRadians: -0.38,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_south_wh_2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.584,
      v: 0.832,
      widthMeters: 30.0,
      depthMeters: 7.8,
      yawRadians: 0.72,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_south_wh_3',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.596,
      v: 0.774,
      widthMeters: 25.0,
      depthMeters: 8.4,
      yawRadians: 0.64,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_octagonal_pavilion',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.landmark,
      u: 0.618,
      v: 0.806,
      widthMeters: 11.0,
      depthMeters: 11.0,
      yawRadians: 0.00,
      wallHeightMeters: 7.8,
      roofHeightMeters: 3.5,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'se_docks_mid_row_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.642,
      v: 0.790,
      widthMeters: 16.0,
      depthMeters: 7.4,
      yawRadians: -0.32,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_main_hall',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.landmark,
      u: 0.678,
      v: 0.794,
      widthMeters: 24.0,
      depthMeters: 10.5,
      yawRadians: -0.42,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'se_docks_river_row_w',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.632,
      v: 0.730,
      widthMeters: 18.0,
      depthMeters: 7.4,
      yawRadians: -0.45,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_river_row_e',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.662,
      v: 0.742,
      widthMeters: 19.0,
      depthMeters: 7.8,
      yawRadians: 0.58,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_bridge_annex',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.669,
      v: 0.715,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: 0.68,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_row_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.556,
      v: 0.862,
      widthMeters: 22.0,
      depthMeters: 8.0,
      yawRadians: -0.06,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_row_2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.588,
      v: 0.860,
      widthMeters: 16.0,
      depthMeters: 7.4,
      yawRadians: -0.22,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.625,
      v: 0.848,
      widthMeters: 16.5,
      depthMeters: 7.6,
      yawRadians: 0.52,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.646,
      v: 0.834,
      widthMeters: 15.0,
      depthMeters: 7.0,
      yawRadians: 0.52,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_3',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.664,
      v: 0.820,
      widthMeters: 14.0,
      depthMeters: 6.8,
      yawRadians: -0.35,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_4',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.532,
      v: 0.916,
      widthMeters: 18.0,
      depthMeters: 7.4,
      yawRadians: -0.36,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_5',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.576,
      v: 0.886,
      widthMeters: 17.0,
      depthMeters: 8.5,
      yawRadians: 0.55,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_sparring_ring',
      district: 'Kakita Dueling Academy',
      kind: TsumaFoundationKind.monument,
      u: 0.768,
      v: 0.614,
      widthMeters: 10.0,
      depthMeters: 10.0,
      yawRadians: 0.00,
      wallHeightMeters: 1.2,
      roofHeightMeters: 0.5,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_yard_shed_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.588,
      v: 0.805,
      widthMeters: 11.0,
      depthMeters: 6.5,
      yawRadians: -0.35,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_yard_shed_2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.598,
      v: 0.822,
      widthMeters: 11.0,
      depthMeters: 6.5,
      yawRadians: -0.35,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_west_wh',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.514,
      v: 0.862,
      widthMeters: 22.0,
      depthMeters: 8.0,
      yawRadians: 0.04,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_east_hut_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.691,
      v: 0.700,
      widthMeters: 15.0,
      depthMeters: 8.0,
      yawRadians: 0.92,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_waterfront_hut',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.528,
      v: 0.818,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: 0.48,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h1',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.514,
      v: 0.752,
      widthMeters: 13.0,
      depthMeters: 6.8,
      yawRadians: -0.30,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h2',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.548,
      v: 0.734,
      widthMeters: 14.0,
      depthMeters: 6.8,
      yawRadians: -0.40,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_outer_bridge_cabin',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.house,
      u: 0.118,
      v: 0.764,
      widthMeters: 15.0,
      depthMeters: 8.0,
      yawRadians: 0.85,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_outer_farmhouse',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.house,
      u: 0.132,
      v: 0.793,
      widthMeters: 21.0,
      depthMeters: 9.0,
      yawRadians: -0.32,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_outer_fenced_plot',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.wallConnector,
      u: 0.138,
      v: 0.816,
      widthMeters: 19.0,
      depthMeters: 10.5,
      yawRadians: -0.52,
      wallHeightMeters: 1.6,
      roofHeightMeters: 0.5,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_outer_dock_hut',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.house,
      u: 0.156,
      v: 0.795,
      widthMeters: 13.0,
      depthMeters: 10.0,
      yawRadians: 0.15,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_bridge_north_row',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.house,
      u: 0.197,
      v: 0.748,
      widthMeters: 21.0,
      depthMeters: 7.5,
      yawRadians: -0.64,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sw_bridge_lantern',
      district: 'SW Outer Bank',
      kind: TsumaFoundationKind.monument,
      u: 0.207,
      v: 0.766,
      widthMeters: 5.5,
      depthMeters: 5.5,
      yawRadians: 0.00,
      wallHeightMeters: 3.0,
      roofHeightMeters: 1.0,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'little_khanbulak_court_s',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.264,
      v: 0.736,
      widthMeters: 23.0,
      depthMeters: 8.5,
      yawRadians: 0.06,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_court_se',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.289,
      v: 0.736,
      widthMeters: 17.0,
      depthMeters: 8.0,
      yawRadians: -0.45,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_canal_row',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.318,
      v: 0.726,
      widthMeters: 26.0,
      depthMeters: 8.5,
      yawRadians: -0.76,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_1n',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.491,
      v: 0.600,
      widthMeters: 13.5,
      depthMeters: 7.0,
      yawRadians: 0.00,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_4e',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.496,
      v: 0.653,
      widthMeters: 18.0,
      depthMeters: 7.5,
      yawRadians: 0.10,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_hut_sw',
      district: 'Merchant Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.373,
      v: 0.728,
      widthMeters: 12.5,
      depthMeters: 9.0,
      yawRadians: 0.10,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_3e',
      district: 'Shrine Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.562,
      v: 0.545,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -0.85,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_5_diag',
      district: 'Shrine Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.577,
      v: 0.541,
      widthMeters: 18.0,
      depthMeters: 8.5,
      yawRadians: -0.88,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_5_nw',
      district: 'Shrine Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.592,
      v: 0.523,
      widthMeters: 21.0,
      depthMeters: 9.0,
      yawRadians: 0.44,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_7_hut',
      district: 'Shrine Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.601,
      v: 0.543,
      widthMeters: 13.0,
      depthMeters: 8.0,
      yawRadians: 0.25,
      wallHeightMeters: 4.0,
      roofHeightMeters: 1.8,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_court_pav',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.599,
      v: 0.596,
      widthMeters: 14.0,
      depthMeters: 9.5,
      yawRadians: 0.15,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_court_diag',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.583,
      v: 0.615,
      widthMeters: 19.0,
      depthMeters: 8.5,
      yawRadians: -0.82,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_far_east_n',
      district: 'Kakita Academy',
      kind: TsumaFoundationKind.house,
      u: 0.888,
      v: 0.568,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: -0.08,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_far_east_s',
      district: 'Kakita Academy',
      kind: TsumaFoundationKind.house,
      u: 0.892,
      v: 0.625,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: -0.08,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_far_east_outer',
      district: 'Kakita Academy',
      kind: TsumaFoundationKind.house,
      u: 0.906,
      v: 0.595,
      widthMeters: 26.0,
      depthMeters: 10.0,
      yawRadians: 1.05,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_se_annex',
      district: 'Kakita Academy',
      kind: TsumaFoundationKind.house,
      u: 0.885,
      v: 0.684,
      widthMeters: 24.0,
      depthMeters: 10.0,
      yawRadians: -0.10,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'academy_se_east_wing',
      district: 'Kakita Academy',
      kind: TsumaFoundationKind.house,
      u: 0.906,
      v: 0.656,
      widthMeters: 26.0,
      depthMeters: 9.0,
      yawRadians: 1.05,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_5s',
      district: 'SE Docks',
      kind: TsumaFoundationKind.house,
      u: 0.577,
      v: 0.905,
      widthMeters: 16.0,
      depthMeters: 10.0,
      yawRadians: -0.35,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
  ];

  // ===========================================================================
  // 4. BRIDGES (13) & HARBOR PIERS (7) — 20 SPANS TOTAL
  // ===========================================================================
  static const List<TsumaSpan> spans = [
    // --- WEST RIVER BRIDGES ---
    (
      id: 'bridge_gate_of_tsuma',
      u0: 0.116,
      v0: 0.576,
      u1: 0.156,
      v1: 0.562,
      widthMeters: 6.2,
      deckY: 2.6,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_twin_upper',
      u0: 0.128,
      v0: 0.734,
      u1: 0.158,
      v1: 0.716,
      widthMeters: 5.5,
      deckY: 2.8,
      covered: true,
      isBridge: true,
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
      isBridge: true,
      hasWaterwheel: false,
    ),

    // --- SHRINE MOAT & CENTRAL CANAL BRIDGES ---
    (
      id: 'bridge_shrine_upper',
      u0: 0.512,
      v0: 0.480,
      u1: 0.540,
      v1: 0.472,
      widthMeters: 4.8,
      deckY: 3.1,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_shrine_lower',
      u0: 0.504,
      v0: 0.500,
      u1: 0.534,
      v1: 0.510,
      widthMeters: 5.2,
      deckY: 2.8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_central_covered',
      u0: 0.451,
      v0: 0.570,
      u1: 0.483,
      v1: 0.584,
      widthMeters: 6.2,
      deckY: 3.0,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_central_arched',
      u0: 0.372,
      v0: 0.668,
      u1: 0.400,
      v1: 0.686,
      widthMeters: 5.2,
      deckY: 2.8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_little_khanbulak',
      u0: 0.326,
      v0: 0.726,
      u1: 0.356,
      v1: 0.746,
      widthMeters: 5.4,
      deckY: 2.6,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),

    // --- EAST GORGE & EAST INNER HARBOR BRIDGES ---
    (
      id: 'bridge_gate_of_horizons',
      u0: 0.686,
      v0: 0.458,
      u1: 0.722,
      v1: 0.468,
      widthMeters: 5.8,
      deckY: 3.4,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_gate_of_duels',
      u0: 0.658,
      v0: 0.576,
      u1: 0.692,
      v1: 0.580,
      widthMeters: 6.2,
      deckY: 3.1,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_east_covered_arch',
      u0: 0.644,
      v0: 0.654,
      u1: 0.674,
      v1: 0.676,
      widthMeters: 6.4,
      deckY: 3.6,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_east_basin_mid',
      u0: 0.582,
      v0: 0.712,
      u1: 0.604,
      v1: 0.742,
      widthMeters: 5.2,
      deckY: 3.0,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_waterwheel',
      u0: 0.464,
      v0: 0.800,
      u1: 0.484,
      v1: 0.840,
      widthMeters: 7.2,
      deckY: 3.8,
      covered: true,
      isBridge: true,
      hasWaterwheel: true,
    ),

    // --- WOODEN HARBOR PIERS (3.2 m wide) ---
    (
      id: 'pier_peninsula_stem',
      u0: 0.296,
      v0: 0.862,
      u1: 0.303,
      v1: 0.873,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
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
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_north_torii',
      u0: 0.371,
      v0: 0.808,
      u1: 0.386,
      v1: 0.818,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_dogleg_a',
      u0: 0.421,
      v0: 0.831,
      u1: 0.448,
      v1: 0.826,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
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
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_south_dockland',
      u0: 0.416,
      v0: 0.892,
      u1: 0.408,
      v1: 0.874,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_inner_north',
      u0: 0.514,
      v0: 0.770,
      u1: 0.546,
      v1: 0.760,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_sw_outer_dock',
      u0: 0.1739,
      v0: 0.7708,
      u1: 0.1849,
      v1: 0.7798,
      widthMeters: 2.8,
      deckY: 0.62,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
  ];

  // ===========================================================================
  // 5. CITY GATES, ESTATE GATES & SACRED TORII PORTALS (16 GATES)
  // ===========================================================================
  static const List<TsumaGate> gates = [
    // Major Fortified City Gates (1:1 overlay-verified)
    (
      id: 'gate_of_tsuma_portal',
      kind: TsumaGateKind.cityGate,
      u: 0.172,
      v: 0.548,
      widthMeters: 22.0,
      depthMeters: 8.8,
      heightMeters: 7.6,
      yawRadians: 0.86,
    ),
    (
      id: 'gate_west_inner_lane',
      kind: TsumaGateKind.estateGate,
      u: 0.174,
      v: 0.527,
      widthMeters: 5.8,
      depthMeters: 2.6,
      heightMeters: 4.8,
      yawRadians: -0.35,
    ),
    (
      id: 'gate_of_horizons_portal',
      kind: TsumaGateKind.cityGate,
      u: 0.6778,
      v: 0.4609,
      widthMeters: 12.0,
      depthMeters: 5.2,
      heightMeters: 8.2,
      yawRadians: 1.34,
    ),
    (
      id: 'gate_of_duels_portal',
      kind: TsumaGateKind.cityGate,
      u: 0.652,
      v: 0.576,
      widthMeters: 12.0,
      depthMeters: 5.0,
      heightMeters: 8.0,
      yawRadians: 1.50,
    ),

    // Walled Compound & Estate Gates (1:1 overlay-verified)
    (
      id: 'gate_magistrate_main',
      kind: TsumaGateKind.estateGate,
      u: 0.209,
      v: 0.452,
      widthMeters: 16.5,
      depthMeters: 7.6,
      heightMeters: 7.4,
      yawRadians: -0.10,
    ),
    (
      id: 'gate_kakita_se',
      kind: TsumaGateKind.estateGate,
      u: 0.343,
      v: 0.535,
      widthMeters: 13.8,
      depthMeters: 8.4,
      heightMeters: 7.4,
      yawRadians: -0.35,
    ),
    (
      id: 'gate_red_lotus_south',
      kind: TsumaGateKind.estateGate,
      u: 0.264,
      v: 0.567,
      widthMeters: 17.0,
      depthMeters: 6.0,
      heightMeters: 6.2,
      yawRadians: -0.18,
    ),
    (
      id: 'gate_academy_west',
      kind: TsumaGateKind.estateGate,
      u: 0.726,
      v: 0.588,
      widthMeters: 9.5,
      depthMeters: 4.4,
      heightMeters: 6.8,
      yawRadians: 1.38,
    ),
    (
      id: 'gate_academy_south',
      kind: TsumaGateKind.estateGate,
      u: 0.814,
      v: 0.630,
      widthMeters: 9.0,
      depthMeters: 4.2,
      heightMeters: 6.4,
      yawRadians: 0.08,
    ),
    (
      id: 'gate_se_docks_arch',
      kind: TsumaGateKind.estateGate,
      u: 0.636,
      v: 0.774,
      widthMeters: 8.2,
      depthMeters: 3.8,
      heightMeters: 5.8,
      yawRadians: -0.35,
    ),

    // Sacred Torii Colonnade to Temple to Amaterasu (7 tightly spaced 14.4m
    // torii: #1 in front of stairs on Level 0, #2-#7 ascending staircase)
    (
      id: 'torii_amaterasu_1',
      kind: TsumaGateKind.torii,
      u: 0.3199,
      v: 0.4397,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_2',
      kind: TsumaGateKind.torii,
      u: 0.3258,
      v: 0.4349,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_3',
      kind: TsumaGateKind.torii,
      u: 0.3317,
      v: 0.4302,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_4',
      kind: TsumaGateKind.torii,
      u: 0.3377,
      v: 0.4254,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_5',
      kind: TsumaGateKind.torii,
      u: 0.3436,
      v: 0.4207,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_6',
      kind: TsumaGateKind.torii,
      u: 0.3496,
      v: 0.4159,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_7',
      kind: TsumaGateKind.torii,
      u: 0.3555,
      v: 0.4111,
      widthMeters: 14.4,
      depthMeters: 2.93,
      heightMeters: 13.95,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_east',
      kind: TsumaGateKind.torii,
      u: 0.4361,
      v: 0.3724,
      widthMeters: 6.0,
      depthMeters: 1.4,
      heightMeters: 5.8,
      yawRadians: 0.9634,
    ),
    // Shrine to the Fortunes Bridge Torii
    (
      id: 'torii_shrine_fortunes',
      kind: TsumaGateKind.torii,
      u: 0.544,
      v: 0.468,
      widthMeters: 5.8,
      depthMeters: 1.3,
      heightMeters: 5.6,
      yawRadians: 1.32,
    ),
    // North Harbor Waterfront Torii (`grid_05`)
    (
      id: 'torii_north_harbor',
      kind: TsumaGateKind.torii,
      u: 0.3737,
      v: 0.8050,
      widthMeters: 5.8,
      depthMeters: 1.2,
      heightMeters: 5.2,
      yawRadians: 0.394,
    ),
  ];

  // ===========================================================================
  // 6. COMPOUND PERIMETER WALLS & STONE RETAINING WALLS
  // ===========================================================================
  static const List<TsumaWallRun> walls = [
    // Town Magistrate's Estate West Garden Wall (zoom_magistrate_kakita)
    (
      id: 'wall_magistrate_west_garden',
      heightMeters: 3.2,
      thicknessMeters: 1.1,
      isStoneSeawall: false,
      pointsUV: [
        (0.168, 0.463),
        (0.141, 0.466),
        (0.137, 0.422),
        (0.156, 0.408),
      ],
    ),
    // Kakita Estate North & East Garden Wall (breaks cleanly at SE Gate)
    (
      id: 'wall_kakita_north_wall',
      heightMeters: 3.0,
      thicknessMeters: 1.0,
      isStoneSeawall: false,
      pointsUV: [(0.266, 0.484), (0.282, 0.482)],
    ),
    (
      id: 'wall_kakita_east_wall',
      heightMeters: 3.0,
      thicknessMeters: 1.0,
      isStoneSeawall: false,
      pointsUV: [(0.316, 0.474), (0.328, 0.472)],
    ),

    // Temple to Amaterasu Terraced Sanctuary Fortress Wall (`grid_04`)
    (
      id: 'wall_amaterasu_south_bastion',
      heightMeters: 4.2,
      thicknessMeters: 2.8,
      isStoneSeawall: false,
      pointsUV: [
        (0.3568, 0.4258),
        (0.3869, 0.4755),
        (0.4621, 0.4153),
        (0.4166, 0.3401),
      ],
    ),
    (
      id: 'wall_amaterasu_west_bastion',
      heightMeters: 4.2,
      thicknessMeters: 2.8,
      isStoneSeawall: false,
      pointsUV: [(0.3184, 0.3622), (0.3797, 0.3132)],
    ),

    // Kakita Dueling Academy Perimeter & South Terrace Wall (`grid_06`,
    // `grid_07`)
    (
      id: 'wall_academy_west_south',
      heightMeters: 3.5,
      thicknessMeters: 1.2,
      isStoneSeawall: false,
      pointsUV: [
        (0.712, 0.642),
        (0.708, 0.672),
        (0.730, 0.715),
        (0.928, 0.704),
        (0.930, 0.612),
      ],
    ),
    (
      id: 'wall_academy_north_east',
      heightMeters: 3.5,
      thicknessMeters: 1.2,
      isStoneSeawall: false,
      pointsUV: [
        (0.738, 0.556),
        (0.868, 0.537),
        (0.928, 0.546),
        (0.930, 0.598),
      ],
    ),

    // Waterfront Stone Quay Retaining Walls (Harbor & East Inner Basin)
    (
      id: 'seawall_pagoda_peninsula',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [
        (0.246, 0.866),
        (0.292, 0.864),
        (0.334, 0.856),
        (0.352, 0.848),
      ],
    ),
    (
      id: 'seawall_north_harbor_quay',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [
        (0.332, 0.796),
        (0.366, 0.804),
        (0.412, 0.826),
        (0.448, 0.820),
      ],
    ),
    (
      id: 'seawall_east_inner_wharf',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [(0.506, 0.768), (0.548, 0.744), (0.578, 0.718)],
    ),
  ];

  // ===========================================================================
  // 7. SCALE-REFERENCE RIVER & HARBOR BOATS
  // ===========================================================================
  static const List<TsumaBoat> boats = [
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

  // ===========================================================================
  // SPATIAL QUERIES FOR TERRAIN SHADER & FLORA EXCLUSION
  // ===========================================================================

  static final List<(bool, List<Vector3>)> _worldRoads = [
    for (final r in roads)
      (
        r.pavedStone,
        [
          for (final p in r.pointsUV)
            Vector3(
              TsumaTerrain.mapUToX(p.$1),
              p.$3,
              TsumaTerrain.mapVToZ(p.$2),
            ),
        ],
      ),
  ];

  static final List<
    ({double cx, double cz, double rx, double rz, double c, double s})
  >
  _worldPlazas = [
    for (final p in plazas)
      (
        cx: TsumaTerrain.mapUToX(p.u),
        cz: TsumaTerrain.mapVToZ(p.v),
        rx: p.radiusXMeters,
        rz: p.radiusZMeters,
        c: math.cos(p.yawRadians),
        s: math.sin(p.yawRadians),
      ),
  ];

  static final List<
    ({double cx, double cz, double hw, double hd, double c, double s})
  >
  _worldFoundations = [
    for (final f in foundations)
      (
        cx: TsumaTerrain.mapUToX(f.u),
        cz: TsumaTerrain.mapVToZ(f.v),
        hw: f.widthMeters * 0.5 + 2.2,
        hd: f.depthMeters * 0.5 + 2.2,
        c: math.cos(f.yawRadians),
        s: math.sin(f.yawRadians),
      ),
  ];

  static final List<({double halfClearance, List<Vector2> pts})> _worldWalls = [
    for (final w in walls)
      (
        halfClearance:
            (w.id == 'wall_academy_west_south' ||
                w.id == 'wall_academy_north_east')
            ? 2.4
            : 1.3,
        pts: [
          for (final p in w.pointsUV)
            Vector2(TsumaTerrain.mapUToX(p.$1), TsumaTerrain.mapVToZ(p.$2)),
        ],
      ),
  ];

  static double _smoothstep(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  /// Samples the baked Edo road (`roadFactor` in `[0, 1]`) and stone-paved
  /// plaza (`stoneFactor` in `[0, 1]`) masks at world `(x, z)` for vertex
  /// encoding into [TsumaTerrain].
  static ({double roadFactor, double stoneFactor}) sampleRoadAndPlazaMask(
    double x,
    double z,
  ) {
    var road = 0.0;
    var stone = 0.0;

    for (final r in _worldRoads) {
      final pts = r.$2;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.x - a.x;
        final abz = b.z - a.z;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.x) * abx + (z - a.z) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.x + abx * t);
        final dz = z - (a.z + abz * t);
        final dist = math.sqrt(dx * dx + dz * dz);
        final hw = a.y + (b.y - a.y) * t;
        if (dist < hw + 2.8) {
          final w = 1.0 - _smoothstep(hw - 0.8, hw + 2.6, dist);
          if (w > road) road = w;
          if (r.$1 && w > stone) stone = w;
        }
      }
    }

    for (final p in _worldPlazas) {
      final dx = x - p.cx;
      final dz = z - p.cz;
      final lx = dx * p.c - dz * p.s;
      final lz = dx * p.s + dz * p.c;
      final norm = math.sqrt(
        (lx * lx) / (p.rx * p.rx) + (lz * lz) / (p.rz * p.rz),
      );
      if (norm < 1.25) {
        final w = 1.0 - _smoothstep(0.78, 1.22, norm);
        if (w > road) road = w;
        if (w > stone) stone = w;
      }
    }

    // Broad packed-earth urban floor inside Tsuma's dense built-up blocks
    // (leaves outer meadows, riverbanks, hillsides, and Magistrate's west
    // garden lush green, while streets & alleys between houses read as warm
    // Edo packed earth matching Beginner_Game_Map_Tsuma.png).
    final u = TsumaTerrain.xToMapU(x);
    final v = TsumaTerrain.zToMapV(z);
    final inWestTown =
        _smoothstep(0.136, 0.150, u) *
        (1.0 - _smoothstep(0.340, 0.360, u)) *
        _smoothstep(0.456, 0.470, v) *
        (1.0 - _smoothstep(0.735, 0.765, v));
    final inMagistrateCourt =
        _smoothstep(0.166, 0.178, u) *
        (1.0 - _smoothstep(0.296, 0.312, u)) *
        _smoothstep(0.382, 0.396, v) *
        (1.0 - _smoothstep(0.464, 0.476, v));
    final inCentralTown =
        _smoothstep(0.340, 0.365, u) *
        (1.0 - _smoothstep(0.652, 0.672, u)) *
        _smoothstep(0.498, 0.520, v) *
        (1.0 - _smoothstep(0.805, 0.830, v));
    final inSeDocksTown =
        _smoothstep(0.485, 0.510, u) *
        (1.0 - _smoothstep(0.700, 0.725, u)) *
        _smoothstep(0.735, 0.760, v) *
        (1.0 - _smoothstep(0.875, 0.905, v));
    final townFloor = math.max(
      math.max(inWestTown, inMagistrateCourt),
      math.max(inCentralTown * 0.90, inSeDocksTown * 0.86),
    );
    if (townFloor * 0.88 > road) {
      road = townFloor * 0.88;
    }

    return (roadFactor: road, stoneFactor: stone);
  }

  /// Returns `true` if world `(x, z)` sits inside any planned building
  /// foundation, gate footprint, or active road surface so natural Tripo trees
  /// never clip through architecture or block streets.
  static bool isBlockedForFlora(double x, double z) {
    if (TsumaAmaterasuLayout.isInsideAmaterasuCompound(x, z)) {
      return true;
    }
    for (final f in _worldFoundations) {
      final dx = x - f.cx;
      final dz = z - f.cz;
      final lx = (dx * f.c - dz * f.s).abs();
      final lz = (dx * f.s + dz * f.c).abs();
      if (lx <= f.hw && lz <= f.hd) {
        return true;
      }
    }
    for (final r in _worldRoads) {
      final pts = r.$2;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.x - a.x;
        final abz = b.z - a.z;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.x) * abx + (z - a.z) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.x + abx * t);
        final dz = z - (a.z + abz * t);
        final hw = a.y + (b.y - a.y) * t;
        if (dx * dx + dz * dz < (hw + 1.2) * (hw + 1.2)) {
          return true;
        }
      }
    }
    for (final w in _worldWalls) {
      final pts = w.pts;
      final clearSq = w.halfClearance * w.halfClearance;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.x - a.x;
        final abz = b.y - a.y;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.x) * abx + (z - a.y) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.x + abx * t);
        final dz = z - (a.y + abz * t);
        if (dx * dx + dz * dz < clearSq) {
          return true;
        }
      }
    }
    return false;
  }

  // ===========================================================================
  // 3D CITY PLAN GEOMETRY BUILDER (ZERO COPLANAR OVERLAPS)
  // ===========================================================================

  static PhysicallyBasedMaterial _matte(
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
    Vector4? color,
    bool includeBottom = true,
  }) {
    final vcol = color ?? Vector4(1, 1, 1, 1);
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
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final i0 = builder.addVertex(a);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final i1 = builder.addVertex(b);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final i2 = builder.addVertex(c);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final i3 = builder.addVertex(d);
      builder
        ..addTriangle(i0, i1, i2)
        ..addTriangle(i0, i2, i3);
    }

    addQuad(t0, t3, t2, t1);
    if (includeBottom) {
      addQuad(b3, b0, b1, b2);
    }
    addQuad(b0, t0, t1, b1);
    addQuad(b2, t2, t3, b3);
    addQuad(b3, t3, t0, b0);
    addQuad(b1, t1, t2, b2);
  }

  static void _addOctagonPlinth(
    GeometryBuilder builder, {
    required double cx,
    required double baseY,
    required double cz,
    required double radius,
    required double height,
    int sides = 10,
    Vector4? color,
    bool includeBottom = true,
  }) {
    final vcol = color ?? Vector4(1, 1, 1, 1);
    final topY = baseY + height;
    final topCenterIdx = (() {
      builder
        ..normal(Vector3(0, 1, 0))
        ..color(vcol)
        ..texCoord(Vector2.zero());
      return builder.addVertex(Vector3(cx, topY, cz));
    })();
    final botCenterIdx = includeBottom
        ? (() {
            builder
              ..normal(Vector3(0, -1, 0))
              ..color(vcol)
              ..texCoord(Vector2.zero());
            return builder.addVertex(Vector3(cx, baseY, cz));
          })()
        : -1;

    final topRing = <int>[];
    final botRing = <int>[];
    final topPts = <Vector3>[];
    final botPts = <Vector3>[];
    for (var i = 0; i < sides; i++) {
      final a = (i / sides) * math.pi * 2.0;
      final px = cx + math.cos(a) * radius;
      final pz = cz + math.sin(a) * radius;
      topPts.add(Vector3(px, topY, pz));
      botPts.add(Vector3(px, baseY, pz));
      builder
        ..normal(Vector3(0, 1, 0))
        ..color(vcol)
        ..texCoord(Vector2.zero());
      topRing.add(builder.addVertex(topPts.last));
      if (includeBottom) {
        builder
          ..normal(Vector3(0, -1, 0))
          ..color(vcol)
          ..texCoord(Vector2.zero());
        botRing.add(builder.addVertex(botPts.last));
      }
    }

    for (var i = 0; i < sides; i++) {
      final next = (i + 1) % sides;
      builder.addTriangle(topCenterIdx, topRing[next], topRing[i]);
      if (includeBottom) {
        builder.addTriangle(botCenterIdx, botRing[i], botRing[next]);
      }

      final p0 = botPts[i];
      final p1 = topPts[i];
      final p2 = topPts[next];
      final p3 = botPts[next];
      final n = (p1 - p0).cross(p3 - p0).normalized();
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final s0 = builder.addVertex(p0);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final s1 = builder.addVertex(p1);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final s2 = builder.addVertex(p2);
      builder
        ..normal(n)
        ..color(vcol)
        ..texCoord(Vector2.zero());
      final s3 = builder.addVertex(p3);
      builder
        ..addTriangle(s0, s1, s2)
        ..addTriangle(s0, s2, s3);
    }
  }

  /// Builds Tsuma's full city master-plan node hierarchy:
  /// - Clean low stone foundations for every district (color-coded by house /
  ///   landmark / sacred role, with optional whitebox massing when
  ///   [includeWhiteboxMassing] is true),
  /// - All 13 bridges and 7 wooden harbor piers,
  /// - All 16 city gates, compound gates, and vermilion torii portals,
  /// - All compound perimeter walls and waterfront stone seawalls (corner-pier
  ///   joined with zero coplanar overlaps),
  /// - 7 scale-reference river and harbor boats.
  static Node buildCityPlanRootNode(
    double Function(double x, double z) sampleGroundY, {
    bool includeWhiteboxMassing = kShukubaTsumaWhiteboxMassing,
  }) {
    final root = Node(name: 'tsuma_city_plan_root');

    // Unified vertex-colored stone foundation material (zero cross-node depth
    // conflicts between stepped plinth, floor sill, and roof-ridge axis bar!)
    final housePadMat = _matte(1, 1, 1, roughness: 0.88);
    final houseCurbMat = _matte(0.68, 0.65, 0.59);
    final landmarkPadMat = _matte(0.74, 0.72, 0.66, roughness: 0.85);
    final sacredPadMat = _matte(0.72, 0.44, 0.34, roughness: 0.82);

    // Architectural blueprint elements: bridges, piers, gates, walls, boats
    final bridgeDeckMat = _matte(0.64, 0.48, 0.32, roughness: 0.82);
    final bridgeRoofMat = _matte(0.28, 0.35, 0.42, roughness: 0.78);
    final compoundWallMat = _matte(0.86, 0.83, 0.75);
    final wallCopingMat = _matte(0.26, 0.32, 0.38, roughness: 0.78);
    final seawallMat = _matte(0.44, 0.45, 0.44, roughness: 0.92);
    final gateTimberMat = _matte(0.32, 0.22, 0.16, roughness: 0.80);
    final toriiVermilionMat = _matte(0.76, 0.22, 0.16, roughness: 0.68);
    final pondWaterMat = _matte(0.18, 0.42, 0.48, roughness: 0.22);
    final boatHullMat = _matte(0.46, 0.30, 0.18, roughness: 0.76);
    final boatSailMat = _matte(0.95, 0.92, 0.84, roughness: 0.82);
    final whiteboxWallMat = _matte(0.86, 0.83, 0.76, roughness: 0.84);
    final whiteboxRoofMat = _matte(0.40, 0.46, 0.52, roughness: 0.78);

    final housePadBuilder = GeometryBuilder();
    final houseCurbBuilder = GeometryBuilder();
    final landmarkPadBuilder = GeometryBuilder();
    final sacredPadBuilder = GeometryBuilder();
    final bridgeDeckBuilder = GeometryBuilder();
    final bridgeRoofBuilder = GeometryBuilder();
    final compoundWallBuilder = GeometryBuilder();
    final wallCopingBuilder = GeometryBuilder();
    final seawallBuilder = GeometryBuilder();
    final gateTimberBuilder = GeometryBuilder();
    final toriiBuilder = GeometryBuilder();
    final pondBuilder = GeometryBuilder();
    final boatHullBuilder = GeometryBuilder();
    final boatSailBuilder = GeometryBuilder();
    final whiteboxWallBuilder = GeometryBuilder();
    final whiteboxRoofBuilder = GeometryBuilder();

    // -------------------------------------------------------------------------
    // 1. BUILDING FOUNDATIONS (with stepped perimeter curb, zero coplanar)
    // -------------------------------------------------------------------------
    for (var i = 0; i < foundations.length; i++) {
      final f = foundations[i];
      final cx = TsumaTerrain.mapUToX(f.u);
      final cz = TsumaTerrain.mapVToZ(f.v);
      final cosY = math.cos(f.yawRadians);
      final sinY = math.sin(f.yawRadians);
      final hw = f.widthMeters * 0.5;
      final hd = f.depthMeters * 0.5;
      // Sample 5x5 grid across footprint so sloped/domed plots form true
      // stepped ishigaki stone terraces well clear of any terrain triangle.
      var gy = sampleGroundY(cx, cz);
      for (final sx in const [-1.0, -0.5, 0.0, 0.5, 1.0]) {
        for (final sz in const [-1.0, -0.5, 0.0, 0.5, 1.0]) {
          final px = cx + (sx * hw) * cosY + (sz * hd) * sinY;
          final pz = cz - (sx * hw) * sinY + (sz * hd) * cosY;
          final cy = sampleGroundY(px, pz);
          if (cy > gy) gy = cy;
        }
      }
      // Unique deterministic top & bottom elevation stagger prevents any
      // coplanar faces where attached L-wings & annexes meet!
      final padTopOffset = 0.88 + (i % 19) * 0.030;
      final sinkDepth = 4.6 + (i % 11) * 0.11;
      final padHeight = sinkDepth + padTopOffset;

      if (f.kind == TsumaFoundationKind.monument) {
        // Carved stone plaza monument / shrine lantern / well pedestal
        final rad = math.max(f.widthMeters, f.depthMeters) * 0.42;
        _addOctagonPlinth(
          seawallBuilder,
          cx: cx,
          baseY: gy - sinkDepth,
          cz: cz,
          radius: rad + 0.5,
          height: sinkDepth + 0.65,
          sides: 8,
        );
        _addOctagonPlinth(
          landmarkPadBuilder,
          cx: cx,
          baseY: gy + 0.52,
          cz: cz,
          radius: rad * 0.68,
          height: math.max(1.2, f.wallHeightMeters * 0.65),
          sides: 8,
        );
        continue;
      }

      if (f.kind == TsumaFoundationKind.wallConnector) {
        // Low plastered courtyard connector wall linking paired houses
        _addOrientedBox(
          compoundWallBuilder,
          cx: cx,
          baseY: gy - sinkDepth,
          cz: cz,
          width: f.widthMeters,
          height: sinkDepth + 2.6,
          depth: math.min(1.4, f.depthMeters),
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          wallCopingBuilder,
          cx: cx,
          baseY: gy + 2.48,
          cz: cz,
          width: f.widthMeters + 0.3,
          height: 0.36,
          depth: math.min(1.8, f.depthMeters + 0.4),
          yaw: f.yawRadians,
        );
        continue;
      }

      if (f.kind == TsumaFoundationKind.pond) {
        // Stone-rimmed estate koi pond
        _addOrientedBox(
          seawallBuilder,
          cx: cx,
          baseY: gy - sinkDepth,
          cz: cz,
          width: f.widthMeters + 1.2,
          height: sinkDepth + 0.42,
          depth: f.depthMeters + 1.2,
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          pondBuilder,
          cx: cx,
          baseY: gy + 0.30,
          cz: cz,
          width: f.widthMeters - 0.6,
          height: 0.22,
          depth: f.depthMeters - 0.6,
          yaw: f.yawRadians,
        );
        continue;
      }

      if (f.kind == TsumaFoundationKind.skybridge) {
        // Elevated covered timber skybridge spanning an alley between halls
        _addOrientedBox(
          bridgeDeckBuilder,
          cx: cx,
          baseY: gy + 2.6,
          cz: cz,
          width: f.widthMeters,
          height: 0.45,
          depth: f.depthMeters,
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          bridgeRoofBuilder,
          cx: cx,
          baseY: gy + 4.4,
          cz: cz,
          width: f.widthMeters + 0.6,
          height: 0.85,
          depth: f.depthMeters + 0.8,
          yaw: f.yawRadians,
        );
        continue;
      }

      final padColor = switch (f.kind) {
        TsumaFoundationKind.house => Vector4(0.56, 0.54, 0.49, 1),
        TsumaFoundationKind.landmark => Vector4(0.74, 0.72, 0.66, 1),
        TsumaFoundationKind.sacred => Vector4(0.74, 0.46, 0.35, 1),
        _ => Vector4(0.56, 0.54, 0.49, 1),
      };
      final sillColor = Vector4(0.70, 0.67, 0.61, 1);
      final ridgeColor = Vector4(0.30, 0.37, 0.44, 1);

      if (f.circular) {
        final rad = math.max(f.widthMeters, f.depthMeters) * 0.5;
        _addOctagonPlinth(
          housePadBuilder,
          cx: cx,
          baseY: gy - sinkDepth,
          cz: cz,
          radius: rad + 0.5,
          height: padHeight,
          sides: 12,
          color: padColor,
        );
        _addOctagonPlinth(
          housePadBuilder,
          cx: cx,
          baseY: gy + padTopOffset,
          cz: cz,
          radius: rad * 0.84,
          height: 0.24,
          sides: 12,
          color: sillColor,
          includeBottom: false,
        );
      } else {
        _addOrientedBox(
          housePadBuilder,
          cx: cx,
          baseY: gy - sinkDepth,
          cz: cz,
          width: f.widthMeters + 0.5,
          height: padHeight,
          depth: f.depthMeters + 0.5,
          yaw: f.yawRadians,
          color: padColor,
        );
        // Inner stepped floor sill & roof-ridge axis marker merged cleanly in
        // one unified vertex-colored mesh (zero cross-node depth conflicts!)
        _addOrientedBox(
          housePadBuilder,
          cx: cx,
          baseY: gy + padTopOffset,
          cz: cz,
          width: math.max(2, f.widthMeters - 0.9),
          height: 0.22,
          depth: math.max(2, f.depthMeters - 0.9),
          yaw: f.yawRadians,
          color: sillColor,
          includeBottom: false,
        );
        _addOrientedBox(
          housePadBuilder,
          cx: cx,
          baseY: gy + padTopOffset + 0.22,
          cz: cz,
          width: math.max(1.8, f.widthMeters - 2.2),
          height: 0.18,
          depth: math.min(1.4, f.depthMeters * 0.24),
          yaw: f.yawRadians,
          color: ridgeColor,
          includeBottom: false,
        );
      }

      // Optional whitebox massing (OFF by default)
      if (includeWhiteboxMassing) {
        final plinthTop = gy + padTopOffset + 0.26;
        if (f.tiers <= 1) {
          _addOrientedBox(
            whiteboxWallBuilder,
            cx: cx,
            baseY: plinthTop,
            cz: cz,
            width: f.widthMeters,
            height: f.wallHeightMeters,
            depth: f.depthMeters,
            yaw: f.yawRadians,
          );
          _addOrientedBox(
            whiteboxRoofBuilder,
            cx: cx,
            baseY: plinthTop + f.wallHeightMeters + 0.04,
            cz: cz,
            width: f.widthMeters + 1.4,
            height: f.roofHeightMeters * 0.5,
            depth: f.depthMeters + 1.4,
            yaw: f.yawRadians,
          );
        } else {
          var cursorY = plinthTop;
          final tierWallH = f.wallHeightMeters / f.tiers;
          final tierRoofH = f.roofHeightMeters / f.tiers;
          for (var t = 0; t < f.tiers; t++) {
            final shrink = 1.0 - t * 0.18;
            final tw = f.widthMeters * shrink;
            final td = f.depthMeters * shrink;
            _addOrientedBox(
              whiteboxWallBuilder,
              cx: cx,
              baseY: cursorY,
              cz: cz,
              width: tw,
              height: tierWallH,
              depth: td,
              yaw: f.yawRadians,
            );
            cursorY += tierWallH + 0.04;
            _addOrientedBox(
              whiteboxRoofBuilder,
              cx: cx,
              baseY: cursorY,
              cz: cz,
              width: tw + 1.6,
              height: tierRoofH,
              depth: td + 1.6,
              yaw: f.yawRadians,
            );
            cursorY += tierRoofH + 0.04;
          }
        }
      }
    }

    // -------------------------------------------------------------------------
    // 2. BRIDGES & WOODEN HARBOR PIERS
    // -------------------------------------------------------------------------
    for (final s in spans) {
      if (replacedSpanIds.contains(s.id)) {
        continue;
      }
      final x0 = TsumaTerrain.mapUToX(s.u0);
      final z0 = TsumaTerrain.mapVToZ(s.v0);
      final x1 = TsumaTerrain.mapUToX(s.u1);
      final z1 = TsumaTerrain.mapVToZ(s.v1);
      final dx = x1 - x0;
      final dz = z1 - z0;
      final len = math.sqrt(dx * dx + dz * dz);
      final cx = (x0 + x1) * 0.5;
      final cz = (z0 + z1) * 0.5;
      final yaw = -math.atan2(dz, dx);

      // Raise bridge decks gently over higher bank elevations
      final bankY = math.max(sampleGroundY(x0, z0), sampleGroundY(x1, z1));
      final deckTopY = s.isBridge ? math.max(s.deckY, bankY + 0.85) : s.deckY;

      _addOrientedBox(
        bridgeDeckBuilder,
        cx: cx,
        baseY: deckTopY - 0.36,
        cz: cz,
        width: len,
        height: 0.36,
        depth: s.widthMeters,
        yaw: yaw,
      );

      // Bridge side parapets / timber railings (distinguishes bridges from
      // piers)
      if (s.isBridge) {
        final railOffset = s.widthMeters * 0.5 - 0.24;
        final nx = -dz / math.max(1e-4, len);
        final nz = dx / math.max(1e-4, len);
        for (final sign in const [-1.0, 1.0]) {
          _addOrientedBox(
            gateTimberBuilder,
            cx: cx + nx * railOffset * sign,
            baseY: deckTopY + 0.03,
            cz: cz + nz * railOffset * sign,
            width: len - 0.4,
            height: 0.92,
            depth: 0.28,
            yaw: yaw,
          );
        }
      }

      // Support pilings / stone piers extending to riverbed (distinct baseY
      // between bridges and harbor piers so bottom faces are never coplanar).
      final postCount = math.max(2, (len / 7.5).round());
      final postBaseY = s.isBridge ? -4.6 : -4.1;
      for (var i = 0; i <= postCount; i++) {
        final t = i / postCount;
        final px = x0 + dx * t;
        final pz = z0 + dz * t;
        _addOrientedBox(
          s.isBridge ? seawallBuilder : bridgeDeckBuilder,
          cx: px,
          baseY: postBaseY,
          cz: pz,
          width: s.isBridge ? 1.1 : 0.45,
          height: deckTopY - postBaseY - 0.40,
          depth: s.widthMeters * (s.isBridge ? 0.88 : 0.78),
          yaw: yaw,
        );
      }

      if (s.covered) {
        _addOrientedBox(
          bridgeRoofBuilder,
          cx: cx,
          baseY: deckTopY + 2.85,
          cz: cz,
          width: len * 0.94,
          height: 1.55,
          depth: s.widthMeters + 1.4,
          yaw: yaw,
        );
      }

      if (s.hasWaterwheel) {
        final nx = -dz / math.max(1e-4, len);
        final nz = dx / math.max(1e-4, len);
        final wheelCx = cx + nx * (s.widthMeters * 0.5 + 1.3);
        final wheelCz = cz + nz * (s.widthMeters * 0.5 + 1.3);
        _addOrientedBox(
          boatHullBuilder,
          cx: wheelCx,
          baseY: -0.6,
          cz: wheelCz,
          width: 4.8,
          height: 4.8,
          depth: 1.2,
          yaw: yaw,
        );
      }
    }

    // -------------------------------------------------------------------------
    // 3. CITY GATES, COMPOUND GATES & SACRED TORII PORTALS
    // -------------------------------------------------------------------------
    for (final g in gates) {
      if (replacedGateIds.contains(g.id)) {
        continue;
      }
      final cx = TsumaTerrain.mapUToX(g.u);
      final cz = TsumaTerrain.mapVToZ(g.v);
      final gy = sampleGroundY(cx, cz);
      final cosY = math.cos(g.yawRadians);
      final sinY = math.sin(g.yawRadians);

      // Twin left/right pillars positioned cleanly outside road passage
      final halfSpan = g.widthMeters * 0.42;
      final pillarW = g.kind == TsumaGateKind.torii ? 0.55 : 1.8;
      final pillarD = g.kind == TsumaGateKind.torii ? 0.55 : g.depthMeters;
      final pillarBuilder = g.kind == TsumaGateKind.torii
          ? toriiBuilder
          : gateTimberBuilder;

      for (final sign in const [-1.0, 1.0]) {
        final px = cx + (halfSpan * sign) * cosY;
        final pz = cz - (halfSpan * sign) * sinY;
        _addOrientedBox(
          pillarBuilder,
          cx: px,
          baseY: gy - 1.2,
          cz: pz,
          width: pillarW,
          height: g.heightMeters + 1.2,
          depth: pillarD,
          yaw: g.yawRadians,
        );
      }

      if (g.kind == TsumaGateKind.torii) {
        // Lower nuki tie-beam + upper curved kasagi lintel
        _addOrientedBox(
          toriiBuilder,
          cx: cx,
          baseY: gy + g.heightMeters - 1.35,
          cz: cz,
          width: g.widthMeters + 1.0,
          height: 0.42,
          depth: 0.48,
          yaw: g.yawRadians,
        );
        _addOrientedBox(
          toriiBuilder,
          cx: cx,
          baseY: gy + g.heightMeters + 0.04,
          cz: cz,
          width: g.widthMeters + 2.2,
          height: 0.58,
          depth: 0.85,
          yaw: g.yawRadians,
        );
      } else {
        // Gatehouse upper watch gallery (kept below pillar top to avoid
        // coplanar top faces) + slate hipped roof crown.
        final lintelBase = gy + g.heightMeters * 0.56;
        final lintelH = g.heightMeters * 0.36;
        _addOrientedBox(
          compoundWallBuilder,
          cx: cx,
          baseY: lintelBase,
          cz: cz,
          width: g.widthMeters + 1.2,
          height: lintelH,
          depth: g.depthMeters * 0.92,
          yaw: g.yawRadians,
        );
        _addOrientedBox(
          bridgeRoofBuilder,
          cx: cx,
          baseY: gy + g.heightMeters + 0.04,
          cz: cz,
          width: g.widthMeters + 3.0,
          height: g.kind == TsumaGateKind.cityGate ? 2.1 : 1.5,
          depth: g.depthMeters + 2.2,
          yaw: g.yawRadians,
        );
      }
    }

    // -------------------------------------------------------------------------
    // 4. COMPOUND PERIMETER WALLS & SEAWALLS (Corner-pier joined: 0 overlap!)
    // -------------------------------------------------------------------------
    for (final w in walls) {
      if (replacedWallRunIds.contains(w.id)) {
        continue;
      }
      final pts = [
        for (final p in w.pointsUV)
          Vector2(TsumaTerrain.mapUToX(p.$1), TsumaTerrain.mapVToZ(p.$2)),
      ];
      final bodyBuilder = w.isStoneSeawall
          ? seawallBuilder
          : compoundWallBuilder;
      final pierExtra = w.isStoneSeawall ? 0.18 : 0.32;

      // Corner / endpoint masonry piers (taller, wider, and deeper base than
      // wall segments so neither top nor bottom faces are ever coplanar).
      for (final p in pts) {
        final gy = sampleGroundY(p.x, p.y);
        _addOrientedBox(
          w.isStoneSeawall ? seawallBuilder : wallCopingBuilder,
          cx: p.x,
          baseY: gy - 2.1,
          cz: p.y,
          width: w.thicknessMeters + 0.36,
          height: w.heightMeters + 2.1 + pierExtra,
          depth: w.thicknessMeters + 0.36,
          yaw: 0,
        );
      }

      // Trimmed wall segments between piers (never share coplanar faces!)
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final dx = b.x - a.x;
        final dz = b.y - a.y;
        final len = math.sqrt(dx * dx + dz * dz);
        final trim = w.thicknessMeters + 0.45;
        if (len <= trim + 0.8) continue;

        final yaw = -math.atan2(dz, dx);
        final segCount = math.max(1, (len / 14.0).round());
        const subGap = 0.08;
        final usableLen = len - trim;
        final subLen = usableLen / segCount;

        for (var s = 0; s < segCount; s++) {
          final t0 = (trim * 0.5 + s * subLen + subGap * 0.5) / len;
          final t1 = (trim * 0.5 + (s + 1) * subLen - subGap * 0.5) / len;
          final tm = (t0 + t1) * 0.5;
          final mx = a.x + dx * tm;
          final mz = a.y + dz * tm;
          final gy = sampleGroundY(mx, mz);
          final actualLen = (t1 - t0) * len;
          if (actualLen <= 0.4) continue;

          _addOrientedBox(
            bodyBuilder,
            cx: mx,
            baseY: gy - 1.6,
            cz: mz,
            width: actualLen,
            height: w.heightMeters + 1.6,
            depth: w.thicknessMeters,
            yaw: yaw,
          );
          if (!w.isStoneSeawall) {
            _addOrientedBox(
              wallCopingBuilder,
              cx: mx,
              baseY: gy + w.heightMeters + 0.03,
              cz: mz,
              width: actualLen - 0.04,
              height: 0.34,
              depth: w.thicknessMeters + 0.42,
              yaw: yaw,
            );
          }
        }
      }
    }

    // -------------------------------------------------------------------------
    // 5. SCALE-REFERENCE BOATS
    // -------------------------------------------------------------------------
    for (final boat in boats) {
      if (replacedBoatIds.contains(boat.id)) {
        continue;
      }
      final bx = TsumaTerrain.mapUToX(boat.u);
      final bz = TsumaTerrain.mapVToZ(boat.v);

      _addOrientedBox(
        boatHullBuilder,
        cx: bx,
        baseY: -0.35,
        cz: bz,
        width: boat.lengthMeters * 0.72,
        height: 1.05,
        depth: boat.beamMeters,
        yaw: boat.yawRadians,
      );
      final cosY = math.cos(boat.yawRadians);
      final sinY = math.sin(boat.yawRadians);
      final endOff = boat.lengthMeters * 0.44;
      for (final sign in const [-1.0, 1.0]) {
        _addOrientedBox(
          boatHullBuilder,
          cx: bx + endOff * sign * cosY,
          baseY: -0.25,
          cz: bz - endOff * sign * sinY,
          width: boat.lengthMeters * 0.16,
          height: 1.15,
          depth: boat.beamMeters * 0.54,
          yaw: boat.yawRadians,
        );
      }

      if (boat.hasCabin) {
        _addOrientedBox(
          bridgeDeckBuilder,
          cx: bx,
          baseY: 0.74,
          cz: bz,
          width: boat.lengthMeters * 0.52,
          height: 1.9,
          depth: boat.beamMeters * 0.80,
          yaw: boat.yawRadians,
        );
        _addOrientedBox(
          bridgeRoofBuilder,
          cx: bx,
          baseY: 2.68,
          cz: bz,
          width: boat.lengthMeters * 0.58,
          height: 0.72,
          depth: boat.beamMeters * 0.96,
          yaw: boat.yawRadians,
        );
      } else if (boat.sailHeightMeters > 0) {
        _addOrientedBox(
          bridgeDeckBuilder,
          cx: bx,
          baseY: 0.74,
          cz: bz,
          width: 0.24,
          height: boat.sailHeightMeters,
          depth: 0.24,
          yaw: boat.yawRadians,
        );
        _addOrientedBox(
          boatSailBuilder,
          cx: bx + 0.18 * sinY,
          baseY: 1.45,
          cz: bz + 0.18 * cosY,
          width: boat.lengthMeters * 0.34,
          height: boat.sailHeightMeters * 0.72,
          depth: 0.14,
          yaw: boat.yawRadians + 0.28,
        );
      }
    }

    _appendAmaterasuFoundationalLayout(housePadBuilder);

    // Mount all built mesh buckets cleanly
    void addBucket(String name, GeometryBuilder builder, Material mat) {
      if (builder.vertexCount == 0) return;
      root.add(Node(name: name, mesh: Mesh(builder.build(), mat)));
    }

    addBucket('tsuma_plan_house_foundations', housePadBuilder, housePadMat);
    addBucket('tsuma_plan_foundation_curbs', houseCurbBuilder, houseCurbMat);
    addBucket(
      'tsuma_plan_landmark_foundations',
      landmarkPadBuilder,
      landmarkPadMat,
    );
    addBucket('tsuma_plan_sacred_foundations', sacredPadBuilder, sacredPadMat);
    addBucket('tsuma_plan_bridges_and_piers', bridgeDeckBuilder, bridgeDeckMat);
    addBucket('tsuma_plan_bridge_gate_roofs', bridgeRoofBuilder, bridgeRoofMat);
    addBucket(
      'tsuma_plan_compound_walls',
      compoundWallBuilder,
      compoundWallMat,
    );
    addBucket('tsuma_plan_wall_copings', wallCopingBuilder, wallCopingMat);
    addBucket('tsuma_plan_seawalls', seawallBuilder, seawallMat);
    addBucket('tsuma_plan_gate_timbers', gateTimberBuilder, gateTimberMat);
    addBucket('tsuma_plan_torii_gates', toriiBuilder, toriiVermilionMat);
    addBucket('tsuma_plan_estate_ponds', pondBuilder, pondWaterMat);
    addBucket('tsuma_plan_boats_hulls', boatHullBuilder, boatHullMat);
    addBucket('tsuma_plan_boats_sails', boatSailBuilder, boatSailMat);
    addBucket(
      'tsuma_plan_whitebox_walls',
      whiteboxWallBuilder,
      whiteboxWallMat,
    );
    addBucket(
      'tsuma_plan_whitebox_roofs',
      whiteboxRoofBuilder,
      whiteboxRoofMat,
    );

    return markSubtreeShadowStatic(root);
  }

  static void _appendAmaterasuFoundationalLayout(GeometryBuilder builder) {
    void addBoxFR({
      required double fMin,
      required double fMax,
      required double rMin,
      required double rMax,
      required double baseY,
      required double height,
      required Vector4 color,
    }) {
      final c = TsumaAmaterasuLayout.frToXZ(
        (fMin + fMax) * 0.5,
        (rMin + rMax) * 0.5,
      );
      _addOrientedBox(
        builder,
        cx: c.x,
        baseY: baseY,
        cz: c.z,
        width: rMax - rMin,
        height: height,
        depth: fMax - fMin,
        yaw: TsumaAmaterasuLayout.yawForward,
        color: color,
        includeBottom: false,
      );
    }

    Vector3 pt(double f, double y, double r) {
      final xz = TsumaAmaterasuLayout.frToXZ(f, r);
      return Vector3(xz.x, y, xz.z);
    }

    void addQuad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector4 col) {
      final n = (b - a).cross(d - a).normalized();
      for (final v in [a, b, c, d]) {
        builder
          ..normal(n)
          ..color(col)
          ..texCoord(Vector2.zero())
          ..addVertex(v);
      }
      final base = builder.vertexCount - 4;
      builder
        ..addTriangle(base, base + 1, base + 2)
        ..addTriangle(base, base + 2, base + 3);
    }

    void addSlopedBeamFR({
      required double f0,
      required double f1,
      required double r0,
      required double r1,
      required double y0Bot,
      required double y0Top,
      required double y1Bot,
      required double y1Top,
      required Vector4 color,
    }) {
      final b0 = pt(f0, y0Bot, r0);
      final b1 = pt(f0, y0Bot, r1);
      final b2 = pt(f1, y1Bot, r1);
      final b3 = pt(f1, y1Bot, r0);
      final t0 = pt(f0, y0Top, r0);
      final t1 = pt(f0, y0Top, r1);
      final t2 = pt(f1, y1Top, r1);
      final t3 = pt(f1, y1Top, r0);
      addQuad(t0, t3, t2, t1, color);
      addQuad(b0, t0, t1, b1, color);
      addQuad(b2, t2, t3, b3, color);
      addQuad(b3, t3, t0, b0, color);
      addQuad(b1, t1, t2, b2, color);
    }

    void addSlopedBeamNegR({
      required double f0,
      required double f1,
      required double rTop,
      required double rFoot,
      required double yTopBot,
      required double yTopTop,
      required double yFootBot,
      required double yFootTop,
      required Vector4 color,
    }) {
      final b0 = pt(f0, yTopBot, rTop);
      final b1 = pt(f0, yFootBot, rFoot);
      final b2 = pt(f1, yFootBot, rFoot);
      final b3 = pt(f1, yTopBot, rTop);
      final t0 = pt(f0, yTopTop, rTop);
      final t1 = pt(f0, yFootTop, rFoot);
      final t2 = pt(f1, yFootTop, rFoot);
      final t3 = pt(f1, yTopTop, rTop);
      addQuad(t0, t3, t2, t1, color);
      addQuad(b0, t0, t1, b1, color);
      addQuad(b2, t2, t3, b3, color);
      addQuad(b3, t3, t0, b0, color);
      addQuad(b1, t1, t2, b2, color);
    }

    // 1. Level 2 Upper Acropolis inset pale stone plaza deck (top 14.14 m,
    // sitting 8 cm below the 14.22 m 100% Tripo coping perimeter)
    // plus solid stone stair-landing aprons at the 3 staircase openings.
    final plazaCol = Vector4(0.86, 0.84, 0.79, 1);
    addBoxFR(
      fMin: -23.35,
      fMax: 22.35,
      rMin: -18.85,
      rMax: 21.35,
      baseY: 13.94,
      height: 0.20,
      color: plazaCol,
    );
    // Giant Staircase top landing apron (2 cm clear of stair end at -25.50).
    addBoxFR(
      fMin: -25.48,
      fMax: -23.36,
      rMin: -5.85,
      rMax: 5.85,
      baseY: 8.30,
      height: 5.84,
      color: plazaCol,
    );
    // Twin Upper SE Staircase top landing aprons
    // (2 cm clear of stair top at 23.50).
    addBoxFR(
      fMin: -8.52,
      fMax: -3.48,
      rMin: 21.36,
      rMax: 23.48,
      baseY: 8.30,
      height: 5.84,
      color: plazaCol,
    );
    addBoxFR(
      fMin: 10.41,
      fMax: 17.59,
      rMin: 21.36,
      rMax: 23.48,
      baseY: 8.30,
      height: 5.84,
      color: plazaCol,
    );

    // 2. 4.91m Small-Space Clearance Walkway Pads between Level 1 SW walls
    // and Level 2 cliff base toes (both SE and NW flanks), clearing the Level 1
    // SW wall plumb back at -31.50 by 6 cm.
    addBoxFR(
      fMin: -31.44,
      fMax: -26.62,
      rMin: 6.3,
      rMax: 26,
      baseY: 8.30,
      height: 0.14,
      color: Vector4(0.82, 0.78, 0.70, 1),
    );
    addBoxFR(
      fMin: -31.44,
      fMax: -26.62,
      rMin: -23.4,
      rMax: -6.3,
      baseY: 8.30,
      height: 0.14,
      color: Vector4(0.82, 0.78, 0.70, 1),
    );

    // 7. Single-Mesh Giant Ceremonial Torii Staircase (Direct Level 0 -> 2).
    const stairSteps = 34;
    const stairSpan =
        TsumaAmaterasuLayout.giantStairEndF -
        TsumaAmaterasuLayout.giantStairStartF;
    const stepLen = stairSpan / stairSteps;
    final treadCol = Vector4(0.88, 0.87, 0.82, 1);
    final curbCol = Vector4(0.66, 0.68, 0.70, 1);

    for (var k = 0; k < stairSteps; k++) {
      final fA = TsumaAmaterasuLayout.giantStairStartF + k * stepLen;
      final fB = TsumaAmaterasuLayout.giantStairStartF + (k + 1) * stepLen;
      final y0 =
          TsumaAmaterasuLayout.giantStairSurfaceY(fA) - (k == 0 ? 0.30 : 0.0);
      final y1 = TsumaAmaterasuLayout.giantStairSurfaceY(fB);
      addQuad(
        pt(fA, y0, -4.6),
        pt(fA, y1, -4.6),
        pt(fA, y1, 4.6),
        pt(fA, y0, 4.6),
        treadCol,
      );
      addQuad(
        pt(fA, y1, -4.6),
        pt(fB, y1, -4.6),
        pt(fB, y1, 4.6),
        pt(fA, y1, 4.6),
        treadCol,
      );
    }
    addSlopedBeamFR(
      f0: TsumaAmaterasuLayout.giantStairStartF,
      f1: TsumaAmaterasuLayout.giantStairEndF,
      r0: -5.85,
      r1: -4.60,
      y0Bot: 2,
      y0Top: 4.35,
      y1Bot: 2,
      y1Top: 14.55,
      color: curbCol,
    );
    addSlopedBeamFR(
      f0: TsumaAmaterasuLayout.giantStairStartF,
      f1: TsumaAmaterasuLayout.giantStairEndF,
      r0: 4.60,
      r1: 5.85,
      y0Bot: 2,
      y0Top: 4.35,
      y1Bot: 2,
      y1Top: 14.55,
      color: curbCol,
    );

    // 8. Single-Mesh Twin Upper Staircases on Upper Stonework #2 (L1 -> L2).
    void addUpperStairInNegR({
      required double fCenter,
      required double treadWidth,
      required double curbWidth,
      required double rFoot,
      required double rTop,
    }) {
      const upperSteps = 16;
      final rSpan = rFoot - rTop;
      final dr = rSpan / upperSteps;
      const dy = (14.02 - 8.40) / upperSteps;
      final halfW = treadWidth * 0.5;
      final fMin = fCenter - halfW;
      final fMax = fCenter + halfW;

      for (var k = 0; k < upperSteps; k++) {
        final r0 = rFoot - k * dr;
        final r1 = rFoot - (k + 1) * dr;
        final y0 = 8.40 + k * dy - (k == 0 ? 0.30 : 0.0);
        final y1 = 8.40 + (k + 1) * dy;
        addQuad(
          pt(fMin, y0, r0),
          pt(fMin, y1, r0),
          pt(fMax, y1, r0),
          pt(fMax, y0, r0),
          treadCol,
        );
        addQuad(
          pt(fMin, y1, r1),
          pt(fMax, y1, r1),
          pt(fMax, y1, r0),
          pt(fMin, y1, r0),
          treadCol,
        );
      }

      addSlopedBeamNegR(
        f0: fMin - curbWidth,
        f1: fMin,
        rTop: rTop,
        rFoot: rFoot,
        yTopBot: 8,
        yTopTop: 14.50,
        yFootBot: 8,
        yFootTop: 8.88,
        color: curbCol,
      );
      addSlopedBeamNegR(
        f0: fMax,
        f1: fMax + curbWidth,
        rTop: rTop,
        rFoot: rFoot,
        yTopBot: 8,
        yTopTop: 14.50,
        yFootBot: 8,
        yFootTop: 8.88,
        color: curbCol,
      );
    }

    addUpperStairInNegR(
      fCenter: -6,
      treadWidth: 4,
      curbWidth: 0.55,
      rFoot: 30.5,
      rTop: 23.5,
    );
    addUpperStairInNegR(
      fCenter: 14,
      treadWidth: 6,
      curbWidth: 0.62,
      rFoot: 31.2,
      rTop: 23.5,
    );
  }
}
