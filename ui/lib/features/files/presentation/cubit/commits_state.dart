part of 'commits_cubit.dart';

sealed class CommitsState {
  const CommitsState();
}

final class CommitsLoading extends CommitsState {
  const CommitsLoading();
}

final class CommitsShown extends CommitsState {
  const CommitsShown(this.log);

  final CommitLog log;
}
