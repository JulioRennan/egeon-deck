import 'dart:async';

import 'package:egeon_client/features/node/terminal/domain/entities/terminal_key.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/eg/toast.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_terminal_palette.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/touch_field.dart';
import '../../../../commons/widgets/trouble_view.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../agent/presentation/page/agent_settings_page.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../cubit/screen_cubit.dart';
import '../widgets/screen_view.dart';

/// O terminal de verdade de um agente, só enquanto esta tela está aberta.
class TerminalPage extends StatelessWidget {
  const TerminalPage({
    required this.benchId,
    required this.screen,
    required this.title,
    this.who,
    this.agentId,
    super.key,
  });

  final String benchId;

  /// O id da tela, em `screen/<id>`.
  final String screen;
  final String title;

  /// Nulo num terminal comum, que não tem personagem.
  final Persona? who;

  /// O agente, para conversar com ele e configurá-lo.
  final String? agentId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<ScreenCubit>(screen),
    child: Screen(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _bar(context),
          const LinkBanner(),
          Expanded(
            child: BlocBuilder<ScreenCubit, bool>(
              builder: (context, ready) {
                final cubit = context.read<ScreenCubit>();
                return ready
                    ? ColoredBox(
                        color: EgeonTerminalPalette.background,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: ScreenView(
                            buffer: cubit.buffer,
                            onScroll: cubit.scroll,
                          ),
                        ),
                      )
                    : const Center(child: Spinner(size: 24));
              },
            ),
          ),
          const _Keyboard(),
        ],
      ),
    ),
  );

  Widget _bar(BuildContext context) {
    final c = context.eg;
    final activity = context.select<TeamCubit, String?>(
      (team) => team.state
          .of(benchId)
          .thread
          ?.participants
          .where((p) => p.id == agentId)
          .firstOrNull
          ?.activity,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ScreenBar(
        name: Row(
          children: [
            if (who case final who?) ...[
              RoundFace(who, size: 36, activity: activity),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.bar.copyWith(
                  color: who?.tint(c) ?? c.textPrimary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (agentId case final agent?) ...[
            TouchIcon(
              EgIcons.message,
              label: 'Conversar com $title',
              onPressed: () => unawaited(
                push(context, BenchPage(benchId: benchId, room: agent)),
              ),
            ),
            const SizedBox(width: 4),
            TouchIcon(
              EgIcons.settings,
              label: 'Configurar $title',
              onPressed: () => unawaited(
                push(
                  context,
                  AgentSettingsPage(benchId: benchId, agentId: agent),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// As teclas que o teclado do celular não tem e uma linha para escrever.
class _Keyboard extends StatefulWidget {
  const _Keyboard();

  @override
  State<_Keyboard> createState() => _KeyboardState();
}

class _KeyboardState extends State<_Keyboard> {
  static const _keys = [
    ('esc', 'Escape', TerminalKey(key: 'escape')),
    ('tab', 'Tab', TerminalKey(key: 'tab')),
    ('ctrl', 'Control', null),
    ('⇧tab', 'Shift Tab', TerminalKey(key: 'tab', shift: true)),
    ('↑', 'Seta para cima', TerminalKey(key: 'up')),
    ('↓', 'Seta para baixo', TerminalKey(key: 'down')),
    ('↵', 'Enter', TerminalKey(key: 'enter')),
  ];

  final _text = TextEditingController();
  final _focus = FocusNode();
  late final StreamSubscription<String> _notices;

  /// Ligado, a próxima letra vai com Control em vez de entrar na linha.
  var _ctrl = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_typed);
    _notices = context.read<ScreenCubit>().notices.listen((text) {
      if (mounted) showToast(context, title: text, tone: ToastTone.danger);
    });
  }

  @override
  void dispose() {
    unawaited(_notices.cancel());
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() {
    if (!_ctrl || _text.text.isEmpty) return;
    final letter = _text.text.characters.last.toLowerCase();
    setState(() => _ctrl = false);
    context.read<ScreenCubit>().press(TerminalKey(key: letter, ctrl: true));
    _text.clear();
  }

  void _press(TerminalKey? key) {
    unawaited(HapticFeedback.selectionClick());
    if (key == null) {
      // Só com a linha vazia se sabe qual letra veio depois.
      if (_text.text.isNotEmpty) return;
      setState(() => _ctrl = !_ctrl);
      if (_ctrl) _focus.requestFocus();
      return;
    }
    context.read<ScreenCubit>().press(key);
  }

  Future<void> _send() async {
    final typed = _text.text;
    _text.clear();
    final back = await context.read<ScreenCubit>().type(typed);
    if (mounted && back != null && _text.text.isEmpty) _text.text = back;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 12, footerInset(context)),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        spacing: 8,
        children: [
          Row(
            spacing: 6,
            children: [
              for (final (face, name, key) in _keys)
                Expanded(child: _key(c, face, name, key)),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              Expanded(
                child: TouchField(
                  key: const ValueKey('terminal-line'),
                  controller: _text,
                  focusNode: _focus,
                  placeholder: _ctrl
                      ? 'Control + qual letra?'
                      : 'Digitar no terminal',
                  mono: true,
                  maxLines: 4,
                ),
              ),
              TouchIcon(
                EgIcons.sendPlane,
                key: const ValueKey('terminal-send'),
                label: 'Mandar ao terminal',
                color: c.accent,
                onPressed: _send,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _key(EgeonColors c, String face, String name, TerminalKey? key) {
    final on = key == null && _ctrl;
    return Pressable(
      key: ValueKey('key-$face'),
      semanticLabel: name,
      onPressed: () => _press(key),
      builder: (context, s) => Container(
        height: touchTarget,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on
              ? c.accentSoft
              : s.pressed
              ? c.steelActive
              : c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: on ? c.accent : c.lineStrong),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            face,
            style: TouchType.mono(14)
                .copyWith(color: on ? c.accent : c.textPrimary),
          ),
        ),
      ),
    );
  }
}
