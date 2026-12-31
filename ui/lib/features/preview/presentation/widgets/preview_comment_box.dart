import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_area.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/preview_review_cubit.dart';
import '../../../../commons/utils/agent_identity.dart';

/// "Comentário em `seção` · para `agente`", o campo e Cancelar / Enviar
/// agora (⌘↵) / Adicionar à revisão (↵), em vidro.
class PreviewCommentBox extends StatefulWidget {
  const PreviewCommentBox({
    required this.draft,
    required this.state,
    super.key,
  });

  final ReviewDraft draft;
  final PreviewReviewState state;

  @override
  State<PreviewCommentBox> createState() => _PreviewCommentBoxState();
}

class _PreviewCommentBoxState extends State<PreviewCommentBox> {
  late final _text = TextEditingController(text: widget.draft.text);
  late final _focus = FocusNode(
    debugLabel: 'comment',
    onKeyEvent: (node, event) => _key(event),
  );

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  PreviewReviewCubit get _review => context.read<PreviewReviewCubit>();

  KeyEventResult _key(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _review.cancel();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab &&
        !HardwareKeyboard.instance.isShiftPressed &&
        widget.state.agents.length > 1) {
      _review.nextAgent();
      return KeyEventResult.handled;
    }
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final keyboard = HardwareKeyboard.instance;
    if (!enter || keyboard.isShiftPressed) return KeyEventResult.ignored;
    if (keyboard.isMetaPressed || keyboard.isControlPressed) {
      unawaited(_review.sendNow(_text.text));
    } else {
      _review.add(_text.text);
    }
    return KeyEventResult.handled;
  }

  void _pickAgent(BuildContext anchorContext) {
    final box = anchorContext.findRenderObject()! as RenderBox;
    final c = context.eg;
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: 200,
      items: [
        for (final agent in widget.state.agents)
          MenuItem(
            agent,
            checked: agent == widget.state.agent,
            leading: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: agentIdentity(agent).color(c),
                shape: BoxShape.circle,
              ),
            ),
            onSelected: () => _review.retarget(agent),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = widget.state.agent;
    final sending = widget.state is ReviewSending;
    final empty = _text.text.trim().isEmpty;
    final editing = widget.draft.editing;
    final number = editing == null ? null : widget.state.numberOf(editing);
    final meta = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    return GlassSurface(
      radius: EgeonRadius.lg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: EgeonSpace.s2,
            children: [
              EgIcon(
                EgIcons.message,
                size: EgIconSize.sm,
                color: c.textSecondary,
              ),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: number == null
                            ? 'Comentário em '
                            : 'Comentário $number em ',
                      ),
                      TextSpan(
                        text: widget.draft.section,
                        style: TextStyle(color: c.textPrimary),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
              ),
              const Spacer(),
              // Sem ninguém para receber, a caixa diz, e os botões ficam
              // desabilitados à vista (nunca um clique que não faz nada).
              if (agent == null)
                Text(
                  'nenhum agente na bancada',
                  key: const ValueKey('comment-no-agent'),
                  style: meta.copyWith(color: c.textMuted),
                ),
              if (agent != null)
                Builder(
                  builder: (anchor) {
                    final many = widget.state.agents.length > 1;
                    final target = Pressable(
                      key: const ValueKey('comment-agent'),
                      onPressed: many ? () => _pickAgent(anchor) : null,
                      builder: (context, s) => Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: EgeonSpace.s1,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(text: 'para '),
                                TextSpan(
                                  text: agent,
                                  style: TextStyle(
                                    color: agentIdentity(agent).color(c),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            style: meta,
                          ),
                          if (many)
                            EgIcon(
                              EgIcons.chevronDown,
                              size: EgIconSize.xs,
                              color: s.hovered ? c.textPrimary : c.textMuted,
                            ),
                        ],
                      ),
                    );
                    return many
                        ? Tooltip(
                            message: 'Trocar de agente',
                            shortcut: 'Tab',
                            child: target,
                          )
                        : target;
                  },
                ),
              // O comentário já juntado sai sozinho; o Descartar da barra
              // leva a revisão inteira.
              if (editing != null)
                IconButton(
                  key: const ValueKey('comment-delete'),
                  icon: EgIcons.trash,
                  tooltip: 'Apagar comentário',
                  compact: true,
                  onPressed: sending ? null : _review.delete,
                ),
            ],
          ),
          TextArea(
            key: const ValueKey('comment-field'),
            controller: _text,
            focusNode: _focus,
            autofocus: true,
            rows: EgeonPreviewSize.commentRows,
            maxRows: EgeonPreviewSize.commentMaxRows,
            placeholder: 'O que mudar aqui…',
          ),
          Row(
            spacing: EgeonSpace.s2,
            children: [
              Button(
                key: const ValueKey('comment-cancel'),
                label: 'Cancelar',
                kind: ButtonKind.ghost,
                size: ButtonSize.sm,
                onPressed: _review.cancel,
              ),
              const Spacer(),
              Button(
                key: const ValueKey('comment-send-now'),
                label: 'Enviar agora',
                size: ButtonSize.sm,
                kbd: usesCommandKey ? '⌘↵' : 'Ctrl+↵',
                loading: sending,
                onPressed: empty || agent == null
                    ? null
                    : () => unawaited(_review.sendNow(_text.text)),
              ),
              Button(
                key: const ValueKey('comment-add'),
                label: 'Adicionar à revisão',
                kind: ButtonKind.primary,
                size: ButtonSize.sm,
                kbd: '↵',
                onPressed: empty || agent == null || sending
                    ? null
                    : () => _review.add(_text.text),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
