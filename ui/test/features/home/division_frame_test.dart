import 'package:egeon_deck/features/home/presentation/widgets/bench_division.dart';
import 'package:egeon_deck/theme/egeon_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Theme;

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  testWidgets('trocar o foco não recria o conteúdo da divisão', (tester) async {
    Future<void> frame({required bool focused}) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Theme(
          data: EgeonTheme.dark(),
          child: DivisionFrame(
            colorName: 'blue',
            split: true,
            focused: focused,
            header: const SizedBox(height: 40),
            child: const _Probe(),
          ),
        ),
      ),
    );
    await frame(focused: false);
    final before = tester.state(find.byType(_Probe));
    expect(find.byKey(const ValueKey('division')), findsOne);
    await frame(focused: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('division-focused')), findsOne);
    expect(tester.state(find.byType(_Probe)), same(before));
  });
}
