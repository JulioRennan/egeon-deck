import 'duo_quirks.dart';
import 'duo_tale.dart';
import 'natures_fire.dart';
import 'natures_heads.dart';
import 'natures_magic.dart';
import 'natures_sea.dart';
import 'natures_stone.dart';
import 'natures_wings.dart';
import 'natures_woods.dart';

/// O jeito de cada bicho: a mania que escapa no meio das cenas longas e a
/// história que é só dele. As cenas de cada estado, todos fazem.
final duoNatures = <String, DuoNature>{
  for (final (face, tale) in [
    ('dragao', marshmallowTale),
    ('hidra', threeMouthsTale),
    ('unicornio', donutsTale),
    ('kitsune', leafTale),
    ('grifo', lightDotTale),
    ('kraken', eightArmsTale),
    ('fenix', ashesTale),
    ('pegaso', flyAroundTale),
    ('cerbero', shiftsTale),
    ('minotauro', mazeTale),
    ('coruja-lunar', moonsTale),
    ('esfinge', riddleTale),
    ('yeti', snowmanTale),
    ('gargula', dovecoteTale),
    ('cocatriz', mirrorTale),
    ('jackalope', lostPencilTale),
    ('caranguejo', paperChainTale),
    ('slime', twoOfMeTale),
    ('agua-viva', deepLightTale),
    ('nuvem-maga', wrongSpellTale),
    ('besouro', sunBallTale),
    ('cogumelo', gardenTale),
    ('fantasminha', booTale),
    ('dragaozinho', shellTale),
  ])
    face: DuoNature(duoQuirks[face]!, [tale]),
};
