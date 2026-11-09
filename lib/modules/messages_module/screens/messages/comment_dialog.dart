import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../domain/models/encryption_key.dart';
import '../../../../domain/models/tag.dart';
import '../../../../utils/cryptojs_aes.dart';
import '../../../../widgets/app_core/decrypt_key_dialog.dart';
import '../../../../widgets/app_core/keys_multi_select.dart';
import '../../../../widgets/app_core/tags_multi_select.dart';
import '../../../encryption_keys_module/cubits/encryption_keys_cubit.dart';
import '../../../notes_module/cubits/notes/notes_cubit.dart';

/// Результат модалки коментаря: уже зашифрований текст і назви ключів.
class CommentResult {
  const CommentResult({required this.value, required this.keys});

  /// Текст, зашифрований паролями вибраних ключів (у порядку вибору).
  final String value;

  /// Назви ключів у порядку шифрування — саме їх чекає сервер.
  final List<String> keys;
}

/// Модальне вікно коментаря до повідомлення `notification_comment_required`.
///
/// Повторює форму записки, але не зберігає сама: шифрує текст вибраними
/// ключами й повертає [CommentResult]. Збереження (створення коментаря з
/// `extra_data.message_uuid` + позначення повідомлення прочитаним) виконує
/// виклик — див. `MessagesCubit.comment`.
class CommentDialog extends StatefulWidget {
  const CommentDialog({super.key});

  @override
  State<CommentDialog> createState() => _CommentDialogState();
}

class _CommentDialogState extends State<CommentDialog> {
  final KeyVaultRepository _keyVault = Modular.get<KeyVaultRepository>();
  final EncryptionKeysCubit _keysCubit = Modular.get<EncryptionKeysCubit>();

  final TextEditingController _text = TextEditingController();

  /// Вибрані ключі — списком, бо важливий порядок шифрування.
  final List<int> _selectedKeys = [];

  /// Вибрані теги — назвами (сервер сам створює відсутні).
  final List<String> _tags = [];

  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _keysCubit.load();
    _loadTags();
  }

  Future<void> _loadTags() async {
    final tags = await Modular.get<NotesCubit>().loadTags();
    if (!mounted) return;
    setState(() => _suggestions = [for (final Tag tag in tags) tag.name]);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Обробляє вибір ключа: нерасшифрований спершу проводить через вікно.
  Future<void> _toggleKey(EncryptionKey key) async {
    if (_selectedKeys.contains(key.id)) {
      setState(() => _selectedKeys.remove(key.id));
      return;
    }
    if (_keyVault.passwordFor(key.name) == null) {
      final ok = await _decrypt(key);
      if (!ok || !mounted) return;
    }
    setState(() => _selectedKeys.add(key.id));
  }

  Future<bool> _decrypt(EncryptionKey key) async {
    final password = await showDialog<String>(
      context: context,
      builder: (context) => DecryptKeyDialog(
        cipherText: key.checkPhrase ?? '',
        initialKey: _keyVault.passwordFor(key.name),
      ),
    );
    if (password == null) return false;
    await _keyVault.save(key.name, password);
    return true;
  }

  /// Шифрує текст паролями вибраних ключів — по черзі, у порядку вибору.
  String _encrypt(String value, List<String> keys) {
    var result = value;
    for (final name in keys) {
      final password = _keyVault.passwordFor(name);
      if (password == null || password.isEmpty) continue;
      result = CryptoJsAes.encrypt(result, password);
    }
    return result;
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) return;

    // Назви вибраних ключів у порядку вибору — саме їх чекає сервер.
    final state = _keysCubit.state;
    final byId = state is EncryptionKeysReady
        ? {for (final key in state.keys) key.id: key.name}
        : const <int, String>{};
    final keys = [
      for (final id in _selectedKeys)
        if (byId[id] case final keyName?) keyName,
    ];

    Navigator.of(context).pop(
      CommentResult(value: _encrypt(text, keys), keys: keys),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Комментарий'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _text,
                  autofocus: true,
                  maxLines: null,
                  minLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Текст',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TagsMultiSelect(
                  label: 'Теги',
                  selected: _tags,
                  suggestions: _suggestions,
                  onAdd: (name) => setState(() => _tags.add(name)),
                  onRemove: (name) => setState(() => _tags.remove(name)),
                ),
                const SizedBox(height: 12),
                KeysMultiSelect(
                  cubit: _keysCubit,
                  selected: _selectedKeys,
                  onToggle: _toggleKey,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: _save,
            child: const Text('Сохранить'),
          ),
        ],
      );
}
