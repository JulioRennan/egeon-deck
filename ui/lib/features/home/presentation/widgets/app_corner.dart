import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/menu_entry.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../update/presentation/cubit/update_cubit.dart';

import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';

import '../../../usage/presentation/cubit/limits_cubit.dart';
import '../../../usage/presentation/widgets/account_texts.dart';
import 'app_corner_menu.dart';
import 'week_alert.dart';

/// O botão no pé do menu lateral (decisões 135 e 148): o que é do app inteiro,
/// e não da bancada. Abre para cima um menu com as contas do Claude, as
/// configurações, os processos e a atualização. Com o menu aberto, traz também
/// o número da conta que mais importa agora; recolhido, só um ponto quando uma
/// aperta.
class AppCorner extends StatefulWidget {
  const AppCorner({
    required this.wide,
    required this.onSettings,
    required this.onProcesses,
    super.key,
  });

  /// O menu lateral está aberto.
  final bool wide;
  final VoidCallback onSettings;
  final VoidCallback onProcesses;

  static const height = EgeonSize.controlMd;

  @override
  State<AppCorner> createState() => _AppCornerState();
}

class _AppCornerState extends State<AppCorner> {
  final _link = LayerLink();
  final _alert = OverlayPortalController()..show();
  Layer? _menu;
  Timer? _clock;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    // O "hoje" das horas de renovar anda sem o core falar.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _disposed = true;
    _clock?.cancel();
    _menu?.close();
    super.dispose();
  }

  void _open() {
    final limits = context.read<LimitsCubit>();
    final updates = context.read<UpdateCubit>();
    final anchor = globalRectOf(context);
    _menu = showLayer(
      context,
      onClosed: () {
        if (mounted && !_disposed) setState(() {});
      },
      builder: (context, layer) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: limits),
          BlocProvider.value(value: updates),
        ],
        child: LayerEntrance(
          offset: const Offset(0, 4),
          child: AppCornerMenu(
            anchor: anchor,
            close: layer.close,
            onSettings: widget.onSettings,
            onProcesses: widget.onProcesses,
          ),
        ),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final now = DateTime.now();
    final open = _menu?.isOpen ?? false;
    final accounts = switch (context.watch<LimitsCubit>().state) {
      LimitsUnknown() => const <AccountLimits>[],
      LimitsShown(:final accounts) => accounts,
    };
    final alert = open
        ? null
        : accounts.where((a) => a.sevenDayAlert).firstOrNull;
    final tight = accounts
        .where((a) => AccountReading.of(c, a, now).tight)
        .firstOrNull;
    final shown =
        tight ??
        accounts.where((a) => a.spend == null && !a.waiting).firstOrNull ??
        accounts.firstOrNull;
    return OverlayPortal(
      controller: _alert,
      overlayChildBuilder: (_) => alert == null
          ? const SizedBox.shrink()
          : WeekAlert(
              alert,
              now,
              link: _link,
              onDismiss: () => context.read<LimitsCubit>().dismiss(alert),
            ),
      child: CompositedTransformTarget(
        link: _link,
        child: Pressable(
          onPressed: _open,
          semanticLabel: 'Provedores e configurações',
          builder: (context, s) => Container(
            height: AppCorner.height,
            padding: EdgeInsets.symmetric(
              horizontal: widget.wide
                  ? MenuEntry.inset
                  : (AppCorner.height - MenuEntry.iconSize.px) / 2,
            ),
            decoration: BoxDecoration(
              color: open || s.hovered ? c.steel : null,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                Row(
                  mainAxisSize: widget.wide
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  children: [
                    EgIcon(
                      EgIcons.settings,
                      size: EgIconSize.lg,
                      color: open || s.hovered
                          ? c.textPrimary
                          : c.textSecondary,
                    ),
                    if (widget.wide) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Contas e configurações',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EgeonType.label.copyWith(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w400,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      if (shown != null)
                        _Summary(shown, AccountReading.of(c, shown, now)),
                    ],
                  ],
                ),
                if (tight != null)
                  Positioned(
                    left: MenuEntry.iconSize.px - EgeonSize.dot,
                    top: 5,
                    child: _TightDot(AccountReading.of(c, tight, now).color),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TightDot extends StatelessWidget {
  const _TightDot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    key: const ValueKey('account-tight'),
    dimension: EgeonSize.dot,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        // Recorta o ponto do ícone.
        boxShadow: [BoxShadow(color: context.eg.obsidian, spreadRadius: 2)],
      ),
    ),
  );
}

/// O número da conta, na ponta; a dica diz de qual ela é.
class _Summary extends StatelessWidget {
  const _Summary(this.account, this.reading);

  final AccountLimits account;
  final AccountReading reading;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '${account.name} · ${reading.value}',
    child: Padding(
      key: const ValueKey('account-summary'),
      padding: const EdgeInsets.only(left: EgeonSpace.s2),
      child: Text(
        reading.value,
        style: EgeonType.caption.copyWith(
          color: context.eg.textSecondary,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}
