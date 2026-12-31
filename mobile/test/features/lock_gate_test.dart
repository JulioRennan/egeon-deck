import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/access/presentation/cubit/access_cubit.dart';
import 'package:egeon_mobile/features/access/presentation/page/lock_page.dart';
import 'package:egeon_mobile/features/access/presentation/widgets/lock_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/phone.dart';

class _Nobody implements OwnerCheck {
  const _Nobody();

  @override
  Future<OwnerAnswer> ask(String reason) async => OwnerAnswer.no;
}

void main() {
  late AccessState state;
  late bool hidden;
  late bool still;
  late StateSetter change;

  setUp(() {
    state = const AccessAsking();
    hidden = false;
    still = false;
  });

  Future<void> open(WidgetTester tester) => showPhone(
    tester,
    BlocProvider(
      create: (_) => AccessCubit(const _Nobody()),
      child: StatefulBuilder(
        builder: (context, setState) {
          change = setState;
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: LockGate(state: state, hidden: hidden),
          );
        },
      ),
    ),
  );

  final lock = find.byType(LockPage);

  testWidgets('a passagem se abre e some', (tester) async {
    await open(tester);
    change(() => state = const AccessGranted());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(lock, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(lock, findsNothing);
    await leavePhone(tester);
  });

  testWidgets('espera o app voltar do pedido de biometria', (tester) async {
    hidden = true;
    await open(tester);
    change(() => state = const AccessGranted());
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(lock, findsOneWidget);
    change(() => hidden = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump();
    expect(lock, findsNothing);
    await leavePhone(tester);
  });

  testWidgets('um toque pula a passagem', (tester) async {
    await open(tester);
    change(() => state = const AccessGranted());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(200, 700));
    await tester.pump();
    await tester.pump();
    expect(lock, findsNothing);
    await leavePhone(tester);
  });

  testWidgets('trancar no meio fecha de novo', (tester) async {
    await open(tester);
    change(() => state = const AccessGranted());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    change(() => state = const AccessLocked());
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.widget<LockPage>(lock).leaving.value, 0);
    await leavePhone(tester);
  });

  testWidgets('sem animações, abre na hora', (tester) async {
    still = true;
    await open(tester);
    change(() => state = const AccessGranted());
    await tester.pump();
    await tester.pump();
    expect(lock, findsNothing);
    await leavePhone(tester);
  });
}
