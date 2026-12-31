import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/cli_logo.dart';
import 'package:egeon_client/commons/utils/effort_names.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/layer.dart';
import '../../../../../commons/widgets/eg/menu.dart';
import '../../../../../commons/widgets/eg/popover.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../../commons/widgets/eg/tooltip.dart';
import '../../../../../commons/widgets/first_line.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/agent_status.dart';
import '../../domain/entities/context_reading.dart';

/// A linha de controles do card de agente (24): as pastilhas do modelo (com o
/// logo do CLI), do **esforço** e do **ultracode** à esquerda e a barra do
/// contexto (+ limpar) à direita. Tudo o que ela mostra vem do [status] que o
/// core manda — o nome do modelo, os níveis, se o ultracode existe, o contexto.
class AgentStrip extends StatelessWidget {
  const AgentStrip({
    required this.status,
    required this.agentName,
    required this.onModel,
    required this.onMode,
    required this.onEffortMove,
    required this.onEffortAuto,
    required this.onEffortSettle,
    required this.onUltracode,
    required this.onVoiceMode,
    required this.onClear,
    required this.onRestart,
    this.cli,
    this.skills,
    this.compact = false,
    super.key,
  });

  /// No composer do chat: "modelo · esforço" (e o modo, se houver) discretos,
  /// só os valores, e a barra do contexto logo depois.
  final bool compact;

  /// A chave do CLI, para o logo; nula ou sem logo no app, só o modelo.
  final String? cli;

  /// A pastilha das skills, depois do ultracode; no card estreito ela fica.
  final Widget? skills;

  final AgentStatus status;
  final String agentName;
  final ValueChanged<String?> onModel;
  final ValueChanged<String?> onMode;
  final ValueChanged<int> onEffortMove;
  final VoidCallback onEffortAuto;
  final VoidCallback onEffortSettle;
  final ValueChanged<bool> onUltracode;

  final ValueChanged<bool> onVoiceMode;
  final VoidCallback onClear;

  /// O ↻: o terminal cai e sobe de novo na MESMA conversa. Limpar o contexto
  /// é outra coisa e mora no painel do contexto.
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final dial = status.dial;
    final ultra = status.ultracode;
    final groups = <Widget>[
      if (status.offersModel)
        _MenuChip(
          key: const ValueKey('model-picker'),
          caption: 'modelo',
          value: status.modelTitle,
          compact: compact,
          logo: cliHasLogo(cli) ? cli : null,
          tooltip:
              status.modelHint ??
              'Modelo em uso: ${status.modelTitle} — escolher outro reinicia '
                  'o terminal, a conversa continua',
          open: (anchor, onClosed) => _modelMenu(context, anchor, onClosed),
        ),
      if (status.offersEffort) ...[
        if (status.offersModel && compact) const _Divider(),
        _MenuChip(
          key: const ValueKey('effort-picker'),
          caption: 'esforço',
          compact: compact,
          value: dial.label.isEmpty ? '—' : effortName(dial.label),
          valueKey: const ValueKey('effort-label'),
          tooltip: dial.usable
              ? status.effortHint ??
                    'Esforço de raciocínio — escolher outro reinicia o '
                        'terminal, a conversa continua'
              : 'Este modelo não tem esforço',
          open: dial.usable
              ? (anchor, onClosed) => _effortPopover(context, anchor, onClosed)
              : null,
        ),
      ],
      if (status.modes.isNotEmpty) ...[
        if ((status.offersModel || status.offersEffort) && compact)
          const _Divider(),
        _MenuChip(
          key: const ValueKey('mode-picker'),
          compact: compact,
          caption: 'modo',
          value:
              status.modes
                  .where((m) => m.selected)
                  .map((m) => m.label)
                  .firstOrNull ??
              '—',
          valueKey: const ValueKey('mode-label'),
          tooltip: status.modeHint ?? 'Modo de permissão do agente',
          open: (anchor, onClosed) => _modeMenu(context, anchor, onClosed),
        ),
      ],
      if (ultra != null && status.offersEffort && !compact)
        _SwitchChip(
          key: const ValueKey('ultracode'),
          label: 'ultracode',
          on: ultra.on && ultra.available,
          tooltip: ultra.available
              ? 'Ultracode ${ultra.on ? 'ligado' : 'desligado'} — workflow '
                    'dinâmico em toda tarefa, em qualquer esforço (precisa dos '
                    'dynamic workflows ligados no /config). Trocar reinicia o '
                    'terminal; a conversa continua'
              : 'Este modelo não tem ultracode',
          onTap: ultra.available ? () => onUltracode(!ultra.on) : null,
        ),
    ];
    final voiceMode = status.voiceMode;
    // No composer a entrada do modo voz é o botão dele.
    if (voiceMode != null && !compact) {
      groups.add(
        _VoiceChip(
          key: const ValueKey('voice-chip'),
          on: voiceMode,
          agentName: agentName,
          onTap: () => onVoiceMode(!voiceMode),
        ),
      );
    }
    final right = <Widget>[
      // Só o catálogo sabe o tamanho da janela: sem ele o grupo nem aparece.
      if (status.context != null || status.offersModel)
        ContextChip(
          key: const ValueKey('context-chip'),
          reading: status.context,
          agentName: agentName,
          clearable: status.clearable,
          wide: false,
          onClear: onClear,
        ),
      if (!compact)
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Tooltip(
            message: 'Reiniciar o terminal (a conversa continua)',
            child: Pressable(
              key: const ValueKey('agent-restart'),
              onPressed: onRestart,
              semanticLabel: 'Reiniciar o terminal',
              builder: (context, s) => DecoratedBox(
                decoration: BoxDecoration(
                  color: s.hovered ? c.steel : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Center(
                    child: EgIcon(
                      EgIcons.rotateCcw,
                      size: EgIconSize.sm,
                      color: s.hovered ? c.textPrimary : c.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
    if (compact) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [...groups, ...right],
        ),
      );
    }
    // Num card estreito, some primeiro o ultracode e depois o esforço: o que
    // não cabe quebra para uma segunda linha, que o corte esconde.
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: SizedBox(
                  height: 24,
                  child: FirstLine(
                    children: [
                      for (final group in groups)
                        FittedBox(fit: BoxFit.scaleDown, child: group),
                    ],
                  ),
                ),
              ),
              ?skills,
            ],
          ),
        ),
        ...right,
      ],
    );
  }

  /// Os modos de permissão, cada um com o que faz (a `description` do agente).
  Layer _modeMenu(BuildContext context, Rect anchor, VoidCallback onClosed) =>
      showMenu(
        context,
        anchor: anchor,
        width: 300,
        onClosed: onClosed,
        items: [
          const MenuHeader('Modo'),
          for (final mode in status.modes)
            MenuItem(
              mode.label,
              tooltip: mode.description,
              checked: mode.selected,
              onSelected: () => onMode(mode.value),
            ),
        ],
      );

  /// O menu: o mais novo de cada família com o nome de gente, as versões
  /// anteriores, os apelidos ("sempre o mais recente") e o padrão — em blocos,
  /// como o core os agrupa.
  Layer _modelMenu(BuildContext context, Rect anchor, VoidCallback onClosed) {
    final items = <MenuElement>[const MenuHeader('Modelo')];
    ModelGroup? previous;
    for (final entry in status.models) {
      if (previous != null && previous != entry.group) {
        items.add(const MenuSeparator());
      }
      previous = entry.group;
      items.add(
        MenuItem(
          entry.label,
          checked: entry.selected,
          onSelected: () => onModel(entry.value),
        ),
      );
    }
    items
      ..add(const MenuSeparator())
      ..add(const MenuHeader('Trocar retoma a conversa no novo modelo.'));
    return showMenu(
      context,
      anchor: anchor,
      width: 248,
      onClosed: onClosed,
      items: items,
    );
  }

  Layer _effortPopover(
    BuildContext context,
    Rect anchor,
    VoidCallback onClosed,
  ) => showPopover(
    context,
    anchor: anchor,
    padding: const EdgeInsets.all(6),
    onClosed: onClosed,
    builder: (context, close) {
      final c = context.eg;
      final dial = status.dial;
      return ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 248, maxWidth: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Label('Esforço'),
            _AutoRow(
              key: const ValueKey('effort-auto'),
              on: dial.auto,
              onTap: () {
                onEffortAuto();
                close();
              },
            ),
            const SizedBox(height: 4),
            Opacity(
              // Em automático a barra mostra, apagada, o nível que o modelo usa.
              opacity: dial.auto ? 0.5 : 1,
              child: SegmentedControl<int>(
                label: 'Esforço',
                value: dial.markIndex,
                onChanged: (i) {
                  onEffortMove(i);
                  onEffortSettle();
                  close();
                },
                options: [
                  for (var i = 0; i < dial.levels.length; i++)
                    SegmentOption(i, effortName(dial.levels[i])),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Text(
                'Mais esforço pensa mais antes de agir e gasta mais.',
                style: EgeonType.caption.copyWith(
                  color: c.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// "Automático" no menu de esforço: o modelo escolhe o nível.
class _AutoRow extends StatelessWidget {
  const _AutoRow({required this.on, required this.onTap, super.key});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onTap,
      semanticLabel: 'Automático',
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          color: s.hovered ? c.steel : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: SizedBox(
          height: 32,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  child: on
                      ? EgIcon(
                          EgIcons.check,
                          size: EgIconSize.sm,
                          color: c.accent,
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Text(
                  'Automático',
                  style: EgeonType.label.copyWith(
                    color: c.textPrimary,
                    fontSize: 13,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'o modelo escolhe',
                    textAlign: TextAlign.end,
                    style: EgeonType.caption.copyWith(
                      color: c.textMuted,
                      fontSize: 12,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(
        color: context.eg.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.22,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

/// O ponto entre o modelo e o esforço no composer.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Text(
    '·',
    style: EgeonType.caption.copyWith(
      color: context.eg.textSecondary,
      decoration: TextDecoration.none,
    ),
  );
}

/// A pastilha `.ch` do DS: 24, raio 6, 12/16 w500. Aberta fica `accentSoft`.
class _ChipBody extends StatelessWidget {
  const _ChipBody({
    required this.state,
    required this.on,
    required this.children,
    this.enabled = true,
    this.quiet = false,
  });

  /// Discreta: menos respiro e peso normal.
  final bool quiet;

  final PressState state;
  final bool on;
  final bool enabled;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hovered = state.hovered && enabled;
    return Opacity(
      opacity: enabled ? 1 : EgeonOpacity.disabled,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: on
              ? c.accentSoft
              : hovered
              ? c.steel
              : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: SizedBox(
          height: 24,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: quiet ? 4 : 8),
            child: DefaultTextStyle(
              style: EgeonType.caption.copyWith(
                color: on
                    ? c.accent
                    : hovered
                    ? c.textPrimary
                    : c.textSecondary,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: quiet ? FontWeight.w400 : FontWeight.w500,
                decoration: TextDecoration.none,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pastilha que abre um menu ou popover (modelo, esforço). No composer é só o
/// valor; no card, "legenda  valor", e o logo do CLI faz as vezes da legenda
/// do modelo. Fica ligada enquanto o menu está aberto. Sem [open], só
/// mostra.
class _MenuChip extends StatefulWidget {
  const _MenuChip({
    required this.caption,
    required this.value,
    required this.tooltip,
    required this.open,
    required this.compact,
    this.valueKey,
    this.logo,
    super.key,
  });

  final bool compact;
  final String? logo;
  final String caption;
  final String value;
  final Key? valueKey;
  final String tooltip;
  final Layer Function(Rect anchor, VoidCallback onClosed)? open;

  @override
  State<_MenuChip> createState() => _MenuChipState();
}

class _MenuChipState extends State<_MenuChip> {
  final _box = GlobalKey();
  bool _open = false;

  void _show() {
    final box = _box.currentContext!.findRenderObject()! as RenderBox;
    setState(() => _open = true);
    widget.open!(box.localToGlobal(Offset.zero) & box.size, () {
      if (mounted) setState(() => _open = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final logo = widget.logo;
    return Tooltip(
      message: widget.tooltip,
      child: Pressable(
        key: _box,
        onPressed: widget.open == null ? null : _show,
        semanticLabel: '${widget.caption} ${widget.value}',
        builder: (context, s) => _ChipBody(
          state: s,
          on: _open,
          enabled: widget.open != null,
          quiet: widget.compact,
          children: [
            if (!widget.compact) ...[
              if (logo != null)
                CliLogo(logo)
              else
                Text(
                  widget.caption,
                  style: TextStyle(
                    color: c.textMuted,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                  ),
                ),
              const SizedBox(width: 6),
            ],
            Text(widget.value, key: widget.valueKey),
          ],
        ),
      ),
    );
  }
}

/// Pastilha de interruptor (ultracode): o trilho de 22×12 e o nome.
class _SwitchChip extends StatelessWidget {
  const _SwitchChip({
    required this.label,
    required this.on,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool on;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        toggled: on,
        child: Pressable(
          onPressed: onTap,
          semanticLabel: label,
          builder: (context, s) => _ChipBody(
            state: s,
            on: false,
            enabled: onTap != null,
            children: [
              AnimatedContainer(
                duration: EgeonMotion.fast,
                width: 22,
                height: 12,
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: on ? c.accentPressed : c.steelActive,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: on ? c.textPrimary : c.textSecondary,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox(width: 8, height: 8),
                ),
              ),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: context.eg.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pastilha do modo voz: abre a conversa falada com o agente; com ela
/// aberta fica acesa, e o clique encerra.
class _VoiceChip extends StatelessWidget {
  const _VoiceChip({
    required this.on,
    required this.agentName,
    required this.onTap,
    super.key,
  });

  final bool on;
  final String agentName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tip = on ? 'Encerrar o modo voz' : 'Conversar por voz com $agentName';
    return Tooltip(
      message: tip,
      child: Semantics(
        toggled: on,
        child: Pressable(
          onPressed: onTap,
          semanticLabel: tip,
          builder: (context, s) => _ChipBody(
            state: s,
            on: on,
            children: [
              EgIcon(
                EgIcons.wave,
                size: EgIconSize.sm,
                color: on ? context.eg.accent : null,
              ),
              const SizedBox(width: 6),
              const Text('voz'),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pastilha do contexto: "▬▬▬ 18%", mais larga na ficha do chat. Abre o
/// painel com os tokens, o aviso de compactação e "Limpar contexto…".
class ContextChip extends StatefulWidget {
  const ContextChip({
    required this.reading,
    required this.agentName,
    required this.clearable,
    required this.wide,
    required this.onClear,
    super.key,
  });

  /// A barra mais longa, da ficha.
  final bool wide;
  final ContextReading? reading;
  final String agentName;
  final bool clearable;
  final VoidCallback onClear;

  @override
  State<ContextChip> createState() => _ContextChipState();
}

class _ContextChipState extends State<ContextChip> {
  final _box = GlobalKey();
  bool _open = false;

  static Color fill(EgeonColors c, double v) =>
      v >= 0.8 ? c.attention : c.accent;

  void _show() {
    final box = _box.currentContext!.findRenderObject()! as RenderBox;
    setState(() => _open = true);
    showPopover(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: 280,
      padding: const EdgeInsets.all(12),
      onClosed: () {
        if (mounted) setState(() => _open = false);
      },
      builder: (context, close) => _ContextPanel(
        reading: widget.reading,
        clearable: widget.clearable,
        onClear: () {
          close();
          widget.onClear();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final reading = widget.reading;
    final fraction = reading?.fraction;
    return Tooltip(
      message: switch (reading) {
        final r? =>
          '${r.detail}. O CLI pode compactar a conversa antes de encher',
        null => 'Sem resposta do modelo ainda nesta conversa',
      },
      child: Pressable(
        key: _box,
        onPressed: _show,
        semanticLabel: 'Contexto em uso',
        builder: (context, s) => _ChipBody(
          state: s,
          on: _open,
          children: [
            SizedBox(
              width: widget.wide ? 72 : 44,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.steelActive,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: fraction == null
                    ? null
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          key: const ValueKey('context-fill'),
                          heightFactor: 1,
                          widthFactor: fraction < 0.02 ? 0.02 : fraction,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: fill(c, fraction),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              reading?.text ?? '—',
              key: const ValueKey('context-pct'),
              style: EgeonType.monoMeta.copyWith(
                fontSize: 11,
                color: _open ? c.accent : null,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContextPanel extends StatelessWidget {
  const _ContextPanel({
    required this.reading,
    required this.clearable,
    required this.onClear,
  });

  final ContextReading? reading;
  final bool clearable;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final r = reading;
    final fraction = r?.fraction;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                'Contexto',
                style: EgeonType.label.copyWith(
                  color: c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            Text(
              r?.text ?? '—',
              style: EgeonType.monoMeta.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: SizedBox(
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.steelActive,
                borderRadius: BorderRadius.circular(3),
              ),
              child: fraction == null
                  ? null
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        heightFactor: 1,
                        widthFactor: fraction < 0.02 ? 0.02 : fraction,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _ContextChipState.fill(c, fraction),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        Text(
          r == null
              ? 'Sem resposta do modelo ainda'
              : '${ContextReading.short(r.used)} de '
                    '${ContextReading.short(r.window)} tokens',
          key: const ValueKey('context-tokens'),
          style: EgeonType.monoMeta.copyWith(
            color: c.textSecondary,
            fontSize: 12,
            height: 18 / 12,
            decoration: TextDecoration.none,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Compacta sozinho perto de 90%.',
            style: EgeonType.caption.copyWith(
              color: c.textMuted,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        if (clearable)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: Button(
                key: const ValueKey('context-clear'),
                label: 'Limpar contexto…',
                size: ButtonSize.sm,
                kind: ButtonKind.secondary,
                onPressed: onClear,
              ),
            ),
          ),
      ],
    );
  }
}
