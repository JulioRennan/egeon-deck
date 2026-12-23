import 'package:egeon_deck/core/domain/entities/line_shift.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ({int from, int to}) go(String old, String next, int from, int to) =>
      LineShift.between(old.split(''), next.split(''))!.apply(from, to);

  test('a marca anda com as linhas dela', () {
    expect(LineShift.between(['a'], ['a']), isNull);
    expect(go('abcd', 'xabcd', 2, 3), (from: 3, to: 4), reason: 'antes');
    expect(go('abcd', 'abcdx', 2, 3), (from: 2, to: 3), reason: 'depois');
    expect(go('abcd', 'abxyzd', 3, 3), (from: 3, to: 5), reason: 'trocada');
    expect(go('abcd', 'axd', 2, 3), (from: 2, to: 2), reason: 'encolheu');
    expect(go('abcd', 'ad', 2, 3), (from: 2, to: 2), reason: 'apagada');
    expect(go('abcd', 'abXcd', 2, 3), (from: 2, to: 4), reason: 'no meio');
  });
}
