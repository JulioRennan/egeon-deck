import 'dart:async';

import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/features/preview/domain/entities/preview_source.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/web_preview/picked_quote.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_page.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_preview_controller.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_preview.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/rising_panel.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../cubit/page_cubit.dart';
import 'byline.dart';
import 'console_sheet.dart';

/// Leva o elemento escolhido ao campo da conversa; com [to], para esse agente.
typedef Cite = void Function(MessageQuote quote, {String? to});

/// Quem responde pela página: o rosto, o nome e o que dizer dela.
typedef PageOwner = ({Widget face, String name, String says});

/// A página da aba: em cima, quem mexe nela e o que fazer com ela; embaixo, o
/// elemento escolhido ou o que o console disse.
class WebPageView extends StatefulWidget {
  const WebPageView({
    required this.opener,
    required this.onCite,
    required this.full,
    required this.onFull,
    this.owner,
    super.key,
  });

  final String? opener;

  /// No lugar do agente que a abriu: é para ele que vai o que se escolhe.
  final PageOwner? owner;
  final Cite onCite;
  final bool full;
  final VoidCallback onFull;

  @override
  State<WebPageView> createState() => _WebPageViewState();
}

class _WebPageViewState extends State<WebPageView> {
  late final _page = context.read<PageCubit>();

  @override
  void initState() {
    super.initState();
    _page.look(on: true);
  }

  @override
  void dispose() {
    _page.look(on: false);
    super.dispose();
  }

  void _cite(PickedElement element, {String? to}) {
    unawaited(_page.preview.cancelPick());
    widget.onCite(element.quote, to: to);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<PageCubit, PageState>(
    builder: (context, state) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.full) _byline(context, state),
        Expanded(
          child: ColoredBox(
            color: context.eg.graphite,
            child: _body(context, state),
          ),
        ),
      ],
    ),
  );

  Widget _byline(BuildContext context, PageState state) {
    final shown = state is PageShown ? state : null;
    final page = shown?.page;
    final picking = page != null && page.pick is! WebPickOff;
    final back = page?.page?.canGoBack ?? false;
    final preview = _page.preview;
    return Byline(
      opener: widget.opener,
      face: widget.owner?.face,
      last: state.last,
      onBack: back ? () => unawaited(_page.back()) : null,
      says: picking
          ? Text(
              'Toque em um elemento',
              style: TextStyle(color: context.eg.textPrimary),
            )
          : back
          ? Text(_place(page!.shownUrl))
          : switch (widget.owner) {
              null => null,
              final owner => Text(owner.says),
            },
      actions: [
        TouchIcon(
          EgIcons.refresh,
          key: const ValueKey('page-reload'),
          label: 'Recarregar',
          size: 18,
          onPressed: state is PageOpening
              ? null
              : () => unawaited(_page.reload()),
        ),
        TouchIcon(
          EgIcons.desktop,
          key: const ValueKey('page-wide'),
          label: 'Ver na largura do computador',
          size: 18,
          selected: state.wide,
          onPressed: shown == null ? null : () => _page.widen(on: !state.wide),
        ),
        TouchIcon(
          EgIcons.crosshair,
          key: const ValueKey('page-pick'),
          label: 'Escolher elemento',
          size: 18,
          selected: picking,
          onPressed: shown == null
              ? null
              : () => unawaited(preview.togglePick()),
        ),
        TouchIcon(
          EgIcons.maximize,
          key: const ValueKey('full'),
          label: 'Tela cheia',
          size: 18,
          onPressed: shown == null
              ? null
              : () {
                  if (picking) unawaited(preview.cancelPick());
                  widget.onFull();
                },
        ),
      ],
    );
  }

  /// Onde se está no site, sem repetir o endereço que a aba já diz.
  static String _place(String url) {
    final title = PreviewSource.webTitle(url);
    final slash = title.indexOf('/');
    return slash < 0 ? title : title.substring(slash);
  }

  Widget _body(BuildContext context, PageState state) => switch (state) {
    PageOpening() => const Center(child: Spinner(size: 24)),
    PageRefused(:final why) => _Note(
      title: 'Esta página não abre aqui',
      text: why,
      onRetry: () => unawaited(_page.reload()),
    ),
    PageFailed(:final address, :final local) => _Note(
      title: 'A página não abriu',
      text: local
          ? 'Nada respondeu em $address. Veja se o servidor está rodando no '
                'computador.'
          : 'Nada respondeu em $address. Confira o endereço e a internet do '
                'celular.',
      onRetry: () => unawaited(_page.reload()),
    ),
    PageShown(:final surface, :final page, :final last) => Stack(
      children: [
        Positioned.fill(child: surface.buildView(context)),
        if (page.page?.loading ?? true)
          const Positioned(left: 0, right: 0, top: 0, child: _Loading()),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: switch (page.pick) {
            WebPickChosen(:final element) => _Picked(
              element,
              agent: _agent(context, last?.node),
              owner: widget.owner?.name,
              onCite: (to) => _cite(element, to: to),
              onCancel: () => unawaited(_page.preview.cancelPick()),
            ),
            WebPickOff() when page.console.isNotEmpty => _ConsolePill(page),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    ),
  };

  /// Quem recebe o "Mandar para": quem abriu a página ou, sem ele, quem gravou
  /// por último; só quem ainda está na bancada.
  String? _agent(BuildContext context, String? writer) {
    for (final id in [widget.opener, writer]) {
      if (id != null && !(People.of(context, id)?.isDead ?? true)) return id;
    }
    return null;
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.title, required this.text, required this.onRetry});

  final String title;
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmptyNote(title: title, text: text),
          TouchButton(
            key: const ValueKey('page-retry'),
            label: 'Tentar de novo',
            onPressed: onRetry,
          ),
        ],
      ),
    ),
  );
}

/// Um fio no alto enquanto a página carrega.
class _Loading extends StatefulWidget {
  const _Loading();

  @override
  State<_Loading> createState() => _LoadingState();
}

class _LoadingState extends State<_Loading>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Carregando',
    child: SizedBox(
      height: 2,
      child: AnimatedBuilder(
        animation: _turn,
        builder: (context, bar) => FractionallySizedBox(
          widthFactor: 0.4,
          alignment: Alignment(_turn.value * 4 - 2, 0),
          child: bar,
        ),
        child: ColoredBox(color: context.eg.pickLabel),
      ),
    ),
  );
}

/// O elemento escolhido e o que fazer com ele. Tocar em outro troca a escolha.
class _Picked extends StatelessWidget {
  const _Picked(
    this.element, {
    required this.agent,
    required this.owner,
    required this.onCite,
    required this.onCancel,
  });

  final PickedElement element;
  final String? agent;

  /// Um só para receber, que não é agente: um botão só.
  final String? owner;
  final ValueChanged<String?> onCite;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return RisingPanel(
      key: const ValueKey('page-picked'),
      label: 'Elemento escolhido',
      children: [
        Row(
          children: [
            EgIcon.scaled(EgIcons.crosshair, dimension: 18, color: c.pickLabel),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                element.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.mono(15).copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            Transform.translate(
              offset: const Offset(12, 0),
              child: TouchIcon(
                EgIcons.x,
                key: const ValueKey('page-pick-cancel'),
                label: 'Cancelar a escolha',
                size: 18,
                onPressed: onCancel,
              ),
            ),
          ],
        ),
        Text(
          element.html.replaceAll(RegExp(r'\s+'), ' '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TouchType.code.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 14),
        ButtonRow([
          TouchButton(
            key: const ValueKey('page-cite'),
            label: owner == null ? 'Citar no composer' : 'Mandar para $owner',
            kind: TouchKind.primary,
            padding: 8,
            onPressed: () => onCite(null),
          ),
          if (agent case final agent? when owner == null)
            TouchButton(
              key: const ValueKey('page-send'),
              label: 'Mandar para ${People.nameOf(context, agent)}',
              padding: 8,
              onPressed: () => onCite(agent),
            ),
        ]),
      ],
    );
  }
}

/// "1 erro, 1 aviso": só aparece quando a página reclama.
class _ConsolePill extends StatelessWidget {
  const _ConsolePill(this.page);

  final WebPreviewValue page;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        80,
        MediaQuery.viewPaddingOf(context).bottom + 8,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(EgeonRadius.full),
            boxShadow: EgeonShadow.glass,
          ),
          child: Pressable(
            key: const ValueKey('page-console'),
            semanticLabel: 'Abrir o console: ${consoleCount(page)}',
            onPressed: () => unawaited(showConsole(context, page.console)),
            builder: (context, s) => Container(
              height: touchTarget,
              padding: const EdgeInsets.only(left: 12, right: 16),
              decoration: BoxDecoration(
                color: s.pressed
                    ? c.steelActive
                    : c.obsidian.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(EgeonRadius.full),
                border: Border.all(color: EgeonColors.overlay14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  EgIcon.scaled(
                    EgIcons.alert,
                    dimension: 18,
                    color: page.errors > 0 ? c.danger : c.attention,
                  ),
                  Text(consoleCount(page), style: TouchType.hint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
