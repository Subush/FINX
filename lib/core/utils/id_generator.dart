import 'package:uuid/uuid.dart';

class IdGen {
  static const Uuid _uuid = Uuid();

  static String next([String prefix = 'id']) {
    final compact = _uuid.v4().replaceAll('-', '').substring(0, 12);
    return '${prefix}_$compact';
  }
}
