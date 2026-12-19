/// Whether to show the "Add to Home Screen" steps: true only in an iPhone or iPad browser
/// that is not already running VibeSync from the Home Screen.
library;

export 'install_check_stub.dart' if (dart.library.js_interop) 'install_check_web.dart';
