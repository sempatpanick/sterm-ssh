import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/snippets/domain/repositories/snippets_repository.dart';

class UpsertSnippet {
  const UpsertSnippet(this._repo);
  final SnippetsRepository _repo;

  Future<Result<CommandSnippetEntity>> call(
    CommandSnippetEntity snippet,
  ) async {
    if (snippet.command.trim().isEmpty) {
      return const Failure<CommandSnippetEntity>(
        UnexpectedFailure('Snippet command cannot be empty.'),
      );
    }
    return _repo.upsertSnippet(
      snippet.copyWith(command: snippet.command.trim()),
    );
  }
}

class RecordSnippetUsage {
  const RecordSnippetUsage(this._repo);
  final SnippetsRepository _repo;

  Future<Result<CommandSnippetEntity>> call({
    required String command,
    String? hostId,
  }) => _repo.recordUsage(command: command, hostId: hostId);
}

class DeleteSnippet {
  const DeleteSnippet(this._repo);
  final SnippetsRepository _repo;

  Future<Result<void>> call(String snippetId) => _repo.deleteSnippet(snippetId);
}
