import 'package:flutter/foundation.dart';

/// Computador usa a interface própria de desktop; celular e web seguem com a
/// interface de toque.
bool usarLayoutDesktop() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);
