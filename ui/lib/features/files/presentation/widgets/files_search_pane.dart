import '../../../../commons/widgets/file_type_icon.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_search_cubit.dart';
import 'files_rows.dart';

/// A busca no conteúdo (⌘⇧F): campo, maiúsculas e expressão regular, e os
/// achados por arquivo; clicar abre o arquivo na linha.
class FilesSearchPane extends StatelessWidget {
  const FilesSearchPane({super.key});

  @override
  Widget build(BuildContext context) {
    final workbenchId = context.read<FilesCubit>().workbenchId;
    return BlocProvider(
      create: (_) => inject<FilesSearchCubit>(workbenchId),
      child: const _SearchBody(),
    );
  }
}

class _SearchBody extends StatefulWidget {
  const _SearchBody();

  @override
  State<_SearchBody> createState() => _SearchBodyState();
}

class _SearchBodyState extends State<_SearchBody> {
  final _text = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(context.read<FilesSearchCubit>().search(value)),
    );
  }

  void _rerun() =>
      unawaited(context.read<FilesSearchCubit>().search(_text.text));

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final search = context.read<FilesSearchCubit>();
    final files = context.read<FilesCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s1),
          child: TextField(
            key: const ValueKey('files-search-field'),
            controller: _text,
            placeholder: 'Buscar nos arquivos',
            icon: EgIcons.search,
            autofocus: true,
            onChanged: _changed,
            onSubmitted: (_) => _rerun(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s1,
            EgeonSpace.s2,
            EgeonSpace.s1,
            EgeonSpace.s2,
          ),
          child: StatefulBuilder(
            builder: (context, setLocal) => Wrap(
              spacing: EgeonSpace.s3,
              runSpacing: EgeonSpace.s1,
              children: [
                Checkbox(
                  checked: search.caseSensitive,
                  label: const Text('Maiúsculas'),
                  onChanged: (v) {
                    setLocal(() => search.caseSensitive = v);
                    _rerun();
                  },
                ),
                Checkbox(
                  checked: search.regex,
                  label: const Text('Expressão regular'),
                  onChanged: (v) {
                    setLocal(() => search.regex = v);
                    _rerun();
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: BlocBuilder<FilesSearchCubit, FilesSearchState>(
            builder: (context, state) => switch (state) {
              SearchIdle() => const SizedBox(),
              SearchRunning() => _Note('Buscando…', color: c.textMuted),
              SearchFailed(:final message) => _Note(message, color: c.danger),
              SearchFound(:final results) when results.matches.isEmpty => _Note(
                'Nada encontrado.',
                color: c.textMuted,
              ),
              final SearchFound found => ListView(
                children: [
                  for (final MapEntry(key: path, value: matches)
                      in found.byFile.entries) ...[
                    FilesRow(
                      onPressed: () => files.open(path, beside: besidePressed),
                      semanticLabel: path,
                      children: [
                        FileTypeIcon(path),
                        RowName(path),
                        Text(
                          '${matches.length}',
                          style: EgeonEditorType.tag.copyWith(
                            color: c.textMuted,
                          ),
                        ),
                      ],
                    ),
                    for (final m in matches)
                      FilesRow(
                        key: ValueKey('match-$path-${m.line}'),
                        indent: 26,
                        onPressed: () {
                          files.open(path, beside: besidePressed);
                          files.reveal(path, m.line);
                        },
                        children: [
                          Text(
                            '${m.line}',
                            style: EgeonEditorType.tag.copyWith(
                              color: c.textMuted,
                            ),
                          ),
                          RowName(m.text.trim(), color: c.textSecondary),
                        ],
                      ),
                  ],
                  if (found.results.truncated)
                    _Note(
                      'Mais resultados do que cabem aqui: refine a busca.',
                      color: c.textMuted,
                    ),
                ],
              ),
            },
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(EgeonSpace.s2),
    child: Text(text, style: EgeonType.small.copyWith(color: color)),
  );
}
