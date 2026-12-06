/// Em que pé está o processo ACP de um nó sem terminal.
enum AcpPhase {
  starting,
  ready,
  login,
  exited;

  static AcpPhase fromWire(Object? value) => switch (value) {
    'ready' => ready,
    'login' => login,
    'exited' => exited,
    _ => starting,
  };
}

/// Uma forma de entrar que o agente anunciou (`authMethods` do `initialize`).
class AcpLoginMethod {
  const AcpLoginMethod({
    required this.id,
    required this.name,
    this.description,
  });

  final String id;
  final String name;
  final String? description;

  factory AcpLoginMethod.fromMap(Map<String, Object?> map) => AcpLoginMethod(
    id: map['id']! as String,
    name: map['name'] as String? ?? map['id']! as String,
    description: map['description'] as String?,
  );
}

/// O `acp` do nó sem terminal, como o core o manda em `WorkbenchView.nodes`.
class AcpStatus {
  const AcpStatus({
    this.phase = AcpPhase.starting,
    this.detail,
    this.methods = const [],
  });

  final AcpPhase phase;

  /// O texto do core: o motivo de ter saído, ou o que o login pede.
  final String? detail;
  final List<AcpLoginMethod> methods;

  factory AcpStatus.fromMap(Map<String, Object?>? map) => map == null
      ? const AcpStatus()
      : AcpStatus(
          phase: AcpPhase.fromWire(map['state']),
          detail: map['detail'] as String?,
          methods: [
            for (final m in (map['methods'] as List<Object?>? ?? const []))
              AcpLoginMethod.fromMap(m! as Map<String, Object?>),
          ],
        );
}
