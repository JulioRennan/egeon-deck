import '../../../../core/domain/entities/organization.dart';
import '../entities/duo.dart';
import '../entities/duo_job.dart';
import '../entities/duo_profile.dart';
import '../entities/duo_routine.dart';

/// O Duo falando com o core Rust: quem decide é ele. Falha como `DuoError`.
abstract interface class DuoRepository {
  Stream<List<Duo>> watch();

  /// Os projetos e as bancadas de que as tarefas falam pelo id.
  Stream<Organization> watchOrganization();

  /// Só responde depois que o agente dele respondeu a uma pergunta de teste.
  Future<void> create(DuoProfile profile);
  Future<void> update(DuoProfile profile);
  Future<void> dismiss(String duo);

  Future<void> say(String duo, String text);
  Future<void> answer(String duo, String job, String text);
  Future<void> move(String duo, String job, DuoMove move);
  Future<void> forget(String duo, int fact);

  /// A conversa que está à vista, com o app na frente; nulo, nenhuma. É por
  /// aqui que o core sabe quando a fala dele vira notificação.
  Future<void> look(String? duo);

  /// A conexão voltou: o core esqueceu o que esta janela mostrava.
  Stream<void> reconnections();

  /// Um link da conversa, no navegador do sistema.
  Future<void> openLink(String url);

  /// Sem [routine], nasce uma nova.
  Future<void> saveRoutine(String duo, DuoRoutineForm form, {String? routine});

  /// Roda uma vez, sem guardar nada.
  Future<DuoRoutineTried> tryRoutine(
    String duo,
    DuoRoutineForm form, {
    String? routine,
  });
  Future<void> actOnRoutine(
    String duo,
    String routine,
    DuoRoutineAction action,
  );
}
