import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor({NoteItem? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    bool isPinned = existing?.isPinned ?? false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        existing == null ? 'ملاحظة جديدة' : 'تعديل الملاحظة',
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      IconButton(
                        tooltip: isPinned ? 'إلغاء التثبيت' : 'تثبيت في الأعلى',
                        icon: Icon(
                          isPinned
                              ? Icons.push_pin_rounded
                              : Icons.push_pin_outlined,
                          color: isPinned ? AppColors.gold : null,
                        ),
                        onPressed: () =>
                            setModalState(() => isPinned = !isPinned),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'العنوان',
                      prefixIcon: Icon(Icons.title_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contentCtrl,
                    maxLines: 5,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'نص الملاحظة',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      final title = titleCtrl.text.trim();
                      final content = contentCtrl.text.trim();
                      if (title.isEmpty && content.isEmpty) return;

                      final nowIso = DateTime.now().toIso8601String();
                      final note = NoteItem(
                        id: existing?.id,
                        title: title.isEmpty ? 'بدون عنوان' : title,
                        content: content,
                        isPinned: isPinned,
                        createdAt: existing?.createdAt ?? nowIso,
                        updatedAt: nowIso,
                      );
                      final db = ref.read(dbProvider);
                      if (existing == null) {
                        await db.insertNote(note);
                      } else {
                        await db.updateNote(note);
                      }
                      ref.read(dataVersionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ الملاحظة'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _togglePin(NoteItem note) async {
    await ref.read(dbProvider).updateNote(
          NoteItem(
            id: note.id,
            title: note.title,
            content: note.content,
            isPinned: !note.isPinned,
            createdAt: note.createdAt,
            updatedAt: note.updatedAt,
          ),
        );
    ref.read(dataVersionProvider.notifier).bump();
  }

  Future<void> _delete(NoteItem note) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف الملاحظة',
      message: 'هل أنت متأكد من حذف «${note.title}»؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok || note.id == null) return;
    await ref.read(dbProvider).deleteNote(note.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(notesProvider(_searchCtrl.text));

    return Scaffold(
      appBar: AppBar(title: const Text('النوتة والملاحظات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('نوتة جديدة',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'بحث في الملاحظات...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: notesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (notes) {
                if (notes.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.sticky_note_2_outlined,
                    title: 'النوتة فاضية',
                    message:
                        'اكتب مواعيد التوريد، أرقام الموردين، أو أي ملاحظة مهمة وثبّتها فوق.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                  itemCount: notes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final n = notes[idx];
                    return Card(
                      color: n.isPinned
                          ? AppColors.gold.withValues(alpha: 0.12)
                          : null,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openEditor(existing: n),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (n.isPinned) ...[
                                    const Icon(Icons.push_pin_rounded,
                                        color: AppColors.gold, size: 18),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      n.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      n.isPinned
                                          ? Icons.push_pin_rounded
                                          : Icons.push_pin_outlined,
                                      size: 20,
                                      color: n.isPinned ? AppColors.gold : null,
                                    ),
                                    onPressed: () => _togglePin(n),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: AppColors.debtColor(context),
                                    ),
                                    onPressed: () => _delete(n),
                                  ),
                                ],
                              ),
                              if (n.content.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(n.content),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                AppFormat.shortDate(
                                  n.updatedAt.length >= 10
                                      ? n.updatedAt.substring(0, 10)
                                      : AppFormat.todayStr(),
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
