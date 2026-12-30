import 'dart:async';

import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';

/// Escrever uma skill, ou editar a [name].
class SkillFormPage extends StatefulWidget {
  const SkillFormPage({this.name, super.key});

  final String? name;

  @override
  State<SkillFormPage> createState() => _SkillFormPageState();
}

class _SkillFormPageState extends State<SkillFormPage> {
  final _skills = inject<SkillsRepository>();
  final _name = TextEditingController();
  final _about = TextEditingController();
  final _body = TextEditingController();
  var _global = false;
  var _busy = false;

  /// O que já existe; nulo numa nova ou enquanto lê.
  SkillDocument? _now;

  @override
  void initState() {
    super.initState();
    if (widget.name case final name?) unawaited(_read(name));
  }

  Future<void> _read(String name) async {
    final ok = await attempt(context, () async {
      final now = await _skills.read(name);
      if (!mounted) return;
      setState(() {
        _now = now;
        _name.text = now.name;
        _about.text = now.description;
        _body.text = now.body;
        _global = now.global;
      });
    });
    if (!ok && mounted) await Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => _skills.save(
        name: _name.text.trim(),
        previous: widget.name,
        description: _about.text.trim(),
        global: _global,
        files: [
          SkillFile(SkillFile.main, _body.text),
          for (final file in _now?.files ?? const <SkillFile>[])
            if (file.path != SkillFile.main) file,
        ],
        look: _now?.look,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    // Renomeada, a tela dela embaixo procura um nome que não existe mais.
    final renamed = widget.name != null && widget.name != _name.text.trim();
    final navigator = Navigator.of(context);
    await navigator.maybePop();
    if (renamed) await navigator.maybePop();
  }

  @override
  Widget build(BuildContext context) => Screen(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenBar(title: widget.name == null ? 'Nova skill' : 'Editar skill'),
        if (widget.name != null && _now == null)
          const Expanded(child: Center(child: Spinner(size: 24)))
        else ...[
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Labeled(
                  label: 'Nome',
                  child: Entry(
                    key: const ValueKey('skill-name'),
                    controller: _name,
                    placeholder: 'revisao-de-codigo',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 16),
                Labeled(
                  label: 'Quando usar',
                  hint: 'É por aqui que o agente decide abrir a skill',
                  child: Entry(
                    controller: _about,
                    placeholder: 'Use ao revisar um pull request',
                    lines: 4,
                    capitalize: true,
                  ),
                ),
                const SizedBox(height: 16),
                Labeled(
                  label: 'O que ela ensina',
                  child: Entry(
                    controller: _body,
                    placeholder: 'Os passos, em Markdown',
                    lines: 16,
                    capitalize: true,
                  ),
                ),
                const SizedBox(height: 8),
                ToggleRow(
                  title: 'Global',
                  detail: 'Vale em todas as bancadas',
                  on: _global,
                  onChanged: (on) => setState(() => _global = on),
                ),
              ],
            ),
          ),
          Footer(
            child: TouchButton(
              tall: true,
              key: const ValueKey('save-skill'),
              label: widget.name == null ? 'Criar skill' : 'Salvar',
              kind: TouchKind.primary,
              loading: _busy,
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () => unawaited(_save()),
            ),
          ),
        ],
      ],
    ),
  );
}
