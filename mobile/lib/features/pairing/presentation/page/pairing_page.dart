import 'package:egeon_ds/commons/widgets/eg/banner.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/eg/status.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../commons/widgets/touch_field.dart';
import '../cubit/pairing_cubit.dart';
import '../widgets/code_scanner.dart';

/// Sem computador pareado: a câmera atrás do código, ou o link dele colado.
class PairingPage extends StatefulWidget {
  const PairingPage({this.scanner, super.key});

  /// O teste não tem câmera.
  final Widget Function(ValueChanged<String> onCode, Widget aim)? scanner;

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  final _link = TextEditingController();
  var _typing = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 17, 24, 0),
      child: BlocBuilder<PairingCubit, PairingState>(
        builder: (context, state) => switch (state) {
          PairingReady() => _ready(context, state),
          PairingOffered(:final code) => _Moment(
            title: code.computer.isEmpty
                ? 'Parear este celular?'
                : 'Parear com ${code.computer}?',
            text:
                'O link foi aberto por outro app. Continue só se foi você que '
                'gerou o código no seu computador.',
            actions: [
              TouchButton(
                label: 'Parear',
                kind: TouchKind.primary,
                tall: true,
                onPressed: context.read<PairingCubit>().accept,
              ),
              TouchButton(
                label: 'Agora não',
                tall: true,
                onPressed: context.read<PairingCubit>().decline,
              ),
            ],
          ),
          PairingConnecting() || PairingDone() => const _Moment(
            title: 'Procurando o computador',
            busy: true,
          ),
          PairingAsking(:final computer) => _Moment(
            title: 'Agora confirme em $computer',
            text:
                'Ele está mostrando o nome deste celular. Aceite lá para '
                'terminar.',
            busy: true,
            status: Status.attention,
          ),
        },
      ),
    ),
  );

  Widget _ready(BuildContext context, PairingReady state) {
    final c = context.eg;
    final PairingCubit(:use, :see, :retry) = context.read<PairingCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Seu time está no computador', style: TouchType.display),
        const SizedBox(height: 8),
        Text(
          'No Egeon de lá, abra Configurações › Acesso remoto › Parear celular '
          'e aponte a câmera para o código.',
          style: EgeonType.body.copyWith(
            fontSize: 16,
            height: 24 / 16,
            color: c.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        if (_problem(state) case final problem?) ...[
          NoticeBanner(
            key: const ValueKey('pairing-problem'),
            tone: BannerTone.danger,
            child: Text(problem),
          ),
          const SizedBox(height: 16),
        ],
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(EgeonRadius.window),
            child: Container(
              color: c.graphite,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(EgeonRadius.window),
                border: Border.all(color: c.line),
              ),
              child: Stage(
                glow: c.accent,
                at: const Offset(0.5, 0.4),
                strength: 0.2,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!_typing)
                      widget.scanner?.call(see, const _Aim()) ??
                          CodeScanner(onCode: see, aim: const _Aim()),
                    const IgnorePointer(
                      child: Padding(
                        padding: EdgeInsets.all(1),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FittedBox(child: Cast(size: 80)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_typing) ...[
          TouchField(
            key: const ValueKey('pairing-link'),
            controller: _link,
            placeholder: 'egeon://pair?…',
            mono: true,
            autofocus: true,
            action: TextInputAction.go,
            onSubmitted: use,
          ),
          const SizedBox(height: 12),
          TouchButton(
            key: const ValueKey('pairing-go'),
            label: 'Parear',
            kind: TouchKind.primary,
            tall: true,
            onPressed: () => use(_link.text),
          ),
          const SizedBox(height: 8),
        ] else if (state.canRetry) ...[
          TouchButton(
            key: const ValueKey('pairing-retry'),
            label: 'Tentar de novo',
            kind: TouchKind.primary,
            tall: true,
            onPressed: retry,
          ),
          const SizedBox(height: 8),
        ],
        TouchButton(
          key: const ValueKey('pairing-switch'),
          label: _typing ? 'Ler com a câmera' : 'Digitar o código',
          tall: true,
          onPressed: () => setState(() => _typing = !_typing),
        ),
      ],
    );
  }

  static String? _problem(PairingReady state) {
    if (state.notACode) return 'Isso não é um código de pareamento do Egeon.';
    final trouble = state.trouble;
    return trouble == null ? null : '${trouble.title}. ${trouble.hint}';
  }
}

/// Uma tela de um recado só, com o elenco no palco.
class _Moment extends StatelessWidget {
  const _Moment({
    required this.title,
    this.text,
    this.busy = false,
    this.status = Status.ready,
    this.actions = const [],
  });

  final String title;
  final String? text;
  final bool busy;
  final Status status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: Cast(status: status)),
        const SizedBox(height: 24),
        Text(title, textAlign: TextAlign.center, style: TouchType.title),
        if (text case final text?) ...[
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TouchType.body.copyWith(color: c.textSecondary),
          ),
        ],
        const SizedBox(height: 24),
        if (busy) const Center(child: Spinner(size: 24)),
        for (final action in actions) ...[action, const SizedBox(height: 8)],
      ],
    );
  }
}

/// Os quatro cantos da mira, acima do elenco.
class _Aim extends StatelessWidget {
  const _Aim();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 37, 16, 97),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: CustomPaint(
        size: const Size.square(268),
        painter: _CornersPainter(context.eg.accent),
      ),
    ),
  );
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 36.0;
    const stroke = 3.0;
    // O traço cai inteiro dentro do quadrado, como a borda do desenho.
    const edge = stroke / 2;
    const round = 12.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final corner = Path()
      ..moveTo(edge, arm)
      ..lineTo(edge, round)
      ..arcToPoint(
        const Offset(round, edge),
        radius: const Radius.circular(round - edge),
      )
      ..lineTo(arm, edge);
    for (final (x, y) in const [
      (1.0, 1.0),
      (-1.0, 1.0),
      (1.0, -1.0),
      (-1.0, -1.0),
    ]) {
      canvas
        ..save()
        ..translate(x < 0 ? size.width : 0, y < 0 ? size.height : 0)
        ..scale(x, y)
        ..drawPath(corner, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_CornersPainter old) => old.color != color;
}
