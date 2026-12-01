import 'dart:async';

import 'package:web/web.dart' as web;

web.HTMLInputElement? _primer;

void primeNumberKeyboard() {
  _primer?.remove();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'text'
    ..tabIndex = -1;
  input
    ..setAttribute('inputmode', 'numeric')
    ..setAttribute('aria-hidden', 'true')
    // 16 px or more, so iOS does not zoom the page when it takes focus.
    ..style.cssText =
        'position:fixed;left:0;bottom:0;width:1px;height:1px;opacity:0;'
        'font-size:16px;border:0;padding:0;pointer-events:none;';
  // Next to the engine's own text inputs, so it does not see the focus leave the app.
  (web.document.querySelector('flt-text-editing-host') ?? web.document.body)?.append(input);
  input.focus();
  _primer = input;
  // The sheet's own field has the focus by now; the hidden one is not needed.
  Timer(const Duration(milliseconds: 1200), () {
    input.remove();
    if (identical(_primer, input)) _primer = null;
  });
}
