import 'dart:async';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_client/features/preview/domain/repository/preview_repository.dart';
import 'package:egeon_ds/commons/widgets/web_surface.dart';
import 'package:egeon_ds/commons/widgets/web_surface_channel.dart';
import 'package:flutter/services.dart';

import '../domain/repository/computer_pages.dart';
import 'web_tunnel.dart';

/// As páginas nativas (`WebPages`, no iOS e no Android) pelo [WebTunnel].
class TunnelPages implements ComputerPages {
  TunnelPages(this._previews, this._tunnel, this._client);

  final PreviewRepository _previews;
  final WebTunnel _tunnel;
  final EgeonSocketClient _client;
  Object? _holder;

  @override
  late final Future<bool> reaches = const MethodChannel('egeon/web')
      .invokeMethod<bool>('reachesComputer')
      .then((yes) => yes ?? false);

  @override
  Future<WebSurfaceController> create() async =>
      _TunnelPage(await _tunnel.listen());

  @override
  Stream<String> crossings(WebSurfaceController page) =>
      (page as _TunnelPage).crossings;

  @override
  Future<String> open(Object holder, String bench, String tab) async {
    _holder = holder;
    final url = await _previews.openPage(bench, tab);
    if (_holder == holder) _tunnel.reaching = true;
    return url;
  }

  @override
  void close(Object holder) {
    if (_holder != holder) return;
    _holder = null;
    _tunnel.reaching = false;
    unawaited(_goodbye());
  }

  Future<void> _goodbye() async {
    try {
      await _previews.closePage();
    } on PreviewError {
      // Sem conexão, o computador já fechou as portas sozinho.
    }
  }

  @override
  Stream<void> get returns =>
      _client.links.where((link) => link == EgeonLink.connected);

  @override
  Future<void> renew(WebSurfaceController page) async =>
      (page as _TunnelPage).use(await _tunnel.listen());
}

class _TunnelPage extends ChannelWebSurface {
  _TunnelPage(WebProxy proxy)
    : super(profile: '', profileId: '', extra: _args(proxy));

  static Map<String, Object?> _args(WebProxy proxy) => {
    'port': proxy.port,
    'password': proxy.password,
  };

  Future<void> use(WebProxy proxy) => call<void>('proxy', _args(proxy));
}
