class PhotoEntry<T> {
  final T photo;
  final String caption;
  final DateTime timestamp;
  final double latitude, longitude, altitude, accuracy;
  const PhotoEntry({
    required this.photo,
    required this.caption,
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.accuracy,
  });
  Map<String, Object> toJson() => {
    'caption': caption,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
    'altitude': altitude,
    'accuracy': accuracy,
  };
  factory PhotoEntry.fromJson(T photo, Map<String, dynamic> data) => PhotoEntry(
    photo: photo,
    caption: data['caption'] as String,
    timestamp: DateTime.parse(data['timestamp'] as String).toLocal(),
    latitude: data['latitude'] as double,
    longitude: data['longitude'] as double,
    altitude: data['altitude'] as double,
    accuracy: data['accuracy'] as double,
  );
}
