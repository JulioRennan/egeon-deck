import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/menu.dart';

/// A conversa por voz aberta com um agente desta bancada, que é de outra
/// feature: quem monta as peças é a home, o chat só lhes dá o lugar.
class ChatTalk {
  const ChatTalk({
    required this.agent,
    required this.stage,
    required this.controls,
    required this.menu,
  });

  final String agent;

  /// A esfera, em cima da barra de mensagem.
  final Widget stage;

  /// O mudo e o encerrar, na ponta da barra.
  final List<Widget> controls;

  /// As vozes, no menu do "+".
  final List<MenuItem> Function() menu;
}
