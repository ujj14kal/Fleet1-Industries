import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';

/// Every piece of the design kit on one long page, for tests and pictures.
class Gallery extends StatefulWidget {
  const Gallery({super.key});

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  final from = TextEditingController(text: 'Bengaluru');
  final to = TextEditingController(text: 'Mumbai');
  var chip = 0, segment = 0, truck = 0, tab = 0, on = true, page = 0;

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        F1Header.bar(
          title: 'New shipment',
          subtitle: 'Step 4 of 4 · Truck',
          onBack: () {},
          child: const F1Road(
            onNavy: true,
            stops: ['Pickup', 'Delivery', 'Load', 'Truck'],
            index: 3,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(F1Space.gutter),
            children: [
              for (final piece in _pieces) ...[
                piece,
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        F1ActionBar(
          title: 'Bolero, 8 ft',
          sub: '900 kg · 90% full',
          onBack: () {},
          safeBottom: false,
          action: F1Button.go('Next', expand: false, onPressed: () {}),
        ),
      ],
    ),
    bottomNavigationBar: F1TabBar(
      index: tab,
      onTap: (i) => setState(() => tab = i),
      tabs: const [
        (icon: F1Icons.home, label: 'Home', isAction: false),
        (icon: F1Icons.shipments, label: 'Shipments', isAction: false),
        (icon: F1Icons.create, label: 'Create', isAction: true),
        (icon: F1Icons.tracking, label: 'Tracking', isAction: false),
        (icon: F1Icons.profile, label: 'Profile', isAction: false),
      ],
    ),
  );

  List<Widget> get _pieces => [
    Text('Where is it going?', style: F1Text.claim),
    F1RouteField(from: from, to: to),
    F1Button.go('Find trucks', onPressed: () {}),
    F1Button('Sign in', onPressed: () {}, loading: true),
    F1Button('Next', onPressed: null),
    Row(
      spacing: 12,
      children: [
        for (final (kind, label) in [
          (F1ButtonKind.ghost, 'Cancel'),
          (F1ButtonKind.soft, 'Call'),
          (F1ButtonKind.navy, 'Assign'),
        ])
          Expanded(
            child: F1Button(label, kind: kind, small: true, onPressed: () {}),
          ),
      ],
    ),
    F1Button('Sign out', kind: F1ButtonKind.danger, onPressed: () {}),
    F1Button('Remove', kind: F1ButtonKind.dangerSolid, onPressed: () {}),
    const F1Field(label: 'Goods', placeholder: 'Electronics'),
    const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(child: F1Field(label: 'Units')),
        Expanded(
          child: F1Field(label: 'Total weight', unit: 'kg'),
        ),
      ],
    ),
    const F1Field(
      label: 'Phone',
      prefix: '+91',
      error: 'Enter all 10 digits of the phone number.',
    ),
    const F1PasswordField(),
    F1Check(
      label: 'Save this receiver',
      value: on,
      onChanged: (v) => setState(() => on = v),
    ),
    const F1Search(placeholder: 'Code, city or goods'),
    F1Chips(
      padding: EdgeInsets.zero,
      onNavy: false,
      selected: chip,
      onSelected: (v) => setState(() => chip = v),
      chips: const [
        (value: 0, label: 'All', count: 6),
        (value: 1, label: 'Booked', count: 1),
        (value: 2, label: 'Picked up', count: 1),
        (value: 3, label: 'At hub', count: null),
      ],
    ),
    F1Segments(
      labels: const ['Part load', 'Full truck'],
      index: segment,
      onChanged: (i) => setState(() => segment = i),
    ),
    F1ListHead('On the road', count: 5, link: 'All shipments', onLink: () {}),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        F1Stages(counts: const [1, 1, 1, 2, 1], onTap: (_) {}),
      ],
    ),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final s in F1Status.values)
          F1ShipmentRow(
            from: 'Bengaluru',
            to: 'Mumbai',
            sub: 'F11234 · Electronics · 9:05 am',
            status: s,
            onTap: () {},
          ),
      ],
    ),
    F1TruckCard(
      picture: Image.asset('assets/images/bolero_8ft.webp'),
      title: 'Bolero',
      tag: 'Best fit',
      sub: '8 ft · carries 1,000 kg',
      fits: true,
      fill: .9,
      verdict: 'Under limit',
      detail: '100 kg spare',
      selected: truck == 0,
      onTap: () => setState(() => truck = 0),
    ),
    F1TruckCard(
      picture: const F1Rig(width: 80),
      title: 'Full truck',
      sub: 'The whole truck, only your goods',
      fill: .2,
      verdict: '4,100 kg short',
      detail: 'From 5,000 kg',
      selected: truck == 1,
      onTap: () => setState(() => truck = 1),
    ),
    F1TruckCard(
      picture: Image.asset('assets/images/tata_ace_7ft.webp'),
      title: 'Tata Ace',
      sub: '7 ft · carries 750 kg',
      fits: false,
      fill: 1.2,
      verdict: 'Over limit',
      detail: '150 kg over',
      selected: false,
      onTap: () {},
    ),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        const F1Specs([
          ('Goods', 'Electronics'),
          ('Units', '24'),
          ('Weight', '480 kg'),
        ]),
        const F1Fact('Full name', 'Arjun Rao'),
        const F1Row(
          leading: F1Avatar('Ramesh Kumar', navy: true),
          title: 'Ramesh Kumar',
          trailing: F1Plate('KA 01 AB 4821'),
        ),
        F1Row(
          title: 'Push notifications',
          sub: 'Alerts on this phone',
          trailing: F1Switch(
            value: on,
            onChanged: (v) => setState(() => on = v),
          ),
        ),
        F1Row(
          leading: const F1Icon(F1Icons.settings),
          title: 'Language',
          sub: 'Text used in the app',
          value: 'English',
          onTap: () {},
        ),
      ],
    ),
    const F1Panel(
      zones: [
        F1Road(stops: F1Status.stages, index: 3),
        F1Timeline([
          (
            time: '9:05 am',
            date: '22 Dec',
            title: 'Picked up',
            body: 'Gate 2, Bengaluru',
            when: F1When.done,
          ),
          (
            time: '1:30 pm',
            date: null,
            title: 'On the way',
            body: 'Near Hubballi',
            when: F1When.now,
          ),
          (
            time: '6:30 pm',
            date: null,
            title: 'Delivery',
            body: null,
            when: F1When.next,
          ),
        ]),
      ],
    ),
    const F1Notice(
      title: 'This phone is offline',
      body: 'We will save your changes when it is back.',
      kind: F1NoticeKind.warn,
    ),
    F1Notice(
      title: 'Not saved',
      body: 'Try again in a moment.',
      kind: F1NoticeKind.error,
      action: 'Try again',
      onAction: () {},
    ),
    F1Empty(
      icon: F1Icons.shipments,
      title: 'No shipments yet',
      body: 'Create one and it will show up here.',
      action: 'Create shipment',
      onAction: () {},
    ),
    const F1Skeleton(height: 60, radius: F1Radius.card),
    F1LoadFailed(onRetry: () {}),
  ];
}
