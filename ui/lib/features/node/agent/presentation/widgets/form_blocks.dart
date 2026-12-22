import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/path_names.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/toggle.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/node_form_view.dart';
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

/// Um passo do formulário; [number] nulo não numera.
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
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s4,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (number != null) ...[
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.steel,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$number',
                    style: EgeonType.caption.copyWith(
                      fontSize: 11,
                      height: 1,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: EgeonSpace.s2),
              ],
              Text(
                title,
                style: EgeonType.label.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Flexible(child: Text(hint, style: formHint(context))),
            ],
          ),
          for (final child in children) ...[
            const SizedBox(height: EgeonSpace.s3),
            child,
          ],
        ],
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
    final style = add
        ? EgeonType.caption.copyWith(letterSpacing: 0)
        : EgeonType.monoMeta.copyWith(fontWeight: FontWeight.w400);
    return Semantics(
      selected: add ? null : on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: folder?.shown ?? 'Outra pasta',
        builder: (context, state) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? c.accentSoft : c.obsidian,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(
              color: on || state.focused
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EgIcon(
                add ? EgIcons.plus : EgIcons.folder,
                size: 13,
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

/// Um cartão que liga e desliga inteiro: o ícone, o que é, o estado numa
/// etiqueta e o que muda. Ligado, acende em [color].
class SwitchCard extends StatelessWidget {
  const SwitchCard({
    required this.icon,
    required this.title,
    required this.tag,
    required this.hint,
    required this.color,
    required this.on,
    required this.onChanged,
    super.key,
  });

  final EgIconData icon;
  final String title;
  final String tag;
  final String hint;
  final Color color;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      toggled: on,
      child: Pressable(
        onPressed: () => onChanged(!on),
        semanticLabel: title,
        builder: (context, state) => Container(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s3,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: on ? null : c.obsidian,
            gradient: on
                ? LinearGradient(
                    colors: [
                      color.withValues(alpha: 0.12),
                      c.accent.withValues(alpha: 0.04),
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
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? color.withValues(alpha: 0.2) : c.graphite,
                  borderRadius: BorderRadius.circular(EgeonRadius.lg),
                ),
                child: EgIcon(icon, size: 24, color: on ? color : c.textMuted),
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
                            title,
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
                            tag,
                            style: formHint(context).copyWith(
                              fontSize: 11,
                              color: on ? color : c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: EgeonSpace.s05),
                    Text(hint, style: formHint(context)),
                  ],
                ),
              ),
              const SizedBox(width: EgeonSpace.s3),
              // O cartão inteiro é o interruptor: este só mostra.
              ExcludeSemantics(
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: Toggle(on: on, onChanged: onChanged),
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
