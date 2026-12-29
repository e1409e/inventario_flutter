import 'dart:convert';
import 'package:crypto/crypto.dart';

class PinHasher {
  PinHasher._();

  static const String _salt = 'demo_local_inventory_v1:';

  static String hashPin(String pin) {
    final bytes = utf8.encode('$_salt$pin');
    return sha256.convert(bytes).toString();
  }
}