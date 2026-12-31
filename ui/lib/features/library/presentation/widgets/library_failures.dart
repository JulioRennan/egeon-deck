import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/failure_toasts.dart';
import 'package:egeon_client/features/library/domain/errors/library_error.dart';
import '../cubit/library_cubit.dart';

/// Avisa cada comando da biblioteca que o core recusou, com o texto dele.
class LibraryFailures extends StatelessWidget {
  const LibraryFailures({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => FailureToasts<LibraryError>(
    failures: context.read<LibraryCubit>().failures,
    refusal: (error) => switch (error) {
      LibraryRefused(:final message) => message,
      LibraryOffline() => null,
    },
    child: child,
  );
}
