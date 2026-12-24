import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Où sont rangés les secrets (clé privée Enable Banking, identifiant de session).
/// Ils ne vont jamais dans la base SQLite, qui peut partir dans la sauvegarde Google ou un export.
abstract class SecretStore {
  Future<String?> read(String key);

  /// [value] null supprime le secret.
  Future<void> write(String key, String? value);
}

/// Stockage chiffré d'Android (clé dans le Keystore matériel du téléphone).
class DeviceSecretStore implements SecretStore {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

/// Pour les tests.
class MemorySecretStore implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
