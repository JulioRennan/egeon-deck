import '../../../../commons/utils/search_fold.dart';
import 'goto_bench.dart';
import 'goto_conversation.dart';
import 'goto_section.dart';

/// Tudo que a paleta pode abrir agora: as bancadas e as conversas das que
/// foram assinadas.
class GotoCatalog {
  const GotoCatalog({this.benches = const [], this.conversations = const {}});

  /// As bancadas, as do trilho primeiro.
  final List<GotoBench> benches;

  /// As conversas por id de bancada; ausente até o core mandar a thread.
  final Map<String, List<GotoConversation>> conversations;

  GotoBench? get current => benches.where((b) => b.current).firstOrNull;

  /// A bancada de número [key] no trilho.
  GotoBench? atKey(int key) => benches.where((b) => b.key == key).firstOrNull;

  /// Os grupos da paleta para a busca [query]. Sem busca: quem espera você, as
  /// bancadas de pé e as conversas da bancada na tela. Buscando: entram também
  /// as bancadas paradas e as conversas das outras.
  List<GotoSection> sections(String query) {
    final words = searchFold(query).split(' ').where((w) => w.isNotEmpty);
    final searching = words.isNotEmpty;
    bool found(String text) {
      final folded = searchFold(text);
      return words.every(folded.contains);
    }

    // A bancada sozinha não traz os agentes dela: ao menos uma palavra tem de
    // ser do nome da conversa.
    bool talks(GotoBench b, GotoConversation c) {
      if (!searching) return true;
      final name = searchFold(c.agent ?? generalName);
      return words.any(name.contains) &&
          found('${c.agent ?? generalName} ${b.name} ${b.project ?? ''}');
    }

    final waiting = [
      for (final b in benches)
        for (final c in conversations[b.id] ?? const <GotoConversation>[])
          if (c.needsYou && talks(b, c)) GotoRoomEntry(b, c, waiting: true),
    ];
    final shown = [
      for (final b in benches)
        if (searching ? found('${b.name} ${b.project ?? ''}') : b.isUp)
          GotoBenchEntry(b),
    ];
    final here = current;
    final rooms = <GotoSection>[
      for (final b in [?here, ...benches.where((b) => !b.current)])
        if (searching || b.current)
          GotoSection(GotoSectionKind.conversations, [
            for (final c in conversations[b.id] ?? const <GotoConversation>[])
              if (talks(b, c)) GotoRoomEntry(b, c),
          ], bench: b),
    ];
    return [
      GotoSection(GotoSectionKind.waiting, waiting),
      GotoSection(GotoSectionKind.benches, shown),
      ...rooms,
    ].where((s) => s.entries.isNotEmpty).toList();
  }

  static const generalName = 'Geral';
}
