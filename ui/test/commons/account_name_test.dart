import 'package:egeon_client/commons/utils/account_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o nome da conta sai da pasta, de qualquer CLI', () {
    expect(accountName('.claude'), 'Claude');
    expect(accountName('.claude-agro-key'), 'Agro key');
    expect(accountName('~/.codex-work'), 'Work');
    expect(accountName('/Users/x/.codex'), 'Codex');
    expect(accountName('trabalho'), 'Trabalho');
  });
}
