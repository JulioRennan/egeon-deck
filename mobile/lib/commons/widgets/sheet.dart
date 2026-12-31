import 'dart:async';

import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';
import 'controls.dart';
import 'screen.dart';
import 'touch_button.dart';

/// Uma gaveta que sobe de baixo. Fecha tocando fora ou puxando. Enquanto
/// [aside] for verdade ela sai da frente sem fechar: fechar cancelaria o gesto
/// que começou nela.
Future<T?> showSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  ValueListenable<bool>? aside,
}) =>
    Navigator.of(context)
        .push(_SheetRoute<T>(builder, context.eg.scrim, aside));

class _SheetRoute<T> extends PopupRoute<T> {
  _SheetRoute(this.builder, this.barrierColor, this.aside);

  final WidgetBuilder builder;
  final ValueListenable<bool>? aside;

  @override
  final Color barrierColor;

  Widget _unlessAside(Widget child, Widget Function(bool away, Widget) hide) =>
      switch (aside) {
        null => child,
        final aside => ValueListenableBuilder(
          valueListenable: aside,
          builder: (_, away, child) => hide(away, child!),
          child: child,
        ),
      };

  @override
  Widget buildModalBarrier() => _unlessAside(
    super.buildModalBarrier(),
    (away, child) => AnimatedOpacity(
      opacity: away ? 0 : 1,
      duration: EgeonMotion.base,
      child: child,
    ),
  );

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'Fechar';

  @override
  Duration get transitionDuration => EgeonMotion.base;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> _,
  ) => SlideTransition(
    position: animation.drive(
      Tween(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).chain(CurveTween(curve: EgeonMotion.easeStandard)),
    ),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Dismissible(
        key: const ValueKey('sheet'),
        direction: DismissDirection.down,
        onDismissed: (_) => Navigator.of(context).pop(),
        child: _unlessAside(
          _Sheet(child: Builder(builder: builder)),
          (away, child) => AnimatedSlide(
            offset: Offset(0, away ? 1 : 0),
            duration: EgeonMotion.base,
            curve: EgeonMotion.easeStandard,
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        padding: EdgeInsets.only(top: 8, bottom: footerInset(context)),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(EgeonRadius.xl),
          ),
          border: Border(top: BorderSide(color: c.lineStrong)),
        ),
        child: DefaultTextStyle(
          style: TouchType.body.copyWith(
            color: c.textPrimary,
            decoration: TextDecoration.none,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: BorderRadius.circular(EgeonRadius.full),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                // A margem rola junto: uma linha pode passar dela.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef Pick<T> = ({T value, String label, String? detail});

/// Escolhe um de [options] numa gaveta; nulo se fechou sem escolher.
Future<T?> pickOne<T extends Object>(
  BuildContext context, {
  required String title,
  required List<Pick<T>> options,
  T? selected,
}) => showSheet<T>(
  context,
  (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: TouchType.sheet),
      const SizedBox(height: 8),
      for (final option in options)
        Pressable(
          key: ValueKey('pick-${option.label}'),
          semanticLabel: option.label,
          onPressed: () => Navigator.of(context).pop(option.value),
          builder: (context, s) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(option.label),
                      if (option.detail case final detail?)
                        Text(
                          detail,
                          style: TouchType.small.copyWith(
                            color: context.eg.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                RadioDot(on: option.value == selected),
              ],
            ),
          ),
        ),
    ],
  ),
);

typedef SheetAction = ({
  EgIconData icon,
  String label,
  VoidCallback run,
  bool danger,
});

/// O que se pode fazer com uma coisa, numa gaveta.
Future<void> showActions(
  BuildContext context, {
  required String title,
  required List<SheetAction> actions,
}) => showSheet<void>(
  context,
  (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TouchType.sheet,
      ),
      const SizedBox(height: 8),
      for (final action in actions)
        Pressable(
          key: ValueKey('action-${action.label}'),
          semanticLabel: action.label,
          onPressed: () {
            Navigator.of(context).pop();
            action.run();
          },
          builder: (context, s) {
            final c = context.eg;
            final color = action.danger ? c.danger : c.textPrimary;
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  EgIcon(action.icon, size: EgIconSize.lg, color: color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      action.label,
                      style: TouchType.body.copyWith(color: color),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
    ],
  ),
);

/// Pergunta antes do que não tem volta. Falso se desistiu.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showSheet<bool>(
      context,
      (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TouchType.sheet),
          const SizedBox(height: 8),
          Text(
            text,
            style: TouchType.body.copyWith(color: context.eg.textSecondary),
          ),
          const SizedBox(height: 20),
          ButtonRow([
            TouchButton(
              label: 'Cancelar',
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TouchButton(
              key: const ValueKey('confirm'),
              label: action,
              kind: TouchKind.danger,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ]),
        ],
      ),
    ) ??
    false;
