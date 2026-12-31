import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/form_dialog.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'skill_editor_dialog.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';

/// Abre uma skill: a do Egeon para editar, as de fora para ler.
void openSkill(BuildContext context, SkillsBoard board, String name) {
  final skill = board.skill(name);
  if (skill == null) return;
  unawaited(
    skill.editable
        ? showSkillEditor(context, name: name, figure: skillFigure(board, name))
        : showSkillInfo(context, skill),
  );
}

/// Instalada no Claude ou do projeto: o core só lê a skill do Egeon, então a janela
/// mostra o que o quadro já traz — nome, descrição e de onde ela vem.
Future<void> showSkillInfo(BuildContext context, SkillEntry skill) {
  final origin = switch (skill.source) {
    SkillSource.imported =>
      'Instalada no Claude${skill.config == null ? '' : ', em ${skill.config}'}: o CLI '
          'do terminal já a carrega sozinho.',
    SkillSource.repo =>
      'Do projeto (.claude/skills): o CLI já a carrega '
          'sozinho.',
    SkillSource.egeon => 'Da biblioteca do Egeon.',
  };
  return messageDialog(
    context,
    title: skill.name,
    message: [
      if (skill.description.isNotEmpty) skill.description,
      origin,
      'Só leitura: ela se edita na pasta de onde vem. Dá para desligar na '
          'bancada ou num terminal.',
    ].join('\n\n'),
  );
}
