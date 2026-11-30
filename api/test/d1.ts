// Base D1 en mémoire pour les tests (node:sqlite), avec toutes les migrations et les clés
// étrangères vérifiées comme sur Cloudflare D1.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const toSql = (v: unknown) => (v instanceof ArrayBuffer ? new Uint8Array(v) : typeof v === 'boolean' ? Number(v) : v === undefined ? null : v);

class Stmt {
  constructor(private db: DatabaseSync, private sql: string, private args: unknown[] = []) {}
  bind(...args: unknown[]) {
    return new Stmt(this.db, this.sql, args);
  }
  private prep() {
    return this.db.prepare(this.sql);
  }
  async first<T = any>(col?: string): Promise<T | null> {
    const row = this.prep().get(...(this.args.map(toSql) as any[])) as any;
    if (!row) return null;
    return (col ? row[col] : { ...row }) as T;
  }
  async all<T = any>() {
    return { results: this.prep().all(...(this.args.map(toSql) as any[])).map((r: any) => ({ ...r })) as T[], success: true, meta: {} };
  }
  async run() {
    const r = this.prep().run(...(this.args.map(toSql) as any[]));
    return { success: true, meta: { changes: Number(r.changes), last_row_id: Number(r.lastInsertRowid) } };
  }
  runSync() {
    return this.prep().run(...(this.args.map(toSql) as any[]));
  }
}

export function testD1() {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  const dir = fileURLToPath(new URL('../migrations', import.meta.url));
  for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) db.exec(readFileSync(join(dir, f), 'utf8'));
  return {
    raw: db,
    prepare: (sql: string) => new Stmt(db, sql),
    async batch(stmts: Stmt[]) {
      db.exec('BEGIN');
      try {
        const out = stmts.map((s) => s.runSync());
        db.exec('COMMIT');
        return out.map((r) => ({ success: true, meta: { changes: Number(r.changes) } }));
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },
    async exec(sql: string) {
      db.exec(sql);
    },
  } as unknown as D1Database & { raw: DatabaseSync };
}
