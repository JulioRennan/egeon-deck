import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../update/domain/entities/app_snapshot.dart';
import '../../../update/presentation/cubit/update_cubit.dart';

import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';

import '../../../usage/presentation/cubit/limits_cubit.dart';
import '../../../usage/presentation/widgets/account_panel.dart';
import '../../../usage/presentation/widgets/account_texts.dart';

/// O menu do botão do canto e, ao lado dele, o detalhe da conta clicada. Não é
/// o `Menu` do design system: as linhas, os fios e os atalhos seguem o desenho
/// da decisão 135.
class AppCornerMenu extends StatefulWidget {
  const AppCornerMenu({
    required this.anchor,
    required this.close,
    required this.onSettings,
    required this.onProcesses,
    super.key,
  });

  /// O botão, em coordenadas da janela.
  final Rect anchor;
  final VoidCallback close;
  final VoidCallback onSettings;
  final VoidCallback onProcesses;

  static const width = 304.0;

  @override
  State<AppCornerMenu> createState() => _AppCornerMenuState();
}

class _AppCornerMenuState extends State<AppCornerMenu> {
  /// A conta com o detalhe aberto.
  String? _picked;

  VoidCallback _closing(VoidCallback act) => () {
    widget.close();
    act();
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final now = DateTime.now();
    final accounts = switch (context.watch<LimitsCubit>().state) {
      LimitsUnknown() => const <AccountLimits>[],
      LimitsShown(:final accounts) => accounts,
    };
    final updates = context.watch<UpdateCubit>();
    final update = switch (updates.state) {
      UpdateWaiting() => const UpdateView(),
      UpdateShown(:final app) => app.update,
    };
    final picked = accounts.indexWhere((a) => a.account == _picked);
    return CustomMultiChildLayout(
      delegate: _Placing(widget.anchor, picked),
      children: [
        LayoutId(
          id: _Part.menu,
          child: Container(
            key: const ValueKey('app-menu'),
            width: AppCornerMenu.width,
            padding: const EdgeInsets.all(_pad),
            decoration: BoxDecoration(
              color: c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.xl),
              boxShadow: EgeonShadow.popMenu,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (accounts.isNotEmpty) ...[
                    const _Header('Provedores cadastrados'),
                    for (final (i, account) in accounts.indexed)
                      _AccountRow(
                        account,
                        AccountReading.of(c, account, now),
                        color: [c.idTeal, c.idIris, c.idSlate][i % 3],
                        on: i == picked,
                        onPressed: () => setState(
                          () => _picked = i == picked ? null : account.account,
                        ),
                      ),
                    const _Separator(),
                  ],
                  _ActionRow(
                    'Configurações',
                    icon: EgIcons.sliders,
                    shortcut: appShortcutLabel(',', macOnly: true),
                    onPressed: _closing(widget.onSettings),
                  ),
                  const _Separator(),
                  _ActionRow(
                    'Processos',
                    icon: EgIcons.chip,
                    shortcut: appShortcutLabel('P', alt: true),
                    onPressed: _closing(widget.onProcesses),
                  ),
                  _ActionRow(
                    update.menu.replaceFirst(RegExp(r'…$'), ''),
                    icon: EgIcons.update,
                    onPressed: update.menuEnabled
                        ? _closing(updates.pressMenu)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (picked >= 0)
          LayoutId(
            id: _Part.detail,
            child: AccountPanel(accounts[picked], now),
          ),
      ],
    );
  }
}

const _pad = 6.0;
const _headerHeight = 28.0;

enum _Part { menu, detail }

/// O menu sobe do botão; o detalhe sai à direita, na altura da conta clicada, e
/// não passa da janela.
class _Placing extends MultiChildLayoutDelegate {
  _Placing(this.anchor, this.picked);

  final Rect anchor;
  final int picked;

  @override
  void performLayout(Size size) {
    const margin = EgeonSpace.s2;
    final bottom = anchor.top - EgeonSpace.s2;
    final menu = layoutChild(
      _Part.menu,
      BoxConstraints(
        maxWidth: size.width,
        maxHeight: math.max(0, bottom - margin),
      ),
    );
    final top = bottom - menu.height;
    positionChild(_Part.menu, Offset(anchor.left, top));
    if (!hasChild(_Part.detail)) return;
    final detail = layoutChild(_Part.detail, BoxConstraints.loose(size));
    final wanted =
        top +
        _pad +
        _headerHeight +
        EgeonSize.row * picked -
        detail.height * 0.3;
    positionChild(
      _Part.detail,
      Offset(
        anchor.left + menu.width + _pad,
        math.max(
          margin,
          math.min(wanted, size.height - margin - detail.height),
        ),
      ),
    );
  }

  @override
  bool shouldRelayout(_Placing old) =>
      old.anchor != anchor || old.picked != picked;
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    height: _headerHeight,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    alignment: Alignment.centerLeft,
    child: Text(text, style: _aside(context.eg)),
  );
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: _pad, horizontal: 10),
    child: SizedBox(height: 1, child: ColoredBox(color: EgeonColors.float)),
  );
}

TextStyle _aside(EgeonColors c) => EgeonType.small.copyWith(
  color: c.textSecondary,
  decoration: TextDecoration.none,
);

/// O fundo, a mão e o foco de uma linha do menu.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onPressed,
    required this.leading,
    this.trailing = const [],
    this.on = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget leading;
  final List<Widget> trailing;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      showsFocus: true,
      builder: (context, s) => Container(
        height: EgeonSize.row,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: on || s.hovered ? c.line : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        foregroundDecoration: s.focused
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(EgeonRadius.md),
                border: Border.all(
                  color: c.focusRing,
                  width: EgeonBorder.focus,
                ),
              )
            : null,
        child: Row(
          spacing: 10,
          children: [
            leading,
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.label.copyWith(
                  fontWeight: FontWeight.w400,
                  color: s.enabled ? c.textPrimary : c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            ...trailing,
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow(
    this.account,
    this.reading, {
    required this.color,
    required this.on,
    required this.onPressed,
  });

  final AccountLimits account;
  final AccountReading reading;
  final Color color;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return _Row(
      label: account.name,
      on: on,
      onPressed: onPressed,
      leading: Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withAlpha(0x33),
          shape: BoxShape.circle,
        ),
        child: Text(
          account.name[0],
          style: EgeonType.caption.copyWith(
            fontSize: 10,
            height: 1,
            letterSpacing: 0,
            fontWeight: FontWeight.w600,
            color: color,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      trailing: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: reading.value,
                style: TextStyle(color: reading.color),
              ),
              if (reading.rest.isNotEmpty) TextSpan(text: ' ${reading.rest}'),
            ],
          ),
          maxLines: 1,
          style: _aside(c),
        ),
        EgIcon(
          EgIcons.chevronRight,
          size: EgIconSize.xs,
          color: c.textSecondary,
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(
    this.label, {
    required this.icon,
    required this.onPressed,
    this.shortcut,
  });

  final String label;
  final EgIconData icon;
  final String? shortcut;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    onPressed: onPressed,
    leading: EgIcon(
      icon,
      color: onPressed == null ? context.eg.textMuted : EgeonColors.option,
    ),
    trailing: [
      if (shortcut case final shortcut?)
        Text(shortcut, style: _aside(context.eg)),
    ],
  );
}
