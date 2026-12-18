import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/vault_manager.dart';

/// Lab 11: "Offline-First Notes & Settings Vault" (single responsive screen).
class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  final _nameController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsManager>();
    // Auto-fill the saved name on launch
    if (settings.hasCustomName) _nameController.text = settings.userName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _saveName() async {
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _toast('Enter a username first');
      return;
    }
    await context.read<SettingsManager>().saveUserName(name);
    if (!mounted) return;
    _toast('Saved as "$name"');
  }

  Future<void> _addNote() async {
    final title = _noteController.text.trim();
    if (title.isEmpty) return;
    _noteController.clear();
    await context.read<NotesManager>().addNote(title);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsManager>();
    final notes = context.watch<NotesManager>().notes;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Notes & Settings Vault')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: double.infinity),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ---- Header: auto-loaded username ----
                Card(
                  color: scheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          child: Text(settings.userName[0].toUpperCase()),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Welcome back,'),
                              Text(
                                settings.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // ---- Dark mode toggle ----
                Card(
                  child: SwitchListTile(
                    secondary: Icon(
                      settings.isDarkMode ? Icons.dark_mode : Icons.light_mode,
                    ),
                    title: const Text('Dark mode'),
                    subtitle: const Text('Saved on disk, survives app restart'),
                    value: settings.isDarkMode,
                    onChanged: (v) =>
                        context.read<SettingsManager>().setDarkMode(v),
                  ),
                ),
                const SizedBox(height: 12),

                // ---- Username field + Save ----
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nameController,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _saveName(),
                            decoration: const InputDecoration(
                              labelText: 'Username',
                              prefixIcon: Icon(Icons.person_outline),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: _saveName,
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ---- Notes ----
                Text(
                  'My notes (${notes.length})',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _noteController,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addNote(),
                        decoration: const InputDecoration(
                          hintText: 'New note...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _addNote,
                      icon: const Icon(Icons.add),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (notes.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text('No notes yet. Add the first one!'),
                    ),
                  )
                else
                  for (final note in notes)
                    Card(
                      key: ValueKey(note.id),
                      child: ListTile(
                        leading: Checkbox(
                          value: note.isCompleted,
                          onChanged: (_) =>
                              context.read<NotesManager>().toggle(note.id),
                        ),
                        title: Text(
                          note.title,
                          style: TextStyle(
                            decoration: note.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                            color: note.isCompleted
                                ? scheme.onSurfaceVariant
                                : null,
                          ),
                        ),
                        subtitle: Text(note.dateText),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: Icon(Icons.delete_outline, color: scheme.error),
                          onPressed: () =>
                              context.read<NotesManager>().delete(note.id),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
