import 'dart:math' as math;

import '../../../../commons/utils/wire.dart';
import '../../../../commons/utils/markdown.dart';
import '../../../../core/domain/entities/message_quote.dart';

/// Um pedaço de uma linha de código, classificado pelo core.
class CodeToken {
  const CodeToken(this.kind, this.text);

  /// `plain`, `keyword`, `type`, `string`, `comment`, `number`, `tag`,
  /// `attribute`.
  final String kind;
  final String text;

  factory CodeToken.fromMap(Map<String, Object?> map) => CodeToken(
    map['kind'] as String? ?? 'plain',
    map['text'] as String? ?? '',
  );
}

/// Quem fala: o usuário não tem `Who`; cada agente tem o id, o endereço de
/// dispatch e, às vezes, o papel.
class ChatWho {
  const ChatWho({
    required this.id,
    required this.address,
    required this.isAgent,
    this.role,
  });

  final String id;
  final String address;
  final bool isAgent;
  final String? role;

  factory ChatWho.fromMap(Map<String, Object?> map) => ChatWho(
    id: map['id']! as String,
    address: map['address']! as String,
    isAgent: map['is_agent'] as bool? ?? false,
    role: map['role'] as String?,
  );
}

/// Um passo que o agente deu: comando, edição, leitura ou envio.
class ChatStep {
  const ChatStep({
    required this.glyph,
    required this.text,
    this.sendTo,
    this.detail,
    this.diff,
    this.output,
    this.isError = false,
    this.path,
    this.write = false,
  });

  /// `$` comando · `±` edição · `→` outra ferramenta · `⇄` egeon send ·
  /// `✻` pensamento.
  final String glyph;
  final String text;
  final String? sendTo;
  final String? detail;
  final List<String>? diff;
  final String? output;
  final bool isError;

  /// O caminho absoluto do arquivo que o passo editou ou leu (decisão 94);
  /// linha antiga não tem.
  final String? path;

  /// A edição reescreveu o arquivo inteiro.
  final bool write;

  static const thinking = '✻';

  bool get isThinking => glyph == thinking;

  bool get hasDiff => diff?.isNotEmpty ?? false;

  /// As linhas a mais e a menos do [diff], contadas como o core conta as do
  /// `GroupBlock.files` (`ChatStep::diff_counts`); nulo sem diff.
  ({int added, int removed})? get diffCounts {
    final lines = diff;
    if (lines == null || lines.isEmpty) return null;
    var added = 0;
    var removed = 0;
    for (final l in lines) {
      if (l.startsWith('+')) added++;
      if (l.startsWith('-')) removed++;
    }
    return (added: added, removed: removed);
  }

  /// Tem mais que o título: comando, saída ou diff.
  bool get isExpandable => detail != null || output != null || hasDiff;

  factory ChatStep.fromMap(Map<String, Object?> map) => ChatStep(
    glyph: map['glyph'] as String? ?? '→',
    text: map['text'] as String? ?? '',
    sendTo: map['send_to'] as String?,
    detail: map['detail'] as String?,
    diff: map['diff'] == null
        ? null
        : [for (final l in map['diff']! as List<Object?>) l! as String],
    output: map['output'] as String?,
    isError: map['is_error'] as bool? ?? false,
    path: map['path'] as String?,
    write: map['write'] as bool? ?? false,
  );
}

/// Um anexo de um prompt, com o arquivo no disco desta máquina.
class ChatAttachment {
  const ChatAttachment({required this.path, required this.kind});

  final String path;

  /// `image`; o que a tela não conhece ela ignora.
  final String kind;

  static const image = 'image';

  factory ChatAttachment.fromMap(Map<String, Object?> map) => ChatAttachment(
    path: map['path'] as String? ?? '',
    kind: map['kind'] as String? ?? '',
  );
}

/// Uma mensagem entre agentes, dentro de um [ConversationBlock] aberto.
class ConversationMessage {
  const ConversationMessage({
    required this.id,
    required this.key,
    required this.from,
    required this.to,
    required this.at,
    required this.text,
    required this.full,
    this.images = 0,
    this.live,
    this.track,
  });

  /// O alvo do "ver mais" no core.
  final String id;

  /// A `messageKey` que ela teria sozinha: é por ela que uma citação a acha.
  final String key;

  /// O id de quem mandou e o de quem recebeu.
  final String from;
  final String to;
  final DateTime at;

  /// Inteiro; o corte é da tela. Ao vivo, pode vir vazio ou pela metade.
  final String text;

  /// Aberta no "ver mais".
  final bool full;
  final int images;

  /// O que quem a escreve faz agora; `null` com a mensagem fechada.
  final ChatLive? live;

  /// O que o agente fez para responder; `null` em prompt e em resposta sem
  /// passo.
  final ConversationTrack? track;

  factory ConversationMessage.fromMap(Map<String, Object?> map) =>
      ConversationMessage(
        id: map['id']! as String,
        key: map['key']! as String,
        from: map['from']! as String,
        to: map['to']! as String,
        at: DateTime.parse(map['at']! as String),
        text: map['text'] as String? ?? '',
        full: map['full'] as bool? ?? false,
        images: map['images'] as int? ?? 0,
        live: map['live'] == null
            ? null
            : ChatLive.fromMap(map['live']! as Map<String, Object?>),
        track: map['track'] == null
            ? null
            : ConversationTrack.fromMap(map['track']! as Map<String, Object?>),
      );
}

/// O rastro de uma resposta da troca: "Pensou e executou 3 comandos" e, aberto
/// (o clique vai ao core por [id]), cada passo.
class ConversationTrack {
  const ConversationTrack({
    required this.id,
    required this.summary,
    required this.open,
    this.steps = const [],
  });

  final String id;
  final String summary;
  final bool open;
  final List<ConversationStep> steps;

  factory ConversationTrack.fromMap(Map<String, Object?> map) =>
      ConversationTrack(
        id: map['id']! as String,
        summary: map['summary'] as String? ?? '',
        open: map['open'] as bool? ?? false,
        steps: [
          for (final s in map['steps'] as List<Object?>? ?? const [])
            ConversationStep.fromMap(s! as Map<String, Object?>),
        ],
      );
}

class ConversationStep {
  const ConversationStep({
    required this.glyph,
    required this.text,
    this.error = false,
  });

  final String glyph;
  final String text;
  final bool error;

  factory ConversationStep.fromMap(Map<String, Object?> map) =>
      ConversationStep(
        glyph: map['glyph'] as String? ?? '',
        text: map['text'] as String? ?? '',
        error: map['error'] as bool? ?? false,
      );
}

/// A mensagem citada por uma resposta.
class ChatQuote {
  const ChatQuote({
    required this.text,
    required this.at,
    required this.targetKey,
    this.authorId,
  });

  /// `null` é o usuário.
  final String? authorId;
  final String text;
  final DateTime at;

  /// A `messageKey` da linha citada: é o alvo da rolagem ao clicar.
  final String targetKey;

  factory ChatQuote.fromMap(Map<String, Object?> map) => ChatQuote(
    authorId: map['author_id'] as String?,
    text: map['text']! as String,
    at: DateTime.parse(map['at']! as String),
    targetKey: map['target_key']! as String,
  );
}

class ChatCost {
  const ChatCost({required this.text, required this.detail});

  final String text;
  final String detail;

  factory ChatCost.fromMap(Map<String, Object?> map) =>
      ChatCost(text: map['text']! as String, detail: map['detail']! as String);
}

/// O que o agente está fazendo agora, na linha de status da bolha ao vivo.
sealed class ChatLive {
  const ChatLive();

  factory ChatLive.fromMap(Map<String, Object?> map) => switch (map['state']) {
    'thinking' => const LiveThinking(),
    'asking' => const LiveAsking(),
    'step' => LiveStep(ChatStep.fromMap(map['step']! as Map<String, Object?>)),
    _ => const LiveWorking(),
  };

  String get label;
}

class LiveWorking extends ChatLive {
  const LiveWorking();

  @override
  String get label => 'trabalhando…';
}

class LiveThinking extends ChatLive {
  const LiveThinking();

  @override
  String get label => 'pensando…';
}

class LiveAsking extends ChatLive {
  const LiveAsking();

  @override
  String get label => 'precisa de você';
}

class LiveStep extends ChatLive {
  const LiveStep(this.step);

  final ChatStep step;

  @override
  String get label => '${step.glyph} ${step.text}';
}

/// Quanto de uma sequência de passos está à vista.
enum GroupLevel {
  summary,
  titles,
  details;

  static GroupLevel fromWire(Object? raw) =>
      values.firstWhere((l) => l.name == raw, orElse: () => GroupLevel.summary);
}

/// Uma linha da thread. A bolha é o conjunto de linhas com a mesma
/// [messageKey]: a primeira arredonda em cima, a última embaixo. O [id] é
/// estável entre montagens e é o alvo de rolagem de uma citação.
sealed class ChatBlock {
  const ChatBlock({
    required this.id,
    required this.messageKey,
    required this.first,
    required this.last,
    required this.depth,
    required this.raw,
  });

  final String id;
  final String messageKey;
  final bool first;
  final bool last;

  /// Um degrau de recuo por nível: o passo de uma capa entra um tab.
  final int depth;

  /// O mapa como veio: o core manda a linha inteira a cada `update`, e é por
  /// ele que se sabe se mudou.
  final Map<String, Object?> raw;

  /// Da conversa privada com o agente: fica fora da Geral (decisão 63).
  bool get private => raw['private'] == true;

  /// Qual balão do turno: depois de trabalhar, o agente volta a falar numa
  /// mensagem nova (decisão 70). Do segundo em diante, sem avatar nem bico.
  int get bubble => raw['bubble'] as int? ?? 0;

  factory ChatBlock.fromMap(Map<String, Object?> map) {
    final id = map['id']! as String;
    final key = map['message_key']! as String;
    final first = map['first'] as bool? ?? false;
    final last = map['last'] as bool? ?? false;
    final depth = map['depth'] as int? ?? 0;
    ChatWho? who(String field) => map[field] is Map<String, Object?>
        ? ChatWho.fromMap(map[field]! as Map<String, Object?>)
        : null;
    final quote = map['quote'] == null
        ? null
        : ChatQuote.fromMap(map['quote']! as Map<String, Object?>);
    switch (map['kind']) {
      case 'prompt':
        return PromptBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          to: who('to')!,
          from: map['from'] is String ? map['from']! as String : null,
          text: map['text']! as String,
          at: DateTime.parse(map['at']! as String),
          quote: quote,
          pending: map['pending'] as bool? ?? false,
          waits: ChatHold.fromWire(map['waits']),
          mention: map['mention'] as bool? ?? false,
          images: map['images'] as int? ?? 0,
          attachments: mapList(map['attachments'], ChatAttachment.fromMap),
          quotes: mapList(map['quotes'], MessageQuote.fromMap),
        );
      case 'header':
        return HeaderBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          at: map['at'] == null ? null : DateTime.parse(map['at']! as String),
          quote: quote,
          to: map['to'] as String?,
          cost: map['cost'] == null
              ? null
              : ChatCost.fromMap(map['cost']! as Map<String, Object?>),
        );
      case 'prose':
        return ProseBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          blocks: mapList(map['blocks'], MdBlock.fromMap),
        );
      case 'code':
        return CodeBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          language: map['language'] as String?,
          code: map['code']! as String,
          lines: map['spans'] == null
              ? null
              : [
                  for (final line in map['spans']! as List<Object?>)
                    mapList(line, CodeToken.fromMap),
                ],
        );
      case 'step':
        return StepBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          step: ChatStep.fromMap(map['step']! as Map<String, Object?>),
          expanded: map['expanded'] as bool? ?? false,
        );
      case 'group':
        return GroupBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          count: map['count']! as int,
          summary: map['summary'] as String? ?? '',
          lastStep: map['last_step'] as String? ?? '',
          level: GroupLevel.fromWire(map['level']),
          files: [
            for (final f in map['files'] as List<Object?>? ?? const [])
              if (f case {'path': final String path})
                (
                  path: path,
                  added: (f['added'] as num?)?.toInt() ?? 0,
                  removed: (f['removed'] as num?)?.toInt() ?? 0,
                ),
          ],
        );
      case 'diff':
        return DiffBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          file: map['file']! as String,
          lines: [for (final l in map['diff']! as List<Object?>) l! as String],
        );
      case 'conversation':
        return ConversationBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          peers: [for (final p in map['peers'] as List<Object?>? ?? []) '$p'],
          count: map['count'] as int? ?? 0,
          summary: map['summary'] as String? ?? '',
          ongoing: map['ongoing'] as bool? ?? false,
          live: map['live'] == null
              ? null
              : ChatLive.fromMap(map['live']! as Map<String, Object?>),
          liveBy: map['live_by'] as String?,
          keys: {for (final k in map['keys'] as List<Object?>? ?? []) '$k'},
          open: map['open'] as bool? ?? false,
          messages: mapList(map['messages'], ConversationMessage.fromMap),
        );
      case 'status':
        return StatusBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          live: ChatLive.fromMap(map['live']! as Map<String, Object?>),
        );
      case 'answer':
        return AnswerBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          to: who('to')!,
          at: DateTime.parse(map['at']! as String),
          refused: map['refused'] as bool? ?? false,
          items: [
            for (final item in (map['items'] as List<Object?>? ?? const []))
              ChatAnswerItem.fromMap(item! as Map<String, Object?>),
          ],
        );
      case 'skill':
        return SkillUseBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
          name: map['name']! as String,
        );
      case 'skills_note':
        return SkillsNoteBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          text: map['text']! as String,
          action: SkillsNoteAction.fromWire(map['action']),
          skills: [for (final s in map['skills'] as List<Object?>? ?? []) '$s'],
          node: map['node'] as String?,
          at: DateTime.parse(map['at']! as String),
        );
      case 'preview':
        return PreviewBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          node: map['node']! as String,
          tab: map['tab']! as String,
          at: DateTime.parse(map['at']! as String),
        );
      case 'typing':
        return TypingBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
          from: who('from')!,
        );
      default:
        return UnknownBlock(
          id: id,
          messageKey: key,
          first: first,
          last: last,
          depth: depth,
          raw: map,
        );
    }
  }
}

/// Uma pergunta do agente e o que você escolheu (`null`: sem resposta).
class ChatAnswerItem {
  const ChatAnswerItem({
    required this.question,
    this.header,
    this.multi = false,
    this.answer,
  });

  final String question;
  final String? header;
  final bool multi;
  final String? answer;

  factory ChatAnswerItem.fromMap(Map<String, Object?> map) => ChatAnswerItem(
    question: map['question']! as String,
    header: map['header'] as String?,
    multi: map['multi'] as bool? ?? false,
    answer: map['answer'] as String?,
  );
}

/// O que você respondeu a uma pergunta do agente: balão seu, no meio do turno
/// dele. [to] é quem perguntou.
class AnswerBlock extends ChatBlock {
  const AnswerBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.to,
    required this.at,
    required this.refused,
    required this.items,
  });

  final ChatWho to;
  final DateTime at;

  /// Você recusou: o agente seguiu sem resposta.
  final bool refused;
  final List<ChatAnswerItem> items;
}

/// O que segura uma mensagem sua onde o texto cairia no lugar errado.
enum ChatHold {
  question('question', 'Espera a pergunta aberta'),
  starting('starting', 'Espera o agente abrir'),
  turn('turn', 'Espera o turno acabar'),
  voice('voice', 'Espera a gravação acabar');

  const ChatHold(this.wire, this.text);

  final String wire;
  final String text;

  static ChatHold? fromWire(Object? raw) =>
      values.where((h) => h.wire == raw).firstOrNull;
}

/// Prompt seu. O que um agente manda a outro vem num [ConversationBlock].
class PromptBlock extends ChatBlock {
  const PromptBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.to,
    required this.text,
    required this.at,
    required this.pending,
    required this.mention,
    this.waits,
    this.from,
    this.quote,
    this.images = 0,
    this.attachments = const [],
    this.quotes = const [],
  });

  final ChatWho to;

  /// O endereço (`bancada/quem`) de quem pediu, quando foi outro agente; nulo é
  /// você. Só chega na conversa de um nó.
  final String? from;
  final String text;
  final DateTime at;
  final ChatQuote? quote;

  /// Saiu agora e o transcript ainda não confirmou.
  final bool pending;

  /// Por que ainda não chegou ao agente; nulo quando nada a segura. Ela sai
  /// sozinha assim que puder.
  final ChatHold? waits;

  /// Mostra `@destinatário` no começo: só quando a mensagem não é contínua.
  final bool mention;

  /// Quantas imagens foram anexadas. O [text] vem sem elas, e vazio quando a
  /// mensagem é só imagem.
  final int images;

  /// Os anexos de que o core sabe o caminho.
  final List<ChatAttachment> attachments;

  /// Os trechos citados (arquivo, revisão da prévia, elemento da página),
  /// que a bolha mostra como chip; o [text] vem só com o que se digitou.
  final List<MessageQuote> quotes;

  List<String> get imagePaths => [
    for (final a in attachments)
      if (a.kind == ChatAttachment.image && a.path.isNotEmpty) a.path,
  ];

  /// Todas as imagens, com ou sem caminho.
  int get imageCount => math.max(images, imagePaths.length);

  /// "imagem" ou "3 imagens"; `null` sem nenhuma.
  static String? labelOfImages(int count) => switch (count) {
    0 => null,
    1 => 'imagem',
    _ => '$count imagens',
  };

  String? get imagesLabel => labelOfImages(imageCount);

  /// O nome de quem pediu (o que vem depois da última `/`), ou nulo.
  String? get fromName {
    final value = from;
    if (value == null || value.isEmpty) return null;
    return value.substring(value.lastIndexOf('/') + 1);
  }

  /// O que a mensagem diz onde só cabe texto: sem ele, as imagens.
  /// A linha da lista de conversas: o texto, senão as imagens, senão os
  /// chips citados (a revisão vai só com eles).
  String get summary => switch ((text, imagesLabel)) {
    (final t, _) when t.isNotEmpty => t,
    (_, final images?) => images,
    _ => [for (final q in quotes) q.chip].join(', '),
  };
}

/// Cabeçalho da resposta: nome, endereço, hora (`null` é "agora"), a citação e
/// o custo do turno.
class HeaderBlock extends ChatBlock {
  const HeaderBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    this.at,
    this.quote,
    this.cost,
    this.to,
  });

  final ChatWho from;

  /// A entrega de quem trabalhou para outro agente: o id de quem a recebe.
  final String? to;
  final DateTime? at;
  final ChatQuote? quote;
  final ChatCost? cost;
}

class ProseBlock extends ChatBlock {
  const ProseBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.blocks,
  });

  final ChatWho from;
  final List<MdBlock> blocks;
}

class CodeBlock extends ChatBlock {
  const CodeBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.code,
    this.language,
    this.lines,
  });

  final ChatWho from;
  final String? language;
  final String code;

  /// O código linha a linha em trechos coloridos; ausente, vale o texto liso.
  final List<List<CodeToken>>? lines;
}

class StepBlock extends ChatBlock {
  const StepBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.step,
    required this.expanded,
  });

  final ChatWho from;
  final ChatStep step;
  final bool expanded;
}

/// Um arquivo editado num trecho de passos: o caminho relativo à raiz e as
/// linhas a mais e a menos.
typedef GroupFile = ({String path, int added, int removed});

/// A capa de uma sequência de passos, recolhida numa linha: "Pensou e executou
/// 3 comandos".
class GroupBlock extends ChatBlock {
  const GroupBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.count,
    required this.summary,
    required this.lastStep,
    required this.level,
    this.files = const [],
  });

  final ChatWho from;
  final int count;

  /// Os arquivos que o trecho editou (`±`), relativos à raiz da bancada e
  /// somados por arquivo, na ordem do primeiro toque (decisão 94).
  final List<GroupFile> files;

  /// O que o trecho fez, por tipo, pronto do core.
  final String summary;
  final String lastStep;
  final GroupLevel level;
}

class DiffBlock extends ChatBlock {
  const DiffBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.file,
    required this.lines,
  });

  final ChatWho from;
  final String file;
  final List<String> lines;
}

/// A conversa entre agentes, recolhida numa linha como um trecho de passos:
/// "conversa com revisor · 7 mensagens". Aberta, traz as [messages]. Mora no
/// balão de quem a puxou ou, sem ele na thread, num balão próprio
/// ([ownBubble]).
class ConversationBlock extends ChatBlock {
  const ConversationBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.peers,
    required this.count,
    required this.summary,
    required this.ongoing,
    required this.open,
    required this.keys,
    required this.messages,
    this.live,
    this.liveBy,
  });

  /// Quem puxou a conversa.
  final ChatWho from;

  /// Os ids dos outros, na ordem em que entraram.
  final List<String> peers;
  final int count;

  /// A linha fechada, pronta do core.
  final String summary;

  /// Alguém da troca ainda não entregou.
  final bool ongoing;

  /// O que o agente ao vivo da troca faz agora, e o id dele.
  final ChatLive? live;
  final String? liveBy;

  /// As `messageKey` das mensagens de dentro, abertas ou não.
  final Set<String> keys;
  final bool open;

  /// Vazio com a conversa fechada.
  final List<ConversationMessage> messages;

  bool get ownBubble => messageKey == id;
}

/// A linha de status no fim da bolha ao vivo.
class StatusBlock extends ChatBlock {
  const StatusBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.live,
  });

  final ChatWho from;
  final ChatLive live;
}

/// O agente trabalha e ainda não gravou nada.
class TypingBlock extends ChatBlock {
  const TypingBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
  });

  final ChatWho from;
}

/// O agente usou uma skill no turno: um passo próprio, fora da capa que
/// recolhe os outros (decisão 93).
class SkillUseBlock extends ChatBlock {
  const SkillUseBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.from,
    required this.name,
  });

  final ChatWho from;
  final String name;
}

enum SkillsNoteAction {
  added,
  removed,
  on,
  off;

  static SkillsNoteAction fromWire(Object? raw) =>
      values.firstWhere((a) => a.name == raw, orElse: () => added);
}

/// Uma mudança de skills na conversa, numa linha discreta com o texto pronto
/// do core: "você adicionou X a codex · vale na próxima mensagem dele".
class SkillsNoteBlock extends ChatBlock {
  const SkillsNoteBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.text,
    required this.action,
    required this.skills,
    required this.at,
    this.node,
  });

  final String text;
  final SkillsNoteAction action;
  final List<String> skills;

  /// Ausente: a bancada inteira.
  final String? node;
  final DateTime at;
}

/// O agente abriu algo na prévia (decisão 152): um aviso depois do turno dele,
/// que leva à aba [tab], como a janela de prévia a guarda.
class PreviewBlock extends ChatBlock {
  const PreviewBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
    required this.node,
    required this.tab,
    required this.at,
  });

  final String node;
  final String tab;
  final DateTime at;
}

/// Uma linha de tipo que esta versão não conhece: o celular pode ser mais velho
/// que o computador. Ela só guarda o lugar, porque o próximo diff conta com ela
/// na lista; nenhuma tela a desenha.
class UnknownBlock extends ChatBlock {
  const UnknownBlock({
    required super.id,
    required super.messageKey,
    required super.first,
    required super.last,
    required super.depth,
    required super.raw,
  });
}
