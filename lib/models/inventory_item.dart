// lib/models/inventory_item.dart

import 'base_model.dart';

class InventoryItem with BaseModel {
  @override
  int? id;
  final String sku;
  final String name;
  final String category;
  final int quantity;
  final String unit;
  final int? locationId;
  final int? partyId; // owning party (for loans against stock); null = house stock
  final int? expiryDate; // epoch ms
  final double? minTemp;
  final double? maxTemp;
  final double? currentTemp;
  final double? humidity;
  final String status;
  @override
  int? createdAt;
  @override
  int? updatedAt;

  InventoryItem({
    this.id,
    required this.sku,
    required this.name,
    required this.category,
    required this.quantity,
    required this.unit,
    this.locationId,
    this.partyId,
    this.expiryDate,
    this.minTemp,
    this.maxTemp,
    this.currentTemp,
    this.humidity,
    this.status = 'IN_STOCK',
    this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      ...baseToMap(),
      'sku': sku,
      'name': name,
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'location_id': locationId,
      'party_id': partyId,
      'expiry_date': expiryDate,
      'min_temp': minTemp,
      'max_temp': maxTemp,
      'current_temp': currentTemp,
      'humidity': humidity,
      'status': status,
    };
  }

  factory InventoryItem.fromMap(Map<String, dynamic> m) {
    return InventoryItem(
      id: m['id'] as int?,
      sku: m['sku'] as String? ?? '',
      name: m['name'] as String? ?? '',
      category: m['category'] as String? ?? '',
      quantity: m['quantity'] as int? ?? 0,
      unit: m['unit'] as String? ?? '',
      locationId: m['location_id'] as int?,
      partyId: (m['party_id'] as num?)?.toInt(),
      expiryDate: m['expiry_date'] as int?,
      minTemp: (m['min_temp'] as num?)?.toDouble(),
      maxTemp: (m['max_temp'] as num?)?.toDouble(),
      currentTemp: (m['current_temp'] as num?)?.toDouble(),
      humidity: (m['humidity'] as num?)?.toDouble(),
      status: m['status'] as String? ?? 'IN_STOCK',
      createdAt: m['created_at'] as int?,
      updatedAt: m['updated_at'] as int?,
    );
  }
}
