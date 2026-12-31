import 'duo_tale.dart';
import 'tales_asking.dart';
import 'tales_calling.dart';
import 'tales_checking.dart';
import 'tales_done.dart';
import 'tales_idle.dart';
import 'tales_planning.dart';
import 'tales_returning.dart';
import 'tales_stuck.dart';
import 'tales_watching.dart';

/// O conjunto do Duo, na ordem em que uma tarefa anda. Estas todo rosto faz; o
/// que é só de cada bicho está em `duoNatures`.
final duoTasks = [
  DuoTask(
    'montando',
    'Montando a lista',
    'o pedido está virando passos',
    planningTales,
  ),
  DuoTask(
    'chamando',
    'Chamando a bancada',
    'a tarefa vai para o time',
    callingTales,
  ),
  DuoTask(
    'acompanhando',
    'Acompanhando a bancada',
    'o time está trabalhando',
    watchingTales,
    rest: (1, 3),
    long: true,
  ),
  DuoTask('conferindo', 'Conferindo', 'uma entrega chegou', checkingTales),
  DuoTask(
    'devolvendo',
    'Devolvendo para corrigir',
    'a entrega não passou',
    returningTales,
  ),
  DuoTask(
    'esperando',
    'Espera o seu sim',
    'ele precisa de uma resposta sua',
    askingTales,
    rest: (1, 1),
  ),
  DuoTask('entregou', 'Entregou', 'a tarefa inteira passou', doneTales),
  DuoTask('travou', 'Travou', 'falta algo que não depende dele', stuckTales),
  DuoTask(
    'folga',
    'Sem tarefa',
    'ninguém pediu nada',
    idleTales,
    rest: (3, 5),
    long: true,
  ),
];

/// Os quadros de cada história em que ele está parado e com as coisas no
/// balcão: é onde a mania pode entrar. A pescaria e o vidro ficam de fora, que
/// lá não tem balcão.
const duoCalm = {
  'mural': [24, 164],
  'mapa': [66, 158],
  'blocos': [130],
  'carta': [95, 152],
  'corneta': [56, 144],
  'bola': [66, 103, 210],
  'cha': [69, 159],
  'cartas': [97, 226],
  'lupa': [163, 222],
  'esteira': [56, 195],
  'frascos': [95, 227],
  'aviao': [102, 158],
  'remendo': [24, 170],
  'plaquinha': [106, 137],
  'escolhas': [127],
  'bau': [34, 131],
  'fogos': [68, 150],
  'bolo': [74, 179],
  'no': [36, 80],
  'porta': [64, 184],
  'cochilo': [21, 102],
  'bolhas': [24, 82],
  'gato': [103, 176],
};
