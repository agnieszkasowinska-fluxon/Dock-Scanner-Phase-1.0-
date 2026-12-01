import 'keyboard_primer_stub.dart'
    if (dart.library.js_interop) 'keyboard_primer_web.dart'
    as impl;

/// Raises the number keypad inside the tap that opens a sheet with a number
/// field. iOS Safari only shows the keyboard for a focus made directly in the
/// tap's own call stack, so a focus request after the sheet has animated in
/// (R-C.59) leaves the keyboard down until the user taps the field. Call this
/// first in the tap handler, before any `await`. A hidden number input takes the
/// focus now and the sheet's own field takes it over; the hidden one removes
/// itself after a moment (R-C.107). Does nothing outside the web.
void primeNumberKeyboard() => impl.primeNumberKeyboard();
