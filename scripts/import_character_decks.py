#!/usr/bin/env python3
"""Import sourced public character deck recipes into the maintenance database."""
import argparse
import datetime
import json
import pathlib
import sqlite3

ROOT = pathlib.Path(__file__).resolve().parents[1]
DATA = ROOT / 'data/konami_character_decks.json'
DEFAULT_DB = ROOT / 'docs/local-data/cards-maintenance.cdb'
SERIES_ORDER = ['dm', 'gx', '5ds']


def run(path, apply=False):
    decks = json.loads(DATA.read_text(encoding='utf-8'))['decks']
    ids = [d['id'] for d in decks]
    if len(ids) != 130 or len(set(ids)) != len(ids):
        raise ValueError('Deck index must contain 130 distinct entries')
    with sqlite3.connect(pathlib.Path(path).resolve().as_uri() + ('?mode=rw' if apply else '?mode=ro'), uri=True) as db:
        if db.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or db.execute('PRAGMA foreign_key_check').fetchall():
            raise ValueError('Invalid maintenance database')
        known = {str(r[0]) for r in db.execute('SELECT id FROM newpro')}
        series = {}
        deck_rows, card_rows = [], []
        for d in decks:
            if d['seriesId'] not in SERIES_ORDER or d['status'] not in ('complete', 'partial', 'unavailable'):
                raise ValueError('Invalid series or status')
            series[d['seriesId']] = (d['seriesId'], d['seriesZh'], d['seriesEn'], SERIES_ORDER.index(d['seriesId']))
            deck_id = 'character-' + str(d['id'])
            missing = []
            sums = [0, 0, 0]
            seen = set()
            for order, c in enumerate(d['cards']):
                section, qty, card_id = c['section'], c['quantity'], c['cardId']
                if section not in (0, 1, 2) or not isinstance(qty, int) or qty < 1:
                    raise ValueError(f'Invalid card in {deck_id}')
                sums[section] += qty
                if not card_id:
                    missing.append(f"{c['name']} ×{qty}")
                    continue
                if card_id not in known or (card_id, section) in seen:
                    raise ValueError(f'Invalid/duplicate mapped card in {deck_id}: {card_id}')
                seen.add((card_id, section))
                card_rows.append((deck_id, card_id, section, qty, order))
            if d['status'] != 'unavailable':
                expected = d['totals']
                if sums != [expected['Main'], expected['Side'], expected['Extra']]:
                    raise ValueError(f'Card totals do not match for {deck_id}')
                if (d['status'] == 'partial') != bool(missing):
                    raise ValueError(f'Incorrect mapping status for {deck_id}')
            elif d['cards']:
                raise ValueError(f'Unavailable deck contains unverified cards: {deck_id}')
            if not d.get('characterZh') or not d.get('phaseZh'):
                raise ValueError(f'Missing Chinese translation for {deck_id}')
            deck_rows.append((deck_id, d['seriesId'], d['characterZh'], d['character'], d['phase'], d['phaseZh'], d['title'], d['sourceURL'], d['status'], '、'.join(missing)))
        if apply:
            backup_dir = ROOT / 'docs/local-backups'
            backup_dir.mkdir(parents=True, exist_ok=True)
            backup_path = backup_dir / ('cards-before-character-decks-' + datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f') + '.cdb')
            with sqlite3.connect(backup_path) as backup: db.backup(backup)
            db.execute('BEGIN IMMEDIATE')
            try:
                db.execute('CREATE TABLE IF NOT EXISTS character_series (id TEXT PRIMARY KEY, nameZh TEXT NOT NULL, nameEn TEXT NOT NULL, sortOrder INTEGER NOT NULL)')
                db.execute('CREATE TABLE IF NOT EXISTS character_deck (id TEXT PRIMARY KEY, seriesId TEXT NOT NULL REFERENCES character_series(id), characterZh TEXT NOT NULL, characterOriginal TEXT NOT NULL, phase TEXT NOT NULL, phaseZh TEXT NOT NULL, title TEXT NOT NULL, sourceUrl TEXT NOT NULL, status TEXT NOT NULL, missingCards TEXT NOT NULL)')
                columns = {r[1] for r in db.execute('PRAGMA table_info(character_deck)')}
                if 'phaseZh' not in columns:
                    db.execute("ALTER TABLE character_deck ADD COLUMN phaseZh TEXT NOT NULL DEFAULT ''")
                db.execute("DELETE FROM history_card WHERE deckId LIKE 'character-%'")
                db.execute('DELETE FROM character_deck')
                db.execute('DELETE FROM character_series')
                db.executemany('INSERT INTO character_series VALUES (?,?,?,?)', list(series.values()))
                db.executemany('INSERT INTO character_deck (id,seriesId,characterZh,characterOriginal,phase,phaseZh,title,sourceUrl,status,missingCards) VALUES (?,?,?,?,?,?,?,?,?,?)', deck_rows)
                db.executemany('INSERT INTO history_card VALUES (?,?,?,?,?)', card_rows)
                if db.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or db.execute('PRAGMA foreign_key_check').fetchall():
                    raise ValueError('Import validation failed')
                db.commit()
            except Exception:
                db.rollback()
                raise
            print('Backup:', backup_path)
        print(json.dumps({'decks': len(deck_rows), 'series': len(series), 'mappedCardRows': len(card_rows),
                          'statuses': {s: sum(d['status'] == s for d in decks) for s in ('complete', 'partial', 'unavailable')}}, ensure_ascii=False))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--database', type=pathlib.Path, default=DEFAULT_DB)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    run(args.database, args.apply)
