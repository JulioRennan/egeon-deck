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
    _others = _session.changes
        .where(
          (c) => c.workbenchId == workbenchId && c.path == path && c.by != this,
        )
        .listen((_) => _followOther());
  }

  final String workbenchId;
  final String path;
  final EditFiles _edit;
  final FilesSession _session;
  final _failures = StreamController<FilesError>.broadcast();
  StreamSubscription<FileDocument>? _subscription;
  StreamSubscription<FileBufferChange>? _others;
  FileDocument? _disk;

  /// A gravação em curso; o ⌘S que chega durante ela grava de novo depois,
  /// sobre a versão que ela devolver.
  Future<void>? _saving;
  var _saveAgain = false;

  Stream<FilesError> get failures => _failures.stream;

  FileBuffer? get _buffer => _session.buffer(workbenchId, path);

  void _keep(FileBuffer buffer) =>
      _session.keep(workbenchId, path, buffer, by: this);

  void _drop() => _session.drop(workbenchId, path, by: this);

  void _arrived(FileDocument document) {
    _disk = document;
    if (isClosed) return;
    if (!document.exists) return emit(FileMissing(document));
    if (document.binary) return emit(FileBinary(document));
    if (document.tooLarge) return emit(FileTooLarge(document));
    final buffer = _buffer;
    if (buffer == null) return emit(FileClean(document));
    if (buffer.text == document.text) {
      _drop();
      return emit(FileClean(document));
    }
    final writing = _session.writing[(workbenchId, path)];
    if (writing != null && document.text == writing) {
      // A nossa gravação voltando, e você digitou depois dela.
      _keep((text: buffer.text, base: document.version));
      return emit(FileDirty(document, buffer.text));
    }
    if (buffer.base == document.version) {
      return emit(FileDirty(document, buffer.text));
    }
    emit(FileConflicted(document, buffer.text));
  }

  /// O mesmo arquivo aberto no outro grupo mexeu no buffer: esta aba passa a
  /// mostrar o mesmo texto, em vez de gravar por cima dele na próxima tecla.
  ///
  /// Só espelha o texto: a versão de base pode já ser a de um evento que
  /// o outro cubit recebeu antes deste, e o conflito quem decide é o evento.
  void _followOther() {
    final disk = _disk;
    final current = state;
    if (disk == null || isClosed) return;
    if (current is! FileClean &&
        current is! FileDirty &&
        current is! FileConflicted) {
      return;
    }
    final buffer = _buffer;
    if (buffer == null || buffer.text == disk.text) {
      return emit(FileClean(disk));
    }
    emit(
      current is FileConflicted && buffer.base != disk.version
          ? FileConflicted(disk, buffer.text)
          : FileDirty(disk, buffer.text),
    );
  }

  /// O texto da tela mudou.
  void edit(String text) {
    final current = state;
    final document = current.document;
    if (document == null || current.locked) return;
    if (text == document.text) {
      _drop();
      if (current is! FileClean) emit(FileClean(document));
      return;
    }
    final base = switch (current) {
      FileConflicted() => _buffer?.base,
      _ => null,
    };
    _keep((text: text, base: base ?? _buffer?.base ?? document.version));
    emit(switch (current) {
      FileConflicted() => FileConflicted(document, text),
      _ => FileDirty(document, text),
    });
  }

  /// ⌘S. Em conflito, não grava: a faixa pede Recarregar ou Manter o meu.
  Future<void> save() async {
    if (_saving case final running?) {
      _saveAgain = true;
      return running;
    }
    // Marcada antes do primeiro `await`: o segundo ⌘S pode chegar enquanto a
    // gravação ainda nem saiu daqui.
    final done = Completer<void>();
    _saving = done.future;
    try {
      do {
        _saveAgain = false;
        await _saveOnce();
      } while (_saveAgain && !isClosed);
    } finally {
      _saving = null;
      done.complete();
    }
  }

  Future<void> _saveOnce() async {
    final current = state;
    if (current is! FileDirty) return;
    final buffer = _buffer;
    if (buffer == null) return;
    emit(FileSaving(current.document, current.text));
    _session.writing[(workbenchId, path)] = current.text;
    // O que se digitou enquanto gravava: a falha não pode apagá-lo da tela.
    String latestText() => _buffer?.text ?? current.text;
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
      final latest = _buffer;
      if (latest != null && latest.text != current.text) {
        _keep((text: latest.text, base: version));
        if (!isClosed) emit(FileDirty(saved, latest.text));
        return;
      }
      _drop();
      if (!isClosed) emit(FileClean(saved));
    } on FilesConflict {
      if (isClosed) return;
      emit(FileConflicted(_disk ?? current.document, latestText()));
    } on FilesError catch (error) {
      if (isClosed) return;
      emit(FileDirty(current.document, latestText()));
      if (!_failures.isClosed) _failures.add(error);
    } finally {
      _session.writing.remove((workbenchId, path));
    }
  }

  /// Descarta o meu e fica com o que está no disco.
  void reload() {
    _drop();
    final disk = _disk;
    if (disk != null) _arrived(disk);
  }

  /// Fica com o meu: o próximo ⌘S grava por cima do disco.
  void keepMine() {
    final current = state;
    final disk = _disk;
    if (current is! FileConflicted || disk == null) return;
    final text = _buffer?.text ?? current.text;
    _keep((text: text, base: disk.version));
    emit(FileDirty(disk, text));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _others?.cancel();
    await _failures.close();
    return super.close();
  }
}
