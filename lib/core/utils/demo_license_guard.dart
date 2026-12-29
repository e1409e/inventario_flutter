import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum DemoAccessStatus {
  active,
  expired,
  clockTampered,
  tampered,
  unlocked,
}

class DemoLicenseResult {
  final DemoAccessStatus status;
  final DateTime? expiresAt;
  final Duration? remaining;

  const DemoLicenseResult({
    required this.status,
    this.expiresAt,
    this.remaining,
  });

  bool get isAllowed =>
      status == DemoAccessStatus.active || status == DemoAccessStatus.unlocked;
}

class DemoLicenseGuard {
  // Reemplazar con los 64 caracteres hexadecimales generados en el Paso 1
  static const String _unlockKeyHash = 'deb436c365de323ae64c5c811f6df27809e3e7fa33fb8fb91469e954465195ca';
  static const String _keySalt = 'demo_local_license_v1:';
  static const String _integritySalt = 'demo_local_state_sig_v1:';

  static const Duration _trialDuration = Duration(hours: 24);
  static const Duration _clockTolerance = Duration(minutes: 5);

  // Tope absoluto de respaldo por si borran el archivo local (.sys_runtime.dat)
  static final DateTime _hardExpiry = DateTime.utc(2027, 1, 31, 23, 59, 59);

  final File? _stateFileOverride;
  final DateTime Function() _clock;

  /// Los parámetros opcionales facilitan pruebas unitarias sin esperar 24h.
  DemoLicenseGuard({
    File? stateFileOverride,
    DateTime Function()? clock,
  })  : _stateFileOverride = stateFileOverride,
        _clock = clock ?? (() => DateTime.now().toUtc());

  static String _hashKey(String rawKey) =>
      sha256.convert(utf8.encode('$_keySalt$rawKey')).toString();

  static String _computeSignature({
    required String firstRunIso,
    required String lastSeenIso,
    required bool unlocked,
  }) {
    final payload = '$_integritySalt$firstRunIso|$lastSeenIso|$unlocked';
    return sha256.convert(utf8.encode(payload)).toString();
  }

  Future<File> _stateFile() async {
    if (_stateFileOverride != null) return _stateFileOverride;
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File(p.join(dir.path, '.sys_runtime.dat'));
  }

  Future<DemoLicenseResult> checkStatus() async {
    final now = _clock().toUtc();
    final file = await _stateFile();

    if (!await file.exists()) {
      if (!now.isBefore(_hardExpiry)) {
        return DemoLicenseResult(
          status: DemoAccessStatus.expired,
          expiresAt: _hardExpiry,
          remaining: Duration.zero,
        );
      }

      await _writeState(
        file,
        firstRun: now,
        lastSeen: now,
        unlocked: false,
      );

      final trialEnd = now.add(_trialDuration);
      final effectiveEnd =
          trialEnd.isBefore(_hardExpiry) ? trialEnd : _hardExpiry;
      return DemoLicenseResult(
        status: DemoAccessStatus.active,
        expiresAt: effectiveEnd,
        remaining: effectiveEnd.difference(now),
      );
    }

    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const DemoLicenseResult(status: DemoAccessStatus.tampered);
      }

      final firstRunIso = decoded['firstRun'];
      final lastSeenIso = decoded['lastSeen'];
      final unlocked = decoded['unlocked'];
      final storedSig = decoded['sig'];

      if (firstRunIso is! String ||
          lastSeenIso is! String ||
          unlocked is! bool ||
          storedSig is! String) {
        return const DemoLicenseResult(status: DemoAccessStatus.tampered);
      }

      final expectedSig = _computeSignature(
        firstRunIso: firstRunIso,
        lastSeenIso: lastSeenIso,
        unlocked: unlocked,
      );
      if (storedSig != expectedSig) {
        return const DemoLicenseResult(status: DemoAccessStatus.tampered);
      }

      if (unlocked) {
        return const DemoLicenseResult(status: DemoAccessStatus.unlocked);
      }

      final firstRun = DateTime.tryParse(firstRunIso)?.toUtc();
      final lastSeen = DateTime.tryParse(lastSeenIso)?.toUtc();
      if (firstRun == null || lastSeen == null) {
        return const DemoLicenseResult(status: DemoAccessStatus.tampered);
      }

      // Margen de 5 min para evitar bloqueos falsos por ajustes NTP de Windows
      if (now.isBefore(lastSeen.subtract(_clockTolerance))) {
        return const DemoLicenseResult(status: DemoAccessStatus.clockTampered);
      }

      final effectiveLastSeen = now.isAfter(lastSeen) ? now : lastSeen;
      if (effectiveLastSeen.isAfter(lastSeen)) {
        await _writeState(
          file,
          firstRun: firstRun,
          lastSeen: effectiveLastSeen,
          unlocked: false,
        );
      }

      final trialEnd = firstRun.add(_trialDuration);
      final effectiveEnd =
          trialEnd.isBefore(_hardExpiry) ? trialEnd : _hardExpiry;

      if (!now.isBefore(effectiveEnd)) {
        return DemoLicenseResult(
          status: DemoAccessStatus.expired,
          expiresAt: effectiveEnd,
          remaining: Duration.zero,
        );
      }

      return DemoLicenseResult(
        status: DemoAccessStatus.active,
        expiresAt: effectiveEnd,
        remaining: effectiveEnd.difference(now),
      );
    } catch (_) {
      return const DemoLicenseResult(status: DemoAccessStatus.tampered);
    }
  }

  Future<bool> unlockWithKey(String input) async {
    final normalized = input.trim();
    if (normalized.isEmpty) return false;

    final expected = _unlockKeyHash.trim().toLowerCase();
    if (expected.length != 64 || _hashKey(normalized) != expected) {
      return false;
    }

    final file = await _stateFile();
    final now = _clock().toUtc();
    await _writeState(
      file,
      firstRun: now,
      lastSeen: now,
      unlocked: true,
    );
    return true;
  }

  Future<void> _writeState(
    File file, {
    required DateTime firstRun,
    required DateTime lastSeen,
    required bool unlocked,
  }) async {
    final firstRunIso = firstRun.toIso8601String();
    final lastSeenIso = lastSeen.toIso8601String();
    final sig = _computeSignature(
      firstRunIso: firstRunIso,
      lastSeenIso: lastSeenIso,
      unlocked: unlocked,
    );

    final payload = jsonEncode({
      'firstRun': firstRunIso,
      'lastSeen': lastSeenIso,
      'unlocked': unlocked,
      'sig': sig,
    });

    await file.writeAsString(payload, flush: true);
  }
}