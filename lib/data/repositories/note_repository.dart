import '../../domain/models/note.dart';
import '../../domain/models/tag.dart';
import '../services/note_api.dart';
import 'auth_repository.dart';
import 'content_type_repository.dart';

/// Джерело записок користувача.
///
/// Сам не зберігає токен — бере його з [AuthRepository] перед кожним запитом.
class NoteRepository {
  NoteRepository({
    required NoteApi api,
    required ContentTypeRepository contentTypes,
    required AuthRepository auth,
  })  : _api = api,
        _contentTypes = contentTypes,
        _auth = auth;

  final NoteApi _api;
  final ContentTypeRepository _contentTypes;
  final AuthRepository _auth;

  Future<List<Note>> fetchNotes() {
    return _api.fetchNotes(accessToken: _requireToken());
  }

  /// Усі теги користувача — для мультиселекта у формі записки.
  Future<List<Tag>> fetchTags() {
    return _api.fetchTags(accessToken: _requireToken());
  }

  /// `content_type_id` за технічною назвою типу — зі спільного довідника.
  ///
  /// Довідник вантажиться на старті застосунку (див. `SplashCubit`), тож тут
  /// запитів немає. `null`, якщо типу немає або довідник ще не завантажено.
  int? contentTypesIdByName(String name) => _contentTypes.idByName(name);

  /// Створює записку. `value` — уже зашифрований текст, `keys` — назви ключів,
  /// `tags` — назви тегів (відсутні сервер створить сам). `objectId` +
  /// `contentTypeId` — необовʼязкова привʼязка до обʼєкта. `extraData` —
  /// довільний JSON (напр. `{'message_uuid': ...}`).
  Future<Note> createNote({
    required String value,
    required List<String> keys,
    required List<String> tags,
    int? objectId,
    int? contentTypeId,
    Map<String, dynamic>? extraData,
  }) {
    return _api.createNote(
      accessToken: _requireToken(),
      value: value,
      keys: keys,
      tags: tags,
      objectId: objectId,
      contentTypeId: contentTypeId,
      extraData: extraData,
    );
  }

  String _requireToken() {
    final token = _auth.tokenOrThrow;
    return token;
  }
}
