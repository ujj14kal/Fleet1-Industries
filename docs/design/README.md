# Building a screen with the FLEET1 design kit

`lib/design/` holds the design in code. A screen imports one file:

```dart
import '../../../design/design.dart';
```

| File | What is in it |
| --- | --- |
| `tokens.dart` | `F1Colors`, `F1Text`, `F1Space`, `F1Radius`, `F1Shadow`, `F1Motion` |
| `icons.dart` | `F1Icon`, `F1Logo`, `F1Rig` (the truck drawing) |
| `controls.dart` | `F1Button`, `F1Button.go`, `F1Link`, `F1Field`, `F1PasswordField`, `F1RouteField`, `F1Search`, `F1Chips`, `F1ChoicePill`, `F1Segments`, `F1Check`, `F1Radio`, `F1Switch` |
| `layout.dart` | `F1Header`, `F1Header.bar`, `F1IconButton`, `F1Avatar`, `F1Panel`, `F1ListHead`, `F1Row`, `F1Fact`, `F1Notice`, `F1Empty`, `F1LoadFailed`, `F1ActionBar`, `F1TabBar`, `showF1Sheet`, `showF1Toast`, `F1AtMost` |
| `shipment.dart` | `F1Status`, `F1Badge`, `F1Steps`, `F1ShipmentRow`, `F1Route`, `F1TruckCard`, `F1Meter`, `F1Specs`, `F1Timeline`, `F1Road`, `F1Stages`, `F1Plate`, `F1Skeleton` |

`test/design/gallery.dart` uses every piece once. Copy from there.

## How the design works

- One amber button on a screen: the main action. Other actions are navy, soft, ghost or a link.
- Navy header, light page, white `F1Panel`s. No card inside a card: give a panel more `zones`.
- 20 at the sides (`F1Space.gutter`), 32 between sections, 12 between cards.
- Plus Jakarta Sans for names, titles and numbers. DM Sans for the rest. Both come with `F1Text`.
- Amber is never a text colour on a light ground. Use `F1Colors.amberInk`.
- Status is always a word and a mark, never colour alone.
- Short, plain words. Buttons say what happens: "Find trucks", not "Submit".
- Loading shows `F1Skeleton` in the shape of the page. An empty list shows `F1Empty`. A failed load shows `F1LoadFailed`.

## Rules

1. Only the look and the layout change. Keep the repositories, services, routes, permission checks and safety checks that a screen has today.
2. Never make up data for a real user. Parts of the design with no backend yet are static: they look right, say "Coming soon" or "Not available yet", save nothing, and carry a `// STATIC:` comment that names the backend they need. Example values show only in sample-data mode.
3. If a screen has something the design forgot, keep it and dress it in the kit.
4. Do not edit `lib/design/`, the theme, `m_shell.dart` or `lib/shared/widgets/`: other screens use them. If a piece is missing, build it in your own screen's folder.
5. A new route goes into `app_router.dart` as a small addition.
6. No fixed heights around text. It must fit 320 wide and letters twice the normal size.

## Checking

```bash
tool/cloud_setup.sh
export PATH=/opt/fl/flutter/bin:$PATH
flutter analyze
flutter test
```

Pictures of your screen, to hold next to the design:

```bash
flutter test test/design/shots_test.dart --dart-define=SHOTS=/m/home,/m/home@600
```

They go to `build/shots/`. `@600` scrolls down first.
