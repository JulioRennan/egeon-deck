import 'package:flutter/widgets.dart';

import '../../domain/entities/permission_request.dart';
import '../cubit/chat_conversation_cubit.dart';
import 'permission_tray.dart';

/// Uma faixa por pedido de permissão em aberto, na ordem do core (dois agentes
/// pedindo ao mesmo tempo): é o que o composer, do chat e do canvas, leva acima
/// do campo. [framed] é a faixa solta, fora dele.
List<Widget> permissionTrays(
  ChatConversationState state,
  ChatConversationCubit cubit, {
  bool framed = false,
}) => [
  for (final permission in state.permissions)
    permissionTray(permission, state, cubit, framed: framed),
];

/// A faixa de um pedido só.
Widget permissionTray(
  PermissionRequest permission,
  ChatConversationState state,
  ChatConversationCubit cubit, {
  bool framed = false,
}) => PermissionTray(
  key: ValueKey('permission-${permission.id}'),
  request: permission,
  framed: framed,
  // Quem pediu, pelo endereço que o core manda; sem participante com ele, o
  // próprio endereço.
  agentName:
      state.participants
          .where(
            (p) => p.address == permission.address || p.id == permission.agent,
          )
          .firstOrNull
          ?.id ??
      permission.address ??
      permission.agent ??
      'agente',
  onAnswer: cubit.answer,
  onChoose: cubit.choose,
  onAnswerAll: cubit.answerAll,
);
