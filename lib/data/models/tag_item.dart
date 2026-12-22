class TagItem {
  final String id;
  final String name;
  final String colorHex;
  final String createdAt;

  const TagItem({
    required this.id,
    required this.name,
    this.colorHex = '#64A6AB',
    required this.createdAt,
  });

  TagItem copyWith({
    String? name,
    String? colorHex,
  }) =>
      TagItem(
        id: id,
        name: name ?? this.name,
        colorHex: colorHex ?? this.colorHex,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'color_hex': colorHex,
        'created_at': createdAt,
      };

  factory TagItem.fromMap(Map<String, Object?> map) => TagItem(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        colorHex: map['color_hex'] as String? ?? '#64A6AB',
        createdAt: map['created_at'] as String? ?? '',
      );
}
