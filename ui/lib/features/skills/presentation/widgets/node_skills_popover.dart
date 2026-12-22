import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/node_skills.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_drag.dart';
import 'skill_tiles.dart';

/// As skills de um terminal: as dele, as herdadas com a origem (as globais
/// com o desligar aqui), e trazer mais da biblioteca.
class NodeSkillsPopover extends StatelessWidget {
  const NodeSkillsPopover({
    required this.nodeId,
    required this.benchName,
    required this.onClose,
    this.benchColor,
    super.key,
  });

  final String nodeId;
  final String benchName;
  final Color? benchColor;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => BlocBuilder<SkillsCubit, SkillsState>(
    builder: (context, state) {
      final board = state.board;
      final node = board?.node(nodeId);
      if (board == null || node == null) {
        return const Padding(
          padding: EdgeInsets.all(EgeonSpace.s3),
          child: Text('Este terminal não recebe skills.'),
        );
      }
      return _body(context, board, node);
    },
  );

  Widget _body(BuildContext context, SkillsBoard board, NodeSkills node) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final panel = context.read<SkillsPanelCubit>();
    final own = node.effective.where((e) => e.from == SkillOrigin.node);
    // As de fora ligadas ou desligadas depois da subida: a chave já diz o
    // estado novo, e a linha avisa que só pega ao reiniciar.
    bool restarting(String name) => node.restart.contains(name);
    final inherited = node.effective.where((e) => e.from != SkillOrigin.node);
    // O que foi desligado só aqui sai do que vale; volta pela chave.
    final offHere = {
      for (final s in board.library)
        if (node.links.off.contains(s.name) &&
            !node.effective.any((e) => e.name == s.name))
          s.name: s,
    }.values.toList();
    void open(String name) {
      onClose();
      panel.showDetail(name);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s3 - 2,
            EgeonSpace.s1 + 2,
            EgeonSpace.s3 - 2,
            EgeonSpace.s2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Skills de ',
                style: EgeonType.label.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text.rich(
                TextSpan(
                  style: EgeonType.code.copyWith(color: c.textPrimary),
                  children: [
                    TextSpan(text: '$benchName/'),
                    TextSpan(
                      text: nodeId,
                      style: TextStyle(color: agentIdentity(nodeId).color(c)),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SkillMark('${node.effective.length} ativas'),
            ],
          ),
        ),
        if (node.delivery != SkillDelivery.live)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
            child: NoticeBanner(
              tone: node.delivery == SkillDelivery.none
                  ? BannerTone.attention
                  : BannerTone.info,
              child: Text(
                node.delivery == SkillDelivery.none
                    ? 'Este terminal roda um comando próprio: não recebe '
                          'skills.'
                    : 'Este CLI recebe as skills num índice nas instruções: '
                          'mudanças valem ao reiniciar o terminal.',
              ),
            ),
          ),
        if (node.conflicts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
            child: NoticeBanner(
              tone: BannerTone.attention,
              child: Text(
                'Com o mesmo nome de uma skill do CLI ou do repositório: '
                '${node.conflicts.join(', ')}.',
              ),
            ),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              const SkillSectionLabel('Deste terminal', top: EgeonSpace.s1 + 2),
              if (own.isEmpty)
                _hint(context, 'Nenhuma. Solte uma skill neste card.'),
              for (final e in own)
                SkillTile(
                  key: ValueKey('node-own-${e.name}'),
                  selected: true,
                  onPressed: () => open(e.name),
                  title: SkillName(e.name),
                  subtitle: const Text('Só neste terminal'),
                  trailing: EgIcon(
                    EgIcons.chevronRight,
                    size: EgeonSize.iconSm,
                    color: c.textSecondary,
                  ),
                ),
              if (inherited.isNotEmpty || offHere.isNotEmpty)
                const SkillSectionLabel('Herdadas', top: EgeonSpace.s3 - 2),
              for (final e in inherited)
                _inherited(
                  context,
                  board,
                  e,
                  cubit,
                  restart: restarting(e.name),
                ),
              for (final s in offHere)
                SkillTile(
                  key: ValueKey('node-off-${s.name}'),
                  title: SkillName(s.name, dim: true),
                  subtitle: Text(
                    '${switch (s.source) {
                      SkillSource.repo => 'Do repositório',
                      SkillSource.imported => 'Importada',
                      SkillSource.egeon => s.global ? 'Global' : 'Bancada',
                    }} · ${restarting(s.name) ? 'vale quando reiniciar' : 'desligada neste terminal'}',
                    key: restarting(s.name)
                        ? ValueKey('node-restart-${s.name}')
                        : null,
                  ),
                  trailing: Toggle(
                    key: ValueKey('node-toggle-${s.name}'),
                    on: false,
                    onChanged: (on) =>
                        unawaited(cubit.toggle(s.name, on: on, node: nodeId)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: EgeonSpace.s1 + 2),
        const SizedBox(
          height: EgeonBorder.hairline,
          child: ColoredBox(color: EgeonColors.overlay6),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s3 - 2,
            EgeonSpace.s3 - 2,
            EgeonSpace.s3 - 2,
            EgeonSpace.s1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkillAddField(
                key: const ValueKey('node-add-skill'),
                label: 'Adicionar a este terminal…',
                emptyLabel: 'Tudo da biblioteca já vale aqui',
                skills: [
                  for (final s in board.library)
                    if (s.editable &&
                        !node.effective.any((e) => e.name == s.name) &&
                        !(s.global && node.links.off.contains(s.name)))
                      s,
                ],
                onPick: (s) => unawaited(
                  linkSkill(
                    context,
                    s.name,
                    node: nodeId,
                    to: '$benchName/$nodeId',
                  ),
                ),
              ),
              const SizedBox(height: EgeonSpace.s2),
              Align(
                alignment: Alignment.centerRight,
                child: SkillLink(
                  key: const ValueKey('node-open-library'),
                  label: 'Abrir biblioteca',
                  onPressed: () {
                    onClose();
                    panel.showLibrary();
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _inherited(
    BuildContext context,
    SkillsBoard board,
    EffectiveSkill e,
    SkillsCubit cubit, {
    required bool restart,
  }) {
    final skill = board.skill(e.name);
    final origin = switch (e.from) {
      SkillOrigin.workbench => null,
      SkillOrigin.global => 'Global',
      SkillOrigin.repo => 'Do repositório',
      SkillOrigin.imported =>
        'Importada${switch (skill?.config) {
          final config? => ' · $config',
          null => '',
        }}',
      SkillOrigin.node => 'Só neste terminal',
    };
    return SkillTile(
      key: ValueKey('node-inherited-${e.name}'),
      title: SkillName(e.name),
      subtitle: origin == null
          ? Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Bancada '),
                  TextSpan(
                    text: benchName,
                    style: TextStyle(color: benchColor ?? context.eg.accent),
                  ),
                ],
              ),
            )
          : restart
          ? Text(
              '$origin · vale quando reiniciar',
              key: ValueKey('node-restart-${e.name}'),
            )
          : Text(origin),
      trailing: Toggle(
        key: ValueKey('node-toggle-${e.name}'),
        on: true,
        onChanged: (on) =>
            unawaited(cubit.toggle(e.name, on: on, node: nodeId)),
      ),
    );
  }

  Widget _hint(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s3 - 2,
      vertical: EgeonSpace.s1,
    ),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(
        color: context.eg.textMuted,
        fontWeight: FontWeight.w400,
      ),
    ),
  );
}
