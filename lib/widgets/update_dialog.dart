import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/update_service.dart';

Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _UpdateDialog(info: info),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo info;

  const _UpdateDialog({required this.info});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String _status = '';
  String? _error;

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _startUpdate() async {
    final url = widget.info.downloadUrl;
    if (url == null) return;

    setState(() {
      _downloading = true;
      _error = null;
      _progress = 0;
      _status = 'جارٍ التحضير للتحميل...';
    });

    try {
      final canInstall = await UpdateService.canInstallPackages();
      if (!canInstall) {
        await UpdateService.openInstallSettings();
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _error =
              'اسمح بتثبيت التطبيقات من مصدر «دفتر العيش» في الإعدادات التي فُتحت، ثم اضغط تحديث مجدداً.';
        });
        return;
      }

      final filePath = await UpdateService.downloadApk(
        url,
        widget.info.latestVersion,
        onProgress: (ratio, received, total) {
          if (!mounted) return;
          setState(() {
            _progress = ratio;
            _status = total > 0
                ? 'جارٍ التحميل... ${_formatBytes(received)} / ${_formatBytes(total)}'
                : 'جارٍ التحميل... ${_formatBytes(received)}';
          });
        },
      );

      if (!mounted) return;
      setState(() => _status = 'جارٍ فتح مُثبّت التحديث...');
      await UpdateService.installApk(filePath);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'تعذّر التحديث: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.system_update_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'تحديث جديد متاح',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الإصدار الحالي: ${info.currentVersion}\nالإصدار الجديد: ${info.latestVersion}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (info.assetSize != null && info.assetSize! > 0) ...[
              const SizedBox(height: 4),
              Text(
                'الحجم: ${_formatBytes(info.assetSize!)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (info.releaseNotes.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'الجديد في هذا التحديث:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                info.releaseNotes.trim(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress > 0 ? _progress : null),
              const SizedBox(height: 8),
              Text(_status, style: Theme.of(context).textTheme.bodySmall),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('لاحقاً'),
          ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(120, 44)),
          onPressed: _downloading || info.downloadUrl == null ? null : _startUpdate,
          child: Text(_downloading ? 'جارٍ التحديث...' : 'تحميل وتثبيت'),
        ),
      ],
    );
  }
}
