// Platform helpers for chat attachments. Files can only be saved/opened in
// the web build; native builds report that saving isn't supported yet.
export 'chat_platform_stub.dart'
    if (dart.library.js_interop) 'chat_platform_web.dart';
