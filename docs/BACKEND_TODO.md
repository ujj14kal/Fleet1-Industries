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
- Google's terms do not allow saving routes or distances. Prices use FLEET1's own distances.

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
