import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

class CategoryManagementScreen extends ConsumerWidget {
  const CategoryManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(productCategoriesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('add-category'),
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: categories.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load categories.'),
              TextButton(
                onPressed: () => ref.invalidate(productCategoriesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (items) => items.isEmpty
            ? const Center(child: Text('No categories yet. Add a category.'))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final category = items[index];
                  return Card(
                    child: ListTile(
                      key: ValueKey('category-${category.id}'),
                      leading: const Icon(Icons.category_outlined),
                      title: Text(category.name),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Category actions',
                        onSelected: (action) {
                          if (action == 'edit') {
                            _edit(context, ref, category);
                          } else if (action == 'delete') {
                            _delete(context, ref, category);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'edit', child: Text('Rename')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    Category? category,
  ]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _CategoryNameDialog(category: category),
    );
    if (name == null || !context.mounted) return;

    try {
      final service = ref.read(categoryServiceProvider);
      if (category == null) {
        await service.create(name: name);
      } else {
        await service.update(category.id, name: name);
      }
      _refresh(ref);
    } on Object catch (error) {
      if (!context.mounted) return;
      _showMessage(
        context,
        error is AppException ? error.message : 'Could not save category.',
      );
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          'Delete ${category.name}? Categories assigned to products cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(categoryServiceProvider).delete(category.id);
      _refresh(ref);
    } on Object catch (error) {
      if (!context.mounted) return;
      _showMessage(
        context,
        error is AppException ? error.message : 'Could not delete category.',
      );
    }
  }

  void _refresh(WidgetRef ref) {
    ref.invalidate(productCategoriesProvider);
    ref.invalidate(productCategoryProvider);
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({this.category});

  final Category? category;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final _controller = TextEditingController(text: widget.category?.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title:
            Text(widget.category == null ? 'Add category' : 'Rename category'),
        content: TextField(
          key: const ValueKey('category-name'),
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Category name'),
          onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('save-category'),
            onPressed: () => Navigator.of(context).pop(_controller.text),
            child: const Text('Save'),
          ),
        ],
      );
}
