# The Industry app and the backend

Screens use one interface, `lib/core/repositories/industry_repository.dart`. It has two versions:
`SampleIndustryRepository` (invented data, the default) and `SupabaseIndustryRepository`.

    flutter run --dart-define=USE_SAMPLE_DATA=false

uses the FLEET1 backend. Add `SUPABASE_URL` and `SUPABASE_KEY` the same way for a local one.

## Google Maps

- The map needs an Android key. Copy `maps.example.json` to `maps.json` (git ignores it), fill it
  in, and add `--dart-define-from-file=maps.json` to every run and build. Without it the map is off.
- Address search and road routes go through the backend's `maps` function, which has its own key
  and a daily limit per login. Never put that key in the app.
- Pickup and delivery addresses are chosen on Google Maps, never typed. Google's place ID goes with
  the booking, so the driver's navigation opens at the exact place.
- A booking is priced by Google's road distance between the two addresses. Google's terms do not allow
  saving routes or distances, so only the price is kept.

## Signing in

Three ways: mobile number with a code by SMS, email with a password, and Google. Nobody can sign up alone.

- The first and the last need a Firebase and Google project. Copy `login.example.json` to `login.json` (git
  ignores it), fill it in, and add `--dart-define-from-file=login.json` to every run and build. Without it the
  app offers email only. `google-services.json` is not used: do not add it.
- Firebase only proves who holds the number (`lib/core/auth/number_proof.dart`). The backend decides which login
  it opens.
- The files in `lib/core/auth`, `lib/core/config/login_config.dart`, `lib/design/code_entry.dart` and
  `lib/features/auth/{login_number,login_ways,phone_code_screen}.dart` are the same in Fleet1 Partner. Change both.

## The company's quotation

- FLEET1's admin uploads the accepted quotation; the app shows it (`/m/quotation`) and opens its PDF from the private
  bucket `quotations`. It needs the backend migration `20261224074849_accepted_quotations.sql`: **without it the bills do
  not load**, because each bill also asks what it took from the quotation. Put the migration live before the app.
- A screen says "taken from your quotation" only when the server says so (`gives_prices`, `gives_details`, `quotation_gave`).

Rules to keep:

- every call has a 15-second limit, and server refusals become a `RepositoryException`;
- the request key goes through unchanged, so a retry cannot book twice;
- lists are read one page at a time; screens refresh only while seen (`FreshWhenSeen`);
- the server decides prices, permissions and statuses.

Still needed before launch:

| What | Why |
|---|---|
| Email service on the backend | First logins and new passwords use an emailed code |
| FLEET1's real rates and GST treatment | Bookings are refused until a rate card is published |
| Payment gateway | Paying in the app is hidden until its server callback exists |
| GPS provider | Truck positions come from the trucks' own devices |
| Push notifications | Today the list is inside the app only |
| Google Maps on iPhone | Needs its own key and iOS 14. The map is off there |
