import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class SnippetMapper {
  const SnippetMapper._();

  static CommandSnippetEntity toDomain(CommandSnippetDto dto) {
    return CommandSnippetEntity(
      id: dto.id,
      group: dto.group,
      command: dto.command,
      label: dto.label,
      hostId: dto.hostId,
      pinned: dto.pinned,
      useCount: dto.useCount,
      lastUsedAt: dto.lastUsedAt.toInt(),
      updatedAt: dto.updatedAt.toInt(),
    );
  }

  static CommandSnippetDto toDto(CommandSnippetEntity entity) {
    return CommandSnippetDto(
      id: entity.id,
      group: entity.group,
      command: entity.command,
      label: entity.label,
      hostId: entity.hostId,
      pinned: entity.pinned,
      useCount: entity.useCount,
      lastUsedAt: entity.lastUsedAt,
      updatedAt: entity.updatedAt,
    );
  }
}
