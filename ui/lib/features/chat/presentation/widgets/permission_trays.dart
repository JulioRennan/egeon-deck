import 'package:flutter/widgets.dart';

import '../../domain/entities/permission_request.dart';
import '../cubit/chat_conversation_cubit.dart';
import 'permission_tray.dart';

/// Uma faixa por pedido de permissão em aberto, na ordem do core (dois agentes
/// pedindo ao mesmo tempo): é o que o composer, do chat e do canvas, leva acima
/// do campo. [stacked], os botões vão embaixo do texto: em coluna estreita.
List<Widget> permissionTrays(
  ChatConversationState state,
  ChatConversationCubit cubit, {
  bool stacked = false,
}) => [
  for (final permission in state.permissions)
    permissionTray(permission, state, cubit, stacked: stacked),
];

/// A faixa de um pedido só.
Widget permissionTray(
  PermissionRequest permission,
  ChatConversationState state,
  ChatConversationCubit cubit, {
  bool stacked = false,
}) => PermissionTray(
  key: ValueKey('permission-${permission.id}'),
  request: permission,
  stacked: stacked,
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
