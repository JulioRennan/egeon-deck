import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_client/features/chat/domain/repository/chat_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../commons/widgets/attempt.dart';
import '../../../core/adapters/injector.dart';
import '../../access/presentation/cubit/guard_cubit.dart';

/// Responde a um pedido, passando antes pela biometria se ela estiver ligada.
/// Falso se não foi.
Future<bool> answerAsk(
  BuildContext context,
  String bench,
  PermissionRequest ask, {
  String? answer,
  String? choice,
  Map<String, List<String>>? answers,
}) async {
  if (!await context.read<GuardCubit>().lets(answer)) return false;
  if (!context.mounted) return false;
  return attempt(
    context,
    () => inject<ChatRepository>().answerPermission(
      bench,
      ask.id,
      answer: answer,
      choice: choice,
      answers: answers,
    ),
  );
}
