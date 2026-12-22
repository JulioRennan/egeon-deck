import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/step_dialog.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/new_bench.dart';
import '../../domain/errors/workbench_error.dart';
import '../cubit/new_bench_branch_cubit.dart';
import '../cubit/new_bench_cubit.dart';
import 'new_bench_projects.dart';
import 'new_bench_templates.dart';
import 'new_bench_worktree.dart';

/// A janela "Nova bancada", em dois passos: o projeto, e onde e com o que ela
/// nasce. Com [projectId] abre já no segundo. Ela mesma cria: o que o git
/// recusar aparece dentro dela, com o que foi escrito no lugar.
///
/// Enquanto cria, Esc e o clique fora não fecham: a criação seguiria sem a
/// janela e a recusa do git não teria onde aparecer.
Future<void> showNewBenchDialog(BuildContext context, {String? projectId}) {
  var creating = false;
  return showFormDialog<void>(
    context,
    canDismiss: () => !creating,
    builder: (_, close) => MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => inject<NewBenchCubit>(projectId)),
        BlocProvider(create: (_) => inject<NewBenchBranchCubit>()),
      ],
      child: _Body(close: close, onCreating: (now) => creating = now),
    ),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.close, required this.onCreating});

  final VoidCallback close;
  final ValueChanged<bool> onCreating;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _name = TextEditingController();
  final _branch = TextEditingController();
  final _scroll = ScrollController();
  String? _template;
  var _worktree = true;
  String? _base;

  @override
  void dispose() {
    _name.dispose();
    _branch.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// O projeto está lido: os campos da worktree partem do que o core sugere. O
  /// nome e o template são da pessoa e sobrevivem à troca de projeto.
  void _fill(BuildContext context, NewBenchFilling state) {
    final info = state.info;
    _branch.text = info.suggestedBranch;
    context.read<NewBenchBranchCubit>().start(
      state.project.id,
      info.suggestedBranch,
    );
    setState(() {
      _worktree = info.isGit || state.project.isMulti;
      _base = info.base;
      if (!state.templates.any((t) => t.name == _template)) _template = null;
    });
  }

  /// Espera a resposta sobre a branch: sem ela, a bancada abriria numa que já
  /// existe antes de o aviso aparecer.
  bool _canCreate(NewBenchReady state, NewBenchBranchState branch) {
    if (!_worktree) return true;
    return state.info.isGit &&
        switch (branch) {
          NewBranchFree() || NewBranchExists() => true,
          NewBranchEmpty() ||
          NewBranchAsking() ||
          NewBranchInUse() ||
          NewBranchClash() ||
          NewBranchInvalid() => false,
        };
  }

  void _create(BuildContext context) {
    final state = context.read<NewBenchCubit>().state;
    if (state is! NewBenchReady ||
        !_canCreate(state, context.read<NewBenchBranchCubit>().state)) {
      return;
    }
    final name = _name.text.trim();
    context.read<NewBenchCubit>().create(
      branch: _worktree ? _branch.text.trim() : null,
      base: _base,
      name: name.isEmpty ? null : name,
      template: _template,
    );
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<NewBenchCubit, NewBenchState>(
        listener: (context, state) {
          widget.onCreating(state is NewBenchCreating);
          return switch (state) {
            NewBenchFilling() => _fill(context, state),
            NewBenchDone() => widget.close(),
            // A faixa do erro nasce no topo, e quem criou pode estar no pé.
            NewBenchFailed() => _scroll.jumpTo(0),
            _ => null,
          };
        },
        builder: (context, state) {
          final cubit = context.read<NewBenchCubit>();
          final branch = context.watch<NewBenchBranchCubit>().state;
          final choosing = state is! NewBenchSetup;
          return StepDialog(
            title: 'Nova bancada',
            subtitle: 'Escolha onde ela nasce. O nome é opcional.',
            steps: const ['Projeto', 'Worktree'],
            current: choosing ? 0 : 1,
            footer: switch (state) {
              NewBenchReady() => _summary(state, branch),
              NewBenchSetup() => '',
              _ => 'Clique num projeto para seguir',
            },
            actions: choosing
                ? [
                    Button(
                      label: 'Cancelar',
                      kind: ButtonKind.ghost,
                      onPressed: widget.close,
                    ),
                  ]
                : [
                    Button(
                      label: 'Voltar',
                      kind: ButtonKind.ghost,
                      onPressed: state is NewBenchCreating ? null : cubit.back,
                    ),
                    Button(
                      label: switch (state) {
                        NewBenchFailed() => 'Tentar de novo',
                        NewBenchCreating() => 'Criando…',
                        _ => 'Criar bancada',
                      },
                      kind: ButtonKind.primary,
                      onPressed:
                          state is NewBenchReady &&
                              state is! NewBenchCreating &&
                              _canCreate(state, branch)
                          ? () => _create(context)
                          : null,
                    ),
                  ],
            child: switch (state) {
              NewBenchChoosing(:final groups, :final selected) =>
                NewBenchProjects(
                  groups: groups,
                  selected: selected,
                  onPick: cubit.choose,
                ),
              NewBenchDone() => const SizedBox.shrink(),
              NewBenchSetup() => _setup(context, state, branch),
            },
          );
        },
      );

  String _summary(NewBenchReady state, NewBenchBranchState branch) {
    final all = state.info.repos.length;
    final reopened = branch is NewBranchExists ? branch.reopens.length : 0;
    final where = !_worktree
        ? 'Em ${state.info.folder}'
        : all > 1
        ? switch (reopened) {
            0 => 'Em $all worktrees novas',
            _ when reopened < all => 'Em $all worktrees, $reopened já no disco',
            _ => 'Nas $all worktrees que já existem',
          }
        : reopened > 0
        ? 'Na worktree que já existe'
        : 'Numa worktree nova';
    return _template == null ? where : '$where, com $_template';
  }

  Widget _setup(
    BuildContext context,
    NewBenchSetup state,
    NewBenchBranchState branch,
  ) => SingleChildScrollView(
    controller: _scroll,
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s6,
      vertical: EgeonSpace.s4,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...switch (state) {
          NewBenchFailed(:final error) || NewBenchUnread(:final error) => [
            _Failure(error),
            const SizedBox(height: 14),
          ],
          _ => const <Widget>[],
        },
        _Project(
          state: state,
          onSwap: state is NewBenchCreating
              ? null
              : context.read<NewBenchCubit>().back,
        ),
        const SizedBox(height: 14),
        ...switch (state) {
          NewBenchReading() => const [
            Padding(
              padding: EdgeInsets.all(EgeonSpace.s6),
              child: Center(child: Spinner()),
            ),
          ],
          NewBenchUnread() => const <Widget>[],
          NewBenchReady(:final info, :final project, :final templates) => [
            const _Heading('Nome', 'opcional'),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('new-bench-name'),
              controller: _name,
              placeholder: 'Opcional',
              autofocus: true,
              onSubmitted: (_) => _create(context),
            ),
            const SizedBox(height: 14),
            NewBenchWorktree(
              info: info,
              isMulti: project.isMulti,
              on: _worktree,
              onToggle: (on) => setState(() => _worktree = on),
              controller: _branch,
              branch: branch,
              onBranch: context.read<NewBenchBranchCubit>().setBranch,
              onSubmitted: () => _create(context),
              base: _base,
              onBase: (base) => setState(() => _base = base),
            ),
            const SizedBox(height: 14),
            const _Heading(
              'Template',
              'opcional · os agentes e terminais com que a bancada já nasce',
            ),
            const SizedBox(height: 10),
            NewBenchTemplates(
              templates: templates,
              chosen: _template,
              onChoose: (name) => setState(() => _template = name),
            ),
          ],
        },
      ],
    ),
  );
}

/// O título de um grupo do passo 2, com o apoio ao lado.
class _Heading extends StatelessWidget {
  const _Heading(this.title, this.hint);

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        title,
        style: EgeonType.label.copyWith(
          color: context.eg.textPrimary,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
      const SizedBox(width: EgeonSpace.s2),
      Flexible(
        child: Text(
          hint,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            color: context.eg.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ],
  );
}

/// O projeto escolhido no passo 1, com "Trocar".
class _Project extends StatelessWidget {
  const _Project({required this.state, required this.onSwap});

  final NewBenchSetup state;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final project = state.project;
    final group = state.groups
        .where((g) => g.projects.any((p) => p.id == project.id))
        .firstOrNull;
    final where = switch (state) {
      NewBenchReady(:final info) when project.isMulti => [
        info.folder,
        [for (final repo in info.repos) repo.name].join(' + '),
      ].where((part) => part.isNotEmpty).join(' · '),
      // A pasta própria de um multi-projeto é só a dos links: não diz nada.
      _ => project.isMulti ? '' : project.path,
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: EgeonSpace.s3,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          WorkspaceMark(
            name: group?.workspaceName ?? project.name,
            iconPath: group?.icon,
            side: 30,
          ),
          const SizedBox(width: EgeonSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.label.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
                Text(
                  where,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.monoMeta.copyWith(
                    fontWeight: FontWeight.w400,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: EgeonSpace.s3),
          Button(
            label: 'Trocar',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: onSwap,
          ),
        ],
      ),
    );
  }
}

/// A faixa vermelha do topo: o que não deu, o texto do git e o que foi feito
/// das worktrees dos outros repositórios.
class _Failure extends StatelessWidget {
  const _Failure(this.error);

  final WorkbenchError error;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (title, output, after) = switch (error) {
      NewBenchRefused(:final failure) => (
        'Não deu para criar a worktree em ${failure.repo}',
        failure.output,
        _after(failure),
      ),
      WorkbenchRefused(:final message) => (
        'Não deu para criar a bancada',
        message,
        null,
      ),
      WorkbenchOffline() => ('Sem conexão com o core', 'Tente de novo.', null),
    };
    return NoticeBanner(
      key: const ValueKey('new-bench-failure'),
      tone: BannerTone.danger,
      icon: EgIcons.alert,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: EgeonSpace.s1),
          Text(
            output,
            style: EgeonType.monoMeta.copyWith(
              fontWeight: FontWeight.w400,
              color: c.textSecondary,
            ),
          ),
          if (after != null) ...[
            const SizedBox(height: EgeonSpace.s1),
            Text(
              after,
              style: EgeonType.caption.copyWith(
                letterSpacing: 0,
                color: c.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _after(NewBenchFailure failure) {
    if (failure.left.isNotEmpty) {
      return 'Não deu para desfazer tudo. Ficou no disco:\n'
          '${failure.left.join('\n')}';
    }
    return switch (failure.undone) {
      [] => 'Nada novo ficou no disco.',
      [final one] => 'A de $one foi desfeita: nada novo ficou no disco.',
      final many =>
        'As de ${many.join(', ')} foram desfeitas: nada novo ficou no '
            'disco.',
    };
  }
}
