import 'package:equatable/equatable.dart';

import '../../utils/json.dart';

/// Запитання з `extra_data.questions` повідомлення типу
/// `notification_question`.
///
/// Кнопка: [title] — напис, [action] — що зробити при натисканні. Форму
/// `action` задає бекенд; розбираємо лише те, що потрібно для виклику скрипта.
class MessageQuestion extends Equatable {
  const MessageQuestion({required this.title, this.actionType = '', this.handlerName = '', this.handlerExtraData = const {}});

  factory MessageQuestion.fromJson(Map<String, dynamic> json) {
    final action = asMap(json['action']);
    return MessageQuestion(
      title: json['title'] as String? ?? '',
      actionType: action?['type'] as String? ?? '',
      handlerName: asMap(action?['qs'])?['name'] as String? ?? '',
      handlerExtraData: asMap(action?['handler_extra_data']) ?? const {},
    );
  }

  /// Напис на кнопці.
  final String title;

  /// Тип дії (`call_handler` — викликати скрипт [handlerName]).
  final String actionType;

  /// Назва скрипта-обробника з `action.qs.name`.
  final String handlerName;

  /// Значення, які бекенд передасть скрипту як `handler_extra_data`.
  final Map<String, dynamic> handlerExtraData;

  /// Натискання викликає скрипт-обробник.
  bool get callsHandler => actionType == Message.actionCallHandler;

  @override
  List<Object?> get props =>
      [title, actionType, handlerName, handlerExtraData];
}

/// Сообщение из `GET /api/message/`.
///
/// Сервер отдаёт пагинований список. Як саме показати повідомлення — залежить
/// від [notificationType]:
/// - `notification_message` — звичайний текст з `extra_data.title`;
/// - `notification_question` — питання з кнопками (`extra_data.questions`);
/// - `notification_habit_ask_complish` — запит звіту про звичку;
/// - `notification_comment_required` — текст + кнопка «коментар».
///
/// Усе інше показуємо кнопкою з сирим JSON (див. екран списку).
class Message extends Equatable {
  const Message({
    required this.id,
    required this.notificationType,
    this.title = '',
    this.questions = const [],
    this.reportDate,
    this.transport = '',
    this.isRead = false,
    this.created,
    this.uuid,
    this.raw = const {},
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    final extra = asMap(json['extra_data']);
    return Message(
      id: (json['id'] as num).toInt(),
      notificationType: json['notification_type'] as String? ?? '',
      title: extra?['title'] as String? ?? '',
      questions: [
        for (final question in asMapList(extra?['questions']))
          MessageQuestion.fromJson(question),
      ],
      reportDate: extra?['report_date'] as String?,
      transport: json['transport'] as String? ?? '',
      isRead: json['is_read'] as bool? ?? false,
      created: json['created'] as String?,
      uuid: json['uuid'] as String?,
      // Оригінальний JSON — щоб показати його для невідомих типів.
      raw: json,
    );
  }

  /// Django-`verbose_name` моделі. Сервер кладе його у вебсокет-повідомлення
  /// як `object_type`, тож за ним знаходимо, який кубіт має оновити список.
  static const String verboseName = 'Message';

  /// Назва десктопного каналу транспорту — лише такі повідомлення показуємо.
  static const String transportDesktop = 'desktop';

  /// Тип повідомлення. Визначає, як його показувати (див. [title]).
  static const String typeNotificationMessage = 'notification_message';

  /// Запит відзвітувати про виконання привычки (4 варіанти відповіді).
  static const String typeHabitAskAccomplish =
      'notification_habit_ask_complish';

  /// Питання з кнопками: `extra_data.questions`.
  static const String typeNotificationQuestion = 'notification_question';

  /// Запит коментаря: текст як у [typeNotificationMessage], плюс кнопка, що
  /// відкриває форму; створений коментар привʼязуємо до цього повідомлення
  /// через `extra_data.message_uuid`.
  static const String typeCommentRequired = 'notification_comment_required';

  /// `action.type`: натискання викликає скрипт-обробник.
  static const String actionCallHandler = 'call_handler';

  final int id;
  final String notificationType;

  /// Заголовок для типу `notification_message` (з `extra_data.title`).
  final String title;

  /// Кнопки для типу `notification_question` (з `extra_data.questions`).
  final List<MessageQuestion> questions;

  /// Дата звіту про привычку (`extra_data.report_date`, напр. `2026-10-25`).
  final String? reportDate;

  /// Канал транспорту (напр. `desktop`). За ним фільтруємо вебсокет-зміни.
  final String transport;

  /// Чи повідомлення вже прочитане. Непрочитані — у списку; прочитані
  /// (напр. прийшли по WebSocket) у список не додаємо.
  final bool isRead;

  final String? created;

  /// `uuid` повідомлення з сервера. Потрібен, щоб привʼязати коментар до
  /// повідомлення (`extra_data.message_uuid`).
  final String? uuid;

  /// Незмінний оригінальний JSON повідомлення з сервера.
  ///
  /// Потрібен лише для діагностики: невідомий [notificationType] не має
  /// власного вигляду, тож показуємо цей JSON у модалці.
  final Map<String, dynamic> raw;

  @override
  List<Object?> get props =>
      [
        id,
        notificationType,
        title,
        questions,
        reportDate,
        transport,
        isRead,
        created,
        uuid,
        raw,
      ];
}
