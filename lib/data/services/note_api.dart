import 'package:dio/dio.dart';

import '../../domain/models/note.dart';
import '../../domain/models/tag.dart';
import '../../utils/json.dart';
import 'api_error.dart';
import 'auth_api.dart';
import 'base_api.dart';

/// Обгортка над `GET /api/comment/`.
///
/// Ендпоінт захищений — потрібен `access`-токен у заголовку `Authorization`.
/// Токен приходить готовим аргументом: api-шар не знає, звідки він береться.
class NoteApi extends BaseApi {
  NoteApi({super.dio, super.baseUrl});

  static const String _path = '/api/comment/';
  static const String _tagPath = '/api/tag/';

  /// Завантажує першу сторінку списку записок (беремо лише `results`).
  ///
  /// Кидає [AuthApiException] при будь-якій невдачі.
  Future<List<Note>> fetchNotes({required String accessToken}) async {
    try {
      final response = await dio.get<Map<String, dynamic>>(
        url(_path),
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );

      return asMapList(response.data?['results']).map(Note.fromJson).toList();
    } on DioException catch (e) {
      throw AuthApiException(apiErrorMessage(e, what: 'Не вдалося завантажити записки'));
    }
  }

  /// Завантажує список тегів (`GET /api/tag/`).
  ///
  /// Теги не шифруються — це звичайні назви. Кидає [AuthApiException].
  Future<List<Tag>> fetchTags({required String accessToken}) async {
    try {
      final response = await dio.get<Map<String, dynamic>>(
        '$baseUrl$_tagPath',
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );

      return asMapList(response.data?['results']).map(Tag.fromJson).toList();
    } on DioException catch (e) {
      throw AuthApiException(apiErrorMessage(e, what: 'Не вдалося завантажити записки'));
    }
  }

  /// Створює записку (`POST /api/comment/`).
  ///
  /// `value` — текст (уже зашифрований вибраними ключами), `keys` — назви цих
  /// ключів у порядку шифрування, `tags` — назви тегів (сервер сам створює
  /// відсутні).
  ///
  /// `objectId` + `contentTypeId` — необовʼязкова привʼязка коментаря до
  /// обʼєкта (напр. тренування). Якщо не задані — коментар ні до чого не
  /// привʼязаний. `extraData` — довільний JSON-обʼєкт (напр.
  /// `{'message_uuid': ...}` для коментаря до повідомлення).
  /// Кидає [AuthApiException].
  Future<Note> createNote({
    required String accessToken,
    required String value,
    required List<String> keys,
    required List<String> tags,
    int? objectId,
    int? contentTypeId,
    Map<String, dynamic>? extraData,
  }) async {
    try {
      final response = await dio.post<Map<String, dynamic>>(
        url(_path),
        data: {
          'text': {'value': value, 'keys': keys},
          'tags': tags,
          if (objectId != null) 'object_id': objectId,
          if (contentTypeId != null) 'content_type_id': contentTypeId,
          if (extraData != null) 'extra_data': extraData,
        },
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );
      final data = response.data;
      if (data == null) {
        throw const AuthApiException('Порожня відповідь сервера');
      }
      return Note.fromJson(data);
    } on DioException catch (e) {
      throw AuthApiException(apiErrorMessage(e, what: 'Не вдалося завантажити записки'));
    }
  }

}
