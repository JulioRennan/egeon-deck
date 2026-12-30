/// Uma pergunta do AskUserQuestion, que passa pela mesma bandeja.
class PermissionQuestion {
  const PermissionQuestion({
    required this.question,
    required this.options,
    this.details = const [],
    this.header,
    this.multiSelect = false,
  });

  final String question;
  final String? header;
  final List<String> options;

  /// O que o agente explicou de cada opção, na ordem delas; vazia se nada.
  final List<String> details;

  String? detailOf(int option) => switch (details.elementAtOrNull(option)) {
    null || '' => null,
    final detail => detail,
  };
  final bool multiSelect;

  factory PermissionQuestion.fromMap(Map<String, Object?> map) =>
      PermissionQuestion(
        question: map['question']! as String,
        header: map['header'] as String?,
        options: [
          for (final o in (map['options'] as List<Object?>? ?? const []))
            o is Map<String, Object?> ? o['label']! as String : o! as String,
        ],
        details: [
          for (final d in (map['details'] as List<Object?>? ?? const []))
            d! as String,
        ],
        multiSelect: map['multi_select'] as bool? ?? false,
      );
}

/// O pedido de permissão em aberto: o agente quer usar uma ferramenta, ou faz
/// perguntas.
class PermissionRequest {
  const PermissionRequest({
    required this.id,
    required this.tool,
    this.summary = '',
    this.detail,
    this.canAlwaysAllow = false,
    this.questions = const [],
    this.agent,
    this.address,
    this.openedAt,
  });

  final String id;
  final String tool;

  /// Uma linha: o comando, o arquivo, a URL — o que se aprova.
  final String summary;

  /// A descrição que o próprio agente deu, quando deu.
  final String? detail;

  /// O CLI sugeriu regras para o "sempre".
  final bool canAlwaysAllow;
  final List<PermissionQuestion> questions;

  /// Quem pediu (id do agente), se o core disser.
  final String? agent;

  /// O endereço de quem pediu (`bancada/id`), como o `GET /permissions`.
  final String? address;

  /// Desde quando espera.
  final DateTime? openedAt;

  /// O id de quem pediu: o core manda um ou outro.
  String? get who => agent ?? address?.split('/').last;

  /// Pergunta, e não permissão de ferramenta.
  bool get isQuestion => questions.isNotEmpty;

  factory PermissionRequest.fromMap(Map<String, Object?> map) =>
      PermissionRequest(
        id: map['id']! as String,
        tool: map['tool'] as String? ?? '',
        summary: map['summary'] as String? ?? '',
        detail: map['detail'] as String?,
        canAlwaysAllow: map['always'] as bool? ?? false,
        questions: [
          for (final q in (map['questions'] as List<Object?>? ?? const []))
            PermissionQuestion.fromMap(q! as Map<String, Object?>),
        ],
        agent: (map['agent'] ?? map['node']) as String?,
        address: map['address'] as String?,
        openedAt: switch (map['opened_at']) {
          final num seconds => DateTime.fromMillisecondsSinceEpoch(
            seconds.toInt() * 1000,
            isUtc: true,
          ),
          _ => null,
        },
      );
}
