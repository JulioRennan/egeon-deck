import 'package:egeon_client/features/duo/domain/duo_words.dart';

import '../../domain/entities/duo.dart';
import '../cubit/duo_presence_cubit.dart';
import 'duo_face.dart';

export 'package:egeon_client/features/duo/domain/duo_words.dart';

/// O que ele faz agora, no fim da conversa: o título e a linha de baixo.
(String, String) duoNow(Duo duo, DuoPresenceState presence, DateTime now) =>
    sceneryText(duo, sceneryOf(duo, presence), now);
