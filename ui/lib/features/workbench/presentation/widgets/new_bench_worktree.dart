import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/select.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/workbench/domain/entities/new_bench.dart';
import '../cubit/new_bench_branch_cubit.dart';

/// O bloco "Criar numa worktree nova": o interruptor, a branch e de onde ela
/// sai, e os avisos do que o core leu dos repositórios.
class NewBenchWorktree extends StatelessWidget {
  const NewBenchWorktree({
    required this.info,
    required this.isMulti,
    required this.on,
    required this.onToggle,
    required this.controller,
    required this.branch,
    required this.onBranch,
    required this.onSubmitted,
    required this.base,
    required this.onBase,
    super.key,
  });

  final NewBenchInfo info;

  /// Multi-projeto só abre em worktree (ADR-065): não há o que desligar.
  final bool isMulti;
  final bool on;
  final ValueChanged<bool> onToggle;
  final TextEditingController controller;
  final NewBenchBranchState branch;
  final ValueChanged<String> onBranch;
  final VoidCallback onSubmitted;

  /// Nula, cada repositório parte da branch em que está.
  final String? base;
  final ValueChanged<String?> onBase;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hint = EgeonType.caption.copyWith(
      letterSpacing: 0,
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    final dirty = [
      for (final repo in info.repos)
        if (repo.modified > 0) repo,
    ];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s4,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Criar numa worktree nova',
                      style: EgeonType.label.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: EgeonSpace.s05),
                    Text(_hint(), style: hint),
                  ],
                ),
              ),
              const SizedBox(width: EgeonSpace.s3),
              // Travado e ligado, o interruptor pareceria desligado.
              if (isMulti)
                Text('Sempre ligada', style: hint)
              else
                Semantics(
                  label: 'Criar numa worktree nova',
                  child: Toggle(
                    key: const ValueKey('new-bench-worktree'),
                    on: on,
                    onChanged: info.isGit ? onToggle : null,
                  ),
                ),
            ],
          ),
          if (on && info.isGit) ...[
            const SizedBox(height: EgeonSpace.s3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('new-bench-branch'),
                    controller: controller,
                    label: 'Branch',
                    mono: true,
                    invalid: switch (branch) {
                      NewBranchInUse() ||
                      NewBranchClash() ||
                      NewBranchInvalid() => true,
                      NewBranchEmpty() ||
                      NewBranchAsking() ||
                      NewBranchFree() ||
                      NewBranchExists() => false,
                    },
                    onChanged: onBranch,
                    onSubmitted: (_) => onSubmitted(),
                  ),
                ),
                const SizedBox(width: 10),
                Select<String?>(
                  key: const ValueKey('new-bench-base'),
                  label: 'A partir de',
                  mono: true,
                  width: 190,
                  value: base,
                  // A que já existe em todos não sai de lugar nenhum.
                  onChanged: _existing < info.repos.length ? onBase : null,
                  options: [
                    if (info.base == null)
                      const SelectOption(null, 'a atual de cada um'),
                    for (final name in info.bases) SelectOption(name, name),
                  ],
                ),
              ],
            ),
            ..._branchNote(context),
          ],
          if (on && dirty.isNotEmpty) ...[
            const SizedBox(height: EgeonSpace.s3),
            NoticeBanner(
              key: const ValueKey('new-bench-dirty'),
              tone: BannerTone.attention,
              icon: EgIcons.alert,
              child: Text.rich(_dirty(dirty)),
            ),
          ],
          if (!on && info.here > 0) ...[
            const SizedBox(height: EgeonSpace.s3),
            NoticeBanner(
              key: const ValueKey('new-bench-shared'),
              tone: BannerTone.attention,
              icon: EgIcons.alert,
              child: Text(
                '${info.here == 1 ? '1 bancada já trabalha' : '${info.here} bancadas já trabalham'} '
                'nesta pasta. Sem worktree, os agentes de todas mexem nos '
                'mesmos arquivos.',
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Em quantos repositórios a branch já está lá.
  int get _existing => switch (branch) {
    NewBranchExists(:final repos, :final reopens) =>
      repos.length + reopens.length,
    _ => 0,
  };

  /// O que acontece com a branch que já existe, uma frase por situação.
  String _existsText(NewBranchExists state) {
    final NewBranchExists(:branch, :repos, :reopens) = state;
    final everywhere = info.repos.length;
    return [
      if (reopens.isNotEmpty)
        everywhere == 1
            ? 'Já existe uma worktree desta branch em ${reopens.first.path}: a '
                  'bancada abre nela.'
            : 'Já existe worktree desta branch para '
                  '${_join([for (final r in reopens) '${r.repo} (${r.path})'])}'
                  ': a bancada abre ${reopens.length == 1 ? 'nela' : 'nelas'}.',
      if (repos.isNotEmpty)
        repos.length < everywhere
            ? 'A branch $branch já existe em ${_join(repos)}: lá a worktree '
                  'abre nela.'
            : 'A branch $branch já existe: a worktree abre nela.',
    ].join(' ');
  }

  String _hint() {
    if (!info.isGit) {
      return 'Só dá para criar worktree num repositório git.';
    }
    if (isMulti) {
      final names = _join([for (final repo in info.repos) repo.name]);
      final skipped = switch (info.skipped) {
        [] => '',
        [final one] => ' $one não é repositório git e fica de fora.',
        final many =>
          ' ${_join(many)} não são repositórios git e ficam de fora.',
      };
      return 'Uma em cada repositório do projeto ($names), na mesma branch.'
          '$skipped';
    }
    return on
        ? 'Pasta e branch próprias: o que já está aberto no projeto não é '
              'tocado.'
        : 'Desligado, a bancada abre na pasta do projeto, nas branches de '
              'agora.';
  }

  /// A linha embaixo dos campos, com o nome livre para usar: aviso na branch
  /// que já existe, vermelha na que não dá para abrir.
  List<Widget> _branchNote(BuildContext context) {
    final c = context.eg;
    final (text, available, color) = switch (branch) {
      final NewBranchExists state => (
        _existsText(state),
        state.available,
        c.attention,
      ),
      NewBranchInUse(:final branch, :final repos, :final available) => (
        'A branch $branch já está em uso em ${_join(repos)}.',
        available,
        c.danger,
      ),
      NewBranchClash(:final other, :final available) => (
        'Já existe a branch $other, que só difere em maiúsculas.',
        available,
        c.danger,
      ),
      NewBranchInvalid(:final branch) => (
        'O git não aceita "$branch" como nome de branch.',
        null,
        c.danger,
      ),
      NewBranchEmpty() ||
      NewBranchAsking() ||
      NewBranchFree() => (null, null, c.danger),
    };
    if (text == null) return const [];
    return [
      const SizedBox(height: EgeonSpace.s2),
      Row(
        children: [
          Expanded(
            child: Text(
              text,
              key: const ValueKey('new-bench-branch-note'),
              style: EgeonType.caption.copyWith(
                letterSpacing: 0,
                color: color,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (available != null) ...[
            const SizedBox(width: 10),
            Button(
              label: 'Usar $available',
              size: ButtonSize.sm,
              onPressed: () {
                controller.text = available;
                onBranch(available);
              },
            ),
          ],
        ],
      ),
    ];
  }

  TextSpan _dirty(List<NewBenchRepo> repos) {
    return TextSpan(
      children: [
        for (final repo in repos) ...[
          TextSpan(
            text: repo.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(
            text:
                ' tem ${repo.modified == 1 ? '1 arquivo alterado' : '${repo.modified} arquivos alterados'} '
                'em ${repo.branch}. ',
          ),
        ],
        TextSpan(
          text: _existing > 0
              ? 'As alterações não vão para a worktree: ficam na pasta do '
                    'projeto.'
              : 'A worktree nasce ${base == null ? 'da branch atual' : 'de $base'} '
                    'sem as alterações: elas ficam na pasta do projeto.',
        ),
      ],
    );
  }
}

String _join(List<String> names) => names.length < 2
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
