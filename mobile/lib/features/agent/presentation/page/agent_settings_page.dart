import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/node_settings.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../widgets/dials.dart';

/// O modelo, o papel e as regras de um agente. Nada muda até o Aplicar.
class AgentSettingsPage extends StatefulWidget {
  const AgentSettingsPage({
    required this.benchId,
    required this.agentId,
    super.key,
  });

  final String benchId;
  final String agentId;

  @override
  State<AgentSettingsPage> createState() => _AgentSettingsPageState();
}

class _AgentSettingsPageState extends State<AgentSettingsPage> {
  final _role = TextEditingController();
  final _rules = TextEditingController();

  /// O papel e as regras como estão; nulo até o computador responder.
  ({String role, String rules})? _saved;
  Dial? _model;
  Dial? _effort;
  bool? _ultracode;
  bool? _maestro;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final ok = await attempt(context, () async {
      final form = await inject<NodeFormRepository>().open(
        widget.benchId,
        nodeId: widget.agentId,
      );
      if (!mounted) return;
      final fields = form.screen.fields;
      setState(() {
        _saved = (role: fields.prompt ?? '', rules: fields.rules ?? '');
        _role.text = _saved!.role;
        _rules.text = _saved!.rules;
      });
    });
    if (!ok && mounted) await Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _role.dispose();
    _rules.dispose();
    super.dispose();
  }

  Map<String, Object?> _changes(ChatParticipantInfo agent, AgentStatus? now) {
    final (role, rules) = (_role.text.trim(), _rules.text.trim());
    return {
      if (_model case (:final value)?) 'model': value,
      if (_effort case (:final value)?) 'effort': value,
      if (_ultracode case final on? when on != now?.ultracode?.on)
        'ultracode': on,
      if (_maestro case final on? when on != agent.maestro) 'maestro': on,
      if (_saved != null && role != _saved!.role.trim())
        'role': role.isEmpty ? null : role,
      if (_saved != null && rules != _saved!.rules.trim())
        'rules': rules.isEmpty ? null : rules,
    };
  }

  Future<void> _apply(Map<String, Object?> changes) async {
    setState(() => _busy = true);
    final done = await attempt(
      context,
      () => inject<NodeSettings>().set(widget.benchId, widget.agentId, changes),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = context.select<TeamCubit, ChatParticipantInfo?>(
      (team) => team.state
          .of(widget.benchId)
          .thread
          ?.participants
          .where((p) => p.id == widget.agentId)
          .firstOrNull,
    );
    return Screen(
      bottom: false,
      child: agent == null
          ? const Column(
              children: [
                ScreenBar(title: 'Configurar'),
                EmptyNote(title: 'Ele saiu da bancada'),
              ],
            )
          : Feed<AgentStatus>(
              open: () =>
                  inject<AgentRepository>(widget.benchId).watch(widget.agentId),
              builder: (context, status) => _form(c, agent, status),
            ),
    );
  }

  Widget _form(EgeonColors c, ChatParticipantInfo agent, AgentStatus? status) {
    final who = Persona.of(agent);
    final changes = _changes(agent, status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenBar(
          name: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Configurar '),
                named(agent.title, who.tint(c)),
              ],
            ),
          ),
          actions: [RoundFace(who, size: 44), const SizedBox(width: 12)],
        ),
        if (_saved == null)
          const Expanded(child: Center(child: Spinner(size: 24)))
        else ...[
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Dials(
                  status: status,
                  model: _model,
                  effort: _effort,
                  onModel: (model) => setState(() => _model = (value: model)),
                  onEffort: (effort) =>
                      setState(() => _effort = (value: effort)),
                ),
                const SizedBox(height: 14),
                ...ruled(context, [
                  if (status?.ultracode case final ultracode?
                      when ultracode.available)
                    ToggleRow(
                      key: const ValueKey('ultracode'),
                      title: 'Ultracode',
                      detail: 'Workflow dinâmico em toda tarefa',
                      on: _ultracode ?? ultracode.on,
                      onChanged: (on) => setState(() => _ultracode = on),
                    ),
                  ToggleRow(
                    key: const ValueKey('maestro'),
                    title: 'Maestro',
                    detail: 'Monta o time e aprova as permissões dele',
                    on: _maestro ?? agent.maestro,
                    onChanged: (on) => setState(() => _maestro = on),
                  ),
                ]),
                const SizedBox(height: 14),
                Labeled(
                  label: 'Papel',
                  hint: 'Quem este terminal é',
                  child: Entry(
                    key: const ValueKey('role'),
                    controller: _role,
                    placeholder: 'Cuida da interface. Não mexe na API.',
                    lines: 8,
                    capitalize: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 14),
                Labeled(
                  label: 'Regras',
                  hint: 'Somam às da bancada',
                  child: Entry(
                    key: const ValueKey('rules'),
                    controller: _rules,
                    placeholder: 'Pergunte antes de commitar.',
                    lines: 8,
                    capitalize: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 14),
                ContextRow(
                  benchId: widget.benchId,
                  agentId: agent.id,
                  name: agent.title,
                  status: status,
                ),
              ],
            ),
          ),
          Footer(
            ruled: true,
            note: 'Aplicar reinicia o terminal. A conversa continua.',
            child: TouchButton(
              key: const ValueKey('apply'),
              label: 'Aplicar',
              kind: TouchKind.primary,
              loading: _busy,
              onPressed: changes.isEmpty
                  ? null
                  : () => unawaited(_apply(changes)),
            ),
          ),
        ],
      ],
    );
  }
}
