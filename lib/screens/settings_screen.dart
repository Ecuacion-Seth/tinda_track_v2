import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../db/database_helper.dart';
import '../providers/inventory_provider.dart';
import '../providers/theme_provider.dart';
import '../repositories/item_repository.dart';
import '../services/export_service.dart';
import 'stock_movements_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isExporting = false;
  bool _isClearing = false;
  bool _isBackingUp = false;

  ExportService get _exportService => ExportService(DatabaseHelper.instance);

  Future<void> _exportInventory() async {
    final repo = context.read<ItemRepository>();
    setState(() => _isExporting = true);
    try {
      // Export the whole catalog, not just the inventory screen's loaded page.
      final items = await repo.getAllItems();
      if (items.isEmpty) {
        _showMessage('Nothing to export - inventory is empty.');
        return;
      }
      final categoryMap = {
        for (final c in await repo.getCategories()) c.id: c.name,
      };
      final file = await _exportService.buildInventoryCsv(
        items,
        categoryMap: categoryMap,
      );
      await SharePlus.instance.share(ShareParams(files: [file]));
    } catch (_) {
      _showMessage('Export failed. Try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportSales() async {
    setState(() => _isExporting = true);
    try {
      final file = await _exportService.buildSalesCsv();
      await SharePlus.instance.share(ShareParams(files: [file]));
    } catch (_) {
      _showMessage('Export failed. Try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  /// Copies the live SQLite database file to the cache directory and shares it.
  Future<void> _backupDatabase() async {
    setState(() => _isBackingUp = true);
    try {
      final srcPath = await DatabaseHelper.instance.getDatabasePath();
      if (!File(srcPath).existsSync()) {
        _showMessage('Database file not found.', isError: true);
        return;
      }
      final cacheDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
      final dest = File('${cacheDir.path}/tindatrack_backup_$timestamp.db');
      // Checkpoints the WAL first so the copy includes the latest sales.
      await DatabaseHelper.instance.createBackupCopy(dest.path);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(dest.path)],
          subject: 'TindaTrack Database Backup',
          text: 'TindaTrack backup from $timestamp',
        ),
      );
    } catch (e) {
      _showMessage('Backup failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  Future<void> _clearStoreData() async {
    // First confirm.
    final firstPass = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All Store Data?'),
        content: const Text(
          'This permanently deletes ALL items and sales history on this '
          'device. Categories are kept.\n\n'
          'Use this only when moving from the demo data to real store data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (firstPass != true || !mounted) return;

    // Second confirmation, typed.
    final secondPass = await showDialog<bool>(
      context: context,
      builder: (_) => const _TypeDeleteDialog(),
    );
    if (secondPass != true || !mounted) return;

    setState(() => _isClearing = true);
    try {
      await DatabaseHelper.instance.clearStoreData();
      if (!mounted) return;
      await context.read<InventoryProvider>().refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Store data cleared. Fresh start!'),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      _showMessage('Could not clear data. Try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade400 : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _sectionLabel('Appearance'),
          Card(
            margin: const EdgeInsets.only(bottom: 20),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Theme Display Mode',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choose between dynamic system sync, light mode, or dark theme.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto),
                          label: Text('System'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode),
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {context.watch<ThemeProvider>().themeMode},
                      onSelectionChanged: (newSelection) {
                        context.read<ThemeProvider>().setThemeMode(newSelection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          _sectionLabel('Data & Backups'),
          Card(
            margin: const EdgeInsets.only(bottom: 20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.history, color: Colors.indigo.shade600),
                  title: const Text('Stock Movements Audit Log'),
                  subtitle: const Text('View history of all restocks, sales, tingi unpacks, and voids'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StockMovementsScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  enabled: !_isExporting,
                  leading: Icon(Icons.table_view, color: Colors.teal.shade600),
                  title: const Text('Export Inventory CSV'),
                  subtitle: const Text('Share a spreadsheet of all items and stock levels'),
                  trailing: _exportTileIcon(),
                  onTap: _exportInventory,
                ),
                const Divider(height: 1),
                ListTile(
                  enabled: !_isExporting,
                  leading: Icon(Icons.receipt_long, color: Colors.amber.shade800),
                  title: const Text('Export Sales CSV'),
                  subtitle: const Text('Share every recorded sale, including voided ones'),
                  trailing: _exportTileIcon(),
                  onTap: _exportSales,
                ),
                const Divider(height: 1),
                ListTile(
                  enabled: !_isBackingUp,
                  leading: Icon(Icons.save_alt, color: Colors.blue.shade600),
                  title: const Text('Backup Database'),
                  subtitle: const Text('Share a full copy of the database (.db file)'),
                  trailing: _isBackingUp
                      ? const SizedBox(
                          width: 22, height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _isBackingUp ? null : _backupDatabase,
                ),
              ],
            ),
          ),
          _sectionLabel('Danger Zone'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              enabled: !_isClearing,
              leading: Icon(Icons.delete_forever, color: Colors.red.shade400),
              title: const Text('Clear All Store Data'),
              subtitle: const Text('Delete every item and sale. Cannot be undone.'),
              trailing: _isClearing
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : null,
              onTap: _clearStoreData,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Builder(
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );

  Widget? _exportTileIcon() => _isExporting
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
      : const Icon(Icons.chevron_right);
}

/// Typed-confirmation dialog. Owns its controller; enables the delete
/// button only when the exact word is entered.
class _TypeDeleteDialog extends StatefulWidget {
  const _TypeDeleteDialog();

  @override
  State<_TypeDeleteDialog> createState() => _TypeDeleteDialogState();
}

class _TypeDeleteDialogState extends State<_TypeDeleteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Are you absolutely sure?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Type DELETE to confirm.'),
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            controller: _controller,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'DELETE',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade400,
            foregroundColor: Colors.white,
          ),
          onPressed: _controller.text == 'DELETE'
              ? () => Navigator.of(context).pop(true)
              : null,
          child: const Text('DELETE EVERYTHING'),
        ),
      ],
    );
  }
}
