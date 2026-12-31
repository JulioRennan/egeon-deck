import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_detail_view.dart';
import 'skill_drag.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_open.dart';
import 'skill_tiles.dart';

/// O botão Skills no topo da conversa de um agente, ao lado da Fila: quantas
/// valem para ele, e no clique o que ele recebe e de onde.
class AgentSkillsButton extends StatefulWidget {
  const AgentSkillsButton({
    required this.nodeId,
    required this.benchName,
    required this.onShowCanvas,
    this.benchColor,
    this.peeks,
    this.agentStatus,
    super.key,
  });

  final String nodeId;
  final String benchName;
  final Color? benchColor;

  /// Troca para o canvas: a biblioteca abre lá, no painel.
  final VoidCallback onShowCanvas;

  /// O ⇥ do menu / numa skill: abre o popover já no detalhe dela.
  final Stream<String>? peeks;

  /// O ponto de estado de cada agente no detalhe, que é do canvas.
  final Widget Function(String node)? agentStatus;

  @override
  State<AgentSkillsButton> createState() => _AgentSkillsButtonState();
}

class _AgentSkillsButtonState extends State<AgentSkillsButton> {
  Layer? _open;
  StreamSubscription<String>? _peeks;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(AgentSkillsButton old) {
    super.didUpdateWidget(old);
    if (old.peeks != widget.peeks) _listen();
  }

  void _listen() {
    unawaited(_peeks?.cancel());
    _peeks = widget.peeks?.listen((name) {
      if (!mounted) return;
      final open = _open;
      _open = null;
      open?.close();
      _show(detail: name);
    });
  }

  @override
  void dispose() {
    unawaited(_peeks?.cancel());
    final open = _open;
    _open = null;
    open?.close();
    super.dispose();
  }

  void _show({String? detail}) {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final skills = context.read<SkillsCubit>();
    final panel = context.read<SkillsPanelCubit>();
    late final Layer layer;
    layer = showPopover(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: AgentSkillsPopover.width,
      padding: const EdgeInsets.all(EgeonSpace.s2),
      // O ⇥ troca o popover aberto por outro: o fechar do velho não apaga o
      // novo.
      onClosed: () {
        if (identical(_open, layer) && mounted) setState(() => _open = null);
      },
      builder: (context, close) => BlocProvider.value(
        value: skills,
        child: AgentSkillsPopover(
          nodeId: widget.nodeId,
          benchName: widget.benchName,
          benchColor: widget.benchColor,
          detail: detail,
          agentStatus: widget.agentStatus,
          onOpenLibrary: () {
            close();
            panel.showLibrary();
            widget.onShowCanvas();
          },
        ),
      ),
    );
    setState(() => _open = layer);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<SkillsCubit, SkillsState>(
    builder: (context, state) {
      final node = state.board?.node(widget.nodeId);
      // Agente que não recebe skill (comando próprio, shell): sem botão.
      if (node == null) return const SizedBox.shrink();
      return Button(
        key: const ValueKey('chat-skills-agent'),
        label: 'Skills ${node.effective.length}',
        icon: EgIcons.skill,
        size: ButtonSize.sm,
        kind: ButtonKind.ghost,
        selected: _open != null,
        onPressed: () => _show(),
      );
    },
  );
}

/// O que um agente recebe, no chat: as dele (tirar), o padrão da bancada e as
/// globais (ligar e desligar só para ele), e as que vêm de fora do Egeon.
class AgentSkillsPopover extends StatefulWidget {
  const AgentSkillsPopover({
    required this.nodeId,
    required this.benchName,
    required this.onOpenLibrary,
    this.benchColor,
    this.detail,
    this.agentStatus,
    super.key,
  });

  static const width = 340.0;

  /// A altura do detalhe de uma skill dentro do popover.
  static const detailHeight = 460.0;

  final String nodeId;
  final String benchName;
  final Color? benchColor;
  final VoidCallback onOpenLibrary;

  /// A skill aberta ao nascer (o ⇥ do menu /); nula, a lista.
  final String? detail;
  final Widget Function(String node)? agentStatus;

  @override
  State<AgentSkillsPopover> createState() => _AgentSkillsPopoverState();
}

class _AgentSkillsPopoverState extends State<AgentSkillsPopover> {
  var _outsideOpen = false;
  late String? _detail = widget.detail;

  static const _row = EdgeInsets.symmetric(
    horizontal: EgeonSpace.s3 - 2,
    vertical: EgeonSpace.s1 + 3,
  );

  @override
  Widget build(BuildContext context) => BlocBuilder<SkillsCubit, SkillsState>(
    builder: (context, state) {
      final board = state.board;
      final node = board?.node(widget.nodeId);
      if (board == null || node == null) return const SizedBox.shrink();
      if (_detail case final name?) {
        return SizedBox(
          height: math.min(
            AgentSkillsPopover.detailHeight,
            MediaQuery.sizeOf(context).height / 2,
          ),
          child: SkillDetailView(
            key: const ValueKey('agent-skill-detail'),
            board: board,
            name: name,
            benchName: widget.benchName,
            benchColor: widget.benchColor,
            agentStatus: widget.agentStatus,
            backLabel: 'Skills de ${widget.nodeId}',
            onBack: () => setState(() => _detail = null),
            onEdit: (name) => openSkill(context, board, name),
          ),
        );
      }
      return _body(context, board, node);
    },
  );

  Widget _body(BuildContext context, SkillsBoard board, NodeSkills node) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final id = widget.nodeId;
    List<EffectiveSkill> from(Set<SkillOrigin> origins) => [
      for (final e in node.effective)
        if (origins.contains(e.from)) e,
    ];
    final own = from({SkillOrigin.node});
    bool on(String name) => !node.links.off.contains(name);
    // O padrão da bancada e as de fora do Egeon se desligam só para ele: as
    // desligadas saem do que vale, então a lista vem da bancada e da
    // biblioteca, com a chave dizendo se valem.
    final bench = [
      for (final name in board.workbench.linked)
        if (board.skill(name)?.editable ?? false) (name: name, on: on(name)),
    ];
    // Ligar ou desligar uma de fora mexe na linha de comando: o que vale já
    // mostra o estado novo, e `restart` diz que só pega ao reiniciar.
    bool restarting(String name) => node.restart.contains(name);
    final outside = [
      for (final e in from({SkillOrigin.imported, SkillOrigin.repo}))
        (name: e.name, repo: e.from == SkillOrigin.repo, on: true),
      for (final s in board.library)
        if (!s.editable && !on(s.name))
          (name: s.name, repo: s.source == SkillSource.repo, on: false),
    ];
    Widget? used(String name) => node.used.contains(name)
        ? const SkillMark('usada nesta conversa', tone: SkillMarkTone.accent)
        : null;
    // As globais do Egeon: as que valem e as desligadas para este agente.
    final globals = [
      for (final s in board.library)
        if (s.global && s.editable && !board.workbench.off.contains(s.name))
          (name: s.name, on: !node.links.off.contains(s.name)),
    ];
    Widget item(String name, {bool off = false, bool global = false}) =>
        SkillItem(skillFigure(board, name), size: 32, off: off, global: global);
    Widget toggle(String name, {required bool on}) => Semantics(
      label: '$name para $id',
      child: Toggle(
        key: ValueKey('agent-toggle-$name'),
        on: on,
        onChanged: (on) => unawaited(cubit.toggle(name, on: on, node: id)),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s3 - 2,
            EgeonSpace.s1 + 2,
            EgeonSpace.s3 - 2,
            EgeonSpace.s1,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text.rich(
                TextSpan(
                  style: EgeonType.label.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    const TextSpan(text: 'Skills de '),
                    TextSpan(
                      text: id,
                      style: TextStyle(color: agentIdentity(id).color(c)),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SkillMark('${node.effective.length} ativas'),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              const SkillSectionLabel('Deste agente', top: EgeonSpace.s3 - 2),
              if (own.isEmpty)
                _hint(context, 'Nenhuma só dele. Adicione abaixo.'),
              for (final e in own)
                SkillTile(
                  key: ValueKey('agent-own-${e.name}'),
                  selected: true,
                  padding: _row,
                  leading: item(e.name),
                  title: SkillName(e.name),
                  subtitle: used(e.name),
                  trailing: IconButton(
                    key: ValueKey('agent-remove-${e.name}'),
                    icon: EgIcons.x,
                    tooltip: 'Tirar deste agente',
                    compact: true,
                    onPressed: () => unawaited(cubit.unlink(e.name, node: id)),
                  ),
                ),
              if (bench.isNotEmpty) ...[
                SkillSectionLabel(
                  'Padrão da bancada',
                  top: EgeonSpace.s3 - 2,
                  lead: Text(
                    widget.benchName,
                    style: TextStyle(color: widget.benchColor ?? c.accent),
                  ),
                ),
                for (final b in bench)
                  SkillTile(
                    key: ValueKey('agent-bench-${b.name}'),
                    padding: _row,
                    leading: item(b.name, off: !b.on),
                    title: SkillName(b.name, dim: !b.on),
                    subtitle: used(b.name),
                    trailing: toggle(b.name, on: b.on),
                  ),
              ],
              if (globals.isNotEmpty) ...[
                const SkillSectionLabel('Globais', top: EgeonSpace.s3 - 2),
                for (final g in globals)
                  SkillTile(
                    key: ValueKey('agent-global-${g.name}'),
                    padding: _row,
                    leading: item(g.name, off: !g.on, global: true),
                    title: SkillName(g.name, dim: !g.on),
                    subtitle: used(g.name),
                    trailing: toggle(g.name, on: g.on),
                  ),
              ],
              if (outside.isNotEmpty) ...[
                const SizedBox(height: EgeonSpace.s1),
                Pressable(
                  key: const ValueKey('agent-outside'),
                  onPressed: () => setState(() => _outsideOpen = !_outsideOpen),
                  builder: (context, press) => DecoratedBox(
                    decoration: BoxDecoration(
                      color: press.hovered ? c.steel : EgeonColors.clear,
                      borderRadius: BorderRadius.circular(EgeonRadius.sm),
                    ),
                    child: Padding(
                      padding: _row,
                      child: Row(
                        spacing: EgeonSpace.s3 - 2,
                        children: [
                          EgIcon(
                            EgIcons.lock,
                            size: EgeonSize.iconSm - 2,
                            color: c.textSecondary,
                          ),
                          Expanded(
                            child: Text(
                              'Fora do Egeon · ${outside.length} do '
                              'repositório e da máquina',
                              style: EgeonType.caption.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                          EgIcon(
                            _outsideOpen
                                ? EgIcons.chevronDown
                                : EgIcons.chevronRight,
                            size: EgeonSize.iconSm - 2,
                            color: c.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_outsideOpen)
                  for (final e in outside)
                    SkillTile(
                      key: ValueKey('agent-outside-${e.name}'),
                      padding: _row,
                      leading: item(e.name, off: !e.on),
                      title: SkillName(e.name, dim: !e.on),
                      subtitle:
                          used(e.name) ??
                          Text(
                            '${(e.repo ? SkillSource.repo : SkillSource.imported).label}'
                            '${restarting(e.name) ? ' · vale quando reiniciar' : ''}',
                            key: restarting(e.name)
                                ? ValueKey('agent-restart-${e.name}')
                                : null,
                          ),
                      trailing: toggle(e.name, on: e.on),
                    ),
              ],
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
            spacing: EgeonSpace.s2,
            children: [
              SkillAddField(
                board: board,
                key: const ValueKey('agent-add-skill'),
                label: 'Adicionar a $id…',
                emptyLabel: 'Tudo da biblioteca já vale para $id',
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
                    node: id,
                    to: '${widget.benchName}/$id',
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: SkillLink(
                  key: const ValueKey('agent-open-library'),
                  label: 'Abrir biblioteca',
                  onPressed: widget.onOpenLibrary,
                ),
              ),
            ],
          ),
        ),
      ],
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
