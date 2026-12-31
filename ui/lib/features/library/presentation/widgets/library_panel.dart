import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/side_header.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import '../../../node/agent/presentation/widgets/node_form.dart';
import '../../../node/agent/presentation/widgets/shell_form.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import '../cubit/library_cubit.dart';
import '../cubit/library_panel_cubit.dart';
import 'component_item.dart';
import 'template_item.dart';

/// Uma parte da biblioteca: o cabeçalho das barras ao lado do trilho (título,
/// buscar, novo e recolher) e a lista. Esc fecha.
class LibraryPanel extends StatefulWidget {
  const LibraryPanel({
    required this.section,
    required this.onTemplate,
    this.highlight,
    this.project,
    super.key,
  });

  final LibrarySection section;

  /// Abre um template no modo canvas; nulo, um novo.
  final ValueChanged<String?> onTemplate;

  /// O item em destaque a pedido de quem abriu a barra.
  final String? highlight;

  /// O projeto aberto, que acende nas etiquetas de uso.
  final String? project;

  static const width = 320.0;

  @override
  State<LibraryPanel> createState() => _LibraryPanelState();
}

class _LibraryPanelState extends State<LibraryPanel> {
  final _query = TextEditingController();
  var _searching = false;

  LibraryCubit get _cubit => context.read<LibraryCubit>();

  bool get _components => widget.section == LibrarySection.components;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) _query.clear();
  });

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): context
          .read<LibraryPanelCubit>()
          .hide,
    },
    child: Focus(
      // Aberto pelo botão, o foco vem para cá: o Esc fecha sem um clique antes
      // dentro do painel.
      autofocus: true,
      child: SizedBox(
        width: LibraryPanel.width,
        child: BlocBuilder<LibraryCubit, LibraryState>(
          builder: (context, state) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(state.library),
              Expanded(
                child: switch (state.library) {
                  null => const Center(child: Spinner()),
                  final library when _components => _componentList(
                    state,
                    library.components,
                  ),
                  final library => _templateList(state, library.templates),
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _header(Library? library) {
    final c = context.eg;
    final title = _components ? 'Componentes' : 'Templates';
    final count = _components
        ? library?.components.length
        : library?.templates.length;
    return SideHeaderBar(
      children: [
        Expanded(
          child: _searching
              ? SideSearchField(
                  key: const ValueKey('library-search'),
                  query: _query,
                  placeholder: 'Buscar ${title.toLowerCase()}',
                  onQuery: (_) => setState(() {}),
                  onClose: _toggleSearch,
                )
              : SizedBox(
                  height: SideTabs.height,
                  child: Row(
                    children: [
                      const SizedBox(width: EgeonSpace.s2),
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EgeonType.label.copyWith(
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      if (count != null) ...[
                        const SizedBox(width: EgeonSpace.s2),
                        Text(
                          '$count',
                          style: EgeonType.monoMeta.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
        const SizedBox(width: EgeonSpace.s1),
        if (!_searching) ...[
          SideHeaderButton(
            key: const ValueKey('library-search-toggle'),
            icon: EgIcons.search,
            tooltip: 'Buscar ${title.toLowerCase()}',
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: EgeonSpace.s1),
        ],
        SideHeaderButton(
          key: const ValueKey('library-new'),
          icon: EgIcons.plus,
          iconSize: 14,
          tooltip: _components ? 'Novo componente' : 'Novo template',
          onPressed: () =>
              _components ? unawaited(_form(null)) : widget.onTemplate(null),
        ),
        const SizedBox(width: EgeonSpace.s1),
        SideHeaderButton(
          key: const ValueKey('library-close'),
          icon: sideCollapseIcon,
          tooltip: 'Recolher a barra',
          onPressed: context.read<LibraryPanelCubit>().hide,
        ),
      ],
    );
  }

  Widget _componentList(LibraryState state, List<ComponentInfo> all) {
    if (all.isEmpty) {
      return _Empty(
        icon: EgIcons.robot,
        title: 'Nenhum componente salvo ainda',
        text:
            'Um componente é um agente pronto para usar em qualquer bancada: '
            'crie um aqui ou ligue "Salvar como componente" ao criar um agente.',
        action: Button(
          label: 'Novo componente',
          onPressed: () => unawaited(_form(null)),
        ),
      );
    }
    final found = [
      for (final c in all)
        if (_matches([
          c.name,
          c.template.description,
          c.subtitle,
          c.prompt,
          c.template.cmd,
        ]))
          c,
    ];
    return _list([
      for (final component in found)
        ComponentItem(
          key: ValueKey('component-${component.name}'),
          component: component,
          project: widget.project,
          fresh: state.isNew(widget.section, component.name),
          menu: [
            MenuItem(
              'Editar componente…',
              onSelected: () => unawaited(_form(component)),
            ),
            ..._common(
              component.name,
              title: 'Excluir o componente "${component.name}"?',
              message:
                  'Os terminais que já saíram dele continuam nas bancadas.',
            ),
          ],
        ),
    ]);
  }

  Widget _templateList(LibraryState state, List<BenchTemplate> all) {
    if (all.isEmpty) {
      return _Empty(
        icon: EgIcons.linkedNodes,
        title: 'Nenhum template salvo ainda',
        text:
            'Um template guarda os terminais de uma bancada, o lugar de cada '
            'um e as ligações: monte um aqui ou escolha "Salvar como template" '
            'no menu de uma bancada.',
        action: Button(
          label: 'Novo template',
          onPressed: () => widget.onTemplate(null),
        ),
      );
    }
    final found = [
      for (final t in all)
        if (_matches([t.name, for (final card in t.cards) card.id])) t,
    ];
    return _list([
      for (final template in found)
        TemplateItem(
          key: ValueKey('template-${template.name}'),
          template: template,
          fresh:
              state.isNew(widget.section, template.name) ||
              template.name == widget.highlight,
          menu: [
            MenuItem(
              'Editar template…',
              onSelected: () => widget.onTemplate(template.name),
            ),
            ..._common(
              template.name,
              title: 'Excluir o template "${template.name}"?',
              message: 'As bancadas criadas com ele continuam como estão.',
            ),
          ],
        ),
    ]);
  }

  List<MenuElement> _common(
    String name, {
    required String title,
    required String message,
  }) => [
    MenuItem(
      'Duplicar',
      onSelected: () => unawaited(_cubit.duplicate(widget.section, name)),
    ),
    const MenuSeparator(),
    MenuItem(
      'Excluir',
      danger: true,
      onSelected: () => unawaited(_remove(name, title, message)),
    ),
  ];

  Widget _list(List<Widget> items) => items.isEmpty
      ? Padding(
          padding: const EdgeInsets.all(EgeonSpace.s6),
          child: Text(
            'Nada com esse texto.',
            textAlign: TextAlign.center,
            style: _hint(context),
          ),
        )
      : ListView.separated(
          padding: const EdgeInsets.all(EgeonSpace.s2),
          itemCount: items.length,
          itemBuilder: (_, i) => items[i],
          // O fio começa onde o texto começa, depois da figura.
          separatorBuilder: (context, _) => Padding(
            padding: EdgeInsets.only(
              left: _components
                  ? ComponentItem.textStart
                  : TemplateItem.textStart,
              right: 10,
            ),
            child: SizedBox(
              height: 1,
              child: ColoredBox(color: context.eg.lineSubtle),
            ),
          ),
        );

  bool _matches(List<String?> texts) {
    final query = _query.text.trim().toLowerCase();
    return texts.nonNulls.join(' ').toLowerCase().contains(query);
  }

  /// O formulário de um componente novo ou do [component]; o que ele gravou
  /// fica em destaque na lista.
  Future<void> _form(ComponentInfo? component) async {
    final cubit = _cubit;
    final name = component?.kind == NodeKind.shell
        ? await showShellComponentForm(context, name: component!.name)
        : await showAgentComponentForm(context, name: component?.name);
    if (name != null) cubit.saved(widget.section, name);
  }

  Future<void> _remove(String name, String title, String message) async {
    final cubit = _cubit;
    final confirmed = await confirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: 'Excluir',
      destructive: true,
    );
    if (confirmed) await cubit.remove(widget.section, name);
  }
}

TextStyle _hint(BuildContext context) => EgeonType.small.copyWith(
  color: context.eg.textMuted,
  decoration: TextDecoration.none,
);

/// A parte ainda sem nada salvo.
class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final EgIconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s6,
      vertical: EgeonSpace.s8,
    ),
    child: Column(
      spacing: EgeonSpace.s3,
      children: [
        EgIcon(icon, size: 32, color: context.eg.accent),
        Text(
          title,
          textAlign: TextAlign.center,
          style: EgeonType.label.copyWith(
            fontWeight: FontWeight.w600,
            color: context.eg.textPrimary,
            decoration: TextDecoration.none,
          ),
        ),
        Text(text, textAlign: TextAlign.center, style: _hint(context)),
        ?action,
      ],
    ),
  );
}
