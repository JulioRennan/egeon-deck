import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/kbd.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../core/domain/entities/activity_summary.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/goto_bench.dart';
import '../../domain/entities/goto_catalog.dart';
import '../../domain/entities/goto_conversation.dart';
import '../../domain/entities/goto_section.dart';

/// O projeto ao lado do nome da bancada, um ponto abaixo do `monoMeta`.
const _projectSize = 11.0;

/// A inicial de um agente e as duas letras de uma bancada no quadrado.
const _initialSize = 11.0;
const _initialsSize = 10.0;

/// O fundo na cor de identidade atrás das iniciais.
const _tileTint = 0.14;

/// Uma linha da paleta: 40 de altura, a escolhida no `accentSoft`.
class GotoRow extends StatelessWidget {
  const GotoRow({
    required this.entry,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final GotoEntry entry;
  final bool selected;
  final VoidCallback onPressed;

  static const height = 40.0;
  static const _gap = SizedBox(width: EgeonSpace.s2);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (label, children) = switch (entry) {
      GotoBenchEntry(:final bench) => _bench(c, bench),
      GotoRoomEntry(:final bench, :final conversation, waiting: true) =>
        _waiting(c, bench, conversation),
      GotoRoomEntry(:final bench, :final conversation) => _conversation(
        c,
        bench,
        conversation,
      ),
    };
    return Semantics(
      selected: selected,
      child: Pressable(
        onPressed: onPressed,
        // O foco é da busca: clicar ou tabular não o leva à linha.
        canRequestFocus: false,
        semanticLabel: label,
        builder: (context, s) => DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : s.hovered
                ? EgeonColors.overlay4
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
              child: Row(children: children),
            ),
          ),
        ),
      ),
    );
  }

  static TextStyle _text(TextStyle base, Color color, [FontWeight? weight]) =>
      base.copyWith(
        color: color,
        fontWeight: weight,
        decoration: TextDecoration.none,
      );

  static Widget _line(String text, TextStyle style) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);

  /// Um nome com teto: ocupa o que mede, e o resto da linha fica para quem vem
  /// depois.
  static Widget _name(String text, TextStyle style, double most) =>
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: most),
        child: _line(text, style),
      );

  static Color _benchColor(EgeonColors c, GotoBench bench) =>
      BenchIdentity.of(bench.color).color(c);

  static Color _agentColor(EgeonColors c, String agent) =>
      agentIdentity(agent).color(c);

  (String, List<Widget>) _bench(EgeonColors c, GotoBench bench) {
    final color = _benchColor(c, bench);
    final (status, tone) = _status(c, bench);
    final key = bench.key;
    return (
      'Bancada ${bench.name}, $status',
      [
        _Tile(benchInitials(bench.name), color, small: true),
        _gap,
        Expanded(
          // O nome ocupa o que mede, até a linha toda, e o projeto fica com o
          // resto. Dois `Flexible` dividiriam a sobra ao meio, e o estado à
          // direita sairia do lugar.
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                _name(
                  bench.name,
                  _text(EgeonType.label, color, FontWeight.w600),
                  math.max(0, box.maxWidth - _gap.width!),
                ),
                _gap,
                Expanded(
                  child: _line(
                    bench.project ?? '',
                    _text(
                      EgeonType.monoMeta,
                      c.textMuted,
                      FontWeight.w400,
                    ).copyWith(fontSize: _projectSize),
                  ),
                ),
              ],
            ),
          ),
        ),
        _gap,
        Text(status, style: _text(EgeonType.caption, tone, FontWeight.w400)),
        if (key != null && key <= 9) ...[_gap, Kbd(appShortcutLabel('$key')!)],
      ],
    );
  }

  /// O estado da bancada em palavras, na ordem de quem pede mais de você.
  static (String, Color) _status(EgeonColors c, GotoBench bench) {
    final activity = bench.activity;
    if (!bench.live) return ('sem terminais', c.textMuted);
    if (activity.wantsAttention) return ('esperando você', c.attention);
    if (activity.isPreparing) return ('preparando…', c.textMuted);
    if (activity.isWorking) return ('em trabalho', c.running);
    if (activity.states.contains(BenchState.done)) {
      return ('terminou', c.success);
    }
    if (activity.background > 0) return ('em segundo plano', c.textSecondary);
    return ('parada', c.textMuted);
  }

  (String, List<Widget>) _waiting(
    EgeonColors c,
    GotoBench bench,
    GotoConversation conversation,
  ) {
    final agent = conversation.agent!;
    final what =
        conversation.ask ??
        (conversation.status.isEmpty ? 'precisa de você' : conversation.status);
    return (
      '$agent em ${bench.name} espera você: $what',
      [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s1),
          child: StatusDot(
            conversation.failed ? Status.danger : Status.attention,
            animated: true,
          ),
        ),
        _gap,
        _name(
          agent,
          _text(EgeonType.label, _agentColor(c, agent), FontWeight.w600),
          140,
        ),
        _gap,
        Text('em', style: _text(EgeonType.small, c.textMuted)),
        _gap,
        _name(
          bench.name,
          _text(EgeonType.small, _benchColor(c, bench), FontWeight.w500),
          160,
        ),
        _gap,
        Expanded(child: _line(what, _text(EgeonType.small, c.textSecondary))),
      ],
    );
  }

  (String, List<Widget>) _conversation(
    EgeonColors c,
    GotoBench bench,
    GotoConversation conversation,
  ) {
    final agent = conversation.agent;
    final name = agent ?? GotoCatalog.generalName;
    final color = agent == null ? c.textPrimary : _agentColor(c, agent);
    final (preview, tone) = _preview(c, conversation);
    return (
      'Conversa $name em ${bench.name}',
      [
        _Tile(
          agent == null ? '#' : agent.characters.first.toUpperCase(),
          agent == null ? c.textSecondary : color,
        ),
        _gap,
        _name(name, _text(EgeonType.label, color, FontWeight.w600), 200),
        _gap,
        Expanded(child: _line(preview, _text(EgeonType.small, tone))),
      ],
    );
  }

  static (String, Color) _preview(
    EgeonColors c,
    GotoConversation conversation,
  ) {
    final ask = conversation.ask;
    if (ask != null) {
      final lead = conversation.isQuestion ? 'Pergunta' : 'Pede permissão';
      return ('$lead: $ask', c.attention);
    }
    final status = conversation.status;
    if (conversation.needsYou) {
      return (status.isEmpty ? 'precisa de você' : status, c.attention);
    }
    if (const {
      'starting',
      'working',
      'retrying',
    }.contains(conversation.activity)) {
      return (status.isEmpty ? 'Trabalhando…' : status, c.textMuted);
    }
    final last = conversation.last;
    if (last == null) return (status, c.textMuted);
    final author = last.author;
    final lead = author == null
        ? 'você: '
        : author == conversation.agent
        ? ''
        : '$author: ';
    return ('$lead${last.text}', c.textMuted);
  }
}

/// O quadrado de 24 com as iniciais na cor, sobre a cor a 14%.
class _Tile extends StatelessWidget {
  const _Tile(this.text, this.color, {this.small = false});

  final String text;
  final Color color;

  /// Duas letras (a bancada) pedem um corpo menor.
  final bool small;

  static const size = 24.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: _tileTint),
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Center(
          child: Text(
            text,
            style: EgeonType.caption.copyWith(
              fontSize: small ? _initialsSize : _initialSize,
              height: 1,
              fontWeight: FontWeight.w600,
              color: color,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );
}
