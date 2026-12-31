import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync_server.dart';
import '../common/form_inputs.dart';

/// Exchanges a code for the key of this device.
typedef PairDevice = Future<Pairing> Function(
  Uri address, {
  required String code,
  required String deviceName,
});

String defaultDeviceName() => switch (defaultTargetPlatform) {
  TargetPlatform.windows => 'PC',
  TargetPlatform.macOS => 'Mac',
  TargetPlatform.iOS => 'iPhone',
  TargetPlatform.android => 'Android phone',
  _ => 'Computer',
};

/// Asks for the address of the sync service and a pairing code.
class PairForm extends StatefulWidget {
  const PairForm({
    super.key,
    required this.onPaired,
    this.pair = HttpSyncServer.pair,
    this.address = '',
  });

  final Future<void> Function(Pairing pairing, Uri address) onPaired;
  final PairDevice pair;
  final String address;

  @override
  State<PairForm> createState() => _PairFormState();
}

class _PairFormState extends State<PairForm> {
  late final _address = TextEditingController(text: widget.address);
  final _code = TextEditingController();
  final _name = TextEditingController(text: defaultDeviceName());
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final address = parseServerAddress(_address.text);
      final pairing = await widget.pair(
        address,
        code: _code.text,
        deviceName: _name.text,
      );
      await widget.onPaired(pairing, address);
    } on FormatException catch (error) {
      _error = error.message;
    } on Exception catch (error) {
      _error = '$error';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _field(TextEditingController controller, String label) => TextField(
    controller: controller,
    enabled: !_busy,
    autocorrect: false,
    enableSuggestions: false,
    decoration: fieldDecoration(label),
    onSubmitted: (_) => _connect(),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      _field(_address, 'Address of the sync service'),
      _field(_code, 'Pairing code'),
      _field(_name, 'Name of this device'),
      if (_error case final error?)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      FilledButton.icon(
        onPressed: _busy ? null : _connect,
        icon: const Icon(Icons.link),
        label: Text(_busy ? 'Connecting…' : 'Connect'),
      ),
    ],
  );
}
