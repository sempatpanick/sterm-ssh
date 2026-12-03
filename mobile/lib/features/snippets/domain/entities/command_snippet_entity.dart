class CommandSnippetEntity {
  const CommandSnippetEntity({
    required this.id,
    this.group,
    required this.command,
    this.label,
    this.hostId,
    this.pinned = false,
    this.useCount = 0,
    required this.lastUsedAt,
    required this.updatedAt,
  });

  final String id;
  final String? group;
  final String command;
  final String? label;
  final String? hostId;
  final bool pinned;
  final int useCount;
  final int lastUsedAt;
  final int updatedAt;

  String get displayTitle =>
      label != null && label!.trim().isNotEmpty ? label! : command;

  CommandSnippetEntity copyWith({
    String? id,
    String? group,
    String? command,
    String? label,
    String? hostId,
    bool? pinned,
    int? useCount,
    int? lastUsedAt,
    int? updatedAt,
  }) {
    return CommandSnippetEntity(
      id: id ?? this.id,
      group: group ?? this.group,
      command: command ?? this.command,
      label: label ?? this.label,
      hostId: hostId ?? this.hostId,
      pinned: pinned ?? this.pinned,
      useCount: useCount ?? this.useCount,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
