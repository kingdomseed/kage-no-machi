import 'dart:math' as math;
import 'dart:ui' show Canvas, Offset, Size;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';

typedef Tsuma2dDrawItem = ({double depth, void Function(Canvas canvas) draw});

typedef Tsuma2dPreset = ({
  String id,
  String label,
  double targetX,
  double targetZ,
  double zoom,
  double yaw,
});

typedef Tsuma2dQuadrantBox = ({
  String id,
  String label,
  double uMin,
  double vMin,
  double uMax,
  double vMax,
});

class Tsuma2dCamera {
  new({
    this.targetX = 0.0,
    this.targetZ = -25.0,
    this.zoom = 1.22,
    this.yaw = 0.0,
    this.pitchRatio = 0.62,
    this.heightScale = 0.78,
    this.shadowDirX = -0.34,
    this.shadowDirZ = -0.50,
    this.sunX = 0.5396,
    this.sunZ = 0.6096,
  });

  double targetX;
  double targetZ;
  double zoom;
  double yaw;
  final double pitchRatio;
  final double heightScale;
  final double shadowDirX;
  final double shadowDirZ;
  final double sunX;
  final double sunZ;

  static const double minZoom = 0.032;
  static const double maxZoom = 8.5;

  /// Projects world coordinates into Tsuma-local coordinates while preserving
  /// screen-space projection and depth ordering to machine precision.
  Tsuma2dCamera toTsumaLocalCamera() {
    final t = CourtsOfStoneData.worldToTsumaLocal(targetX, targetZ);
    final c = math.cos(CourtsOfStoneData.tsumaWorldYaw);
    final s = math.sin(CourtsOfStoneData.tsumaWorldYaw);
    return Tsuma2dCamera(
      targetX: t.x,
      targetZ: t.z,
      zoom: zoom,
      yaw: yaw + CourtsOfStoneData.tsumaWorldYaw,
      pitchRatio: pitchRatio,
      heightScale: heightScale,
      shadowDirX: shadowDirX * c + shadowDirZ * s,
      shadowDirZ: -shadowDirX * s + shadowDirZ * c,
      sunX: sunX * c + sunZ * s,
      sunZ: -sunX * s + sunZ * c,
    );
  }

  static final List<Tsuma2dPreset> presets = [
    (
      id: 'overview',
      label: 'Tsuma Overview',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.50, 0.54).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.50, 0.54).z,
      zoom: 1.12,
      yaw: 0.0,
    ),
    (
      id: 'kakita_region',
      label: 'Northern Crane',
      targetX: CourtsOfStoneData.fxToWorldX(0.515),
      targetZ: CourtsOfStoneData.fyToWorldZ(0.148),
      zoom: 0.19,
      yaw: 0.0,
    ),
    (
      id: 'courts_of_stone',
      label: 'Courts of Stone',
      targetX: CourtsOfStoneData.fxToWorldX(0.485),
      targetZ: CourtsOfStoneData.fyToWorldZ(0.475),
      zoom: 0.033,
      yaw: 0.0,
    ),
    (
      id: 'harbor_boats',
      label: 'Harbor & Ships',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.39, 0.83).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.39, 0.83).z,
      zoom: 2.65,
      yaw: 0.0,
    ),
    (
      id: 'central_sake_house',
      label: 'Sake House & Market',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.49, 0.64).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.49, 0.64).z,
      zoom: 2.95,
      yaw: 0.0,
    ),
    (
      id: 'amaterasu_shrine',
      label: 'Temple to Amaterasu',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.42, 0.39).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.42, 0.39).z,
      zoom: 2.55,
      yaw: 0.0,
    ),
    (
      id: 'west_gate_estates',
      label: 'West Gate & Estates',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.21, 0.51).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.21, 0.51).z,
      zoom: 2.65,
      yaw: 0.0,
    ),
    (
      id: 'academy_east',
      label: 'Kakita Academy',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.80, 0.62).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.80, 0.62).z,
      zoom: 2.45,
      yaw: 0.0,
    ),
    (
      id: 'rotated_harbor',
      label: 'Tsuma Poster',
      targetX: CourtsOfStoneData.tsumaUvToWorld(0.50, 0.54).x,
      targetZ: CourtsOfStoneData.tsumaUvToWorld(0.50, 0.54).z,
      zoom: 1.12,
      yaw: -CourtsOfStoneData.tsumaWorldYaw,
    ),
  ];

  static const List<Tsuma2dQuadrantBox> quadrantBoxes = [
    (
      id: 'q1',
      label: 'Q1 NW Estates',
      uMin: 0.10,
      vMin: 0.35,
      uMax: 0.38,
      vMax: 0.57,
    ),
    (
      id: 'q2',
      label: 'Q2 Amaterasu',
      uMin: 0.27,
      vMin: 0.29,
      uMax: 0.52,
      vMax: 0.55,
    ),
    (
      id: 'q3',
      label: 'Q3 West Town',
      uMin: 0.09,
      vMin: 0.52,
      uMax: 0.42,
      vMax: 0.81,
    ),
    (
      id: 'q4',
      label: 'Q4 NE Shrine',
      uMin: 0.45,
      vMin: 0.34,
      uMax: 0.75,
      vMax: 0.57,
    ),
    (
      id: 'q5',
      label: 'Q5 Central West',
      uMin: 0.36,
      vMin: 0.51,
      uMax: 0.54,
      vMax: 0.80,
    ),
    (
      id: 'q6',
      label: 'Q6 Central East',
      uMin: 0.49,
      vMin: 0.52,
      uMax: 0.72,
      vMax: 0.78,
    ),
    (
      id: 'q7',
      label: 'Q7 East Academy',
      uMin: 0.67,
      vMin: 0.44,
      uMax: 0.95,
      vMax: 0.77,
    ),
    (
      id: 'q8',
      label: 'Q8 South Harbor',
      uMin: 0.16,
      vMin: 0.72,
      uMax: 0.76,
      vMax: 0.93,
    ),
  ];

  void frameUvBox(
    double uMin,
    double vMin,
    double uMax,
    double vMax,
    Size viewport,
  ) {
    final centerU = (uMin + uMax) * 0.5;
    final centerV = (vMin + vMax) * 0.5;
    final wTarget = CourtsOfStoneData.tsumaUvToWorld(centerU, centerV);
    targetX = wTarget.x;
    targetZ = wTarget.z;
    yaw = -CourtsOfStoneData.tsumaWorldYaw;
    final worldW = (uMax - uMin) * TsumaMapData.mapSpanX;
    final worldH = (vMax - vMin) * TsumaMapData.mapSpanZ;
    final zoomX = viewport.width / math.max(1, worldW);
    final zoomZ = viewport.height / math.max(1, worldH * pitchRatio);
    zoom = math.min(zoomX, zoomZ).clamp(minZoom, maxZoom);
  }

  void applyPreset(Tsuma2dPreset preset) {
    targetX = preset.targetX;
    targetZ = preset.targetZ;
    zoom = preset.zoom.clamp(minZoom, maxZoom);
    yaw = preset.yaw;
  }

  void panByScreenDelta(Offset delta) {
    final rx = -delta.dx / zoom;
    final rz = delta.dy / (zoom * pitchRatio);
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    targetX = (targetX + rx * c + rz * s).clamp(-14600.0, 12600.0);
    targetZ = (targetZ - rx * s + rz * c).clamp(-30800.0, 4800.0);
  }

  void zoomAtScreenPoint(double factor, Offset screenPos, Size viewport) {
    final before = screenToWorldXZ(screenPos, viewport);
    zoom = (zoom * factor).clamp(minZoom, maxZoom);
    final after = screenToWorldXZ(screenPos, viewport);
    targetX = (targetX + before.x - after.x).clamp(-14600.0, 12600.0);
    targetZ = (targetZ + before.z - after.z).clamp(-30800.0, 4800.0);
  }

  ({double rx, double rz}) toCameraPlane(double x, double z) {
    final dx = x - targetX;
    final dz = z - targetZ;
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return (rx: dx * c - dz * s, rz: dx * s + dz * c);
  }

  Offset project(double x, double y, double z, Size viewport) {
    final p = toCameraPlane(x, z);
    final sx = viewport.width * 0.5 + p.rx * zoom;
    final sy =
        viewport.height * 0.5 -
        p.rz * zoom * pitchRatio -
        y * zoom * heightScale;
    return Offset(sx, sy);
  }

  /// Depth sort key along the camera look axis: larger values are farther
  /// from the viewer and should be painted first.
  double depthKey(double x, double z) => toCameraPlane(x, z).rz;

  ({double x, double z}) screenToWorldXZ(Offset screenPos, Size viewport) {
    final rx = (screenPos.dx - viewport.width * 0.5) / zoom;
    final rz = -(screenPos.dy - viewport.height * 0.5) / (zoom * pitchRatio);
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return (x: targetX + rx * c + rz * s, z: targetZ - rx * s + rz * c);
  }
}
