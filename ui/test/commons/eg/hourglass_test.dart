import 'package:egeon_deck/commons/widgets/eg/hourglass.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a ampulheta reveza ⏳ e ⌛ a cada 600 ms, pelo relógio', () {
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
    expect(Hourglass.glyphAt(at(0)), '⏳');
    expect(Hourglass.glyphAt(at(599)), '⏳');
    expect(Hourglass.glyphAt(at(600)), '⌛');
    expect(Hourglass.glyphAt(at(1200)), '⏳');
  });
}
