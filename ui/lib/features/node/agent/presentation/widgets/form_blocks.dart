import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/path_names.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/field.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/toggle.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import '../../domain/errors/agent_error.dart';

/// As peças que o formulário do agente e o do terminal comum repartem.

/// A frase de apoio, embaixo de um campo.
TextStyle formHint(BuildContext context) => EgeonType.caption.copyWith(
  letterSpacing: 0,
  color: context.eg.textMuted,
  decoration: TextDecoration.none,
);

/// Um endereço ou caminho no meio da frase de apoio.
TextSpan formMono(BuildContext context, String text) => TextSpan(
  text: text,
  style: EgeonType.monoMeta.copyWith(
    fontWeight: FontWeight.w400,
    color: context.eg.textSecondary,
  ),
);

class NodeFormErrorText extends StatelessWidget {
  const NodeFormErrorText(this.error, {super.key});

  final AgentError error;

  @override
  Widget build(BuildContext context) => Text(
    switch (error) {
      AgentRefused(:final message) => message,
      AgentOffline() => 'Sem conexão com o core. Tente de novo.',
    },
    key: const ValueKey('node-form-error'),
    style: formHint(context).copyWith(color: context.eg.attention),
  );
}

/// Um passo do formulário; [number] nulo não numera. Os campos de dentro
/// afundam em `obsidian`, como no desenho.
class FormBlock extends StatelessWidget {
  const FormBlock({
    required this.title,
    required this.hint,
    required this.children,
    this.number,
    super.key,
  });

  final int? number;
  final String title;
  final String hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.all(EgeonSpace.s4),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        border: Border.all(color: c.line),
      ),
      child: FieldSurface(
        color: c.obsidian,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (number != null) ...[
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.steel,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$number',
                      style: EgeonType.caption.copyWith(
                        fontSize: 12,
                        height: 1,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Text(
                  title,
                  style: EgeonType.body.copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(child: Text(hint, style: formHint(context))),
              ],
            ),
            for (final child in children) ...[
              const SizedBox(height: 14),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// Em que pasta da bancada o terminal abre.
class FolderBlock extends StatelessWidget {
  const FolderBlock({
    required this.number,
    required this.title,
    required this.folders,
    required this.selected,
    required this.root,
    required this.onSelected,
    required this.onAdd,
    super.key,
  });

  final int number;
  final String title;
  final List<FolderOption> folders;

  /// Vazio é a raiz.
  final String selected;

  /// A pasta da bancada.
  final String root;
  final ValueChanged<String> onSelected;
  final VoidCallback onAdd;

  /// A pasta de fora da bancada já vem inteira do core.
  String get _where => selected.isEmpty
      ? root
      : looksLikePath(selected)
      ? selected
      : '$root/$selected';

  @override
  Widget build(BuildContext context) => FormBlock(
    number: number,
    title: title,
    hint: 'pasta relativa à raiz da bancada',
    children: [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final folder in folders)
            _FolderChip(
              key: ValueKey('folder-${folder.value}'),
              folder: folder,
              on: folder.value == selected,
              onPressed: () => onSelected(folder.value),
            ),
          _FolderChip.add(key: const ValueKey('folder-add'), onPressed: onAdd),
        ],
      ),
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Abre em '),
            formMono(context, _where),
          ],
        ),
        style: formHint(context),
      ),
    ],
  );
}

/// Uma pasta da bancada, ou o "+ Outra pasta" que abre o seletor.
class _FolderChip extends StatelessWidget {
  const _FolderChip({
    required FolderOption this.folder,
    required this.on,
    required this.onPressed,
    super.key,
  });

  const _FolderChip.add({required this.onPressed, super.key})
    : folder = null,
      on = false;

  final FolderOption? folder;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final add = folder == null;
    final color = add
        ? c.accent
        : on
        ? c.textPrimary
        : c.textSecondary;
    final style = EgeonType.monoMeta.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    return Semantics(
      selected: add ? null : on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: folder?.shown ?? 'Outra pasta',
        builder: (context, state) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? c.accent.withValues(alpha: 0.12) : c.obsidian,
            borderRadius: BorderRadius.circular(EgeonRadius.full),
            border: Border.all(
              color: on
                  ? c.accent.withValues(alpha: 0.5)
                  : state.focused
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.lineStrong,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EgIcon(
                add ? EgIcons.plus : EgIcons.folder,
                size: EgIconSize.sm,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  folder?.shown ?? 'Outra pasta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Como a arte do [SwitchCard] se mexe enquanto ele está ligado.
enum SwitchArtMotion {
  /// Balança de um lado a outro, como quem rege.
  sway,

  /// Sobe e desce devagar, como quem guarda.
  bob,
}

/// Um cartão que liga e desliga inteiro: a arte, o que é, o estado numa
/// etiqueta e o que muda. Ligado, a arte ganha cor e movimento e o cartão
/// acende em [color].
class SwitchCard extends StatefulWidget {
  const SwitchCard({
    required this.art,
    required this.motion,
    required this.title,
    required this.tag,
    required this.hint,
    required this.color,
    required this.on,
    required this.onChanged,
    this.glow = Alignment.center,
    super.key,
  });

  /// O PNG em `assets/form/`.
  final String art;
  final SwitchArtMotion motion;
  final String title;
  final String tag;
  final String hint;
  final Color color;
  final bool on;
  final ValueChanged<bool> onChanged;

  /// De onde a luz da arte sai, quando ligado.
  final Alignment glow;

  @override
  State<SwitchCard> createState() => _SwitchCardState();
}

class _SwitchCardState extends State<SwitchCard>
    with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.motion == SwitchArtMotion.sway ? 2400 : 2600,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SwitchCard old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final moving = widget.on && !MediaQuery.disableAnimationsOf(context);
    if (moving && !_beat.isAnimating) {
      unawaited(_beat.repeat());
    } else if (!moving && _beat.isAnimating) {
      _beat
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  Widget _art(BuildContext context) {
    final image = Image.asset(
      widget.art,
      width: 44,
      height: 44,
      filterQuality: FilterQuality.medium,
    );
    if (!widget.on) {
      // Desligada, a arte fica apagada: meio cinza e meio transparente.
      return Opacity(
        opacity: 0.75,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(_desaturate),
          child: image,
        ),
      );
    }
    return AnimatedBuilder(
      animation: _beat,
      builder: (context, child) {
        final wave = math.sin(_beat.value * 2 * math.pi);
        return switch (widget.motion) {
          SwitchArtMotion.sway => Transform.rotate(
            angle: wave * 4 * math.pi / 180,
            origin: const Offset(0, 18),
            child: child,
          ),
          SwitchArtMotion.bob => Transform.translate(
            offset: Offset(0, -1 - wave),
            child: child,
          ),
        };
      },
      child: image,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final on = widget.on;
    final color = widget.color;
    return Semantics(
      toggled: on,
      child: Pressable(
        onPressed: () => widget.onChanged(!on),
        semanticLabel: widget.title,
        builder: (context, state) => AnimatedContainer(
          duration: EgeonMotion.fast,
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s3,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: on ? null : c.obsidian,
            gradient: on
                ? LinearGradient(
                    begin: const Alignment(-1, -0.2),
                    end: const Alignment(1, 0.2),
                    stops: const [0, 0.7],
                    // Opaco sobre o bloco: no Flutter a sombra pinta também
                    // por baixo do cartão, e um fundo translúcido a deixaria
                    // vazar e clarear o texto (no CSS ela fica só por fora).
                    colors: [
                      Color.alphaBlend(color.withValues(alpha: 0.12), c.carbon),
                      Color.alphaBlend(
                        c.accent.withValues(alpha: 0.04),
                        c.carbon,
                      ),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: on
                  ? color.withValues(alpha: 0.5)
                  : state.hovered
                  ? c.lineHover
                  : c.line,
            ),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 24,
                      spreadRadius: -8,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? null : c.graphite,
                  gradient: on
                      ? RadialGradient(
                          center: widget.glow,
                          radius: 0.7,
                          colors: [
                            Color.alphaBlend(
                              color.withValues(alpha: 0.33),
                              c.graphite,
                            ),
                            c.graphite,
                          ],
                        )
                      : null,
                  borderRadius: BorderRadius.circular(EgeonRadius.lg),
                ),
                child: ExcludeSemantics(child: _art(context)),
              ),
              const SizedBox(width: EgeonSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.small.copyWith(
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        const SizedBox(width: EgeonSpace.s2),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: on ? color.withValues(alpha: 0.16) : c.steel,
                            borderRadius: BorderRadius.circular(
                              EgeonRadius.full,
                            ),
                          ),
                          child: Text(
                            widget.tag,
                            style: formHint(context).copyWith(
                              fontSize: 11,
                              height: 16 / 11,
                              fontWeight: FontWeight.w500,
                              color: on
                                  ? Color.lerp(color, c.textPrimary, 0.55)
                                  : c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(widget.hint, style: formHint(context)),
                  ],
                ),
              ),
              const SizedBox(width: EgeonSpace.s3),
              // O cartão inteiro é o interruptor: este só mostra.
              ExcludeSemantics(
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: Toggle(on: on, onChanged: widget.onChanged),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tira 60% da cor: a arte de um cartão desligado.
const _desaturate = <double>[
  0.6228, 0.4292, 0.0480, 0, 0, //
  0.1276, 0.9244, 0.0480, 0, 0, //
  0.1276, 0.4292, 0.4432, 0, 0, //
  0, 0, 0, 1, 0,
];
