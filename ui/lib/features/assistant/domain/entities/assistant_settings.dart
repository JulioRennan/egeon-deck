/// Quem responde pelo Egeon nas tarefas miúdas, como dar nome à bancada.
class AssistantChoice {
  const AssistantChoice({required this.agent, this.config, this.model});

  /// A chave do CLI no `agents.json`.
  final String agent;

  /// A pasta de config (a conta); nula, a padrão do CLI.
  final String? config;

  /// Nulo, o modelo padrão da conta.
  final String? model;

  Map<String, Object?> toMap() => {
    'agent': agent,
    'config': ?config,
    'model': ?model,
  };
}

class AssistantConfig {
  const AssistantConfig({required this.path, required this.label});

  factory AssistantConfig.fromMap(Map<String, Object?> map) => AssistantConfig(
    path: map['path']! as String,
    label: map['label']! as String,
  );

  final String path;
  final String label;
}

/// Um CLI que sabe responder sem terminal, e o que ele oferece.
class AssistantCli {
  const AssistantCli({
    required this.agent,
    required this.name,
    this.configs = const [],
    this.models = const [],
    this.lightModel,
  });

  factory AssistantCli.fromMap(Map<String, Object?> map) => AssistantCli(
    agent: map['agent']! as String,
    name: map['name']! as String,
    configs: [
      for (final raw in map['configs'] as List<Object?>? ?? const [])
        AssistantConfig.fromMap(raw! as Map<String, Object?>),
    ],
    models: [
      for (final raw in map['models'] as List<Object?>? ?? const [])
        raw! as String,
    ],
    lightModel: map['light_model'] as String?,
  );

  final String agent;
  final String name;

  /// As contas além da padrão.
  final List<AssistantConfig> configs;
  final List<String> models;

  /// O modelo barato deste CLI, sugerido ao trocar para ele.
  final String? lightModel;
}

/// A escolha em vigor e as opções, como o core Rust as monta.
class AssistantSettings {
  const AssistantSettings({required this.clis, this.choice});

  factory AssistantSettings.fromMap(Map<String, Object?> map) =>
      AssistantSettings(
        choice: switch (map['agent']) {
          final String agent => AssistantChoice(
            agent: agent,
            config: map['config'] as String?,
            model: map['model'] as String?,
          ),
          _ => null,
        },
        clis: [
          for (final raw in map['clis'] as List<Object?>? ?? const [])
            AssistantCli.fromMap(raw! as Map<String, Object?>),
        ],
      );

  /// Ausente quando nenhum CLI sabe responder.
  final AssistantChoice? choice;
  final List<AssistantCli> clis;
}
