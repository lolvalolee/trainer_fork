import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/repositories/message_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/services/auth_api.dart';
import '../../../../domain/models/message.dart';
import '../../../../domain/models/user_socket_message.dart';
import '../../../../utils/json.dart';
import '../../../core/user_socket_cubit.dart';

part 'messages_state.dart';

/// Стан списку повідомлень.
///
/// Лише тягне список із репозиторію й перекладає результат у стан.
///
/// Також слухає [UserSocketCubit]: коли канал повідомляє про зміни обʼєктів
/// типу [Message.verboseName], список оновлюється на місці (upsert), без
/// повторного запиту до сервера.
class MessagesCubit extends Cubit<MessagesState> {
  MessagesCubit({
    required MessageRepository repository,
    required NoteRepository notes,
    UserSocketCubit? userSocket,
  })  : _repository = repository,
        _notes = notes,
        super(const MessagesLoading()) {
    _socketSub = userSocket?.itemsChanged.listen(_onSocketMessage);
  }

  final MessageRepository _repository;

  /// Коментар до повідомлення — це звичайна записка (`POST /api/comment/`).
  final NoteRepository _notes;
  StreamSubscription<UserSocketMessage>? _socketSub;

  Future<void> load() async {
    // Не скидаємо у `Loading`, якщо вже маємо дані: панель показує бейдж, і
    // блимати спінером на кожному перечитуванні не варто.
    if (state is! MessagesReady) emit(const MessagesLoading());
    try {
      final page = await _repository.fetchMessages();
      if (isClosed) return;
      emit(MessagesReady(page.items, count: page.count));
    } on AuthApiException catch (e) {
      if (!isClosed) emit(MessagesFailed(e.message));
    } on StateError catch (e) {
      if (!isClosed) emit(MessagesFailed(e.message));
    }
  }

  /// Позначає повідомлення прочитаним, прибирає його зі списку й зменшує
  /// лічильник (для бейджа). Повертає `true` при успіху.
  Future<bool> markRead(int id) async {
    try {
      await _repository.markRead(id);
    } on AuthApiException {
      return false;
    } on StateError {
      return false;
    }
    _removeFromList(id);
    return true;
  }

  /// Відповідає на питання [answer] повідомлення [id]
  /// (`notification_question`). При успіху прибирає повідомлення зі списку.
  Future<bool> answer({required int id, required String answer}) async {
    try {
      await _repository.answer(id: id, answer: answer);
    } on AuthApiException {
      return false;
    } on StateError {
      return false;
    }
    _removeFromList(id);
    return true;
  }

  /// Звітує про виконання привычки за повідомленням [id]
  /// (`POST /api/message/<id>/habit-accomplish/`). Повертає `true` при успіху.
  ///
  /// Після успіху повідомлення вважається обробленим — прибираємо його зі
  /// списку, як і при «прочитати».
  Future<bool> accomplish({
    required int id,
    required String date,
    required String status,
  }) async {
    try {
      await _repository.habitAccomplish(id: id, date: date, status: status);
    } on AuthApiException {
      return false;
    } on StateError {
      return false;
    }
    _removeFromList(id);
    return true;
  }

  /// Створює коментар до повідомлення `notification_comment_required`
  /// і позначає повідомлення прочитаним.
  ///
  /// Коментар — звичайна записка: текст шифрується перед викликом (як у
  /// формі записки), а `extra_data.message_uuid` привʼязує його до
  /// повідомлення. Після успішного створення повідомлення більше не потрібне,
  /// тому читаємо його (прибираємо зі списку) — окремо нічого слати не треба.
  ///
  /// Повертає `true`, якщо коментар створено. Помилка читання вже створений
  /// коментар не скасовує, тому на результат не впливає.
  Future<bool> comment({
    required Message message,
    required String value,
    required List<String> keys,
  }) async {
    final uuid = message.uuid;
    if (uuid == null || uuid.isEmpty) return false;

    try {
      await _notes.createNote(
        value: value,
        keys: keys,
        tags: const [],
        extraData: {'message_uuid': uuid},
      );
    } on AuthApiException {
      return false;
    } on StateError {
      return false;
    }

    // Коментар створено — повідомлення оброблене. Позначаємо прочитаним на
    // сервері й прибираємо зі списку.
    try {
      await _repository.markRead(message.id);
    } on AuthApiException {
      // Коментар уже є; невдале «прочитано» не привід вважати дію проваленою.
    } on StateError {
      // те саме
    }
    _removeFromList(message.id);
    return true;
  }

  /// Прибирає повідомлення [id] зі стану й зменшує лічильник (для бейджа).
  void _removeFromList(int id) {
    if (isClosed) return;
    final current = state;
    if (current is MessagesReady) {
      emit(
        MessagesReady(
          [
            for (final message in current.messages)
              if (message.id != id) message,
          ],
          count: (current.count - 1).clamp(0, current.count),
        ),
      );
    }
  }

  /// Реагує на повідомлення каналу: якщо це зміни повідомлень — оновлюємо
  /// список. Інші `objectType` ігноруємо.
  ///
  /// Беремо лише десктопний транспорт ([Message.transportDesktop]) і лише
  /// непрочитані: прочитане повідомлення не додаємо, а вже наявне — прибираємо.
  void _onSocketMessage(UserSocketMessage message) {
    if (message.objectType != Message.verboseName) return;

    // Розбираємо лише «десктопні» зміни; решта нам не цікава. Один хибний
    // елемент не має валити обробку решти — тому парсимо з try.
    final incoming = <Message>[];
    for (final item in message.data) {
      final map = asMap(item);
      if (map == null) continue;
      try {
        final parsed = Message.fromJson(map);
        if (parsed.transport == Message.transportDesktop) {
          incoming.add(parsed);
        }
      } catch (_) {
        // Пропускаємо некоректний елемент.
      }
    }
    if (incoming.isEmpty) return;

    // Оновлюємо лише коли список уже показано: інакше `load()` однаково
    // принесе свіжі дані.
    final state = this.state;
    if (state is! MessagesReady || isClosed) return;

    // TODO: лічильник зараз лишаємо як є — розберімося з ним окремо.
    final merged = _merge(state.messages, incoming);
    emit(MessagesReady(merged, count: state.count));
  }

  /// Зливає [incoming] у [current] за `id`: непрочитані — додає/замінює,
  /// прочитані — прибирає. Лічильник дорівнює довжині списку.
  ///
  /// Обʼєкти, яких немає в [incoming], лишаються як були.
  List<Message> _merge(List<Message> current, List<Message> incoming) {
    final byId = {for (final message in current) message.id: message};
    for (final message in incoming) {
      if (message.isRead) {
        byId.remove(message.id);
      } else {
        byId[message.id] = message;
      }
    }
    return byId.values.toList();
  }

  @override
  Future<void> close() async {
    await _socketSub?.cancel();
    return super.close();
  }
}

