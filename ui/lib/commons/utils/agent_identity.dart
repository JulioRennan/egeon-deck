import '../widgets/eg/identity.dart';

/// A cor de identidade de um agente: a [chosen] no formulário (o nome do DS
/// que o core grava) ou, sem ela, uma tirada do id, a mesma em qualquer sessão.
/// Onde só se tem o id (chat, consumo), vale a do id.
Identity agentIdentity(String id, {String? chosen}) => chosen != null
    ? Identity.fromName(chosen)
    : Identity.values[stableHash(id) % Identity.values.length];

/// O mesmo número para o mesmo id em qualquer sessão, o que o `hashCode` do
/// Dart não garante.
int stableHash(String id) {
  var hash = 0;
  for (final unit in id.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash;
}
