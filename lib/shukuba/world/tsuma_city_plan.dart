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

  /// Wide-pillar Group G05 Torii for Temple to Amaterasu T1–T7 approach.
  static const String toriiAmaterasuWideAssetPath =
      'assets/models/tsuma_032_torii_amaterasu_wide.glb';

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

  /// Double-battered freestanding outer compound shikkui wall kit (visible
  /// inside `C1/C2/C3/C4` from Ground Level `L0` as well as outside).
  static const String shikkuiFreestandingAAssetPath =
      'assets/models/tsuma_shikkui_freestanding_a.glb';
  static const String shikkuiFreestandingBAssetPath =
      'assets/models/tsuma_shikkui_freestanding_b.glb';
  static const String shikkuiFreestandingCornerAssetPath =
      'assets/models/tsuma_shikkui_freestanding_corner.glb';

  /// Sculpted Group G08 Amaterasu temple wall-top defensive architecture kit.
  static const String amaterasuW101GalleryStraightAssetPath =
      'assets/models/tsuma_w1_01_gallery_straight.glb';
  static const String amaterasuW102GalleryDoorwayAssetPath =
      'assets/models/tsuma_w1_02_gallery_doorway.glb';
  static const String amaterasuW103GalleryCornerAssetPath =
      'assets/models/tsuma_w1_03_gallery_corner.glb';
  static const String amaterasuW104GalleryEndcapAssetPath =
      'assets/models/tsuma_w1_04_gallery_endcap.glb';
  static const String amaterasuW105SwGatehouseAssetPath =
      'assets/models/tsuma_w1_05_sw_gatehouse.glb';
  static const String amaterasuW106NwMidGateAssetPath =
      'assets/models/tsuma_w1_06_nw_mid_gate.glb';
  static const String amaterasuW107NwBelfryGateAssetPath =
      'assets/models/tsuma_w1_07_nw_belfry_gate.glb';
  static const String amaterasuW107NwBelfry3PieceAssetPath =
      'assets/models/tsuma_w1_07_nw_belfry_3piece.glb';
  static const String amaterasuW108EastPortalGateAssetPath =
      'assets/models/tsuma_w1_08_east_portal_gate.glb';
  static const String amaterasuW109SeKeepAssetPath =
      'assets/models/tsuma_w1_09_se_keep.glb';
  static const String amaterasuW110ForecourtWallAssetPath =
      'assets/models/tsuma_w1_10_forecourt_wall.glb';
  static const String amaterasuW110ForecourtCornerAssetPath =
      'assets/models/tsuma_w1_10_forecourt_corner.glb';
  static const String amaterasuW201ParapetStraightAssetPath =
      'assets/models/tsuma_w2_01_parapet_straight.glb';
  static const String amaterasuW202ParapetCornerAssetPath =
      'assets/models/tsuma_w2_02_parapet_corner.glb';
  static const String amaterasuW203ParapetEndpierAssetPath =
      'assets/models/tsuma_w2_03_parapet_endpier.glb';
  static const String amaterasuW204CornerTurretAssetPath =
      'assets/models/tsuma_w2_04_corner_turret.glb';
  static const String amaterasuW205StairPortalAssetPath =
      'assets/models/tsuma_w2_05_stair_portal.glb';
  static const String amaterasuW206RearCloisterAssetPath =
      'assets/models/tsuma_w2_06_rear_cloister.glb';

  /// Group G08 (`A-16`, `#069`) Temple to Amaterasu Central Sun Rotunda
  /// (4-layer cutaway GLB with `peek_upper_*` and `peek_roof_*` nodes).
  static const String amaterasuSunRotundaAssetPath =
      'assets/models/tsuma_069_amaterasu_sun_rotunda.glb';

  /// Tripo Batch 1 Group G08 Shrine to the Fortunes main sanctuary.
  static const String shrineFortunesSanctuaryAssetPath =
      'assets/models/tsuma_g08_shrine_fortunes_sanctuary.glb';

  /// Tripo Batch 1 Group G08 Shrine to the Fortunes east priest hall.
  static const String shrineEastPriestHallAssetPath =
      'assets/models/tsuma_g08_shrine_east_priest_hall.glb';

  /// Tripo Batch 1 Group G09 Magistrate's Estate corner watchtower.
  static const String magistrateWatchtowerAssetPath =
      'assets/models/tsuma_g09_magistrate_watchtower.glb';

  /// Tripo Batch 1 Group G09 House of the Red Lotus grand central hall.
  static const String redLotusGrandHallAssetPath =
      'assets/models/tsuma_g09_red_lotus_grand_hall.glb';

  /// Tripo Batch 1 Group G09 Town Magistrate's Estate main hall.
  static const String magistrateMainHallAssetPath =
      'assets/models/tsuma_g09_magistrate_main_hall.glb';

  /// Tripo Batch 1 Group G09 Kakita Estate main residence hall.
  static const String kakitaMainHallAssetPath =
      'assets/models/tsuma_g09_kakita_main_hall.glb';

  /// Tripo Batch 1 Group G09 House of the Red Lotus middle return wing.
  static const String redLotusMidReturnAssetPath =
      'assets/models/tsuma_g09_red_lotus_mid_return.glb';

  /// Tripo Batch 1 Group G10 Gate of Duels & outer Amaterasu court hall.
  static const String gateOfDuelsCourtAssetPath =
      'assets/models/tsuma_g10_gate_of_duels_court.glb';

  /// Tripo Batch 1 Group G10 Shrine Quarter lodge & hall.
  static const String shrineQuarterHallAssetPath =
      'assets/models/tsuma_g10_shrine_quarter_hall.glb';

  /// Tripo Batch 1 Group G10 Central Market compact shopfront.
  static const String centralMarketShopAssetPath =
      'assets/models/tsuma_g10_central_market_shop.glb';

  static const ({
    String assetPath,
    double baseW,
    double baseD,
    double baseH,
    bool isUniqueLandmark,
  })
  _gateOfDuelsCourtSpec = (
    assetPath: gateOfDuelsCourtAssetPath,
    baseW: 22.0,
    baseD: 9.3,
    baseH: 8.8,
    isUniqueLandmark: false,
  );

  static const ({
    String assetPath,
    double baseW,
    double baseD,
    double baseH,
    bool isUniqueLandmark,
  })
  _shrineQuarterHallSpec = (
    assetPath: shrineQuarterHallAssetPath,
    baseW: 18.9,
    baseD: 11.2,
    baseH: 8.9,
    isUniqueLandmark: false,
  );

  static const ({
    String assetPath,
    double baseW,
    double baseD,
    double baseH,
    bool isUniqueLandmark,
  })
  _centralMarketShopSpec = (
    assetPath: centralMarketShopAssetPath,
    baseW: 18.9,
    baseD: 10.2,
    baseH: 8.6,
    isUniqueLandmark: false,
  );

  /// Foundation-to-GLB mapping for all 59 Batch 1 normalized buildings.
  static const Map<
    String,
    ({
      String assetPath,
      double baseW,
      double baseD,
      double baseH,
      bool isUniqueLandmark,
    })
  >
  batch1BuildingAssetByFoundationId = {
    'shrine_fortunes_sanctuary': (
      assetPath: shrineFortunesSanctuaryAssetPath,
      baseW: 24.3,
      baseD: 24.3,
      baseH: 22.8,
      isUniqueLandmark: true,
    ),
    'shrine_east_priest_hall': (
      assetPath: shrineEastPriestHallAssetPath,
      baseW: 19.58,
      baseD: 12.2,
      baseH: 11.4,
      isUniqueLandmark: true,
    ),
    'magistrate_watchtower': (
      assetPath: magistrateWatchtowerAssetPath,
      baseW: 12.15,
      baseD: 12.15,
      baseH: 14.2,
      isUniqueLandmark: true,
    ),
    'red_lotus_grand_hall': (
      assetPath: redLotusGrandHallAssetPath,
      baseW: 50.0,
      baseD: 17.2,
      baseH: 16.0,
      isUniqueLandmark: true,
    ),
    'magistrate_main_hall': (
      assetPath: magistrateMainHallAssetPath,
      baseW: 33.08,
      baseD: 13.8,
      baseH: 14.2,
      isUniqueLandmark: true,
    ),
    'kakita_main_hall': (
      assetPath: kakitaMainHallAssetPath,
      baseW: 36.0,
      baseD: 13.2,
      baseH: 13.8,
      isUniqueLandmark: true,
    ),
    'red_lotus_mid_return': (
      assetPath: redLotusMidReturnAssetPath,
      baseW: 17.55,
      baseD: 8.9,
      baseH: 10.6,
      isUniqueLandmark: true,
    ),
    'torii_wing_nw_front': _gateOfDuelsCourtSpec,
    'torii_wing_nw_side': _gateOfDuelsCourtSpec,
    'torii_wing_se_front': _gateOfDuelsCourtSpec,
    'torii_wing_se_side': _gateOfDuelsCourtSpec,
    'temple_amaterasu_north_annex1': _gateOfDuelsCourtSpec,
    'temple_amaterasu_north_annex2': _gateOfDuelsCourtSpec,
    'temple_amaterasu_north_annex3': _gateOfDuelsCourtSpec,
    'temple_amaterasu_ne_village_b1': _gateOfDuelsCourtSpec,
    'temple_amaterasu_ne_village_b2': _gateOfDuelsCourtSpec,
    'temple_amaterasu_ne_village_b3': _gateOfDuelsCourtSpec,
    'temple_amaterasu_ne_village_b4': _gateOfDuelsCourtSpec,
    'temple_amaterasu_ne_village_b5': _gateOfDuelsCourtSpec,
    'temple_amaterasu_east_hall': _gateOfDuelsCourtSpec,
    'temple_amaterasu_se_outer_hall': _gateOfDuelsCourtSpec,
    'ne_docks_warehouse_n': _gateOfDuelsCourtSpec,
    'ne_docks_hut_m': _gateOfDuelsCourtSpec,
    'ne_docks_warehouse_s': _gateOfDuelsCourtSpec,
    'gate_of_duels_west_court_n': _gateOfDuelsCourtSpec,
    'gate_of_duels_west_court_s': _gateOfDuelsCourtSpec,
    'gate_of_duels_flank_n': _gateOfDuelsCourtSpec,
    'gate_of_duels_east_wharf': _gateOfDuelsCourtSpec,
    'gate_of_duels_court_pav': _gateOfDuelsCourtSpec,
    'gate_of_duels_court_diag': _gateOfDuelsCourtSpec,
    'gate_of_duels_west_court_n_copy': _gateOfDuelsCourtSpec,
    'gate_of_duels_west_court_s_copy': _gateOfDuelsCourtSpec,
    'gate_of_duels_court_diag_copy': _gateOfDuelsCourtSpec,
    'shrine_west_approach_hall': _shrineQuarterHallSpec,
    'shrine_moat_watch_w': _shrineQuarterHallSpec,
    'shrine_moat_gate_hut': _shrineQuarterHallSpec,
    'shrine_south_row_1': _shrineQuarterHallSpec,
    'shrine_south_row_2': _shrineQuarterHallSpec,
    'shrine_south_row_3': _shrineQuarterHallSpec,
    'shrine_south_row_4': _shrineQuarterHallSpec,
    'shrine_south_row_5': _shrineQuarterHallSpec,
    'shrine_south_row_6': _shrineQuarterHallSpec,
    'shrine_south_row_7': _shrineQuarterHallSpec,
    'shrine_south_row_8': _shrineQuarterHallSpec,
    'shrine_south_row_9': _shrineQuarterHallSpec,
    'shrine_south_row_10': _shrineQuarterHallSpec,
    'shrine_south_row_11': _shrineQuarterHallSpec,
    'shrine_south_row_12': _shrineQuarterHallSpec,
    'shrine_south_row_3e': _shrineQuarterHallSpec,
    'shrine_south_row_5_diag': _shrineQuarterHallSpec,
    'shrine_south_row_5_nw': _shrineQuarterHallSpec,
    'shrine_south_row_7_hut': _shrineQuarterHallSpec,
    'shrine_south_row_11_copy': _shrineQuarterHallSpec,
    'central_west_row_5': _centralMarketShopSpec,
    'central_west_row_6': _centralMarketShopSpec,
    'canal_east_row_3_copy2': _centralMarketShopSpec,
    'canal_east_row_1_copy': _centralMarketShopSpec,
    'canal_east_row_1_copy2': _centralMarketShopSpec,
    'central_north_row_s1_copy': _centralMarketShopSpec,
  };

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

  /// Procedural foundations replaced by sculpted Group G08 Amaterasu wall-top
  /// gatehouses, watchtowers, cloisters, turrets, and Tripo Batch 1 buildings.
  static const Set<String> replacedFoundationIds = {
    'temple_amaterasu_sun_rotunda',
    'torii_east_gatehouse',
    'temple_amaterasu_nw_mid_gate',
    'temple_amaterasu_sw_gate',
    'temple_amaterasu_nw_gate',
    'temple_amaterasu_west_cloister',
    'temple_east_watchtower',
    'temple_amaterasu_sw_turret',
    'temple_amaterasu_se_turret',
    'temple_amaterasu_nw_stair_turret',
    'shrine_fortunes_sanctuary',
    'shrine_east_priest_hall',
    'magistrate_watchtower',
    'red_lotus_grand_hall',
    'magistrate_main_hall',
    'kakita_main_hall',
    'red_lotus_mid_return',
    'torii_wing_nw_front',
    'torii_wing_nw_side',
    'torii_wing_se_front',
    'torii_wing_se_side',
    'temple_amaterasu_north_annex1',
    'temple_amaterasu_north_annex2',
    'temple_amaterasu_north_annex3',
    'temple_amaterasu_ne_village_b1',
    'temple_amaterasu_ne_village_b2',
    'temple_amaterasu_ne_village_b3',
    'temple_amaterasu_ne_village_b4',
    'temple_amaterasu_ne_village_b5',
    'temple_amaterasu_east_hall',
    'temple_amaterasu_se_outer_hall',
    'ne_docks_warehouse_n',
    'ne_docks_hut_m',
    'ne_docks_warehouse_s',
    'gate_of_duels_west_court_n',
    'gate_of_duels_west_court_s',
    'gate_of_duels_flank_n',
    'gate_of_duels_east_wharf',
    'gate_of_duels_court_pav',
    'gate_of_duels_court_diag',
    'gate_of_duels_west_court_n_copy',
    'gate_of_duels_west_court_s_copy',
    'gate_of_duels_court_diag_copy',
    'shrine_west_approach_hall',
    'shrine_moat_watch_w',
    'shrine_moat_gate_hut',
    'shrine_south_row_1',
    'shrine_south_row_2',
    'shrine_south_row_3',
    'shrine_south_row_4',
    'shrine_south_row_5',
    'shrine_south_row_6',
    'shrine_south_row_7',
    'shrine_south_row_8',
    'shrine_south_row_9',
    'shrine_south_row_10',
    'shrine_south_row_11',
    'shrine_south_row_12',
    'shrine_south_row_3e',
    'shrine_south_row_5_diag',
    'shrine_south_row_5_nw',
    'shrine_south_row_7_hut',
    'shrine_south_row_11_copy',
    'central_west_row_5',
    'central_west_row_6',
    'canal_east_row_3_copy2',
    'canal_east_row_1_copy',
    'canal_east_row_1_copy2',
    'central_north_row_s1_copy',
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
    const ws = TsumaTerrain.worldScale;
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
          scaleX = (spanLen + 1.0 * ws) / 32.60;
          scaleY = 1.25;
          scaleZ = ws;
        case 'bridge_gate_of_horizons':
          assetPath = bridge001AssetPath;
          endSeat = 3.90;
          scaleX = (spanLen + 1.0 * ws) / 32.60;
          scaleY = 0.96 * 1.22;
          scaleZ = 0.92 * ws;
        case 'bridge_gate_of_duels':
          assetPath = bridge001AssetPath;
          endSeat = 3.90;
          scaleX = (spanLen + 1.0 * ws) / 32.60;
          scaleY = 0.95 * 1.22;
          scaleZ = 0.96 * ws;
        case 'bridge_central_arched':
          assetPath = bridge002AssetPath;
          endSeat = 3.12;
          scaleX = (spanLen - 2.6 * ws) / 24.40;
          scaleY = 1.22;
          scaleZ = (s.widthMeters * ws + 0.6 * ws) / 5.80;
          cx -= (dx / spanLen) * 1.2 * ws;
          cz -= (dz / spanLen) * 1.2 * ws;
        case 'bridge_shrine_upper':
        case 'bridge_shrine_lower':
          assetPath = bridge002AssetPath;
          endSeat = 3.12;
          scaleX = (spanLen - 0.4 * ws) / 24.40;
          scaleY = 1.22;
          scaleZ = (s.widthMeters * ws + 0.6 * ws) / 5.80;
        case 'bridge_little_khanbulak':
          assetPath = bridge002AssetPath;
          endSeat = 3.04;
          scaleX = (spanLen - 0.4 * ws) / 24.40;
          scaleY = 1.22;
          scaleZ = (s.widthMeters * ws + 0.6 * ws) / 5.80;
        case 'bridge_east_basin_mid':
          assetPath = bridge008AssetPath;
          endSeat = 3.30;
          scaleX = (spanLen + 1.4 * ws) / 26.80;
          scaleY = 1.22;
          scaleZ = (s.widthMeters * ws + 0.6 * ws) / 5.80;
        case 'bridge_twin_upper':
        case 'bridge_twin_lower':
          assetPath = bridge009AssetPath;
          endSeat = 4.15;
          scaleX = (spanLen + 1.0 * ws) / 25.80;
          scaleY = 1.28;
          scaleZ = (s.widthMeters * ws + 1.0 * ws) / 6.50;
        case 'bridge_central_covered':
          assetPath = bridge011AssetPath;
          endSeat = 3.22;
          scaleX = (spanLen - 0.2 * ws) / 25.80;
          scaleY = 1.28;
          scaleZ = (s.widthMeters * ws + 1.0 * ws) / 6.50;
        case 'bridge_east_covered_arch':
          assetPath = bridge012AssetPath;
          endSeat = 5.95;
          scaleX = (spanLen + 1.2 * ws) / 27.00;
          scaleY = 1.28;
          scaleZ = (s.widthMeters * ws + 0.8 * ws) / 7.00;
        case 'bridge_waterwheel':
          assetPath = bridge013AssetPath;
          endSeat = 5.15;
          scaleX = (spanLen - 3.2 * ws) / 30.50;
          scaleY = 1.28;
          scaleZ = (s.widthMeters * ws + 0.8 * ws) / 7.80;
          cx -= (dx / spanLen) * 5.6 * ws;
          cz -= (dz / spanLen) * 5.6 * ws;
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
    const bastionTrimHalf = 1.25 * ws;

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
          scaleX: ws,
          scaleY: 1,
          scaleZ: ws,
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
        final bayCount = math.max(1, (usableLen / (8.0 * ws)).round());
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
            scaleZ: ws,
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
    const pierWidthScale = 1.20;
    const hubHalf = 1.82 * pierWidthScale;

    void addWharfRun({
      required String id,
      required double x0,
      required double z0,
      required double x1,
      required double z1,
      required int bayCount,
      double deckY = defaultWharfDeckY,
      double widthMeters = 3.2 * pierWidthScale,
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
        scaleX: pierWidthScale,
        scaleY: 1,
        scaleZ: pierWidthScale,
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
    final x14a = bay14.x - bay14.wx * 0.25 * ws;
    final z14a = bay14.z - bay14.wz * 0.25 * ws;
    final x15a = TsumaTerrain.mapUToX(s15.u0);
    final z15a = TsumaTerrain.mapVToZ(s15.v0);
    final x15b = TsumaTerrain.mapUToX(s15.u1);
    final z15b = TsumaTerrain.mapVToZ(s15.v1);
    final dx15 = x15b - x15a;
    final dz15 = z15b - z15a;
    final len15 = math.sqrt(dx15 * dx15 + dz15 * dz15);
    final yaw15 = -math.atan2(dz15, dx15);
    final hub14X = x15a - 0.4 * ws;
    final hub14Z = z15a + 0.6 * ws;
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
      bayCount: 4,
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
    final hub17X = x17a + 0.7 * ws;
    final hub17Z = z17a - 1.2 * ws;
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
      bayCount: 4,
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
      x0: bay17.x - bay17.wx * 0.25 * ws,
      z0: bay17.z - bay17.wz * 0.25 * ws,
      x1: bay17.x + bay17.wx * (dist17 - 1.35 * pierWidthScale),
      z1: bay17.z + bay17.wz * (dist17 - 1.35 * pierWidthScale),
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
      bayCount: 3,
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
      bayCount: 4,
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
      x0: bay20.x - bay20.wx * 0.32 * ws,
      z0: bay20.z - bay20.wz * 0.32 * ws,
      x1:
          bay20.x +
          bay20.wx * (dist20 - 1.35 * pierWidthScale) +
          bay20.ax * 0.18,
      z1:
          bay20.z +
          bay20.wz * (dist20 - 1.35 * pierWidthScale) +
          bay20.az * 0.18,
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

    // #016: North Harbor Torii Skiff Jetty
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
        x: bay16.x + bay16.wx * 2.85 * ws + bay16.ax * 1.2 * ws,
        y: jettyDeckY16 - rusticJettyDeckZ,
        z: bay16.z + bay16.wz * 2.85 * ws + bay16.az * 1.2 * ws,
        yaw: bay16.segYaw,
        scaleX: len16 / 11.6,
        scaleY: 1,
        scaleZ: (s16.widthMeters * pierWidthScale) / 3.1,
      ))
      ..add((
        name: 'tsuma_${s16.id}_stair_apron',
        assetPath: pierWharfSpanAssetPath,
        x: bay16.x + bay16.wx * 0.58 * ws,
        y: jettyDeckY16 - 0.02 - wharfSpanDeckZ,
        z: bay16.z + bay16.wz * 0.58 * ws,
        yaw: bay16.segYaw,
        scaleX: (3.6 * ws) / 8,
        scaleY: 1,
        scaleZ: 1.75 * pierWidthScale / 3.2,
      ));

    // #021: SW Outer River Skiff Jetty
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
      scaleZ: (s21.widthMeters * pierWidthScale) / 3.1,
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
          x: -135.65 * ws,
          z: -195.95 * ws,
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
          x: 32.0 * ws,
          z: -125.0 * ws,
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
    const gs = 1.28;
    for (final gate in gates) {
      if (!replacedGateIds.contains(gate.id)) {
        continue;
      }
      final gx = TsumaTerrain.mapUToX(gate.u);
      final gz = TsumaTerrain.mapVToZ(gate.v);
      final baseX = switch (gate.id) {
        'gate_west_inner_lane' => gx + 0.8 * ws,
        'torii_shrine_fortunes' => gx + 3.2 * ws,
        'gate_academy_west' => gx - 0.5 * ws,
        _ => gx,
      };
      final baseZ = switch (gate.id) {
        'gate_west_inner_lane' => gz + 1.4 * ws,
        'torii_shrine_fortunes' => gz + 2.4 * ws,
        'gate_academy_west' => gz + 2.4 * ws,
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
        'gate_red_lotus_south' => () {
          final c = math.cos(gate.yawRadians);
          final s = math.sin(gate.yawRadians);
          var maxY = gy;
          for (final (lx, lz) in const [
            (-10.8, -4.2),
            (10.8, -4.2),
            (-10.8, 4.2),
            (10.8, 4.2),
            (-10.8, 0.0),
            (10.8, 0.0),
          ]) {
            final wx = baseX + lx * c - lz * s;
            final wz = baseZ + lx * s + lz * c;
            final sy = sampleGroundY(wx, wz);
            if (sy > maxY) maxY = sy;
          }
          return maxY + 0.08;
        }(),
        _ => gy,
      };
      final spec = switch (gate.id) {
        'torii_amaterasu_1' ||
        'torii_amaterasu_2' ||
        'torii_amaterasu_3' ||
        'torii_amaterasu_4' ||
        'torii_amaterasu_5' ||
        'torii_amaterasu_6' ||
        'torii_amaterasu_7' => (
          assetPath: toriiAmaterasuWideAssetPath,
          scaleX: TsumaAmaterasuLayout.toriiWideScaleX,
          scaleY: TsumaAmaterasuLayout.toriiWideScaleY,
          scaleZ: TsumaAmaterasuLayout.toriiWideScaleZ,
        ),
        'torii_amaterasu_east' => (
          assetPath: toriiAmaterasuAssetPath,
          scaleX: (6.0 / 6.4) * ws,
          scaleY: (5.8 / 6.2) * ws,
          scaleZ: ws,
        ),
        'torii_shrine_fortunes' => (
          assetPath: toriiVermilionAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
        ),
        'torii_north_harbor' => (
          assetPath: toriiVermilionAssetPath,
          scaleX: gs,
          scaleY: (5.2 / 5.6) * gs,
          scaleZ: gs,
        ),
        'gate_of_tsuma_portal' => (
          assetPath: gateOfTsumaAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
        ),
        'gate_west_inner_lane' => (
          assetPath: gateKabukimonLaneAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
        ),
        'gate_of_horizons_portal' => (
          assetPath: gateGorgeWatchAssetPath,
          scaleX: gs,
          scaleY: (8.2 / 9.2) * gs,
          scaleZ: (5.2 / 6.0) * gs,
        ),
        'gate_of_duels_portal' => (
          assetPath: gateGorgeWatchAssetPath,
          scaleX: gs,
          scaleY: (8.8 / 9.2) * gs,
          scaleZ: (5.0 / 6.0) * gs,
        ),
        'gate_magistrate_main' => (
          assetPath: gateEstateNagayamonAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
        ),
        'gate_kakita_se' => (
          assetPath: gateEstateNagayamonAssetPath,
          scaleX: (13.8 / 16.5) * gs,
          scaleY: gs,
          scaleZ: 0.96 * gs,
        ),
        'gate_red_lotus_south' => (
          assetPath: gateRedLotusAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
        ),
        'gate_academy_west' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: (4.4 / 5.4) * gs,
        ),
        'gate_academy_south' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: (9.0 / 9.5) * gs,
          scaleY: (6.4 / 6.8) * gs,
          scaleZ: (4.2 / 5.4) * gs,
        ),
        'gate_se_docks_arch' => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: (8.2 / 9.5) * gs,
          scaleY: (5.8 / 6.8) * gs,
          scaleZ: (3.8 / 5.4) * gs,
        ),
        _ => (
          assetPath: gateCompoundYakuimonAssetPath,
          scaleX: gs,
          scaleY: gs,
          scaleZ: gs,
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
    // GROUP G07 + G08: TEMPLE TO AMATERASU (1.35x GRAND 66-PIECE LAYOUT)
    // All outer walls stand freestanding on flat L0 (3.80 m -> 15.95 m) with
    // double-battered white shikkui bases visible inside C1/C2/C3/C4 & outside.
    // Only P1 rises as an elevated inner masonry structure (3.80 m -> 13.00 m).
    // -------------------------------------------------------------------------
    const yawSw = TsumaAmaterasuLayout.yawForward;
    const yawNw = TsumaAmaterasuLayout.yawForward + math.pi * 0.5;
    const yawNe = TsumaAmaterasuLayout.yawForward + math.pi;
    const yawSe = TsumaAmaterasuLayout.yawForward - math.pi * 0.5;
    const l0Y = TsumaAmaterasuLayout.level0Y; // 3.80
    const l2Y = TsumaAmaterasuLayout.level2Y; // 13.00
    const outerTopY = TsumaAmaterasuLayout.outerBaseTopY; // 10.01

    void addModelBaseFR({
      required String id,
      required String assetPath,
      required double baseF,
      required double baseR,
      required double y,
      required double yaw,
      double scaleX = ws,
      double scaleY = ws,
      double scaleZ = ws,
    }) {
      final xz = TsumaAmaterasuLayout.baseFRToXZ(baseF, baseR);
      placements.add((
        name: 'tsuma_amaterasu_$id',
        assetPath: assetPath,
        x: xz.x,
        y: y,
        z: xz.z,
        yaw: yaw,
        scaleX: scaleX,
        scaleY: scaleY,
        scaleZ: scaleZ,
      ));
    }

    void addFreestandingOuterRun({
      required String id,
      required double baseF0,
      required double baseR0,
      required double baseF1,
      required double baseR1,
      required double yaw,
      required List<String> topAssets,
      double topTrimStartBase = 0,
      double topTrimEndBase = 0,
    }) {
      final baseDf = baseF1 - baseF0;
      final baseDr = baseR1 - baseR0;
      final baseSpan = math.sqrt(baseDf * baseDf + baseDr * baseDr);
      final df = baseDf * ws;
      final dr = baseDr * ws;
      final span = math.sqrt(df * df + dr * dr);
      final count = topAssets.length;
      if (count == 0 || span < 0.5) {
        return;
      }
      final dirF = baseSpan > 1e-6 ? baseDf / baseSpan : 0.0;
      final dirR = baseSpan > 1e-6 ? baseDr / baseSpan : 0.0;
      final topF0 = baseF0 + dirF * topTrimStartBase;
      final topR0 = baseR0 + dirR * topTrimStartBase;
      final topF1 = baseF1 - dirF * topTrimEndBase;
      final topR1 = baseR1 - dirR * topTrimEndBase;
      final topDf = topF1 - topF0;
      final topDr = topR1 - topR0;
      final topSpan = math.sqrt(topDf * topDf + topDr * topDr) * ws;

      final subLen = span / count;
      final bayScaleX = math.max(0.1, (subLen - 0.018) / 8.0);
      final topBayScaleX = math.max(0.1, (topSpan / count - 0.018) / 8.0);
      for (var bay = 0; bay < count; bay++) {
        final tm = (bay + 0.5) / count;
        final bf = baseF0 + baseDf * tm;
        final br = baseR0 + baseDr * tm;
        final xz = TsumaAmaterasuLayout.baseFRToXZ(bf, br);
        final topBf = topF0 + topDf * tm;
        final topBr = topR0 + topDr * tm;
        final topXz = TsumaAmaterasuLayout.baseFRToXZ(topBf, topBr);
        placements
          ..add((
            name: 'tsuma_amaterasu_outer_base_${id}_b$bay',
            assetPath: bay.isOdd
                ? shikkuiFreestandingBAssetPath
                : shikkuiFreestandingAAssetPath,
            x: xz.x,
            y: l0Y,
            z: xz.z,
            yaw: yaw,
            scaleX: bayScaleX,
            scaleY: ws,
            scaleZ: ws,
          ))
          ..add((
            name: 'tsuma_amaterasu_w1_${id}_b$bay',
            assetPath: topAssets[bay],
            x: topXz.x,
            y: outerTopY,
            z: topXz.z,
            yaw: yaw,
            scaleX: topBayScaleX,
            scaleY: ws,
            scaleZ: ws,
          ));
      }
    }

    // 1. Enclosed 4-Sided Freestanding Outer Wall Corners & Straight Runs.
    addModelBaseFR(
      id: 'outer_corner_sw_nw',
      assetPath: shikkuiFreestandingCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: TsumaAmaterasuLayout.w1BaseR,
      y: l0Y,
      yaw: yawNw,
    );
    addModelBaseFR(
      id: 'w1_corner_sw_nw',
      assetPath: amaterasuW103GalleryCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: TsumaAmaterasuLayout.w1BaseR,
      y: outerTopY,
      yaw: yawNw,
    );
    addModelBaseFR(
      id: 'outer_corner_nw_ne',
      assetPath: shikkuiFreestandingCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: TsumaAmaterasuLayout.w1BaseR,
      y: l0Y,
      yaw: yawNe,
    );
    addModelBaseFR(
      id: 'w1_corner_nw_ne',
      assetPath: amaterasuW103GalleryCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: TsumaAmaterasuLayout.w1BaseR,
      y: outerTopY,
      yaw: yawNe,
    );
    addModelBaseFR(
      id: 'outer_corner_sw_se',
      assetPath: shikkuiFreestandingCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: TsumaAmaterasuLayout.w3BaseR,
      y: l0Y,
      yaw: yawSw,
    );
    addModelBaseFR(
      id: 'w1_corner_sw_se',
      assetPath: amaterasuW103GalleryCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: TsumaAmaterasuLayout.w3BaseR,
      y: outerTopY,
      yaw: yawSw,
    );
    addModelBaseFR(
      id: 'outer_corner_ne_se',
      assetPath: shikkuiFreestandingCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: TsumaAmaterasuLayout.w3BaseR,
      y: l0Y,
      yaw: yawSe,
    );
    addModelBaseFR(
      id: 'w1_corner_ne_se',
      assetPath: amaterasuW103GalleryCornerAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: TsumaAmaterasuLayout.w3BaseR,
      y: outerTopY,
      yaw: yawSe,
    );

    // W1 NW Outer Wall (split cleanly around G1 3-Piece Corner Belfry).
    addModelBaseFR(
      id: 'w1_nw_belfry_gate',
      assetPath: amaterasuW107NwBelfry3PieceAssetPath,
      baseF: -20,
      baseR: TsumaAmaterasuLayout.w1BaseR,
      y: l0Y,
      yaw: yawNw,
    );
    addFreestandingOuterRun(
      id: 'w1_south',
      baseF0: TsumaAmaterasuLayout.w2LBaseF + 2.52,
      baseR0: TsumaAmaterasuLayout.w1BaseR,
      baseF1: -25.06,
      baseR1: TsumaAmaterasuLayout.w1BaseR,
      yaw: yawNw,
      topTrimStartBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
      ],
    );
    addFreestandingOuterRun(
      id: 'w1_north',
      baseF0: -14.94,
      baseR0: TsumaAmaterasuLayout.w1BaseR,
      baseF1: TsumaAmaterasuLayout.w4BaseF - 2.52,
      baseR1: TsumaAmaterasuLayout.w1BaseR,
      yaw: yawNw,
      topTrimEndBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
      ],
    );

    // W2L SW-NW Outer Wall -> G2 Mid Gatehouse -> Endcap before T4.
    addFreestandingOuterRun(
      id: 'w2l_west',
      baseF0: TsumaAmaterasuLayout.w2LBaseF,
      baseR0: TsumaAmaterasuLayout.w1BaseR + 2.52,
      baseF1: TsumaAmaterasuLayout.w2LBaseF,
      baseR1: -21.52,
      yaw: yawSw,
      topTrimStartBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
      ],
    );
    addModelBaseFR(
      id: 'outer_base_g2_mid_gate',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: -17,
      y: l0Y,
      yaw: yawSw,
      scaleX: (9.0 / 8.0) * ws,
    );
    addModelBaseFR(
      id: 'w1_nw_mid_gate',
      assetPath: amaterasuW106NwMidGateAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: -17,
      y: outerTopY,
      yaw: yawSw,
    );
    addModelBaseFR(
      id: 'outer_base_w2l_endcap',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: -10.46,
      y: l0Y,
      yaw: yawSw,
      scaleX: 0.49 * ws,
    );
    addModelBaseFR(
      id: 'w1_endcap_w2l_stair',
      assetPath: amaterasuW104GalleryEndcapAssetPath,
      baseF: TsumaAmaterasuLayout.w2LBaseF,
      baseR: -10.46,
      y: outerTopY,
      yaw: yawSw,
    );

    // W2R SW-SE Outer Wall: Endcap -> G3 SW Gatehouse (+S4) -> W2R east.
    addModelBaseFR(
      id: 'outer_base_w2r_endcap',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: 10.56,
      y: l0Y,
      yaw: yawSw,
      scaleX: 0.49 * ws,
    );
    addModelBaseFR(
      id: 'w1_endcap_w2r_stair',
      assetPath: amaterasuW104GalleryEndcapAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: 10.56,
      y: outerTopY,
      yaw: yawSw + math.pi,
    );
    addModelBaseFR(
      id: 'outer_base_g3_sw_gate',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: 16.62,
      y: l0Y,
      yaw: yawSw,
      scaleX: (7.9 / 8.0) * ws,
    );
    addModelBaseFR(
      id: 'w1_sw_gatehouse',
      assetPath: amaterasuW105SwGatehouseAssetPath,
      baseF: TsumaAmaterasuLayout.w2RBaseF,
      baseR: 17,
      y: outerTopY,
      yaw: yawSw,
    );
    // S4 Exterior SW Wall Stair (A-04) ascending -R -> +R along outer W2R face.
    addModelBaseFR(
      id: 'w1_sw_exterior_stair_a04',
      assetPath: stairAmaterasuBaseAssetPath,
      baseF: -46.30,
      baseR: 25,
      y: l0Y,
      yaw: yawSe,
      scaleX: (2.70 * ws) / 3.40,
      scaleZ: (10.0 * ws) / 6.40,
    );
    addFreestandingOuterRun(
      id: 'w2r_east',
      baseF0: TsumaAmaterasuLayout.w2RBaseF,
      baseR0: 20.64,
      baseF1: TsumaAmaterasuLayout.w2RBaseF,
      baseR1: TsumaAmaterasuLayout.w3BaseR - 2.52,
      yaw: yawSw,
      topTrimEndBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
      ],
    );

    // W3 SE Outer Wall -> K1 SE Keep before East Corner -> Corner stub.
    addFreestandingOuterRun(
      id: 'w3_south',
      baseF0: TsumaAmaterasuLayout.w2RBaseF + 2.52,
      baseR0: TsumaAmaterasuLayout.w3BaseR,
      baseF1: 17.56,
      baseR1: TsumaAmaterasuLayout.w3BaseR,
      yaw: yawSe,
      topTrimStartBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
      ],
    );
    addModelBaseFR(
      id: 'w1_se_keep',
      assetPath: amaterasuW109SeKeepAssetPath,
      baseF: 23.5,
      baseR: TsumaAmaterasuLayout.w3BaseR,
      y: l0Y,
      yaw: yawSe,
    );
    addFreestandingOuterRun(
      id: 'w3_corner_stub',
      baseF0: 29.44,
      baseR0: TsumaAmaterasuLayout.w3BaseR,
      baseF1: TsumaAmaterasuLayout.w4BaseF - 2.52,
      baseR1: TsumaAmaterasuLayout.w3BaseR,
      yaw: yawSe,
      topTrimEndBase: 0.80,
      topAssets: const [amaterasuW101GalleryStraightAssetPath],
    );

    // W4W -> Centered G4 (open L0 walk-through) -> W4E -> Short Corner W4S.
    addFreestandingOuterRun(
      id: 'w4_west',
      baseF0: TsumaAmaterasuLayout.w4BaseF,
      baseR0: TsumaAmaterasuLayout.w1BaseR + 2.52,
      baseF1: TsumaAmaterasuLayout.w4BaseF,
      baseR1: 4.50,
      yaw: yawNe,
      topTrimStartBase: 0.80,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
      ],
    );
    // Flanking L0 masonry piers leaving rBase in [6.3..11.7] open under G4.
    addModelBaseFR(
      id: 'outer_pier_g4_w',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: 5.40,
      y: l0Y,
      yaw: yawNe,
      scaleX: 0.22 * ws,
    );
    addModelBaseFR(
      id: 'outer_pier_g4_e',
      assetPath: shikkuiFreestandingAAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: 12.60,
      y: l0Y,
      yaw: yawNe,
      scaleX: 0.22 * ws,
    );
    addModelBaseFR(
      id: 'w1_east_portal_gate',
      assetPath: amaterasuW108EastPortalGateAssetPath,
      baseF: TsumaAmaterasuLayout.w4BaseF,
      baseR: 9,
      y: outerTopY,
      yaw: yawNe,
    );
    addFreestandingOuterRun(
      id: 'w4_east',
      baseF0: TsumaAmaterasuLayout.w4BaseF,
      baseR0: 13.50,
      baseF1: TsumaAmaterasuLayout.w4BaseF,
      baseR1: 55,
      yaw: yawNe,
      topAssets: const [
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
        amaterasuW102GalleryDoorwayAssetPath,
        amaterasuW101GalleryStraightAssetPath,
      ],
    );
    addFreestandingOuterRun(
      id: 'w4_short_corner',
      baseF0: TsumaAmaterasuLayout.w4BaseF,
      baseR0: 55.02,
      baseF1: TsumaAmaterasuLayout.w4BaseF,
      baseR1: TsumaAmaterasuLayout.w3BaseR - 2.52,
      yaw: yawNe,
      topTrimEndBase: 0.80,
      topAssets: const [amaterasuW101GalleryStraightAssetPath],
    );

    // 2. Elevated Inner Structure P1 (L0 = 3.80 -> L2 = 13.00 m).
    const p1HeightScale = (l2Y - l0Y) / 4.60; // 2.00
    const p1DepthScale = 0.72 * ws; // 0.972
    const p1Inward = 1.11 * p1DepthScale;
    const p1CornerHalf = 3.29 * p1DepthScale;
    const p1CornerTrim = 0.015;
    const p1FSw = TsumaAmaterasuLayout.p1FMin + p1Inward;
    const p1FNe = TsumaAmaterasuLayout.p1FMax - p1Inward;
    const p1RNw = TsumaAmaterasuLayout.p1RMin + p1Inward;
    const p1RSe = TsumaAmaterasuLayout.p1RMax - p1Inward;

    void addP1Corner(String id, double f, double r, double yaw) {
      final xz = TsumaAmaterasuLayout.frToXZ(f, r);
      placements.add((
        name: 'tsuma_amaterasu_p1_corner_$id',
        assetPath: shikkuiCornerOuterAssetPath,
        x: xz.x,
        y: l0Y,
        z: xz.z,
        yaw: yaw,
        scaleX: p1DepthScale,
        scaleY: p1HeightScale,
        scaleZ: p1DepthScale,
      ));
    }

    void addP1Run(
      String id,
      double f0,
      double r0,
      double f1,
      double r1,
      double yaw,
    ) {
      final df = f1 - f0;
      final dr = r1 - r0;
      final span = math.sqrt(df * df + dr * dr);
      if (span < 0.5) {
        return;
      }
      final bayCount = math.max(1, (span / (7.2 * ws)).round());
      final subLen = span / bayCount;
      final bayScaleX = math.max(0.1, (subLen - 0.015) / 8.0);
      for (var bay = 0; bay < bayCount; bay++) {
        final tm = (bay + 0.5) / bayCount;
        final xz = TsumaAmaterasuLayout.frToXZ(f0 + df * tm, r0 + dr * tm);
        placements.add((
          name: 'tsuma_amaterasu_p1_${id}_b$bay',
          assetPath: bay.isOdd
              ? shikkuiStraightBAssetPath
              : shikkuiStraightAAssetPath,
          x: xz.x,
          y: l0Y,
          z: xz.z,
          yaw: yaw,
          scaleX: bayScaleX,
          scaleY: p1HeightScale,
          scaleZ: p1DepthScale,
        ));
      }
    }

    addP1Corner('sw_nw', p1FSw, p1RNw, yawNw);
    addP1Corner('sw_se', p1FSw, p1RSe, yawSw);
    addP1Corner('ne_nw', p1FNe, p1RNw, yawNe);
    addP1Corner('ne_se', p1FNe, p1RSe, yawSe);

    const s1ClearHalf = TsumaAmaterasuLayout.giantStairOuterHalfR + 0.08;
    const s2CenterF = TsumaAmaterasuLayout.s2BaseF * ws;
    const s2ClearHalf =
        (TsumaAmaterasuLayout.s2TreadWidth * 0.5 +
            TsumaAmaterasuLayout.s2CurbWidth) +
        0.08;
    const s3CenterF = TsumaAmaterasuLayout.s3BaseF * ws;
    const s3ClearHalf =
        (TsumaAmaterasuLayout.s3TreadWidth * 0.5 +
            TsumaAmaterasuLayout.s3CurbWidth) +
        0.08;

    addP1Run(
      'sw_nw',
      p1FSw,
      p1RNw + p1CornerHalf + p1CornerTrim,
      p1FSw,
      -s1ClearHalf,
      yawSw,
    );
    addP1Run(
      'sw_se',
      p1FSw,
      s1ClearHalf,
      p1FSw,
      p1RSe - p1CornerHalf - p1CornerTrim,
      yawSw,
    );
    addP1Run(
      'nw',
      p1FSw + p1CornerHalf + p1CornerTrim,
      p1RNw,
      p1FNe - p1CornerHalf - p1CornerTrim,
      p1RNw,
      yawNw,
    );
    addP1Run(
      'ne',
      p1FNe,
      p1RNw + p1CornerHalf + p1CornerTrim,
      p1FNe,
      p1RSe - p1CornerHalf - p1CornerTrim,
      yawNe,
    );
    addP1Run(
      'se_south',
      p1FSw + p1CornerHalf + p1CornerTrim,
      p1RSe,
      s2CenterF - s2ClearHalf,
      p1RSe,
      yawSe,
    );
    addP1Run(
      'se_mid',
      s2CenterF + s2ClearHalf,
      p1RSe,
      s3CenterF - s3ClearHalf,
      p1RSe,
      yawSe,
    );
    addP1Run(
      'se_north',
      s3CenterF + s3ClearHalf,
      p1RSe,
      p1FNe - p1CornerHalf - p1CornerTrim,
      p1RSe,
      yawSe,
    );

    // 3. Architecture Atop P1 (y = level2Y = 13.00 m): R1 + V1..V4 + W5 + Parapets + T10/T11.
    addModelBaseFR(
      id: 'a16_sun_rotunda',
      assetPath: amaterasuSunRotundaAssetPath,
      baseF: 0,
      baseR: 0,
      y: l2Y,
      yaw: yawSw,
    );
    addModelBaseFR(
      id: 'w2_turret_sw_se',
      assetPath: amaterasuW204CornerTurretAssetPath,
      baseF: -22.5,
      baseR: 21.5,
      y: l2Y,
      yaw: yawSw,
      scaleX: 1.25,
      scaleY: 1.25,
      scaleZ: 1.25,
    );
    addModelBaseFR(
      id: 'w2_turret_ne_se',
      assetPath: amaterasuW204CornerTurretAssetPath,
      baseF: 22.9,
      baseR: 21.5,
      y: l2Y,
      yaw: yawSe,
      scaleX: 1.25,
      scaleY: 1.25,
      scaleZ: 1.25,
    );
    addModelBaseFR(
      id: 'w2_turret_ne_nw',
      assetPath: amaterasuW204CornerTurretAssetPath,
      baseF: 23,
      baseR: -19,
      y: l2Y,
      yaw: yawNe,
      scaleX: 1.25,
      scaleY: 1.25,
      scaleZ: 1.25,
    );
    addModelBaseFR(
      id: 'w2_turret_nw_stair',
      assetPath: amaterasuW204CornerTurretAssetPath,
      baseF: -22,
      baseR: -19,
      y: l2Y,
      yaw: yawSw,
      scaleX: 1.25,
      scaleY: 1.25,
      scaleZ: 1.25,
    );

    void addW2TopRun({
      required String id,
      required double baseF0,
      required double baseR0,
      required double baseF1,
      required double baseR1,
      required double y,
      required double yaw,
      required String assetPath,
      required int count,
    }) {
      final df = (baseF1 - baseF0) * ws;
      final dr = (baseR1 - baseR0) * ws;
      final span = math.sqrt(df * df + dr * dr);
      if (count <= 0 || span < 0.4) {
        return;
      }
      final bayScaleX = math.max(0.1, span / count / 8.0);
      for (var bay = 0; bay < count; bay++) {
        final tm = (bay + 0.5) / count;
        final xz = TsumaAmaterasuLayout.baseFRToXZ(
          baseF0 + (baseF1 - baseF0) * tm,
          baseR0 + (baseR1 - baseR0) * tm,
        );
        placements.add((
          name: 'tsuma_amaterasu_${id}_b$bay',
          assetPath: assetPath,
          x: xz.x,
          y: y,
          z: xz.z,
          yaw: yaw,
          scaleX: bayScaleX,
          scaleY: ws,
          scaleZ: ws,
        ));
      }
    }

    // W5 NE Inner Cloister atop P1 between V3 and V2.
    addW2TopRun(
      id: 'w2_ne_rear_cloister',
      baseF0: 23.2,
      baseR0: -16.8,
      baseF1: 23.2,
      baseR1: 19.3,
      y: l2Y,
      yaw: yawNe,
      assetPath: amaterasuW206RearCloisterAssetPath,
      count: 6,
    );
    // W2 NW Parapet atop P1 between V4 and V3.
    addW2TopRun(
      id: 'w2_nw',
      baseF0: -20.2,
      baseR0: -20.1,
      baseF1: 21.1,
      baseR1: -20.1,
      y: l2Y,
      yaw: yawNw,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 6,
    );
    // W7 & W6 SW Parapets atop P1 flanking S1 + Endpiers.
    addModelBaseFR(
      id: 'w2_endpier_s1_w',
      assetPath: amaterasuW203ParapetEndpierAssetPath,
      baseF: -22.7,
      baseR: -(s1ClearHalf / ws) - 0.65,
      y: l2Y,
      yaw: yawSw,
    );
    addModelBaseFR(
      id: 'w2_endpier_s1_e',
      assetPath: amaterasuW203ParapetEndpierAssetPath,
      baseF: -22.7,
      baseR: (s1ClearHalf / ws) + 0.65,
      y: l2Y,
      yaw: yawSw,
    );
    addW2TopRun(
      id: 'w2_sw_nw_w7',
      baseF0: -22.7,
      baseR0: -17.2,
      baseF1: -22.7,
      baseR1: -(s1ClearHalf / ws) - 1.2,
      y: l2Y,
      yaw: yawSw,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 2,
    );
    addW2TopRun(
      id: 'w2_sw_se_w6',
      baseF0: -22.7,
      baseR0: (s1ClearHalf / ws) + 1.2,
      baseF1: -22.7,
      baseR1: 19.5,
      y: l2Y,
      yaw: yawSw,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 2,
    );
    // T10 (atop S2) and T11 (atop S3) Small Roofed Stair Portals + W4/W8 Parapets.
    addModelBaseFR(
      id: 'w2_stair_portal_s2',
      assetPath: amaterasuW205StairPortalAssetPath,
      baseF: TsumaAmaterasuLayout.s2BaseF,
      baseR: 22.8,
      y: l2Y,
      yaw: yawSe,
    );
    addModelBaseFR(
      id: 'w2_stair_portal_s3',
      assetPath: amaterasuW205StairPortalAssetPath,
      baseF: TsumaAmaterasuLayout.s3BaseF,
      baseR: 22.8,
      y: l2Y,
      yaw: yawSe,
      scaleX: 1.12 * ws,
    );
    addW2TopRun(
      id: 'w2_se_south',
      baseF0: -20.6,
      baseR0: 22.7,
      baseF1: TsumaAmaterasuLayout.s2BaseF - 3.3,
      baseR1: 22.7,
      y: l2Y,
      yaw: yawSe,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 1,
    );
    addW2TopRun(
      id: 'w2_se_mid_w4',
      baseF0: TsumaAmaterasuLayout.s2BaseF + 3.3,
      baseR0: 22.7,
      baseF1: TsumaAmaterasuLayout.s3BaseF - 3.6,
      baseR1: 22.7,
      y: l2Y,
      yaw: yawSe,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 3,
    );
    addW2TopRun(
      id: 'w2_se_north_w8',
      baseF0: TsumaAmaterasuLayout.s3BaseF + 3.6,
      baseR0: 22.7,
      baseF1: 21,
      baseR1: 22.7,
      y: l2Y,
      yaw: yawSe,
      assetPath: amaterasuW201ParapetStraightAssetPath,
      count: 1,
    );

    // 4. Enclosed Cloister Garth CL1 on flat L0 (3.80 m) at foot of S3.
    addModelBaseFR(
      id: 'w1_cloister_corner_ne',
      assetPath: amaterasuW110ForecourtCornerAssetPath,
      baseF: 22,
      baseR: 39,
      y: l0Y + 0.04,
      yaw: yawSe,
    );
    addModelBaseFR(
      id: 'w1_cloister_corner_se',
      assetPath: amaterasuW110ForecourtCornerAssetPath,
      baseF: 6.5,
      baseR: 39,
      y: l0Y + 0.04,
      yaw: yawSw,
    );
    addW2TopRun(
      id: 'w1_cloister_l1n',
      baseF0: 22,
      baseR0: 23.6,
      baseF1: 22,
      baseR1: 37.9,
      y: l0Y + 0.03,
      yaw: yawNe,
      assetPath: amaterasuW110ForecourtWallAssetPath,
      count: 2,
    );
    addW2TopRun(
      id: 'w1_cloister_l1e',
      baseF0: 7.6,
      baseR0: 39,
      baseF1: 20.9,
      baseR1: 39,
      y: l0Y + 0.03,
      yaw: yawSe,
      assetPath: amaterasuW110ForecourtWallAssetPath,
      count: 2,
    );
    addW2TopRun(
      id: 'w1_cloister_l1wa',
      baseF0: 6.5,
      baseR0: 23.6,
      baseF1: 6.5,
      baseR1: 30.2,
      y: l0Y + 0.03,
      yaw: yawSw,
      assetPath: amaterasuW110ForecourtWallAssetPath,
      count: 1,
    );
    addModelBaseFR(
      id: 'w1_cloister_door_pier_w',
      assetPath: amaterasuW203ParapetEndpierAssetPath,
      baseF: 6.5,
      baseR: 31.1,
      y: l0Y + 0.05,
      yaw: yawSw,
      scaleY: 1.48 * ws,
    );
    addModelBaseFR(
      id: 'w1_cloister_door_pier_e',
      assetPath: amaterasuW203ParapetEndpierAssetPath,
      baseF: 6.5,
      baseR: 34.2,
      y: l0Y + 0.05,
      yaw: yawSw,
      scaleY: 1.48 * ws,
    );
    addW2TopRun(
      id: 'w1_cloister_l1wb',
      baseF0: 6.5,
      baseR0: 35.1,
      baseF1: 6.5,
      baseR1: 37.9,
      y: l0Y + 0.03,
      yaw: yawSw,
      assetPath: amaterasuW110ForecourtWallAssetPath,
      count: 1,
    );

    // -------------------------------------------------------------------------
    // Tripo Studio Batch 1 (59 normalized G08, G09, and G10 buildings)
    // -------------------------------------------------------------------------
    for (var i = 0; i < foundations.length; i++) {
      final f = foundations[i];
      final spec = batch1BuildingAssetByFoundationId[f.id];
      if (spec == null) {
        continue;
      }
      final cx = TsumaTerrain.mapUToX(f.u);
      final cz = TsumaTerrain.mapVToZ(f.v);
      final fw = f.widthMeters * ws;
      final fd = f.depthMeters * ws;
      final targetH = (f.wallHeightMeters + f.roofHeightMeters) * ws;

      final double yaw;
      final double scaleX;
      final double scaleY;
      final double scaleZ;
      final double effW;
      final double effD;
      if (spec.isUniqueLandmark) {
        yaw = f.yawRadians;
        scaleX = 1.0;
        scaleY = 1.0;
        scaleZ = 1.0;
        effW = spec.baseW;
        effD = spec.baseD;
      } else {
        final double longSpan;
        final double shortSpan;
        if (fd > fw * 1.15) {
          longSpan = fd;
          shortSpan = fw;
          yaw = f.yawRadians + math.pi * 0.5;
        } else {
          longSpan = fw;
          shortSpan = fd;
          yaw = f.yawRadians;
        }
        final rawSX = longSpan / spec.baseW;
        final rawSZ = shortSpan / spec.baseD;
        scaleX = rawSX.clamp(0.55, 1.65);
        scaleZ = rawSZ.clamp(scaleX / 1.38, scaleX / 0.75).clamp(0.55, 1.55);
        scaleY =
            ((targetH / spec.baseH) * 0.55 + math.sqrt(scaleX * scaleZ) * 0.45)
                .clamp(0.72, 1.32);
        effW = spec.baseW * scaleX;
        effD = spec.baseD * scaleZ;
      }

      final hw = effW * 0.54;
      final hd = effD * 0.54;
      final cosY = math.cos(yaw);
      final sinY = math.sin(yaw);
      var maxY = sampleGroundY(cx, cz);
      const grid = [-1.0, -0.667, -0.333, 0.0, 0.333, 0.667, 1.0];
      for (final sx in grid) {
        for (final sz in grid) {
          final px = cx + (sx * hw) * cosY + (sz * hd) * sinY;
          final pz = cz - (sx * hw) * sinY + (sz * hd) * cosY;
          final sy = sampleGroundY(px, pz);
          if (sy > maxY) {
            maxY = sy;
          }
        }
      }
      final y = maxY + 0.24 + (i % 13) * 0.015;
      placements.add((
        name: 'tsuma_bldg_${f.id}',
        assetPath: spec.assetPath,
        x: cx,
        y: y,
        z: cz,
        yaw: yaw,
        scaleX: scaleX,
        scaleY: scaleY,
        scaleZ: scaleZ,
      ));
    }

    return placements;
  }

  /// Continuous mitered Group G07 perimeter wall runs (`#062`-`#068`).
  static List<TsumaWallRunSpec> buildCompoundWallRunSpecs() {
    const ws = TsumaTerrain.worldScale;
    const gs = 1.25;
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
          cornerFilletRadiusMeters: 8.0 * ws,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_magistrate_west_garden' => const (
          style: TsumaWallStyle.estateTsujibeiWainscot,
          heightScale: (3.3 / 3.6) * gs,
          widthScale: 1.0 * gs,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0 * ws,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_kakita_north_wall' || 'wall_kakita_east_wall' => const (
          style: TsumaWallStyle.estateTsujibeiPlaster,
          heightScale: (3.2 / 3.6) * gs,
          widthScale: 0.94 * gs,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0 * ws,
          stairFractions: <double>[],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_academy_west_south' => const (
          style: TsumaWallStyle.academyPilingBoardwalk,
          heightScale: 1.0 * gs,
          widthScale: 1.0 * gs,
          exteriorNormalSign: -1.0,
          roundedCornerIndices: <int>[1, 2, 3],
          cornerFilletRadiusMeters: 7.5 * ws,
          stairFractions: <double>[0.34, 0.70],
          minTerraceHeightMeters: 4.8,
        ),
        'wall_academy_north_east' => const (
          style: TsumaWallStyle.academyPilingBoardwalk,
          heightScale: 1.0 * gs,
          widthScale: 1.0 * gs,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[2],
          cornerFilletRadiusMeters: 6.5 * ws,
          stairFractions: <double>[0.42],
          minTerraceHeightMeters: 4.8,
        ),
        _ => const (
          style: TsumaWallStyle.estateTsujibeiPlaster,
          heightScale: 1.0 * gs,
          widthScale: 1.0 * gs,
          exteriorNormalSign: 1.0,
          roundedCornerIndices: <int>[],
          cornerFilletRadiusMeters: 8.0 * ws,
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
          raisedTerraceBoardwalk: w.id == 'wall_academy_west_south',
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
    // M1: 6 humans abreast on flat L0 in front of T1
    (0.31218, 0.43891, 0.9634),
    (0.31331, 0.44078, 0.9634),
    (0.31443, 0.44264, 0.9634),
    (0.31556, 0.44451, 0.9634),
    (0.31669, 0.44637, 0.9634),
    (0.31781, 0.44824, 0.9634),
    // M2: 6 humans abreast climbing Grand Staircase S1
    (0.34770, 0.41094, 0.9634),
    (0.34875, 0.41268, 0.9634),
    (0.34980, 0.41442, 0.9634),
    (0.35085, 0.41616, 0.9634),
    (0.35190, 0.41791, 0.9634),
    (0.35295, 0.41965, 0.9634),
    // M3: 4 tiny scale specs in front of R1's twin arched doors on L2
    (0.36460, 0.40018, 0.9634),
    (0.36561, 0.40186, 0.9634),
    (0.36659, 0.40347, 0.9634),
    (0.36760, 0.40515, 0.9634),
    // C1 inside NW Yard facing G1 3-Piece Belfry, C2 near P2, CL1 inside garth
    (0.33435, 0.34689, -0.60),
    (0.33223, 0.35135, -0.60),
    (0.40521, 0.44701, 0.9634),
    (0.40941, 0.44734, 0.9634),
    (0.42675, 0.41501, 0.9634),
  ];

  // ===========================================================================
  // 1. ROADS, AVENUES & WATERFRONT QUAYS (Baked into terrain vertex mask)
  // ===========================================================================
  static const List<TsumaRoadSpline> roads = [
    // Prior guessed roads cleared per interactive town layout review.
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
      u: 0.38684,
      v: 0.38606,
      radiusXMeters: 52.0,
      radiusZMeters: 44.0,
      yawRadians: 0.9634,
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
      u: 0.155924,
      v: 0.532755,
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
      u: 0.267025,
      v: 0.385511,
      widthMeters: 12.8,
      depthMeters: 6.4,
      yawRadians: -0.2967,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_nw_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.254051,
      v: 0.390266,
      widthMeters: 13.0,
      depthMeters: 5.2,
      yawRadians: 1.3614,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_east_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.285051,
      v: 0.396389,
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
      v: 0.408388,
      widthMeters: 17.0,
      depthMeters: 6.4,
      yawRadians: -0.3142,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'mag_annex_west_diag',
      district: 'Town Magistrate Estate',
      kind: TsumaFoundationKind.house,
      u: 0.265950,
      v: 0.423633,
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
      u: 0.282357,
      v: 0.431273,
      widthMeters: 22.0,
      depthMeters: 10.37,
      yawRadians: -0.3491,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_wing_nw_front',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.30770,
      v: 0.42220,
      widthMeters: 10.5,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_wing_nw_side',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.31681,
      v: 0.41075,
      widthMeters: 6.0,
      depthMeters: 15.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_wing_se_front',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.32986,
      v: 0.45890,
      widthMeters: 10.5,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_wing_se_side',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.34289,
      v: 0.45262,
      widthMeters: 6.0,
      depthMeters: 15.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'torii_east_gatehouse',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.42979,
      v: 0.36828,
      widthMeters: 8.0,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 8.5,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'kakita_west_hall',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.248127,
      v: 0.483388,
      widthMeters: 21.5,
      depthMeters: 7.6,
      yawRadians: -0.2967,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_west_wall_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.248017,
      v: 0.512045,
      widthMeters: 43.704,
      depthMeters: 5.8,
      yawRadians: 1.1345,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'kakita_south_long_wing',
      district: 'Kakita Estate',
      kind: TsumaFoundationKind.house,
      u: 0.285127,
      v: 0.540367,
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
      u: 0.337067,
      v: 0.500955,
      widthMeters: 36.296,
      depthMeters: 8.889,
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
      u: 0.343203,
      v: 0.481633,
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
      u: 0.323864,
      v: 0.530124,
      widthMeters: 28.148,
      depthMeters: 5.6,
      yawRadians: -0.0349,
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
      id: 'west_mansion_wing_sw',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.179762,
      v: 0.703376,
      widthMeters: 37.037,
      depthMeters: 24.444,
      yawRadians: 0.6807,
      wallHeightMeters: 5.6,
      roofHeightMeters: 2.5,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_mansion_wing_e',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.205798,
      v: 0.725080,
      widthMeters: 15.5,
      depthMeters: 8.5,
      yawRadians: 0.5585,
      wallHeightMeters: 6.2,
      roofHeightMeters: 2.8,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'west_river_pagoda',
      district: 'West Approach',
      kind: TsumaFoundationKind.landmark,
      u: 0.220953,
      v: 0.719645,
      widthMeters: 12.5,
      depthMeters: 34.074,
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
      u: 0.240152,
      v: 0.582612,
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
      u: 0.316873,
      v: 0.579122,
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
      u: 0.315798,
      v: 0.607899,
      widthMeters: 15.0,
      depthMeters: 6.6,
      yawRadians: -0.5236,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_row_w',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.241279,
      v: 0.660734,
      widthMeters: 18.0,
      depthMeters: 7.2,
      yawRadians: -0.5411,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_west_annex',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.235949,
      v: 0.672856,
      widthMeters: 14.5,
      depthMeters: 6.8,
      yawRadians: 0.384,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_row_m',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.238152,
      v: 0.689367,
      widthMeters: 26.0,
      depthMeters: 9.0,
      yawRadians: 0.3665,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_mid_shop',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.283595,
      v: 0.670244,
      widthMeters: 15.5,
      depthMeters: 6.8,
      yawRadians: -0.6283,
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
      u: 0.286873,
      v: 0.691468,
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
      v: 0.686489,
      widthMeters: 16.5,
      depthMeters: 7.0,
      yawRadians: 0.2967,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_w',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.256158,
      v: 0.710863,
      widthMeters: 35.556,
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
      u: 0.277274,
      v: 0.719530,
      widthMeters: 22.0,
      depthMeters: 6.667,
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
      u: 0.295840,
      v: 0.722532,
      widthMeters: 28.148,
      depthMeters: 5.926,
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
      u: 0.38684,
      v: 0.38606,
      widthMeters: 36.5,
      depthMeters: 36.5,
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
      u: 0.37741,
      v: 0.43225,
      widthMeters: 4.0,
      depthMeters: 4.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_se_turret',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.42642,
      v: 0.39295,
      widthMeters: 4.0,
      depthMeters: 3.8,
      yawRadians: 0.9634,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_stair_turret',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.34749,
      v: 0.38148,
      widthMeters: 4.0,
      depthMeters: 4.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_west_cloister',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.41262,
      v: 0.36522,
      widthMeters: 39.5,
      depthMeters: 2.5,
      yawRadians: 0.9634,
      wallHeightMeters: 5.2,
      roofHeightMeters: 2.3,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_gate',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.32618,
      v: 0.33867,
      widthMeters: 9.8,
      depthMeters: 7.1,
      yawRadians: 0.9634,
      wallHeightMeters: 16.0,
      roofHeightMeters: 4.4,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_nw_mid_gate',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.32762,
      v: 0.40210,
      widthMeters: 8.0,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 9.5,
      roofHeightMeters: 3.0,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_sw_gate',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.35369,
      v: 0.44397,
      widthMeters: 7.5,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 9.2,
      roofHeightMeters: 3.0,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex1',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.42686,
      v: 0.28114,
      widthMeters: 6.0,
      depthMeters: 13.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex2',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.40866,
      v: 0.29478,
      widthMeters: 6.0,
      depthMeters: 13.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_north_annex3',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.41989,
      v: 0.24704,
      widthMeters: 13.0,
      depthMeters: 7.0,
      yawRadians: 0.9634,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_ne_village_b1',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.44069,
      v: 0.28944,
      widthMeters: 6.0,
      depthMeters: 14.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_ne_village_b2',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.42392,
      v: 0.31209,
      widthMeters: 14.0,
      depthMeters: 8.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_ne_village_b3',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.44289,
      v: 0.31167,
      widthMeters: 14.0,
      depthMeters: 8.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_ne_village_b4',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.43692,
      v: 0.32567,
      widthMeters: 5.0,
      depthMeters: 9.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_ne_village_b5',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.45190,
      v: 0.32660,
      widthMeters: 9.0,
      depthMeters: 6.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_south_pav',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.sacred,
      u: 0.41749,
      v: 0.45010,
      widthMeters: 10.4,
      depthMeters: 10.4,
      yawRadians: 0.9634,
      wallHeightMeters: 7.5,
      roofHeightMeters: 3.0,
      tiers: 2,
      circular: true,
    ),
    (
      id: 'temple_amaterasu_east_hall',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.48818,
      v: 0.42119,
      widthMeters: 8.0,
      depthMeters: 13.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.4,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_amaterasu_se_outer_hall',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.house,
      u: 0.47504,
      v: 0.47508,
      widthMeters: 7.0,
      depthMeters: 19.0,
      yawRadians: 0.9634,
      wallHeightMeters: 5.5,
      roofHeightMeters: 2.4,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'temple_east_watchtower',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.46046,
      v: 0.44430,
      widthMeters: 10.0,
      depthMeters: 10.0,
      yawRadians: 0.9634,
      wallHeightMeters: 17.0,
      roofHeightMeters: 4.5,
      tiers: 3,
      circular: false,
    ),
    (
      id: 'central_north_pagoda',
      district: 'Temple to Amaterasu',
      kind: TsumaFoundationKind.landmark,
      u: 0.44246,
      v: 0.50208,
      widthMeters: 14.0,
      depthMeters: 14.0,
      yawRadians: 0.9634,
      wallHeightMeters: 16.5,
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
      u: 0.374360,
      v: 0.527563,
      widthMeters: 16.296,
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
      u: 0.465004,
      v: 0.533566,
      widthMeters: 18.0,
      depthMeters: 5.926,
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
      u: 0.411747,
      v: 0.544122,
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
      u: 0.420614,
      v: 0.528932,
      widthMeters: 34.074,
      depthMeters: 8.0,
      yawRadians: -0.5236,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_s3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.466497,
      v: 0.550947,
      widthMeters: 34.074,
      depthMeters: 8.0,
      yawRadians: 0.1222,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_north_row_ne',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.477797,
      v: 0.535122,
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
      u: 0.524329,
      v: 0.537468,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -1.1345,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_2',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.552025,
      v: 0.520367,
      widthMeters: 20.0,
      depthMeters: 8.0,
      yawRadians: -0.1222,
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
      u: 0.518177,
      v: 0.555122,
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
      u: 0.578924,
      v: 0.556878,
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
      u: 0.618924,
      v: 0.530367,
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
      u: 0.650051,
      v: 0.508489,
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
      u: 0.646152,
      v: 0.488612,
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
      u: 0.619025,
      v: 0.508489,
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
      u: 0.387696,
      v: 0.566633,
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
      u: 0.381406,
      v: 0.587178,
      widthMeters: 31.852,
      depthMeters: 7.4,
      yawRadians: -0.733,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_4',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.339899,
      v: 0.602388,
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
      v: 0.655713,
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
      u: 0.354823,
      v: 0.661367,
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
      u: 0.335949,
      v: 0.695223,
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
      u: 0.354238,
      v: 0.677439,
      widthMeters: 28.148,
      depthMeters: 7.0,
      yawRadians: -0.8727,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_market_monument',
      district: 'Central Market',
      kind: TsumaFoundationKind.monument,
      u: 0.367026,
      v: 0.569165,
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
      u: 0.424721,
      v: 0.574122,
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
      u: 0.401714,
      v: 0.604776,
      widthMeters: 25.0,
      depthMeters: 20.741,
      yawRadians: -0.9774,
      wallHeightMeters: 7.0,
      roofHeightMeters: 3.1,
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
      u: 0.487265,
      v: 0.601180,
      widthMeters: 25.926,
      depthMeters: 5.185,
      yawRadians: -0.925,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.469175,
      v: 0.644557,
      widthMeters: 21.0,
      depthMeters: 4.444,
      yawRadians: -1.1345,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_4',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.487939,
      v: 0.645273,
      widthMeters: 20.0,
      depthMeters: 3.704,
      yawRadians: -0.9076,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_5',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.507772,
      v: 0.611611,
      widthMeters: 22.0,
      depthMeters: 9.5,
      yawRadians: -1.117,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_6',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.521873,
      v: 0.582734,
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
      u: 0.547586,
      v: 0.620238,
      widthMeters: 30.37,
      depthMeters: 29.63,
      yawRadians: -0.8029,
      wallHeightMeters: 9.8,
      roofHeightMeters: 4.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'sake_house_south_l1',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.489607,
      v: 0.676418,
      widthMeters: 20.0,
      depthMeters: 7.407,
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
      u: 0.524491,
      v: 0.679521,
      widthMeters: 22.0,
      depthMeters: 4.444,
      yawRadians: 0.0698,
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
      u: 0.595186,
      v: 0.631308,
      widthMeters: 47.407,
      depthMeters: 8.5,
      yawRadians: -1.0647,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_east_row_2',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.612772,
      v: 0.630202,
      widthMeters: 17.0,
      depthMeters: 8.0,
      yawRadians: -1.0996,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_se_row',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.621627,
      v: 0.661505,
      widthMeters: 17.778,
      depthMeters: 9.0,
      yawRadians: -0.1571,
      wallHeightMeters: 4.5,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_row_w',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.394785,
      v: 0.697680,
      widthMeters: 36.296,
      depthMeters: 7.407,
      yawRadians: -0.9425,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_main_hall',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.landmark,
      u: 0.429307,
      v: 0.701963,
      widthMeters: 34.0,
      depthMeters: 26.667,
      yawRadians: -0.925,
      wallHeightMeters: 9.8,
      roofHeightMeters: 4.4,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'merchant_house_east_wing',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.460470,
      v: 0.705102,
      widthMeters: 17.778,
      depthMeters: 5.185,
      yawRadians: -0.9599,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_se_hall',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.landmark,
      u: 0.486823,
      v: 0.736346,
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
      u: 0.494975,
      v: 0.735856,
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
      u: 0.498079,
      v: 0.689015,
      widthMeters: 22.0,
      depthMeters: 4.444,
      yawRadians: -0.9425,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.382399,
      v: 0.755225,
      widthMeters: 18.0,
      depthMeters: 7.407,
      yawRadians: -0.9948,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex2',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.429279,
      v: 0.770245,
      widthMeters: 22.0,
      depthMeters: 9.0,
      yawRadians: -1.0297,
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
      u: 0.327127,
      v: 0.783122,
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
      u: 0.356531,
      v: 0.754051,
      widthMeters: 27.407,
      depthMeters: 6.4,
      yawRadians: -0.8901,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_back_shop_e',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.375627,
      v: 0.745295,
      widthMeters: 11.5,
      depthMeters: 8.148,
      yawRadians: 0.3316,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_shop_w',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.349025,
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
      u: 0.365076,
      v: 0.766043,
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
      u: 0.387101,
      v: 0.794123,
      widthMeters: 18.5,
      depthMeters: 10.5,
      yawRadians: 0.5585,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.9,
      tiers: 2,
      circular: false,
    ),
    (
      id: 'north_quay_east_warehouse',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.429949,
      v: 0.800633,
      widthMeters: 23.0,
      depthMeters: 10.5,
      yawRadians: -0.2618,
      wallHeightMeters: 6.4,
      roofHeightMeters: 2.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'waterwheel_north_curved_row',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.473721,
      v: 0.769367,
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
      u: 0.271504,
      v: 0.854832,
      widthMeters: 34.074,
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
      yawRadians: 0.9948,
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
      u: 0.494851,
      v: 0.905811,
      widthMeters: 26.0,
      depthMeters: 15.556,
      yawRadians: -0.7854,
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
      u: 0.637558,
      v: 0.605073,
      widthMeters: 22.0,
      depthMeters: 4.444,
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
      u: 0.630531,
      v: 0.628524,
      widthMeters: 17.037,
      depthMeters: 5.926,
      yawRadians: -0.0873,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_flank_n',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.651975,
      v: 0.558734,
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
      u: 0.739177,
      v: 0.689713,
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
      u: 0.520152,
      v: 0.721367,
      widthMeters: 19.0,
      depthMeters: 7.5,
      yawRadians: -0.4363,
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
      u: 0.588637,
      v: 0.683590,
      widthMeters: 7.407,
      depthMeters: 6.667,
      yawRadians: 0.5236,
      wallHeightMeters: 5.4,
      roofHeightMeters: 2.4,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_south_wh_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.552152,
      v: 0.808245,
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
      u: 0.582051,
      v: 0.832,
      widthMeters: 30.0,
      depthMeters: 7.8,
      yawRadians: 0.8378,
      wallHeightMeters: 4.8,
      roofHeightMeters: 2.2,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_south_wh_3',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.602823,
      v: 0.774,
      widthMeters: 25.0,
      depthMeters: 8.4,
      yawRadians: 0.9076,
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
      u: 0.686220,
      v: 0.798952,
      widthMeters: 30.37,
      depthMeters: 10.5,
      yawRadians: -0.6458,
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
      u: 0.662975,
      v: 0.738633,
      widthMeters: 19.0,
      depthMeters: 7.8,
      yawRadians: 0.8901,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_bridge_annex',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.674848,
      v: 0.723979,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: 0.9599,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_row_1',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.559899,
      v: 0.862,
      widthMeters: 22.0,
      depthMeters: 8.0,
      yawRadians: -0.2094,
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
      v: 0.849899,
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
      yawRadians: 0.7854,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.641126,
      v: 0.837367,
      widthMeters: 15.0,
      depthMeters: 7.0,
      yawRadians: 0.8378,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_3',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.661076,
      v: 0.827856,
      widthMeters: 14.0,
      depthMeters: 6.8,
      yawRadians: -0.5061,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_south_cottage_4',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.537461,
      v: 0.916723,
      widthMeters: 23.704,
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
      u: 0.593848,
      v: 0.808367,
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
      v: 0.815755,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: 1.117,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h1',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.513025,
      v: 0.758734,
      widthMeters: 13.0,
      depthMeters: 6.8,
      yawRadians: -0.4538,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h2',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.543127,
      v: 0.735122,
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
      u: 0.203823,
      v: 0.753612,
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
      u: 0.266800,
      v: 0.737216,
      widthMeters: 23.0,
      depthMeters: 5.185,
      yawRadians: 0.2967,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'little_khanbulak_canal_row',
      district: 'Little Khanbulak',
      kind: TsumaFoundationKind.house,
      u: 0.314101,
      v: 0.729367,
      widthMeters: 26.0,
      depthMeters: 8.5,
      yawRadians: -0.76,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_4e',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.499706,
      v: 0.657528,
      widthMeters: 25.926,
      depthMeters: 8.148,
      yawRadians: 0.2793,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_hut_sw',
      district: 'Merchant Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.382961,
      v: 0.724994,
      widthMeters: 12.5,
      depthMeters: 5.926,
      yawRadians: 0.2443,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_3e',
      district: 'Shrine Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.558101,
      v: 0.542755,
      widthMeters: 22.0,
      depthMeters: 8.5,
      yawRadians: -1.0297,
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
      u: 0.603522,
      v: 0.593069,
      widthMeters: 14.0,
      depthMeters: 5.926,
      yawRadians: 0.4712,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_court_diag',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.584949,
      v: 0.617245,
      widthMeters: 19.0,
      depthMeters: 8.5,
      yawRadians: -1.0297,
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
      v: 0.910612,
      widthMeters: 16.0,
      depthMeters: 10.0,
      yawRadians: -0.6632,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_3_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.440240,
      v: 0.638600,
      widthMeters: 21.0,
      depthMeters: 4.444,
      yawRadians: -1.0123,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_3_copy2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.452978,
      v: 0.648032,
      widthMeters: 15.556,
      depthMeters: 6.667,
      yawRadians: 0.2269,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_1_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.472931,
      v: 0.614287,
      widthMeters: 11.111,
      depthMeters: 5.185,
      yawRadians: 0.0175,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_1_copy2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.489804,
      v: 0.585883,
      widthMeters: 11.111,
      depthMeters: 5.185,
      yawRadians: 0.0175,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_south_l2_copy',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.537441,
      v: 0.690538,
      widthMeters: 15.556,
      depthMeters: 4.444,
      yawRadians: -1.0996,
      wallHeightMeters: 4.504,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_south_l2_copy2',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.508505,
      v: 0.689070,
      widthMeters: 15.556,
      depthMeters: 4.444,
      yawRadians: -1.0996,
      wallHeightMeters: 4.504,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'canal_east_row_4_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.514559,
      v: 0.651661,
      widthMeters: 20.0,
      depthMeters: 3.704,
      yawRadians: -0.9076,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_hut_sw_copy',
      district: 'Merchant Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.413480,
      v: 0.673021,
      widthMeters: 12.504,
      depthMeters: 5.926,
      yawRadians: 0.2443,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_canal_hut_sw_copy2',
      district: 'Merchant Quarter',
      kind: TsumaFoundationKind.house,
      u: 0.453745,
      v: 0.725425,
      widthMeters: 12.504,
      depthMeters: 5.926,
      yawRadians: 0.1571,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex_copy',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.409393,
      v: 0.763096,
      widthMeters: 18.0,
      depthMeters: 8.148,
      yawRadians: -0.8727,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_north_quay_annex_copy2',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.398298,
      v: 0.754879,
      widthMeters: 18.0,
      depthMeters: 7.407,
      yawRadians: 0.2967,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'north_quay_shop_w_copy',
      district: 'North Harbor Quay',
      kind: TsumaFoundationKind.house,
      u: 0.365898,
      v: 0.784899,
      widthMeters: 11.2,
      depthMeters: 6.4,
      yawRadians: 0.04,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h1_copy',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.495785,
      v: 0.764000,
      widthMeters: 13.0,
      depthMeters: 6.8,
      yawRadians: -0.4538,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'east_inner_north_wharf_h2_copy',
      district: 'East Inner Harbor',
      kind: TsumaFoundationKind.house,
      u: 0.562122,
      v: 0.723167,
      widthMeters: 8.889,
      depthMeters: 6.8,
      yawRadians: -0.4,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'merchant_house_e_row_copy',
      district: 'Merchant House of the Exotic',
      kind: TsumaFoundationKind.house,
      u: 0.460191,
      v: 0.751223,
      widthMeters: 18.0,
      depthMeters: 7.4,
      yawRadians: -0.0175,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'sake_house_se_row_copy',
      district: 'Poisoned Water Sake House',
      kind: TsumaFoundationKind.house,
      u: 0.602077,
      v: 0.661153,
      widthMeters: 17.778,
      depthMeters: 5.185,
      yawRadians: -1.1694,
      wallHeightMeters: 4.504,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_west_court_n_copy',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.622265,
      v: 0.609835,
      widthMeters: 11.852,
      depthMeters: 4.444,
      yawRadians: 1.8675,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_west_court_s_copy',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.655720,
      v: 0.626920,
      widthMeters: 17.037,
      depthMeters: 11.852,
      yawRadians: -1.0821,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'shrine_south_row_11_copy',
      district: 'Shrine to the Fortunes',
      kind: TsumaFoundationKind.house,
      u: 0.667899,
      v: 0.443373,
      widthMeters: 20.0,
      depthMeters: 8.504,
      yawRadians: 0.9076,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'gate_of_duels_court_diag_copy',
      district: 'Gate of Duels',
      kind: TsumaFoundationKind.house,
      u: 0.572583,
      v: 0.643835,
      widthMeters: 19.0,
      depthMeters: 8.504,
      yawRadians: -1.0297,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_waterfront_hut_copy',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.580935,
      v: 0.768272,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: -0.6458,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_waterfront_hut_copy2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.558822,
      v: 0.789250,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: 0.9599,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_waterfront_hut_copy3',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.584467,
      v: 0.796761,
      widthMeters: 12.0,
      depthMeters: 6.4,
      yawRadians: -0.3491,
      wallHeightMeters: 4.2,
      roofHeightMeters: 1.9,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_river_row_e_copy',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.646710,
      v: 0.748388,
      widthMeters: 19.0,
      depthMeters: 7.8,
      yawRadians: 0.8901,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_river_row_e_copy2',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.674304,
      v: 0.772733,
      widthMeters: 19.0,
      depthMeters: 7.8,
      yawRadians: -0.384,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'se_docks_bridge_annex_copy',
      district: 'SE Docks & Warehouses',
      kind: TsumaFoundationKind.house,
      u: 0.700493,
      v: 0.751692,
      widthMeters: 22.0,
      depthMeters: 8.504,
      yawRadians: 0.9599,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_e2_copy',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.294608,
      v: 0.705223,
      widthMeters: 16.504,
      depthMeters: 7.0,
      yawRadians: 0.2967,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_e2_copy2',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.329696,
      v: 0.680532,
      widthMeters: 16.504,
      depthMeters: 7.0,
      yawRadians: 2.1991,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_south_e2_copy3',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.309532,
      v: 0.671208,
      widthMeters: 16.504,
      depthMeters: 7.0,
      yawRadians: 2.6529,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_mid_shop_copy',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.266356,
      v: 0.680000,
      widthMeters: 15.504,
      depthMeters: 6.8,
      yawRadians: 0.2094,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_mid_shop_copy2',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.255125,
      v: 0.668161,
      widthMeters: 6.667,
      depthMeters: 6.8,
      yawRadians: 0.2094,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_4_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.353848,
      v: 0.616632,
      widthMeters: 18.0,
      depthMeters: 7.2,
      yawRadians: -0.9076,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_4_copy2',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.365848,
      v: 0.628632,
      widthMeters: 18.0,
      depthMeters: 7.2,
      yawRadians: -0.9076,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_west_row_4_copy3',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.367088,
      v: 0.588830,
      widthMeters: 18.0,
      depthMeters: 3.704,
      yawRadians: 0.1745,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_north_e_copy',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.305496,
      v: 0.621650,
      widthMeters: 15.0,
      depthMeters: 5.926,
      yawRadians: 0.2618,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_north_e_copy2',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.318471,
      v: 0.633650,
      widthMeters: 15.0,
      depthMeters: 5.926,
      yawRadians: -0.4712,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'maneki_neko_north_e_copy3',
      district: 'Maneki Neko Brewery',
      kind: TsumaFoundationKind.house,
      u: 0.340218,
      v: 0.617592,
      widthMeters: 15.0,
      depthMeters: 5.926,
      yawRadians: 0.5236,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'central_market_hex_pav_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.monument,
      u: 0.342179,
      v: 0.637749,
      widthMeters: 7.504,
      depthMeters: 7.504,
      yawRadians: 0.0,
      wallHeightMeters: 4.6,
      roofHeightMeters: 2.1,
      tiers: 1,
      circular: true,
    ),
    (
      id: 'central_north_row_s1_copy',
      district: 'Central Market',
      kind: TsumaFoundationKind.house,
      u: 0.436906,
      v: 0.547143,
      widthMeters: 10.37,
      depthMeters: 8.504,
      yawRadians: 0.0,
      wallHeightMeters: 4.4,
      roofHeightMeters: 2.0,
      tiers: 1,
      circular: false,
    ),
    (
      id: 'red_lotus_east_corner_copy',
      district: 'House of the Red Lotus',
      kind: TsumaFoundationKind.house,
      u: 0.330239,
      v: 0.566647,
      widthMeters: 8.889,
      depthMeters: 8.0,
      yawRadians: -0.3199,
      wallHeightMeters: 5.0,
      roofHeightMeters: 2.2,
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
      u0: 0.461014,
      v0: 0.567654,
      u1: 0.496101,
      v1: 0.571021,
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
      u0: 0.645224,
      v0: 0.660808,
      u1: 0.671076,
      v1: 0.687224,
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
      u: 0.352747,
      v: 0.546223,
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

    // Sacred Torii Colonnade to Temple to Amaterasu (7 wide-pillar gates:
    // T1–T4 on flat Ground Level L0, T5–T7 ascending Staircase S1)
    (
      id: 'torii_amaterasu_1',
      kind: TsumaGateKind.torii,
      u: 0.31770,
      v: 0.44141,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_2',
      kind: TsumaGateKind.torii,
      u: 0.32472,
      v: 0.43579,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_3',
      kind: TsumaGateKind.torii,
      u: 0.33174,
      v: 0.43017,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_4',
      kind: TsumaGateKind.torii,
      u: 0.34093,
      v: 0.42282,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_5',
      kind: TsumaGateKind.torii,
      u: 0.34741,
      v: 0.41763,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_6',
      kind: TsumaGateKind.torii,
      u: 0.35281,
      v: 0.41330,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_7',
      kind: TsumaGateKind.torii,
      u: 0.35821,
      v: 0.40898,
      widthMeters: 23.63,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_east',
      kind: TsumaGateKind.torii,
      u: 0.43682,
      v: 0.36266,
      widthMeters: 9.45,
      depthMeters: 1.89,
      heightMeters: 8.10,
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
        (0.715899, 0.649856),
        (0.711899, 0.679856),
        (0.733899, 0.722856),
        (0.931899, 0.711856),
        (0.933899, 0.619856),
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
              p.$3 * TsumaTerrain.worldScale,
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
        rx: p.radiusXMeters * TsumaTerrain.worldScale,
        rz: p.radiusZMeters * TsumaTerrain.worldScale,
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
        hw: f.widthMeters * 0.5 * TsumaTerrain.worldScale + 2.2,
        hd: f.depthMeters * 0.5 * TsumaTerrain.worldScale + 2.2,
        c: math.cos(f.yawRadians),
        s: math.sin(f.yawRadians),
      ),
  ];

  static final List<({double halfClearance, List<Vector2> pts})> _worldWalls = [
    for (final w in walls)
      (
        halfClearance:
            ((w.id == 'wall_academy_west_south' ||
                    w.id == 'wall_academy_north_east')
                ? 2.4
                : 1.3) *
            TsumaTerrain.worldScale,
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

    if (TsumaAmaterasuLayout.isInsideAmaterasuCourtyard(x, z)) {
      road = 1.0;
      stone = 1.0;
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
    const ws = TsumaTerrain.worldScale;
    for (var i = 0; i < foundations.length; i++) {
      final f = foundations[i];
      if (replacedFoundationIds.contains(f.id)) {
        continue;
      }
      final cx = TsumaTerrain.mapUToX(f.u);
      final cz = TsumaTerrain.mapVToZ(f.v);
      final cosY = math.cos(f.yawRadians);
      final sinY = math.sin(f.yawRadians);
      final fw = f.widthMeters * ws;
      final fd = f.depthMeters * ws;
      final fwh = f.wallHeightMeters * ws;
      final frh = f.roofHeightMeters * ws;
      final hw = fw * 0.5;
      final hd = fd * 0.5;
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
      final sinkDepth = 7.5 + (i % 11) * 0.11;
      final padHeight = sinkDepth + padTopOffset;

      if (f.kind == TsumaFoundationKind.monument) {
        // Carved stone plaza monument / shrine lantern / well pedestal
        final rad = math.max(fw, fd) * 0.42;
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
          height: math.max(1.2, fwh * 0.65),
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
          width: fw,
          height: sinkDepth + 2.6 * ws,
          depth: math.min(1.4 * ws, fd),
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          wallCopingBuilder,
          cx: cx,
          baseY: gy + 2.48 * ws,
          cz: cz,
          width: fw + 0.3,
          height: 0.36 * ws,
          depth: math.min(1.8 * ws, fd + 0.4),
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
          width: fw + 1.2,
          height: sinkDepth + 0.42,
          depth: fd + 1.2,
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          pondBuilder,
          cx: cx,
          baseY: gy + 0.30,
          cz: cz,
          width: fw - 0.6,
          height: 0.22,
          depth: fd - 0.6,
          yaw: f.yawRadians,
        );
        continue;
      }

      if (f.kind == TsumaFoundationKind.skybridge) {
        // Elevated covered timber skybridge spanning an alley between halls
        _addOrientedBox(
          bridgeDeckBuilder,
          cx: cx,
          baseY: gy + 2.6 * ws,
          cz: cz,
          width: fw,
          height: 0.45 * ws,
          depth: fd,
          yaw: f.yawRadians,
        );
        _addOrientedBox(
          bridgeRoofBuilder,
          cx: cx,
          baseY: gy + 4.4 * ws,
          cz: cz,
          width: fw + 0.6,
          height: 0.85 * ws,
          depth: fd + 0.8,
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
        final rad = math.max(fw, fd) * 0.5;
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
          width: fw + 0.5,
          height: padHeight,
          depth: fd + 0.5,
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
          width: math.max(2, fw - 0.9),
          height: 0.22,
          depth: math.max(2, fd - 0.9),
          yaw: f.yawRadians,
          color: sillColor,
          includeBottom: false,
        );
        _addOrientedBox(
          housePadBuilder,
          cx: cx,
          baseY: gy + padTopOffset + 0.22,
          cz: cz,
          width: math.max(1.8, fw - 2.2),
          height: 0.18,
          depth: math.min(1.4, fd * 0.24),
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
            width: fw,
            height: fwh,
            depth: fd,
            yaw: f.yawRadians,
          );
          _addOrientedBox(
            whiteboxRoofBuilder,
            cx: cx,
            baseY: plinthTop + fwh + 0.04,
            cz: cz,
            width: fw + 1.4,
            height: frh * 0.5,
            depth: fd + 1.4,
            yaw: f.yawRadians,
          );
        } else {
          var cursorY = plinthTop;
          final tierWallH = fwh / f.tiers;
          final tierRoofH = frh / f.tiers;
          for (var t = 0; t < f.tiers; t++) {
            final shrink = 1.0 - t * 0.18;
            final tw = fw * shrink;
            final td = fd * shrink;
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

    const s = TsumaAmaterasuLayout.scale;
    const l0Y = TsumaAmaterasuLayout.level0Y;
    const l2Y = TsumaAmaterasuLayout.level2Y;

    // 1. Level 2 Elevated Inner Structure P1 upper stone plaza deck (top
    // 12.96 m, sitting 4 cm below the 13.00 m parapet base) plus solid stone
    // stair-landing aprons bridging S1, S2, and S3 into P1. Flat L0 courtyards
    // (C1, C2, C3, C4, CL1) render directly via warm tiled terrain sandstone.
    final plazaCol = Vector4(0.78, 0.75, 0.69, 1);
    addBoxFR(
      fMin: TsumaAmaterasuLayout.p1FMin + 1.45,
      fMax: TsumaAmaterasuLayout.p1FMax - 1.45,
      rMin: TsumaAmaterasuLayout.p1RMin + 1.45,
      rMax: TsumaAmaterasuLayout.p1RMax - 1.45,
      baseY: l2Y - 0.24,
      height: 0.20,
      color: plazaCol,
    );
    // S1 Grand Staircase top landing apron.
    addBoxFR(
      fMin: TsumaAmaterasuLayout.giantStairEndF + 0.02,
      fMax: TsumaAmaterasuLayout.p1FMin + 1.43,
      rMin: -TsumaAmaterasuLayout.giantStairOuterHalfR,
      rMax: TsumaAmaterasuLayout.giantStairOuterHalfR,
      baseY: l0Y - 0.12,
      height: l2Y - l0Y + 0.10,
      color: plazaCol,
    );
    // S2 and S3 upper SE stair landing aprons.
    const s2HalfSpan =
        TsumaAmaterasuLayout.s2TreadWidth * 0.5 +
        TsumaAmaterasuLayout.s2CurbWidth;
    addBoxFR(
      fMin: TsumaAmaterasuLayout.s2BaseF * s - s2HalfSpan,
      fMax: TsumaAmaterasuLayout.s2BaseF * s + s2HalfSpan,
      rMin: TsumaAmaterasuLayout.p1RMax - 1.43,
      rMax: TsumaAmaterasuLayout.s2RTop - 0.02,
      baseY: l0Y - 0.14,
      height: l2Y - l0Y + 0.12,
      color: plazaCol,
    );
    const s3HalfSpan =
        TsumaAmaterasuLayout.s3TreadWidth * 0.5 +
        TsumaAmaterasuLayout.s3CurbWidth;
    addBoxFR(
      fMin: TsumaAmaterasuLayout.s3BaseF * s - s3HalfSpan,
      fMax: TsumaAmaterasuLayout.s3BaseF * s + s3HalfSpan,
      rMin: TsumaAmaterasuLayout.p1RMax - 1.43,
      rMax: TsumaAmaterasuLayout.s3RTop - 0.02,
      baseY: l0Y - 0.16,
      height: l2Y - l0Y + 0.14,
      color: plazaCol,
    );

    // 2. Single-Mesh Grand Ceremonial Staircase S1 (L0 3.80 m -> L2 13.00 m).
    const stairSteps = 36;
    const stairSpan =
        TsumaAmaterasuLayout.giantStairEndF -
        TsumaAmaterasuLayout.giantStairStartF;
    const stepLen = stairSpan / stairSteps;
    const treadHalfR = TsumaAmaterasuLayout.giantStairTreadWidth * 0.5;
    const outerHalfR = TsumaAmaterasuLayout.giantStairOuterHalfR;
    final treadCol = Vector4(0.76, 0.73, 0.67, 1);
    final curbCol = Vector4(0.58, 0.60, 0.61, 1);

    for (var k = 0; k < stairSteps; k++) {
      final fA = TsumaAmaterasuLayout.giantStairStartF + k * stepLen;
      final fB = TsumaAmaterasuLayout.giantStairStartF + (k + 1) * stepLen;
      final y0 =
          TsumaAmaterasuLayout.giantStairSurfaceY(fA) - (k == 0 ? 0.30 : 0.0);
      final y1 = TsumaAmaterasuLayout.giantStairSurfaceY(fB);
      addQuad(
        pt(fA, y0, -treadHalfR),
        pt(fA, y1, -treadHalfR),
        pt(fA, y1, treadHalfR),
        pt(fA, y0, treadHalfR),
        treadCol,
      );
      addQuad(
        pt(fA, y1, -treadHalfR),
        pt(fB, y1, -treadHalfR),
        pt(fB, y1, treadHalfR),
        pt(fA, y1, treadHalfR),
        treadCol,
      );
    }
    addSlopedBeamFR(
      f0: TsumaAmaterasuLayout.giantStairStartF,
      f1: TsumaAmaterasuLayout.giantStairEndF,
      r0: -outerHalfR,
      r1: -treadHalfR,
      y0Bot: l0Y - 0.45,
      y0Top: l0Y + 0.55,
      y1Bot: l0Y - 0.45,
      y1Top: l2Y + 0.55,
      color: curbCol,
    );
    addSlopedBeamFR(
      f0: TsumaAmaterasuLayout.giantStairStartF,
      f1: TsumaAmaterasuLayout.giantStairEndF,
      r0: treadHalfR,
      r1: outerHalfR,
      y0Bot: l0Y - 0.45,
      y0Top: l0Y + 0.55,
      y1Bot: l0Y - 0.45,
      y1Top: l2Y + 0.55,
      color: curbCol,
    );

    // Stepped stone cheek plinths grounding wide-pillar T5, T6, T7 feet on S1.
    for (var i = 4; i <= 6; i++) {
      final toriiF = TsumaAmaterasuLayout.toriiGateF[i];
      final plinthTopY = TsumaAmaterasuLayout.giantStairSurfaceY(toriiF) + 0.02;
      final baseY = l0Y - 0.38 - (i - 4) * 0.03;
      final height = plinthTopY - baseY;
      for (final side in const [-1.0, 1.0]) {
        addBoxFR(
          fMin: toriiF - 1.65,
          fMax: toriiF + 1.65,
          rMin: side < 0 ? -9.35 : 6.85,
          rMax: side < 0 ? -6.85 : 9.35,
          baseY: baseY,
          height: height,
          color: curbCol,
        );
      }
    }

    // 4. Compact SE Staircases S2 (into broad C2) and S3 (into cloister CL1).
    void addUpperStairInNegR({
      required double fCenter,
      required double treadWidth,
      required double curbWidth,
      required double rFoot,
      required double rTop,
      required double baseBottomOffset,
    }) {
      const upperSteps = 22;
      final rSpan = rFoot - rTop;
      final dr = rSpan / upperSteps;
      const dy = (l2Y - l0Y) / upperSteps;
      final halfW = treadWidth * 0.5;
      final fMin = fCenter - halfW;
      final fMax = fCenter + halfW;

      for (var k = 0; k < upperSteps; k++) {
        final r0 = rFoot - k * dr;
        final r1 = rFoot - (k + 1) * dr;
        final y0 = l0Y + k * dy - (k == 0 ? 0.30 : 0.0);
        final y1 = l0Y + (k + 1) * dy;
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
        yTopBot: l0Y - baseBottomOffset,
        yTopTop: l2Y + 0.48,
        yFootBot: l0Y - baseBottomOffset,
        yFootTop: l0Y + 0.48,
        color: curbCol,
      );
      addSlopedBeamNegR(
        f0: fMax,
        f1: fMax + curbWidth,
        rTop: rTop,
        rFoot: rFoot,
        yTopBot: l0Y - baseBottomOffset,
        yTopTop: l2Y + 0.48,
        yFootBot: l0Y - baseBottomOffset,
        yFootTop: l0Y + 0.48,
        color: curbCol,
      );
    }

    addUpperStairInNegR(
      fCenter: TsumaAmaterasuLayout.s2BaseF * s,
      treadWidth: TsumaAmaterasuLayout.s2TreadWidth,
      curbWidth: TsumaAmaterasuLayout.s2CurbWidth,
      rFoot: TsumaAmaterasuLayout.s2RFoot,
      rTop: TsumaAmaterasuLayout.s2RTop,
      baseBottomOffset: 0.42,
    );
    addUpperStairInNegR(
      fCenter: TsumaAmaterasuLayout.s3BaseF * s,
      treadWidth: TsumaAmaterasuLayout.s3TreadWidth,
      curbWidth: TsumaAmaterasuLayout.s3CurbWidth,
      rFoot: TsumaAmaterasuLayout.s3RFoot,
      rTop: TsumaAmaterasuLayout.s3RTop,
      baseBottomOffset: 0.46,
    );
  }
}
