import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import '../cubit/skills_cubit.dart';
import 'agent_faces.dart';
import 'bench_skills.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_item_picker.dart';
import 'skill_tiles.dart';

/// "Adicionar da biblioteca", na janela das skills da bancada: marca-se uma ou
/// mais skills e diz-se quem recebe. Aberta de um agente ([node]), ele já vem
/// marcado e a lista é a do que ele não tem.
class BenchSkillsAdd extends StatefulWidget {
  const BenchSkillsAdd({
    required this.bench,
    required this.faces,
    required this.onDone,
    this.node,
    super.key,
  });

  final BenchSkills bench;
  final AgentFaces faces;
  final String? node;

  /// Volta para o quadro.
  final VoidCallback onDone;

  @override
  State<BenchSkillsAdd> createState() => _BenchSkillsAddState();
}

class _BenchSkillsAddState extends State<BenchSkillsAdd> {
  var _query = '';
  final _picked = <String>{};

  /// Vazio e [_everyone] falso: ninguém recebe, e o botão espera.
  late final _nodes = {?widget.node};
  late var _everyone = widget.node == null;
  var _saving = false;

  static const _columns = 3;

  Future<void> _add() async {
    setState(() => _saving = true);
    final done = await context.read<SkillsCubit>().addAll([
      ..._picked,
    ], nodes: _everyone ? null : [..._nodes]);
    if (!mounted) return;
    if (done) {
      widget.onDone();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final all = widget.bench.addable(node: widget.node);
    final query = foldAccents(_query.trim());
    final shown = [
      for (final s in all)
        if (foldAccents('${s.name} ${s.description}').contains(query)) s,
    ];
    // O quadro pode mudar com a janela aberta: o que saiu da lista não vai.
    _picked.retainWhere((name) => all.any((s) => s.name == name));
    final ready =
        _picked.isNotEmpty && (_everyone || _nodes.isNotEmpty) && !_saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s5,
            EgeonSpace.s5,
            EgeonSpace.s5,
            EgeonSpace.s4,
          ),
          child: Row(
            spacing: EgeonSpace.s3,
            children: [
              SkillIconButton(
                key: const ValueKey('bench-add-back'),
                icon: EgIcons.chevronLeft,
                tooltip: 'Voltar para as skills da bancada',
                onPressed: widget.onDone,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: EgeonSpace.s05,
                  children: [
                    Text('Adicionar da biblioteca', style: skillTitle(context)),
                    Text(
                      widget.node == null
                          ? 'As skills que ainda não valem para todos os '
                                'agentes.'
                          : 'As skills que o ${widget.node} ainda não tem.',
                      style: EgeonType.small.copyWith(
                        color: c.textSecondary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 260,
                child: FieldSurface(
                  color: c.obsidian,
                  flat: true,
                  child: TextField(
                    key: const ValueKey('bench-add-search'),
                    placeholder: 'Buscar skill…',
                    autofocus: true,
                    onChanged: (text) => setState(() => _query = text),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: EgeonSpace.s12),
                  child: Text(
                    all.isEmpty
                        ? 'Tudo da biblioteca já está aqui.'
                        : 'Nada com "${_query.trim()}".',
                    textAlign: TextAlign.center,
                    style: EgeonType.body.copyWith(
                      color: c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    EgeonSpace.s6,
                    EgeonSpace.s1,
                    EgeonSpace.s6,
                    EgeonSpace.s4,
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _columns,
                    mainAxisSpacing: EgeonSpace.s3,
                    crossAxisSpacing: EgeonSpace.s3,
                    mainAxisExtent: 90,
                  ),
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _card(context, shown[i]),
                ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s6,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: c.carbon,
            border: const Border(top: BorderSide(color: EgeonColors.overlay6)),
          ),
          child: Row(
            spacing: EgeonSpace.s4,
            children: [
              Text(
                'Quem recebe',
                style: EgeonType.small.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              Expanded(
                child: Wrap(
                  spacing: EgeonSpace.s2,
                  runSpacing: EgeonSpace.s2,
                  children: [
                    _Receiver(
                      key: const ValueKey('bench-give-all'),
                      label: 'Todos os agentes',
                      on: _everyone,
                      onPressed: () => setState(() => _everyone = true),
                    ),
                    for (final n in widget.bench.board.nodes)
                      _Receiver(
                        key: ValueKey('bench-give-${n.node}'),
                        label: n.node,
                        portrait: widget.faces.portrait(context, n.node, 26),
                        on: !_everyone && _nodes.contains(n.node),
                        onPressed: () => setState(() {
                          if (_everyone) {
                            _everyone = false;
                            _nodes
                              ..clear()
                              ..add(n.node);
                          } else if (!_nodes.remove(n.node)) {
                            _nodes.add(n.node);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              Button(
                key: const ValueKey('bench-add-confirm'),
                label: _picked.length > 1
                    ? 'Adicionar ${_picked.length} skills'
                    : 'Adicionar skill',
                kind: ButtonKind.primary,
                flat: true,
                loading: _saving,
                onPressed: ready ? _add : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, SkillEntry s) {
    final c = context.eg;
    final on = _picked.contains(s.name);
    final owners = widget.bench.owners(s.name);
    return Semantics(
      checked: on,
      child: Pressable(
        key: ValueKey('bench-pick-${s.name}'),
        semanticLabel: s.name,
        onPressed: () =>
            setState(() => on ? _picked.remove(s.name) : _picked.add(s.name)),
        builder: (context, state) => Container(
          padding: const EdgeInsets.all(EgeonSpace.s3),
          decoration: BoxDecoration(
            color: on
                ? Color.alphaBlend(c.accent.withValues(alpha: 0.08), c.graphite)
                : state.hovered
                ? c.steel
                : c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.xl),
            border: Border.all(color: on ? c.accent : EgeonColors.overlay7),
          ),
          child: Row(
            children: [
              SkillItem(skillFigure(widget.bench.board, s.name), size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: EgeonSpace.s05,
                  children: [
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    Text(
                      owners.isEmpty
                          ? s.description
                          : 'Já com ${owners.join(' e ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: libraryText(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              _Check(on: on),
            ],
          ),
        ),
      ),
    );
  }
}

/// A marca do cartão escolhido. O cartão inteiro é o clique: por isso não é a
/// caixa do DS, que tem o próprio.
class _Check extends StatelessWidget {
  const _Check({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? c.accent : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
        border: Border.all(
          color: on ? c.accent : EgeonColors.overlay18,
          width: EgeonBorder.state,
        ),
      ),
      child: on
          ? EgIcon(EgIcons.check, size: EgIconSize.xs, color: c.onAccent)
          : null,
    );
  }
}

/// Quem recebe: um agente, com o retrato, ou todos.
class _Receiver extends StatelessWidget {
  const _Receiver({
    required this.label,
    required this.on,
    required this.onPressed,
    this.portrait,
    super.key,
  });

  final String label;
  final Widget? portrait;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label,
        builder: (context, state) => Container(
          height: EgeonSize.controlMd,
          padding: portrait == null
              ? const EdgeInsets.symmetric(horizontal: 14)
              : const EdgeInsets.only(left: 5, right: EgeonSpace.s3),
          decoration: BoxDecoration(
            color: on
                ? Color.alphaBlend(c.accentSoft, c.graphite)
                : state.hovered
                ? c.steel
                : c.graphite,
            borderRadius: BorderRadius.circular(EgeonRadius.full),
            border: Border.all(color: on ? c.accent : EgeonColors.overlay10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: EgeonSpace.s2,
            children: [
              ?portrait,
              Text(
                label,
                style: EgeonType.small.copyWith(
                  fontWeight: FontWeight.w500,
                  color: on ? c.textPrimary : EgeonColors.soft,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
