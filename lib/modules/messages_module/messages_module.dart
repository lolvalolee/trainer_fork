import 'package:flutter_modular/flutter_modular.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/message_repository.dart';
import '../../data/repositories/note_repository.dart';
import '../../data/services/message_api.dart';
import '../core/user_socket_cubit.dart';
import '../core_module.dart';
import 'cubits/messages/messages_cubit.dart';
import 'messages_routes_config.dart';
import 'screens/messages/messages_screen.dart';

/// Фіча «повідомлення»: свій api, репозиторій, кубіт і екран.
///
/// Залежить від [CoreModule] — заради `AuthRepository` (щоб брати токен) і
/// `NoteRepository` (коментар до повідомлення).
class MessagesModule extends Module {
  @override
  List<Module> get imports => [CoreModule()];

  @override
  void binds(i) {
    i.addLazySingleton(MessageApi.new);
    i.addLazySingleton(
      () => MessageRepository(
        api: i<MessageApi>(),
        auth: i<AuthRepository>(),
      ),
    );
    i.addLazySingleton(
      () => MessagesCubit(
        repository: i<MessageRepository>(),
        // Коментар до повідомлення — звичайна записка; репозиторій спільний,
        // тому лежить у [CoreModule], а не в `NotesModule`.
        notes: i<NoteRepository>(),
        // Канал користувача з ядра: список оновлюється «наживо» на зміни.
        userSocket: i<UserSocketCubit>(),
      ),
    );
  }

  @override
  void routes(r) {
    r.child(
      MessagesListRoute.scheme,
      child: (_) => const MessagesScreen(),
    );
  }
}
