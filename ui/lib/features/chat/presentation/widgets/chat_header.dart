import 'dart:math' as math;

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/view_switch.dart';
import '../../../../commons/widgets/path_text.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_participant.dart';
import 'agent_sheet.dart';
import 'chat_face.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// O topo da conversa: a bancada, os rostos de quem está nela com o estado de
/// cada um e, à direita, a fila e o canvas. Clicar num rosto é
/// falar com ele; clicar de novo abre a ficha.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    required this.participants,
    required this.queueCount,
    required this.queueOpen,
    required this.onToggleQueue,
    required this.onPick,
    this.title = '',
    this.path,
    this.project,
    this.selected,
    this.toAll = false,
    this.onPickAll,
    this.sheet = const AgentSheetActions(),
    this.onShowCanvas,
    this.skills,
    super.key,
  });

  static const height = 64.0;

  /// O nome da bancada e o do projeto; sem projeto, a pasta dela.
  final String title;
  final String? path;
  final String? project;

  final List<ChatParticipantInfo> participants;

  /// O agente que recebe; com [toAll], todos.
  final String? selected;
  final bool toAll;
  final ValueChanged<String> onPick;
  final VoidCallback? onPickAll;

  /// O que a ficha do agente oferece.
  final AgentSheetActions sheet;

  final int queueCount;
  final bool queueOpen;
  final VoidCallback onToggleQueue;
  final VoidCallback? onShowCanvas;

  /// O botão Skills do agente, no privado.
  final Widget? skills;

  static const _face = 52.0;
  static const _gap = EgeonSpace.s1;

  /// O estado em palavras: a linha que o core manda ou, sem ela, o que o
  /// participante faz.
  static String stateOf(ChatParticipantInfo p) {
    if (p.activity == 'waiting' && !p.needsAttention) return 'Terminou';
    if (p.status.isNotEmpty && p.status != p.role) {
      // As reticências do texto padrão do core ("trabalhando…") só cabem com
      // o giro ao lado; aqui o estado é uma palavra.
      final said = p.status == 'trabalhando…' ? 'trabalhando' : p.status;
      return said[0].toUpperCase() + said.substring(1);
    }
    if (p.needsAttention) return 'Precisa de você';
    if (p.isWorking) return 'Trabalhando';
    if (p.activity == 'background' || p.activity == 'awaiting') {
      return 'Em segundo plano';
    }
    if (p.activity == 'failed') return 'Falhou';
    return p.isDead ? 'Terminal fechado' : 'Pronto';
  }

  /// A cor do estado: só o que pede você, falhou ou terminou sai do cinza.
  static Color toneOf(EgeonColors c, ChatParticipantInfo p) =>
      p.needsAttention || p.activity == 'asking'
      ? c.attention
      : p.activity == 'failed'
      ? c.danger
      : p.activity == 'waiting'
      ? c.success
      : c.textSecondary;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agents = [
      for (final p in participants)
        if (p.isAgent) p,
    ];
    return Container(
      key: const ValueKey('chat-header'),
      height: height,
      padding: const EdgeInsets.only(left: EgeonSpace.s5, right: EgeonSpace.s3),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 720;
          return Row(
            children: [
              if (title.isNotEmpty && box.maxWidth >= 480) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: narrow ? 92 : 240),
                  child: _bench(c),
                ),
                Container(
                  width: EgeonBorder.hairline,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: c.line,
                ),
              ],
              Expanded(
                child: LayoutBuilder(
                  builder: (context, room) =>
                      _people(context, agents, room.maxWidth),
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              ?skills,
              if (promptQueues)
                Tooltip(
                  message: 'Fila de prompts',
                  child: Button(
                    key: const ValueKey('chat-queue-toggle'),
                    label: '$queueCount',
                    icon: EgIcons.queue,
                    kind: ButtonKind.ghost,
                    selected: queueOpen,
                    onPressed: onToggleQueue,
                  ),
                ),
              if (onShowCanvas != null)
                eg.IconButton(
                  key: const ValueKey('chat-show-canvas'),
                  icon: viewCanvasIcon,
                  tooltip: 'Ver a bancada no canvas',
                  onPressed: onShowCanvas,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _bench(EgeonColors c) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        key: const ValueKey('chat-header-title'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: EgeonType.label.copyWith(
          fontSize: 15,
          height: 20 / 15,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
          decoration: TextDecoration.none,
        ),
      ),
      if (project case final project?)
        Text(
          project,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            fontWeight: FontWeight.w400,
            color: c.textSecondary,
            decoration: TextDecoration.none,
          ),
        )
      else if (path case final path?)
        PathText(
          path,
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            fontWeight: FontWeight.w400,
            color: c.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
    ],
  );

  /// Os rostos que cabem; o resto, no "+N". Quem recebe está sempre à vista.
  Widget _people(
    BuildContext context,
    List<ChatParticipantInfo> agents,
    double width,
  ) {
    final all = agents.length > 1 && onPickAll != null;
    const allWidth = 72.0;
    final room = width - (all ? allWidth : 0);
    var fit = ((room + _gap) / (_face + _gap)).floor();
    if (fit < agents.length) {
      fit = ((room - _face + _gap) / (_face + _gap)).floor();
    }
    fit = math.max(fit, 1);
    final shown = agents.take(fit).toList();
    final at = agents.indexWhere((p) => p.id == selected);
    if (at >= shown.length && shown.isNotEmpty) shown.last = agents[at];
    final rest = [
      for (final p in agents)
        if (!shown.contains(p)) p,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        spacing: _gap,
        children: [
          if (all)
            _AllButton(
              selected: toAll,
              width: allWidth - _gap,
              onTap: onPickAll!,
            ),
          for (final p in shown)
            _FaceButton(
              key: ValueKey('chat-face-${p.id}'),
              person: p,
              selected: !toAll && p.id == selected,
              crown: p.maestro && agents.length > 1,
              onPick: () => onPick(p.id),
              sheet: sheet,
            ),
          if (rest.isNotEmpty) _RestButton(rest: rest, onPick: onPick),
        ],
      ),
    );
  }
}

class _AllButton extends StatelessWidget {
  const _AllButton({
    required this.selected,
    required this.width,
    required this.onTap,
  });

  final bool selected;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: 'Falar com todos',
      child: Pressable(
        key: const ValueKey('chat-face-all'),
        onPressed: onTap,
        semanticLabel: 'Falar com todos',
        builder: (context, s) => Container(
          width: width,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : s.hovered
                ? c.steel
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
          ),
          child: Text(
            'Todos',
            style: EgeonType.small.copyWith(
              fontWeight: FontWeight.w500,
              color: selected || s.hovered ? c.textPrimary : c.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

class _FaceButton extends StatelessWidget {
  const _FaceButton({
    required this.person,
    required this.selected,
    required this.crown,
    required this.onPick,
    required this.sheet,
    super.key,
  });

  final ChatParticipantInfo person;
  final bool selected;
  final bool crown;
  final VoidCallback onPick;
  final AgentSheetActions sheet;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = ChatHeader.stateOf(person);
    return Tooltip(
      message: person.title,
      tone: ChatPalette.ofId(context, person.id),
      detail: state,
      detailTone: ChatHeader.toneOf(c, person),
      instant: true,
      child: Pressable(
        onPressed: selected
            ? () => showAgentSheet(
                context,
                anchor: globalRectOf(context),
                person: person,
                actions: sheet,
              )
            : onPick,
        semanticLabel: selected
            ? 'Abrir a ficha de ${person.title}'
            : 'Falar com ${person.title} · $state',
        builder: (context, s) => Container(
          width: ChatHeader._face,
          height: ChatHeader._face,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : s.hovered
                ? c.steel
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
          ),
          child: Opacity(
            opacity: person.isDead ? EgeonOpacity.disabled : 1,
            child: ChatFace(person.id, activity: person.activity, crown: crown),
          ),
        ),
      ),
    );
  }
}

/// "+N": os agentes que não couberam, com a função e o estado de cada um.
class _RestButton extends StatelessWidget {
  const _RestButton({required this.rest, required this.onPick});

  final List<ChatParticipantInfo> rest;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('chat-face-rest'),
      semanticLabel: 'Mostrar os outros agentes',
      onPressed: () => showPopover(
        context,
        anchor: globalRectOf(context),
        width: 320,
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
        surface: MenuLook.card.surface(context.eg),
        // A camada nasce fora da conversa: o rosto precisa de quem está nela.
        builder: (context, close) => ChatPeople(
          participants: rest,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: Text(
                    'Agentes',
                    style: EgeonType.caption.copyWith(
                      letterSpacing: 0,
                      fontWeight: FontWeight.w400,
                      color: context.eg.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                for (final p in rest)
                  _RestRow(
                    person: p,
                    onTap: () {
                      close();
                      onPick(p.id);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      builder: (context, s) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: s.hovered ? c.steelActive : c.steel,
        ),
        child: Text(
          '+${rest.length}',
          style: EgeonType.small.copyWith(
            fontWeight: FontWeight.w500,
            color: c.textPrimary,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

class _RestRow extends StatelessWidget {
  const _RestRow({required this.person, required this.onTap});

  final ChatParticipantInfo person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final small = EgeonType.caption.copyWith(
      letterSpacing: 0,
      fontWeight: FontWeight.w400,
      color: c.textSecondary,
      decoration: TextDecoration.none,
    );
    final about = person.description ?? '';
    return Pressable(
      key: ValueKey('chat-rest-${person.id}'),
      onPressed: onTap,
      semanticLabel: 'Falar com ${person.title}',
      builder: (context, s) => Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
        decoration: BoxDecoration(
          color: s.hovered ? c.steel : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Row(
          spacing: EgeonSpace.s3,
          children: [
            ChatFace(
              person.id,
              size: 36,
              activity: person.activity,
              surface: c.carbon,
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ChatPalette.ofId(context, person.id),
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (about.isNotEmpty)
                    Text(
                      about,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                ChatHeader.stateOf(person),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: small.copyWith(color: ChatHeader.toneOf(c, person)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
