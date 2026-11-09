import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../../../domain/models/message.dart';
import '../../../../resources/constants.dart';
import '../../../../utils/timezone_iso.dart';
import '../../../../widgets/app_core/app_message.dart';
import '../../../../widgets/app_core/app_notice.dart';
import '../../../../widgets/app_core/app_page.dart';
import '../../../core/auth_cubit.dart';
import '../../cubits/messages/messages_cubit.dart';
import 'comment_dialog.dart';

/// Список повідомлень (непрочитані, десктопний канал).
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final MessagesCubit _cubit = Modular.get<MessagesCubit>();

  @override
  void initState() {
    super.initState();
    _cubit.load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'messages.title'.tr(),
        child: BlocBuilder<MessagesCubit, MessagesState>(
          bloc: _cubit,
          builder: (context, state) => switch (state) {
            MessagesLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
            MessagesFailed(:final message) => AppMessage(
                icon: Icons.error_outline,
                title: 'common.unknownError'.tr(),
                subtitle: message,
                actionLabel: 'common.retry'.tr(),
                onAction: _cubit.load,
              ),
            MessagesReady(:final messages) => messages.isEmpty
                ? AppMessage(
                    icon: Icons.notifications_none,
                    title: 'messages.empty'.tr(),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    itemCount: messages.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        _MessageCard(messages[index]),
                  ),
          },
        ),
      );
}

/// Картка одного повідомлення. Вигляд залежить від типу повідомлення.
class _MessageCard extends StatelessWidget {
  const _MessageCard(this.message);

  final Message message;

  /// Позначає прочитаним і показує підтвердження. Список сам оновиться:
  /// кубіт прибирає прочитане з-поміж елементів.
  Future<void> _markRead(BuildContext context) async {
    final ok = await Modular.get<MessagesCubit>().markRead(message.id);
    if (!context.mounted) return;
    if (ok) {
      AppNotice.success('messages.read'.tr());
    } else {
      AppNotice.error('common.unknownError'.tr());
    }
  }

  /// Відкриває модалку коментаря й зберігає його.
  ///
  /// Коментар створюється з `extra_data.message_uuid` цього повідомлення, а
  /// після успіху повідомлення позначається прочитаним і зникає зі списку
  /// (`MessagesCubit.comment`).
  Future<void> _addComment(BuildContext context) async {
    final result = await showDialog<CommentResult>(
      context: context,
      builder: (context) => const CommentDialog(),
    );
    if (result == null || !context.mounted) return;

    final ok = await Modular.get<MessagesCubit>().comment(
      message: message,
      value: result.value,
      keys: result.keys,
    );
    if (!context.mounted) return;
    if (ok) {
      AppNotice.success('Комментарий добавлен');
    } else {
      AppNotice.error('common.unknownError'.tr());
    }
  }

  /// Модальне вікно з відповіддю на запит про виконання привычки.
  ///
  /// Зверху — вибір часу (передустановлено поточний час користувача), нижче —
  /// варіанти: «Выполнена» / «Провалена» / «Пропустить» шлють звіт
  /// (`POST /api/message/<id>/habit-accomplish/`) з датою `report_date` +
  /// вибраний час і відповідним статусом; «Прочитать» лише позначає
  /// повідомлення прочитаним (`POST /api/message/<id>/read/`).
  Future<void> _askAccomplish(BuildContext context) async {
    final result = await showDialog<_HabitAccomplishResult>(
      context: context,
      builder: (context) => const _HabitAccomplishDialog(),
    );
    if (result == null || !context.mounted) return;

    final cubit = Modular.get<MessagesCubit>();
    final auth = Modular.get<AuthCubit>();

    // «Прочитать» — просто позначити повідомлення прочитаним.
    if (result.answer == _HabitAnswer.read) {
      final ok = await cubit.markRead(message.id);
      if (!context.mounted) return;
      if (ok) {
        AppNotice.success('messages.read'.tr());
      } else {
        AppNotice.error('common.unknownError'.tr());
      }
      return;
    }

    // Решта — звіт про привычку. Дату беремо з `report_date`, час — вибраний
    // користувачем, у зоні профілю.
    final status = result.answer.status;
    if (status == null) return;
    if (auth.state.user == null) await auth.loadProfile();
    final timezone = auth.state.user?.timezone;
    final date = _reportDateWithTime(message.reportDate, result.time, timezone);

    final ok = await cubit.accomplish(
      id: message.id,
      date: date,
      status: status,
    );
    if (!context.mounted) return;
    if (ok) {
      AppNotice.success('Звіт надіслано');
    } else {
      AppNotice.error('common.unknownError'.tr());
    }
  }

  /// Відправляє відповідь на питання [question] (`notification_question`).
  ///
  /// На сервер іде `POST /api/message/answer/` з `id` повідомлення й
  /// `answer` — заголовком обраної кнопки; `action` кнопки виконує сервер.
  Future<void> _answer(BuildContext context, MessageQuestion question) async {
    final ok = await Modular.get<MessagesCubit>().answer(
      id: message.id,
      answer: question.title,
    );
    if (!context.mounted) return;
    if (ok) {
      AppNotice.success('Відповідь надіслано');
    } else {
      AppNotice.error('common.unknownError'.tr());
    }
  }

  /// Збирає ISO-рядок з офсетом: дата з [reportDate] (`yyyy-MM-dd`) + час
  /// з [time], у зоні [timezone]. Якщо дата некоректна — беремо сьогодні.
  String _reportDateWithTime(
    String? reportDate,
    TimeOfDay time,
    String? timezone,
  ) {
    final parsed = DateTime.tryParse(reportDate ?? '') ?? DateTime.now();
    final local = DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      time.hour,
      time.minute,
    );
    return toIsoWithTimezone(local, timezone);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Вигляд залежить від типу повідомлення.
    switch (message.notificationType) {
      case Message.typeNotificationMessage:
        final text = message.title;
        if (text.isEmpty) return const SizedBox.shrink();
        return Container(
          key: ValueKey(message.id),
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(text, style: theme.textTheme.bodyMedium),
              ),
              IconButton(
                icon: const Icon(Icons.done_outline),
                tooltip: 'messages.markRead'.tr(),
                onPressed: () => _markRead(context),
              ),
            ],
          ),
        );

      case Message.typeNotificationQuestion:
        // Питання з кнопками: заголовок + по кнопці на кожен варіант.
        // Кнопки йдуть у стовпчик і розтягнуті на всю ширину картки.
        return Container(
          key: ValueKey(message.id),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.help_outline,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      message.title.isEmpty ? 'Питання' : message.title,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  // Не відповіли — можна просто позначити прочитаним.
                  IconButton(
                    icon: const Icon(Icons.done_outline),
                    tooltip: 'messages.markRead'.tr(),
                    onPressed: () => _markRead(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final question in message.questions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => _answer(context, question),
                      child: Text(question.title),
                    ),
                  ),
                ),
            ],
          ),
        );

      case Message.typeHabitAskAccomplish:
        final text =
            message.title.isEmpty ? 'Как выполнена привычка?' : message.title;
        return Container(
          key: ValueKey(message.id),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(cardRadius),
            onTap: () => _askAccomplish(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.help_outline,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(text, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          ),
    );

      case Message.typeCommentRequired:
        // Текст — як у звичайного повідомлення, плюс кнопка коментаря.
        final text = message.title.isEmpty ? 'Требуется комментарий' : message.title;
        return Container(
          key: ValueKey(message.id),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.comment_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(text, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _addComment(context),
                  child: const Text('Комментарий'),
                ),
              ),
            ],
          ),
        );

      default:
        // Невідомий тип: сервер прислав щось, чого клієнт ще не вміє показувати.
        // Не ховаємо — даємо кнопку й показуємо сирий JSON, щоб було видно,
        // що саме прийшло.
        return Container(
          key: ValueKey(message.id),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: Row(
            children: [
              Icon(
                Icons.help_outline,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => _showRawJson(context, message),
                    child: const Text(
                      'Неизвестный тип сообщения',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }

  /// Модалка з оригінальним JSON повідомлення — для невідомих типів.
  Future<void> _showRawJson(BuildContext context, Message message) {
    final json = const JsonEncoder.withIndent('  ')
        .convert(message.raw);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Неизвестный тип сообщения'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              json,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }
}

/// Результат модалки відповіді: обраний варіант і вибраний час.
class _HabitAccomplishResult {
  const _HabitAccomplishResult(this.answer, this.time);

  final _HabitAnswer answer;
  final TimeOfDay time;
}

/// Модальне вікно відповіді про виконання привычки.
///
/// Перше поле — час (передустановлено поточний час). Нижче — чотири варіанти.
/// Вибір повертає [_HabitAccomplishResult]; скасування — `null`.
class _HabitAccomplishDialog extends StatefulWidget {
  const _HabitAccomplishDialog();

  @override
  State<_HabitAccomplishDialog> createState() => _HabitAccomplishDialogState();
}

class _HabitAccomplishDialogState extends State<_HabitAccomplishDialog> {
  /// Передустановлений час — поточний час користувача (локальний).
  TimeOfDay _time = TimeOfDay.now();

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  /// `HH:mm` для показу в полі.
  String get _timeText {
    final hh = _time.hour.toString().padLeft(2, '0');
    final mm = _time.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Поле часу — перше. Тап відкриває timepicker.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: InkWell(
                onTap: _pickTime,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Время',
                    suffixIcon: Icon(Icons.access_time),
                  ),
                  child: Text(_timeText),
                ),
              ),
            ),
            const Divider(height: 1),
            for (final answer in _HabitAnswer.values)
              ListTile(
                leading: Icon(answer.icon, color: answer.color(theme)),
                title: Text(answer.label),
                onTap: () => Navigator.of(context).pop(
                  _HabitAccomplishResult(answer, _time),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('common.cancel'.tr()),
        ),
      ],
    );
  }
}

/// Варіанти відповіді на запит про виконання привычки.
///
/// [status] — статус для `habit-accomplish` (`completed` / `failed` /
/// `skipped`). Для «Прочитать» статус `null`: повідомлення лише позначаємо
/// прочитаним (`POST …/read/`). [label] — текст кнопки.
enum _HabitAnswer {
  completed('Выполнена', Icons.check_circle_outline, 'completed'),
  failed('Провалена', Icons.cancel_outlined, 'failed'),
  skipped('Пропустить', Icons.skip_next_outlined, 'skipped'),
  read('Прочитать', Icons.done_outline, null);

  const _HabitAnswer(this.label, this.icon, this.status);

  final String label;
  final IconData icon;

  /// Статус звіту для сервера; `null` — «прочитать» (лише позначити).
  final String? status;

  /// Колір іконки: «провалена» — червона, решта — за темою.
  Color color(ThemeData theme) => switch (this) {
        _HabitAnswer.failed => theme.colorScheme.error,
        _ => theme.colorScheme.primary,
      };
}
