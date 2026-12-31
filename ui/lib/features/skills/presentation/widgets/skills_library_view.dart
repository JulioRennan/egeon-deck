import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../theme/egeon_tokens.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import 'bench_skills.dart';
import 'skill_drag.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_item_picker.dart';
import 'skill_open.dart';
import 'skill_tiles.dart';

/// A biblioteca, filtrada pela busca do cabeçalho: as suas, para arrastar a um
/// card ou ao canvas, e as instaladas no Claude e as do projeto, só para ler.
class SkillsLibraryView extends StatelessWidget {
  const SkillsLibraryView({
    required this.board,
    required this.benchName,
    required this.onNew,
    this.query = '',
    super.key,
  });

  final SkillsBoard board;
  final String benchName;
  final VoidCallback onNew;

  /// O texto da busca do cabeçalho.
  final String query;

  static const _figure = 42.0;

  @override
  Widget build(BuildContext context) {
    final q = foldAccents(query.trim());
    final found = [
      for (final s in board.library)
        if (foldAccents('${s.name} ${s.description}').contains(q)) s,
    ];
    final groups = {
      SkillSource.egeon: found.where((s) => s.source == SkillSource.egeon),
      SkillSource.imported: found.where(
        (s) => s.source == SkillSource.imported,
      ),
      SkillSource.repo: found.where((s) => s.source == SkillSource.repo),
    }..removeWhere((_, skills) => skills.isEmpty);
    final bench = BenchSkills(board);
    final none = !board.library.any((s) => s.editable);
    final list = ListView(
      padding: const EdgeInsets.all(EgeonSpace.s2),
      children: [
        if (none && q.isEmpty) _First(onNew: onNew),
        if (found.isEmpty && q.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(EgeonSpace.s6),
            child: Text(
              'Nada com "${query.trim()}".',
              textAlign: TextAlign.center,
              style: libraryText(context),
            ),
          ),
        for (final (i, group) in groups.entries.indexed) ...[
          if (i > 0) const SizedBox(height: EgeonSpace.s2),
          SkillGroupLabel(group.key.groupTitle),
          if (group.key != SkillSource.egeon)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                EgeonSpace.s3 - 2,
                0,
                EgeonSpace.s3 - 2,
                0,
              ),
              child: Text(
                group.key.groupHint(board),
                style: libraryText(context),
              ),
            ),
          const SizedBox(height: EgeonSpace.s2),
          ...skillsDivided([
            for (final s in group.value) _row(context, bench, s),
          ], from: LibraryRow.textStart(_figure)),
        ],
      ],
    );
    return list;
  }

  Widget _row(BuildContext context, BenchSkills bench, SkillEntry s) {
    final figure = skillFigure(board, s.name);
    final row = LibraryRow(
      name: s.name,
      figure: SkillItem(figure, size: _figure, global: s.global && s.editable),
      details: [
        if (s.description.isNotEmpty)
          Text(
            s.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: libraryText(context),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Wrap(
            spacing: EgeonSpace.s1,
            runSpacing: EgeonSpace.s1,
            children: _tags(bench, s),
          ),
        ),
      ],
      menu: s.editable ? _menu(context, bench, s) : const [],
      onPressed: () => s.editable
          ? openSkill(context, board, s.name)
          : unawaited(showSkillInfo(context, s)),
    );
    // A chave leva a origem quando a de fora tem o nome de uma sua.
    final key = s.editable || (board.skill(s.name)?.source == s.source)
        ? 'skill-${s.name}'
        : 'skill-${s.name}-${s.source.name}';
    if (!s.editable) {
      return Tooltip(key: ValueKey(key), message: 'Abrir para ler', child: row);
    }
    return SkillDraggable(
      key: ValueKey(key),
      name: s.name,
      figure: figure,
      child: Tooltip(
        message: 'Arraste para um card ou para o canvas',
        child: row,
      ),
    );
  }

  List<MenuElement> _menu(
    BuildContext context,
    BenchSkills bench,
    SkillEntry s,
  ) => [
    MenuItem(
      'Editar skill…',
      onSelected: () => openSkill(context, board, s.name),
    ),
    MenuItem(
      'Trocar item…',
      onSelected: () => unawaited(_changeItem(context, s.name)),
    ),
    if (!s.global && !bench.added.contains(s.name))
      MenuItem(
        'Adicionar a esta bancada',
        onSelected: () =>
            unawaited(linkSkill(context, s.name, to: 'bancada $benchName')),
      ),
    const MenuSeparator(),
    MenuItem(
      'Excluir',
      danger: true,
      onSelected: () => unawaited(_delete(context, s.name)),
    ),
  ];

  Future<void> _changeItem(BuildContext context, String name) async {
    final cubit = context.read<SkillsCubit>();
    final picked = await showSkillItemPicker(
      context,
      current: skillFigure(board, name),
    );
    if (picked != null) await cubit.setLook(name, picked.look);
  }

  Future<void> _delete(BuildContext context, String name) async {
    final cubit = context.read<SkillsCubit>();
    if (await confirmSkillDelete(context, name)) await cubit.delete(name);
  }

  List<Widget> _tags(BenchSkills bench, SkillEntry s) {
    if (!s.editable) return const [LibraryTag('só leitura', quiet: true)];
    if (s.global) return const [LibraryTag('global')];
    final owners = bench.owners(s.name);
    final here = [
      if (bench.added.contains(s.name))
        'nesta bancada'
      else
        for (final node in owners) 'em $node',
    ];
    if (here.isNotEmpty) {
      final rest = here.skip(2).length + s.elsewhere.length;
      return [
        for (final label in here.take(2)) LibraryTag(label, lit: true),
        if (rest > 0) LibraryTag('+$rest', quiet: true),
      ];
    }
    return switch (s.elsewhere) {
      [] => const [LibraryTag('sem uso', quiet: true)],
      [final first, ...final rest] => [
        LibraryTag(first),
        if (rest.isNotEmpty) LibraryTag('+${rest.length}', quiet: true),
      ],
    };
  }
}

/// Pergunta antes de excluir uma skill da biblioteca.
Future<bool> confirmSkillDelete(BuildContext context, String name) =>
    confirmDialog(
      context,
      title: 'Excluir a skill "$name"?',
      message: 'Ela sai da biblioteca e de todas as bancadas e terminais.',
      confirmLabel: 'Excluir',
      destructive: true,
    );

/// Nenhuma skill sua ainda.
class _First extends StatelessWidget {
  const _First({required this.onNew});

  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(EgeonSpace.s6),
    child: Column(
      spacing: EgeonSpace.s3,
      children: [
        Text(
          'Uma skill é um jeito de fazer que o agente carrega quando precisa. '
          'Crie a primeira e arraste para um card ou para o canvas.',
          textAlign: TextAlign.center,
          style: libraryText(context),
        ),
        Button(label: 'Nova skill', onPressed: onNew),
      ],
    ),
  );
}
