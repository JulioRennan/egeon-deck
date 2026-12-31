import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/forms/clock_text.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../commons/widgets/eg/text_area.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_routine.dart';
import '../cubit/routine_form_cubit.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// Criar ou mudar uma rotina. A frase "Como vai ficar" diz o que ela fará
/// antes de guardar, e o teste roda de verdade sem criar nada.
class RoutineFormCard extends StatelessWidget {
  const RoutineFormCard({
    required this.duo,
    required this.routine,
    required this.onClose,
    super.key,
  });

  final Duo duo;

  /// Nula, uma nova.
  final DuoRoutine? routine;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) =>
        inject<RoutineFormCubit>((duo: duo.id, routine: routine?.id)),
    child: _Form(duo: duo, routine: routine, onClose: onClose),
  );
}

/// Os quatro "quando" do formulário: as horas marcadas e o de tempos em tempos.
enum _Rhythm { daily, weekdays, mondays, every }

class _Form extends StatefulWidget {
  const _Form({
    required this.duo,
    required this.routine,
    required this.onClose,
  });

  final Duo duo;
  final DuoRoutine? routine;
  final VoidCallback onClose;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  static const _intervals = [30, 60, 120, 240];

  late final DuoRoutineForm? _old = widget.routine?.form;
  late final _request = TextEditingController(text: _old?.request);
  late final _time = TextEditingController(
    text: switch (_old?.when) {
      DuoAt(:final time) => time,
      _ => '08:00',
    },
  );
  late _Rhythm _rhythm = switch (_old?.when) {
    DuoAt(:final days) => _Rhythm.values.byName(days.name),
    DuoEvery() => _Rhythm.every,
    null => _Rhythm.weekdays,
  };
  late int _minutes = switch (_old?.when) {
    DuoEvery(:final minutes) => minutes,
    _ => 60,
  };
  late final Set<DuoSource> _looksAt = {
    ...?_old?.looksAt,
    if (_old == null) DuoSource.workbenches,
  };
  late DuoOnFind _onFind = _old?.onFind ?? DuoOnFind.tell;
  late bool _alwaysTell = _old?.alwaysTell ?? false;

  @override
  void dispose() {
    _request.dispose();
    _time.dispose();
    super.dispose();
  }

  /// Nulo enquanto falta algo.
  DuoRoutineForm? get _filled {
    final request = _request.text.trim();
    final when = _when;
    if (request.isEmpty || _looksAt.isEmpty || when == null) return null;
    return DuoRoutineForm(
      // O nome sai do pedido; o que ele deu na conversa vale enquanto o
      // pedido for o mesmo.
      name: request == _old?.request.trim() ? _old?.name ?? '' : '',
      request: request,
      when: when,
      looksAt: [
        for (final source in DuoSource.values)
          if (_looksAt.contains(source)) source,
      ],
      onFind: _onFind,
      alwaysTell: _alwaysTell,
    );
  }

  DuoWhen? get _when {
    if (_rhythm == _Rhythm.every) return DuoEvery(_minutes);
    final time = clockOf(_time.text);
    if (time == null) return null;
    return DuoAt(DuoDays.values.byName(_rhythm.name), time);
  }

  void _edit(VoidCallback change) {
    setState(change);
    context.read<RoutineFormCubit>().edited();
  }

  Future<void> _save(DuoRoutineForm form) async {
    final saved = await context.read<RoutineFormCubit>().save(form);
    if (saved && mounted) widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<RoutineFormCubit>().state;
    final filled = _filled;
    final ready = filled != null && !state.isBusy;
    final editing = widget.routine != null;
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: FieldSurface(
        color: context.eg.obsidian,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Mudar a rotina' : 'Nova rotina',
              style: EgeonType.heading.copyWith(
                color: context.eg.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
            _Block(
              title: 'O que ela faz',
              child: TextArea(
                key: const ValueKey('routine-request'),
                controller: _request,
                placeholder: 'Escreva como você falaria com ele',
                rows: 2,
                maxRows: 6,
                autofocus: !editing,
                onChanged: (_) => _edit(() {}),
              ),
            ),
            _Block(
              title: 'Quando',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  _Choices<_Rhythm>(
                    label: 'Quando',
                    options: const [
                      SegmentOption(_Rhythm.daily, 'Todo dia'),
                      SegmentOption(_Rhythm.weekdays, 'Dias úteis'),
                      SegmentOption(_Rhythm.mondays, 'Toda segunda'),
                      SegmentOption(_Rhythm.every, 'Repetindo'),
                    ],
                    value: _rhythm,
                    onChanged: (v) => _edit(() => _rhythm = v),
                  ),
                  if (_rhythm == _Rhythm.every)
                    _Choices<int>(
                      label: 'Intervalo',
                      options: [
                        for (final minutes in {
                          ..._intervals,
                          _minutes,
                        }.toList()..sort())
                          SegmentOption(minutes, intervalText(minutes)),
                      ],
                      value: _minutes,
                      onChanged: (v) => _edit(() => _minutes = v),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        Text('Às', style: duoSmall(context)),
                        TextField(
                          key: const ValueKey('routine-time'),
                          controller: _time,
                          width: 88,
                          mono: true,
                          onChanged: (_) => _edit(() {}),
                        ),
                        if (clockOf(_time.text) == null)
                          Text(
                            'Escreva como 08:30',
                            style: duoSmall(
                              context,
                              color: context.eg.attention,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            _Block(
              title: 'O que ela pode olhar',
              hint: 'Só lê. A memória do Duo entra sempre.',
              child: Wrap(
                spacing: EgeonSpace.s5,
                runSpacing: EgeonSpace.s2,
                children: [
                  for (final source in DuoSource.values)
                    Checkbox(
                      key: ValueKey('routine-source-${source.name}'),
                      checked: _looksAt.contains(source),
                      onChanged: (on) => _edit(
                        () =>
                            on ? _looksAt.add(source) : _looksAt.remove(source),
                      ),
                      label: Text(sourceText(source), style: duoText(context)),
                    ),
                ],
              ),
            ),
            _Block(
              title: 'Se achar algo',
              child: _Choices<DuoOnFind>(
                label: 'Se achar algo',
                options: const [
                  SegmentOption(DuoOnFind.tell, 'Só avisa'),
                  SegmentOption(DuoOnFind.suggest, 'Sugere uma tarefa'),
                  SegmentOption(DuoOnFind.openTask, 'Abre a tarefa'),
                ],
                value: _onFind,
                onChanged: (v) => _edit(() => _onFind = v),
              ),
            ),
            // O que se lê numa issue é texto de qualquer pessoa: dali ele não
            // abre tarefa sozinho (D12).
            if (_onFind == DuoOnFind.openTask &&
                _looksAt.contains(DuoSource.issuesAndPrs))
              Padding(
                padding: const EdgeInsets.only(top: EgeonSpace.s2),
                child: Text(
                  'O que vem de issues e PRs ele só sugere: qualquer pessoa '
                  'escreve ali.',
                  style: duoSmall(context),
                ),
              ),
            _Block(
              title: 'Sem novidade',
              child: _Choices<bool>(
                label: 'Sem novidade',
                options: const [
                  SegmentOption(false, 'Fica quieta'),
                  SegmentOption(true, 'Avisa mesmo assim'),
                ],
                value: _alwaysTell,
                onChanged: (v) => _edit(() => _alwaysTell = v),
              ),
            ),
            if (filled != null)
              _Quote(
                title: 'Como vai ficar',
                text: routineSentence(filled, widget.duo.name),
                filled: true,
              ),
            switch (state) {
              RoutineTrying() => const _Quote(
                title: 'Testando',
                text: 'Ele está olhando agora, como faria na hora marcada.',
              ),
              RoutineTried(:final result) => _Quote(
                key: const ValueKey('routine-tried'),
                title: 'Teste, nada foi criado',
                text: result.found
                    ? result.text
                    : 'Sem novidade. ${result.text}'.trim(),
              ),
              RoutineFailed(:final error) => Padding(
                padding: const EdgeInsets.only(top: EgeonSpace.s3),
                child: Text(
                  duoErrorText(error),
                  key: const ValueKey('routine-error'),
                  style: duoSmall(context, color: context.eg.attention),
                ),
              ),
              RoutineEditing() || RoutineSaving() => const SizedBox.shrink(),
            },
            const SizedBox(height: 18),
            Wrap(
              spacing: EgeonSpace.s2,
              runSpacing: EgeonSpace.s2,
              children: [
                Button(
                  key: const ValueKey('routine-save'),
                  label: editing ? 'Salvar' : 'Criar rotina',
                  kind: ButtonKind.primary,
                  size: ButtonSize.sm,
                  loading: state is RoutineSaving,
                  onPressed: ready ? () => unawaited(_save(filled)) : null,
                ),
                Button(
                  key: const ValueKey('routine-try'),
                  label: 'Testar agora',
                  size: ButtonSize.sm,
                  loading: state is RoutineTrying,
                  onPressed: ready
                      ? () => unawaited(
                          context.read<RoutineFormCubit>().attempt(filled),
                        )
                      : null,
                ),
                Button(
                  label: 'Cancelar',
                  kind: ButtonKind.ghost,
                  size: ButtonSize.sm,
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.child, this.hint});

  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: EgeonSpace.s2,
      children: [
        Text(title, style: duoText(context, strong: true)),
        child,
        if (hint case final hint?) Text(hint, style: duoSmall(context)),
      ],
    ),
  );
}

/// A escolha que encolhe junto com a coluna em vez de estourar.
class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SegmentedControl<T>(
        label: label,
        options: options,
        value: value,
        onChanged: onChanged,
      ),
    ),
  );
}

class _Quote extends StatelessWidget {
  const _Quote({
    required this.title,
    required this.text,
    this.filled = false,
    super.key,
  });

  final String title;
  final String text;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      margin: EdgeInsets.only(top: filled ? EgeonSpace.s5 : EgeonSpace.s3),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: filled ? c.graphite : null,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: filled ? null : Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: EgeonSpace.s1,
        children: [
          Text(title, style: duoSmall(context)),
          Text(text, style: duoText(context)),
        ],
      ),
    );
  }
}
