import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_server.dart';
import '../common/form_inputs.dart';
import 'qr_code.dart';

/// Exchanges a code for the key of this device.
typedef PairDevice = Future<Pairing> Function(
  Uri address, {
  required String code,
  required String deviceName,
});

/// Lets the user take a picture. Null if cancelled.
typedef PictureTaker = Future<Uint8List?> Function();

String defaultDeviceName() => switch (defaultTargetPlatform) {
  TargetPlatform.windows => 'PC',
  TargetPlatform.macOS => 'Mac',
  TargetPlatform.iOS => 'iPhone',
  TargetPlatform.android => 'Android phone',
  _ => 'Computer',
};

/// Asks for the address of the sync service and a pairing code, by scanning
/// the QR code where there is a camera.
class PairForm extends StatefulWidget {
  const PairForm({
    super.key,
    required this.onPaired,
    this.pair = HttpSyncServer.pair,
    this.address = '',
    this.link,
    this.takePicture,
  });

  final Future<void> Function(Pairing pairing, Uri address) onPaired;
  final PairDevice pair;
  final String address;

  /// Filled in if the app was opened with a link.
  final ConnectLink? link;
  final PictureTaker? takePicture;

  @override
  State<PairForm> createState() => _PairFormState();
}

class _PairFormState extends State<PairForm> {
  late final _address = TextEditingController(
    text: widget.link?.address ?? widget.address,
  );
  late final _code = TextEditingController(text: widget.link?.code);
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

  /// A pasted link has both the address and the code.
  void _useLink(ConnectLink link) {
    _address.text = link.address;
    _code.text = link.code;
  }

  Future<void> _scan() async {
    final picture = await widget.takePicture!();
    if (picture == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final text = await readQrCode(picture);
    if (!mounted) return;
    final link = text == null ? null : readConnectLink(text);
    if (link == null) {
      setState(() {
        _busy = false;
        _error = text == null
            ? 'No code was found in the picture. Hold the phone so that the '
                  'square fills most of the picture and is sharp, and try again.'
            : 'This is another kind of code. Scan the one that My Collection '
                  'shows on your computer.';
      });
      return;
    }
    _useLink(link);
    await _connect();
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

  Widget _field(
    TextEditingController controller,
    String label, {
    ValueChanged<String>? onChanged,
  }) => TextField(
    controller: controller,
    enabled: !_busy,
    autocorrect: false,
    enableSuggestions: false,
    decoration: fieldDecoration(label),
    onChanged: onChanged,
    onSubmitted: (_) => _connect(),
  );

  List<Widget> _typed() => [
    _field(
      _address,
      'Address of the sync service',
      onChanged: (text) {
        if (readConnectLink(text) case final link?) _useLink(link);
      },
    ),
    _field(_code, 'Pairing code'),
    _field(_name, 'Name of this device'),
    FilledButton.icon(
      onPressed: _busy ? null : _connect,
      icon: const Icon(Icons.link),
      label: Text(_busy ? 'Connecting…' : 'Connect'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final canScan = widget.takePicture != null && widget.link == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        if (canScan)
          FilledButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(_busy ? 'Connecting…' : 'Scan the code'),
          ),
        if (_error case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (canScan)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.symmetric(vertical: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: const Text('Type the address and code instead'),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: _typed(),
              ),
            ],
          )
        else
          ..._typed(),
      ],
    );
  }
}
