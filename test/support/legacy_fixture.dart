import 'dart:io';

import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/legacy_importer.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Builds a small database with the exact schema of a real SASKlithic file.
/// No data from the real collection is used.
void createLegacyDatabase(String path) {
  final db = sqlite3.open(path);
  try {
    db
      ..execute("PRAGMA encoding = 'UTF-16le'")
      ..execute(_legacySchema)
      ..execute(_legacyData)
      ..userVersion = 3;
  } finally {
    db.close();
  }
}

String legacyNote(String text) =>
    '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0//EN">\n'
    '<html><head><meta name="qrichtext" content="1" />'
    '<style type="text/css">\np, li { white-space: pre-wrap; }\n</style></head>'
    '<body>\n<p style=" margin-top:0px;">$text</p></body></html>';

/// A temporary folder with a legacy database and an imported copy of it.
class TestCollection {
  TestCollection._(this.folder, this.store);

  factory TestCollection.create() {
    final folder = Directory.systemTemp.createTempSync('my_collection_test');
    final legacy = p.join(folder.path, 'legacy.db');
    final copy = p.join(folder.path, 'copy.db');
    createLegacyDatabase(legacy);
    importLegacyDatabase(source: legacy, destination: copy);
    return TestCollection._(folder, CollectionStore(AppDatabase.open(copy)));
  }

  final Directory folder;
  final CollectionStore store;

  String get databasePath => store.database.path;

  void dispose() {
    store.close();
    folder.deleteSync(recursive: true);
  }
}

const _legacySchema = '''
CREATE TABLE config_data(config_key TEXT, config_index INT, config_arg TEXT, config_value TEXT);
CREATE TABLE "contacts" ("contact_id" INTEGER PRIMARY KEY NOT NULL ,"company" TEXT,"phone" TEXT,"mobile" TEXT,"fax" TEXT,"email" TEXT,"website" TEXT,"address" TEXT,"contact_name" TEXT,"contact_notes" TEXT,"con_keywords" TEXT,"active" INTEGER DEFAULT 0 ,"dealer" INTEGER DEFAULT 0 ,"collector" INTEGER DEFAULT 0 ,"club" INTEGER DEFAULT 0 );
CREATE TABLE "geologic_time" ("time_index" INTEGER PRIMARY KEY NOT NULL ,"stratigraphy" TEXT NOT NULL ,"time_rank" TEXT NOT NULL ,"Eon" TEXT,"Era" TEXT,"Period" TEXT,"Subperiod" TEXT,"Epoch" TEXT,"Age" TEXT,"StartTime" FLOAT,"EndTime" FLOAT,"TimeNotes" TEXT);
CREATE TABLE "location" ( "Loc_ID" INTEGER, "Nation" TEXT, "State" TEXT, "City" TEXT, "County" TEXT, "Mine" TEXT, "MineLoc" TEXT , "Loc_Notes" TEXT, PRIMARY KEY ("Loc_ID" ));
CREATE TABLE "minerals" ("MinId" INTEGER PRIMARY KEY NOT NULL ,"Name" TEXT NOT NULL ,"Formula" TEXT DEFAULT "" ,"Composition" TEXT,"CrystalSystem" TEXT,"Dana" TEXT,"Strunz" TEXT,"Class" TEXT,"Group" TEXT,"Varieties" TEXT,"Min_Notes" TEXT,"Verified" INTEGER DEFAULT 0 ,"MinStatus" TEXT, "AltName" TEXT);
CREATE TABLE "nation" ("Nation_ID" INTEGER,"Region" TEXT,"Subregion" TEXT,"Nation" TEXT,"Nation_Mid" TEXT,"Nation_Short" TEXT,"Nation_Notes" TEXT,"Nation_NotValid" INTEGER DEFAULT 0 , PRIMARY KEY ("Nation_ID"));
CREATE TABLE "specimens" ("SpecNum" INTEGER PRIMARY KEY NOT NULL ,"Name" TEXT NOT NULL ,"Variety" TEXT,"Assoc" TEXT,"Mine" TEXT,"MineLoc" TEXT,"City" TEXT,"County" TEXT,"State" TEXT,"Nation" TEXT,"SizeClass" TEXT,"Dimension" TEXT,"Form" TEXT,"AcqMethod" TEXT,"AcqDate" TEXT,"AcqLoc" TEXT,"Cost" TEXT,"Value" TEXT,"ValueDate" TEXT,"Status" TEXT,"Condition" TEXT,"Notes" TEXT,"XtlSize" TEXT,"Flag" INTEGER,"Placement" TEXT,"macros" TEXT,"SpecId" TEXT,"Color" TEXT,"Cust1" TEXT,"Cust2" TEXT,"Cust3" TEXT,"Cust4" TEXT,"Cust5" TEXT,"Cust6" TEXT,"Cust7" TEXT DEFAULT 0 ,"Cust8" TEXT DEFAULT 0 ,"Cust9" TEXT DEFAULT 0 ,"Cust10" TEXT DEFAULT 0 );
CREATE TABLE "state" ( "State_ID" INTEGER, "Nation" TEXT, "State" TEXT , "State_Mid" TEXT, "State_Short" TEXT, "State_Notes" TEXT, PRIMARY KEY ("State_ID"));
CREATE TABLE "taxonomy" ("taxon_index" INTEGER PRIMARY KEY NOT NULL ,"taxon" TEXT NOT NULL ,"rank" TEXT NOT NULL ,"kingdom" TEXT,"phylum" TEXT,"class" TEXT,"subclass" TEXT,"orders" TEXT,"suborder" TEXT,"family" TEXT,"genus" TEXT,"species" TEXT,"subspecies" TEXT,"common_name" TEXT,"taxon_notes" TEXT);
''';

final _legacyData =
    '''
INSERT INTO config_data VALUES
  ('SizeClass', 1, 'size', '4'), ('SizeClass', 0, 'value', '-'),
  ('SizeClass', 1, 'value', 'Thumbnail'), ('SizeClass', 2, 'value', 'Miniature'),
  ('SizeClass', 3, 'value', 'Cabinet'),
  ('AcquiredBy', 0, 'value', '-'), ('AcquiredBy', 1, 'value', 'Self Collected'),
  ('AcquiredBy', 2, 'value', 'Purchase'),
  ('Status', 0, 'value', '-'), ('Status', 1, 'value', 'Display'),
  ('Color', 1, 'value', 'green-olive'), ('Form', 1, 'value', 'massive'),
  ('GENERAL', 1, 'x', 'Collection of <insert name here>');
INSERT INTO geologic_time (time_index, stratigraphy, time_rank) VALUES
  (1, 'Phanerozoic', 'Eon'), (10, 'Jurassic', 'Period'), (14, 'Devonian', 'Period');
INSERT INTO nation (Nation, Nation_Mid, Nation_Short) VALUES
  ('United States', 'USA', 'US'), ('Canada', 'Canada', 'CA'),
  ('United Kingdom', 'U.K.', 'GB');
INSERT INTO state (Nation, State, State_Mid, State_Short) VALUES
  ('United States', 'Maryland', 'Md.', 'MD'),
  ('United States', 'Virginia', 'Va.', 'VA'),
  ('Canada', 'Manitoba', 'Man.', 'MB'), ('Canada', 'Quebec', 'Que.', 'QC');
INSERT INTO location (Nation, State, City, County, Mine) VALUES
  ('United States', 'Maryland', 'Testville', 'Alpha', 'Test Quarry'),
  ('United States', 'Virginia', 'Tapton', 'Beta', 'Tall Mine'),
  ('Canada', 'Quebec', 'Tremble', 'Gamma', 'Thin Mine');
INSERT INTO minerals (MinId, Name, Formula, "Class", Varieties, Verified, MinStatus, AltName, Min_Notes) VALUES
  (1, 'Calcite', 'CaCO<sub>3</sub>', 'Carbonate', 'Iceland spar,Dogtooth', 'true', 'Approved', '', '${legacyNote('Fizzes in acid')}'),
  (2, 'Quartz', 'SiO<sub>2</sub>', 'Oxide', 'Amethyst', 0, 'Approved', '', ''),
  (3, 'Corundum', 'Al2O3', 'Oxide', 'Ruby', 'false', 'Approved', '', ''),
  (4, 'Metacalciouranoite', '', 'Oxide', '', 0, 'Approved', '', ''),
  (5, 'Titanite', '', 'Nesosilicate', '', 0, 'Approved', 'Sphene', ''),
  (10, 'Marble', '', 'Metamorphic', '', 0, 'Rock', '', ''),
  (11, 'Basalt', '', 'Igneous', '', 0, 'Rock', '', ''),
  (12, 'Brachiopod', '', '', '', 0, 'Fossil', '', '');
INSERT INTO specimens (SpecNum, SpecId, Name, Variety, Assoc, Mine, City, County, State, Nation, Dimension, AcqMethod, AcqDate, Cost, Value, ValueDate, Flag, Cust5, Notes, SizeClass) VALUES
  (1, 'A-1', 'Calcite', '', 'Quartz, pyrite, talc, mica', 'Test Quarry', 'Testville', 'Alpha', 'Maryland', 'United States  ', '100.5', 'Purchase', '2005-06-19', '5.00', '10.00', '5/7/2017', 0, 'sw red', '${legacyNote('Bought at the &quot;spring&quot; show')}', 'Cabinet'),
  (2, 'A-2', 'Quartz', 'Smoky', '', '', '', '', 'Quebec', 'Canada', '20', 'Old Dealer', '2010-01-01', '20.00', '0.00', '', 1, ' ', 'plain note', '-'),
  (5, 'B-10', 'calcite', 'Iceland spar', '', '', '', '', '', '', '', '', '', '100.00', '', '', 0, '', '', '');
''';
