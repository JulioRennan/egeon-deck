import 'package:flutter/widgets.dart';

import '../../../../../commons/utils/agent_avatar.dart';
import '../../../../../commons/utils/agent_identity.dart';
import 'package:egeon_client/commons/utils/effort_names.dart';
import '../../../../../commons/widgets/agent_portrait.dart';
import '../../../../../commons/widgets/cli_logo.dart';
import '../../../../../commons/widgets/eg/identity.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/text_field.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'form_blocks.dart';
import 'rules_field.dart';

/// O retrato com que um componente salvo aparece: o dele ou, sem um, o que sai
/// do nome.
String componentAvatar(ComponentInfo component) =>
    agentAvatar(component.nodeId, chosen: component.template.avatar);

/// A cor de um componente salvo: a dele ou, sem uma, a que sai do nome.
Identity componentIdentity(ComponentInfo component) =>
    agentIdentity(component.nodeId, chosen: component.template.color);

/// "De um componente": os agentes salvos, com busca. Escolher um preenche o
/// formulário, e quase sempre você ainda ajusta o nome ou a pasta.
class ComponentPicker extends StatefulWidget {
  const ComponentPicker({
    required this.components,
    required this.onPicked,
    required this.onFromScratch,
    super.key,
  });

  final List<ComponentInfo> components;
  final ValueChanged<ComponentInfo> onPicked;
  final VoidCallback onFromScratch;

  @override
  State<ComponentPicker> createState() => _ComponentPickerState();
}

class _ComponentPickerState extends State<ComponentPicker> {
  var _query = '';

  static const _gap = 10.0;

  List<ComponentInfo> get _found {
    final query = _query.trim().toLowerCase();
    return [
      for (final c in widget.components)
        if ([
          c.name,
          c.template.description,
          c.subtitle,
          c.prompt,
        ].nonNulls.join(' ').toLowerCase().contains(query))
          c,
    ];
  }

  @override
  Widget build(BuildContext context) => FormBlock(
    title: 'Escolha um componente',
    hint: 'ele preenche o formulário e você ajusta antes de criar',
    children: widget.components.isEmpty ? [_empty(context)] : _list(context),
  );

  List<Widget> _list(BuildContext context) {
    final found = _found;
    return [
      TextField(
        key: const ValueKey('component-search'),
        placeholder: 'Buscar por nome, papel ou CLI',
        icon: EgIcons.search,
        autofocus: true,
        onChanged: (text) => setState(() => _query = text),
      ),
      if (found.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s4),
          child: Text(
            'Nenhum componente com esse texto.',
            textAlign: TextAlign.center,
            style: formHint(context),
          ),
        )
      else
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final component in found)
                SizedBox(
                  width: (box.maxWidth - _gap) / 2,
                  child: _ComponentCard(
                    key: ValueKey('component-${component.name}'),
                    component: component,
                    onPressed: () => widget.onPicked(component),
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  Widget _empty(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s8),
    child: Column(
      children: [
        EgIcon.scaled(
          EgIcons.components,
          dimension: 40,
          color: context.eg.accent,
        ),
        const SizedBox(height: 10),
        Text(
          'Nenhum componente salvo ainda',
          style: EgeonType.label.copyWith(
            fontWeight: FontWeight.w600,
            color: context.eg.textPrimary,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: 380,
          child: Text(
            'Monte um agente em "Do zero" e ligue "Salvar como componente". '
            'Ele aparece aqui, pronto para reusar.',
            textAlign: TextAlign.center,
            style: formHint(context),
          ),
        ),
        const SizedBox(height: EgeonSpace.s3),
        Button(label: 'Começar do zero', onPressed: widget.onFromScratch),
      ],
    ),
  );
}

class _ComponentCard extends StatelessWidget {
  const _ComponentCard({
    required this.component,
    required this.onPressed,
    super.key,
  });

  final ComponentInfo component;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final template = component.template;
    final own = template.byAgent[template.agent];
    final rules = ruleCount(own?.rules ?? template.rules);
    final meta = formHint(context).copyWith(fontSize: 11);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: 'Começar de ${component.name}',
      builder: (context, state) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: state.hovered ? c.accentSoft : c.obsidian,
          borderRadius: BorderRadius.circular(EgeonRadius.lg),
          border: Border.all(color: state.hovered ? c.accent : c.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AgentPortrait(
                  componentAvatar(component),
                  size: 50,
                  color: componentIdentity(component).color(c),
                ),
                const SizedBox(width: EgeonSpace.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        component.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.label.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: EgeonSpace.s05),
                      Text(
                        template.description ?? component.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: formHint(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Duas linhas sempre, para os cartões da fileira se alinharem.
            SizedBox(
              height: 36,
              child: Text(
                own?.prompt ?? component.prompt ?? 'Sem papel escrito.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: formHint(
                  context,
                ).copyWith(height: 18 / 12, color: c.textSecondary),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.only(top: EgeonSpace.s2),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  if (cliHasLogo(template.agent)) ...[
                    CliLogo(template.agent!),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      component.model ?? component.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: meta.copyWith(
                        fontFamily: component.model == null
                            ? null
                            : EgeonType.mono,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  if (own?.effort case final effort?)
                    Text(' · ${effortName(effort)}', style: meta),
                  if (rules > 0)
                    Text(
                      ' · ${rules == 1 ? '1 regra' : '$rules regras'}',
                      style: meta,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
