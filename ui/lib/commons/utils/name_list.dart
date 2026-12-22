/// Os nomes numa frase, "a, b e c", em pedaços para quem os destaca. Além de
/// três, o resto vira conta: "a, b e mais 3".
List<({String text, bool name})> nameList(List<String> names) {
  final shown = names.length <= 3 ? names : names.sublist(0, 2);
  final rest = names.length - shown.length;
  return [
    for (final (i, name) in shown.indexed) ...[
      if (i > 0) (text: i == names.length - 1 ? ' e ' : ', ', name: false),
      (text: name, name: true),
    ],
    if (rest > 0) (text: ' e mais $rest', name: false),
  ];
}
