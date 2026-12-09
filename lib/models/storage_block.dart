// lib/models/storage_block.dart

import 'base_model.dart';

/// Grid dimensions of a floor plan on the storage map.
abstract final class StorageMapLayout {
  static const int cols = 12;
  static const int rows = 8;
}

/// A chamber/hall ("block") on one floor of the cold storage.
///
/// Blocks are the top level of the location hierarchy:
/// Floor -> Block (chamber/hall) -> StorageLocation (rack-shelf-bin)
/// -> InventoryItem. The grid_* fields position the block rectangle
/// on its floor plan (in grid cells, see [StorageMapLayout]).
class StorageBlock with BaseModel {
  @override
  int? id;
  final String code;
  final String name;
  final String floor;
  final String zone;
  final double? tempMin;
  final double? tempMax;
  final double capacity;
  final double currentUtilization;
  final int gridX;
  final int gridY;
  final int gridW;
  final int gridH;
  @override
  int? createdAt;
  @override
  int? updatedAt;

  StorageBlock({
    this.id,
    required this.code,
    required this.name,
    required this.floor,
    required this.zone,
    this.tempMin,
    this.tempMax,
    this.capacity = 0,
    this.currentUtilization = 0,
    this.gridX = 0,
    this.gridY = 0,
    this.gridW = 4,
    this.gridH = 3,
    this.createdAt,
    this.updatedAt,
  });

  /// Standard temperature zones used across the facility.
  static const List<String> zones = [
    'Deep Frozen',
    'Frozen',
    'Chill',
    'Controlled',
    'Ambient',
  ];

  /// Fraction of capacity in use, clamped to 0..1.
  double get utilizationRatio {
    if (capacity <= 0) return 0;
    return (currentUtilization / capacity).clamp(0.0, 1.0);
  }

  double get freeCapacity => capacity > currentUtilization ? capacity - currentUtilization : 0;

  String get tempRangeLabel {
    if (tempMin == null && tempMax == null) return zone;
    final min = tempMin == null ? '…' : tempMin!.toStringAsFixed(tempMin == tempMin!.roundToDouble() ? 0 : 1);
    final max = tempMax == null ? '…' : tempMax!.toStringAsFixed(tempMax == tempMax!.roundToDouble() ? 0 : 1);
    return '$min°C to $max°C';
  }

  Map<String, dynamic> toMap() {
    return {
      ...baseToMap(),
      'code': code,
      'name': name,
      'floor': floor,
      'zone': zone,
      'temp_min': tempMin,
      'temp_max': tempMax,
      'capacity': capacity,
      'current_utilization': currentUtilization,
      'grid_x': gridX,
      'grid_y': gridY,
      'grid_w': gridW,
      'grid_h': gridH,
    };
  }

  factory StorageBlock.fromMap(Map<String, dynamic> m) {
    return StorageBlock(
      id: m['id'] as int?,
      code: (m['code'] as String?) ?? '',
      name: (m['name'] as String?) ?? '',
      floor: (m['floor'] as String?) ?? '',
      zone: (m['zone'] as String?) ?? '',
      tempMin: (m['temp_min'] as num?)?.toDouble(),
      tempMax: (m['temp_max'] as num?)?.toDouble(),
      capacity: (m['capacity'] as num?)?.toDouble() ?? 0,
      currentUtilization: (m['current_utilization'] as num?)?.toDouble() ?? 0,
      gridX: (m['grid_x'] as num?)?.toInt() ?? 0,
      gridY: (m['grid_y'] as num?)?.toInt() ?? 0,
      gridW: (m['grid_w'] as num?)?.toInt() ?? 4,
      gridH: (m['grid_h'] as num?)?.toInt() ?? 3,
      createdAt: m['created_at'] as int?,
      updatedAt: m['updated_at'] as int?,
    );
  }
}
