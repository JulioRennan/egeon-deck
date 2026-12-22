import 'package:egeon_deck/commons/utils/name_list.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('junta os nomes como numa frase', () {
    String join(List<String> names) =>
        nameList(names).map((part) => part.text).join();
    expect(join([]), '');
    expect(join(['a']), 'a');
    expect(join(['a', 'b']), 'a e b');
    expect(join(['a', 'b', 'c']), 'a, b e c');
    expect(join(['a', 'b', 'c', 'd', 'e']), 'a, b e mais 3');
  });
}
