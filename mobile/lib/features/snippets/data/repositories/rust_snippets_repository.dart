import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/snippets/data/mappers/snippet_mapper.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/snippets/domain/repositories/snippets_repository.dart';
import 'package:sterm_mobile/src/rust/api/vault.dart' as vault_api;

class RustSnippetsRepository implements SnippetsRepository {
  const RustSnippetsRepository();

  @override
  Future<Result<CommandSnippetEntity>> upsertSnippet(
    CommandSnippetEntity snippet,
  ) => guardRustCall(() async {
    final dto = await vault_api.upsertSnippet(
      snippet: SnippetMapper.toDto(snippet),
    );
    return SnippetMapper.toDomain(dto);
  });

  @override
  Future<Result<CommandSnippetEntity>> recordUsage({
    required String command,
    String? hostId,
  }) => guardRustCall(() async {
    final dto = await vault_api.recordSnippetUsage(
      command: command,
      hostId: hostId,
    );
    return SnippetMapper.toDomain(dto);
  });

  @override
  Future<Result<void>> deleteSnippet(String snippetId) =>
      guardRustCall(() => vault_api.deleteSnippet(snippetId: snippetId));
}
