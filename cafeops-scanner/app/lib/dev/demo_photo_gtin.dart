import '../core/util/gs1.dart';

/// The sample label photo prints 00078742351829, whose check digit is wrong
/// for the Provolone product (00078742351827). A person typing what the photo
/// shows should still get that product, so the prototype maps it, also when
/// the last digit is left off (0007874235182). Dev only: real labels never
/// need this.
const _photoGtins = {'00078742351829', '00007874235182'};
const _productGtin = '00078742351827';

String demoPhotoGtinAlias(String input) {
  if (input.isEmpty || !isDigits(input) || input.length > 14) return input;
  return _photoGtins.contains(padGtin14(input)) ? _productGtin : input;
}
