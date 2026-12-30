class TrafficSignInfo {
  final String id;
  final String group;
  final String name;
  final String meaning;
  final String shape;
  final String symbol;
  final String memoryTip;

  /// İçindeki resim (çizim anahtarı); boşsa [symbol] yazılır.
  final String art;

  /// Resmî numarası (ör. Zeichen 206, RVV B6).
  final String code;

  const TrafficSignInfo({
    required this.id,
    required this.group,
    required this.name,
    required this.meaning,
    required this.shape,
    required this.symbol,
    required this.memoryTip,
    this.art = '',
    this.code = '',
  });

  factory TrafficSignInfo.fromJson(Map<String, dynamic> json) => TrafficSignInfo(
        id: json['id'] as String,
        group: json['group'] as String,
        name: json['name'] as String,
        meaning: json['meaning'] as String,
        shape: json['shape'] as String,
        symbol: (json['symbol'] ?? '') as String,
        memoryTip: (json['memory_tip'] ?? '') as String,
        art: (json['art'] ?? '') as String,
        code: (json['code'] ?? '') as String,
      );
}
