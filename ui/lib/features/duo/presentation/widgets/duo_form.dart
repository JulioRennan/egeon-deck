import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/utils/pixel_motion/duo/duo_states.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/step_dialog.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/domain/entities/organization.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo_profile.dart';
import '../cubit/duo_form_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_agent_fields.dart';
import 'duo_face.dart';
import 'duo_face_picker.dart';
import 'duo_parts.dart';
import 'duo_scope.dart';
import 'duo_words.dart';

/// Cria um Duo em três passos. Volta com o nome guardado; nulo, nada foi
/// guardado.
Future<String?> showDuoForm(BuildContext context) {
  final board = context.read<DuosCubit>().state.board;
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
        workspaces: board.organization.workspaces,
        taken: board.takenFrom(null),
        onSaving: (on) => saving = on,
        close: close,
      ),
    ),
  );
}

class _DuoForm extends StatefulWidget {
  const _DuoForm({
    required this.workspaces,
    required this.taken,
    required this.onSaving,
    required this.close,
  });

  final List<OrgWorkspace> workspaces;

  /// Os projetos que já têm um Duo.
  final Map<String, String> taken;
  final ValueChanged<bool> onSaving;
  final void Function([String? name]) close;

  @override
  State<_DuoForm> createState() => _DuoFormState();
}

class _DuoFormState extends State<_DuoForm> {
  final _name = TextEditingController();
  String _face = duoFace('');
  Set<String> _projects = {};
  String? _model;
  String? _effort;
  String? _config;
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
    name: _name.text.trim(),
    face: _face,
    projects: [
      // Na ordem do menu; o projeto que saiu dele não volta.
      for (final workspace in widget.workspaces)
        for (final project in workspace.projects)
          if (_projects.contains(project.id)) project.id,
    ],
    workspaces: [
      for (final workspace in widget.workspaces)
        if (isWholeWorkspace(workspace, _projects)) workspace.id,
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

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<DuoFormCubit, DuoFormState>(
        listener: (_, state) => widget.onSaving(state.isSaving),
        builder: _create,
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
          duo: 'novo',
          state: duoStateOf(DuoScenery.still.id),
          size: 96,
        ),
        Expanded(
          child: TextField(
            key: const ValueKey('duo-form-name'),
            controller: _name,
            label: 'Nome',
            placeholder: 'Como você quer chamar',
            autofocus: true,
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
      'Ele só vê e só abre bancadas no que estiver marcado. Cada projeto tem '
      'um Duo só.',
      style: duoSmall(context),
    ),
    const SizedBox(height: EgeonSpace.s3),
    DuoScope(
      workspaces: widget.workspaces,
      chosen: _projects,
      taken: widget.taken,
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
    return [
      DuoAgentFields(
        agent: agent,
        model: _model,
        effort: _effort,
        config: _config,
        onModel: (model) => _edit(() => _model = model),
        onEffort: (effort) => _edit(() => _effort = effort),
        onConfig: (config) => _edit(() => _config = config),
      ),
      const SizedBox(height: EgeonSpace.s4),
      DuoBox(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text('Já vem assim', style: duoText(context, strong: true)),
            Text(
              'Até ${DuoProfile.defaultLimit} bancadas trabalham ao mesmo tempo, e as outras '
              'esperam a vez. Pôr na main, publicar e apagar trabalho não '
              'salvo pedem o seu sim. Dá para mudar o limite na configuração '
              'dele.',
              style: duoSmall(context),
            ),
          ],
        ),
      ),
    ];
  }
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
