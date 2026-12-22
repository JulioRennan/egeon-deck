import '../repository/shell_repository.dart';

class ShowBadge {
  const ShowBadge(this._repository);

  final ShellRepository _repository;

  Future<void> call(int count) => _repository.showBadge(count);
}
