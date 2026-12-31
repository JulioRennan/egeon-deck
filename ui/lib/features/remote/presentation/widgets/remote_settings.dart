import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/settings_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/remote_access.dart';
import '../cubit/remote_cubit.dart';
import 'qr_code.dart';

/// Configurações › Acesso remoto, tudo numa tela só.
class RemoteSettings extends StatelessWidget {
  const RemoteSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<RemoteCubit>();
    final c = context.eg;
    return switch (cubit.state) {
      RemoteWaiting() => const SizedBox.shrink(),
      final RemoteShown state => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state case RemoteNotDone(:final problem))
            Padding(
              padding: const EdgeInsets.only(bottom: EgeonSpace.s4),
              child: _Small(problem, color: c.danger),
            ),
          SettingsRow(
            'Acesso remoto',
            about: 'Acompanhar e responder às bancadas pelo celular.',
            control: Semantics(
              label: 'Acesso remoto',
              child: Toggle(
                key: const ValueKey('remote-enabled'),
                on: state.access.enabled,
                onChanged: (on) => cubit.enable(on: on),
                large: true,
              ),
            ),
          ),
          if (state.access.enabled) ...[
            _LinkRow(state.access),
            _PairRow(state.access),
            for (final device in state.access.devices)
              _DeviceRow(device, key: ValueKey('device-${device.id}')),
            SettingsRow(
              'Impedir suspensão',
              about:
                  'O computador fica acordado enquanto o acesso remoto estiver '
                  'ligado. Dormindo, ele não responde ao celular.',
              control: Semantics(
                label: 'Impedir suspensão',
                child: Toggle(
                  on: state.access.keepAwake,
                  onChanged: (on) => cubit.keepAwake(on: on),
                  large: true,
                ),
              ),
            ),
          ],
          _Relay(state.access),
          const SizedBox(height: EgeonSpace.s3),
          _Small(
            'As mensagens vão cifradas entre o celular e este computador, e o '
            'relay não as lê. Ele vê os endereços de internet, um identificador '
            'deste computador e dos aparelhos, os horários e o volume.',
            color: c.textSecondary,
          ),
        ],
      ),
    };
  }
}

class _Small extends StatelessWidget {
  const _Small(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: EgeonType.small.copyWith(
      color: color,
      decoration: TextDecoration.none,
    ),
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(this.access);

  final RemoteAccess access;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (text, color) = switch (access.link) {
      RemoteLink.online => ('Conectado ao relay', c.success),
      RemoteLink.connecting => ('Conectando…', c.textSecondary),
      RemoteLink.reconnecting => ('Reconectando…', c.attention),
      RemoteLink.failed ||
      RemoteLink.off => ('Sem conexão com o relay', c.danger),
    };
    return SettingsRow(
      'Estado',
      about: access.problem,
      control: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s2,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          _Small(text, color: c.textPrimary),
        ],
      ),
    );
  }
}

class _PairRow extends StatelessWidget {
  const _PairRow(this.access);

  final RemoteAccess access;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RemoteCubit>();
    final pairing = access.pairing;
    final showing = pairing != null && pairing.qr.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsRow(
          'Parear celular',
          about: access.relayIsHere
              ? 'O relay em uso só existe neste computador, e um celular de '
                    'verdade não chega nele. Troque o endereço do relay abaixo.'
              : 'Leia o código com o app do Egeon no celular.',
          control: Button(
            key: const ValueKey('remote-pair'),
            label: showing ? 'Cancelar' : 'Mostrar código',
            size: ButtonSize.sm,
            onPressed: showing || access.link == RemoteLink.online
                ? () => cubit.pair(on: !showing)
                : null,
          ),
        ),
        if (showing)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s4),
            child: _Code(pairing, key: ValueKey(pairing.link)),
          ),
      ],
    );
  }
}

/// O código, quanto falta para ele vencer e o link para quem não tem câmera.
class _Code extends StatefulWidget {
  const _Code(this.pairing, {super.key});

  final RemotePairing pairing;

  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> {
  late final Timer _clock;
  var _copied = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.pairing.link));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final until = widget.pairing.expiresAt;
    final left = until == null ? 0 : until.difference(DateTime.now()).inSeconds;
    final clock = left <= 0
        ? 'Código vencido'
        : 'Vale por ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
    return Row(
      spacing: EgeonSpace.s5,
      children: [
        QrCode(widget.pairing.qr),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: EgeonSpace.s3,
            children: [
              Text(
                clock,
                style: EgeonType.label.copyWith(
                  color: left <= 0 ? c.danger : c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              _Small(
                'Serve uma vez só. Depois de lido, este computador mostra o '
                'nome do celular e pergunta se pode entrar.',
                color: c.textSecondary,
              ),
              Button(
                label: _copied ? 'Link copiado' : 'Copiar link',
                icon: _copied ? EgIcons.check : EgIcons.copy,
                size: ButtonSize.sm,
                onPressed: _copy,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeviceRow extends StatefulWidget {
  const _DeviceRow(this.device, {super.key});

  final RemoteDevice device;

  @override
  State<_DeviceRow> createState() => _DeviceRowState();
}

class _DeviceRowState extends State<_DeviceRow> {
  var _sure = false;

  /// O nome sendo digitado; nulo fora da edição.
  TextEditingController? _name;

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  void _edit() {
    final name = widget.device.name;
    setState(() {
      _sure = false;
      _name = TextEditingController(text: name)
        ..selection = TextSelection(baseOffset: 0, extentOffset: name.length);
    });
  }

  void _stopEditing() {
    final name = _name;
    setState(() => _name = null);
    // O campo ainda o usa até o fim deste quadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => name?.dispose());
  }

  void _save() {
    final name = _name!.text.trim();
    _stopEditing();
    if (name == widget.device.name) return;
    context.read<RemoteCubit>().rename(widget.device.id, name);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RemoteCubit>();
    final device = widget.device;
    if (_name case final name?) {
      return _NameEditor(name, onSave: _save, onCancel: _stopEditing);
    }
    return SettingsRow(
      device.name,
      about: device.online ? 'Conectado agora' : _lastSeen(device.lastSeen),
      control: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s2,
        children: [
          if (!_sure)
            Button(
              key: ValueKey('rename-${device.id}'),
              label: 'Renomear',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: _edit,
            ),
          if (_sure)
            Button(
              label: 'Manter',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () => setState(() => _sure = false),
            ),
          Button(
            key: ValueKey('revoke-${device.id}'),
            label: _sure ? 'Revogar mesmo' : 'Revogar',
            kind: _sure ? ButtonKind.dangerSolid : ButtonKind.danger,
            size: ButtonSize.sm,
            onPressed: _sure
                ? () => cubit.revoke(device.id)
                : () => setState(() => _sure = true),
          ),
        ],
      ),
    );
  }

  static String _lastSeen(DateTime? at) {
    if (at == null) return 'Nunca conectou';
    final ago = DateTime.now().difference(at);
    if (ago.inMinutes < 1) return 'Último acesso agora há pouco';
    if (ago.inHours < 1) return 'Último acesso há ${ago.inMinutes} min';
    if (ago.inDays < 1) return 'Último acesso há ${ago.inHours} h';
    return ago.inDays == 1
        ? 'Último acesso ontem'
        : 'Último acesso há ${ago.inDays} dias';
  }
}

/// O nome da conexão, no lugar da linha dela.
class _NameEditor extends StatelessWidget {
  const _NameEditor(this.name, {required this.onSave, required this.onCancel});

  final TextEditingController name;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s4),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.eg.lineSubtle)),
    ),
    child: Row(
      spacing: EgeonSpace.s2,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('device-name'),
            controller: name,
            placeholder: 'Vazio volta ao nome do aparelho',
            autofocus: true,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            onSubmitted: (_) => onSave(),
          ),
        ),
        Button(
          label: 'Cancelar',
          kind: ButtonKind.ghost,
          size: ButtonSize.sm,
          onPressed: onCancel,
        ),
        Button(
          key: const ValueKey('device-name-save'),
          label: 'Salvar',
          kind: ButtonKind.primary,
          size: ButtonSize.sm,
          onPressed: onSave,
        ),
      ],
    ),
  );
}

/// O endereço do relay: o do app ou um próprio.
class _Relay extends StatefulWidget {
  const _Relay(this.access);

  final RemoteAccess access;

  @override
  State<_Relay> createState() => _RelayState();
}

class _RelayState extends State<_Relay> {
  late final _address = TextEditingController(text: widget.access.relay);
  final _key = TextEditingController();

  /// O que o último teste deu: nulo sem teste, vazio atendeu.
  String? _answer;
  var _testing = false;

  @override
  void didUpdateWidget(_Relay old) {
    super.didUpdateWidget(old);
    if (old.access.relay != widget.access.relay) {
      _address.text = widget.access.relay;
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _key.dispose();
    super.dispose();
  }

  String? get _typedKey => _key.text.isEmpty ? null : _key.text;

  Future<void> _test() async {
    setState(() => _testing = true);
    final problem = await context.read<RemoteCubit>().test(
      _address.text.trim(),
      accessKey: _typedKey,
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _answer = problem ?? '';
    });
  }

  Future<void> _save() async {
    final cubit = context.read<RemoteCubit>();
    await cubit.useRelay(_address.text.trim(), accessKey: _typedKey);
    if (mounted) _key.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final standard = widget.access.defaultRelay;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.lineSubtle)),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([_address, _key]),
        builder: (context, _) {
          final changed =
              _address.text.trim() != widget.access.relay ||
              _key.text.isNotEmpty;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: EgeonSpace.s3,
            children: [
              TextField(
                key: const ValueKey('relay-address'),
                controller: _address,
                label: 'Endereço do relay',
                placeholder: 'wss://relay.exemplo.com',
                hint: widget.access.devices.isEmpty
                    ? 'O relay liga o celular a este computador, sem garantia '
                          'de disponibilidade. Você pode usar o seu.'
                    : 'Trocar de relay exige parear os celulares de novo.',
                mono: true,
                onChanged: (_) => setState(() => _answer = null),
              ),
              TextField(
                key: const ValueKey('relay-key'),
                controller: _key,
                label: 'Chave de acesso',
                placeholder: 'Só se o relay pedir',
                obscureText: true,
                onChanged: (_) => setState(() => _answer = null),
              ),
              Row(
                spacing: EgeonSpace.s2,
                children: [
                  Button(
                    key: const ValueKey('relay-save'),
                    label: 'Usar este relay',
                    kind: ButtonKind.primary,
                    size: ButtonSize.sm,
                    onPressed: changed ? _save : null,
                  ),
                  Button(
                    key: const ValueKey('relay-test'),
                    label: 'Testar conexão',
                    size: ButtonSize.sm,
                    onPressed: _testing || _address.text.trim().isEmpty
                        ? null
                        : _test,
                  ),
                  if (standard.isNotEmpty && widget.access.relay != standard)
                    Button(
                      label: 'Voltar ao padrão',
                      kind: ButtonKind.ghost,
                      size: ButtonSize.sm,
                      onPressed: () => context.read<RemoteCubit>().useRelay(''),
                    ),
                  if (_testing) const Spinner(),
                  if (_answer case final answer?)
                    Expanded(
                      child: _Small(
                        answer.isEmpty ? 'O relay respondeu.' : answer,
                        color: answer.isEmpty ? c.success : c.danger,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
