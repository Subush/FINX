import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repositories/practical_repository.dart';
import 'data/repositories/question_repository.dart';
import 'data/repositories/study_repository.dart';
import 'data/repositories/syllabus_repository.dart';
import 'data/repositories/vault_repository.dart';
import 'state/app_controller.dart';
import 'state/pomodoro_controller.dart';
import 'state/practical_controller.dart';
import 'state/pyq_controller.dart';
import 'state/study_controller.dart';
import 'state/syllabus_controller.dart';
import 'state/vault_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final syllabusRepo = SyllabusRepository();
  final questionRepo = QuestionRepository();
  final practicalRepo = PracticalRepository();
  final vaultRepo = VaultRepository();
  final studyRepo = StudyRepository();

  final appCtrl = AppController();
  final syllabusCtrl = SyllabusController(syllabusRepo, studyRepo);
  final pyqCtrl = PyqController(questionRepo);
  final pracCtrl = PracticalController(practicalRepo);
  final vaultCtrl = VaultController(vaultRepo);
  final studyCtrl = StudyController(studyRepo);
  final pomoCtrl = PomodoroController(studyRepo);

  void showMutationError(String message) {
    final messenger = FinxApp.scaffoldMessengerKey.currentState;
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  syllabusCtrl.onMutationError = showMutationError;
  pyqCtrl.onMutationError = showMutationError;
  vaultCtrl.onMutationError = showMutationError;

  pomoCtrl.onSessionLogged = () {
    studyCtrl.loadSessions();
    syllabusCtrl.loadAll();
  };

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appCtrl),
        ChangeNotifierProvider.value(value: syllabusCtrl),
        ChangeNotifierProvider.value(value: pyqCtrl),
        ChangeNotifierProvider.value(value: pracCtrl),
        ChangeNotifierProvider.value(value: vaultCtrl),
        ChangeNotifierProvider.value(value: studyCtrl),
        ChangeNotifierProvider.value(value: pomoCtrl),
      ],
      child: const FinxApp(),
    ),
  );

  await appCtrl.initialize();
  if (appCtrl.initError == null) {
    await Future.wait([
      syllabusCtrl.loadAll(),
      pyqCtrl.loadAll(),
      pracCtrl.loadAll(),
      vaultCtrl.loadAll(),
      studyCtrl.loadSessions(),
      pomoCtrl.loadPersistedState(),
    ]);
  }
}
