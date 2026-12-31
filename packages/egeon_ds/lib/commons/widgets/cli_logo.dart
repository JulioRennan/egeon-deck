import 'package:flutter/widgets.dart';

/// O logo de um CLI de agente, pela chave dele no core. CLI sem logo no app (o
/// OpenCode, um perfil seu) não desenha nada: ver [cliHasLogo].
class CliLogo extends StatelessWidget {
  const CliLogo(this.cli, {this.size = 14, super.key});

  final String cli;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/cli/$cli.png',
    package: 'egeon_ds',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    excludeFromSemantics: true,
  );
}

const _logos = {'claude', 'codex', 'antigravity'};

bool cliHasLogo(String? cli) => _logos.contains(cli);
