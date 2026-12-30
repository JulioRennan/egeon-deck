import 'dart:ui';

import 'package:egeon_client/features/node/card/domain/entities/card_activity.dart';

import '../../theme/egeon_colors.dart';
import '../widgets/eg/status.dart';

/// O estado do DS para o que o core diz que o terminal está fazendo. Nome de
/// estado que este app não conhece vale pela regra de atenção, que é do core.
Status cardStatus(CardActivity activity) => switch (activity.state) {
  'starting' || 'working' => Status.running,
  'waiting' => Status.success,
  'asking' => Status.attention,
  'background' => Status.background,
  'awaiting' => Status.waiting,
  'retrying' => Status.retrying,
  'failed' => Status.danger,
  'dead' => Status.dead,
  _ => activity.needsAttention ? Status.attention : Status.idle,
};

/// A cor do estado na etiqueta e na bolinha do avatar.
Color cardStatusColor(EgeonColors c, Status status) => switch (status) {
  Status.attention => c.attention,
  Status.running || Status.retrying => c.running,
  Status.success => c.success,
  Status.background || Status.waiting => c.waiting,
  Status.danger => c.danger,
  Status.ready => c.textSecondary,
  Status.idle => c.textDisabled,
  Status.dead => c.lineStrong,
};
