import pathlib
import sqlite3
import tempfile
import unittest

from build_app_database import build


class AppDatabaseExportTests(unittest.TestCase):
    def test_export_preserves_price_queries_and_retargets_foreign_key(self):
        with tempfile.TemporaryDirectory() as folder:
            source = pathlib.Path(folder) / 'maintenance.cdb'
            output = pathlib.Path(folder) / 'app.cdb'
            with sqlite3.connect(source) as db:
                db.executescript('''
                    CREATE TABLE newpro(id INTEGER PRIMARY KEY, archetype TEXT, frameType TEXT, cardPrices TEXT, linkmarkers TEXT, banlistInfo TEXT, miscInfo TEXT, enName TEXT, startDate TEXT);
                    INSERT INTO newpro VALUES (1,'archetype','frame','prices','markers','banlist','[{"ocg_date":"1999-03-06","tcg_date":"2002-03-08"}]','Blue-Eyes','1999-03-06');
                    INSERT INTO newpro(id,miscInfo,startDate) VALUES
                        (2,'[{"ocg_date":"2017-09-09","tcg_date":"2017-05-04"}]','2017-05-04'),
                        (3,'[{"tcg_date":"2024-01-18"}]','2024-01-18'),
                        (4,'[{"ocg_date":"1990-01-01","tcg_date":"2024-02-30"}]','1990-01-01'),
                        (5,'legacy text','1990-01-01');
                    ALTER TABLE newpro ADD COLUMN cnName TEXT;
                    ALTER TABLE newpro ADD COLUMN cnDesc TEXT;
                    UPDATE newpro SET cnName='中文名', cnDesc='中文说明';
                    CREATE TABLE card_translation_ai(cardId INTEGER PRIMARY KEY, nameGenerated INTEGER, descGenerated INTEGER);
                    INSERT INTO card_translation_ai VALUES (2,1,0),(3,0,1),(4,1,1);
                    CREATE TABLE history_event(id TEXT PRIMARY KEY, year INTEGER, verification TEXT);
                    INSERT INTO history_event VALUES ('wcs2016',2016,'verified');
                    CREATE TABLE newdeck_metadata(deckCode TEXT);
                    INSERT INTO newdeck_metadata VALUES ('2016');
                    CREATE TABLE card_price_sync(cardId INTEGER);
                    INSERT INTO card_price_sync VALUES (1);
                    CREATE TABLE cardmarket_card(cardId INTEGER PRIMARY KEY);
                    INSERT INTO cardmarket_card VALUES (1);
                    CREATE TABLE cardmarket_product(idProduct INTEGER PRIMARY KEY, cardId INTEGER NOT NULL REFERENCES cardmarket_card(cardId), idMetacard INTEGER NOT NULL, idExpansion INTEGER, name TEXT NOT NULL);
                    CREATE INDEX cardmarket_product_card ON cardmarket_product(cardId);
                    INSERT INTO cardmarket_product VALUES (10,1,42,5,'Blue-Eyes');
                    CREATE TABLE cardmarket_price(idProduct INTEGER PRIMARY KEY REFERENCES cardmarket_product(idProduct), low REAL, trend REAL, avg1 REAL, avg7 REAL, avg30 REAL, rawJson TEXT NOT NULL);
                    INSERT INTO cardmarket_price VALUES (10,2.5,3,4,5,6,'{}');
                    CREATE TABLE cardmarket_snapshot(id INTEGER PRIMARY KEY, productsCreatedAt TEXT, pricesCreatedAt TEXT, productsSha256 TEXT, pricesSha256 TEXT);
                    INSERT INTO cardmarket_snapshot VALUES (1,'products time','prices time','products hash','prices hash');
                ''')
            build(source, output)
            with sqlite3.connect(output) as db:
                names = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
                self.assertFalse(names & {'newdeck_metadata', 'card_price_sync', 'cardmarket_card', 'card_translation_ai'})
                self.assertEqual(db.execute('SELECT cnName,cnDesc FROM newpro ORDER BY id').fetchall(), [
                    ('中文名', '中文说明'), (None, '中文说明'), ('中文名', None), (None, None), ('中文名', '中文说明')
                ])
                self.assertEqual(db.execute('SELECT min(p.low),count(*) FROM cardmarket_product c JOIN cardmarket_price p ON c.idProduct=p.idProduct WHERE c.cardId=1').fetchone(), (2.5, 1))
                self.assertEqual([r[1] for r in db.execute('PRAGMA table_info(cardmarket_price)')], ['idProduct', 'low'])
                self.assertEqual([r[1] for r in db.execute('PRAGMA table_info(cardmarket_product)')], ['idProduct', 'cardId'])
                self.assertEqual(db.execute('SELECT enName FROM newpro WHERE id=1').fetchone(), ('Blue-Eyes',))
                self.assertEqual(db.execute(
                    'SELECT id,ocgReleaseDate,tcgReleaseDate,startDate FROM newpro ORDER BY startDate DESC,id DESC'
                ).fetchall(), [
                    (3, None, '2024-01-18', '2024-01-18'),
                    (2, '2017-09-09', '2017-05-04', '2017-05-04'),
                    (1, '1999-03-06', '2002-03-08', '1999-03-06'),
                    (5, None, None, None),
                    (4, None, None, None),
                ])
                self.assertEqual(db.execute('SELECT pricesCreatedAt FROM cardmarket_snapshot').fetchone(), ('prices time',))
                self.assertNotIn('verification', [r[1] for r in db.execute('PRAGMA table_info(history_event)')])
                self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
                self.assertEqual(db.execute('PRAGMA foreign_key_list(cardmarket_product)').fetchone()[2], 'newpro')
                db.execute('PRAGMA foreign_keys=ON')
                with self.assertRaises(sqlite3.IntegrityError):
                    db.execute('INSERT INTO cardmarket_product VALUES(11,999)')
            with sqlite3.connect(source) as db:
                self.assertEqual(db.execute('SELECT count(*) FROM card_price_sync').fetchone()[0], 1)
                self.assertEqual(db.execute('SELECT rawJson FROM cardmarket_price').fetchone(), ('{}',))
                self.assertEqual(db.execute('SELECT miscInfo,startDate FROM newpro WHERE id=5').fetchone(),
                                 ('legacy text', '1990-01-01'))

    def test_failed_export_does_not_replace_existing_output(self):
        with tempfile.TemporaryDirectory() as folder:
            source = pathlib.Path(folder) / 'incomplete.cdb'
            output = pathlib.Path(folder) / 'app.cdb'
            with sqlite3.connect(source) as db:
                db.execute('CREATE TABLE unrelated(id INTEGER)')
            output.write_bytes(b'original')
            with self.assertRaises(ValueError):
                build(source, output)
            self.assertEqual(output.read_bytes(), b'original')


if __name__ == '__main__':
    unittest.main()
