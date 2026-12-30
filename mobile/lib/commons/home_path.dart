/// "~/projetos/loja": a pasta da pessoa no computador, curta.
String homePath(String path) =>
    path.replaceFirst(RegExp(r'^/(Users|home)/[^/]+(?=/|$)'), '~');
