import 'dart:async';

import 'package:egeon_ds/commons/widgets/eg/button.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/cubits/session_cubit.dart';
import '../../core/domain/errors/remote_trouble.dart';

/// A faixa do topo quando o computador não está no ar: o que houve e, se
/// depender de você, o botão. No ar, some.
class LinkBanner extends StatelessWidget {
  const LinkBanner({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<SessionCubit, SessionState>(
    builder: (context, state) => switch (state) {
      SessionPaired(online: false, :final trouble) => _Strip(trouble),
      _ => const SizedBox.shrink(),
    },
  );
}

class _Strip extends StatelessWidget {
  const _Strip(this.trouble);

  final RemoteTrouble? trouble;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final trouble = this.trouble;
    final stopped = trouble?.isFinal ?? false;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('link-banner'),
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: [
            if (stopped)
              EgIcon(EgIcons.alert, color: c.danger)
            else
              const Spinner(size: 16),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trouble?.title ?? 'Conectando…',
                    style: EgeonType.label.copyWith(color: c.textPrimary),
                  ),
                  if (trouble != null)
                    Text(
                      trouble.hint,
                      style: EgeonType.small.copyWith(color: c.textSecondary),
                    ),
                ],
              ),
            ),
            if (trouble != null) ...[
              const SizedBox(width: 8),
              Button(
                label: switch (trouble) {
                  RemoteTrouble.revoked => 'Parear',
                  _ when stopped => 'Conectar',
                  _ => 'Tentar já',
                },
                kind: ButtonKind.ghost,
                size: ButtonSize.lg,
                onPressed: () {
                  final session = context.read<SessionCubit>();
                  if (trouble != RemoteTrouble.revoked) return session.retry();
                  // A tela de parear é a primeira da pilha.
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  unawaited(session.forget());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
