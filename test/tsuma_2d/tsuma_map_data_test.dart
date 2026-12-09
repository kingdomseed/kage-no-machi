import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_landscape_renderer.dart';

void main() {
  group('TsumaMapData', () {
    test('contains complete extracted Tsuma entity counts', () {
      expect(TsumaMapData.worldScale, 1.35);
      expect(TsumaMapData.buildings.length, greaterThanOrEqualTo(220));
      expect(TsumaMapData.spans.length, 21);
      expect(TsumaMapData.gates.length, 20);
      expect(TsumaMapData.walls.length, 8);
      expect(TsumaMapData.plazas.length, 7);
      expect(TsumaMapData.boats.length, 7);
      expect(TsumaMapData.mountainSpiresUV.length, 19);
    });

    test('water SDF separates rivers, harbor basin, and dry peninsulas', () {
      // Center of Gate of Tsuma West River channel (u=0.138, v=0.570)
      final westRiver = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.138),
        TsumaMapData.mapVToZ(0.570),
      );
      expect(westRiver.signedDist, lessThan(0));

      // Center of Central Harbor basin (u=0.402, v=0.842)
      final harbor = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.402),
        TsumaMapData.mapVToZ(0.842),
      );
      expect(harbor.signedDist, lessThan(0));

      // Pagoda Peninsula dry land (u=0.312, v=0.844)
      final peninsula = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.312),
        TsumaMapData.mapVToZ(0.844),
      );
      expect(peninsula.signedDist, greaterThan(0));

      // Poisoned Water Sake House ground (u=0.546, v=0.614)
      final sakeHouse = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.546),
        TsumaMapData.mapVToZ(0.614),
      );
      expect(sakeHouse.signedDist, greaterThan(0));
    });

    test('flora generator places crags and trees on valid dry ground', () {
      final flora = TsumaLandscapeRenderer.flora;
      expect(flora, isNotEmpty);
      for (final f in flora) {
        if (f.kind != Tsuma2dFloraKind.crag) {
          final wf = TsumaMapData.sampleWaterField(f.x, f.z);
          expect(wf.signedDist, greaterThan(1.5));
        }
      }
    });
  });
}
