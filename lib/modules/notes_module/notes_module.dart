import 'package:flutter_modular/flutter_modular.dart';

import '../../data/repositories/note_repository.dart';
import '../../domain/models/related_object.dart';
import '../core_module.dart';
import 'cubits/notes/notes_cubit.dart';
import 'notes_routes_config.dart';
import 'screens/note_create/note_create_screen.dart';
import 'screens/notes/notes_screen.dart';

/// Фіча «записки»: свій api, репозиторій, кубіт і екран.
///
/// Залежить від [CoreModule] — заради `AuthRepository` (щоб брати токен).
class NotesModule extends Module {
  @override
  List<Module> get imports => [CoreModule()];

  @override
  void binds(i) {
    // `NoteApi`/`NoteRepository` живуть у [CoreModule]: їх потребує ще й
    // `MessagesModule` (коментар до повідомлення), а власні binds модуля для
    // сусідів невидимі.
    i.addLazySingleton(
      () => NotesCubit(repository: i<NoteRepository>()),
    );
  }

  @override
  void routes(r) {
    r.child(
      NotesListRoute.scheme,
      child: (_) => const NotesScreen(),
    );
    r.child(
      NoteCreateRoute.scheme,
      child: (_) => NoteCreateScreen(
        related: Modular.args.data as RelatedObject?,
      ),
    );
  }
}
