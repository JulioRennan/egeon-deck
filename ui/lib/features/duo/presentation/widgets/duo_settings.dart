import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/utils/pixel_motion/duo/duo_states.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_profile.dart';
import '../cubit/duo_form_cubit.dart';
import 'duo_agent_fields.dart';
import 'duo_face.dart';
import 'duo_face_picker.dart';
import 'duo_memory.dart';
import 'duo_parts.dart';
import 'duo_scope.dart';
import 'duo_words.dart';

/// A configuração de um Duo, no lugar da conversa. Cada mudança vale na hora:
/// não há o que salvar.
class DuoSettings extends StatefulWidget {
  const DuoSettings({required this.duo, required this.board, super.key});

  final Duo duo;
  final DuoBoard board;

  @override
  State<DuoSettings> createState() => _DuoSettingsState();
}

class _DuoSettingsState extends State<DuoSettings> {
  late final DuoFormCubit _cubit;
  late final _name = TextEditingController(text: widget.duo.name);
  late String _face;
  late Set<String> _projects;
  late int _limit;
  late String? _model;
  late String? _effort;
  late String? _config;
  late String? _routineModel;
  late String? _maestroModel;
  late DuoTone _tone;
  bool _faces = false;

  /// O nome se escreve letra a letra: vale quando você para.
  Timer? _typing;
  static const _pause = Duration(milliseconds: 700);

  /// Mudou enquanto a mudança de antes ainda ia.
  bool _again = false;

  @override
  void initState() {
    super.initState();
    _cubit = context.read<DuoFormCubit>();
    _take(widget.duo.profile);
  }

  void _take(DuoProfile profile) {
    _face = duoFace(profile.face);
    _projects = {...profile.projects};
    _limit = profile.limit;
    _model = profile.model;
    _effort = profile.effort;
    _config = profile.config;
    _routineModel = profile.routineModel;
    _maestroModel = profile.maestroModel;
    _tone = profile.tone;
  }

  @override
  void dispose() {
    if (_typing?.isActive ?? false) {
      _typing!.cancel();
      if (_name.text.trim().isNotEmpty) unawaited(_cubit.save(_profile));
    }
    _name.dispose();
    super.dispose();
  }

  DuoProfile get _profile {
    final saved = widget.duo.profile;
    final name = _name.text.trim();
    final workspaces = widget.board.organization.workspaces;
    return DuoProfile(
      id: saved.id,
      name: name.isEmpty ? saved.name : name,
      face: _face,
      // Sem projeto nenhum o core recusa: até você marcar um, vale o de antes.
      projects: _projects.isEmpty
          ? saved.projects
          : [
              for (final workspace in workspaces)
                for (final project in workspace.projects)
                  if (_projects.contains(project.id)) project.id,
            ],
      workspaces: _projects.isEmpty
          ? saved.workspaces
          : [
              for (final workspace in workspaces)
                if (isWholeWorkspace(workspace, _projects)) workspace.id,
            ],
      limit: _limit,
      config: _config,
      model: _model,
      effort: _effort,
      routineModel: _routineModel,
      maestroModel: _maestroModel,
      tone: _tone,
    );
  }

  void _edit(VoidCallback change) {
    setState(change);
    unawaited(_save());
  }

  Future<void> _save() async {
    _typing?.cancel();
    if (_cubit.state.isSaving) {
      _again = true;
      return;
    }
    do {
      _again = false;
      final saved = await _cubit.save(_profile);
      if (!mounted) return;
      if (!saved) {
        // Recusado: a tela volta a dizer o que vale.
        _again = false;
        setState(() => _take(widget.duo.profile));
        _name.text = widget.duo.name;
      }
    } while (_again);
  }

  void _renamed(String _) {
    _typing?.cancel();
    _typing = Timer(_pause, () => unawaited(_save()));
  }

  Future<void> _dismiss() async {
    final sure = await confirmDialog(
      context,
      title: 'Apagar ${widget.duo.name}?',
      message:
          'Some a conversa, a memória e as rotinas dele, sem volta. As '
          'bancadas ficam com você.',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    // Apagado, o Duo sai da lista e a casca fecha a tela.
    if (sure) await _cubit.dismiss(widget.duo.id);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<DuoFormCubit, DuoFormState>(
    builder: (context, state) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [
                if (state case DuoFormFailed(:final error))
                  NoticeBanner(
                    key: const ValueKey('duo-settings-error'),
                    tone: BannerTone.attention,
                    child: Text(duoErrorText(error)),
                  ),
                _identity(),
                if (_faces)
                  DuoBox(
                    child: DuoFacePicker(
                      selected: _face,
                      onSelected: (face) => _edit(() => _face = face),
                    ),
                  ),
                if (box.maxWidth < _twoColumns) ...[
                  ..._left(state),
                  ..._right(),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: _gap,
                    children: [
                      for (final column in [_left(state), _right()])
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: _gap,
                            children: column,
                          ),
                        ),
                    ],
                  ),
                _foot(),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  static const _gap = 28.0;
  static const _twoColumns = 820.0;

  Widget _identity() => Row(
    spacing: EgeonSpace.s5,
    children: [
      DuoAvatar(
        _face,
        duo: widget.duo.id,
        state: duoStateOf(DuoScenery.still.id),
        size: 72,
      ),
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: TextField(
            key: const ValueKey('duo-settings-name'),
            controller: _name,
            label: 'Nome',
            onChanged: _renamed,
            onSubmitted: (_) => unawaited(_save()),
          ),
        ),
      ),
      Button(
        key: const ValueKey('duo-settings-face'),
        label: _faces ? 'Esconder os rostos' : 'Trocar rosto',
        size: ButtonSize.sm,
        onPressed: () => setState(() => _faces = !_faces),
      ),
    ],
  );

  List<Widget> _left(DuoFormState state) => [
    _Block(
      title: 'Escopo',
      children: [
        Text(
          'Ele só vê e só abre bancadas no que estiver marcado. Cada projeto '
          'tem um Duo só.',
          style: duoSmall(context),
        ),
        const SizedBox(height: EgeonSpace.s3),
        DuoScope(
          workspaces: widget.board.organization.workspaces,
          chosen: _projects,
          taken: widget.board.takenFrom(widget.duo.id),
          onChanged: (projects) => projects.isEmpty
              ? setState(() => _projects = projects)
              : _edit(() => _projects = projects),
        ),
        if (_projects.isEmpty)
          Text(
            'Sem projeto, ele não consegue abrir bancada. Enquanto nenhum '
            'estiver marcado, valem os de antes.',
            key: const ValueKey('duo-settings-no-project'),
            style: duoSmall(context, color: context.eg.attention),
          ),
      ],
    ),
    _Block(
      title: 'Agente',
      children: switch (state.agent) {
        null => const [
          Padding(
            padding: EdgeInsets.all(EgeonSpace.s6),
            child: Center(child: Spinner()),
          ),
        ],
        final agent => [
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: EgeonSpace.s3,
            children: [
              Expanded(
                child: DuoModelField(
                  key: const ValueKey('duo-settings-routine-model'),
                  label: 'Modelo das rotinas',
                  agent: agent,
                  value: _routineModel,
                  onChanged: (model) => _edit(() => _routineModel = model),
                ),
              ),
              Expanded(
                child: DuoModelField(
                  key: const ValueKey('duo-settings-maestro-model'),
                  label: 'Modelo dos maestros novos',
                  agent: agent,
                  value: _maestroModel,
                  onChanged: (model) => _edit(() => _maestroModel = model),
                ),
              ),
            ],
          ),
          const SizedBox(height: EgeonSpace.s3),
          Text(
            'O gasto sai do plano da conta escolhida.',
            style: duoSmall(context),
          ),
        ],
      },
    ),
    _Block(
      title: 'Jeito de falar',
      children: [
        _Setting(
          title: 'Tom',
          line: 'Só com você. O recado para o maestro não muda.',
          control: SegmentedControl<DuoTone>(
            key: const ValueKey('duo-settings-tone'),
            label: 'Tom',
            value: _tone,
            onChanged: (tone) => _edit(() => _tone = tone),
            options: const [
              SegmentOption(DuoTone.direct, 'Direto'),
              SegmentOption(DuoTone.warm, 'Acolhedor'),
              SegmentOption(DuoTone.formal, 'Formal'),
            ],
          ),
        ),
      ],
    ),
  ];

  List<Widget> _right() => [
    _Block(
      title: 'Bancadas',
      children: [
        _Setting(
          title: 'Trabalhando ao mesmo tempo',
          line: 'Crie quantas quiser. As que passam do limite esperam a vez.',
          control: _limit == 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: EgeonSpace.s2,
                  children: [
                    Text('Sem limite', style: duoText(context)),
                    Button(
                      key: const ValueKey('duo-settings-limit-on'),
                      label: 'Limitar',
                      size: ButtonSize.sm,
                      onPressed: () =>
                          _edit(() => _limit = DuoProfile.defaultLimit),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: EgeonSpace.s1,
                  children: [
                    IconButton(
                      key: const ValueKey('duo-settings-limit-less'),
                      icon: EgIcons.minus,
                      tooltip: 'Uma a menos',
                      compact: true,
                      onPressed: _limit > 1
                          ? () => _edit(() => _limit--)
                          : null,
                    ),
                    SizedBox(
                      width: 24,
                      child: Text(
                        '$_limit',
                        key: const ValueKey('duo-settings-limit'),
                        textAlign: TextAlign.center,
                        style: duoText(context, strong: true),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('duo-settings-limit-more'),
                      icon: EgIcons.plus,
                      tooltip: 'Uma a mais',
                      compact: true,
                      onPressed: () => _edit(() => _limit++),
                    ),
                    Button(
                      key: const ValueKey('duo-settings-limit-off'),
                      label: 'Tirar o limite',
                      kind: ButtonKind.ghost,
                      size: ButtonSize.sm,
                      onPressed: () => _edit(() => _limit = 0),
                    ),
                  ],
                ),
        ),
        const _Setting(
          title: 'Quando a tarefa entra na main',
          line:
              'A bancada dela é apagada e o registro fica em Tarefas. Se '
              'sobrou algo só nela, ela fica e ele avisa.',
        ),
      ],
    ),
    _Block(
      title: 'Memória',
      children: [
        Text(
          'O que você disse na conversa e ele segue sempre.',
          style: duoSmall(context),
        ),
        if (widget.duo.memory.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s3),
            child: Text('Nada ainda.', style: duoText(context)),
          )
        else
          DuoMemoryList(widget.duo),
        const SizedBox(height: EgeonSpace.s5),
        Text('Sempre pergunta antes de', style: duoText(context, strong: true)),
        for (final act in const [
          'Pôr na main',
          'Publicar uma versão ou fazer deploy',
          'Apagar trabalho que só existe na bancada',
        ])
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s1),
            child: Text(act, style: duoText(context)),
          ),
      ],
    ),
  ];

  Widget _foot() => Row(
    children: [
      Expanded(
        child: Text('As mudanças valem na hora.', style: duoSmall(context)),
      ),
      Button(
        key: const ValueKey('duo-settings-dismiss'),
        label: 'Apagar este Duo',
        kind: ButtonKind.danger,
        size: ButtonSize.sm,
        onPressed: () => unawaited(_dismiss()),
      ),
    ],
  );
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DuoBox(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: EgeonType.heading.copyWith(
            color: context.eg.textPrimary,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: EgeonSpace.s2),
        ...children,
      ],
    ),
  );
}

/// Uma linha: o que é, o que muda e o controle à direita.
class _Setting extends StatelessWidget {
  const _Setting({required this.title, required this.line, this.control});

  final String title;
  final String line;
  final Widget? control;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      spacing: EgeonSpace.s4,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: duoText(context)),
              Text(line, style: duoSmall(context)),
            ],
          ),
        ),
        ?control,
      ],
    ),
  );
}
