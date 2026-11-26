#!/usr/bin/env python3
"""Generate the bundled catalogue from the full local maintenance database."""
import argparse
import datetime
import json
import os
import pathlib
import sqlite3
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = ROOT / 'docs/local-data/cards-maintenance.cdb'
DEFAULT_OUTPUT = ROOT / 'yugioh/cards.cdb'
REMOVED_TABLES = ('newdeck_metadata', 'card_price_sync', 'cardmarket_card')
REMOVED_COLUMNS = {
    'newpro': ('archetype', 'frameType', 'cardPrices', 'linkmarkers', 'banlistInfo', 'miscInfo'),
    'history_event': ('verification',),
    'cardmarket_price': ('trend', 'avg1', 'avg7', 'avg30', 'rawJson'),
    'cardmarket_snapshot': ('productsCreatedAt', 'productsSha256', 'pricesSha256'),
}


def release_date(value):
    if not isinstance(value, str):
        return None
    value = value.strip()
    try:
        date = datetime.date.fromisoformat(value)
    except ValueError:
        return None
    return value if date.isoformat() == value and value != '1990-01-01' else None


def export_release_dates(db):
    dates = []
    for card_id, raw in db.execute('SELECT id, miscInfo FROM newpro'):
        try:
            info = json.loads(raw) if raw else []
        except (TypeError, ValueError):
            info = []
        details = info[0] if isinstance(info, list) and info and isinstance(info[0], dict) else {}
        ocg = release_date(details.get('ocg_date'))
        tcg = release_date(details.get('tcg_date'))
        first = min((date for date in (ocg, tcg) if date is not None), default=None)
        dates.append((ocg, tcg, first, card_id))
    db.execute('ALTER TABLE newpro ADD COLUMN ocgReleaseDate TEXT')
    db.execute('ALTER TABLE newpro ADD COLUMN tcgReleaseDate TEXT')
    db.executemany('UPDATE newpro SET ocgReleaseDate=?, tcgReleaseDate=?, startDate=? WHERE id=?', dates)


def build(source, output):
    source, output = pathlib.Path(source).resolve(), pathlib.Path(output).resolve()
    if source == output:
        raise ValueError('Maintenance and app databases must be different files')
    if not source.is_file():
        raise ValueError(f'Maintenance database not found: {source}')
    output.parent.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(prefix='.cards-app-', suffix='.cdb', dir=output.parent)
    os.close(fd)
    temp = pathlib.Path(name)
    try:
        with sqlite3.connect(source.as_uri() + '?mode=ro', uri=True) as original, sqlite3.connect(temp) as app:
            if original.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or original.execute('PRAGMA foreign_key_check').fetchall():
                raise ValueError('Maintenance database validation failed')
            existing = {r[0] for r in original.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            missing = set(REMOVED_TABLES) - existing
            if missing:
                raise ValueError('Maintenance database is missing tables: ' + ', '.join(sorted(missing)))
            for table, fields in REMOVED_COLUMNS.items():
                columns = {r[1] for r in original.execute(f'PRAGMA table_info("{table}")')}
                if not set(fields) <= columns:
                    raise ValueError(f'Maintenance database is missing expected columns in {table}')
            product_columns = [r[1] for r in original.execute('PRAGMA table_info(cardmarket_product)')]
            if product_columns != ['idProduct', 'cardId', 'idMetacard', 'idExpansion', 'name']:
                raise ValueError('Unexpected cardmarket_product columns; update the exporter before proceeding')
            product_indexes = {r[1] for r in original.execute('PRAGMA index_list(cardmarket_product)')}
            if product_indexes != {'cardmarket_product_card'}:
                raise ValueError('Unexpected cardmarket_product indexes; update the exporter before proceeding')
            if original.execute("SELECT count(*) FROM sqlite_master WHERE type='trigger' AND tbl_name='cardmarket_product'").fetchone()[0]:
                raise ValueError('Unexpected cardmarket_product trigger; update the exporter before proceeding')
            original.backup(app)
            app.execute('PRAGMA foreign_keys=OFF')
            app.execute('BEGIN IMMEDIATE')
            # Point products directly to local cards instead of the omitted
            # maintenance-only mapping table.
            app.execute('CREATE TABLE cardmarket_product_app (idProduct INTEGER PRIMARY KEY, cardId INTEGER NOT NULL REFERENCES newpro(id))')
            app.execute('INSERT INTO cardmarket_product_app SELECT idProduct,cardId FROM cardmarket_product')
            app.execute('DROP TABLE cardmarket_product')
            app.execute('ALTER TABLE cardmarket_product_app RENAME TO cardmarket_product')
            app.execute('CREATE INDEX cardmarket_product_card ON cardmarket_product(cardId)')
            export_release_dates(app)
            if 'card_translation_ai' in existing:
                # Drafts remain available in the maintenance catalogue for future verification.
                app.execute('UPDATE newpro SET cnName=NULL WHERE id IN '
                            '(SELECT cardId FROM card_translation_ai WHERE nameGenerated<>0)')
                app.execute('UPDATE newpro SET cnDesc=NULL WHERE id IN '
                            '(SELECT cardId FROM card_translation_ai WHERE descGenerated<>0)')
                app.execute('DROP TABLE card_translation_ai')
            for table in REMOVED_TABLES:
                app.execute('DROP TABLE "' + table + '"')
            for table, fields in REMOVED_COLUMNS.items():
                for field in fields:
                    app.execute(f'ALTER TABLE "{table}" DROP COLUMN "{field}"')
            app.commit()
            if app.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or app.execute('PRAGMA foreign_key_check').fetchall():
                raise ValueError('Packaged database validation failed')
            if app.execute('SELECT count(*) FROM cardmarket_product').fetchone() != original.execute('SELECT count(*) FROM cardmarket_product').fetchone():
                raise ValueError('Product records changed')
            app.execute('VACUUM')
            if app.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or app.execute('PRAGMA foreign_key_check').fetchall():
                raise ValueError('Packaged database validation failed after VACUUM')
        os.replace(temp, output)
    finally:
        temp.unlink(missing_ok=True)
    print(f'Maintenance database: {source}')
    print(f'App database: {output} ({output.stat().st_size} bytes)')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=pathlib.Path, default=DEFAULT_SOURCE)
    parser.add_argument('--output', type=pathlib.Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    build(args.source, args.output)


if __name__ == '__main__':
    main()
