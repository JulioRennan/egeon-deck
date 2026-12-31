import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/file_drop_target.dart';
import '../../../../commons/widgets/md_text.dart';
import '../../../../commons/widgets/pasted_image.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/path_picker.dart';
import '../../../../core/adapters/png_file.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_line.dart';
import '../cubit/duo_presence_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_cards.dart';
import 'duo_composer.dart';
import 'duo_face.dart';
import 'duo_parts.dart';
import 'duo_photos.dart';
import 'duo_voice.dart';
import 'duo_words.dart';

/// A conversa com o Duo: as falas com os cartões, ele no fim contando o que faz
/// agora e o campo.
class DuoTalk extends StatefulWidget {
  const DuoTalk({
    required this.duo,
    required this.board,
    required this.onBench,
    this.onRemoveBench,
    this.voice,
    this.beside = false,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final ValueChanged<String> onBench;
  final void Function(String id, String name)? onRemoveBench;
  final DuoVoiceBuilder? voice;

  /// O resultado de uma tarefa está aberto ao lado: a conversa fica estreita, e
  /// os cartões tomam a largura dela.
  final bool beside;

  /// A coluna dos rostos: as falas e os cartões dele começam depois dela.
  static const gutter = 40.0;

  @override
  State<DuoTalk> createState() => _DuoTalkState();
}

class _DuoTalkState extends State<DuoTalk> {
  final _selection = FocusNode();

  /// As fotos que vão com a próxima fala. Ficam aqui porque se solta uma em
  /// qualquer ponto da conversa.
  final _photos = ValueNotifier<List<String>>(const []);
  late final DuoPresenceCubit _presence;

  @override
  void initState() {
    super.initState();
    _presence = context.read<DuoPresenceCubit>();
  }

  @override
  void didUpdateWidget(DuoTalk old) {
    super.didUpdateWidget(old);
    final last = widget.duo.lines.lastOrNull;
    if (last == null || last.mine || last.text.isEmpty) return;
    if (last.at == old.duo.lines.lastOrNull?.at) return;
    // Depois do quadro: o rosto do menu se refaz com a notícia.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _presence.spoke(widget.duo.id, last.text);
    });
  }

  @override
  void dispose() {
    final (presence, duo) = (_presence, widget.duo.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!presence.isClosed) presence.quiet(duo);
    });
    _photos.dispose();
    _selection.dispose();
    super.dispose();
  }

  void _addPhotos(List<String> paths) =>
      _photos.value = {..._photos.value, ...paths.where(isDuoPhoto)}.toList();

  Future<void> _addPng(Uint8List png) async {
    final path = await saveDroppedPng(png);
    if (path != null && mounted) _addPhotos([path]);
  }

  /// Verdadeiro, havia foto na área de transferência.
  Future<bool> _pastePhotos() async {
    switch (await readPastedImage()) {
      case PastedFiles(:final paths) when paths.any(isDuoPhoto):
        if (mounted) _addPhotos(paths);
        return true;
      case PastedPng(:final bytes):
        await _addPng(bytes);
        return true;
      case PastedFiles() || null:
        return false;
    }
  }

  Future<void> _pickPhoto() async {
    final path = await inject<PathPicker>().image();
    if (path != null && mounted) _addPhotos([path]);
  }

  Widget _composer(DuosCubit duos, DuoVoice voice) => DuoComposer(
    key: ValueKey('duo-composer-${widget.duo.id}'),
    duo: widget.duo.id,
    placeholder: widget.beside
        ? 'Algo errado? Diga aqui'
        : 'Peça algo para ${widget.duo.name}',
    photos: _photos,
    onPickPhoto: () => unawaited(_pickPhoto()),
    onPastePhotos: _pastePhotos,
    onTyping: ({required empty}) =>
        _presence.typing(widget.duo.id, empty: empty),
    onSend: (text, images) => duos.say(widget.duo.id, text, images: images),
    voice: voice,
  );

  @override
  Widget build(BuildContext context) {
    final duo = widget.duo;
    final lines = duo.lines;
    final duos = context.read<DuosCubit>();
    final lastMine = lines.lastIndexWhere((l) => l.mine);
    // A última fala com cartão de cada tarefa, e a do quadro.
    final newest = {
      for (final (at, line) in lines.indexed) ?_subject(line): at,
    };
    final talk = Column(
      children: [
        Expanded(
          child: SelectableRegion(
            selectionControls: emptyTextSelectionControls,
            focusNode: _selection,
            // De baixo para cima: a conversa nasce no fim e cresce para cima.
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
              itemCount: lines.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) return _Now(duo: duo);
                final at = lines.length - i;
                return Padding(
                  key: ValueKey('duo-line-${lines[at].at}-$at'),
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _Line(
                    line: lines[at],
                    duo: duo,
                    board: widget.board,
                    answered: at < lastMine,
                    past: (newest[_subject(lines[at])] ?? at) != at,
                    onBench: widget.onBench,
                    onRemoveBench: widget.onRemoveBench,
                    beside: widget.beside,
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          child: switch (widget.voice) {
            null => _composer(duos, const DuoVoice()),
            final voice => voice(duo.id, (v) => _composer(duos, v)),
          },
        ),
      ],
    );
    return FileDropTarget(
      onFiles: _addPhotos,
      onImage: (png) => unawaited(_addPng(png)),
      child: talk,
    );
  }
}

/// Do que é o cartão desta fala: a tarefa, ou o quadro de todas. Nulo, sem
/// cartão ou de algo que não se repete na conversa.
String? _subject(DuoLine line) => switch (line.card?.kind) {
  null ||
  DuoCardKind.routine ||
  DuoCardKind.errand ||
  DuoCardKind.benches ||
  DuoCardKind.remove ||
  DuoCardKind.memory => null,
  DuoCardKind.status => '',
  DuoCardKind.task ||
  DuoCardKind.bench ||
  DuoCardKind.delivery ||
  DuoCardKind.question ||
  DuoCardKind.stuck ||
  DuoCardKind.kept => line.card?.job,
};

class _Line extends StatelessWidget {
  const _Line({
    required this.line,
    required this.duo,
    required this.board,
    required this.answered,
    required this.past,
    required this.onBench,
    required this.onRemoveBench,
    required this.beside,
  });

  final DuoLine line;
  final Duo duo;
  final DuoBoard board;
  final bool answered;
  final bool past;
  final ValueChanged<String> onBench;
  final void Function(String id, String name)? onRemoveBench;
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (line.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: EgeonSpace.s2,
            children: [
              if (line.images.isNotEmpty) DuoPhotos(line.images),
              if (line.text.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(EgeonRadius.lg),
                  ),
                  child: Text(
                    line.text,
                    style: duoText(context, color: c.onPrimary),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final duos = context.read<DuosCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (line.text.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: EgeonSpace.s3,
                children: [
                  DuoAvatar(duo.profile.face, size: 28),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: MdColumn(
                        blocks: [
                          for (final b in parseMarkdown(line.text)) b.block,
                        ],
                        onLink: (url) => unawaited(duos.openLink(url)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (line.card case final card?)
          Padding(
            padding: EdgeInsets.only(left: beside ? 0 : DuoTalk.gutter),
            child: DuoCardView(
              duo: duo,
              board: board,
              card: card,
              answered: answered,
              past: past,
              onBench: onBench,
              onRemoveBench: onRemoveBench,
            ),
          ),
      ],
    );
  }
}

/// Ele, no fim da conversa: o rosto grande contando o que faz agora.
class _Now extends StatelessWidget {
  const _Now({required this.duo});

  final Duo duo;

  @override
  Widget build(BuildContext context) {
    final (title, line) = duoNow(
      duo,
      context.watch<DuoPresenceCubit>().state,
      DateTime.now(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (duo.thinking)
          Padding(
            padding: const EdgeInsets.only(left: DuoTalk.gutter, bottom: 10),
            child: Row(
              spacing: EgeonSpace.s2,
              children: [
                const Spinner(size: 12),
                Text('Escrevendo para você', style: duoSmall(context)),
              ],
            ),
          ),
        Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Row(
              spacing: 18,
              children: [
                DuoFace(duo, size: 92),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: const ValueKey('duo-now'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: duoText(context, strong: true),
                      ),
                      if (line.isNotEmpty)
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: duoSmall(context),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
