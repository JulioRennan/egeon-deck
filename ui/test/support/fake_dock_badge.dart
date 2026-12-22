import 'package:egeon_deck/core/adapters/dock_badge.dart';

/// O ícone falso: guarda cada número em vez de escrever no Dock.
class FakeDockBadge implements DockBadge {
  final shown = <int>[];

  @override
  Future<void> show(int count) async => shown.add(count);
}
