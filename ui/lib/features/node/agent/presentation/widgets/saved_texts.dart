import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/checkbox.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/popover.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/radio.dart';
import '../../../../../commons/widgets/eg/text_area.dart';
import '../../../../../commons/widgets/eg/text_field.dart';
import '../../../../../commons/widgets/form_dialog.dart';
import '../../../../../core/domain/entities/workbench_node.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'form_blocks.dart';
import 'rules_field.dart';

/// Um papel que já está num componente salvo: não há biblioteca à parte, o
/// papel de cada componente é o que fica salvo.
typedef SavedRole = ({String name, String text, int uses});

/// Uma regra que já está em algum componente salvo.
typedef SavedRule = ({String text, int uses});

String? _ownPrompt(ComponentInfo c) {
  final t = c.template;
  return t.byAgent[t.agent]?.prompt ?? t.prompt ?? c.prompt;
}

String? _ownRules(ComponentInfo c) {
  final t = c.template;
  return t.byAgent[t.agent]?.rules ?? t.rules;
}

/// Os papéis dos componentes de agente, sem repetir texto.
List<SavedRole> savedRoles(List<ComponentInfo> components) {
  final byText = <String, SavedRole>{};
  for (final c in components) {
    if (c.kind != NodeKind.agent) continue;
    final text = _ownPrompt(c)?.trim() ?? '';
    if (text.isEmpty) continue;
    final seen = byText[text];
    byText[text] = seen == null
        ? (name: c.name, text: text, uses: 1)
        : (name: seen.name, text: text, uses: seen.uses + 1);
  }
  return byText.values.toList()..sort((a, b) => b.uses.compareTo(a.uses));
}

/// As regras dos componentes de agente, uma por linha, sem repetir.
List<SavedRule> savedRules(List<ComponentInfo> components) {
  final uses = <String, int>{};
  for (final c in components) {
    if (c.kind != NodeKind.agent) continue;
    for (final line in (_ownRules(c) ?? '').split('\n')) {
      final text = line.trim();
      if (text.isNotEmpty) uses[text] = (uses[text] ?? 0) + 1;
    }
  }
  final list = [for (final e in uses.entries) (text: e.key, uses: e.value)];
  return list..sort((a, b) => b.uses.compareTo(a.uses));
}

String _usesLabel(int n) => n == 1 ? 'em 1 componente' : 'em $n componentes';

/// O rótulo do campo à esquerda; à direita, a biblioteca e o "Abrir maior".
class SavedTextsHeader extends StatelessWidget {
  const SavedTextsHeader({
    required this.label,
    required this.libraryLabel,
    required this.count,
    required this.onLibrary,
    required this.onExpand,
    required this.expandLabel,
    this.hint,
    this.libraryKey,
    super.key,
  });

  final String label;
  final String? hint;
  final String libraryLabel;
  final int count;
  final Key? libraryKey;

  /// Recebe onde o botão está, para o popover sair dele.
  final ValueChanged<Rect> onLibrary;
  final VoidCallback onExpand;
  final String expandLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      children: [
        Text(
          label,
          style: EgeonType.small.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: c.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
        if (hint case final hint?) ...[
          const SizedBox(width: EgeonSpace.s2),
          Flexible(child: Text(hint, style: formHint(context))),
        ],
        const Spacer(),
        Builder(
          builder: (context) => _LinkButton(
            key: libraryKey,
            icon: EgIcons.checklist,
            label: libraryLabel,
            count: count,
            onPressed: () {
              final box = context.findRenderObject()! as RenderBox;
              onLibrary(box.localToGlobal(Offset.zero) & box.size);
            },
          ),
        ),
        _LinkButton(
          icon: EgIcons.maximize,
          label: 'Abrir maior',
          semanticLabel: expandLabel,
          onPressed: onExpand,
        ),
      ],
    );
  }
}

/// Botão de texto em `accent`, com o fundo só no hover.
class _LinkButton extends StatelessWidget {
  const _LinkButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.count,
    this.semanticLabel,
    super.key,
  });

  final EgIconData icon;
  final String label;
  final int? count;
  final String? semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel ?? label,
      builder: (context, state) => Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
        decoration: BoxDecoration(
          color: state.hovered ? c.accent.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EgIcon(icon, size: EgIconSize.sm, color: c.accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: EgeonType.caption.copyWith(
                fontSize: 12,
                letterSpacing: 0,
                fontWeight: FontWeight.w500,
                color: c.accent,
                decoration: TextDecoration.none,
              ),
            ),
            if (count case final n?) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(EgeonRadius.full),
                ),
                child: Text(
                  '$n',
                  style: EgeonType.monoMeta.copyWith(
                    fontSize: 11,
                    color: c.accent,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// O cabeçalho dos popovers: o título e, à direita, o que escolher faz.
Widget _popoverTop(BuildContext context, String title, String side) => Row(
  children: [
    Text(
      title,
      style: EgeonType.small.copyWith(
        fontWeight: FontWeight.w600,
        color: context.eg.textPrimary,
        decoration: TextDecoration.none,
      ),
    ),
    const Spacer(),
    Text(side, style: formHint(context)),
  ],
);

Widget _done(VoidCallback close) => Align(
  alignment: Alignment.centerRight,
  child: Button(
    label: 'Pronto',
    kind: ButtonKind.primary,
    size: ButtonSize.sm,
    onPressed: close,
  ),
);

bool _matches(String query, List<String> texts) {
  final q = query.trim().toLowerCase();
  return q.isEmpty || texts.any((t) => t.toLowerCase().contains(q));
}

/// "Papéis salvos": escolher um troca o texto do papel.
void showSavedRoles(
  BuildContext context, {
  required Rect anchor,
  required List<SavedRole> roles,
  required String current,
  required ValueChanged<String> onPicked,
}) {
  var query = '';
  var chosen = current.trim();
  showPopover(
    context,
    anchor: anchor,
    placement: PopoverPlacement.bottomEnd,
    width: 520,
    padding: const EdgeInsets.all(14),
    builder: (context, close) => StatefulBuilder(
      builder: (context, setState) {
        final shown = [
          for (final r in roles)
            if (_matches(query, [r.name, r.text])) r,
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _popoverTop(
              context,
              'Papéis salvos no Egeon',
              'escolher troca o texto do papel',
            ),
            const SizedBox(height: 10),
            TextField(
              placeholder: 'Buscar por nome ou texto',
              autofocus: true,
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(EgeonSpace.s3),
                      child: Text(
                        roles.isEmpty
                            ? 'Nenhum papel salvo ainda: o papel de cada '
                                  'componente que você salvar aparece aqui.'
                            : 'Nenhum papel com esse texto.',
                        style: formHint(context),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final r in shown)
                          _PickRow(
                            on: r.text == chosen,
                            check: false,
                            title: r.name,
                            body: r.text,
                            meta: _usesLabel(r.uses),
                            onPressed: () {
                              setState(() => chosen = r.text);
                              onPicked(r.text);
                            },
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            _done(close),
          ],
        );
      },
    ),
  );
}

/// "Regras salvas": marcar põe a regra no agente, desmarcar tira.
void showSavedRules(
  BuildContext context, {
  required Rect anchor,
  required List<SavedRule> rules,
  required String current,
  required ValueChanged<String> onChanged,
}) {
  var query = '';
  var text = current;
  bool has(String rule) => text.split('\n').any((line) => line.trim() == rule);
  showPopover(
    context,
    anchor: anchor,
    placement: PopoverPlacement.bottomEnd,
    width: 440,
    padding: const EdgeInsets.all(14),
    builder: (context, close) => StatefulBuilder(
      builder: (context, setState) {
        final shown = [
          for (final r in rules)
            if (_matches(query, [r.text])) r,
        ];
        final picked = rules.where((r) => has(r.text)).length;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _popoverTop(
              context,
              'Regras salvas no Egeon',
              picked == 1 ? '1 neste agente' : '$picked neste agente',
            ),
            const SizedBox(height: 10),
            TextField(
              placeholder: 'Buscar regra',
              autofocus: true,
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(EgeonSpace.s3),
                      child: Text(
                        rules.isEmpty
                            ? 'Nenhuma regra salva ainda: as regras de cada '
                                  'componente que você salvar aparecem aqui.'
                            : 'Nenhuma regra com esse texto.',
                        style: formHint(context),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final r in shown)
                          _PickRow(
                            on: has(r.text),
                            check: true,
                            title: r.text,
                            meta: _usesLabel(r.uses),
                            onPressed: () {
                              setState(() {
                                text = has(r.text)
                                    ? text
                                          .split('\n')
                                          .where((l) => l.trim() != r.text)
                                          .join('\n')
                                    : withRules(text, r.text);
                              });
                              onChanged(text);
                            },
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            _done(close),
          ],
        );
      },
    ),
  );
}

/// Uma linha dos popovers: a marca (rádio ou caixa), o título, o texto e
/// onde ela já está.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.on,
    required this.check,
    required this.title,
    required this.meta,
    required this.onPressed,
    this.body,
  });

  final bool on;
  final bool check;
  final String title;
  final String? body;
  final String meta;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: title,
      builder: (context, state) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: state.hovered ? c.steel : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: IgnorePointer(
                child: check
                    ? Checkbox(checked: on, onChanged: (_) {})
                    : Radio(checked: on, onSelected: () {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: EgeonType.small.copyWith(
                      fontWeight: body == null ? null : FontWeight.w600,
                      color: c.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (body case final body?)
                    Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: formHint(
                        context,
                      ).copyWith(color: c.textSecondary, height: 17 / 12),
                    ),
                  Text(meta, style: formHint(context)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O papel numa janela maior, no mesmo campo do formulário.
Future<void> showRoleLarger(
  BuildContext context, {
  required TextEditingController controller,
  required String address,
}) => showFormDialog<void>(
  context,
  width: 880,
  builder: (context, close) => FramedDialog(
    width: 880,
    title: 'Papel de $address',
    subtitle: const TextSpan(
      text:
          'Quem é, do que cuida e o que entrega. O agente lê isto toda vez '
          'que começa.',
    ),
    footer: '',
    actions: [
      Button(label: 'Pronto', kind: ButtonKind.primary, onPressed: close),
    ],
    child: Padding(
      padding: const EdgeInsets.all(EgeonSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextArea(controller: controller, rows: 22, autofocus: true),
          const SizedBox(height: EgeonSpace.s2),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final text = controller.text;
              final words = text.trim().isEmpty
                  ? 0
                  : text.trim().split(RegExp(r'\s+')).length;
              return Text(
                '${text.length} caracteres · $words palavras',
                style: formHint(context),
              );
            },
          ),
        ],
      ),
    ),
  ),
);

/// As regras numa janela maior: as mesmas, com o mesmo rascunho.
Future<void> showRulesLarger(
  BuildContext context, {
  required String rules,
  required TextEditingController draft,
  required String address,
  required ValueChanged<String> onChanged,
}) {
  var current = rules;
  return showFormDialog<void>(
    context,
    width: 880,
    builder: (context, close) => StatefulBuilder(
      builder: (context, setState) => FramedDialog(
        width: 880,
        title: 'Regras de $address',
        subtitle: const TextSpan(
          text:
              'O que este agente nunca deve esquecer. Somam às regras da '
              'bancada.',
        ),
        footer: switch (ruleCount(current)) {
          1 => '1 regra',
          final n => '$n regras',
        },
        actions: [
          Button(label: 'Pronto', kind: ButtonKind.primary, onPressed: close),
        ],
        child: Padding(
          padding: const EdgeInsets.all(EgeonSpace.s6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 420),
            child: RulesField(
              rules: current,
              draft: draft,
              onChanged: (next) {
                setState(() => current = next);
                onChanged(next);
              },
            ),
          ),
        ),
      ),
    ),
  );
}
