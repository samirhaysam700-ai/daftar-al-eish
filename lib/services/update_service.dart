import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

class UpdateService {
  UpdateService._();

  static const String githubOwner = 'samirhaysam700-ai';
  static const String githubRepo = 'daftar-al-eish';
  static const String latestReleaseApi =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String releasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases';

  static const MethodChannel _installerChannel =
      MethodChannel('daftar_al_eish/installer');

  static Future<String> getCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  static Future<String> getCurrentVersionFull() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  }

  static bool isNewerVersion(String latest, String current) {
    final cleanLatest = _cleanVersion(latest);
    final cleanCurrent = _cleanVersion(current);
    final lParts = cleanLatest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final cParts = cleanCurrent.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLen = lParts.length > cParts.length ? lParts.length : cParts.length;
    for (int i = 0; i < maxLen; i++) {
      final l = i < lParts.length ? lParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static String _cleanVersion(String v) {
    return v.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
  }

  static Future<UpdateInfo> checkForUpdate() async {
    final current = await getCurrentVersion();
    final response = await http
        .get(
          Uri.parse(latestReleaseApi),
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      return UpdateInfo(
        currentVersion: current,
        latestVersion: current,
        releaseName: 'لا توجد إصدارات بعد',
        releaseNotes: '',
        htmlUrl: releasesPageUrl,
        hasUpdate: false,
      );
    }
    if (response.statusCode != 200) {
      throw Exception('تعذّر الاتصال بـ GitHub (رمز ${response.statusCode})');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = (data['tag_name'] as String?) ?? current;
    final cleanLatest = _cleanVersion(tagName);
    final releaseName = (data['name'] as String?) ?? tagName;
    final releaseNotes = (data['body'] as String?) ?? '';
    final htmlUrl = (data['html_url'] as String?) ?? releasesPageUrl;

    String? apkUrl;
    int? apkSize;
    final assets = (data['assets'] as List<dynamic>?) ?? const [];
    for (final a in assets) {
      final map = a as Map<String, dynamic>;
      final name = ((map['name'] as String?) ?? '').toLowerCase();
      if (name.endsWith('.apk')) {
        apkUrl = map['browser_download_url'] as String?;
        apkSize = (map['size'] as num?)?.toInt();
        break;
      }
    }

    return UpdateInfo(
      currentVersion: current,
      latestVersion: cleanLatest,
      releaseName: releaseName,
      releaseNotes: releaseNotes,
      downloadUrl: apkUrl,
      htmlUrl: htmlUrl,
      assetSize: apkSize,
      hasUpdate: isNewerVersion(cleanLatest, current) && apkUrl != null,
    );
  }

  static Future<String> downloadApk(
    String url,
    String version, {
    void Function(double progress, int received, int total)? onProgress,
  }) async {
    final baseDir = await getApplicationCacheDirectory();
    final updatesDir = Directory(p.join(baseDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    } else {
      // Remove older cached APKs
      for (final entity in updatesDir.listSync()) {
        if (entity is File && entity.path.endsWith('.apk')) {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    }

    final filePath = p.join(updatesDir.path, 'daftar_al_eish_v$version.apk');
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      final streamed = await client.send(request).timeout(const Duration(seconds: 30));
      if (streamed.statusCode != 200) {
        throw Exception('فشل تحميل ملف التحديث (رمز ${streamed.statusCode})');
      }

      final total = streamed.contentLength ?? 0;
      int received = 0;
      final file = File(filePath);
      final sink = file.openWrite();

      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (onProgress != null) {
          final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          onProgress(ratio, received, total);
        }
      }
      await sink.flush();
      await sink.close();
      return filePath;
    } finally {
      client.close();
    }
  }

  static Future<bool> canInstallPackages() async {
    final allowed = await _installerChannel.invokeMethod<bool>('canInstallPackages');
    return allowed ?? false;
  }

  static Future<void> openInstallSettings() async {
    await _installerChannel.invokeMethod<bool>('openInstallSettings');
  }

  static Future<void> installApk(String filePath) async {
    await _installerChannel.invokeMethod<bool>(
      'installApk',
      {'path': filePath},
    );
  }
}
