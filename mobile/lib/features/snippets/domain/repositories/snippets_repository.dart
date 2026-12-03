import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';

abstract interface class SnippetsRepository {
  Future<Result<CommandSnippetEntity>> upsertSnippet(
    CommandSnippetEntity snippet,
  );
  Future<Result<CommandSnippetEntity>> recordUsage({
    required String command,
    String? hostId,
  });
  Future<Result<void>> deleteSnippet(String snippetId);
}
