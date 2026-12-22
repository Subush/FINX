class ChecklistItem {
  final String id;
  final String? nodeId;
  final String? practicalId;
  final String text;
  final bool isChecked;
  final int orderIndex;
  final String createdAt;
  final String updatedAt;

  const ChecklistItem({
    required this.id,
    this.nodeId,
    this.practicalId,
    required this.text,
    this.isChecked = false,
    this.orderIndex = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  ChecklistItem copyWith({String? text, bool? isChecked, int? orderIndex, String? updatedAt}) =>
      ChecklistItem(
        id: id,
        nodeId: nodeId,
        practicalId: practicalId,
        text: text ?? this.text,
        isChecked: isChecked ?? this.isChecked,
        orderIndex: orderIndex ?? this.orderIndex,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'node_id': nodeId,
        'practical_id': practicalId,
        'text': text,
        'is_checked': isChecked ? 1 : 0,
        'order_index': orderIndex,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory ChecklistItem.fromMap(Map<String, Object?> map) => ChecklistItem(
        id: map['id'] as String,
        nodeId: map['node_id'] as String?,
        practicalId: map['practical_id'] as String?,
        text: map['text'] as String? ?? '',
        isChecked: (map['is_checked'] as num?)?.toInt() == 1,
        orderIndex: (map['order_index'] as num?)?.toInt() ?? 0,
        createdAt: map['created_at'] as String? ?? '',
        updatedAt: map['updated_at'] as String? ?? '',
      );
}
