import 'chat_block.dart';
import '../../../../commons/utils/markdown.dart';
import 'chat_participant.dart';

/// De quem é cada mensagem da thread: a sua é do agente a quem você mandou; a
/// resposta, de quem respondeu; a conversa entre agentes solta, de todos nela.
/// É o que separa a conversa de um agente da conversa da bancada inteira.
Map<String, Set<String>> ownersByMessage(List<ChatBlock> blocks) {
  final owners = <String, Set<String>>{};
  for (final block in blocks) {
    if (owners.containsKey(block.messageKey)) continue;
    owners[block.messageKey] = switch (block) {
      PromptBlock(:final to) || AnswerBlock(:final to) => {to.id},
      ConversationBlock(:final from, :final peers) => {from.id, ...peers},
      HeaderBlock(:final from) ||
      ProseBlock(:final from) ||
      CodeBlock(:final from) ||
      StepBlock(:final from) ||
      GroupBlock(:final from) ||
      DiffBlock(:final from) ||
      StatusBlock(:final from) ||
      SkillUseBlock(:final from) ||
      TypingBlock(:final from) => {from.id},
      // Da bancada inteira: não é de um agente só.
      SkillsNoteBlock(:final node) => {?node},
      PreviewBlock(:final node) => {node},
      UnknownBlock() => const {},
    };
  }
  return owners;
}

/// A conversa privada de um agente: o que você falou direto com ele — pelo
/// chat privado ou no terminal dele — e o que ele respondeu, com as trocas que
/// moram nessas bolhas. Não é um filtro da Geral: o que foi pela Geral fica lá.
List<ChatBlock> roomBlocks(List<ChatBlock> blocks, String agent) {
  final owners = ownersByMessage(blocks);
  return [
    for (final block in blocks)
      if (switch (block) {
        // Os avisos dele e os da bancada.
        SkillsNoteBlock(:final node) => node == null || node == agent,
        _ =>
          block.private && (owners[block.messageKey]?.contains(agent) ?? false),
      })
        block,
  ];
}

/// O que o computador mostra da conversa. O aviso da prévia é só do celular:
/// aqui a janela dela já se abre ao lado (decisão 152). Sem nada a tirar, é a
/// mesma lista.
List<ChatBlock> deskBlocks(List<ChatBlock> blocks) {
  final shown = [
    for (final block in blocks)
      if (block is! PreviewBlock && block is! UnknownBlock) block,
  ];
  return shown.length == blocks.length ? blocks : shown;
}

/// As conversas privadas por agente estão escondidas até o Julio decidir que
/// dor elas resolvem (decisão 68): sem elas, o que foi privado aparece na
/// Geral, para nada sumir do chat. Variável, e não constante, para os testes
/// do privado continuarem valendo enquanto ele está guardado.
// ignore: prefer_const_declarations
var privateRooms = false;

/// A conversa da bancada: tudo, menos o que foi privado com algum agente
/// (com [withPrivate], tudo). A linha de "digitando" do core sai: quem
/// trabalha aparece no indicador do fim da conversa ([busyAgents]), que vale
/// também no privado.
List<ChatBlock> benchBlocks(
  List<ChatBlock> blocks, {
  bool withPrivate = false,
}) => [
  for (final block in blocks)
    if ((withPrivate || !block.private) && block is! TypingBlock) block,
];

/// Só o que é de [agent] na conversa da bancada: o que você mandou a ele, o que
/// ele respondeu e as trocas de que participou. É um filtro da tela, e o que se
/// manda daqui segue indo à vista de todos.
List<ChatBlock> onlyWith(List<ChatBlock> blocks, String agent) {
  final owners = ownersByMessage(blocks);
  return [
    for (final block in blocks)
      if (owners[block.messageKey]?.contains(agent) ?? false) block,
  ];
}

/// Os agentes da conversa que ganham o indicador no fim dela, onde viria a
/// resposta — subindo, trabalhando, tentando de novo, em segundo plano, e
/// também os que pararam esperando você (terminaram ou perguntam): na Geral,
/// todos; no privado, só o dono dele.
List<ChatParticipantInfo> busyAgents(
  List<ChatParticipantInfo> participants,
  String? room,
) => [
  for (final p in participants)
    if (p.isAgent &&
        (room == null || p.id == room) &&
        busyActivities.contains(p.activity))
      p,
];

const busyActivities = {
  'starting',
  'working',
  'retrying',
  'background',
  'awaiting',
  'waiting',
  'asking',
};

/// A última mensagem de uma conversa, para a linha da lista: quem falou
/// (`null` é você), o texto numa linha e quando.
class ChatPreview {
  const ChatPreview({required this.text, this.author, this.at});

  final String? author;
  final String text;
  final DateTime? at;
}

/// A prévia da conversa: a última fala com texto — a sua ou a de um agente.
/// Passos, código e status não contam: a lista mostra o que foi dito.
ChatPreview? lastPreview(List<ChatBlock> blocks) {
  final when = <String, DateTime?>{};
  for (final block in blocks) {
    when.putIfAbsent(
      block.messageKey,
      () => switch (block) {
        PromptBlock(:final at) => at,
        HeaderBlock(:final at) => at,
        _ => null,
      },
    );
  }
  for (final block in blocks.reversed) {
    final at = when[block.messageKey];
    switch (block) {
      case PromptBlock(:final summary):
        return ChatPreview(text: _line(summary), at: at);
      case ProseBlock(:final from, blocks: final md):
        final text = _line(md.map(_plain).join(' '));
        if (text.isNotEmpty) {
          return ChatPreview(author: from.id, text: text, at: at);
        }
      default:
        break;
    }
  }
  return null;
}

/// O texto de uma linha para citar ("responder", como no mensageiro): o que
/// foi dito nela. Passo, capa, cabeçalho e status não se citam: `null`.
String? quotableText(ChatBlock block) {
  final text = switch (block) {
    PromptBlock(:final text) => text,
    ProseBlock(blocks: final md) => md.map(_plain).join(' '),
    CodeBlock(:final code) => code,
    _ => '',
  };
  final line = _line(text);
  return line.isEmpty ? null : line;
}

String _plain(MdBlock block) => switch (block) {
  MdParagraph(:final spans) ||
  MdHeading(:final spans) ||
  MdBullet(:final spans) ||
  MdNumbered(:final spans) => spans.map((s) => s.plain).join(),
  MdTable(:final header) =>
    header.map((cell) => cell.map((s) => s.plain).join()).join(' · '),
  _ => '',
};

String _line(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();
