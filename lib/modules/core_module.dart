import 'package:flutter_modular/flutter_modular.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/content_type_repository.dart';
import '../data/repositories/key_vault_repository.dart';
import '../data/repositories/note_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/services/auth_api.dart';
import '../data/services/content_type_api.dart';
import '../data/services/note_api.dart';
import 'core/auth_cubit.dart';
import 'core/settings_cubit.dart';
import 'core/user_socket_cubit.dart';

/// Єдине джерело правди для репозиторіїв і сервісів.
///
/// Вони оголошені в [exportedBinds], а не в `binds`: власні binds модуля
/// приватні для його інжектора, і сусідній модуль, попросивши таку залежність,
/// отримав би `BindNotFoundException`. Кожен модуль, якому потрібен спільний
/// стан, імпортує цей — і всі отримують ті самі екземпляри.
class CoreModule extends Module {
  @override
  void exportedBinds(i) {
    i.addSingleton(AuthApi.new);
    i.addSingleton(() => AuthRepository(api: i<AuthApi>()));
    i.addSingleton(SettingsRepository.new);
    // Ключі-паролі користувача: живуть на рівні застосунку, бо потрібні й
    // формі ключа, і розшифруванню, і виходу (де їх стираємо).
    i.addSingleton(KeyVaultRepository.new);

    // Довідник типів контенту спільний для всього застосунку (привʼязка
    // коментарів до обʼєктів тощо), тож тримаємо його в ядрі, а не у фічі
    // notes, і вантажимо один раз на старті.
    i.addSingleton(ContentTypeApi.new);
    i.addSingleton(
      () => ContentTypeRepository(
        api: i<ContentTypeApi>(),
        auth: i<AuthRepository>(),
      ),
    );

    // Записки: їх створює і фіча notes, і фіча messages (коментар до
    // повідомлення). Тримаємо в ядрі, щоб `MessagesModule` міг брати їх, не
    // залежачи від `NotesModule` — його власні binds для сусідів невидимі.
    i.addSingleton(NoteApi.new);
    i.addSingleton(
      () => NoteRepository(
        api: i<NoteApi>(),
        contentTypes: i<ContentTypeRepository>(),
        auth: i<AuthRepository>(),
      ),
    );

    // Загальний для застосунку кубіт. Lazy, а не eager: eager-binds будуються
    // під час commit, ще до того як звʼязані інжектори підключені.
    i.addLazySingleton(() => SettingsCubit(repository: i<SettingsRepository>()));
    i.addLazySingleton(
      () => AuthCubit(
        repository: i<AuthRepository>(),
        contentTypes: i<ContentTypeRepository>(),
      ),
    );
    // Канал користувача: слідкує за сесією і тримає WebSocket `/ws/user/<id>/`.
    i.addLazySingleton(
      () => UserSocketCubit(
        auth: i<AuthCubit>(),
        authRepository: i<AuthRepository>(),
      ),
    );
  }
}

