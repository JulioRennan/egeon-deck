import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/change_set.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/review_changes.dart';

part 'commits_state.dart';

/// Os commits da bancada, na lateral.
class CommitsCubit extends Cubit<CommitsState> {
  CommitsCubit({required this._review}) : super(const CommitsLoading()) {
    load();
  }

  final ReviewChanges _review;

  Future<void> load() async {
    try {
      final log = await _review.commits();
      if (!isClosed) emit(CommitsShown(log));
    } on FilesError {
      // A lista que já está à vista continua valendo; a volta da conexão ou a
      // próxima mudança do git pede de novo.
    }
  }
}
