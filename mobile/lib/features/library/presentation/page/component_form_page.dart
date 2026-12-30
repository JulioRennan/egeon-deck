import 'dart:async';

import 'package:egeon_client/commons/utils/effort_names.dart';
import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_submit.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_screen.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';
import 'package:egeon_ds/commons/utils/agent_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/identity.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/portrait_stage.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';

/// Criar um componente, ou editar o [name].
class ComponentFormPage extends StatefulWidget {
  const ComponentFormPage({this.name, super.key});

  final String? name;

  @override
  State<ComponentFormPage> createState() => _ComponentFormPageState();
}

class _ComponentFormPageState extends State<ComponentFormPage> {
  final _form = inject<NodeFormRepository>();
  final _name = TextEditingController();
  final _does = TextEditingController();
  final _prompt = TextEditingController();
  NodeFormView? _view;
  NodeScreen? _screen;
  String? _cli;
  String? _model;
  String? _effort;
  String? _avatar;
  var _color = Identity.teal;
  var _busy = false;

  /// As que se distinguem lado a lado num telefone.
  static const _colors = [
    Identity.slate,
    Identity.iris,
    Identity.orchid,
    Identity.mauve,
    Identity.clay,
    Identity.sand,
    Identity.jade,
    Identity.teal,
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final ok = await attempt(context, () async {
      final view = await _form.openComponent(widget.name);
      if (!mounted) return;
      setState(() {
        _view = view;
        _cli = view.cli;
        final template = view.template;
        if (widget.name != null) {
          _name.text = template.name;
          _does.text = template.description ?? '';
          _avatar = template.avatar;
          if (template.color case final color?) {
            _color = Identity.fromName(color);
          }
        }
        _show(view.screen);
      });
    });
    if (!ok && mounted) await Navigator.of(context).maybePop();
  }

  void _show(NodeScreen screen) {
    _screen = screen;
    _model = screen.fields.model;
    _effort = screen.fields.effort;
    _prompt.text = screen.fields.prompt ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _does.dispose();
    _prompt.dispose();
    super.dispose();
  }

  ShownFields? get _shown => switch (_cli) {
    null => null,
    final cli => ShownFields(
      cli: cli,
      model: _model,
      effort: _effort,
      config: _screen?.fields.config,
      prompt: _prompt.text,
      rules: _screen?.fields.rules,
    ),
  };

  Future<void> _switchCli(String cli) => attempt(context, () async {
    final screen = await _form.screen(
      null,
      template: _screen!.template,
      shown: _shown,
      cli: cli,
    );
    if (mounted) {
      setState(() {
        _cli = cli;
        _show(screen);
      });
    }
  });

  Future<void> _pickModel() async {
    final screen = _screen!;
    final clis = _view!.clis;
    if (clis.length > 1) {
      final cli = await pickOne<String>(
        context,
        title: 'Quem roda',
        options: [
          for (final c in clis) (value: c.key, label: c.name, detail: null),
        ],
        selected: _cli,
      );
      if (cli == null || !mounted) return;
      if (cli != _cli) return _switchCli(cli);
    }
    if (!screen.offersModel) return;
    final model = await pickOne<String>(
      context,
      title: 'Modelo',
      options: [
        for (final m in screen.models)
          (value: m.id ?? '', label: m.label, detail: null),
      ],
      selected: _model ?? '',
    );
    if (model != null) setState(() => _model = model.isEmpty ? null : model);
  }

  Future<void> _pickEffort() async {
    final effort = await pickOne<String>(
      context,
      title: 'Esforço',
      options: [
        (value: '', label: 'padrão', detail: null),
        for (final e in _screen!.efforts)
          (value: e, label: effortName(e), detail: null),
      ],
      selected: _effort ?? '',
    );
    if (effort != null) {
      setState(() => _effort = effort.isEmpty ? null : effort);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => _form.saveComponent(
        NodeFormSubmit(
          template: _screen!.template,
          fields: FormFields(
            name: _name.text.trim(),
            kind: NodeKind.agent,
            agent: _cli,
            cwd: _screen!.template.cwd ?? '',
            maestro: _screen!.template.maestro,
            avatar: _avatar ?? _sprite,
            color: _color.name,
            description: _does.text.trim(),
          ),
          shown: _shown,
        ),
        name: widget.name,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await Navigator.of(context).maybePop();
  }

  /// Sem escolha, o mesmo que o computador tiraria do nome.
  String get _sprite =>
      agentAvatar(_name.text.isEmpty ? 'componente' : _name.text);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final screen = _screen;
    return Screen(
      top: false,
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PortraitStage(
            who: Persona('', avatar: _avatar ?? _sprite, color: _color.name),
            height: 206,
            figure: 128,
          ),
          if (screen == null)
            const Expanded(child: Center(child: Spinner(size: 24)))
          else ...[
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                children: _fields(c, screen),
              ),
            ),
            Footer(
              ruled: true,
              child: TouchButton(
                tall: true,
                key: const ValueKey('save-component'),
                label: widget.name == null ? 'Criar componente' : 'Salvar',
                kind: TouchKind.primary,
                loading: _busy,
                onPressed: _name.text.trim().isEmpty
                    ? null
                    : () => unawaited(_save()),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _fields(EgeonColors c, NodeScreen screen) => [
    Row(
      children: [
        Expanded(
          flex: 2,
          child: Labeled(
            label: 'Nome',
            child: Entry(
              key: const ValueKey('component-name'),
              controller: _name,
              placeholder: 'revisor',
              color: _color.color(c),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Labeled(
            label: 'O que faz',
            child: Entry(
              controller: _does,
              placeholder: 'Revisão de código',
              capitalize: true,
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [for (final color in _colors) _swatch(c, color)],
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: PickButton(
            label: 'Modelo',
            value: _modelName(screen),
            onPressed: () => unawaited(_pickModel()),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PickButton(
            label: 'Esforço',
            value: _effort == null ? 'padrão' : effortName(_effort!),
            onPressed: screen.offersEffort
                ? () => unawaited(_pickEffort())
                : null,
          ),
        ),
      ],
    ),
    for (final group in _groups) ...[
      const SizedBox(height: 16),
      Section(
        title: group.key,
        gap: 8,
        children: [
          Tiles(
            columns: 4,
            gap: 8,
            children: [for (final id in group.value) _portrait(c, id)],
          ),
        ],
      ),
    ],
    const SizedBox(height: 16),
    Labeled(
      label: 'Papel',
      hint: 'Quem ele é, em toda conversa',
      child: Entry(
        controller: _prompt,
        placeholder: 'Cuida da interface. Não mexe na API.',
        lines: 8,
        capitalize: true,
      ),
    ),
  ];

  /// O grupo do escolhido primeiro: quem edita vê logo quem ele é.
  Iterable<MapEntry<String, List<String>>> get _groups {
    final all = agentAvatarGroups.entries.toList();
    final first = all.indexWhere(
      (g) => g.value.contains(_avatar ?? 'd-inventora'),
    );
    if (first > 0) all.insert(0, all.removeAt(first));
    return all;
  }

  String _modelName(NodeScreen screen) {
    for (final m in screen.models) {
      if (m.id == _model) return m.label;
    }
    return _model ?? 'padrão';
  }

  Widget _swatch(EgeonColors c, Identity color) {
    final on = color == _color;
    return Semantics(
      selected: on,
      child: Pressable(
        semanticLabel: 'Cor ${color.name}',
        onPressed: () => setState(() => _color = color),
        builder: (context, s) => SizedBox(
          width: 34,
          height: touchTarget,
          child: Center(
            child: Container(
              width: on ? 34 : 26,
              height: on ? 34 : 26,
              padding: on ? const EdgeInsets.all(2) : null,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: on ? Border.all(color: c.textPrimary, width: 2) : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.color(c),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _portrait(EgeonColors c, String id) {
    final on = id == _avatar;
    return Semantics(
      selected: on,
      child: Pressable(
        key: ValueKey('avatar-$id'),
        semanticLabel: agentAvatars[id],
        onPressed: () => setState(() => _avatar = id),
        builder: (context, s) => Container(
          height: 72,
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            color: on
                ? Color.alphaBlend(
                    _color.color(c).withValues(alpha: 0.2),
                    c.carbon,
                  )
                : s.pressed
                ? c.steel
                : c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.xl),
          ),
          foregroundDecoration: on
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(EgeonRadius.xl),
                  border: Border.all(color: c.accent, width: 2),
                )
              : null,
          child: Image.asset(
            'assets/avatars/$id.png',
            package: 'egeon_ds',
            width: 64,
            height: 64,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}
