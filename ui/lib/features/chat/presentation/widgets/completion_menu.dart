import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/hand_cursor.dart';
import '../../domain/entities/chat_completion.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// O menu de @menção e /slash acima da caixa de mensagem, com um título que diz
/// o que é. A linha escolhida (setas) vai com Enter ou Tab e fica sempre à
/// vista; o clique também escolhe. Numa skill, Tab abre o SKILL.md dela.
class CompletionMenu extends StatefulWidget {
  const CompletionMenu({
    required this.items,
    required this.selected,
    required this.onPick,
    this.targetName,
    this.canPeek = false,
    super.key,
  });

  /// Tab numa skill abre o SKILL.md dela: o rodapé ensina.
  final bool canPeek;

  final List<CompletionItem> items;
  final int selected;
  final ValueChanged<CompletionItem> onPick;

  /// De quem são os /comandos: vai no título.
  final String? targetName;

  static const rowHeight = 34.0;

  /// Quantas linhas a lista de comandos mostra de uma vez; o resto rola.
  static const slashRows = 10;

  /// A linha de uma skill: o nome e a descrição embaixo.
  static const skillRowHeight = 52.0;

  /// O título de cada seção quando há skills na lista.
  static const sectionHeight = 26.0;

  @override
  State<CompletionMenu> createState() => _CompletionMenuState();
}

/// Uma linha da lista: o título de uma seção ou uma sugestão ([item] é o
/// índice dela), com onde começa e a altura.
typedef _Entry = ({String? section, int item, double top, double height});

class _CompletionMenuState extends State<CompletionMenu> {
  final _scroll = ScrollController();

  bool get _slash => widget.items.any((i) => i.isSlash);

  /// Com skills, a lista ganha seções: as do agente, as da biblioteca e os
  /// comandos, na ordem em que o core as manda.
  bool get _skills => widget.items.any((i) => i.isSkill);

  List<_Entry> get _entries {
    final who = widget.targetName ?? 'o agente';
    final entries = <_Entry>[];
    var top = 0.0;
    String? last;
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      if (_skills) {
        final section = switch (item.kind) {
          'skill' => 'Skills de $who',
          'skill:library' => 'Na biblioteca, fora de $who',
          _ => 'Comandos',
        };
        if (section != last) {
          entries.add((
            section: section,
            item: -1,
            top: top,
            height: CompletionMenu.sectionHeight,
          ));
          top += CompletionMenu.sectionHeight;
          last = section;
        }
      }
      final h = item.isSkill
          ? CompletionMenu.skillRowHeight
          : CompletionMenu.rowHeight;
      entries.add((section: null, item: i, top: top, height: h));
      top += h;
    }
    return entries;
  }

  double get _height {
    final entries = _entries;
    final total = entries.isEmpty
        ? 0.0
        : entries.last.top + entries.last.height;
    return _slash
        ? math.min(total, CompletionMenu.slashRows * CompletionMenu.rowHeight)
        : total;
  }

  @override
  void didUpdateWidget(CompletionMenu old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _follow();
  }

  /// Setas além da janela: a lista rola o mínimo para a escolhida aparecer.
  void _follow() {
    if (!_scroll.hasClients) return;
    final entries = _entries;
    final i = entries.indexWhere((e) => e.item == widget.selected);
    if (i < 0) return;
    final row = entries[i];
    // O título da seção sobe junto com a primeira linha dela.
    final top = i > 0 && entries[i - 1].section != null
        ? entries[i - 1].top
        : row.top;
    final view = _height;
    final at = _scroll.offset;
    if (top < at) {
      _scroll.jumpTo(top);
    } else if (row.top + row.height > at + view) {
      _scroll.jumpTo(row.top + row.height - view);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String get _title {
    if (!_slash) return 'MENCIONAR — o nome entra no prompt';
    final count = widget.items.length;
    final more = count > CompletionMenu.slashRows
        ? ' · $count, role ou busque'
        : '';
    final who = (widget.targetName ?? '').toUpperCase();
    return 'COMANDOS DE $who — Tab ou Enter completa$more';
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // A lista de comandos traz a descrição: na largura da menção ela não
      // passava de três palavras.
      final width = _slash
          ? math.min(620.0, box.maxWidth - 20)
          : math.min(320.0, box.maxWidth);
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const ValueKey('completion-menu'),
          width: width,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          decoration: BoxDecoration(
            color: context.eg.carbon,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.eg.lineStrong),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_skills)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                  child: Text(
                    _title,
                    key: const ValueKey('completion-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.caption.copyWith(
                      fontWeight: FontWeight.w500,
                      color: context.eg.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              SizedBox(
                height: _height,
                child: ListView(
                  controller: _scroll,
                  children: [
                    for (final e in _entries)
                      SizedBox(
                        height: e.height,
                        child: switch (e.section) {
                          final section? => _section(section),
                          null =>
                            widget.items[e.item].isSkill
                                ? _skillRow(e.item, widget.items[e.item])
                                : _row(e.item, widget.items[e.item]),
                        },
                      ),
                  ],
                ),
              ),
              if (_skills) _footer(),
            ],
          ),
        ),
      );
    },
  );

  Widget _row(int i, CompletionItem item) {
    final (glyph, color) = _glyph(context.eg, item.kind);
    return HandCursor(
      child: GestureDetector(
        key: ValueKey('completion-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onPick(item),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: i == widget.selected ? context.eg.accentSoft : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: Text(
                  glyph,
                  style: TextStyle(
                    fontSize: 13,
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                item.label,
                style: EgeonType.small.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.eg.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: 10),
              if (item.detail case final detail?)
                Expanded(
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.caption.copyWith(
                      color: context.eg.textMuted,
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

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s4 - 2,
      EgeonSpace.s2,
      EgeonSpace.s4 - 2,
      EgeonSpace.s05,
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _caption(context.eg.textSecondary),
    ),
  );

  TextStyle _caption(Color color) => EgeonType.caption.copyWith(
    color: color,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  );

  /// Uma skill: a pastinha, o /nome em mono com a descrição embaixo, e o que
  /// acontece ao usar ("deste agente" ou "adicionar e usar").
  Widget _skillRow(int i, CompletionItem item) {
    final c = context.eg;
    final library = item.isLibrarySkill;
    return HandCursor(
      child: GestureDetector(
        key: ValueKey('completion-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onPick(item),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3 - 2),
          decoration: BoxDecoration(
            color: i == widget.selected ? c.accentSoft : null,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
          ),
          child: Row(
            spacing: EgeonSpace.s3 - 2,
            children: [
              EgIcon(
                EgIcons.skill,
                size: EgeonSize.iconSm,
                color: library ? c.textMuted : c.accent,
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '/${item.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.code.copyWith(
                        color: library ? c.textSecondary : c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (item.detail case final detail?)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _caption(c.textSecondary),
                      ),
                  ],
                ),
              ),
              Text(
                library ? 'adicionar e usar' : 'deste agente',
                style: _caption(c.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Como a skill vai: o core troca o /nome por "use a skill …".
  Widget _footer() {
    final c = context.eg;
    final key = EgeonType.monoMeta.copyWith(
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return Container(
      key: const ValueKey('completion-skills-footer'),
      margin: const EdgeInsets.only(top: EgeonSpace.s1),
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s4 - 2,
        EgeonSpace.s2,
        EgeonSpace.s4 - 2,
        EgeonSpace.s1,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: EgeonColors.overlay6)),
      ),
      child: Row(
        spacing: EgeonSpace.s3 + 2,
        children: [
          Text.rich(
            TextSpan(
              style: _caption(c.textSecondary),
              children: [
                TextSpan(text: '↵', style: key),
                const TextSpan(text: ' usar'),
              ],
            ),
          ),
          if (widget.canPeek)
            Text.rich(
              key: const ValueKey('completion-skills-peek'),
              TextSpan(
                style: _caption(c.textSecondary),
                children: [
                  TextSpan(text: '⇥', style: key),
                  const TextSpan(text: ' ver o SKILL.md'),
                ],
              ),
            ),
          const Spacer(),
          Flexible(
            flex: 4,
            child: Text(
              'vai como “use a skill …” com a mensagem',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: _caption(c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// O glifo diz de onde vem o comando, como na lista do Swift.
  static (String, Color) _glyph(EgeonColors c, String kind) => switch (kind) {
    'agent' => ('✦', c.accent),
    'builtin' => ('/', c.textSecondary),
    'bundled' => ('✦', c.attention),
    'user' => ('★', c.idSand),
    'project' => ('◆', c.idSky),
    _ => ('⬢', c.idOrchid),
  };
}
