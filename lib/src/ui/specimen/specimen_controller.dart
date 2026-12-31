import 'package:flutter/foundation.dart';

import '../../data/app_database.dart';
import '../../data/collection_store.dart';
import '../../data/photo_repository.dart';
import '../../data/specimen_repository.dart';
import '../../domain/specimen.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_type.dart';
import '../../domain/specimen_validator.dart';

/// The user's answer when a nation or state is not in the tables.
enum NewPlaceAnswer { add, dontAdd, cancel }

/// Asks whether to add [name] ("nation" or "state / province") to the tables.
typedef NewPlacePrompt = Future<NewPlaceAnswer> Function(
  String kind,
  String name,
);

/// State of the Specimen tab: which record is shown, and any edit in progress.
class SpecimenController extends ChangeNotifier {
  SpecimenController(this.store, {this.onChanged}) {
    _specNums = store.specimens.allSpecNums();
    if (_specNums.isNotEmpty) _load(_specNums.first);
  }

  final CollectionStore store;

  /// Called after the stored collection has changed.
  final VoidCallback? onChanged;

  late List<int> _specNums;
  Specimen? _saved;
  Specimen? _draft;
  List<SpecimenPhoto> _photos = const [];
  Map<SpecimenField, String> _errors = const {};
  int _formRevision = 0;
  bool _applying = false;

  /// The record as the form should show it: the edit in progress, if any.
  Specimen? get shown => _draft ?? _saved;
  List<SpecimenPhoto> get photos =>
      _draft?.specNum == null && isEditing ? const [] : _photos;
  Map<SpecimenField, String> get errors => _errors;

  /// Changes whenever values changed other than by typing, so that text fields
  /// know to reload.
  int get formRevision => _formRevision;

  bool get isEditing => _draft != null;
  bool get isModified =>
      _draft != null && _draft != (_draft!.specNum == null ? _blank : _saved);
  Specimen? _blank;

  /// The sequence number of the shown specimen. For one not yet saved, the
  /// number it will get.
  int? get sequenceNumber => shown == null
      ? null
      : shown!.specNum ?? store.specimens.nextSequenceNumber();

  /// Whether that number can still change, when the specimen is synced.
  bool get isProvisional =>
      store.sync.isSetUp &&
      shown != null &&
      (shown!.specNum == null || store.sync.isProvisional(shown!.specNum!));

  int get count => _specNums.length;
  int get index => _saved == null ? -1 : _specNums.indexOf(_saved!.specNum!);

  void showAt(int index) {
    if (isEditing || index < 0 || index >= _specNums.length) return;
    _load(_specNums[index]);
    notifyListeners();
  }

  /// Shows a record. Returns false if an edit is in progress or it is missing.
  bool show(int specNum) {
    if (isEditing || !_specNums.contains(specNum)) return false;
    _load(specNum);
    notifyListeners();
    return true;
  }

  bool findById(String specId) {
    final specNum = store.specimens.findSpecNum(specId);
    return specNum != null && show(specNum);
  }

  void startNew(SpecimenType type) => _startEditing(_newSpecimen(type));

  /// A blank specimen, numbered with its sequence number unless changed.
  Specimen _newSpecimen(SpecimenType type) => Specimen(
    type: type,
    values: {SpecimenField.specId: '${store.specimens.nextSequenceNumber()}'},
  );

  void startDuplicate() {
    if (_saved case final saved?) {
      _startEditing(
        saved.duplicate().withValues(_newSpecimen(saved.type).values),
      );
    }
  }

  void startEdit() {
    if (_saved case final saved?) _startEditing(saved);
  }

  void _startEditing(Specimen draft) {
    if (isEditing) return;
    _draft = draft;
    _blank = _newSpecimen(draft.type);
    _errors = const {};
    _formRevision++;
    notifyListeners();
  }

  void cancel() {
    if (_applying) return;
    _draft = null;
    _errors = const {};
    _formRevision++;
    notifyListeners();
  }

  void setType(SpecimenType type) {
    if (_draft == null) return;
    _draft = _draft!.withType(type);
    _blank = _newSpecimen(type);
    _errors = const {};
    _formRevision++;
    notifyListeners();
  }

  void setValue(SpecimenField field, String value) {
    if (_draft == null || _draft![field] == value) return;
    _draft = _draft!.withValue(field, value);
    if (_errors.containsKey(field)) _errors = {..._errors}..remove(field);
    notifyListeners();
  }

  /// Fills in blank locality fields when a known place is chosen.
  void choosePlace(String place) {
    setValue(SpecimenField.place, place);
    final draft = _draft;
    if (draft == null) return;
    final known = store.locations.localityOf(
      place,
      nation: draft[SpecimenField.nation],
    );
    if (known == null) return;
    // Only when it agrees with what is already entered.
    final agrees = known.entries.every(
      (entry) =>
          draft[entry.key].trim().isEmpty ||
          draft[entry.key].trim().toLowerCase() == entry.value.toLowerCase(),
    );
    if (!agrees) return;
    _draft = draft.withValues({
      for (final MapEntry(:key, :value) in known.entries)
        if (draft[key].trim().isEmpty) key: value,
    });
    _formRevision++;
    notifyListeners();
  }

  /// Validates and saves the edit. Returns whether it was saved; if not,
  /// [errors] says why, unless the user cancelled a prompt.
  Future<bool> apply(NewPlacePrompt prompt) async {
    final draft = _draft;
    if (draft == null || _applying) return false;

    final errors = validateSpecimen(
      draft,
      original: draft.specNum == null ? null : _saved,
    );
    final specId = draft[SpecimenField.specId];
    if (!errors.containsKey(SpecimenField.specId) &&
        store.specimens.isSpecIdTaken(specId, exceptSpecNum: draft.specNum)) {
      errors[SpecimenField.specId] = DuplicateSpecimenNumberException(
        specId.trim(),
      ).toString();
    }
    if (errors.isNotEmpty) {
      _errors = errors;
      notifyListeners();
      return false;
    }

    _applying = true;
    try {
      final answers = await _askAboutNewPlaces(draft, prompt);
      if (answers == null) return false;
      final specNum = store.database.transaction(() {
        final nation = draft[SpecimenField.nation];
        if (answers.nation == NewPlaceAnswer.add) {
          store.locations.addNation(nation);
        }
        if (answers.state == NewPlaceAnswer.add) {
          store.locations.addState(nation, draft[SpecimenField.state]);
        }
        // A place in a nation or state the user kept out of the tables is
        // kept out too.
        if (answers.nation != NewPlaceAnswer.dontAdd &&
            answers.state != NewPlaceAnswer.dontAdd) {
          store.locations.addPlaceIfNew(draft);
        }
        return store.specimens.save(draft);
      });
      _draft = null;
      _errors = const {};
      _specNums = store.specimens.allSpecNums();
      _load(specNum);
      onChanged?.call();
      return true;
    } on DatabaseException catch (error) {
      _errors = {SpecimenField.specId: error.message};
      return false;
    } finally {
      _applying = false;
      notifyListeners();
    }
  }

  /// Null if the user cancelled; a null answer means nothing had to be asked.
  Future<({NewPlaceAnswer? nation, NewPlaceAnswer? state})?> _askAboutNewPlaces(
    Specimen draft,
    NewPlacePrompt prompt,
  ) async {
    final nation = draft[SpecimenField.nation].trim();
    final state = draft[SpecimenField.state].trim();
    NewPlaceAnswer? nationAnswer;
    NewPlaceAnswer? stateAnswer;

    // An unrelated edit to an old record should not raise the question again.
    final unchanged =
        draft.specNum != null &&
        _saved![SpecimenField.nation] == nation &&
        _saved![SpecimenField.state] == state;
    if (unchanged) {
      return (
        nation: nation.isEmpty || store.locations.nationExists(nation)
            ? null
            : NewPlaceAnswer.dontAdd,
        state: state.isEmpty || store.locations.stateExists(nation, state)
            ? null
            : NewPlaceAnswer.dontAdd,
      );
    }

    if (nation.isNotEmpty && !store.locations.nationExists(nation)) {
      nationAnswer = await prompt('nation', nation);
      if (nationAnswer == NewPlaceAnswer.cancel) return null;
    }
    if (nation.isNotEmpty &&
        nationAnswer != NewPlaceAnswer.dontAdd &&
        state.isNotEmpty &&
        !store.locations.stateExists(nation, state)) {
      stateAnswer = await prompt('state / province', state);
      if (stateAnswer == NewPlaceAnswer.cancel) return null;
    }
    return (nation: nationAnswer, state: stateAnswer);
  }

  /// Deletes the shown record and moves to its neighbour.
  void delete() {
    final saved = _saved;
    if (saved == null || isEditing) return;
    final position = index;
    store.specimens.delete(saved.specNum!);
    _specNums = store.specimens.allSpecNums();
    if (_specNums.isEmpty) {
      _showNothing();
    } else {
      _load(_specNums[position.clamp(0, _specNums.length - 1)]);
    }
    onChanged?.call();
    notifyListeners();
  }

  void linkPhotos(Iterable<String> paths) =>
      _changePhotos((specNum) => store.photos.link(specNum, paths));

  void unlinkPhoto(int photoId) =>
      _changePhotos((_) => store.photos.unlink(photoId));

  void _changePhotos(void Function(int specNum) change) {
    final specNum = shown?.specNum;
    if (specNum == null) return;
    change(specNum);
    _photos = store.photos.forSpecimen(specNum);
    notifyListeners();
  }

  /// Picks up changes made elsewhere: flags set in the Collection tab, or
  /// anything by sync, which may give specimens another number.
  void refresh({Map<int, int> renumbered = const {}}) {
    if (isEditing) return;
    final position = index;
    final specNum = _saved?.specNum;
    _specNums = store.specimens.allSpecNums();
    if (_specNums.isEmpty) {
      _showNothing();
    } else {
      final wanted = renumbered[specNum] ?? specNum;
      _load(
        _specNums.contains(wanted)
            ? wanted!
            : _specNums[position.clamp(0, _specNums.length - 1)],
      );
    }
    notifyListeners();
  }

  void _showNothing() {
    _saved = null;
    _photos = const [];
    _formRevision++;
  }

  void _load(int specNum) {
    _saved = store.specimens.find(specNum);
    _photos = store.photos.forSpecimen(specNum);
    _formRevision++;
  }
}
