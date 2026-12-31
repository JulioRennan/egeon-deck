import 'dart:async';

import 'package:egeon_client/commons/utils/effort_names.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../commons/widgets/eg/select.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/step_dialog.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/domain/entities/organization.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../node/agent/presentation/widgets/cli_cards.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_agent.dart';
import '../../domain/entities/duo_profile.dart';
import '../cubit/duo_form_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_face.dart';
import 'duo_face_picker.dart';
import 'duo_parts.dart';
import 'duo_scope.dart';
import 'duo_words.dart';

/// Cria um Duo em três passos ou, com [duo], ajusta o que já existe. Volta com
/// o nome guardado; nulo, nada foi guardado.
Future<String?> showDuoForm(BuildContext context, {Duo? duo}) {
  final workspaces = context
      .read<DuosCubit>()
      .state
      .board
      .organization
      .workspaces;
  // A pergunta de teste leva um tempo: um clique fora não pode esconder a
  // resposta dela.
  var saving = false;
  return showFormDialog<String>(
    context,
    width: 640,
    canDismiss: () => !saving,
    builder: (context, close) => BlocProvider(
      create: (_) => inject<DuoFormCubit>(),
      child: _DuoForm(
        duo: duo,
        workspaces: workspaces,
        onSaving: (on) => saving = on,
        close: close,
      ),
    ),
  );
}

class _DuoForm extends StatefulWidget {
  const _DuoForm({
    required this.duo,
    required this.workspaces,
    required this.onSaving,
    required this.close,
  });

  final Duo? duo;
  final List<OrgWorkspace> workspaces;
  final ValueChanged<bool> onSaving;
  final void Function([String? name]) close;

  @override
  State<_DuoForm> createState() => _DuoFormState();
}

class _DuoFormState extends State<_DuoForm> {
  late final DuoProfile? _old = widget.duo?.profile;
  late final _name = TextEditingController(text: _old?.name);
  late String _face = duoFace(_old?.face ?? '');
  late Set<String> _projects = {...?_old?.projects};
  late String? _model = _old?.model;
  late String? _effort = _old?.effort;
  late String? _config = _old?.config;
  int _step = 0;

  static const _steps = [
    'Quem é ele',
    'Do que ele cuida',
    'Que agente ele usa',
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) {
    setState(change);
    context.read<DuoFormCubit>().edited();
  }

  bool get _named => _name.text.trim().isNotEmpty;

  DuoProfile get _profile => DuoProfile(
    id: _old?.id ?? '',
    name: _name.text.trim(),
    face: _face,
    projects: [
      // Na ordem do menu; o projeto que saiu dele não volta.
      for (final workspace in widget.workspaces)
        for (final project in workspace.projects)
          if (_projects.contains(project.id)) project.id,
    ],
    config: _config,
    model: _model,
    effort: _effort,
  );

  Future<void> _save() async {
    final profile = _profile;
    if (await context.read<DuoFormCubit>().save(profile) && mounted) {
      widget.close(profile.name);
    }
  }

  Future<void> _dismiss(Duo duo) async {
    final cubit = context.read<DuoFormCubit>();
    final sure = await confirmDialog(
      context,
      title: 'Apagar ${duo.name}?',
      message:
          'Somem a conversa, os combinados e as rotinas dele, e as tarefas em '
          'andamento param. As bancadas e as branches ficam com você.',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (!sure) return;
    if (await cubit.dismiss(duo.id) && mounted) widget.close();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<DuoFormCubit, DuoFormState>(
        listener: (_, state) => widget.onSaving(state.isSaving),
        builder: (context, state) =>
            widget.duo == null ? _create(context, state) : _adjust(state),
      );

  Widget _create(BuildContext context, DuoFormState state) {
    final last = _step == _steps.length - 1;
    final name = _name.text.trim();
    final ready = switch (_step) {
      0 => _named,
      1 => _projects.isNotEmpty,
      _ => _named && _projects.isNotEmpty && (state.agent?.available ?? false),
    };
    void next() => setState(() => _step++);
    return StepDialog(
      title: 'Criar um Duo',
      subtitle:
          'Você conversa com ele, e ele abre as bancadas, fala com os '
          'maestros e confere o que volta.',
      steps: _steps,
      current: _step,
      footer: state.isSaving
          ? 'Fazendo uma pergunta de teste. Ele só nasce se responder.'
          : '',
      actions: [
        Button(
          label: _step == 0 ? 'Cancelar' : 'Voltar',
          kind: ButtonKind.ghost,
          onPressed: state.isSaving
              ? null
              : _step == 0
              ? widget.close
              : () => setState(() => _step--),
        ),
        Button(
          key: const ValueKey('duo-form-next'),
          label: last ? 'Criar ${name.isEmpty ? 'o Duo' : name}' : 'Continuar',
          kind: ButtonKind.primary,
          loading: state.isSaving,
          onPressed: !ready
              ? null
              : last
              ? () => unawaited(_save())
              : next,
        ),
      ],
      child: _Scroll(
        key: ValueKey('duo-form-step-$_step'),
        children: [
          ..._failure(state),
          ...switch (_step) {
            0 => _identity(onSubmitted: _named ? next : null),
            1 => _scope(),
            _ => _agent(state),
          },
        ],
      ),
    );
  }

  Widget _adjust(DuoFormState state) {
    final duo = widget.duo!;
    return FramedDialog(
      title: 'Configurar ${duo.name}',
      height: 680,
      actions: [
        Button(
          label: 'Cancelar',
          kind: ButtonKind.ghost,
          onPressed: state.isSaving ? null : widget.close,
        ),
        Button(
          key: const ValueKey('duo-form-save'),
          label: 'Salvar',
          kind: ButtonKind.primary,
          loading: state.isSaving,
          onPressed: _named && _projects.isNotEmpty
              ? () => unawaited(_save())
              : null,
        ),
      ],
      child: _Scroll(
        children: [
          ..._failure(state),
          _Title(_steps[0], first: true),
          ..._identity(),
          _Title(_steps[1]),
          ..._scope(),
          _Title(_steps[2]),
          ..._agent(state),
          const SizedBox(height: EgeonSpace.s6),
          Align(
            alignment: Alignment.centerLeft,
            child: Button(
              key: const ValueKey('duo-form-dismiss'),
              label: 'Apagar este Duo',
              kind: ButtonKind.danger,
              size: ButtonSize.sm,
              onPressed: state.isSaving ? null : () => unawaited(_dismiss(duo)),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _failure(DuoFormState state) => [
    if (state case DuoFormFailed(:final error)) ...[
      NoticeBanner(
        key: const ValueKey('duo-form-error'),
        tone: BannerTone.attention,
        child: Text(duoErrorText(error)),
      ),
      const SizedBox(height: EgeonSpace.s4),
    ],
  ];

  List<Widget> _identity({VoidCallback? onSubmitted}) => [
    Row(
      spacing: EgeonSpace.s5,
      children: [
        DuoAvatar(
          _face,
          duo: widget.duo?.id ?? 'novo',
          task: duoTaskOf(DuoDoing.idle),
          size: 96,
        ),
        Expanded(
          child: TextField(
            key: const ValueKey('duo-form-name'),
            controller: _name,
            label: 'Nome',
            placeholder: 'Como você quer chamar',
            autofocus: widget.duo == null,
            onChanged: (_) => _edit(() {}),
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
          ),
        ),
      ],
    ),
    const SizedBox(height: EgeonSpace.s5),
    DuoFacePicker(
      selected: _face,
      onSelected: (face) => _edit(() => _face = face),
    ),
  ];

  List<Widget> _scope() => [
    Text(
      'Ele só vê e só abre bancadas no que estiver marcado.',
      style: duoSmall(context),
    ),
    const SizedBox(height: EgeonSpace.s3),
    DuoScope(
      workspaces: widget.workspaces,
      chosen: _projects,
      onChanged: (projects) => _edit(() => _projects = projects),
    ),
  ];

  List<Widget> _agent(DuoFormState state) {
    final agent = state.agent;
    if (agent == null) {
      return [
        if (state is! DuoFormFailed)
          const Padding(
            padding: EdgeInsets.all(EgeonSpace.s6),
            child: Center(child: Spinner()),
          ),
      ];
    }
    final screen = agent.screen;
    final fallback = screen.models.firstOrNull?.label ?? 'padrão do CLI';
    final mine = [
      for (final cli in agent.clis)
        if (cli.key == DuoAgentChoices.cli)
          CliChoice(key: cli.key, name: cli.name),
    ];
    return [
      if (mine.isEmpty)
        const NoticeBanner(
          tone: BannerTone.attention,
          child: Text(
            'O Duo usa o Claude Code, e ele não foi encontrado nesta máquina.',
          ),
        )
      else
        CliCards(clis: mine, selected: DuoAgentChoices.cli, onSelected: (_) {}),
      const SizedBox(height: EgeonSpace.s2),
      Text(
        'Por enquanto ele trabalha só com o Claude Code, e abre as bancadas '
        'com ele também.',
        style: duoSmall(context),
      ),
      const SizedBox(height: EgeonSpace.s4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: EgeonSpace.s3,
        children: [
          Expanded(
            child: Select<String?>(
              key: const ValueKey('duo-form-model'),
              label: 'Modelo',
              placeholder: fallback,
              options: [
                for (final m in screen.models) SelectOption(m.id, m.label),
              ],
              value: _model,
              onChanged: screen.offersModel
                  ? (id) => _edit(() => _model = id)
                  : null,
            ),
          ),
          Expanded(
            child: Select<String?>(
              key: const ValueKey('duo-form-effort'),
              label: 'Esforço',
              placeholder: fallback,
              options: [
                SelectOption(null, fallback),
                for (final e in screen.efforts) SelectOption(e, effortName(e)),
              ],
              value: _effort,
              onChanged: screen.offersEffort
                  ? (effort) => _edit(() => _effort = effort)
                  : null,
            ),
          ),
        ],
      ),
      if (screen.offersConfig) ...[
        const SizedBox(height: EgeonSpace.s4),
        Select<String?>(
          key: const ValueKey('duo-form-config'),
          label: 'Conta',
          placeholder: 'usa a do sistema',
          mono: true,
          options: [
            for (final c in screen.configItems) SelectOption(c.value, c.title),
          ],
          value: _config,
          onChanged: (config) => _edit(() => _config = config),
        ),
      ],
      const SizedBox(height: EgeonSpace.s4),
      DuoBox(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text('Já vem assim', style: duoText(context, strong: true)),
            Text(
              'Sem limite de gasto. Cuida de uma tarefa por vez, e as outras '
              'esperam na fila. Merge na principal, deploy, apagar trabalho '
              'não salvo e falar com pessoas pedem o seu sim.',
              style: duoSmall(context),
            ),
          ],
        ),
      ),
    ];
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: first ? EgeonSpace.s2 : EgeonSpace.s6,
      bottom: EgeonSpace.s3,
    ),
    child: Text(text, style: duoText(context, strong: true)),
  );
}

class _Scroll extends StatelessWidget {
  const _Scroll({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FieldSurface(
    color: context.eg.obsidian,
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s6,
        vertical: EgeonSpace.s5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
