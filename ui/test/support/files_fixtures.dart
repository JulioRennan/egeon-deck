import 'protocol_fixtures.dart';

/// Os exemplos dos arquivos como o core os grava (fixtures/protocol): cada
/// chamada lê de novo, e o teste pode mexer no mapa à vontade.
Map<String, Object?> contractFilesEvent() =>
    loadProtocolFixture('events')['files']!;

/// O texto do carrinho que os testes do editor editam: o da fixture vem
/// cortado, e as linhas dos agentes (11–20) precisam existir.
const cartText = '''import { Money } from '../lib/money';
import { CartItem } from './types';

export function subtotal(items: CartItem[]): Money {
  return items.reduce(
    (acc, it) => acc.add(it.price.times(it.qty)),
    Money.zero('BRL'),
  );
}

// Frete grátis acima de R\$ 299
export const FREE_SHIPPING = Money.of(299, 'BRL');

export function shipping(items: CartItem[], cep?: string): Money {
  const total = subtotal(items);
  if (total.gte(FREE_SHIPPING)) return Money.zero('BRL');
  return quote(cep);
}

export function quote(cep?: string): Money {
  return Money.of(cep ? 19.9 : 0, 'BRL');
}
''';

/// O evento `file` do core, com o texto inteiro do carrinho; [version] e
/// [lockedBy] trocam o que a fixture traz.
Map<String, Object?> contractFileEvent({
  String? version,
  String text = cartText,
  String? lockedBy,
}) => {
  ...loadProtocolFixture('events')['file']!,
  'text': text,
  'version': ?version,
  'locked_by': ?lockedBy,
};
