import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/address_field.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tool_button.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/files_cubit.dart';
import '../cubit/web_preview_cubit.dart';
import '../cubit/web_width_cubit.dart';
import 'file_time.dart';

/// A prévia web de uma aba (decisão 98, artboard PreviewWeb): a barra
/// (voltar, recarregar, endereço, largura, escolher elemento), a página
/// nativa na largura escolhida e o pé com o console e a última recarga.
class WebPreview extends StatelessWidget {
  const WebPreview({required this.tab, super.key});

  /// A aba (o endereço com que ela abriu).
  final String tab;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WebPreviewCubit>();
    return CallbackShortcuts(
      bindings: {
        appActivator(LogicalKeyboardKey.keyR): () => unawaited(cubit.reload()),
      },
      child: Focus(
        child: BlocBuilder<WebPreviewCubit, WebPreviewState>(
          builder: (context, state) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WebBar(tab: tab, state: state),
              if (state case WebPicked(:final element))
                _PickedBar(element: element, agent: state.agent),
              Expanded(child: _Frame(controller: cubit.controller)),
              _WebFoot(state: state),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebBar extends StatelessWidget {
  const _WebBar({required this.tab, required this.state});

  final String tab;
  final WebPreviewState state;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<WebPreviewCubit>();
    final width = context.watch<WebWidthCubit>();
    final page = state.page;
    final agent = state.agent;
    final file = cubit.file;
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
                ? () => unawaited(cubit.back())
                : null,
          ),
          IconButton(
            key: const ValueKey('web-reload'),
            icon: EgIcons.refresh,
            tooltip: 'Recarregar',
            shortcut: appShortcutLabel('R'),
            compact: true,
            onPressed: () => unawaited(cubit.reload()),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: AddressField(
                key: const ValueKey('web-address'),
                address: file ?? state.shownUrl,
                readOnly: file != null,
                icon: file == null ? EgIcons.globe : EgIcons.file,
                loading: page?.loading ?? false,
                placeholder: 'localhost:5173',
                autofocus: tab == EditorTab.blankWeb,
                suffix: switch ((file, agent)) {
                  (_?, _) => 'recarrega quando a bancada muda',
                  (null, null) => 'recarrega quando um agente salva',
                  (null, final agent?) => 'recarrega quando $agent salva',
                },
                onSubmit: (typed) {
                  if (file != null) return;
                  final target = normalizeUrl(typed);
                  if (target == null) return;
                  // A aba passa a ser o endereço novo: reabre nele.
                  context.read<FilesCubit>().retab(tab, target);
                  unawaited(cubit.go(target));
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
              selected: width.state == w,
              onPressed: () => width.pick(w),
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
            selected: state is! WebBrowsing,
            onPressed: () => unawaited(cubit.togglePick()),
          ),
        ],
      ),
    );
  }
}

/// O elemento escolhido: `div.free-shipping · Banner.tsx:12` e o que fazer
/// com ele.
class _PickedBar extends StatelessWidget {
  const _PickedBar({required this.element, required this.agent});

  final PickedElement element;
  final String? agent;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final cubit = context.read<WebPreviewCubit>();
    final file = element.file;
    final agent = this.agent;
    void done() => unawaited(cubit.cancelPick());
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
          EgIcon(EgIcons.crosshair, size: 14, color: c.pickLabel),
          Flexible(
            child: Text(
              element.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
            ),
          ),
          const Spacer(),
          Button(
            key: const ValueKey('web-cite'),
            label: 'Citar no composer',
            size: ButtonSize.sm,
            onPressed: () {
              files.cite(element.quote);
              done();
            },
          ),
          if (agent != null)
            Button(
              key: const ValueKey('web-send'),
              label: 'Mandar para $agent',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () {
                files.sendTo(agent, element.quote);
                done();
              },
            ),
          if (file != null)
            Button(
              key: const ValueKey('web-open-file'),
              label: 'Abrir ${file.split('/').last}',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () {
                files.open(file, beside: true);
                if (element.line case final line?) files.reveal(file, line);
                done();
              },
            ),
          IconButton(
            key: const ValueKey('web-picked-close'),
            icon: EgIcons.x,
            tooltip: 'Fechar',
            compact: true,
            onPressed: done,
          ),
        ],
      ),
    );
  }
}

/// A página na largura escolhida, centrada no fundo do painel.
class _Frame extends StatelessWidget {
  const _Frame({required this.controller});

  /// Nula até o primeiro quadro da bancada trazer o perfil.
  final WebSurfaceController? controller;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final width = context.watch<WebWidthCubit>().state.pixels;
    final controller = this.controller;
    if (controller == null) return ColoredBox(color: c.graphite);
    return ColoredBox(
      color: c.graphite,
      child: Padding(
        padding: const EdgeInsets.all(EgeonSpace.s3),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            key: const ValueKey('web-frame'),
            constraints: BoxConstraints(maxWidth: width ?? double.infinity),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                EgeonPreviewSize.webFrameRadius,
              ),
              child: WebSurface(controller: controller, live: true),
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
  const _WebFoot({required this.state});

  final WebPreviewState state;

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
    if (widget.state.reloaded == null) {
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
    final entries = widget.state.console;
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
    final state = widget.state;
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
                        size: 12,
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

/// A aba web onde ainda não há página nativa (Windows, Linux): diz isso e
/// leva ao navegador. [url] nula espera o endereço (o `.html` servido pelo
/// core); [label] é o que a aba mostra (o caminho do `.html`), e [failure] a
/// recusa do core.
class WebUnavailable extends StatelessWidget {
  const WebUnavailable({this.url, this.label, this.failure, super.key});

  final String? url;
  final String? label;
  final String? failure;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          EgIcon(EgIcons.globe, size: 20, color: c.textMuted),
          Text(
            'A prévia web ainda é só do macOS',
            style: EgeonType.small.copyWith(color: c.textPrimary),
          ),
          Text(
            label ?? EditorTab.webTitle(url ?? ''),
            style: EgeonType.monoMeta.copyWith(color: c.textSecondary),
          ),
          if (failure case final failure?)
            Text(failure, style: EgeonType.small.copyWith(color: c.danger)),
          Button(
            key: const ValueKey('web-open-browser'),
            label: 'Abrir no navegador',
            size: ButtonSize.sm,
            onPressed: switch (url) {
              final url? => () => unawaited(
                context.read<FilesCubit>().openInBrowser(url),
              ),
              null => null,
            },
          ),
        ],
      ),
    );
  }
}
