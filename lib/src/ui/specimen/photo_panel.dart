import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/legacy_importer.dart' show photoExtensions;
import '../../data/photo_repository.dart';
import 'specimen_controller.dart';

/// Returns the paths of image files chosen by the user.
typedef PhotoPicker = Future<List<String>> Function();

Future<List<String>> pickPhotos() async => [
  for (final file in await openFiles(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Photos', extensions: photoExtensions),
    ],
  ))
    file.path,
];

/// The photos linked to the shown specimen: thumbnails and a large view.
class PhotoPanel extends StatefulWidget {
  const PhotoPanel({
    super.key,
    required this.controller,
    this.picker = pickPhotos,
  });

  final SpecimenController controller;
  final PhotoPicker picker;

  @override
  State<PhotoPanel> createState() => _PhotoPanelState();
}

class _PhotoPanelState extends State<PhotoPanel> {
  int? _selectedId;

  Future<void> _add() async {
    final specNum = widget.controller.shown?.specNum;
    final paths = await widget.picker();
    // The dialog is not modal to the app's state: check the record is the same.
    if (paths.isEmpty || widget.controller.shown?.specNum != specNum) return;
    widget.controller.linkPhotos(paths);
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.controller.photos;
    final saved = widget.controller.shown?.specNum != null;
    final selected =
        photos.where((photo) => photo.id == _selectedId).firstOrNull ??
        photos.firstOrNull;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    photos.isEmpty ? 'Pictures' : 'Pictures (${photos.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Link photos',
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  onPressed: saved ? _add : null,
                ),
                IconButton(
                  tooltip: 'Remove this link (the photo file is kept)',
                  icon: const Icon(Icons.link_off),
                  onPressed: selected == null
                      ? null
                      : () => widget.controller.unlinkPhoto(selected.id),
                ),
              ],
            ),
            Expanded(
              child: selected == null
                  ? Center(
                      child: Text(
                        saved
                            ? 'No photos linked'
                            : 'Apply the new specimen before linking photos',
                      ),
                    )
                  : Row(
                      children: [
                        if (photos.length > 1) _thumbnails(photos, selected),
                        Expanded(child: _large(selected)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbnails(List<SpecimenPhoto> photos, SpecimenPhoto selected) =>
      SizedBox(
        width: 84,
        child: ListView.builder(
          itemCount: photos.length,
          itemBuilder: (context, index) {
            final photo = photos[index];
            return InkWell(
              onTap: () => setState(() => _selectedId = photo.id),
              child: Container(
                height: 64,
                margin: const EdgeInsets.only(bottom: 6, right: 8),
                decoration: BoxDecoration(
                  border: Border.all(
                    width: 2,
                    color: photo.id == selected.id
                        ? Theme.of(context).colorScheme.primary
                        : Colors.transparent,
                  ),
                ),
                child: _image(photo, cacheWidth: 160, compact: true),
              ),
            );
          },
        ),
      );

  Widget _large(SpecimenPhoto photo) => Tooltip(
    message: photo.path,
    waitDuration: const Duration(seconds: 1),
    child: InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog.fullscreen(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(maxScale: 8, child: _image(photo)),
              ),
              const Positioned(top: 8, right: 8, child: CloseButton()),
            ],
          ),
        ),
      ),
      child: SizedBox.expand(child: _image(photo, cacheWidth: 1000)),
    ),
  );

  Widget _image(SpecimenPhoto photo, {int? cacheWidth, bool compact = false}) =>
      Image.file(
        File(photo.path),
        key: ValueKey((photo.path, cacheWidth)),
        cacheWidth: cacheWidth,
        fit: BoxFit.contain,
        errorBuilder: (context, _, _) => Center(
          child: compact
              ? const Icon(Icons.broken_image_outlined)
              : Text(
                  'Photo not found:\n${photo.path}',
                  textAlign: TextAlign.center,
                ),
        ),
      );
}
