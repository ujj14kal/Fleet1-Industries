enum SignUpRole { manufacturer, transporter }

enum LoadsCarried { part, full, both }

/// What someone has typed and chosen while signing up. It lives in memory
/// until the app closes, and is never saved or sent. Passwords are not kept.
class SignUpDraft {
  SignUpRole? role;
  String name = '', company = '', phone = '', email = '';
  String street = '', city = '', state = '', pin = '';
  LoadsCarried? loads;
  String? baseCity;
  final deliveryCities = <String>{};

  /// Truck type id to number plate, which may be empty.
  final trucks = <String, String>{};

  static SignUpDraft current = SignUpDraft();
}
