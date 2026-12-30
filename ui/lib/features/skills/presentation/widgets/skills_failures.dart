import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/toast.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import '../cubit/skills_cubit.dart';

/// Avisa cada comando de skill que o core recusou, com o texto dele.
class SkillsFailures extends StatefulWidget {
  const SkillsFailures({required this.child, super.key});

  final Widget child;

  @override
  State<SkillsFailures> createState() => _SkillsFailuresState();
}

class _SkillsFailuresState extends State<SkillsFailures> {
  StreamSubscription<SkillsError>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = context.read<SkillsCubit>().failures.listen((error) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.danger,
        title: 'Não deu certo',
        description: switch (error) {
          SkillsRefused(:final message) => message,
          SkillsOffline() => 'O app perdeu a conexão com o core.',
        },
      );
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
