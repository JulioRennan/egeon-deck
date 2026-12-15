import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/file_document.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/edit_files.dart';
import '../../domain/usecase/watch_files.dart';
import 'files_session.dart';

part 'file_state.dart';

/// Um arquivo aberto numa aba: dono da assinatura de `file/<bancada>/<caminho>`
/// e do buffer não salvo, que mora na [FilesSession] para sobreviver à troca
/// de modo. Mudou no disco sem edição local: recarrega sozinho; com edição
/// local: conflito, até Recarregar ou Manter o meu.
class FileCubit extends Cubit<FileState> {
  FileCubit({
    required this.workbenchId,
    required this.path,
    required WatchFile watch,
    required this._edit,
    required this._session,
  }) : super(const FileLoading()) {
    _subscription = watch(workbenchId, path).listen(_arrived);
  }

  final String workbenchId;
  final String path;
  final EditFiles _edit;
  final FilesSession _session;
  final _failures = StreamController<FilesError>.broadcast();
  StreamSubscription<FileDocument>? _subscription;
  FileDocument? _disk;

  /// O texto que está indo ao disco: o core manda o evento do tópico antes da
  /// resposta do `file_write`, e a nossa gravação não pode parecer conflito.
  String? _writing;

  Stream<FilesError> get failures => _failures.stream;

  void _arrived(FileDocument document) {
    _disk = document;
    if (isClosed) return;
    if (!document.exists) return emit(FileMissing(document));
    if (document.binary) return emit(FileBinary(document));
    if (document.tooLarge) return emit(FileTooLarge(document));
    final buffer = _session.buffer(workbenchId, path);
    if (buffer == null) return emit(FileClean(document));
    if (buffer.text == document.text) {
      _session.drop(workbenchId, path);
      return emit(FileClean(document));
    }
    if (_writing != null && document.text == _writing) {
      // A nossa gravação voltando, e você digitou depois dela.
      _session.keep(workbenchId, path, (
        text: buffer.text,
        base: document.version,
      ));
      return emit(FileDirty(document, buffer.text));
    }
    if (buffer.base == document.version) {
      return emit(FileDirty(document, buffer.text));
    }
    emit(FileConflicted(document, buffer.text));
  }

  /// O texto da tela mudou.
  void edit(String text) {
    final current = state;
    final document = current.document;
    if (document == null || current.locked) return;
    if (text == document.text) {
      _session.drop(workbenchId, path);
      if (current is! FileClean) emit(FileClean(document));
      return;
    }
    final base = switch (current) {
      FileConflicted() => _session.buffer(workbenchId, path)?.base,
      _ => null,
    };
    _session.keep(workbenchId, path, (
      text: text,
      base: base ?? document.version,
    ));
    emit(switch (current) {
      FileConflicted() => FileConflicted(document, text),
      _ => FileDirty(document, text),
    });
  }

  /// ⌘S. Em conflito, não grava: a faixa pede Recarregar ou Manter o meu.
  Future<void> save() async {
    final current = state;
    if (current is! FileDirty) return;
    final buffer = _session.buffer(workbenchId, path);
    if (buffer == null) return;
    emit(FileSaving(current.document, current.text));
    _writing = current.text;
    try {
      final version = await _edit.save(
        path,
        text: current.text,
        version: buffer.base,
      );
      final saved = current.document.saved(current.text, version);
      _disk = saved;
      // Digitou enquanto gravava: o que veio depois continua não salvo, agora
      // sobre a versão nova.
      final latest = _session.buffer(workbenchId, path);
      if (latest != null && latest.text != current.text) {
        _session.keep(workbenchId, path, (text: latest.text, base: version));
        if (!isClosed) emit(FileDirty(saved, latest.text));
        return;
      }
      _session.drop(workbenchId, path);
      if (!isClosed) emit(FileClean(saved));
    } on FilesConflict {
      if (isClosed) return;
      emit(FileConflicted(_disk ?? current.document, current.text));
    } on FilesError catch (error) {
      if (isClosed) return;
      emit(FileDirty(current.document, current.text));
      if (!_failures.isClosed) _failures.add(error);
    } finally {
      _writing = null;
    }
  }

  /// Descarta o meu e fica com o que está no disco.
  void reload() {
    _session.drop(workbenchId, path);
    final disk = _disk;
    if (disk != null) _arrived(disk);
  }

  /// Fica com o meu: o próximo ⌘S grava por cima do disco.
  void keepMine() {
    final current = state;
    final disk = _disk;
    if (current is! FileConflicted || disk == null) return;
    _session.keep(workbenchId, path, (text: current.text, base: disk.version));
    emit(FileDirty(disk, current.text));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _failures.close();
    return super.close();
  }
}
