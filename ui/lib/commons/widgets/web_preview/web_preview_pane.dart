import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_preview.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import '../../utils/app_shortcut.dart';
import '../../utils/time_ago.dart';
import '../address_field.dart';
import '../eg/button.dart';
import '../eg/eg_icon.dart';
import '../eg/icon_button.dart';
import '../eg/popover.dart';
import '../eg/pressable.dart';
import '../eg/tool_button.dart';
import '../web_surface.dart';
import 'web_page.dart';
import 'web_preview_controller.dart';

export 'web_page.dart';
export 'web_preview_controller.dart';

/// Um botão da barra do elemento escolhido. Depois dele, a escolha fecha.
class WebPickAction {
  const WebPickAction({
    required this.label,
    required this.onPressed,
    this.kind = ButtonKind.secondary,
    this.key,
  });

  final String label;
  final VoidCallback onPressed;
  final ButtonKind kind;
  final Key? key;
}

/// A prévia web (decisão 98, artboard PreviewWeb): a barra (voltar,
/// recarregar, endereço, largura, escolher elemento), a página nativa na
/// largura escolhida e o pé com o console e a última recarga. A página e o
/// que ela conta vêm do [controller]; quem monta diz o que o endereço mostra
/// e o que fazer com o elemento escolhido.
class WebPreviewPane extends StatefulWidget {
  const WebPreviewPane({
    required this.controller,
    this.address,
    this.file = false,
    this.addressHint,
    this.autofocus = false,
    this.onNavigate,
    this.trailing,
    this.pickActions,
    this.onPick,
    this.onConsole,
    super.key,
  });

  final WebPreviewController controller;

  /// O que o campo mostra; nulo, onde a página está.
  final String? address;

  /// O endereço é um arquivo: o campo é só leitura, com o ícone de arquivo.
  final bool file;

  /// O texto apagado à direita do endereço ("recarrega quando…").
  final String? addressHint;
  final bool autofocus;

  /// O endereço digitado, já como url, antes de a página ir até ele.
  final ValueChanged<String>? onNavigate;

  /// Mais um botão, no fim da barra.
  final Widget? trailing;

  /// Os botões da barra do elemento escolhido.
  final List<WebPickAction> Function(PickedElement element)? pickActions;

  /// Um elemento acaba de ser escolhido.
  final ValueChanged<PickedElement>? onPick;

  /// Um aviso ou erro novo no console da página.
  final ValueChanged<ConsoleEntry>? onConsole;

  @override
  State<WebPreviewPane> createState() => _WebPreviewPaneState();
}

class _WebPreviewPaneState extends State<WebPreviewPane> {
  var _width = WebWidth.desktop;
  PickedElement? _picked;
  StreamSubscription<ConsoleEntry>? _entries;

  @override
  void initState() {
    super.initState();
    _listen(widget.controller);
  }

  @override
  void didUpdateWidget(WebPreviewPane old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      unawaited(_entries?.cancel());
      _listen(widget.controller);
    }
  }

  void _listen(WebPreviewController controller) {
    controller.addListener(_changed);
    _entries = controller.entries.listen((e) => widget.onConsole?.call(e));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    unawaited(_entries?.cancel());
    super.dispose();
  }

  void _changed() {
    if (widget.controller.value.pick case WebPickChosen(
      :final element,
    ) when !identical(element, _picked)) {
      _picked = element;
      widget.onPick?.call(element);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return CallbackShortcuts(
      bindings: {
        appActivator(LogicalKeyboardKey.keyR): () =>
            unawaited(controller.reload()),
      },
      child: Focus(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final value = controller.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WebBar(
                  pane: widget,
                  value: value,
                  width: _width,
                  onWidth: (w) => setState(() => _width = w),
                ),
                if (value.pick case WebPickChosen(:final element))
                  _PickedBar(
                    element: element,
                    actions: widget.pickActions?.call(element) ?? const [],
                    onDone: () => unawaited(controller.cancelPick()),
                  ),
                Expanded(
                  child: _Frame(surface: controller.surface, width: _width),
                ),
                _WebFoot(value: value),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WebBar extends StatelessWidget {
  const _WebBar({
    required this.pane,
    required this.value,
    required this.width,
    required this.onWidth,
  });

  final WebPreviewPane pane;
  final WebPreviewValue value;
  final WebWidth width;
  final ValueChanged<WebWidth> onWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final controller = pane.controller;
    final page = value.page;
    return Container(
      height: EgeonPreviewSize.webBar,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s1,
        children: [
          IconButton(
            key: const ValueKey('web-back'),
            icon: EgIcons.chevronLeft,
            tooltip: 'Voltar',
            compact: true,
            onPressed: page?.canGoBack ?? false
                ? () => unawaited(controller.back())
                : null,
          ),
          IconButton(
            key: const ValueKey('web-reload'),
            icon: EgIcons.refresh,
            tooltip: 'Recarregar',
            shortcut: appShortcutLabel('R'),
            compact: true,
            onPressed: () => unawaited(controller.reload()),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: AddressField(
                key: const ValueKey('web-address'),
                address: pane.address ?? value.shownUrl,
                readOnly: pane.file,
                icon: pane.file ? EgIcons.file : EgIcons.globe,
                loading: page?.loading ?? false,
                placeholder: 'localhost:5173',
                autofocus: pane.autofocus,
                suffix: pane.addressHint,
                onSubmit: (typed) {
                  if (pane.file) return;
                  final target = normalizeUrl(typed);
                  if (target == null) return;
                  pane.onNavigate?.call(target);
                  unawaited(controller.go(target));
                },
              ),
            ),
          ),
          for (final (w, icon) in [
            (WebWidth.desktop, EgIcons.desktop),
            (WebWidth.tablet, EgIcons.tablet),
            (WebWidth.phone, EgIcons.phone),
          ])
            ToolButton(
              key: ValueKey('web-width-${w.name}'),
              icon: icon,
              tooltip: w.label,
              selected: width == w,
              onPressed: () => onWidth(w),
            ),
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: EgeonSpace.s1),
            color: c.line,
          ),
          ToolButton(
            key: const ValueKey('web-pick'),
            icon: EgIcons.crosshair,
            tooltip: 'Escolher elemento',
            selected: value.pick is! WebPickOff,
            onPressed: () => unawaited(controller.togglePick()),
          ),
          ?pane.trailing,
        ],
      ),
    );
  }
}

/// O elemento escolhido: `div.free-shipping · Banner.tsx:12` e o que fazer
/// com ele.
class _PickedBar extends StatelessWidget {
  const _PickedBar({
    required this.element,
    required this.actions,
    required this.onDone,
  });

  final PickedElement element;
  final List<WebPickAction> actions;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      key: const ValueKey('web-picked'),
      height: EgeonPreviewSize.webBar,
      padding: const EdgeInsets.only(left: EgeonSpace.s4, right: 10),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s2,
        children: [
          EgIcon(EgIcons.crosshair, size: EgIconSize.sm, color: c.pickLabel),
          Flexible(
            child: Text(
              element.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
            ),
          ),
          const Spacer(),
          for (final action in actions)
            Button(
              key: action.key,
              label: action.label,
              kind: action.kind,
              size: ButtonSize.sm,
              onPressed: () {
                action.onPressed();
                onDone();
              },
            ),
          IconButton(
            key: const ValueKey('web-picked-close'),
            icon: EgIcons.x,
            tooltip: 'Fechar',
            compact: true,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

/// A página na largura escolhida, centrada no fundo do painel.
class _Frame extends StatelessWidget {
  const _Frame({required this.surface, required this.width});

  /// Nula até quem monta a prévia entregar a página.
  final WebSurfaceController? surface;
  final WebWidth width;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final surface = this.surface;
    if (surface == null) return ColoredBox(color: c.graphite);
    return ColoredBox(
      color: c.graphite,
      child: Padding(
        padding: const EdgeInsets.all(EgeonSpace.s3),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            key: const ValueKey('web-frame'),
            constraints: BoxConstraints(
              maxWidth: width.pixels ?? double.infinity,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                EgeonPreviewSize.webFrameRadius,
              ),
              child: WebSurface(controller: surface, live: true),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Console 1 aviso 0 erros" (clicar abre a lista) e "recarregado há 4 s ·
/// Banner.tsx".
class _WebFoot extends StatefulWidget {
  const _WebFoot({required this.value});

  final WebPreviewValue value;

  @override
  State<_WebFoot> createState() => _WebFootState();
}

class _WebFootState extends State<_WebFoot> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_WebFoot old) {
    super.didUpdateWidget(old);
    _follow();
  }

  /// "há N s" anda sozinho, mas só enquanto há recarga a contar.
  void _follow() {
    if (widget.value.reloaded == null) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _console(BuildContext anchor) {
    final box = anchor.findRenderObject()! as RenderBox;
    final entries = widget.value.console;
    showPopover(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: 520,
      padding: const EdgeInsets.all(EgeonSpace.s2),
      builder: (context, _) => _ConsoleList(entries: entries),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.value;
    final style = EgeonType.monoMeta.copyWith(color: c.textSecondary);
    final warnings = state.warnings;
    final errors = state.errors;
    final reloaded = state.reloaded;
    return Container(
      height: EgeonPreviewSize.webFoot,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          Builder(
            builder: (anchor) => Pressable(
              key: const ValueKey('web-console'),
              onPressed: state.console.isEmpty ? null : () => _console(anchor),
              builder: (context, s) => Row(
                spacing: EgeonSpace.s3,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      EgIcon(
                        EgIcons.chevronRight,
                        size: EgIconSize.xs,
                        color: c.textMuted,
                      ),
                      Text(
                        'Console',
                        style: style.copyWith(
                          color: s.hovered ? c.textPrimary : null,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    warnings == 1 ? '1 aviso' : '$warnings avisos',
                    style: style.copyWith(
                      color: warnings > 0 ? c.attention : c.textMuted,
                    ),
                  ),
                  Text(
                    errors == 1 ? '1 erro' : '$errors erros',
                    style: style.copyWith(
                      color: errors > 0 ? c.danger : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (reloaded != null)
            Text(
              [
                'recarregado ${_ago(reloaded.at)}',
                ?reloaded.file?.split('/').last,
              ].join(' · '),
              key: const ValueKey('web-reloaded'),
              style: style.copyWith(color: c.textMuted),
            ),
        ],
      ),
    );
  }

  static String _ago(DateTime at) {
    final seconds = DateTime.now().difference(at).inSeconds;
    return seconds < 60 ? 'há ${seconds.clamp(0, 59)} s' : timeAgo(at);
  }
}

class _ConsoleList extends StatelessWidget {
  const _ConsoleList({required this.entries});

  final List<ConsoleEntry> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final e in entries.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s2,
                vertical: 6,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: EgeonSpace.s2,
                children: [
                  Text(
                    e.level == ConsoleLevel.error ? 'erro' : 'aviso',
                    style: EgeonType.monoMeta.copyWith(
                      color: e.level == ConsoleLevel.error
                          ? c.danger
                          : c.attention,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      e.text,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
