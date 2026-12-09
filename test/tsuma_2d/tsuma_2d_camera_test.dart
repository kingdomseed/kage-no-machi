import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';

void main() {
  group('Tsuma2dCamera', () {
    const viewport = Size(1280, 720);

    test('round-trips project and screenToWorldXZ across yaw angles', () {
      for (final yaw in [0.0, 0.45, math.pi / 2, math.pi, 4.7]) {
        final cam = Tsuma2dCamera(
          targetX: -42,
          targetZ: 55,
          zoom: 2.3,
          yaw: yaw,
        );
        for (final pt in const [
          (x: 0.0, z: 0.0),
          (x: -120.5, z: 85.25),
          (x: 210.0, z: -140.0),
        ]) {
          final screen = cam.project(pt.x, 0, pt.z, viewport);
          final back = cam.screenToWorldXZ(screen, viewport);
          expect(back.x, closeTo(pt.x, 1e-6));
          expect(back.z, closeTo(pt.z, 1e-6));
        }
      }
    });

    test('depthKey places farther northern points above southern ones', () {
      final cam = Tsuma2dCamera();
      expect(cam.depthKey(0, 100), greaterThan(cam.depthKey(0, -100)));

      // At 180 deg yaw, southern points become farther along look axis
      final flipped = Tsuma2dCamera(yaw: math.pi);
      expect(flipped.depthKey(0, -100), greaterThan(flipped.depthKey(0, 100)));
    });
  });
}
