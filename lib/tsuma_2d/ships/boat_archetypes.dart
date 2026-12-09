import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:material_ui/material_ui.dart';

enum BoatArchetypeId {
  wasenSkiff,
  merchantTwinSail,
  estuarySailer,
  harborLighter,
  yakatabuneBarge,
}

class BoatArchetype {
  const new({
    required this.id,
    required this.displayName,
    required this.lengthMeters,
    required this.beamMeters,
    required this.hullHeightMeters,
    required this.mastCount,
    required this.sailHeightMeters,
    required this.sailChordFactor,
    required this.sailBelly,
    required this.hasCabin,
    required this.hasBowspritSail,
    required this.defaultSailTint,
    required this.hullBaseColor,
    required this.hullLightColor,
    required this.deckColor,
    required this.crewCount,
  });

  final BoatArchetypeId id;
  final String displayName;
  final double lengthMeters;
  final double beamMeters;
  final double hullHeightMeters;
  final int mastCount;
  final double sailHeightMeters;
  final double sailChordFactor;
  final double sailBelly;
  final bool hasCabin;
  final bool hasBowspritSail;
  final Color defaultSailTint;
  final Color hullBaseColor;
  final Color hullLightColor;
  final Color deckColor;
  final int crewCount;

  static const BoatArchetype wasenSkiff = BoatArchetype(
    id: BoatArchetypeId.wasenSkiff,
    displayName: 'Wasen River Skiff',
    lengthMeters: 8.5,
    beamMeters: 2.2,
    hullHeightMeters: 1.4,
    mastCount: 1,
    sailHeightMeters: 4.4,
    sailChordFactor: 0.72,
    sailBelly: 0.32,
    hasCabin: false,
    hasBowspritSail: false,
    defaultSailTint: Color(0xFFD9CFAF),
    hullBaseColor: Color(0xFF5A4537),
    hullLightColor: Color(0xFF725847),
    deckColor: Color(0xFF8C7256),
    crewCount: 2,
  );

  static const BoatArchetype merchantTwinSail = BoatArchetype(
    id: BoatArchetypeId.merchantTwinSail,
    displayName: 'Crane Twin-Sail Merchant',
    lengthMeters: 14,
    beamMeters: 3.6,
    hullHeightMeters: 2.3,
    mastCount: 2,
    sailHeightMeters: 9.8,
    sailChordFactor: 0.92,
    sailBelly: 0.45,
    hasCabin: false,
    hasBowspritSail: true,
    defaultSailTint: Color(0xFF4B6D96),
    hullBaseColor: Color(0xFF584237),
    hullLightColor: Color(0xFF715648),
    deckColor: Color(0xFF8F7254),
    crewCount: 3,
  );

  static const BoatArchetype estuarySailer = BoatArchetype(
    id: BoatArchetypeId.estuarySailer,
    displayName: 'SW Estuary Broad-Sailer',
    lengthMeters: 16.5,
    beamMeters: 4.1,
    hullHeightMeters: 2.6,
    mastCount: 3,
    sailHeightMeters: 11.2,
    sailChordFactor: 1.04,
    sailBelly: 0.56,
    hasCabin: false,
    hasBowspritSail: true,
    defaultSailTint: Color(0xFF9C4B38),
    hullBaseColor: Color(0xFF5D4438),
    hullLightColor: Color(0xFF785A4B),
    deckColor: Color(0xFF947758),
    crewCount: 4,
  );

  static const BoatArchetype harborLighter = BoatArchetype(
    id: BoatArchetypeId.harborLighter,
    displayName: 'Harbor Reefed Lighter',
    lengthMeters: 11.5,
    beamMeters: 3.1,
    hullHeightMeters: 2,
    mastCount: 2,
    sailHeightMeters: 6.4,
    sailChordFactor: 0.78,
    sailBelly: 0.30,
    hasCabin: false,
    hasBowspritSail: false,
    defaultSailTint: Color(0xFFD5C8A6),
    hullBaseColor: Color(0xFF60493B),
    hullLightColor: Color(0xFF795E4D),
    deckColor: Color(0xFF8D7458),
    crewCount: 2,
  );

  static const BoatArchetype yakatabuneBarge = BoatArchetype(
    id: BoatArchetypeId.yakatabuneBarge,
    displayName: 'Noble Yakatabune Barge',
    lengthMeters: 25,
    beamMeters: 5.2,
    hullHeightMeters: 2.7,
    mastCount: 0,
    sailHeightMeters: 0,
    sailChordFactor: 0,
    sailBelly: 0,
    hasCabin: true,
    hasBowspritSail: false,
    defaultSailTint: Color(0xFF4B6D96),
    hullBaseColor: Color(0xFF4D3A30),
    hullLightColor: Color(0xFF674F41),
    deckColor: Color(0xFF866A4E),
    crewCount: 3,
  );

  static const List<BoatArchetype> all = [
    wasenSkiff,
    merchantTwinSail,
    estuarySailer,
    harborLighter,
    yakatabuneBarge,
  ];

  static BoatArchetype forBoat(Tsuma2dBoat boat) {
    if (boat.hasCabin || boat.id.contains('barge')) {
      return yakatabuneBarge;
    }
    if (boat.id.contains('estuary')) {
      return estuarySailer;
    }
    if (boat.id.contains('inner_basin') || boat.id.contains('lighter')) {
      return harborLighter;
    }
    if (boat.id.contains('merchant') || boat.id.contains('peninsula')) {
      return merchantTwinSail;
    }
    return wasenSkiff;
  }
}
