import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/agent_name.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skill_document_cubit.dart';
import '../cubit/skills_cubit.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_tiles.dart';

/// Uma skill aberta a partir do card ou do chat: em que agentes ela vale, o
/// começo do `SKILL.md` e tirar da bancada. Cada mudança vai na hora.
class SkillDetailView extends StatelessWidget {
  const SkillDetailView({
    required this.board,
    required this.name,
    required this.benchName,
    required this.onBack,
    required this.onEdit,
    this.benchColor,
    this.agentStatus,
    this.backLabel = 'Biblioteca',
    super.key,
  });

  /// O ponto de estado de cada agente, que é do canvas: quem o monta é a casca.
  final Widget Function(String node)? agentStatus;

  /// Para onde o voltar leva: no chat, de volta às skills da conversa.
  final String backLabel;

  final SkillsBoard board;
  final String name;
  final String benchName;
  final Color? benchColor;
  final VoidCallback onBack;
  final ValueChanged<String> onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final skill = board.skill(name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: EgeonColors.overlay6)),
          ),
          child: SizedBox(
            height: EgeonSpace.s12,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _TextLink(
                  key: const ValueKey('skill-detail-back'),
                  label: backLabel,
                  icon: EgIcons.chevronLeft,
                  color: c.textSecondary,
                  onPressed: onBack,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: skill == null
              ? Center(
                  child: Text(
                    'A skill "$name" saiu da biblioteca.',
                    style: EgeonType.small.copyWith(color: c.textMuted),
                  ),
                )
              : _body(context, skill),
        ),
        if (skill != null) _footer(context, skill),
      ],
    );
  }

  Widget _body(BuildContext context, SkillEntry skill) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final shared = board.workbench.linked.contains(name);
    final benchOff = board.workbench.off.contains(name);
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s2,
        vertical: EgeonSpace.s4,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: EgeonSpace.s3,
                children: [
                  SkillItem(
                    skillFigure(board, name),
                    size: 52,
                    global: skill.global && skill.editable,
                  ),
                  Expanded(child: SkillName(name, large: true)),
                ],
              ),
              const SizedBox(height: EgeonSpace.s1 + 2),
              Text(
                skill.description,
                style: EgeonType.small.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: EgeonSpace.s1 + 2),
              Text(
                skill.global
                    ? 'Biblioteca · global'
                    : 'Biblioteca · não global',
                style: EgeonType.caption.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EgeonSpace.s5),
        SkillSectionLabel(
          'Vale em',
          top: 0,
          trailing: 'bancada',
          trailingLead: Text(
            benchName,
            style: TextStyle(color: benchColor ?? c.accent),
          ),
        ),
        for (final n in board.nodes)
          _AgentRow(
            node: n.node,
            status: agentStatus?.call(n.node),
            // O card dele está em foco no canvas.
            lit: n.effective.any((e) => e.name == name),
            checked: skill.global || shared
                ? !(skill.global && benchOff) && !n.links.off.contains(name)
                : n.links.linked.contains(name),
            // Global ou da bancada inteira: a caixa liga e desliga só nele.
            onChanged: (on) => unawaited(
              skill.global || shared
                  ? cubit.toggle(name, on: on, node: n.node)
                  : on
                  ? cubit.link(name, node: n.node)
                  : cubit.unlink(name, node: n.node),
            ),
          ),
        for (final shell in board.shells)
          _AgentRow(node: shell, shell: true, checked: false, onChanged: null),
        if (board.nodes.isEmpty && board.shells.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s3 - 2,
              vertical: EgeonSpace.s1,
            ),
            child: Text(
              'Nenhum agente nesta bancada.',
              style: EgeonType.small.copyWith(color: c.textMuted),
            ),
          ),
        const SizedBox(height: EgeonSpace.s1 + 2),
        const _Hairline(),
        SkillTile(
          title: Text(
            skill.global
                ? 'Ligada nesta bancada'
                : 'Todos os agentes da bancada',
            style: EgeonType.body.copyWith(color: c.textPrimary),
          ),
          subtitle: Text(
            skill.global
                ? 'Desligada, nenhum agente daqui a recebe'
                : 'Inclui agentes criados depois',
          ),
          trailing: Toggle(
            key: const ValueKey('skill-detail-all'),
            on: skill.global ? !benchOff : shared,
            onChanged: (on) => unawaited(
              skill.global
                  ? cubit.toggle(name, on: on)
                  : on
                  ? cubit.link(name)
                  : cubit.unlink(name),
            ),
          ),
        ),
        if (skill.elsewhere.isNotEmpty) ...[
          const SizedBox(height: EgeonSpace.s5),
          const SkillSectionLabel('Também em', top: 0),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
            child: Wrap(
              spacing: EgeonSpace.s1 + 2,
              runSpacing: EgeonSpace.s1 + 2,
              children: [for (final place in skill.elsewhere) _PlaceTag(place)],
            ),
          ),
        ],
        const SizedBox(height: EgeonSpace.s5),
        // O core só lê a skill do Egeon (skill_read).
        if (skill.editable) _Preview(name: name, onEdit: () => onEdit(name)),
      ],
    );
  }

  Widget _footer(BuildContext context, SkillEntry skill) {
    final c = context.eg;
    final linkedHere =
        board.workbench.linked.contains(name) ||
        board.nodes.any((n) => n.links.linked.contains(name));
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: EgeonColors.overlay6)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s4,
          vertical: EgeonSpace.s3,
        ),
        child: Row(
          children: [
            if (!skill.global && linkedHere)
              _TextLink(
                key: const ValueKey('skill-detail-remove'),
                label: 'Tirar desta bancada',
                color: c.danger,
                onPressed: () async {
                  final cubit = context.read<SkillsCubit>();
                  if (await cubit.unlinkEverywhere(name)) onBack();
                },
              ),
            const Spacer(),
            Text(
              'Salvo automaticamente',
              style: EgeonType.caption.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AgentRow extends StatelessWidget {
  const _AgentRow({
    required this.node,
    required this.checked,
    required this.onChanged,
    this.lit = false,
    this.status,
    this.shell = false,
  });

  final Widget? status;

  /// Terminal shell: aparece, mas não recebe skill.
  final bool shell;

  final String node;
  final bool checked;
  final bool lit;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: checked ? context.eg.accentSoft : EgeonColors.clear,
      borderRadius: BorderRadius.circular(EgeonRadius.sm),
    ),
    child: SizedBox(
      height: EgeonSize.tab,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
        child: Row(
          children: [
            Expanded(
              child: Checkbox(
                key: ValueKey('skill-detail-node-$node'),
                checked: checked,
                onChanged: onChanged,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: EgeonSpace.s3 - 2,
                  children: shell
                      ? [
                          EgIcon(
                            EgIcons.terminal,
                            size: EgeonSize.iconSm - 2,
                            color: context.eg.textDisabled,
                          ),
                          Text(
                            node,
                            style: EgeonType.small.copyWith(
                              color: context.eg.textMuted,
                            ),
                          ),
                        ]
                      : [
                          ?status,
                          AgentName(node, identity: agentIdentity(node)),
                        ],
                ),
              ),
            ),
            if (shell)
              Text(
                'shell',
                style: EgeonType.caption.copyWith(
                  color: context.eg.textMuted,
                  fontWeight: FontWeight.w400,
                ),
              ),
            if (lit)
              Text(
                'no canvas',
                style: EgeonType.caption.copyWith(
                  color: context.eg.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// O começo do `SKILL.md`, lido do core, e o caminho para editar.
class _Preview extends StatelessWidget {
  const _Preview({required this.name, required this.onEdit});

  static const _lines = 4;

  final String name;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'SKILL.md',
                  style: EgeonType.caption.copyWith(color: c.textSecondary),
                ),
              ),
              _TextLink(
                key: const ValueKey('skill-detail-edit'),
                label: 'Editar na biblioteca',
                color: c.accent,
                small: true,
                onPressed: onEdit,
              ),
            ],
          ),
        ),
        const SizedBox(height: EgeonSpace.s1 + 2),
        BlocProvider(
          key: ValueKey(name),
          create: (_) => inject<SkillDocumentCubit>(name),
          child: BlocBuilder<SkillDocumentCubit, SkillDocumentState>(
            builder: (context, state) {
              final text = switch (state) {
                SkillDocumentLoading() => '…',
                SkillDocumentUnavailable(:final message) => message,
                SkillDocumentReady(:final document) ||
                SkillDocumentSaving(:final document) ||
                SkillDocumentRefused(:final document) ||
                SkillDocumentSaved(:final document) ||
                SkillDocumentDeleted(:final document) => document.body,
              };
              final lines = text.trimRight().split('\n');
              final shown = lines.take(_lines).join('\n');
              final more = lines.length - _lines;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: EgeonSpace.s3 - 2,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.obsidian,
                    borderRadius: BorderRadius.circular(EgeonRadius.lg - 2),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(EgeonSpace.s3),
                    child: Text.rich(
                      TextSpan(
                        style: EgeonType.monoMeta.copyWith(
                          color: c.textSecondary,
                          height: 1.5,
                        ),
                        children: [
                          // O título do markdown em destaque, como no editor.
                          for (final (i, line) in shown.split('\n').indexed)
                            TextSpan(
                              text: i == 0 ? line : '\n$line',
                              style: line.startsWith('#')
                                  ? TextStyle(color: c.textPrimary)
                                  : null,
                            ),
                          if (more > 0)
                            TextSpan(
                              text: '\n… mais $more linhas',
                              style: TextStyle(color: c.textMuted),
                            ),
                        ],
                      ),
                      key: const ValueKey('skill-detail-preview'),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: EgeonBorder.hairline,
    child: ColoredBox(color: EgeonColors.overlay6),
  );
}

/// Um texto clicável (voltar, editar, tirar): a mão e o sublinhado do hover.
class _TextLink extends StatelessWidget {
  const _TextLink({
    required this.label,
    required this.color,
    required this.onPressed,
    this.icon,
    this.small = false,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;
  final EgIconData? icon;
  final bool small;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    builder: (context, state) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          EgIcon(icon!, size: EgeonSize.iconSm, color: color),
          const SizedBox(width: EgeonSpace.s1),
        ],
        Text(
          label,
          style: (small ? EgeonType.caption : EgeonType.small).copyWith(
            fontWeight: FontWeight.w500,
            color: color,
            decoration: state.hovered ? TextDecoration.underline : null,
            decorationColor: color,
          ),
        ),
      ],
    ),
  );
}

/// Onde mais a skill está vinculada: `bancada` ou `bancada/nó`, com o nó na
/// cor dele.
class _PlaceTag extends StatelessWidget {
  const _PlaceTag(this.place);

  final String place;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final slash = place.indexOf('/');
    final node = slash < 0 ? null : place.substring(slash + 1);
    return DecoratedBox(
      key: ValueKey('skill-detail-elsewhere-$place'),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: SizedBox(
        height: EgeonSpace.s5 + EgeonSpace.s05,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
          child: Center(
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                style: EgeonType.monoMeta.copyWith(color: c.textSecondary),
                children: [
                  TextSpan(
                    text: node == null ? place : place.substring(0, slash + 1),
                  ),
                  if (node != null)
                    TextSpan(
                      text: node,
                      style: TextStyle(color: agentIdentity(node).color(c)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
