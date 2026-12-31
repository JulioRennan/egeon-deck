import 'dart:async';

import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/toast.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/rising_panel.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../commons/widgets/touch_field.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../cubit/review_cubit.dart';

/// Um trecho numa linha só.
String oneLine(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

/// O trecho escolhido e o que fazer com ele. As alças continuam ajustando.
class PassagePanel extends StatelessWidget {
  const PassagePanel(this.passage, {required this.onCite, super.key});

  final ReviewComment passage;
  final VoidCallback onCite;

  @override
  Widget build(BuildContext context) {
    final review = context.read<ReviewCubit>();
    return RisingPanel(
      key: const ValueKey('passage'),
      label: 'Trecho escolhido',
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '“${oneLine(passage.excerpt)}”',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.body,
              ),
            ),
            _Close(
              key: const ValueKey('passage-drop'),
              label: 'Largar o trecho',
              onPressed: review.drop,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _Actions(
          main: TouchButton(
            key: const ValueKey('passage-comment'),
            label: 'Comentar',
            kind: TouchKind.primary,
            onPressed: review.write,
          ),
          other: TouchButton(
            key: const ValueKey('passage-cite'),
            label: 'Citar no composer',
            onPressed: onCite,
          ),
          icon: TouchIcon(
            EgIcons.copy,
            key: const ValueKey('passage-copy'),
            label: 'Copiar',
            size: 18,
            color: context.eg.textPrimary,
            onPressed: () {
              unawaited(
                Clipboard.setData(ClipboardData(text: passage.excerpt)),
              );
              review.drop();
              showToast(context, title: 'Copiado', tone: ToastTone.success);
            },
          ),
        ),
      ],
    );
  }
}

/// O comentário sobre um trecho: para quem vai, o texto, e se vai agora ou
/// espera na revisão.
class CommentPanel extends StatefulWidget {
  const CommentPanel(this.state, {required this.onSent, super.key});

  final ReviewWriting state;

  /// Foi: o que dizer, na tela que fica quando o painel fecha.
  final ValueChanged<String> onSent;

  @override
  State<CommentPanel> createState() => _CommentPanelState();
}

class _CommentPanelState extends State<CommentPanel> {
  late final _text = TextEditingController(text: _review.draft);
  final _focus = FocusNode(debugLabel: 'comment');

  ReviewCubit get _review => context.read<ReviewCubit>();

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      _review.typed(_text.text);
      setState(() {});
    });
    // O `autofocus` não tira o foco do trecho que se acabou de escolher.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _sendNow(String name) async {
    final onSent = widget.onSent;
    if (await attempt(context, _review.sendNow)) onSent('Enviado a $name');
  }

  Future<void> _pickAgent() async {
    final review = _review;
    final to = await pickOne<String>(
      context,
      title: 'Para quem',
      selected: widget.state.agent,
      options: [
        for (final id in widget.state.agents)
          (value: id, label: People.nameOf(context, id), detail: null),
      ],
    );
    if (to != null) review.retarget(to);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.state;
    final passage = state.passage;
    final number = state.numberOf(passage);
    final agent = state.agent;
    final ready =
        agent != null && !state.sending && _text.text.trim().isNotEmpty;
    return RisingPanel(
      key: const ValueKey('comment'),
      label: 'Comentário',
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                number == null
                    ? 'Comentário em ${passage.section}'
                    : 'Comentário $number em ${passage.section}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.name,
              ),
            ),
            if (number != null)
              TouchIcon(
                EgIcons.trash,
                key: const ValueKey('comment-delete'),
                label: 'Apagar comentário',
                size: 18,
                onPressed: state.sending ? null : () => _review.remove(passage),
              ),
            _Close(
              key: const ValueKey('comment-cancel'),
              label: 'Cancelar',
              onPressed: state.sending ? null : _review.drop,
            ),
          ],
        ),
        if (passage.excerpt.trim().isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.accent, width: 2)),
            ),
            child: Text(
              oneLine(passage.excerpt),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TouchType.hint.copyWith(color: c.textSecondary),
            ),
          ),
        TouchField(
          key: const ValueKey('comment-field'),
          controller: _text,
          placeholder: 'O que mudar aqui…',
          focusNode: _focus,
          maxLines: 4,
        ),
        _to(context, agent),
        _Actions(
          main: TouchButton(
            key: const ValueKey('comment-add'),
            label: 'Adicionar à revisão',
            kind: TouchKind.primary,
            padding: 8,
            onPressed: ready ? _review.add : null,
          ),
          other: TouchButton(
            key: const ValueKey('comment-send'),
            label: 'Enviar agora',
            loading: state.sending,
            onPressed: ready
                ? () => unawaited(_sendNow(People.nameOf(context, agent)))
                : null,
          ),
        ),
      ],
    );
  }

  Widget _to(BuildContext context, String? agent) {
    final c = context.eg;
    final style = TouchType.hint.copyWith(color: c.textSecondary);
    if (agent == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: touchTarget),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Nenhum agente na bancada', style: style),
        ),
      );
    }
    final many = widget.state.agents.length > 1;
    return Align(
      alignment: Alignment.centerLeft,
      child: Pressable(
        key: const ValueKey('comment-agent'),
        semanticLabel: 'Para ${People.nameOf(context, agent)}',
        onPressed: many ? () => unawaited(_pickAgent()) : null,
        builder: (context, s) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: touchTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              RoundFace(
                People.persona(context, agent),
                size: 24,
                surface: c.carbon,
              ),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'para '),
                      People.name(context, agent),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              if (many)
                EgIcon.scaled(
                  EgIcons.chevronDown,
                  dimension: 14,
                  color: s.pressed ? c.textPrimary : c.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// O × no canto, encostado na margem.
class _Close extends StatelessWidget {
  const _Close({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: const Offset(12, 0),
    child: TouchIcon(EgIcons.x, label: label, size: 18, onPressed: onPressed),
  );
}

/// O que mais se faz toma a sobra da linha; o resto, só o que o texto pede.
class _Actions extends StatelessWidget {
  const _Actions({required this.main, required this.other, this.icon});

  final Widget main;
  final Widget other;
  final Widget? icon;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Row(
      spacing: 8,
      children: [
        Expanded(child: main),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
          child: other,
        ),
        ?icon,
      ],
    ),
  );
}
