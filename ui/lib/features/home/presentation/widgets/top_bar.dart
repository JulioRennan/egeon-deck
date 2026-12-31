import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/typed_text.dart';
import '../../../../core/adapters/window_chrome.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// A faixa de cima da janela (44, o `size.titlebar`, decisão 102): os
/// semáforos, o botão de dividir a janela (⌥⌘\), os ícones dos painéis e a
/// trilha `projeto / bancada ⌄` com o nome na cor dela, e o consumo à
/// direita. Na janela dividida vira o cabeçalho de 36, só com os semáforos,
/// o dividir e "N bancadas lado a lado": o resto desce para a barra de cada
/// divisão. Arrasta a janela pela parte vazia e maximiza com duplo clique. No
/// macOS deixa o recuo dos semáforos à esquerda; o runner centra os semáforos
/// em 44 (`MainFlutterWindow.titlebarHeight`).
class TopBar extends StatelessWidget {
  const TopBar({
    required this.bench,
    required this.chrome,
    required this.onPickBench,
    this.projectName,
    this.presence,
    this.trailing,
    this.panels,
    this.splitCount = 1,
    this.onSplit,
    this.splitBlocked,
    super.key,
  });

  final Workbench? bench;
  final String? projectName;
  final WindowChrome chrome;

  /// Clicar na trilha: abre a paleta "Ir para…".
  final VoidCallback onPickBench;

  /// O celular conectado, antes do consumo; vale também na janela dividida.
  final Widget? presence;

  /// O canto direito (a pastilha de consumo).
  final Widget? trailing;

  /// Os ícones dos painéis da bancada; ausente na janela dividida.
  final Widget? panels;

  /// Quantas bancadas lado a lado; mais de uma é a janela dividida.
  final int splitCount;

  /// Divide a janela com mais uma bancada; nulo, sem outra bancada.
  final VoidCallback? onSplit;

  /// Por que não divide mais (a janela não comporta): o botão fica apagado
  /// com o motivo na dica.
  final String? splitBlocked;

  static const height = EgeonSize.titlebar;

  /// A faixa da janela dividida.
  static const splitHeight = 36.0;

  /// O espaço dos três semáforos do macOS até o primeiro botão: 24 de margem (a
  /// linha da borda do trilho, onde o runner põe o primeiro), os três botões
  /// do sistema (14 cada, passo 23: ~59,5) e 18 de respiro, como na v3. O
  /// número é o do macOS de hoje; o runner mantém só o início em 24.
  static const trafficLights = 102.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = this.bench;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final drag = _DragZone(chrome);
    final split = splitCount > 1;
    return SizedBox(
      height: split ? splitHeight : height,
      child: Padding(
        padding: const EdgeInsets.only(right: EgeonSpace.s4),
        child: Row(
          children: [
            // À esquerda, o lugar dos semáforos (macOS) também arrasta.
            SizedBox(width: mac ? trafficLights : EgeonSpace.s4, child: drag),
            IconButton(
              key: const ValueKey('split-window'),
              icon: EgIcons.split,
              tooltip: splitBlocked ?? 'Dividir a janela com outra bancada',
              shortcut: splitBlocked == null
                  ? appShortcutLabel('\\', alt: true)
                  : null,
              onPressed: splitBlocked == null ? onSplit : null,
            ),
            if (split) ...[
              const SizedBox(width: EgeonSpace.s2),
              Text(
                '$splitCount bancadas lado a lado',
                style: EgeonType.caption.copyWith(color: c.textSecondary),
              ),
              Expanded(child: drag),
            ] else ...[
              if (panels != null) ...[
                const SizedBox(width: EgeonSpace.s2),
                panels!,
              ],
              if (bench != null)
                SizedBox(
                  width: 1 + 2 * 14,
                  height: 18,
                  child: Center(
                    child: SizedBox(
                      width: 1,
                      height: 18,
                      child: ColoredBox(color: c.line),
                    ),
                  ),
                ),
              // A parte vazia da faixa arrasta a janela e maximiza no duplo
              // clique. A trilha mora no mesmo espaço, por cima: num
              // `Flexible` ao lado do vazio, ela ficava com metade da sobra e
              // o resto virava um buraco antes do consumo.
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: drag),
                    if (bench != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Breadcrumb(
                          projectName: projectName,
                          benchId: bench.id,
                          benchName: bench.name,
                          autoName: bench.autoName,
                          colorName: bench.color,
                          onPressed: onPickBench,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            ?presence,
            if (!split) ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A parte vazia da faixa: arrasta a janela e, no duplo clique, maximiza. Fica
/// só nos vazios, para o duplo-clique não atrasar o clique dos botões.
class _DragZone extends StatelessWidget {
  const _DragZone(this.chrome);

  final WindowChrome chrome;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onPanStart: (_) => chrome.startDrag(),
    onDoubleTap: chrome.toggleZoom,
    child: const SizedBox.expand(),
  );
}

/// A trilha `projeto / bancada ▾` (o `.ttl` da v3): 32 de altura, respiro de 8,
/// 14/20 w500, vão de 8 entre projeto, `/`, bancada e seta. O projeto em
/// `textSecondary`, a barra em `textDisabled`, o nome em 600 na cor dela.
class Breadcrumb extends StatelessWidget {
  const Breadcrumb({
    required this.benchName,
    required this.onPressed,
    this.benchId,
    this.autoName = false,
    this.projectName,
    this.colorName,
    super.key,
  });

  final String? projectName;
  final String? benchId;
  final String benchName;

  /// O nome é automático: quando muda, se escreve na tela.
  final bool autoName;
  final String? colorName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.label.copyWith(decoration: TextDecoration.none);
    const gap = SizedBox(width: EgeonSpace.s2);
    return Pressable(
      onPressed: onPressed,
      semanticLabel:
          'Projeto ${projectName ?? 'sem projeto'}, bancada $benchName. Ir para outra bancada',
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          color: s.pressed
              ? c.steelActive
              : s.hovered
              ? c.steel
              : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          // A borda existe sempre (transparente em repouso): o foco só a
          // recolore e engrossa, sem deslocar o conteúdo.
          border: Border.all(
            color: s.focused ? c.accent : EgeonColors.clear,
            width: EgeonBorder.focus,
          ),
        ),
        child: SizedBox(
          height: EgeonSize.controlSm + 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (projectName != null) ...[
                  Flexible(
                    flex: 0,
                    child: Text(
                      projectName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(
                        color: s.hovered ? c.textPrimary : c.textSecondary,
                      ),
                    ),
                  ),
                  gap,
                  Text('/', style: style.copyWith(color: c.textDisabled)),
                  gap,
                ],
                Flexible(
                  child: TypedText(
                    benchName,
                    key: ValueKey(benchId),
                    typing: autoName,
                    style: style.copyWith(
                      fontWeight: FontWeight.w600,
                      color: BenchIdentity.of(colorName).color(c),
                    ),
                  ),
                ),
                gap,
                EgIcon(
                  EgIcons.chevronDown,
                  size: EgIconSize.xs,
                  color: c.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
