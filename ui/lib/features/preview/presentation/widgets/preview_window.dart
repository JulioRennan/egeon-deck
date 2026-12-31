import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/preview_source.dart';
import '../page/preview_view.dart';

/// A janela de prévia que o agente abre com `egeon preview` (decisão 101):
/// só as abas dela e a [PreviewView]. É do agente, como no Claude Desktop:
/// quem usa lê ou fecha, e nada aqui leva a outro modo.
class PreviewWindow extends StatelessWidget {
  const PreviewWindow({
    required this.workbenchId,
    required this.tabs,
    required this.active,
    required this.openerOf,
    required this.onSelect,
    required this.onClose,
    required this.onNavigate,
    this.onTalkTo,
    super.key,
  });

  final String workbenchId;
  final List<String> tabs;
  final String? active;

  /// Quem abriu cada aba: o risco na cor dele e o que a prévia segue.
  final String? Function(String tab) openerOf;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onClose;

  /// A aba [from] passou a ser o endereço [to] (a barra da prévia web).
  final void Function(String from, String to) onNavigate;

  /// Abre a conversa com o agente de um pedido.
  final ValueChanged<String>? onTalkTo;

  @override
  Widget build(BuildContext context) {
    final active = this.active;
    return ColoredBox(
      key: const ValueKey('preview-window'),
      color: context.eg.obsidian,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WindowTabs(
            tabs: tabs,
            active: active,
            openerOf: openerOf,
            onSelect: onSelect,
            onClose: onClose,
          ),
          Expanded(
            child: active == null
                ? const SizedBox.shrink()
                : PreviewView(
                    key: ValueKey('window-$active'),
                    workbenchId: workbenchId,
                    tab: active,
                    opener: openerOf(active),
                    onNavigate: (to) => onNavigate(active, to),
                    onMissing: () => onClose(active),
                    onTalkTo: onTalkTo,
                  ),
          ),
        ],
      ),
    );
  }
}

class _WindowTabs extends StatelessWidget {
  const _WindowTabs({
    required this.tabs,
    required this.active,
    required this.openerOf,
    required this.onSelect,
    required this.onClose,
  });

  final List<String> tabs;
  final String? active;
  final String? Function(String tab) openerOf;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onClose;

  @override
  Widget build(BuildContext context) => Container(
    height: EgeonEditorSize.tabBar,
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.eg.lineSubtle)),
    ),
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final t in tabs)
          _WindowTab(
            key: ValueKey('window-tab-$t'),
            tab: t,
            active: t == active,
            agent: openerOf(t),
            onPressed: () => onSelect(t),
            onClose: () => onClose(t),
          ),
      ],
    ),
  );
}

/// Uma aba da janela: o olho (ou o globo), o nome e o ×; a ativa com fundo
/// `graphite` e o risco de 2 em cima na cor do agente que a abriu.
class _WindowTab extends StatelessWidget {
  const _WindowTab({
    required this.tab,
    required this.active,
    required this.agent,
    required this.onPressed,
    required this.onClose,
    super.key,
  });

  final String tab;
  final bool active;
  final String? agent;
  final VoidCallback onPressed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = this.agent;
    final source = PreviewSource.of(tab);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: tab,
      builder: (context, s) => Container(
        height: EgeonEditorSize.tabBar,
        padding: const EdgeInsets.only(left: EgeonSpace.s3, right: 6),
        decoration: BoxDecoration(
          color: active ? c.graphite : EgeonColors.clear,
          border: Border(
            right: BorderSide(color: c.lineSubtle),
            top: BorderSide(
              width: 2,
              color: active && agent != null
                  ? agentIdentity(agent).color(c)
                  : EgeonColors.clear,
            ),
          ),
        ),
        child: Row(
          spacing: EgeonSpace.s2,
          children: [
            EgIcon(
              source is PreviewUrl ? EgIcons.globe : EgIcons.eye,
              size: EgIconSize.sm,
              color: c.textSecondary,
            ),
            Text(
              source.title,
              style: EgeonType.small.copyWith(
                color: active || s.hovered ? c.textPrimary : c.textSecondary,
              ),
            ),
            SizedBox(
              width: EgeonEditorSize.tabClose,
              height: EgeonEditorSize.tabClose,
              child: active || s.hovered
                  ? Pressable(
                      onPressed: onClose,
                      semanticLabel: 'Fechar',
                      builder: (context, x) => Container(
                        decoration: BoxDecoration(
                          color: x.hovered
                              ? EgeonColors.overlay8
                              : EgeonColors.clear,
                          borderRadius: BorderRadius.circular(EgeonRadius.xs),
                        ),
                        alignment: Alignment.center,
                        child: EgIcon(
                          EgIcons.x,
                          size: EgIconSize.xs,
                          color: c.textSecondary,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
