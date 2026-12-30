import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';

const front = {
  'id': 'front',
  'address': 'deck/front',
  'is_agent': true,
  'role': null,
};

ChatBlock imagePrompt(int i, {int images = 1, String text = ''}) =>
    ChatBlock.fromMap({...prompt(i).raw, 'text': text, 'images': images});

ChatBlock prompt(int i, {bool pending = false, bool held = false}) =>
    ChatBlock.fromMap({
      'id': 'p|u$i',
      'message_key': 'p|u$i',
      'kind': 'prompt',
      'first': true,
      'last': true,
      'depth': 0,
      'mention': false,
      'pending': pending,
      if (held) 'held': true,
      'quote': null,
      'at': '1970-01-01T00:16:40.000Z',
      'from': null,
      'text': 'pergunta $i',
      'to': front,
    });

ChatBlock header(int i) => ChatBlock.fromMap({
  'id': 'h|u$i',
  'message_key': 'r|u$i',
  'kind': 'header',
  'first': true,
  'last': false,
  'depth': 0,
  'at': '1970-01-01T00:16:49.000Z',
  'from': front,
  'quote': null,
  'cost': null,
});

ChatBlock prose(int i) => ChatBlock.fromMap({
  'id': 'b|u$i|0',
  'message_key': 'r|u$i',
  'kind': 'prose',
  'first': false,
  'last': true,
  'depth': 0,
  'from': front,
  'blocks': [
    {
      'kind': 'paragraph',
      'spans': [
        {
          'kind': 'text',
          'text':
              'Resposta $i com texto suficiente para a linha ter altura de '
              'verdade, e um pouco mais para quebrar em duas linhas na bolha.',
        },
      ],
    },
  ],
});

/// [count] conversas, numeradas a partir de [start]: um prompt seu e a resposta
/// do agente, cada uma.
List<ChatBlock> conversation(int count, {int start = 0}) => [
  for (var i = start; i < start + count; i++) ...[
    prompt(i),
    header(i),
    prose(i),
  ],
];

// O `status` é o que o core manda na linha de baixo: o estado, ou o papel
// quando está parado.
const frontInfo = ChatParticipantInfo(
  id: 'front',
  address: 'deck/front',
  isAgent: true,
  activity: 'working',
  status: 'trabalhando…',
  statusTone: StatusTone.agent,
);
const backInfo = ChatParticipantInfo(
  id: 'back',
  address: 'deck/back',
  isAgent: true,
  role: 'revisor',
  status: 'revisor',
);
const shellInfo = ChatParticipantInfo(
  id: 'sh1',
  address: 'deck/sh1',
  isAgent: false,
);
