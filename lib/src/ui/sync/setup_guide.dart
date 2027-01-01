import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync/cloudflare_setup.dart';
import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_controller.dart';
import '../../data/sync/sync_server.dart';
import '../common/form_inputs.dart';
import '../common/open_link.dart';
import 'invite_card.dart';
import 'pair_form.dart';

typedef SetupFactory = CloudflareSetup Function(String key);

/// Leads a new user through putting their collection online, one step on each
/// page. The user only signs in to Cloudflare and copies one key.
class SetupGuide extends StatefulWidget {
  const SetupGuide({
    super.key,
    required this.sync,
    required this.onPaired,
    this.pair = HttpSyncServer.pair,
    this.openLink = openInBrowser,
    this.setup = CloudflareSetup.new,
  });

  final SyncController sync;

  /// Uploads this collection, or downloads the one that is online already.
  final Future<void> Function(Pairing pairing, Uri address) onPaired;
  final PairDevice pair;
  final LinkOpener openLink;
  final SetupFactory setup;

  @override
  State<SetupGuide> createState() => _SetupGuideState();
}

enum _Page { start, account, key, working, done }

class _SetupGuideState extends State<SetupGuide> {
  var _page = _Page.start;
  final _key = TextEditingController();
  List<CloudflareAccount> _accounts = const [];
  String? _accountId;
  SetupStep? _step;
  String? _error;
  ConnectLink? _invitation;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _go(_Page page) => setState(() {
    _page = page;
    _error = null;
  });

  Future<void> _install() async {
    final setup = widget.setup(_key.text);
    _go(_Page.working);
    try {
      _step = null;
      if (_accountId == null) {
        _accounts = await setup.accounts();
        if (_accounts.length > 1) {
          _accountId = _accounts.first.id;
          if (mounted) setState(() => _page = _Page.key);
          return; // Ask which one.
        }
        _accountId = _accounts.single.id;
      }
      final link = await setup.install(
        _accountId!,
        (
          service: await rootBundle.loadString('server/src/service.js'),
          worker: await rootBundle.loadString('server/src/worker.js'),
          schema: await rootBundle.loadString('server/schema.sql'),
        ),
        onStep: (step) {
          if (mounted) setState(() => _step = step);
        },
      );
      if (!mounted) return;
      // Not needed any more, and nobody should find it here.
      _key.clear();
      setState(() => _step = null);
      final address = Uri.parse(link.address);
      final pairing = await widget.pair(
        address,
        code: link.code,
        deviceName: defaultDeviceName(),
      );
      await widget.onPaired(pairing, address);
      if (!mounted) return;
      if (widget.sync.link == null) {
        Navigator.pop(context); // The user chose not to go on.
        return;
      }
      await widget.sync.syncNow();
      if (mounted) _go(_Page.done);
    } on Exception catch (error) {
      if (!mounted) return;
      if (error is SetupException && error.isKeyProblem) _accountId = null;
      setState(() {
        _page = _Page.key;
        _error = '$error';
      });
    } finally {
      setup.close();
    }
  }

  Future<void> _invite() async {
    try {
      final code = await widget.sync.server!.createCode();
      _invitation = (address: widget.sync.link!.address, code: code);
      _error = null;
    } on Exception catch (error) {
      _error = '$error';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final (title, content, actions) = switch (_page) {
      _Page.start => _startPage(),
      _Page.account => _accountPage(),
      _Page.key => _keyPage(),
      _Page.working => _workingPage(),
      _Page.done => _donePage(),
    };
    return PopScope(
      canPop: _page != _Page.working,
      child: AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                if (_error case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ...content,
              ],
            ),
          ),
        ),
        actions: actions,
      ),
    );
  }

  Widget _cancel() => TextButton(
    onPressed: () => Navigator.pop(context),
    child: const Text('Cancel'),
  );

  Widget _back(_Page page) =>
      TextButton(onPressed: () => _go(page), child: const Text('Back'));

  (String, List<Widget>, List<Widget>) _startPage() {
    final count = widget.sync.store.specimens.allSpecNums().length;
    return (
      'Use your collection on all your devices',
      [
        Text(
          'Your collection of $count specimens will be stored in an online '
          'account that belongs to you, so that your phone and other computers '
          'can have it too.',
        ),
        const Text(
          '•  It takes about 5 minutes, once.\n'
          '•  It is free, and no payment card is needed.\n'
          '•  This computer keeps its complete collection, and you can stop '
          'using the online copy at any time.\n'
          '•  The account is with Cloudflare, a large internet company. It '
          'stores everything you entered, including prices and localities, but '
          'not your photos. Only devices that you connect can read it.',
        ),
      ],
      [
        _cancel(),
        FilledButton(
          onPressed: () => _go(_Page.account),
          child: const Text('Start'),
        ),
      ],
    );
  }

  (String, List<Widget>, List<Widget>) _accountPage() => (
    'Step 1 of 3: your free account',
    [
      const Text(
        'Choose the button below. In the page that opens, enter your email '
        'address and a new password, and choose Sign up.\n\n'
        'Then open the email that Cloudflare sends you, and choose the link in '
        'it. You can skip anything else Cloudflare offers.',
      ),
      OutlinedButton.icon(
        onPressed: () => widget.openLink(CloudflareSetup.signUpPage),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open the sign-up page'),
      ),
      const Text('Come back here when you have done this.'),
    ],
    [
      _back(_Page.start),
      FilledButton(
        onPressed: () => _go(_Page.key),
        child: const Text('I have an account'),
      ),
    ],
  );

  (String, List<Widget>, List<Widget>) _keyPage() => (
    'Step 2 of 3: let the app set it up',
    [
      const Text(
        '1. Choose the button below, and sign in if you are asked to. '
        'Everything on the page is already filled in.\n'
        '2. At the bottom, choose Continue to summary, then Create token.\n'
        '3. Copy the long key that appears. It starts with cfut_, and Cloudflare '
        'calls it a token.\n'
        '4. Come back here and choose Paste.',
      ),
      OutlinedButton.icon(
        onPressed: () => widget.openLink(CloudflareSetup.newKeyPage),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open the page for the key'),
      ),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: TextField(
              controller: _key,
              obscureText: true,
              decoration: fieldDecoration('Key from Cloudflare'),
              onChanged: (_) => setState(() => _accountId = null),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (!mounted) return;
              setState(() {
                _key.text = data?.text?.trim() ?? '';
                _accountId = null;
                _accounts = const [];
              });
            },
            icon: const Icon(Icons.paste),
            label: const Text('Paste'),
          ),
        ],
      ),
      if (_accounts.length > 1 && _accountId != null)
        ValueDropdown(
          label: 'Which account?',
          value: _accountId!,
          items: {for (final account in _accounts) account.id: account.name},
          enabled: true,
          onChanged: (id) => setState(() => _accountId = id),
        ),
      const Text(
        'The key is used only now and is not kept. Do not give it to anyone.',
      ),
    ],
    [
      _back(_Page.account),
      FilledButton(
        onPressed: _key.text.trim().isEmpty ? null : _install,
        child: const Text('Set up and upload'),
      ),
    ],
  );

  (String, List<Widget>, List<Widget>) _workingPage() {
    final step = _step;
    return (
      'Step 3 of 3: setting up',
      [
        const LinearProgressIndicator(),
        Text('${step?.label ?? 'Connecting'}…'),
        if (step == SetupStep.waiting)
          const Text(
            'For a new account this can take several minutes. Leave this window '
            'open.',
          ),
      ],
      const [],
    );
  }

  (String, List<Widget>, List<Widget>) _donePage() => (
    'Your collection is online',
    [
      if (widget.sync.status == SyncStatus.ready)
        const Text(
          'From now on every change is sent by itself, whenever there is an '
          'internet connection.',
        )
      else
        Text(
          widget.sync.message ??
              'The upload has not finished. It goes on by itself.',
        ),
      if (_invitation case final invitation?)
        InviteCard(link: invitation, server: widget.sync.server!)
      else
        FilledButton.icon(
          onPressed: _invite,
          icon: const Icon(Icons.qr_code),
          label: const Text('Connect my phone'),
        ),
      const Text(
        'For safety you can now delete the key: open the page, choose ⋯ next '
        'to “My Collection setup”, then Delete. Sync goes on without it.',
      ),
      TextButton.icon(
        onPressed: () => widget.openLink(CloudflareSetup.keysPage),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open the page with keys'),
      ),
    ],
    [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
