import 'package:flutter/widgets.dart';

import '../../../../../theme/egeon_colors.dart';
import 'package:egeon_client/features/node/agent/domain/entities/form_name.dart';
import 'form_blocks.dart';

/// A bancada de um formulário de terminal: o nome e a pasta dela.
typedef FormBench = ({String name, String root});

// O que muda no formulário quando ele é de um componente, igual no do agente e
// no do terminal comum.

String componentSubtitle({required bool editing}) => editing
    ? 'Fica em Componentes, na barra lateral.'
    : 'Fica em Componentes, na barra lateral. Não entra em nenhuma bancada '
          'até você arrastar.';

String componentConfirm({required bool editing}) =>
    editing ? 'Salvar alterações' : 'Criar componente';

String componentFooter({required bool editing}) => editing
    ? 'Só vale para os próximos terminais'
    : 'Arraste para uma bancada quando quiser usar';

/// Embaixo do nome: o que ele vira numa bancada.
class ComponentNameHint extends StatelessWidget {
  const ComponentNameHint(this.known, {super.key});

  final FormName? known;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(
          text: 'É o nome na barra lateral e, numa bancada, o endereço ',
        ),
        formMono(context, '<bancada>/${known?.nodeId ?? '…'}'),
      ],
    ),
    style: formHint(context),
  );
}

/// O nome já é de outro componente: este sai com número. Vazio se está livre.
class ComponentTaken extends StatelessWidget {
  const ComponentTaken(this.known, {super.key});

  final FormName known;

  @override
  Widget build(BuildContext context) => known.component == known.name
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Já existe o componente ${known.name}: este sai '
            'como ${known.component}. Troque o nome se preferir.',
            key: const ValueKey('component-taken'),
            style: formHint(context).copyWith(color: context.eg.attention),
          ),
        );
}

/// O que não faz parte do componente. A pasta que ele já guarda, de quando foi
/// salvo de um terminal, continua valendo: melhor dizer do que esconder.
class ComponentNote extends StatelessWidget {
  const ComponentNote({required this.folder, super.key});

  final String folder;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(text: 'Numa bancada, ele abre '),
        if (folder.isEmpty)
          const TextSpan(text: 'na raiz')
        else ...[
          const TextSpan(text: 'em '),
          formMono(context, folder),
        ],
        const TextSpan(
          text:
              '. Com quem conversa e o histórico são de cada bancada, não do '
              'componente.',
        ),
      ],
    ),
    key: const ValueKey('component-note'),
    style: formHint(context).copyWith(color: context.eg.textSecondary),
  );
}
